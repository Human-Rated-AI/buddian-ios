import SwiftUI
import AVKit
import AVFoundation

/// Video watch screen — plays a video and tracks watch time for the
/// revenue-distribution system (mirrors the web /app/video page).
struct VideoPlayerView: View {
    let videoId: Int
    let initialTitle: String?

    @State private var details: VideoDetails?
    @State private var likeCount = 0
    @State private var liked = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var player: AVPlayer?
    @State private var isBuffering = false
    @State private var playbackError: String?
    @State private var timeControlObserver: NSKeyValueObservation?
    @State private var playbackItemObserver: NSKeyValueObservation?

    private let viewTracker = ViewTracker()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    videoPlayer

                    if let details {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(details.title)
                                .font(.title3)
                                .fontWeight(.bold)

                            HStack {
                                Text("By Creator #\(details.creatorId)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let createdAt = details.createdAtDate {
                                    Text(createdAt, style: .date)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if !details.isMine {
                                Button {
                                    Task { await toggleLike() }
                                } label: {
                                    Label("\(likeCount)", systemImage: liked ? "heart.fill" : "heart")
                                        .foregroundStyle(liked ? .red : .secondary)
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        if let prompt = details.prompt, !prompt.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Prompt")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(prompt)
                                    .font(.body)
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    } else if isLoading {
                        ProgressView("Loading...")
                            .frame(maxWidth: .infinity)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await load()
            }
            .onDisappear {
                timeControlObserver?.invalidate()
                playbackItemObserver?.invalidate()
                timeControlObserver = nil
                playbackItemObserver = nil
                viewTracker.flush(videoId: videoId)
                player?.pause()
            }
        }
    }

    @Environment(\.dismiss) private var dismiss

    @ViewBuilder
    private var videoPlayer: some View {
        if let player {
            VideoPlayer(player: player)
                .frame(maxWidth: .infinity)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay {
                    if let playbackError {
                        VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.title)
                            Text(playbackError)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black.opacity(0.6))
                    } else if isBuffering {
                        ProgressView()
                            .controlSize(.large)
                            .tint(.white)
                            .padding()
                            .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
        } else {
            Rectangle()
                .fill(.quaternary)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay {
                    Image(systemName: "video")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
        }
    }

    private func load() async {
        do {
            let details: VideoDetails = try await APIClient.shared.fetchVideoDetails(videoId: videoId)
            self.details = details
            likeCount = 0
            liked = false
            if let resultUrl = details.resultUrl, let url = APIClient.resolvedURL(resultUrl) {
                let player = AVPlayer(url: url)
                self.player = player
                viewTracker.attach(to: player, videoId: videoId)
                setupPlaybackObservers(player)
                player.play()
            } else {
                playbackError = "This video has no media file."
            }
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[VideoPlayer] Load failed: \(error)")
        }
        isLoading = false
    }

    private func setupPlaybackObservers(_ player: AVPlayer) {
        timeControlObserver = player.observe(\.timeControlStatus, options: [.initial, .new]) { observedPlayer, _ in
            DispatchQueue.main.async {
                switch observedPlayer.timeControlStatus {
                case .playing:
                    isBuffering = false
                    playbackError = nil
                case .waitingToPlayAtSpecifiedRate:
                    isBuffering = true
                default:
                    isBuffering = false
                }
            }
        }
        playbackItemObserver = player.currentItem?.observe(\.status, options: [.new]) { item, _ in
            DispatchQueue.main.async {
                if item.status == .failed {
                    isBuffering = false
                    playbackError = item.error?.localizedDescription ?? "Video playback failed."
                    NSLog("[VideoPlayer] Playback failed: \(String(describing: item.error))")
                }
            }
        }
    }

    private func toggleLike() async {
        do {
            if liked {
                _ = try await APIClient.shared.unlikeVideo(videoId: videoId)
                liked = false
                likeCount = max(0, likeCount - 1)
            } else {
                _ = try await APIClient.shared.likeVideo(videoId: videoId)
                liked = true
                likeCount += 1
            }
        } catch {
            NSLog("[VideoPlayer] Like failed: \(error)")
        }
    }
}

extension VideoDetails {
    var createdAtDate: Date? {
        guard let createdAt else { return nil }
        return ISO8601DateFormatter().date(from: createdAt)
    }
}

/// Accumulates watched seconds and posts them to /player/track-view
/// every 10 seconds, and on pause/disappear (matches the web player).
@MainActor
final class ViewTracker {
    private var accumulated: Double = 0
    private var lastReport: Double = 0
    private var observer: Any?
    private weak var player: AVPlayer?
    private var videoId: Int?

    func attach(to player: AVPlayer, videoId: Int) {
        detach()
        self.player = player
        self.videoId = videoId
        accumulated = 0
        lastReport = 0
        observer = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 1),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            self.onTick(time)
        }
    }

    func detach() {
        if let observer, let player {
            player.removeTimeObserver(observer)
        }
        observer = nil
        player = nil
    }

    private func onTick(_ time: CMTime) {
        let seconds = time.seconds
        guard seconds > 0 else { return }
        let delta = seconds - lastReport
        if delta > 0, delta < 5 {
            accumulated += delta
            if accumulated >= 10 {
                report()
            }
        }
        lastReport = seconds
    }

    func flush(videoId: Int? = nil) {
        guard accumulated > 0, let target = videoId ?? self.videoId else { return }
        let value = accumulated
        accumulated = 0
        Task {
            do {
                _ = try await APIClient.shared.trackView(videoId: target, secondsWatched: value)
                NSLog("[ViewTracker] Reported \(value)s for video \(target)")
            } catch {
                NSLog("[ViewTracker] Report failed: \(error)")
            }
        }
    }

    private func report() {
        flush()
    }
}
