import Foundation

// MARK: - Feed, Videos, Likes, Dashboard

extension APIClient {
    func fetchFeed(limit: Int = 50, likedOnly: Bool = false, cursor: Int? = nil) async throws -> FeedResponse {
        var query = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        if likedOnly {
            query.append(URLQueryItem(name: "liked_only", value: "true"))
        }
        if let cursor {
            query.append(URLQueryItem(name: "cursor", value: "\(cursor)"))
        }
        return try await get("/api/v1/feed", query: query)
    }

    func fetchMyVideos() async throws -> MyVideosResponse {
        try await get("/api/v1/videos/me")
    }

    func fetchVideoDetails(videoId: Int) async throws -> VideoDetails {
        try await get("/api/v1/videos/\(videoId)/details")
    }

    func fetchVideoLastFrame(videoId: Int) async throws -> Data {
        try await rawData(path: "/api/v1/videos/\(videoId)/last-frame")
    }

    struct UpdateVideoRequest: Encodable {
        let title: String?
        let description: String?
        let visibility: String?

        enum CodingKeys: String, CodingKey {
            case title, description, visibility
        }
    }

    func updateVideo(videoId: Int, title: String? = nil, description: String? = nil, visibility: String? = nil) async throws -> StatusResponse {
        try await put("/api/v1/videos/\(videoId)", body: UpdateVideoRequest(title: title, description: description, visibility: visibility))
    }

    func deleteVideo(videoId: Int) async throws -> StatusResponse {
        try await delete("/api/v1/videos/\(videoId)")
    }

    func restoreVideo(videoId: Int) async throws -> StatusResponse {
        try await post("/api/v1/videos/\(videoId)/restore")
    }

    func permanentlyDeleteVideo(videoId: Int) async throws -> StatusResponse {
        try await delete("/api/v1/videos/\(videoId)/permanent")
    }

    struct LikeResponse: Codable {
        let status: String
    }

    func likeVideo(videoId: Int) async throws -> LikeResponse {
        try await post("/api/v1/videos/\(videoId)/like")
    }

    func unlikeVideo(videoId: Int) async throws -> LikeResponse {
        try await delete("/api/v1/videos/\(videoId)/like")
    }

    struct TrackViewRequest: Encodable {
        let videoId: Int
        let secondsWatched: Double

        enum CodingKeys: String, CodingKey {
            case videoId = "video_id"
            case secondsWatched = "seconds_watched"
        }
    }

    func trackView(videoId: Int, secondsWatched: Double) async throws -> TrackViewResponse {
        try await post("/api/v1/player/track-view", body: TrackViewRequest(videoId: videoId, secondsWatched: secondsWatched))
    }

    func fetchDashboard() async throws -> DashboardResponse {
        try await get("/api/v1/creator/dashboard")
    }
}
