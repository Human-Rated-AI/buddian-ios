import SwiftUI

struct FeedView: View {
    @State private var videos: [FeedVideo] = []
    @State private var searchText = ""
    @State private var likedOnly = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedVideo: FeedVideo?

    var body: some View {
        NavigationStack {
            Group {
                if videos.isEmpty && isLoading {
                    ProgressView("Loading videos...")
                } else if videos.isEmpty {
                    EmptyStateView(
                        icon: "play.rectangle",
                        title: "No videos yet",
                        message: "Purchase a plan or Extra AI Credits and start creating to see videos here."
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            ForEach(filteredVideos) { video in
                                Button {
                                    selectedVideo = video
                                } label: {
                                    FeedVideoCard(video: video)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                    .refreshable { await load() }
                }
            }
            .navigationTitle("Feed")
            .searchable(text: $searchText, prompt: "Search videos...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        likedOnly.toggle()
                        Task { await load() }
                    } label: {
                        Label(likedOnly ? "Liked" : "All", systemImage: likedOnly ? "heart.fill" : "heart")
                            .foregroundStyle(likedOnly ? .red : Color.accentColor)
                    }
                }
            }
            .overlay {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .padding()
                }
            }
            .sheet(item: $selectedVideo) { video in
                VideoPlayerView(videoId: video.videoId, initialTitle: video.title)
            }
            .task { await load() }
        }
    }

    private var filteredVideos: [FeedVideo] {
        guard !searchText.isEmpty else { return videos }
        return videos.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.prompt.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let response: FeedResponse = try await APIClient.shared.fetchFeed(likedOnly: likedOnly)
            videos = response.data
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[Feed] Load failed: \(error)")
        }
        isLoading = false
    }
}

private struct FeedVideoCard: View {
    let video: FeedVideo

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnail
            Text(video.title)
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(2)
                .frame(height: 38, alignment: .topLeading)
                .foregroundStyle(.primary)
            HStack(alignment: .top) {
                Text("By #\(video.creatorId)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Label("\(video.likeCount)", systemImage: video.liked ? "heart.fill" : "heart")
                    .font(.caption)
                    .foregroundStyle(video.liked ? .red : .secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var thumbnail: some View {
        AsyncImage(url: thumbnailURL) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
            default:
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "video")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(height: 100)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var thumbnailURL: URL? {
        if let thumbnailUrl = video.thumbnailUrl, !thumbnailUrl.isEmpty {
            return APIClient.resolvedURL(thumbnailUrl)
        }
        if let resultUrl = video.resultUrl, video.isVideo == false {
            return APIClient.resolvedURL(resultUrl)
        }
        return nil
    }
}

extension FeedVideo {
    /// Result URLs on the API are served directly from api.buddian.com.
    var isVideo: Bool {
        let url = resultUrl ?? ""
        return url.hasSuffix(".mp4") || url.contains("/videos/") || url.lowercased().contains(".webm")
    }
}

#Preview {
    FeedView()
}
