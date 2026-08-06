import Foundation

struct UserMe: Codable {
    let id: Int
    let email: String
    let isAdmin: Bool
    let studioAccess: Bool
    let studioAccessReason: String
    let generationSeconds: Int
    let generationBalance: GenerationBalance
    let fiatEarnedUsd: Double
    let dailyFreeVideo: DailyFreeVideo
    let purchases: [PurchaseRecord]
    let subscription: SubscriptionInfo?

    enum CodingKeys: String, CodingKey {
        case id, email
        case isAdmin = "is_admin"
        case studioAccess = "studio_access"
        case studioAccessReason = "studio_access_reason"
        case generationSeconds = "generation_seconds"
        case generationBalance = "generation_balance"
        case fiatEarnedUsd = "fiat_earned_usd"
        case dailyFreeVideo = "daily_free_video"
        case purchases
        case subscription
    }
}

struct GenerationBalance: Codable {
    let total: Int
    let subscription: Int
    let extra: Int
    let dailyFree: Int

    enum CodingKeys: String, CodingKey {
        case total, subscription, extra
        case dailyFree = "daily_free"
    }
}

struct DailyFreeVideo: Codable {
    let eligible: Bool
    let limitSeconds: Int
    let remainingSeconds: Int
    let day: String

    enum CodingKeys: String, CodingKey {
        case eligible
        case limitSeconds = "limit_seconds"
        case remainingSeconds = "remaining_seconds"
        case day
    }
}

struct PurchaseRecord: Codable, Identifiable {
    let id: Int
    let provider: String
    let productCode: String
    let status: String
    let externalReference: String?
    let amountUsd: Double
    let paidAt: String?
    let generationSecondsGranted: Int
    let subscriptionId: Int?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, provider, status
        case productCode = "product_code"
        case externalReference = "external_reference"
        case amountUsd = "amount_usd"
        case paidAt = "paid_at"
        case generationSecondsGranted = "generation_seconds_granted"
        case subscriptionId = "subscription_id"
        case createdAt = "created_at"
    }

    var paidAtDate: Date? {
        guard let paidAt else { return nil }
        return ISO8601DateFormatter().date(from: paidAt)
    }
}

struct SubscriptionInfo: Codable {
    let tier: String?
    let status: String?
    let active: Bool
    let expiresAt: String?
    let generationSecondsGranted: Int

    enum CodingKeys: String, CodingKey {
        case tier, status, active
        case expiresAt = "expires_at"
        case generationSecondsGranted = "generation_seconds_granted"
    }

    var expiresAtDate: Date? {
        guard let expiresAt else { return nil }
        return ISO8601DateFormatter().date(from: expiresAt)
    }
}
