import Foundation

struct BillingPlansResponse: Codable {
    let plans: [BillingPlan]
    let extraCredits: BillingPlan
    let promotion: PromotionInfo

    enum CodingKeys: String, CodingKey {
        case plans
        case extraCredits = "extra_credits"
        case promotion
    }

    var allProducts: [BillingPlan] {
        plans + [extraCredits]
    }
}

struct BillingPlan: Codable, Identifiable {
    let productCode: String
    let kind: String
    let priceUsd: String
    let baseSeconds: Int
    let days: Int?
    let promotionApplied: Bool
    let purchaseUrl: String
    let iosProductId: String?

    enum CodingKeys: String, CodingKey {
        case kind, days
        case productCode = "product_code"
        case priceUsd = "price_usd"
        case baseSeconds = "base_seconds"
        case promotionApplied = "promotion_applied"
        case purchaseUrl = "purchase_url"
        case iosProductId = "ios_product_id"
    }

    var id: String { productCode }

    var displayPrice: String {
        let value = Double(priceUsd) ?? 0
        if productCode == "extra_credits" {
            return String(format: "$%.2f", value)
        }
        switch productCode {
        case "monthly": return String(format: "$%.2f/month", value)
        case "semi_annual": return String(format: "$%.2f/6 months", value)
        case "annual": return String(format: "$%.2f/year", value)
        default: return String(format: "$%.2f", value)
        }
    }
}

struct PromotionInfo: Codable {
    let active: Bool
    let throughDate: String?
    let endsAt: String?
    let allowanceMultiplier: Double

    enum CodingKeys: String, CodingKey {
        case active
        case throughDate = "through_date"
        case endsAt = "ends_at"
        case allowanceMultiplier = "allowance_multiplier"
    }
}
