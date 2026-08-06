import SwiftUI

/// Shared "Everyone can create" purchase gate shown when the user has no studio access.
struct PurchaseGateView: View {
    let onPurchase: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.accentColor)

                Text("Everyone can create")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Every account gets 1 free short video (up to 8 seconds) every day — no credits or card required. Subscriptions and Extra AI Credits unlock longer videos and a larger generation balance.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                PrimaryButton(title: "Plans and Extra AI Credits", action: onPurchase)
            }
            .padding(32)
        }
    }
}

#Preview {
    PurchaseGateView(onPurchase: {})
}
