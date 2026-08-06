import Foundation
import RevenueCat

/// Manages Apple In-App Purchases through RevenueCat.
///
/// RevenueCat verifies every App Store transaction and delivers purchase events
/// to the Buddian backend webhook (`POST /webhooks/revenuecat`), which activates
/// the subscription or Extra AI Credits. The app only needs to complete the
/// store purchase and refresh the account.
///
/// The Buddian RevenueCat App User ID is "buddian-{user_id}" so the webhook can
/// attribute the purchase to the right account.
@MainActor
class IAPManager: ObservableObject {
    static let shared = IAPManager()

    static let entitlementIDs = [
        "monthly",
        "semi_annual",
        "annual",
        "extra_credits",
    ]

    @Published var offerings: Offerings?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private init() {}

    /// Configures RevenueCat. Call once from the app entry point.
    func configure() {
        guard !AppConfig.revenueCatAPIKey.isEmpty,
              !AppConfig.revenueCatAPIKey.hasPrefix("appl_YOUR") else {
            NSLog("[IAP] RevenueCat API key not configured — set AppConfig.revenueCatAPIKey")
            return
        }
        Purchases.configure(withAPIKey: AppConfig.revenueCatAPIKey)
        if let userID = SessionManager.shared.userID {
            Task { await logIn(userID: userID) }
        }
        NSLog("[IAP] RevenueCat configured")
    }

    /// Associates the RevenueCat subscriber with the Buddian account id.
    func logIn(userID: Int) async {
        do {
            _ = try await Purchases.shared.logIn("buddian-\(userID)")
            NSLog("[IAP] Logged into RevenueCat as buddian-\(userID)")
        } catch {
            NSLog("[IAP] RevenueCat login failed: \(error)")
        }
    }

    func logOut() async {
        do {
            _ = try await Purchases.shared.logOut()
            NSLog("[IAP] Logged out of RevenueCat")
        } catch {
            NSLog("[IAP] RevenueCat logout failed: \(error)")
        }
    }

    func loadOfferings() async {
        guard !AppConfig.revenueCatAPIKey.isEmpty,
              !AppConfig.revenueCatAPIKey.hasPrefix("appl_YOUR") else {
            errorMessage = "RevenueCat API key not configured"
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            offerings = try await Purchases.shared.offerings()
            NSLog("[IAP] Loaded offerings")
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[IAP] Failed to load offerings: \(error)")
        }
        isLoading = false
    }

    /// Finds the package for a Buddian product code (monthly, semi_annual, annual, extra_credits).
    func package(forProductCode code: String) -> Package? {
        guard let offerings else { return nil }
        let packages = (offerings.current?.availablePackages ?? []) + (offerings.all.values.flatMap { $0.availablePackages })
        return packages.first { package in
            package.identifier == code
                || package.storeProduct.productIdentifier == "com.buddian.\(code)"
        }
    }

    func purchase(_ package: Package) async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled {
                isLoading = false
                throw IAPError.userCancelled
            }
            isLoading = false
            NSLog("[IAP] Purchase completed: \(package.identifier)")
            return result.customerInfo
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            NSLog("[IAP] Purchase failed: \(error)")
            throw error
        }
    }

    @discardableResult
    func restorePurchases() async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            isLoading = false
            NSLog("[IAP] Purchases restored")
            return customerInfo
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            NSLog("[IAP] Restore failed: \(error)")
            throw error
        }
    }

    var activeEntitlementIDs: [String] {
        guard let customerInfo = Purchases.shared.cachedCustomerInfo else { return [] }
        return Self.entitlementIDs.filter { customerInfo.entitlements[$0]?.isActive == true }
    }
}

enum IAPError: LocalizedError {
    case userCancelled

    var errorDescription: String? {
        switch self {
        case .userCancelled:
            return "Purchase cancelled"
        }
    }
}
