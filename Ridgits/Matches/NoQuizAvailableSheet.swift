import SwiftUI

/// Bottom sheet when someone has no published Ridgit quiz yet.
struct NoQuizAvailableSheet: View {
    let match: RidgitsMatch
    var onViewProfile: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            sheetDragIndicator

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    profileHeader
                    emptyStateCard

                    RidgitsPrimaryButton(title: "View profile", action: onViewProfile)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .safeAreaPadding(.bottom, 8)
            }
        }
        .background(RidgitsColors.feedBackground)
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
        // Let the server know, so this person can be told someone tried their quiz. A failure
        // here changes nothing the viewer sees.
        .task(id: match.userId) {
            try? await RidgitsAPIClient.shared.reportQuizInterest(toUserId: match.userId)
        }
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
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "puzzlepiece.extension")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(RidgitsColors.textHeadline)
                .frame(width: 44, height: 44)
                .background(RidgitsTile.stone, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("No Ridgit yet")
                    .font(RidgitsFont.font(17, .medium))
                    .foregroundStyle(RidgitsColors.textHeadline)

                Text("\(match.displayFirstName) hasn't made a quiz. Check back later.")
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .ridgitsHomeCard()
        .accessibilityElement(children: .combine)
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
