import Foundation

@MainActor
class UserStore: ObservableObject {
    static let shared = UserStore()

    @Published var user: UserMe?
    @Published var plans: BillingPlansResponse?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private init() {}

    var studioAccess: Bool { user?.studioAccess ?? false }
    var generationSeconds: Int { user?.generationSeconds ?? 0 }
    var dailyFreeRemaining: Int { user?.dailyFreeVideo.remainingSeconds ?? 0 }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        do {
            let user = try await APIClient.shared.fetchUserMe()
            self.user = user
            if plans == nil {
                plans = try? await APIClient.shared.fetchBillingPlans()
            }
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[UserStore] Refresh failed: \(error)")
        }
        isLoading = false
    }

    func refreshPlans() async {
        plans = try? await APIClient.shared.fetchBillingPlans()
    }

    func clear() {
        user = nil
        plans = nil
        errorMessage = nil
    }
}
