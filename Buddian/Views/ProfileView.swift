import SwiftUI

enum ProfileTab: String, CaseIterable {
    case account = "Account"
    case purchases = "Plan & Credits"
}

/// Profile — account info and billing.
///
/// Tab 1 (Account) mirrors the buddian.com profile: account details, generation
/// balance, free-video allowance, Studio access status.
/// Tab 2 (Plan & Credits) mirrors the buddian.com purchase modal: subscription
/// plans and Extra AI Credits sold through RevenueCat (Apple IAP), with
/// restore and purchase history.
struct ProfileView: View {
    @ObservedObject var userStore = UserStore.shared
    @StateObject private var iapManager = IAPManager.shared

    @State private var selectedTab: ProfileTab

    init(initialTab: ProfileTab = .account) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            Picker("Section", selection: $selectedTab) {
                ForEach(ProfileTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            Group {
                switch selectedTab {
                case .account:
                    accountSection
                case .purchases:
                    purchasesSection
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if userStore.user == nil {
                    await userStore.refresh()
                }
                if iapManager.offerings == nil {
                    await iapManager.loadOfferings()
                }
            }
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        Form {
            if let user = userStore.user {
                Section("Account") {
                    LabeledContent("Email", value: user.email)
                    LabeledContent("User ID", value: "#\(user.id)")
                }

                Section("Base Seconds") {
                    LabeledContent("Total balance", value: "\(user.generationBalance.total)")
                    LabeledContent("Subscription", value: "\(user.generationBalance.subscription)")
                    LabeledContent("Extra AI Credits", value: "\(user.generationBalance.extra)")
                    LabeledContent("Daily free", value: "\(user.generationBalance.dailyFree)")
                    if user.subscription?.active == true,
                       let tier = user.subscription?.tier,
                       let expiresAt = user.subscription?.expiresAtDate {
                        LabeledContent("Subscription", value: "\(tier) until \(expiresAt.formatted(date: .abbreviated, time: .omitted))")
                    }
                }

                Section {
                    NavigationLink {
                        DashboardView()
                    } label: {
                        LabeledContent("Earned", value: "$\(String(format: "%.2f", user.fiatEarnedUsd))")
                    }
                } header: {
                    Text("Revenue")
                } footer: {
                    Text("You earn from viewer watch time on your public videos.")
                }

                Section {
                    HStack {
                        Text("Studio access")
                        Spacer()
                        if user.studioAccess {
                            Label("Active", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        } else {
                            Text(user.studioAccessReason)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Studio")
                } footer: {
                    Text("Any purchase (or free daily credit) unlocks Studio.")
                }

                Section {
                    if let daily = user.dailyFreeVideo.remainingSeconds.optionalPositive {
                        Text("Free short video today: up to \(daily)s")
                    }
                }
            } else if userStore.isLoading {
                Section {
                    HStack {
                        ProgressView()
                        Text("Loading account...")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Section {
                    Label("Couldn't load account", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text(userStore.errorMessage ?? "Check your connection and try again.")
                }
                Section {
                    Button("Retry") {
                        Task { await userStore.refresh() }
                    }
                }
            }

            Section {
                Button("Log Out", role: .destructive) {
                    Task {
                        await iapManager.logOut()
                        SessionManager.shared.clearSession()
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .refreshable { await userStore.refresh() }
    }

    // MARK: - Purchases

    private var purchasesSection: some View {
        Form {
            if let promotion = userStore.plans?.promotion, promotion.active {
                Section {
                    Label("Promotion: \(promotion.allowanceMultiplier, specifier: "%.2f")x base seconds until \(promotion.throughDate ?? "soon")", systemImage: "sparkles")
                }
            }

            Section {
                ForEach(userStore.plans?.plans ?? []) { plan in
                    planRow(plan, isExtraCredits: false)
                }
                if let extra = userStore.plans?.extraCredits {
                    planRow(extra, isExtraCredits: true)
                }
            } header: {
                Text("Plans & Extra AI Credits")
            } footer: {
                Text("Purchases are processed by Apple. After checkout, your balance updates automatically.")
            }

            Section {
                Button {
                    Task { await restore() }
                } label: {
                    if iapManager.isLoading {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    } else {
                        Text("Restore Purchases")
                            .frame(maxWidth: .infinity)
                    }
                }
            } footer: {
                if !iapManager.activeEntitlementIDs.isEmpty {
                    Text("Active entitlements: \(iapManager.activeEntitlementIDs.joined(separator: ", "))")
                }
            }

            if let user = userStore.user, !user.purchases.isEmpty {
                Section("Purchase history") {
                    ForEach(user.purchases) { purchase in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(purchase.productCode)
                                    .font(.subheadline)
                                Text(purchase.paidAtDate?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("$\(String(format: "%.2f", purchase.amountUsd))")
                                .font(.subheadline)
                            if purchase.status == "completed" {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
        }
        .refreshable { await userStore.refresh() }
    }

    private func planRow(_ plan: BillingPlan, isExtraCredits: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(planTitle(plan))
                        .font(.headline)
                    if plan.promotionApplied {
                        Text("PROMO")
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(.yellow.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
                Text("\(plan.baseSeconds) base seconds")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(plan.displayPrice)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            buyButton(plan)
        }
    }

    private func buyButton(_ plan: BillingPlan) -> some View {
        Button {
            Task { await buy(plan) }
        } label: {
            if iapManager.isLoading {
                ProgressView()
            } else {
                Text("Buy")
                    .font(.subheadline)
                    .fontWeight(.semibold)
            }
        }
        .buttonStyle(.borderedProminent)
        .disabled(iapManager.isLoading)
    }

    private func planTitle(_ plan: BillingPlan) -> String {
        switch plan.productCode {
        case "monthly": return "Monthly"
        case "semi_annual": return "6 Months"
        case "annual": return "Annual"
        case "extra_credits": return "Extra AI Credits"
        default: return plan.productCode
        }
    }

    // MARK: - Actions

    private func buy(_ plan: BillingPlan) async {
        guard let package = iapManager.package(forProductCode: plan.productCode) else {
            NSLog("[Profile] No RevenueCat package found for \(plan.productCode)")
            await iapManager.loadOfferings()
            return
        }
        do {
            _ = try await iapManager.purchase(package)
            await userStore.refresh()
        } catch IAPError.userCancelled {
            NSLog("[Profile] Purchase cancelled by user")
        } catch {
            NSLog("[Profile] Purchase failed: \(error)")
        }
    }

    private func restore() async {
        do {
            _ = try await iapManager.restorePurchases()
            await userStore.refresh()
        } catch {
            NSLog("[Profile] Restore failed: \(error)")
        }
    }
}

extension Int {
    var optionalPositive: Int? {
        self > 0 ? self : nil
    }
}

#Preview {
    ProfileView()
}
