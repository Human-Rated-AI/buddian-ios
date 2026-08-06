import Foundation

/// App-wide configuration.
///
/// RevenueCat: create an app in the RevenueCat dashboard and configure four
/// entitlements/products matching the Buddian product codes:
///   monthly ($14.99/month), semi_annual ($59.99/6 months),
///   annual ($99.99/year), extra_credits ($24.99 one-time)
/// The entitlements must be named exactly: monthly, semi_annual, annual, extra_credits.
enum AppConfig {
    /// RevenueCat public SDK key (appl_...). Read from the build setting
    /// REVENUECAT_PUBLIC_SDK_KEY (Buddian/Config.xcconfig — gitignored; CI
    /// injects it from the REVENUECAT_PUBLIC_SDK_KEY GitHub secret).
    /// See Buddian/Config.xcconfig.example. Public SDK keys are safe to embed
    /// in the app — the backend verifies every purchase via RevenueCat webhooks.
    static let revenueCatAPIKey: String = {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "RevenueCatAPIKey") as? String,
              !key.isEmpty else {
            NSLog("[Config] RevenueCatAPIKey missing from Info.plist — set REVENUECAT_PUBLIC_SDK_KEY in Config.xcconfig")
            return "appl_YOUR_REVENUECAT_PUBLIC_SDK_KEY"
        }
        return key
    }()

    static let apiBaseURL = URL(string: "https://api.buddian.com")!
}
