import Foundation

struct DashboardResponse: Codable {
    let totals: DashboardTotals
    let today: DashboardToday
    let daily: [DashboardDay]
    let videos: [DashboardVideo]

    enum CodingKeys: String, CodingKey {
        case totals, today, daily, videos
    }
}

struct DashboardTotals: Codable {
    let fiatEarnedUsd: Double
    let secondsWatched: Double
    let views: Int
    let uniqueViewers: Int
    let videoCount: Int

    enum CodingKeys: String, CodingKey {
        case views
        case fiatEarnedUsd = "fiat_earned_usd"
        case secondsWatched = "seconds_watched"
        case uniqueViewers = "unique_viewers"
        case videoCount = "video_count"
    }
}

struct DashboardToday: Codable {
    let earnedUsd: Double
    let secondsWatched: Double
    let views: Int

    enum CodingKeys: String, CodingKey {
        case views
        case earnedUsd = "earned_usd"
        case secondsWatched = "seconds_watched"
    }
}

struct DashboardDay: Codable, Identifiable {
    let date: String
    let earnedUsd: Double
    let secondsWatched: Double
    let views: Int

    enum CodingKeys: String, CodingKey {
        case date, views
        case earnedUsd = "earned_usd"
        case secondsWatched = "seconds_watched"
    }

    var id: String { date }

    var dateValue: Date? {
        ISO8601DateFormatter().date(from: date)
            ?? DateFormatter.buddianDate.date(from: date)
    }
}

struct DashboardVideo: Codable, Identifiable {
    let videoId: Int
    let title: String
    let thumbnailUrl: String?
    let resultUrl: String?
    let views: Int
    let secondsWatched: Double
    let fiatEarnedUsd: Double

    enum CodingKeys: String, CodingKey {
        case title, views
        case videoId = "video_id"
        case thumbnailUrl = "thumbnail_url"
        case resultUrl = "result_url"
        case secondsWatched = "seconds_watched"
        case fiatEarnedUsd = "fiat_earned_usd"
    }

    var id: Int { videoId }
}

extension DateFormatter {
    static let buddianDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        return formatter
    }()
}
