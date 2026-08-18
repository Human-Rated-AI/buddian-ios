import SwiftUI

/// Simplified Studio — video library: watch, rename, public/private toggle,
/// soft-delete/restore/permanent delete. (The web's full non-destructive
/// editor is not ported to iOS.)
struct StudioView: View {
    @ObservedObject var userStore = UserStore.shared

    @State private var videos: [MyVideo] = []
    @State private var searchText = ""
    @State private var filter: VisibilityFilter = .all
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedVideo: MyVideo?
    @State private var showPurchases = false

    enum VisibilityFilter: String, CaseIterable {
        case all = "All"
        case publicVideos = "Public"
        case privateVideos = "Private"
    }

    var body: some View {
        NavigationStack {
            Group {
                if userStore.user == nil && userStore.isLoading {
                    ProgressView("Loading...")
                } else if !userStore.studioAccess {
                    PurchaseGateView { showPurchases = true }
                } else if videos.isEmpty && isLoading {
                    ProgressView("Loading videos...")
                } else if videos.isEmpty {
                    EmptyStateView(
                        icon: "film.stack",
                        title: "No videos yet",
                        message: "Create your first video to see it here."
                    )
                } else {
                    List(filteredVideos) { video in
                        StudioVideoRow(video: video) {
                            selectedVideo = video
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Studio")
            .searchable(text: $searchText, prompt: "Search your videos...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Visibility", selection: $filter) {
                            ForEach(VisibilityFilter.allCases, id: \.self) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .refreshable { await load() }
            .sheet(item: $selectedVideo) { video in
                StudioVideoDetailView(video: video) {
                    Task { await load() }
                }
            }
            .sheet(isPresented: $showPurchases) {
                ProfileView(initialTab: .purchases)
            }
            .task { await load() }
        }
    }

    private var filteredVideos: [MyVideo] {
        var result = videos
        if !searchText.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
                    || $0.prompt.localizedCaseInsensitiveContains(searchText)
            }
        }
        switch filter {
        case .all: break
        case .publicVideos: result = result.filter { $0.isPublic }
        case .privateVideos: result = result.filter { !$0.isPublic }
        }
        return result
    }

    private func load() async {
        if userStore.user == nil {
            await userStore.refresh()
        }
        isLoading = true
        errorMessage = nil
        do {
            let response = try await APIClient.shared.fetchMyVideos()
            videos = response.data
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[Studio] Load failed: \(error)")
        }
        isLoading = false
    }
}

private struct StudioVideoRow: View {
    let video: MyVideo
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 4) {
                    Text(video.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    HStack {
                        Text("#\(video.videoId)")
                        Text("·")
                        if let date = video.createdAtDate {
                            Text(date, style: .date)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text(video.isPublic ? "Public" : "Private")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(video.isPublic ? .green.opacity(0.15) : .secondary.opacity(0.15))
                            .clipShape(Capsule())
                        if video.isDeleted {
                            Text("DELETED")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.red.opacity(0.15))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let url = video.thumbnailURL ?? video.resultURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    Rectangle().fill(.quaternary)
                        .overlay { Image(systemName: "video").foregroundStyle(.secondary) }
                }
            }
            .frame(width: 90, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            Rectangle()
                .fill(.quaternary)
                .frame(width: 90, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { Image(systemName: "video").foregroundStyle(.secondary) }
        }
    }
}

private struct StudioVideoDetailView: View {
    let video: MyVideo
    let onChanged: () -> Void

    @State private var title: String
    @State private var isShowingRename = false
    @State private var isWorking = false
    @State private var confirmation: Confirmation?

    enum Confirmation: Identifiable {
        case delete
        case permanentDelete

        var id: Int {
            switch self {
            case .delete: return 1
            case .permanentDelete: return 2
            }
        }
    }

    @Environment(\.dismiss) private var dismiss

    init(video: MyVideo, onChanged: @escaping () -> Void) {
        self.video = video
        self.onChanged = onChanged
        _title = State(initialValue: video.title)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    videoPreview

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Title")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Text(title)
                                .font(.body)
                            Spacer()
                            Button("Edit") { isShowingRename = true }
                                .font(.subheadline)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Prompt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(video.prompt)
                            .font(.body)
                    }

                    Divider()

                    HStack {
                        Button {
                            Task { await toggleVisibility() }
                        } label: {
                            Label(video.isPublic ? "Make Private" : "Make Public",
                                  systemImage: video.isPublic ? "lock" : "globe")
                        }
                        .disabled(isWorking)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .navigationTitle("Video #\(video.videoId)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if video.isDeleted {
                        Menu {
                            Button("Restore", systemImage: "arrow.uturn.backward") {
                                Task { await restore() }
                            }
                            Button("Delete permanently", systemImage: "trash", role: .destructive) {
                                confirmation = .permanentDelete
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    } else {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            confirmation = .delete
                        }
                    }
                }
            }
            .alert("Rename", isPresented: $isShowingRename) {
                TextField("Title", text: $title)
                Button("Save") { Task { await rename() } }
                Button("Cancel", role: .cancel) { title = video.title }
            } message: {
                Text("Update the title of your video.")
            }
            .confirmationDialog("", isPresented: Binding(
                get: { confirmation != nil },
                set: { if !$0 { confirmation = nil } }
            ), titleVisibility: .hidden) {
                switch confirmation {
                case .delete:
                    Button("Move to Deleted", role: .destructive) { Task { await softDelete() } }
                case .permanentDelete:
                    Button("Delete Forever", role: .destructive) { Task { await permanentDelete() } }
                case nil:
                    EmptyView()
                }
            } message: {
                switch confirmation {
                case .delete:
                    Text("Move video #\(video.videoId) to deleted? You can restore it later.")
                case .permanentDelete:
                    Text("This removes its database record and stored media and cannot be undone.")
                case nil:
                    Text("")
                }
            }
        }
    }

    @ViewBuilder
    private var videoPreview: some View {
        if video.isVideo, let url = video.resultURL {
            VideoPlayerView(videoId: video.videoId, initialTitle: video.title)
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else if let url = video.thumbnailURL ?? video.resultURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                default:
                    Rectangle().fill(.quaternary).frame(height: 220)
                }
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func toggleVisibility() async {
        isWorking = true
        let newVisibility = video.isPublic ? "private" : "public"
        do {
            _ = try await APIClient.shared.updateVideo(videoId: video.videoId, visibility: newVisibility)
            onChanged()
        } catch {
            NSLog("[Studio] Visibility failed: \(error)")
        }
        isWorking = false
    }

    private func rename() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.updateVideo(videoId: video.videoId, title: title)
            onChanged()
        } catch {
            NSLog("[Studio] Rename failed: \(error)")
        }
        isWorking = false
    }

    private func softDelete() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.deleteVideo(videoId: video.videoId)
            onChanged()
        } catch {
            NSLog("[Studio] Delete failed: \(error)")
        }
        isWorking = false
    }

    private func restore() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.restoreVideo(videoId: video.videoId)
            onChanged()
        } catch {
            NSLog("[Studio] Restore failed: \(error)")
        }
        isWorking = false
    }

    private func permanentDelete() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.permanentlyDeleteVideo(videoId: video.videoId)
            onChanged()
            dismiss()
        } catch {
            NSLog("[Studio] Permanent delete failed: \(error)")
        }
        isWorking = false
    }
}

@MainActor
extension MyVideo {
    var createdAtDate: Date? {
        guard let createdAt else { return nil }
        return ISO8601DateFormatter().date(from: createdAt)
    }

    var resultURL: URL? {
        guard let resultUrl, !resultUrl.isEmpty else { return nil }
        return APIClient.resolvedURL(resultUrl)
    }
}

#Preview {
    StudioView()
}
