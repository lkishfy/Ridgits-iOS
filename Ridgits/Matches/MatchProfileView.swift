import SwiftUI
import FirebaseAuth

struct MatchProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var pokeInbox: RidgitsPokeInbox
    @EnvironmentObject private var messagingViewModel: MessagingViewModel

    let match: RidgitsMatch
    let onMessage: () -> Void
    let onPoke: () -> Void
    var onUnpoke: () -> Void = {}

    @State private var profile: RidgitsUserProfile?
    @State private var compatibility = RidgitsCompatibility.empty
    @State private var isLoadingProfile = true
    @State private var viewerHasCompletedQuiz = false
    @State private var unlockedSocialInfo: RidgitsSocialInfo?

    private var sentPoke: Bool {
        pokeInbox.sentPokeIdsByUser[match.userId] != nil
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                heroSection
                if !displayQuizBadges.isEmpty {
                    ProfileQuizBadgesSection(badges: displayQuizBadges)
                }
                if RidgitsFeatureFlags.compatibilityEnabled {
                    compatibilitySection
                }
                aboutSection
                detailsSection
                if !displayAspirations.isEmpty {
                    aspirationsSection
                }
                socialInfoSection
                actionButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .ridgitsFloatingTabBarPadding()
        }
        .background(RidgitsColors.feedBackground)
        .navigationTitle(match.displayFirstName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadProfile()
            await messagingViewModel.prefetchConversationStatus(for: [match.userId])
        }
    }

    private var displayAbout: String {
        let raw = profile?.about ?? match.about ?? ""
        return RidgitsDisplaySanitize.sanitizeBio(raw)
    }

    private var displayInterests: [String] {
        profile?.interests ?? []
    }

    private var displayAspirations: String {
        profile?.aspirations ?? ""
    }

    private var displayQuizBadges: [RidgitsQuizBadge] {
        profile?.completedQuizBadges ?? []
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            RidgitsCachedProfileImage(remoteURL: match.image.isEmpty ? nil : match.image) {
                RidgitsColors.border
            }
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
            .ridgitsProfilePhotoVerifiedOverlay(
                show: match.isProfilePhotoVerified || (profile?.profilePhotoVerified == true),
                size: 28
            )

            HStack(spacing: 8) {
                Text(match.displayFirstName)
                    .font(RidgitsTypography.headline(22))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                RidgitsProfileTrustBadges(
                    subscriptionTier: match.subscriptionTier,
                    profilePhotoVerified: match.isProfilePhotoVerified || (profile?.profilePhotoVerified == true),
                    showPhotoVerified: false,
                    badgeSize: 18
                )
                Spacer(minLength: 0)
                if RidgitsFeatureFlags.compatibilityEnabled {
                    RidgitsCompatibilityBadge(percent: compatibility.overall)
                }
            }

        }
    }

    private var compatibilitySection: some View {
        RidgitsDashboardCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Compatibility")
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)

                dimensionRow("Communication", compatibility.communication)
                dimensionRow("Relational Depth", compatibility.intimacy)
                dimensionRow("Values", compatibility.values)
                dimensionRow("Social", compatibility.social)
                dimensionRow("Life Direction", compatibility.commitment)
            }
            .padding(16)
        }
    }

    private var aboutSection: some View {
        Group {
            if isLoadingProfile {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if !displayAbout.isEmpty {
                RidgitsStatementCard(label: "About \(match.displayFirstName)", text: displayAbout)
            }
        }
    }

    private var aspirationsSection: some View {
        RidgitsStatementCard(label: "What \(match.displayFirstName) is working toward", text: displayAspirations)
    }

    private struct ProfileDetail: Identifiable {
        let id: String
        let systemImage: String
        let title: String
        var detail: String? = nil
    }

    private var profileDetails: [ProfileDetail] {
        var rows: [ProfileDetail] = []
        if let age = profile?.age, age > 0 {
            rows.append(ProfileDetail(id: "age", systemImage: "birthday.cake", title: "\(age)"))
        }
        // Distance only: the city is not shown.
        if let miles = match.distanceMiles {
            rows.append(ProfileDetail(
                id: "distance",
                systemImage: "mappin.and.ellipse",
                title: String(format: "%.0f mi away", miles)
            ))
        }
        return rows
    }

    /// Facts about the person as an icon list, with interests as the last row.
    @ViewBuilder
    private var detailsSection: some View {
        let rows = profileDetails
        if !rows.isEmpty || !displayInterests.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { RidgitsSectionDivider() }
                    RidgitsDetailRow(systemImage: row.systemImage, title: row.title, detail: row.detail)
                }
                if !displayInterests.isEmpty {
                    if !rows.isEmpty { RidgitsSectionDivider() }
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .frame(width: 24, height: 30)
                            .accessibilityHidden(true)
                        FlowLayout(spacing: 8) {
                            ForEach(displayInterests, id: \.self) { interest in
                                Text(interest)
                                    .font(RidgitsTypography.label(13))
                                    .foregroundStyle(RidgitsColors.textHeadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(RidgitsColors.hoverSurface)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Interests: \(displayInterests.joined(separator: ", "))")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .background(RidgitsColors.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                    .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
        }
    }

    @ViewBuilder
    private var socialInfoSection: some View {
        if isLoadingProfile {
            EmptyView()
        } else if let unlockedSocialInfo, !unlockedSocialInfo.isEmpty {
            profileTextSection(title: "Social", body: unlockedSocialInfo.displayText)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                sectionBadge("Social")
                Text(
                    viewerHasCompletedQuiz
                        ? "Instagram and TikTok unlock when you both pass each other's Ridgit quiz."
                        : "Complete your Ridgits quiz, then pass each other's Ridgit quiz to unlock social handles."
                )
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var actionButtons: some View {
        Group {
            if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
                messagingActionButtons
            } else {
                pokeOnlyActionButtons
            }
        }
        .padding(.top, 4)
    }

    private var messagingActionButtons: some View {
        HStack(spacing: 10) {
            if let closedLabel = messagingViewModel.messagingClosedLabel(for: match) {
                Text(closedLabel)
                    .font(RidgitsTypography.label(14))
                    .foregroundStyle(RidgitsColors.textMuted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .overlay(
                        RoundedRectangle(cornerRadius: RidgitsRadius.md)
                            .stroke(RidgitsColors.border, lineWidth: 1)
                    )
                    .accessibilityLabel("Conversation \(closedLabel.lowercased())")
            } else {
                RidgitsPrimaryButton(title: "Message") {
                    onMessage()
                    dismiss()
                }
            }
            if !messagingViewModel.messagingIsExpired(for: match) {
                pokeActionButton
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var pokeOnlyActionButtons: some View {
        HStack(spacing: 10) {
            pokeActionButton
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var pokeActionButton: some View {
        if sentPoke {
            Button("Poked") {
                onUnpoke()
            }
            .font(RidgitsTypography.label(14))
            .foregroundStyle(RidgitsColors.textMuted)
            .padding(.horizontal, 24)
            .frame(height: 48)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.md)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
        } else {
            Button("Poke") {
                onPoke()
            }
            .font(RidgitsTypography.label(14))
            .foregroundStyle(RidgitsColors.textHeadline)
            .padding(.horizontal, 24)
            .frame(height: 48)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.md)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
        }
    }

    private func profileTextSection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionBadge(title)
            Text(body)
                .font(RidgitsTypography.body(14))
                .foregroundStyle(RidgitsColors.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func dimensionRow(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                Text("\(value)%")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .monospacedDigit()
            }

            Capsule()
                .fill(RidgitsColors.contextBar)
                .frame(maxWidth: .infinity)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(RidgitsColors.ctaBlack)
                            .frame(width: max(0, geo.size.width * CGFloat(value) / 100))
                    }
                }
                .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionBadge(_ title: String) -> some View {
        Text(title.uppercased())
            .font(RidgitsTypography.sectionLabel(11))
            .foregroundStyle(RidgitsColors.textSecondary)
            .tracking(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.sm)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
    }

    @MainActor
    private func loadProfile() async {
        isLoadingProfile = true
        defer { isLoadingProfile = false }

        compatibility = match.compatibility.withDerivedOverallIfNeeded()
        if !compatibility.hasScores,
           let uid = Auth.auth().currentUser?.uid,
           let calculated = await RidgitsQuizCompatibility.compatibilityBetween(
               currentUserId: uid,
               otherUserId: match.userId
           ) {
            compatibility = calculated
        }

        profile = await RidgitsFirebaseClient.shared.fetchPublicProfile(uid: match.userId)

        if let uid = Auth.auth().currentUser?.uid {
            viewerHasCompletedQuiz = (try? await RidgitsFirebaseClient.shared.isQuizCompleted(uid: uid)) == true
            if viewerHasCompletedQuiz {
                unlockedSocialInfo = await RidgitsFirebaseClient.shared.fetchUnlockedSocialInfo(
                    for: match.userId,
                    viewerUid: uid
                )
            }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
