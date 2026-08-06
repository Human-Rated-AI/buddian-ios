import Foundation

struct FeedResponse: Codable {
    let data: [FeedVideo]
    let nextCursor: Int?

    enum CodingKeys: String, CodingKey {
        case data
        case nextCursor = "next_cursor"
    }
}

struct FeedVideo: Codable, Identifiable {
    let videoId: Int
    let title: String
    let prompt: String
    let resultUrl: String?
    let thumbnailUrl: String?
    let createdAt: String?
    let creatorId: Int
    let likeCount: Int
    let liked: Bool

    enum CodingKeys: String, CodingKey {
        case title, prompt, liked
        case videoId = "video_id"
        case resultUrl = "result_url"
        case thumbnailUrl = "thumbnail_url"
        case createdAt = "created_at"
        case creatorId = "creator_id"
        case likeCount = "like_count"
    }

    var id: Int { videoId }

    var isMine: Bool {
        creatorId == SessionManager.shared.userID
    }
}

struct MyVideosResponse: Codable {
    let data: [MyVideo]
}

struct MyVideo: Codable, Identifiable {
    let videoId: Int
    let title: String
    let description: String
    let keywords: [String]
    let prompt: String
    let resultUrl: String?
    let thumbnailUrl: String?
    let deletedAt: String?
    let isDeleted: Bool
    let visibility: String
    let storedMediaType: String?
    let canUseLastFrame: Bool
    let aspectRatio: String?
    let requestedDurationSeconds: Int?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case title, description, keywords, prompt, visibility
        case videoId = "video_id"
        case resultUrl = "result_url"
        case thumbnailUrl = "thumbnail_url"
        case deletedAt = "deleted_at"
        case isDeleted = "is_deleted"
        case storedMediaType = "stored_media_type"
        case canUseLastFrame = "can_use_last_frame"
        case aspectRatio = "aspect_ratio"
        case requestedDurationSeconds = "requested_duration_seconds"
        case createdAt = "created_at"
    }

    var id: Int { videoId }

    var isPublic: Bool { visibility == "public" }

    var isVideo: Bool { storedMediaType == "video/mp4" }
}

struct VideoDetails: Codable {
    let videoId: Int
    let title: String
    let prompt: String?
    let resultUrl: String?
    let thumbnailUrl: String?
    let createdAt: String?
    let creatorId: Int
    let originalPrompt: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case title, prompt, description
        case videoId = "video_id"
        case resultUrl = "result_url"
        case thumbnailUrl = "thumbnail_url"
        case createdAt = "created_at"
        case creatorId = "creator_id"
        case originalPrompt = "original_prompt"
    }

    var id: Int { videoId }

    var isMine: Bool {
        creatorId == SessionManager.shared.userID
    }
}

struct TrackViewResponse: Codable {
    let status: String
    let secondsCounted: Double?
    let fiatEarnedUsd: Double?

    enum CodingKeys: String, CodingKey {
        case status
        case secondsCounted = "seconds_counted"
        case fiatEarnedUsd = "fiat_earned_usd"
    }
}
