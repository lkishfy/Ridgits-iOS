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
                tile: pack.paletteTile,
                title: pack.title,
                detail: result.name,
                action: { onViewAnalysis(pack) }
            ) {
                QuizPackStatus(kind: .done)
            }
        } else {
            QuizPackRow(
                icon: pack.icon,
                tile: pack.paletteTile,
                title: pack.title,
                detail: hasAccess ? nil : RidgitsReferralLimits.referralsRequiredLabel(for: pack.referralSlot ?? 1),
                locked: !hasAccess,
                action: { onSelectPack(pack) }
            ) {
                if hasAccess {
                    QuizPackStatus(kind: .take)
                } else {
                    QuizPackStatus(kind: .done)
                }
            }
        }
    }
}

/// One quiz in a list on Home: icon, title, a line of detail, and its state on the right.
struct QuizPackRow<Trailing: View>: View {
    let icon: String
    /// Fill and icon colour for the tile, from the brand palette.
    let tile: (fill: Color, icon: Color)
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
                    .foregroundStyle(tile.icon)
                    .frame(width: 44, height: 44)
                    .background(tile.fill, in: RoundedRectangle(cornerRadius: 12))
                    .opacity(locked ? 0.55 : 1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(RidgitsTypography.headline(18))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.leading)
                    if let detail {
                        HStack(spacing: 5) {
                            if locked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            Text(detail)
                                .font(RidgitsTypography.body(14))
                                .lineLimit(1)
                        }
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
            Text("Take")
                .font(RidgitsTypography.label(14))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(RidgitsColors.ctaBlack, in: Capsule())
        case .locked(let text):
            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(text)
                    .font(RidgitsTypography.label(13))
            }
            .foregroundStyle(RidgitsColors.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
            .fixedSize()
        case .done:
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RidgitsColors.textMuted)
        }
    }
}

extension RidgitsArchetypePack {
    /// A palette tile chosen by the quiz's position, so each quiz keeps the same colour every time.
    var paletteTile: (fill: Color, icon: Color) {
        let all = RidgitsArchetypePack.referralCatalog + RidgitsArchetypePack.catalog
        return RidgitsPalette.tile(all.firstIndex(where: { $0.id == id }) ?? 0)
    }
}
