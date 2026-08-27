import SwiftUI

/// Bottom sheet when someone has no published Ridgit quiz yet.
struct NoQuizAvailableSheet: View {
    let match: RidgitsMatch
    var onViewProfile: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            sheetDragIndicator

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    profileHeader
                    emptyStateCard

                    VStack(spacing: 10) {
                        RidgitsPrimaryButton(title: "View profile", action: onViewProfile)
                        RidgitsSquareButton(title: "Not now", style: .ghost, action: onDismiss)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .safeAreaPadding(.bottom, 8)
            }
        }
        .background(RidgitsColors.feedBackground)
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }

    private var profileHeader: some View {
        VStack(spacing: 12) {
            RidgitsCachedProfileImage(remoteURL: match.image.isEmpty ? nil : match.image) {
                RidgitsColors.border
            }
            .frame(width: 88, height: 88)
            .clipShape(Circle())
            .overlay(Circle().stroke(RidgitsColors.border, lineWidth: 1))
            .ridgitsProfilePhotoVerifiedOverlay(show: match.isProfilePhotoVerified, size: 22)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Text(match.displayFirstName)
                        .font(RidgitsTypography.headline(22))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    RidgitsProfileTrustBadges(
                        subscriptionTier: match.subscriptionTier,
                        profilePhotoVerified: match.isProfilePhotoVerified,
                        showPhotoVerified: false,
                        badgeSize: 16
                    )
                    if RidgitsFeatureFlags.compatibilityEnabled {
                        RidgitsCompatibilityBadge(percent: match.compatibility.overall)
                    }
                }

                if let miles = match.distanceMiles {
                    Label {
                        Text(String(format: "%.0f mi away", miles))
                    } icon: {
                        Image(systemName: "location.fill")
                    }
                    .font(RidgitsTypography.caption(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
                } else if !match.location.isEmpty {
                    Label {
                        Text(match.location)
                    } icon: {
                        Image(systemName: "location.fill")
                    }
                    .font(RidgitsTypography.caption(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var emptyStateCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(RidgitsColors.forestGreen)
                .frame(width: 40, height: 40)
                .background(RidgitsColors.forestGreenLight)
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))

            VStack(alignment: .leading, spacing: 6) {
                Text("No Ridgits yet")
                    .font(RidgitsTypography.headline(16))
                    .foregroundStyle(RidgitsColors.textHeadline)

                Text("\(match.displayFirstName) hasn't published a Ridgit quiz. You can still view their profile — check back later to take their quiz.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RidgitsColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
    }

    private var sheetDragIndicator: some View {
        Capsule()
            .fill(RidgitsColors.textMuted.opacity(0.35))
            .frame(width: 36, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
    }
}
