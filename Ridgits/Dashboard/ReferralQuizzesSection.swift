import SwiftUI

struct ReferralQuizzesSection: View {
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @EnvironmentObject private var referralStore: RidgitsReferralStore

    let packProfile: RidgitsPackProfile
    let onSelectPack: (RidgitsArchetypePack) -> Void
    let onViewAnalysis: (RidgitsArchetypePack) -> Void

    private var referralsCompleted: Int {
        referralStore.referralProfile?.referralsCompleted ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Unlock with friends")
                    .font(RidgitsTypography.headline(22))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 6)

            ForEach(Array(RidgitsArchetypePack.referralCatalog.enumerated()), id: \.element.id) { index, pack in
                if index > 0 {
                    RidgitsSectionDivider().padding(.leading, 72)
                }
                row(for: pack)
            }
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func row(for pack: RidgitsArchetypePack) -> some View {
        let hasAccess = packProfile.hasAccess(
            to: pack,
            ownsBundle: false,
            membershipTier: ridgitsStore.membershipTier,
            referralsCompleted: referralsCompleted
        )

        if let result = packProfile.result(for: pack), hasAccess {
            QuizPackRow(
                icon: pack.icon,
                color: pack.iconColor,
                title: pack.title,
                detail: result.name,
                action: { onViewAnalysis(pack) }
            ) {
                QuizPackStatus(kind: .done)
            }
        } else {
            QuizPackRow(
                icon: pack.icon,
                color: pack.iconColor,
                title: pack.title,
                locked: !hasAccess,
                action: { onSelectPack(pack) }
            ) {
                if hasAccess {
                    QuizPackStatus(kind: .take)
                } else {
                    QuizPackStatus(kind: .locked(
                        RidgitsReferralLimits.referralsRequiredLabel(for: pack.referralSlot ?? 1)
                    ))
                }
            }
        }
    }
}

/// One quiz in a list on Home: icon, title, a line of detail, and its state on the right.
struct QuizPackRow<Trailing: View>: View {
    let icon: String
    /// The quiz's own colour, used flat for its icon tile.
    let color: Color
    let title: String
    /// One short line at most: your result, or what unlocks it. Descriptions live on the quiz itself.
    var detail: String? = nil
    var locked = false
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(color, in: RoundedRectangle(cornerRadius: 12))
                    .opacity(locked ? 0.55 : 1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(RidgitsTypography.headline(17))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.leading)
                    if let detail {
                        Text(detail)
                            .font(RidgitsTypography.body(14))
                            .lineLimit(1)
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                trailing()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }
}

/// Small status shown at the end of a quiz row.
struct QuizPackStatus: View {
    enum Kind {
        case take
        case locked(String)
        case done
    }

    let kind: Kind

    var body: some View {
        switch kind {
        case .take:
            RidgitsStatusPill(text: "Open", tone: .purple)
        case .locked(let text):
            RidgitsStatusPill(text: text, tone: .amber, systemImage: "lock.fill")
        case .done:
            RidgitsStatusPill(text: "Done", tone: .green, systemImage: "checkmark")
        }
    }
}

extension RidgitsArchetypePack {
    var iconColor: Color {
        Color(hex: gradientStart)
    }

    /// Each quiz has its own photograph, used on its card on Home and at the top of its sheets, so a
    /// quiz always looks the same wherever it appears. They follow the order the quizzes are listed
    /// in, and the first few are matched to their quiz by theme. Nil when there are more quizzes
    /// than photographs.
    var ambientImageName: String? {
        let images = [
            // Unlock with friends: First Spark, Slow Burn vs Fast Flame, Trust Timeline
            "AmbientPrism", "AmbientEmber", "AmbientStreet",
            // More archetypes
            "AmbientPortrait", "AmbientIris", "AmbientCity", "AmbientSilhouette", "AmbientGlow",
            "AmbientMotion", "AmbientMeadow", "AmbientSky", "AmbientBloom", "AmbientHaze",
        ]
        let all = RidgitsArchetypePack.referralCatalog + RidgitsArchetypePack.catalog
        guard let index = all.firstIndex(where: { $0.id == id }), index < images.count else { return nil }
        return images[index]
    }
}
