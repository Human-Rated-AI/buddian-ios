import Foundation

// MARK: - Billing & Account

extension APIClient {
    func fetchUserMe() async throws -> UserMe {
        try await get("/api/v1/users/me")
    }

    func fetchBillingPlans() async throws -> BillingPlansResponse {
        try await get("/api/v1/billing/plans")
    }
}
