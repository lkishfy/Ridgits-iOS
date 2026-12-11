import SwiftUI
import StoreKit

struct SubscriptionPaywallView: View {
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @Environment(\.dismiss) private var dismiss

    /// When set, only this tier is shown (e.g. Ridgits+ upsell from messaging or quick tools).
    var highlightTier: RidgitsSubscriptionTier?
    var headline: String?
    var subheadline: String?
    /// Custom drag handle for sheet presentations only; hidden when pushed from Profile.
    var showsDragIndicator: Bool

    @State private var ultraYearlyVariant: RidgitsSubscriptionCatalog.UltraYearlyVariant = .standard
    @State private var selectedBilling: RidgitsSubscriptionBilling = .yearly
    @State private var showManageSubscriptionSheet = false
    @State private var membershipTierAtOpen: RidgitsSubscriptionTier?

    private let tiers: [RidgitsSubscriptionTier] = [.plus, .premium, .ultra, .ultimate]
    private var billing: RidgitsSubscriptionBilling { .yearly }

    private var displayedTiers: [RidgitsSubscriptionTier] {
        if let highlightTier { return [highlightTier] }
        return tiers
    }

    init(
        preferredBilling _: RidgitsSubscriptionBilling = .yearly,
        highlightTier: RidgitsSubscriptionTier? = nil,
        headline: String? = nil,
        subheadline: String? = nil,
        showsDragIndicator: Bool = true
    ) {
        self.highlightTier = highlightTier
        self.headline = headline
        self.subheadline = subheadline
        self.showsDragIndicator = showsDragIndicator
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsDragIndicator {
                sheetDragIndicator
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    communityFundedNote
                    if RidgitsSubscriptionCatalog.offersMonthlySubscriptions {
                        billingToggle
                    }

                    ForEach(displayedTiers) { tier in
                        tierCard(tier)
                    }

                    if let error = ridgitsStore.purchaseError {
                        Text(error)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.destructive)
                    }

                    if let message = ridgitsStore.restoreStatusMessage {
                        Text(message)
                            .font(RidgitsTypography.caption(12))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }

                    Button {
                        Task { await ridgitsStore.restorePurchases() }
                    } label: {
                        HStack(spacing: 8) {
                            if ridgitsStore.isRestoring {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(ridgitsStore.isRestoring ? "Restoring…" : "Restore purchases")
                        }
                    }
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .disabled(ridgitsStore.isRestoring)

                    subscriptionLegalLinks
                }
                .padding(.horizontal, 16)
                .padding(.top, showsDragIndicator ? 0 : 12)
                .padding(.bottom, showsDragIndicator ? 32 : 16)
                .modifier(EmbeddedTabBarBottomPadding(enabled: !showsDragIndicator))
            }
        }
        .background(RidgitsColors.feedBackground)
        .modifier(SubscriptionPaywallSheetPresentation(showsDragIndicator: showsDragIndicator))
        .onAppear {
            membershipTierAtOpen = ridgitsStore.membershipTier
            RidgitsPosthog.capture("paywall_viewed", properties: ["paywall_type": "subscription"])
        }
        .task {
            await ridgitsStore.loadProducts()
        }
        .onChange(of: ridgitsStore.membershipTier) { _, _ in
            dismissIfUpgradedToHighlightedTier()
        }
        .onChange(of: ridgitsStore.isMembershipActive) { _, _ in
            dismissIfUpgradedToHighlightedTier()
        }
        .sheet(isPresented: $showManageSubscriptionSheet) {
            ManageSubscriptionSheet()
                .environmentObject(ridgitsStore)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var sheetDragIndicator: some View {
        Capsule()
            .fill(RidgitsColors.textMuted.opacity(0.35))
            .frame(width: 36, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
    }

    /// What you get, in white over a photograph.
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 70)
            Text(headline ?? "Choose your plan")
                .font(RidgitsFont.font(34, .regular))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            if let subheadline, !subheadline.isEmpty {
                Text(subheadline)
                    .font(RidgitsFont.font(16, .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            } else if !RidgitsSubscriptionCatalog.offersMonthlySubscriptions {
                Text(displayedTiers == [.ultimate] ? "Ridgits Ultimate is billed monthly." : "Plus, Premium and Ultra are billed yearly. Ultimate is billed monthly.")
                    .font(RidgitsFont.font(16, .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            Image("AmbientTennis")
                .resizable()
                .scaledToFill()
                .overlay(Color.black.opacity(0.25))
        }
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
    }

    /// Why Ridgits charges, in one line.
    private var communityFundedNote: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(RidgitsTile.ink, in: Circle())
                .accessibilityHidden(true)
            Text("No ads, no investors. Members keep Ridgits running.")
                .font(RidgitsTypography.body(15))
                .foregroundStyle(RidgitsColors.textHeadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .ridgitsHomeCard()
        .accessibilityElement(children: .combine)
    }

    private var billingToggle: some View {
        let yearlyBadge = RidgitsSubscriptionCatalog.maxYearlyDiscountBadge()

        return VStack(spacing: 6) {
            if let yearlyBadge {
                HStack(spacing: 0) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                    Text(yearlyBadge)
                        .font(RidgitsTypography.label(12))
                        .foregroundStyle(RidgitsTile.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RidgitsTile.stone)
                        .clipShape(Capsule())
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 0) {
                ForEach(RidgitsSubscriptionCatalog.purchaseBillingOptions) { period in
                    Button {
                        selectedBilling = period
                    } label: {
                        Text(period.label)
                            .font(RidgitsTypography.label(12))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .foregroundStyle(selectedBilling == period ? RidgitsColors.textHeadline : RidgitsColors.textSecondary)
                            .background(selectedBilling == period ? RidgitsColors.surface : RidgitsColors.hoverSurface)
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.md)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
    }

    private func tierCard(_ tier: RidgitsSubscriptionTier) -> some View {
        // Ultimate is sold monthly; the other plans follow the paywall's billing choice.
        let activeBilling: RidgitsSubscriptionBilling = tier == .ultimate
            ? .monthly
            : (RidgitsSubscriptionCatalog.offersMonthlySubscriptions ? selectedBilling : billing)
        let isCurrent = ridgitsStore.isMembershipActive && ridgitsStore.membershipTier == tier
        let canPurchase = ridgitsStore.canUpgrade(to: tier)
        let resolvedUltraVariant = tier == .ultra && activeBilling == .yearly ? ultraYearlyVariant : .standard
        let price = ridgitsStore.priceLine(
            tier: tier,
            billing: activeBilling,
            ultraYearlyVariant: resolvedUltraVariant
        )
        let usesYearlyMonthlyEquivalent = activeBilling == .yearly && tier != .free
        let displayPrice = usesYearlyMonthlyEquivalent
            ? RidgitsSubscriptionCatalog.yearlyMonthlyEquivalent(
                for: tier,
                ultraYearlyVariant: resolvedUltraVariant
            )
            : price
        let priceSuffix = activeBilling == .monthly || usesYearlyMonthlyEquivalent ? "/month" : "/year"
        let yearlyTotal = activeBilling == .yearly ? price : nil
        let yearlyDiscount = activeBilling == .yearly
            ? RidgitsSubscriptionCatalog.yearlyDiscountBadge(for: tier)
            : nil

        return RidgitsDashboardCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let yearlyDiscount {
                            Text(yearlyDiscount)
                                .font(RidgitsTypography.label(12))
                                .foregroundStyle(RidgitsTile.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(RidgitsTile.stone)
                                .clipShape(Capsule())
                        }
                        HStack(spacing: 8) {
                            RidgitsVerifiedBadge(tier: tier, size: 20)
                            Text(tier.displayName)
                                .font(RidgitsTypography.label(17))
                                .foregroundStyle(RidgitsColors.textHeadline)
                        }
                        .padding(.bottom, 6)
                        // The amount actually charged is the largest thing on the card.
                        if activeBilling == .yearly, let yearlyTotal, usesYearlyMonthlyEquivalent {
                            Text("\(yearlyTotal) a year")
                                .font(RidgitsFont.font(30, .regular))
                                .foregroundStyle(RidgitsColors.textHeadline)
                            Text("That's \(displayPrice) a month")
                                .font(RidgitsTypography.body(15))
                                .foregroundStyle(RidgitsColors.textSecondary)
                        } else {
                            Text("\(displayPrice) a \(priceSuffix == "/year" ? "year" : "month")")
                                .font(RidgitsFont.font(30, .regular))
                                .foregroundStyle(RidgitsColors.textHeadline)
                        }
                    }
                    Spacer()
                    if isCurrent {
                        Text("Your plan")
                            .font(RidgitsTypography.label(13))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RidgitsTile.ink, in: Capsule())
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(RidgitsSubscriptionCatalog.features(for: tier)) { feature in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(RidgitsColors.textHeadline)
                                .padding(.top, 4)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    if let badgeTier = feature.badgeTier {
                                        RidgitsVerifiedBadge(tier: badgeTier, size: 16)
                                    }
                                    Text(feature.title)
                                        .font(RidgitsTypography.body(16))
                                        .foregroundStyle(RidgitsColors.textHeadline)
                                }
                                if let detail = feature.detail {
                                    Text(detail)
                                        .font(RidgitsTypography.body(14))
                                        .foregroundStyle(RidgitsColors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }

                if tier == .ultra && activeBilling == .yearly && ridgitsStore.shouldShowUltraYearlyVariantPicker(isCurrentPlan: isCurrent) {
                    Picker("Ultra yearly", selection: $ultraYearlyVariant) {
                        Text(ridgitsStore.priceLine(tier: .ultra, billing: .yearly, ultraYearlyVariant: .standard) + "/yr")
                            .tag(RidgitsSubscriptionCatalog.UltraYearlyVariant.standard)
                        Text(ridgitsStore.priceLine(tier: .ultra, billing: .yearly, ultraYearlyVariant: .premium) + "/yr")
                            .tag(RidgitsSubscriptionCatalog.UltraYearlyVariant.premium)
                    }
                    .pickerStyle(.segmented)
                }

                if isCurrent {
                    Button {
                        showManageSubscriptionSheet = true
                    } label: {
                        Text("Manage plan")
                            .font(RidgitsFont.font(16, .medium))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RidgitsTile.stone, in: Capsule())
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                } else if canPurchase {
                    Button {
                        Task {
                            let success = await ridgitsStore.purchaseSubscription(
                                tier: tier,
                                billing: activeBilling,
                                ultraYearlyVariant: ultraYearlyVariant
                            )
                            await ridgitsStore.refreshAccessInBackground()
                            let subscriptionActive = success
                                || ridgitsStore.hasPlusMembership
                                || ridgitsStore.membershipTier.rank >= tier.rank
                            guard subscriptionActive else { return }
                            dismiss()
                        }
                    } label: {
                        Text(buttonTitle(for: tier))
                            .font(RidgitsFont.font(16, .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RidgitsTile.ink, in: Capsule())
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .disabled(ridgitsStore.isPurchasing)
                    .opacity(ridgitsStore.isPurchasing ? 0.5 : 1)
                }
            }
            .padding(18)
        }
    }

    private var subscriptionLegalLinks: some View {
        VStack(spacing: 8) {
            Text("Subscriptions auto-renew unless canceled at least 24 hours before the end of the current period. Manage or cancel in your Apple ID subscription settings.")
                .font(RidgitsTypography.caption(13))
                .foregroundStyle(RidgitsColors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                Link("Terms of Use (EULA)", destination: RidgitsAppLinks.terms)
                Link("Privacy Policy", destination: RidgitsAppLinks.privacy)
            }
            .font(RidgitsTypography.label(14))
            .foregroundStyle(RidgitsColors.textHeadline)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 4)
    }

    private func buttonTitle(for tier: RidgitsSubscriptionTier) -> String {
        switch tier {
        case .plus: return "Get Ridgits+"
        case .premium: return "Get Premium"
        case .ultra: return "Get Ultra"
        case .ultimate: return "Get Ultimate"
        default: return "Subscribe"
        }
    }

    private func dismissIfUpgradedToHighlightedTier() {
        guard let highlightTier else { return }
        guard let baseline = membershipTierAtOpen else { return }
        guard ridgitsStore.isMembershipActive else { return }
        let current = ridgitsStore.membershipTier
        guard current.rank > baseline.rank else { return }
        guard current.rank >= highlightTier.rank else { return }
        dismiss()
    }
}

private struct EmbeddedTabBarBottomPadding: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.ridgitsFloatingTabBarPadding()
        } else {
            content
        }
    }
}

private struct SubscriptionPaywallSheetPresentation: ViewModifier {
    let showsDragIndicator: Bool

    func body(content: Content) -> some View {
        if showsDragIndicator {
            content
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        } else {
            content
        }
    }
}

private struct ManageSubscriptionSheet: View {
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @Environment(\.dismiss) private var dismiss
    @State private var openError: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Manage your plan")
                    .font(RidgitsTypography.headline(22))
                    .foregroundStyle(RidgitsColors.textHeadline)

                if ridgitsStore.isMembershipActive {
                    HStack(spacing: 10) {
                        RidgitsVerifiedBadge(tier: ridgitsStore.membershipTier, size: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current plan")
                                .font(RidgitsTypography.caption(11))
                                .foregroundStyle(RidgitsColors.textMuted)
                            Text(ridgitsStore.membershipTier.displayName)
                                .font(RidgitsTypography.label(15))
                                .foregroundStyle(RidgitsColors.textHeadline)
                        }
                    }
                }

                Text("Ridgits subscriptions are billed through Apple. Change or cancel your plan in your Apple account, then return here and tap Restore purchases if Ridgits doesn't update right away.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)

                VStack(alignment: .leading, spacing: 12) {
                    instructionRow(
                        number: 1,
                        title: "Open Apple Subscriptions",
                        detail: "Use the button below to jump to your Ridgits subscription."
                    )
                    instructionRow(
                        number: 2,
                        title: "Change or cancel there",
                        detail: "Downgrades and cancellations take effect at the end of your billing period."
                    )
                    instructionRow(
                        number: 3,
                        title: "Upgrade in Ridgits",
                        detail: "To move to a higher tier, choose a plan on the previous screen instead."
                    )
                }

                if let openError {
                    Text(openError)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                RidgitsSquareButton(
                    title: ridgitsStore.isOpeningSubscriptionManagement
                        ? "Opening…"
                        : "Open Apple Subscriptions",
                    style: .filled
                ) {
                    Task {
                        openError = nil
                        let opened = await ridgitsStore.openSubscriptionManagement()
                        if opened {
                            dismiss()
                        } else {
                            openError = ridgitsStore.purchaseError
                        }
                    }
                }
                .disabled(ridgitsStore.isOpeningSubscriptionManagement)

                Button("Done") { dismiss() }
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .background(RidgitsColors.feedBackground)
    }

    private func instructionRow(number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(RidgitsTypography.label(12))
                .foregroundStyle(RidgitsColors.textHeadline)
                .frame(width: 24, height: 24)
                .background(RidgitsColors.hoverSurface)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(RidgitsTypography.label(14))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Text(detail)
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }
        }
    }
}
