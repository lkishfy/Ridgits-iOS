import Foundation

enum RidgitsSubscriptionTier: String, CaseIterable, Identifiable {
    case free
    case plus
    case premium
    case ultra
    /// Everything in Ultra, plus one Situationship Support call each month. The server stores
    /// it as the Ultra tier with an `ultimate` plan; inside the app it is its own tier.
    case ultimate

    var id: String { rawValue }

    var rank: Int {
        switch self {
        case .free: return 0
        case .plus: return 1
        case .premium: return 2
        case .ultra: return 3
        case .ultimate: return 4
        }
    }

    /// True for Ultra and anything above it, for features that Ultra unlocks.
    var includesUltra: Bool { rank >= RidgitsSubscriptionTier.ultra.rank }

    var displayName: String {
        switch self {
        case .free: return "Free"
        case .plus: return "Ridgits+"
        case .premium: return "Ridgits Premium"
        case .ultra: return "Ridgits Ultra"
        case .ultimate: return "Ridgits Ultimate"
        }
    }

    var badgeLabel: String? {
        switch self {
        case .plus: return "+ Badge"
        case .premium: return "Premium Badge"
        case .ultra: return "Ultra Badge"
        case .ultimate: return "Ultimate Badge"
        default: return nil
        }
    }

    /// The tier for what the server sends: a tier name, and for Ultimate a plan on top of Ultra.
    static func storedValue(tier: String?, plan: String?) -> String? {
        plan?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == RidgitsSubscriptionTier.ultimate.rawValue
            ? RidgitsSubscriptionTier.ultimate.rawValue
            : tier
    }

    static func from(stored value: String?) -> RidgitsSubscriptionTier {
        guard let value else { return .free }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let tier = RidgitsSubscriptionTier(rawValue: normalized) else { return .free }
        return tier
    }
}

enum RidgitsSubscriptionBilling: String, CaseIterable, Identifiable {
    case monthly
    case yearly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monthly: return "Monthly"
        case .yearly: return "Yearly"
        }
    }
}

struct RidgitsSubscriptionFeature: Identifiable {
    let id = UUID()
    let title: String
    let detail: String?
    let badgeTier: RidgitsSubscriptionTier?

    init(title: String, detail: String? = nil, badgeTier: RidgitsSubscriptionTier? = nil) {
        self.title = title
        self.detail = detail
        self.badgeTier = badgeTier
    }
}

enum RidgitsSubscriptionCatalog {
    /// App Store Connect subscription group ID for the "Yearly" group.
    static let appStoreSubscriptionGroupId = "22207786"
    /// Display name in App Store Connect (informational only).
    static let subscriptionGroupDisplayName = "Yearly"

    /// Paywall and new purchases use yearly only; monthly SKUs may still renew for existing subscribers.
    static let offersMonthlySubscriptions = false

    static let showsYearlySavingsBadges = false

    static var purchaseBillingOptions: [RidgitsSubscriptionBilling] {
        offersMonthlySubscriptions ? RidgitsSubscriptionBilling.allCases : [.yearly]
    }

    private static func nearbyFeature(for tier: RidgitsSubscriptionTier) -> RidgitsSubscriptionFeature {
        switch tier {
        case .plus:
            return RidgitsSubscriptionFeature(
                title: "10 mi",
                detail: "Ridgits+ unlocks nearby search from 10–150 miles"
            )
        case .premium:
            return RidgitsSubscriptionFeature(
                title: "Metro",
                detail: "Unlocks same-metro search (0 mi) plus 10–150 miles"
            )
        case .ultra, .ultimate:
            return RidgitsSubscriptionFeature(
                title: "Metro",
                detail: "Full 0–150 mile range including metro search"
            )
        default:
            return RidgitsSubscriptionFeature(title: "Nearby matches")
        }
    }

    private static let coreMembershipFeatures: [RidgitsSubscriptionFeature] = [
        RidgitsSubscriptionFeature(
            title: "Unlimited Quick Tools",
            detail: "Analyze Profile Photos, Analyze Messages, Compatibility Reports"
        ),
    ]

    private static func ridgitsFeature(for tier: RidgitsSubscriptionTier) -> RidgitsSubscriptionFeature {
        let count = maxRidgits(tier: tier, isMembershipActive: true)
        return RidgitsSubscriptionFeature(
            title: count == 1 ? "1 Ridgit" : "\(count) Ridgits",
            detail: "Custom quizzes that reveal your socials"
        )
    }

    private static func messagingFeature(for tier: RidgitsSubscriptionTier) -> RidgitsSubscriptionFeature {
        switch tier {
        case .plus, .premium, .ultra, .ultimate:
            return RidgitsSubscriptionFeature(
                title: "Message other users",
                detail: "Included with membership"
            )
        case .free:
            return RidgitsSubscriptionFeature(title: "Message other users")
        }
    }

    /// App Store Connect product IDs — yearly group ranked Plus → Premium → Ultra.
    static let productIds: [String: (tier: RidgitsSubscriptionTier, billing: RidgitsSubscriptionBilling)] = [
        RidgitsProductID.plusYearly: (.plus, .yearly),
        RidgitsProductID.premiumYearly: (.premium, .yearly),
        RidgitsProductID.ultraYearly: (.ultra, .yearly),
        RidgitsProductID.ultimateMonthly: (.ultimate, .monthly),
        // Legacy SKUs — existing subscribers only
        RidgitsProductID.plusMonthly: (.plus, .monthly),
        RidgitsProductID.plusYearlyLegacy: (.plus, .yearly),
        RidgitsProductID.premiumMonthly: (.premium, .monthly),
        RidgitsProductID.premiumYearlyLegacy: (.premium, .yearly),
        RidgitsProductID.ultraMonthly: (.ultra, .monthly),
        RidgitsProductID.ultraYearly99Legacy: (.ultra, .yearly),
        RidgitsProductID.ultraYearly149Legacy: (.ultra, .yearly),
    ]

    /// Products fetched from StoreKit for the paywall (yearly group only).
    static var storeKitSubscriptionProductIds: [String] {
        [
            RidgitsProductID.plusYearly,
            RidgitsProductID.premiumYearly,
            RidgitsProductID.ultraYearly,
            RidgitsProductID.ultimateMonthly,
        ]
    }

    static var allSubscriptionProductIds: [String] {
        Array(productIds.keys)
    }

    static func tier(for productId: String) -> RidgitsSubscriptionTier? {
        productIds[productId]?.tier
    }

    static func billing(for productId: String) -> RidgitsSubscriptionBilling? {
        productIds[productId]?.billing
    }

    static func productId(tier: RidgitsSubscriptionTier, billing: RidgitsSubscriptionBilling, ultraYearlyVariant: UltraYearlyVariant = .standard) -> String? {
        switch (tier, billing) {
        case (.plus, .monthly): return RidgitsProductID.plusMonthly
        case (.plus, .yearly): return RidgitsProductID.plusYearly
        case (.premium, .monthly): return RidgitsProductID.premiumMonthly
        case (.premium, .yearly): return RidgitsProductID.premiumYearly
        case (.ultra, .monthly): return RidgitsProductID.ultraMonthly
        case (.ultimate, _): return RidgitsProductID.ultimateMonthly
        case (.ultra, .yearly):
            if offersMonthlySubscriptions || ultraYearlyVariant == .standard {
                return RidgitsProductID.ultraYearly
            }
            return RidgitsProductID.ultraYearly149Legacy
        default: return nil
        }
    }

    enum UltraYearlyVariant {
        case standard
        case premium
    }

    private static func optionalMembershipBenefits(for tier: RidgitsSubscriptionTier) -> [RidgitsSubscriptionFeature] {
        var benefits: [RidgitsSubscriptionFeature] = []
        if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
            benefits.append(messagingFeature(for: tier))
        }
        if RidgitsFeatureFlags.quickToolsEnabled {
            benefits += coreMembershipFeatures
        }
        return benefits
    }

    static func features(for tier: RidgitsSubscriptionTier) -> [RidgitsSubscriptionFeature] {
        switch tier {
        case .free:
            return []
        case .plus:
            return [nearbyFeature(for: .plus), ridgitsFeature(for: .plus)]
                + optionalMembershipBenefits(for: .plus)
                + [RidgitsSubscriptionFeature(title: "Ridgits+ Badge", badgeTier: .plus)]
        case .premium:
            return [nearbyFeature(for: .premium), ridgitsFeature(for: .premium)]
                + optionalMembershipBenefits(for: .premium)
                + archetypeQuizFeatures(for: .premium)
                + [RidgitsSubscriptionFeature(title: "Premium Badge", badgeTier: .premium)]
        case .ultra:
            return [nearbyFeature(for: .ultra), ridgitsFeature(for: .ultra)]
                + optionalMembershipBenefits(for: .ultra)
                + archetypeQuizFeatures(for: .ultra)
                + [
                    RidgitsSubscriptionFeature(title: "Special access to new features"),
                    RidgitsSubscriptionFeature(title: "Ultra Badge", badgeTier: .ultra),
                ]
        case .ultimate:
            return [
                RidgitsSubscriptionFeature(
                    title: "1 Situationship Support call every month",
                    detail: "A 30-minute call with a real person, included each month (\(SupportSession.priceLabel) on its own)"
                ),
                RidgitsSubscriptionFeature(title: "Everything in Ultra"),
                nearbyFeature(for: .ultimate),
                ridgitsFeature(for: .ultimate),
            ]
                + optionalMembershipBenefits(for: .ultimate)
                + archetypeQuizFeatures(for: .ultimate)
                + [
                    RidgitsSubscriptionFeature(title: "Special access to new features"),
                    RidgitsSubscriptionFeature(title: "Ultimate Badge", badgeTier: .ultimate),
                ]
        }
    }

    /// How a tier is billed when bought new. Ultimate is monthly; the others are yearly.
    static func purchaseBilling(for tier: RidgitsSubscriptionTier) -> RidgitsSubscriptionBilling {
        tier == .ultimate ? .monthly : .yearly
    }

    private static func archetypeQuizFeatures(for tier: RidgitsSubscriptionTier) -> [RidgitsSubscriptionFeature] {
        switch tier {
        case .free, .plus:
            return []
        case .premium:
            let count = premiumArchetypePackCount
            return [
                RidgitsSubscriptionFeature(
                    title: "Additional archetype quizzes",
                    detail: "\(count) personality quizzes included with Premium"
                ),
            ]
        case .ultra, .ultimate:
            let premiumCount = premiumArchetypePackCount
            let exclusiveCount = ultraExclusiveArchetypePackCount
            return [
                RidgitsSubscriptionFeature(
                    title: "Additional archetype quizzes",
                    detail: "\(premiumCount) personality quizzes included with Premium"
                ),
                RidgitsSubscriptionFeature(
                    title: "Exclusive archetype quizzes",
                    detail: "\(exclusiveCount) Ultra-only quizzes"
                ),
            ]
        }
    }

    private static var premiumArchetypePackCount: Int {
        RidgitsArchetypePack.catalog.filter { !$0.isFree && !$0.isReferralOnly && !$0.ultraOnly }.count
    }

    private static var ultraExclusiveArchetypePackCount: Int {
        RidgitsArchetypePack.catalog.filter(\.ultraOnly).count
    }

    static func fallbackPrice(
        tier: RidgitsSubscriptionTier,
        billing: RidgitsSubscriptionBilling,
        ultraYearlyVariant: UltraYearlyVariant = .standard
    ) -> String {
        switch (tier, billing) {
        case (.plus, .monthly): return "$9.99"
        case (.plus, .yearly): return "$29.99"
        case (.premium, .monthly): return "$12.99"
        case (.premium, .yearly): return "$49.99"
        case (.ultra, .monthly): return "$19.99"
        case (.ultimate, _): return "$79.99"
        case (.ultra, .yearly):
            return ultraYearlyVariant == .premium ? "$149" : "$69.99"
        default: return ""
        }
    }

    static func yearlyMonthlyEquivalent(
        for tier: RidgitsSubscriptionTier,
        ultraYearlyVariant: UltraYearlyVariant = .standard
    ) -> String {
        switch tier {
        case .plus: return "$2.50"
        case .premium: return "$4.17"
        case .ultra:
            return ultraYearlyVariant == .premium ? "$12.42" : "$5.83"
        default: return ""
        }
    }

    /// Percent saved vs paying monthly for 12 months (for yearly plan badge).
    static func yearlyDiscountBadge(for tier: RidgitsSubscriptionTier) -> String? {
        guard showsYearlySavingsBadges else { return nil }
        guard let percent = yearlyDiscountPercent(for: tier), percent > 0 else { return nil }
        return "Save \(percent)%"
    }

    static func yearlyDiscountPercent(for tier: RidgitsSubscriptionTier) -> Int? {
        let monthly: Double
        let yearly: Double
        switch tier {
        case .plus:
            monthly = 9.99
            yearly = 29.99
        case .premium:
            monthly = 12.99
            yearly = 49.99
        case .ultra:
            monthly = 19.99
            yearly = 69.99
        default:
            return nil
        }
        let annualizedMonthly = monthly * 12
        guard annualizedMonthly > yearly else { return nil }
        return Int(((annualizedMonthly - yearly) / annualizedMonthly * 100).rounded())
    }

    static func maxYearlyDiscountBadge() -> String? {
        guard showsYearlySavingsBadges else { return nil }
        let percents = [RidgitsSubscriptionTier.plus, .premium, .ultra]
            .compactMap { yearlyDiscountPercent(for: $0) }
        guard let maxPercent = percents.max(), maxPercent > 0 else { return nil }
        return "Save up to \(maxPercent)%"
    }

    static func canUpgrade(from current: RidgitsSubscriptionTier, to target: RidgitsSubscriptionTier, isActive: Bool) -> Bool {
        guard isActive else { return true }
        if current == .free { return true }
        return target.rank > current.rank
    }

    /// Max active custom Ridgits by membership tier.
    static func maxRidgits(tier: RidgitsSubscriptionTier, isMembershipActive: Bool) -> Int {
        guard isMembershipActive else { return 1 }
        switch tier {
        case .free: return 1
        case .plus: return 2
        case .premium: return 3
        case .ultra, .ultimate: return 5
        }
    }

    static func ridgitLimitPaywallTier(current: RidgitsSubscriptionTier, isMembershipActive: Bool) -> RidgitsSubscriptionTier {
        if !isMembershipActive { return .plus }
        switch current {
        case .free, .plus: return .premium
        case .premium: return .ultra
        case .ultra: return .ultra
        case .ultimate: return .ultimate
        }
    }
}
