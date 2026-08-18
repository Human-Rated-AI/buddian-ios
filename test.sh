#!/usr/bin/env bash

# Buddian iOS UI tests
# Usage: ./test.sh [-y] [-t "1 3 5"] [DESTINATION]
#   -y/--yes            Non-interactive mode (all prompts auto-accepted, exit on first failure)
#   -t/--tests "1 3 5"  Run only the listed tests by number (non-interactive)
#   -h/--help           Show help
#   DESTINATION         xcodebuild destination (default: first available iPhone simulator)
#
# The suite signs in as the server-side sandbox account uitest@buddian.test
# (via the ALLOW_TEST_TOKEN_BYPASS token). Before the run the account is
# ensured to exist with a sandbox credit lot; after the run the account and
# all of its content are deleted and the simulator is logged out, so nobody
# accidentally keeps using the test account. Set TEST_KEEP_ACCOUNT=1 to keep
# it for manual debugging. Server connection can be overridden with
# BUDDIAN_HOST, BUDDIAN_PATH and BUDDIAN_API.

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$SCRIPT_DIR/Buddian.xcodeproj"
SCHEME="Buddian"
TEST_SOURCE="$SCRIPT_DIR/BuddianUITests/BuddianUITests.swift"

AUTO_YES=false
SELECT_LIST=""
DESTINATION=""

show_help() {
  echo "Usage: $(basename "$0") [-y] [-t \"1 3 5\"] [DESTINATION]"
  echo ""
  echo "Buddian iOS UI tests - runs the BuddianUITests target on a simulator,"
  echo "screenshots every test, and composes them into an HTML gallery + one large image."
  echo ""
  echo "Options:"
  echo "  -y, --yes          Non-interactive mode (all prompts auto-accepted, exit on first failure)"
  echo "  -t, --tests LIST   Run only the listed tests by number, e.g. -t \"1 3 5\""
  echo "  -h, --help         Show this help message"
  echo ""
  echo "Arguments:"
  echo "  DESTINATION        xcodebuild destination, e.g. 'platform=iOS Simulator,name=iPhone 17e'"
  echo "                     (default: first available iPhone simulator)"
  echo ""
  echo "The sandbox test account (uitest@buddian.test) is prepared before the run and"
  echo "deleted - with all its content - afterwards; the simulator is logged out too."
  echo "Set TEST_KEEP_ACCOUNT=1 to keep it for debugging. Server connection:"
  echo "BUDDIAN_HOST (default buddian.com), BUDDIAN_PATH (default prod/buddian),"
  echo "BUDDIAN_API (default https://api.buddian.com)."
  echo ""
  echo "Examples:"
  echo "  $(basename "$0")"
  echo "  $(basename "$0") -y"
  echo "  $(basename "$0") -t \"2 4 6\""
  echo "  $(basename "$0") -y 'platform=iOS Simulator,name=iPhone 16 Pro'"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) AUTO_YES=true; shift ;;
    -t|--tests) SELECT_LIST="$2"; shift 2 ;;
    -h|--help) show_help; exit 0 ;;
    -*) echo "Unknown option: $1"; show_help >&2; exit 1 ;;
    *) DESTINATION="$1"; shift ;;
  esac
done

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; GRAY='\033[90m'
BOLD='\033[1m'; NC='\033[0m'

log() { echo -e "${BLUE}$1${NC}"; }
header() { echo -e "\n${BOLD}━━━ $1 ━━━${NC}"; }
ok() { echo -e "${GREEN}  ✓ $1${NC}"; }
fail() { echo -e "${RED}  ✗ $1${NC}"; }
warn() { echo -e "${YELLOW}  ⚠ $1${NC}"; }
timer_start() { TIMER_S=$(date +%s%N); }
timer_end_ms() { echo $(( ($(date +%s%N) - TIMER_S) / 1000000 )); }
fmt_time() { printf "%d.%03ds" $(($1/1000)) $(($1%1000)); }

# --- Checks ---
for tool in xcodebuild xcrun python3; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Error: '$tool' is required but not found." >&2; exit 1; }
done
[ -d "$PROJECT" ] || { echo "Error: Xcode project not found at $PROJECT" >&2; exit 1; }
[ -f "$TEST_SOURCE" ] || { echo "Error: UI test source not found at $TEST_SOURCE" >&2; exit 1; }

# --- Discover tests ---
TEST_NAMES=()
while IFS= read -r name; do
  [ -n "$name" ] && TEST_NAMES+=("$name")
done < <(grep -oE 'func test[A-Za-z0-9_]+' "$TEST_SOURCE" | sed 's/^func //')

[ ${#TEST_NAMES[@]} -eq 0 ] && { echo "Error: no tests found in $TEST_SOURCE" >&2; exit 1; }

humanize() {
  printf '%s' "$1" | sed -E 's/^test//' | sed -E 's/([a-z0-9])([A-Z])/\1 \2/g' | tr '[:upper:]' '[:lower:]'
}

# --- Destination ---
if [ -z "$DESTINATION" ]; then
  SIM_NAME=$(xcrun simctl list devices available 2>/dev/null | grep -E 'iPhone' | head -1 | sed -E 's/^[[:space:]]*([^()]*).*/\1/' | sed -E 's/[[:space:]]+$//')
  [ -z "$SIM_NAME" ] && { echo "Error: no available iPhone simulator found (boot one or pass a destination)." >&2; exit 1; }
  DESTINATION="platform=iOS Simulator,name=$SIM_NAME"
  echo "Using simulator: $SIM_NAME" >&2
fi

# --- Test account management (server-side sandbox user) ---
# The UI tests sign in as uitest@buddian.test via the TEST_BYPASS_TOKEN. The
# API auto-creates the account on first use; we grant it a sandbox credit lot
# before the run and delete the account + all its content + the simulator
# session afterwards, so no one is ever left logged in as the test user.
BUDDIAN_HOST="${BUDDIAN_HOST:-buddian.com}"
BUDDIAN_PATH="${BUDDIAN_PATH:-prod/buddian}"
BUDDIAN_API="${BUDDIAN_API:-https://api.buddian.com}"
TEST_BYPASS_TOKEN="${TEST_BYPASS_TOKEN:-uitest-fake-token-123456}"
POSTGRES_CONTAINER=""; POSTGRES_USER=""; POSTGRES_DB=""

ssh_remote() { ssh "$BUDDIAN_HOST" "$@"; }

ensure_remote_env() {
  [ -n "$POSTGRES_CONTAINER" ] && return 0
  local raw prefix
  raw=$(ssh_remote "grep -E '^(CONTAINER_PREFIX|POSTGRES_USER|POSTGRES_DB)=' '$BUDDIAN_PATH/.config/.env'" 2>/dev/null)
  prefix=$(printf '%s\n' "$raw" | sed -n 's/^CONTAINER_PREFIX=//p' | tail -1)
  POSTGRES_CONTAINER="${prefix:+$prefix-db}"; POSTGRES_CONTAINER="${POSTGRES_CONTAINER:-buddian-db}"
  POSTGRES_USER=$(printf '%s\n' "$raw" | sed -n 's/^POSTGRES_USER=//p' | tail -1); POSTGRES_USER="${POSTGRES_USER:-trust}"
  POSTGRES_DB=$(printf '%s\n' "$raw" | sed -n 's/^POSTGRES_DB=//p' | tail -1); POSTGRES_DB="${POSTGRES_DB:-trust}"
}

ensure_test_account() {
  header "Preparing test account (uitest@buddian.test)"
  # 1. Force account creation via the API bypass (ensure_user) - idempotent
  if curl -fsS -o /dev/null -H "Authorization: Bearer $TEST_BYPASS_TOKEN" "$BUDDIAN_API/api/v1/users/me" 2>/dev/null; then
    ok "API session established"
  else
    warn "API session request failed (tests will likely fail)"
  fi
  # 2. Grant the permanent sandbox credit lot so the Create form is reachable
  ensure_remote_env
  local sql
  sql=$(cat <<'SQL'
INSERT INTO generation_credit_lots (user_id, source_type, source_reference, granted_seconds, remaining_seconds, available_at, expires_at, metadata)
SELECT id, 'extra', 'uitest_sandbox_credit', 64, 64, now(), NULL, '{"kind":"uitest_sandbox"}'::jsonb
FROM users WHERE firebase_uid = 'uitest-fake-uid'
ON CONFLICT (source_type, source_reference) DO NOTHING;
UPDATE users SET generation_seconds_balance = (
  SELECT COALESCE(SUM(remaining_seconds), 0)
  FROM generation_credit_lots WHERE user_id = users.id
), updated_at = now() WHERE firebase_uid = 'uitest-fake-uid';
SQL
)
  if ssh_remote "docker exec -i $POSTGRES_CONTAINER psql -U $POSTGRES_USER -d $POSTGRES_DB" <<<"$sql" >/dev/null 2>&1; then
    ok "Sandbox credit granted"
  else
    warn "Could not grant sandbox credit (tests may fail on the Create form)"
  fi
}

cleanup_test_account() {
  header "Cleaning up test account"
  ensure_remote_env
  local uid
  uid=$(ssh_remote "docker exec $POSTGRES_CONTAINER psql -U $POSTGRES_USER -d $POSTGRES_DB -tA -c \"SELECT id FROM users WHERE firebase_uid = 'uitest-fake-uid'\"" 2>/dev/null | tr -d '[:space:]')
  if [ -z "$uid" ]; then
    ok "No test user to remove"
    return 0
  fi
  # follows has NO ACTION FKs to users; everything else cascades from the
  # users row (generations, videos, credit lots, likes, prampta, ...).
  local sql
  sql=$(printf "DELETE FROM follows WHERE creator_id = %s OR follower_id = %s;\nDELETE FROM users WHERE id = %s;" "$uid" "$uid" "$uid")
  if ssh_remote "docker exec -i $POSTGRES_CONTAINER psql -U $POSTGRES_USER -d $POSTGRES_DB" <<<"$sql" >/dev/null 2>&1; then
    ok "Test user #$uid and all content deleted (cascades: videos, generations, credits, likes, ...)"
  else
    fail "Could not remove test user #$uid"
  fi
  if ssh_remote "docker exec $POSTGRES_CONTAINER rm -rf /storage/generations/$uid" 2>/dev/null; then
    ok "Storage cleaned"
  else
    warn "No storage dir to remove"
  fi
}

clear_simulator_session() {
  # Launch the app with -UITestReset so the keychain token and UserDefaults
  # from the test session are cleared - the next manual launch stays logged out.
  local sim
  sim=$(xcrun simctl list devices booted 2>/dev/null | grep -E 'iPhone|iPad' | head -1 | grep -oE '[0-9A-F-]{36}' | head -1)
  [ -z "$sim" ] && { warn "No booted simulator to log out"; return 0; }
  if xcrun simctl launch "$sim" com.humanratedai.Buddian -UITestReset >/dev/null 2>&1; then
    ok "Simulator logged out of the test account"
    xcrun simctl terminate "$sim" com.humanratedai.Buddian >/dev/null 2>&1 || true
  else
    warn "Could not reset the simulator session (app not installed?)"
  fi
}

TESTS_RAN=0
cleanup_if_ran() {
  [ "$TESTS_RAN" = 1 ] || return 0
  if [ "${TEST_KEEP_ACCOUNT:-0}" = "1" ]; then
    warn "TEST_KEEP_ACCOUNT=1 - keeping test account and simulator session"
    return 0
  fi
  cleanup_test_account
  clear_simulator_session
}
trap cleanup_if_ran EXIT

# --- Helpers ---
ask_open() {
  local label="$1" file="$2"
  [ -f "$file" ] || return 0
  if [ "$AUTO_YES" = true ] || [ ! -t 0 ]; then
    log "  Saved: $file"
    return 0
  fi
  read -rp "  Open $label? (y/n) " yn
  if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
    if command -v open >/dev/null 2>&1; then
      open "$file" 2>/dev/null && log "  Opened: $file" && return 0
    fi
    log "  Saved: $file"
  fi
}

wait_for_key() {
  [ "$AUTO_YES" = true ] || [ ! -t 0 ] && return
  echo -e "\n${YELLOW}Press any key to continue, 'q' to quit...${NC}"
  read -rsn1 key; echo
  [[ "$key" == "q" || "$key" == "Q" ]] && exit 0
}

# Extract "Final Screenshot" attachments from an xcresult bundle into "$2/$name/" as "<TestName>.png".
# Prints "name|png|status|failed" lines for each extracted screenshot.
extract_screenshots() {
  local xcresult="$1" outdir="$2" tname
  [ -d "$xcresult" ] || return 1
  tname=$(basename "$xcresult" .xcresult)
  local subdir="$outdir/$tname"
  rm -rf "$subdir"
  mkdir -p "$subdir"
  xcrun xcresulttool export attachments --path "$xcresult" --output-path "$subdir" >/dev/null 2>&1
  python3 -c "
import json, os, shutil, sys
manifest = os.path.join('$subdir', 'manifest.json')
if not os.path.isfile(manifest):
    sys.exit(0)
with open(manifest) as f:
    entries = json.load(f)
for entry in entries:
    tid = entry.get('testIdentifier', '')
    tname = tid.split('/')[-1].replace('()', '') if tid else ''
    if not tname:
        continue
    status = 'fail' if entry.get('failures') else 'pass'
    for att in entry.get('attachments', []):
        name = att.get('suggestedHumanReadableName', '')
        src = att.get('exportedFileName', '')
        if 'Final Screenshot' not in name or not src:
            continue
        src = os.path.join('$subdir', src)
        if not os.path.isfile(src):
            continue
        dst = os.path.join('$outdir', tname + '.png')
        shutil.copy(src, dst)
        print(f'{tname}|{dst}|{status}|{bool(att.get(\"isAssociatedWithFailure\", False))}')
" 2>/dev/null
}

# Compose an HTML gallery + one large montage PNG from "name|png|status" lines in $2.
compose_gallery() {
  python3 - "$RESULTS_DIR" "$2" <<'PYEOF'
import sys, os, base64

outdir = sys.argv[1]
shots = []
with open(sys.argv[2]) as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        parts = line.split('|')
        if len(parts) >= 3:
            shots.append({'name': parts[0], 'path': parts[1], 'status': parts[2], 'failed': len(parts) > 3 and parts[3] == 'True'})

if not shots:
    print('NO_SHOTS')
    sys.exit(0)

html_path = os.path.join(outdir, 'gallery.html')
rows = []
for s in shots:
    badge = 'failed' if s['failed'] else s['status']
    rows.append(
        f'<figure><div class="badge {badge}">{badge.upper()}</div>'
        f'<img src="{os.path.basename(s["path"])}" alt="{s["name"]}"/>'
        f'<figcaption>{s["name"]}</figcaption></figure>'
    )
html = f'''<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Buddian iOS UI Test Screenshots</title>
<style>
body {{ font-family: system-ui; max-width: 1200px; margin: 20px auto; padding: 0 20px; background: #1b1b1f; color: #eee; }}
h2 {{ color: #fff; }}
.subtitle {{ color: #999; font-size: 14px; }}
.grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(320px, 1fr)); gap: 16px; margin-top: 20px; }}
figure {{ margin: 0; background: #26262c; border-radius: 10px; padding: 12px; position: relative; }}
figure img {{ width: 100%; border-radius: 6px; display: block; }}
figcaption {{ margin-top: 8px; font-size: 13px; color: #ccc; }}
.badge {{ position: absolute; top: 20px; right: 20px; padding: 3px 8px; border-radius: 999px; font-size: 11px; font-weight: 700; }}
.badge.pass {{ background: #1f7a33; color: #fff; }}
.badge.fail, .badge.failed {{ background: #b3261e; color: #fff; }}
</style></head><body>
<h2>Buddian iOS UI Test Screenshots</h2>
<p class="subtitle">{len(shots)} test(s) · click an image to view full size</p>
<div class="grid">
{''.join(rows)}
</div>
</body></html>'''
with open(html_path, 'w') as f:
    f.write(html)

# Montage: one large image with labeled tiles
try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    print(html_path)
    sys.exit(0)

font = None
for cand in ('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
             '/Library/Fonts/Helvetica.ttc', '/System/Library/Fonts/Helvetica.ttc'):
    if os.path.isfile(cand):
        try:
            font = ImageFont.truetype(cand, 18)
            break
        except Exception:
            pass
if font is None:
    font = ImageFont.load_default()

TILE_W = 440
LABEL_H = 30
GAP = 10
PAD = 20
n = len(shots)
cols = int(n ** 0.5 + 0.999)
rows_n = (n + cols - 1) // cols

tiles = []
for s in shots:
    im = Image.open(s['path']).convert('RGB')
    h = int(im.height * TILE_W / im.width)
    im = im.resize((TILE_W, h), Image.LANCZOS)
    tiles.append(im)

tile_h = max(t.height for t in tiles)
W = PAD * 2 + cols * TILE_W + (cols - 1) * GAP
H = PAD * 2 + rows_n * (tile_h + LABEL_H) + (rows_n - 1) * GAP
canvas = Image.new('RGB', (W, H), (27, 27, 31))
draw = ImageDraw.Draw(canvas)

for i, (s, im) in enumerate(zip(shots, tiles)):
    r, c = divmod(i, cols)
    x = PAD + c * (TILE_W + GAP)
    y = PAD + r * (tile_h + LABEL_H + GAP)
    canvas.paste(im, (x, y + (tile_h - im.height) // 2))
    color = (31, 122, 51) if s['status'] == 'pass' and not s['failed'] else (179, 38, 30)
    label = s['name'].replace('test', '').replace('_', ' ')
    draw.text((x + 2, y + tile_h + 6), label, fill=(230, 230, 235), font=font)
    draw.rectangle([x + TILE_W - 70, y + tile_h + 7, x + TILE_W - 2, y + tile_h + 26], fill=color)
    draw.text((x + TILE_W - 64, y + tile_h + 8), 'FAIL' if s['failed'] else s['status'].upper(), fill=(255, 255, 255), font=font)

montage = os.path.join(outdir, 'gallery.png')
canvas.save(montage)
print(html_path)
PYEOF
}

# --- Main ---
printf '╔══════════════════════════════════════════╗\n'
printf '║      Buddian iOS UI Tests                ║\n'
printf '║ Destination: %-27s║\n' "$DESTINATION"
printf '╚══════════════════════════════════════════╝\n'

if [ "$AUTO_YES" != true ] && [ -t 0 ]; then
  header "Available Tests"
  for i in "${!TEST_NAMES[@]}"; do
    printf "  ${CYAN}%2d${NC}) %s\n" "$((i+1))" "$(humanize "${TEST_NAMES[$i]}")"
  done
  echo; echo -e "  ${BOLD}a${NC}) Run all tests"; echo -e "  ${BOLD}q${NC}) Quit"; echo
  read -rp "Select tests (e.g. 1 3 5 or 'a' for all): " selection
  [[ "$selection" == "q" || "$selection" == "Q" ]] && exit 0
fi

declare -a SELECTED=()
if [ "$AUTO_YES" = true ]; then
  SELECTED=("${!TEST_NAMES[@]}")
elif [ -n "$SELECT_LIST" ]; then
  for num in $SELECT_LIST; do idx=$((num - 1)); [ "$idx" -ge 0 ] && [ "$idx" -lt "${#TEST_NAMES[@]}" ] && SELECTED+=("$idx"); done
elif [ -n "$selection" ]; then
  [[ "$selection" == "a" || "$selection" == "A" ]] && SELECTED=("${!TEST_NAMES[@]}") ||
    for num in $selection; do idx=$((num - 1)); [ "$idx" -ge 0 ] && [ "$idx" -lt "${#TEST_NAMES[@]}" ] && SELECTED+=("$idx"); done
fi

[ ${#SELECTED[@]} -eq 0 ] && { fail "No valid tests selected"; exit 1; }
log "Selected ${#SELECTED[@]} test(s)"; echo

RESULTS_DIR=$(mktemp -d /tmp/buddian-ios-test-XXXXXX)
TOTAL_STEPS=${#SELECTED[@]}
PASS_COUNT=0; FAIL_COUNT=0
SHOT_LINES=()

ensure_test_account

for idx in "${SELECTED[@]}"; do
  name="${TEST_NAMES[$idx]}"
  TESTS_RAN=1
  echo; echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  header "$((PASS_COUNT + FAIL_COUNT + 1))/$TOTAL_STEPS: $(humanize "$name")"
  timer_start
  XCRESULT="$RESULTS_DIR/$name.xcresult"
  LOGFILE="$RESULTS_DIR/$name.log"
  rm -rf "$XCRESULT"
  xcodebuild test -project "$PROJECT" -scheme "$SCHEME" -destination "$DESTINATION" \
    -only-testing:"BuddianUITests/BuddianUITests/$name" \
    -resultBundlePath "$XCRESULT" >"$LOGFILE" 2>&1
  rc=$?

  # Retry once on simulator infrastructure errors (not real test failures)
  if [ $rc -ne 0 ] && grep -qE "encountered an error|Failed to create a bundle instance|Could not launch|failed to launch" "$LOGFILE"; then
    warn "Simulator infrastructure error - retrying once..."
    sleep 5
    rm -rf "$XCRESULT"
    xcodebuild test -project "$PROJECT" -scheme "$SCHEME" -destination "$DESTINATION" \
      -only-testing:"BuddianUITests/BuddianUITests/$name" \
      -resultBundlePath "$XCRESULT" >"$LOGFILE" 2>&1
    rc=$?
  fi

  ms=$(timer_end_ms)
  if [ $rc -eq 0 ]; then
    ok "Test passed ($(fmt_time $ms))"
    ((PASS_COUNT++))
  else
    fail "Test failed ($(fmt_time $ms))"
    tail -25 "$LOGFILE"
    ((FAIL_COUNT++))
    [ "$AUTO_YES" = true ] && { echo; fail "Stopping after first failure (non-interactive mode)"; break; }
  fi

  while IFS= read -r line; do
    [ -n "$line" ] && SHOT_LINES+=("$line")
  done < <(extract_screenshots "$XCRESULT" "$RESULTS_DIR")
  local_shot="$RESULTS_DIR/$name.png"
  [ -f "$local_shot" ] && ask_open "screenshot" "$local_shot"

  [ $((PASS_COUNT + FAIL_COUNT)) -lt "$TOTAL_STEPS" ] && { sleep 2; wait_for_key; }
done

# --- Gallery ---
echo
header "Composing gallery"
GALLERY_HTML=""
if [ ${#SHOT_LINES[@]} -gt 0 ]; then
  printf '%s\n' "${SHOT_LINES[@]}" > "$RESULTS_DIR/_shots.txt"
  GALLERY_HTML=$(compose_gallery "$RESULTS_DIR" "$RESULTS_DIR/_shots.txt")
  if [ -f "$RESULTS_DIR/gallery.html" ]; then
    ok "HTML gallery: $RESULTS_DIR/gallery.html"
    ask_open "gallery" "$RESULTS_DIR/gallery.html"
  fi
  if [ -f "$RESULTS_DIR/gallery.png" ]; then
    ok "Large image: $RESULTS_DIR/gallery.png"
  fi
else
  warn "No screenshots extracted"
fi

echo
printf '╔══════════════════════════════════════════╗\n'
printf '║            Test Summary                  ║\n'
printf '╠══════════════════════════════════════════╣\n'
printf '║  Total:   %-31s║\n' "$TOTAL_STEPS"
printf '║  Passed: %-32s║\n' "$PASS_COUNT"
printf '║  Failed: %-32s║\n' "$FAIL_COUNT"
printf '╚══════════════════════════════════════════╝\n'

if [ "$AUTO_YES" != true ] && [ -t 0 ]; then
  echo
  read -rp "Keep screenshots & gallery (copies to $SCRIPT_DIR/test-results)? (y/n) " keep
  if [[ "$keep" == "y" || "$keep" == "Y" ]]; then
    dest="$SCRIPT_DIR/test-results"
    mkdir -p "$dest"
    cp -r "$RESULTS_DIR"/* "$dest"/ 2>/dev/null
    [ -f "$dest/gallery.html" ] && { open "$dest/gallery.html" 2>/dev/null; log "Opened: $dest/gallery.html"; }
    echo -e "${GREEN}Files saved to: $dest${NC}"
  fi
else
  echo
  log "Results: $RESULTS_DIR"
  [ -n "$GALLERY_HTML" ] && [ -f "$GALLERY_HTML" ] && log "Gallery: $GALLERY_HTML"
  [ -f "$RESULTS_DIR/gallery.png" ] && log "Large image: $RESULTS_DIR/gallery.png"
fi

[ $FAIL_COUNT -gt 0 ] && exit 1
exit 0
