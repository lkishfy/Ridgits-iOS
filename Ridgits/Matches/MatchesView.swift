import SwiftUI
import FirebaseAuth

struct MatchesView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @EnvironmentObject private var nearbyPresence: RidgitsNearbyPresenceService
    @EnvironmentObject private var pokeInbox: RidgitsPokeInbox
    @EnvironmentObject private var messagingViewModel: MessagingViewModel
    @ObservedObject var viewModel: MatchesViewModel
    @Binding var incomingPokeProfile: IncomingPokeProfile?
    var onOpenConversation: ((String, String?) -> Void)? = nil
    @State private var showSubscriptionPaywall = false
    @State private var subscriptionPaywallHighlight: RidgitsSubscriptionTier = .plus
    @State private var paywallMembershipTierAtOpen: RidgitsSubscriptionTier = .free
    @State private var paywallHeadline: String?
    @State private var paywallSubheadline: String?
    @State private var showPokePackPaywall = false
    @State private var showBirthYearPrompt = false
    @State private var composeMatch: RidgitsMatch?
    @State private var selectedMatch: RidgitsMatch?
    @State private var composeMessage = ""
    @State private var showCompatibilityFilter = false
    @State private var pokeConfirmMatch: RidgitsMatch?
    @State private var unpokeConfirmMatch: RidgitsMatch?
    @State private var messagingBlockedMessage: String?
    @State private var identityVerificationGate: IdentityVerificationMessagingGate?
    @State private var showProfilePhotoMatchAlert = false
    @State private var activeQuizRidgitId: String?
    @State private var quizLoadingMatch: RidgitsMatch?
    @State private var noQuizMatch: RidgitsMatch?
    /// Lets the filled segment slide between radii instead of jumping.
    @Namespace private var radiusSelection
    @State private var radiusTrackWidth: CGFloat = 0
    /// The finer 50–200 scale, opened by holding the 50 segment.
    @State private var showsFineRadius = false

    private var nearbyAccess: RidgitsNearbySearchAccess {
        RidgitsNearbySearchAccess.from(store: ridgitsStore)
    }

    var body: some View {
        applyMatchesAlerts(to: applyMatchesPresentation(to: matchesCore))
    }

    private var matchesCore: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                matchesHeader

                if nearbyPresence.isActive, nearbyPresence.nearbyPeerCount > 0 {
                    nearbyBluetoothBanner
                }
                if pokeInbox.unseenCount > 0 {
                    pokeInboxBanner
                }
                nearbySection
                RidgitsSectionHeader(title: "Top nationwide")
                paginatedMatchSection(
                    matches: viewModel.visibleNationwideMatches,
                    totalCount: viewModel.nationwideMatches.count,
                    canLoadMore: viewModel.canLoadMoreNationwide,
                    onLoadMore: { viewModel.loadMoreNationwide() },
                    locked: false,
                    allowInteraction: true,
                    emptyMessage: "No nationwide matches right now. Update match preferences in Profile, then pull to refresh."
                )
            }
            .ridgitsTabBarScrollTracking()
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .ridgitsFloatingTabBarPadding()
            // Pin the content to the screen's width so nothing inside can make the page pan sideways.
            .containerRelativeFrame(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .coordinateSpace(name: "ridgitsTabScroll")
        .background(RidgitsColors.feedBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            await ridgitsStore.refreshAccessInBackground()
            await viewModel.load(access: nearbyAccess, forceRefresh: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .ridgitsMatchPreferencesDidChange)) { _ in
            Task {
                await viewModel.load(access: nearbyAccess, forceRefresh: true)
            }
        }
        .task {
            await ridgitsStore.refreshAccessInBackground()
        }
        .task(id: nearbyAccess.poolCacheKey) {
            viewModel.maxDistance = RidgitsNearbyAccess.clampRadius(
                viewModel.maxDistance,
                access: nearbyAccess
            )
            if let uid = Auth.auth().currentUser?.uid {
                viewModel.hydrateFromCache(uid: uid, access: nearbyAccess)
            }
            await viewModel.load(access: nearbyAccess)
        }
        .task(id: incomingPokeProfile?.id) {
            await openIncomingPokeProfileIfNeeded()
        }
        .onChange(of: viewModel.maxDistance) { _, _ in
            viewModel.onRadiusChanged(access: nearbyAccess)
        }
        .onChange(of: viewModel.compatibilityFilter) { _, _ in
            viewModel.onCompatibilityFilterChanged(access: nearbyAccess)
        }
        .onChange(of: viewModel.sortOrder) { _, _ in
            viewModel.onSortOrderChanged(access: nearbyAccess)
        }
        .navigationDestination(item: $selectedMatch) { match in
            MatchProfileView(
                match: match,
                onMessage: { requestMessage(to: match) },
                onPoke: {
                    Task { await requestPoke(for: match) }
                },
                onUnpoke: {
                    unpokeConfirmMatch = match
                }
            )
        }
    }

    @ViewBuilder
    private func applyMatchesPresentation<Content: View>(to content: Content) -> some View {
        content
            .task(id: visibleMatchUserIds) {
                guard RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled else { return }
                await messagingViewModel.prefetchConversationStatus(for: visibleMatchUserIds)
            }
            .sheet(isPresented: $showSubscriptionPaywall) {
                SubscriptionPaywallView(
                    preferredBilling: .yearly,
                    highlightTier: subscriptionPaywallHighlight,
                    headline: paywallHeadline,
                    subheadline: paywallSubheadline
                )
                .onDisappear {
                    paywallHeadline = nil
                    paywallSubheadline = nil
                }
            }
            .onChange(of: ridgitsStore.membershipTier) { _, newTier in
                viewModel.maxDistance = RidgitsNearbyAccess.clampRadius(
                    viewModel.maxDistance,
                    access: nearbyAccess
                )
                Task { await viewModel.load(access: nearbyAccess, forceRefresh: true) }
                guard showSubscriptionPaywall else { return }
                guard ridgitsStore.isMembershipActive else { return }
                guard newTier.rank > paywallMembershipTierAtOpen.rank else { return }
                guard newTier.rank >= subscriptionPaywallHighlight.rank else { return }
                showSubscriptionPaywall = false
            }
            .onChange(of: ridgitsStore.isMembershipActive) { _, _ in
                viewModel.maxDistance = RidgitsNearbyAccess.clampRadius(
                    viewModel.maxDistance,
                    access: nearbyAccess
                )
                Task { await viewModel.load(access: nearbyAccess, forceRefresh: true) }
            }
            .sheet(isPresented: $showPokePackPaywall) {
                PokePackPaywallView {
                    Task { await viewModel.refreshPokeCredits() }
                }
            }
            .fullScreenCover(isPresented: $showBirthYearPrompt) {
                BirthYearPromptView {
                    showBirthYearPrompt = false
                }
                .environmentObject(authManager)
            }
            .identityVerificationMessagingGate(
                RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
                    ? $identityVerificationGate
                    : .constant(nil)
            )
            .sheet(item: $composeMatch) { match in
                composeSheet(for: match)
            }
            .sheet(item: $noQuizMatch) { match in
                noQuizSheet(for: match)
            }
            .sheet(isPresented: Binding(
                get: { activeQuizRidgitId != nil },
                set: { if !$0 { activeQuizRidgitId = nil } }
            )) {
                if let ridgitId = activeQuizRidgitId {
                    NavigationStack {
                        RidgitQuizView(ridgitId: ridgitId)
                            .toolbar {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button("Done") { activeQuizRidgitId = nil }
                                }
                            }
                    }
                }
            }
            .onChange(of: viewModel.showPokePackPaywall) { _, showPaywall in
                guard showPaywall else { return }
                viewModel.showPokePackPaywall = false
                showPokePackPaywall = true
            }
            .onChange(of: viewModel.showBirthYearPrompt) { _, showPrompt in
                guard showPrompt else { return }
                viewModel.showBirthYearPrompt = false
                showBirthYearPrompt = true
            }
    }

    private var showsGenericErrorAlert: Bool {
        viewModel.errorMessage != nil && !viewModel.showPokePackPaywall && !viewModel.showBirthYearPrompt
    }

    @ViewBuilder
    private func applyMatchesAlerts<Content: View>(to content: Content) -> some View {
        content
            .alert("Something went wrong", isPresented: genericErrorAlertPresented) {
                Button("OK") { viewModel.errorMessage = nil }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .alert("Can't send message", isPresented: messagingBlockedAlertPresented) {
                Button("OK") { messagingBlockedMessage = nil }
            } message: {
                Text(messagingBlockedMessage ?? "")
            }
            .alert(
                "It's a bit too early for a phone number, no?",
                isPresented: $messagingViewModel.showEarlyPhoneNumberPrompt
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Let's get to know each other a bit more!")
            }
            .alert("Send poke?", isPresented: pokeConfirmAlertPresented) {
                Button("Send poke") {
                    guard let match = pokeConfirmMatch else { return }
                    pokeConfirmMatch = nil
                    Task { await viewModel.sendPoke(to: match) }
                }
                Button("Cancel", role: .cancel) {
                    pokeConfirmMatch = nil
                }
            } message: {
                if let match = pokeConfirmMatch {
                    Text(viewModel.pokeConfirmationMessage(for: match.displayFirstName))
                }
            }
            .alert("Delete poke?", isPresented: unpokeConfirmAlertPresented) {
                Button("Delete", role: .destructive) {
                    guard let match = unpokeConfirmMatch,
                          let pokeId = pokeInbox.sentPokeIdsByUser[match.userId] else {
                        unpokeConfirmMatch = nil
                        return
                    }
                    unpokeConfirmMatch = nil
                    Task { await viewModel.unpoke(pokeId: pokeId) }
                }
                Button("Cancel", role: .cancel) {
                    unpokeConfirmMatch = nil
                }
            } message: {
                if let match = unpokeConfirmMatch {
                    Text("Delete your poke to \(match.displayFirstName)?")
                }
            }
            .alert("Profile photo must match your ID", isPresented: $showProfilePhotoMatchAlert) {
                Button("Retry verification") {
                    Task {
                        if let message = await ridgitsStore.retryProfilePhotoIdentityMatch() {
                            viewModel.errorMessage = message
                        }
                    }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your profile photo must match your verified ID selfie before you can chat. Update your photo in Profile, or tap Retry verification to try again with your current photo.")
            }
    }

    private var genericErrorAlertPresented: Binding<Bool> {
        Binding(
            get: { showsGenericErrorAlert },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )
    }

    private var messagingBlockedAlertPresented: Binding<Bool> {
        Binding(
            get: { messagingBlockedMessage != nil },
            set: { if !$0 { messagingBlockedMessage = nil } }
        )
    }

    private var pokeConfirmAlertPresented: Binding<Bool> {
        Binding(
            get: { pokeConfirmMatch != nil },
            set: { if !$0 { pokeConfirmMatch = nil } }
        )
    }

    private var unpokeConfirmAlertPresented: Binding<Bool> {
        Binding(
            get: { unpokeConfirmMatch != nil },
            set: { if !$0 { unpokeConfirmMatch = nil } }
        )
    }

    @MainActor
    private func requestPoke(for match: RidgitsMatch) async {
        let alreadySent = pokeInbox.sentPokeIdsByUser[match.userId] != nil
        switch await viewModel.preflightPoke(alreadySent: alreadySent) {
        case .alreadySent:
            return
        case .noCredits:
            showPokePackPaywall = true
        case .ready:
            pokeConfirmMatch = match
        }
    }

    private func openQuiz(for match: RidgitsMatch) async {
        // Use ridgit ID from the match if the API returned it.
        if let ridgitId = match.activeRidgitId {
            activeQuizRidgitId = ridgitId
            return
        }
        // Otherwise fetch public ridgits for this user on demand.
        quizLoadingMatch = match
        let ridgits = await RidgitsFirebaseClient.shared.fetchRidgits(userId: match.userId, policy: .cacheFirst)
        quizLoadingMatch = nil
        guard let ridgitId = ridgits.first?.id else {
            noQuizMatch = match
            return
        }
        activeQuizRidgitId = ridgitId
    }

    private func attemptRadiusChange(to rawValue: Double) {
        let requested = Int(rawValue.rounded())

        if RidgitsNearbyAccess.isLockedPreset(requested, access: nearbyAccess) {
            presentRadiusPaywall(for: requested)
            return
        }

        let snapped = RidgitsNearbyAccess.snapToPresetMiles(requested, access: nearbyAccess)
        let clamped = RidgitsNearbyAccess.clampRadius(snapped, access: nearbyAccess)
        guard clamped != viewModel.maxDistance else { return }
        withAnimation(.snappy(duration: 0.28)) {
            viewModel.maxDistance = clamped
        }
    }

    private func presentRadiusPaywall(for preset: Int) {
        guard RidgitsNearbyAccess.isLockedPreset(preset, access: nearbyAccess) else {
            let clamped = RidgitsNearbyAccess.clampRadius(preset, access: nearbyAccess)
            guard clamped != viewModel.maxDistance else { return }
            viewModel.maxDistance = clamped
            return
        }
        let requiredTier = nearbyAccess.lockedRadiusPaywallTier(for: preset)
        guard shouldPresentSubscriptionPaywall(requiredTier: requiredTier) else { return }
        let copy = RidgitsNearbyAccess.radiusPaywallCopy(
            for: preset,
            access: nearbyAccess,
            closeMatchCount: viewModel.closeMatchCount
        )
        subscriptionPaywallHighlight = copy.requiredTier
        paywallHeadline = copy.headline
        paywallSubheadline = copy.subheadline
        Task { await viewModel.refreshCloseMatchPreview(at: preset, access: nearbyAccess) }
        openSubscriptionPaywallSheet()
    }

    private func shouldPresentSubscriptionPaywall(requiredTier: RidgitsSubscriptionTier) -> Bool {
        guard ridgitsStore.isMembershipActive else { return true }
        return ridgitsStore.canUpgrade(to: requiredTier)
    }

    private func presentSubscriptionPaywall(
        requiredTier: RidgitsSubscriptionTier,
        headline: String,
        subheadline: String
    ) {
        guard shouldPresentSubscriptionPaywall(requiredTier: requiredTier) else { return }
        subscriptionPaywallHighlight = requiredTier
        paywallHeadline = headline
        paywallSubheadline = subheadline
        openSubscriptionPaywallSheet()
    }

    private func openSubscriptionPaywallSheet() {
        paywallMembershipTierAtOpen = ridgitsStore.membershipTier
        showSubscriptionPaywall = true
    }

    private var subscriptionPaywallSubheadline: String {
        switch subscriptionPaywallHighlight {
        case .plus:
            return "Free members search 30–200 mi. Ridgits+ unlocks 10–200 mi by distance."
        case .premium:
            if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
                return RidgitsNearbyAccess.premiumMetroTeaserSubheadline() + " Upgrade to Premium to unlock metro search and messaging."
            }
            return RidgitsNearbyAccess.premiumMetroTeaserSubheadline() + " Upgrade to Premium to unlock metro search."
        case .ultra, .ultimate:
            return "Ultra includes metro search and the full 0–200 mile range."
        default:
            return "Upgrade to search closer."
        }
    }

    private func gateMessagingAccess() -> Bool {
        if ridgitsStore.needsProfilePhotoMatchForMessaging {
            showProfilePhotoMatchAlert = true
            return false
        }
        guard ridgitsStore.isVerifiedForMessaging else {
            identityVerificationGate = .requiredPrompt
            return false
        }
        return true
    }

    private func requestMessage(to match: RidgitsMatch) {
        guard RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled else { return }
        if RidgitsNearbyAccess.requiresUpgradeToMessage(
            personAtDistanceMiles: match.distanceMiles,
            access: nearbyAccess
        ) {
            let copy = RidgitsNearbyAccess.messagingPaywallCopy(forDistanceMiles: match.distanceMiles)
            let requiredTier = RidgitsNearbyAccess.messagingUpsellTier(forDistanceMiles: match.distanceMiles)
            presentSubscriptionPaywall(
                requiredTier: requiredTier,
                headline: copy.headline,
                subheadline: copy.subheadline
            )
            return
        }
        guard gateMessagingAccess() else { return }
        if let closedMessage = messagingViewModel.messagingClosedMessage(for: match) {
            messagingBlockedMessage = closedMessage
            return
        }
        Task {
            await messagingViewModel.prefetchConversationStatus(for: [match.userId])
            if let closedMessage = messagingViewModel.messagingClosedMessage(for: match) {
                messagingBlockedMessage = closedMessage
            } else {
                composeMatch = match
            }
        }
    }

    private var visibleMatchUserIds: [String] {
        (viewModel.visibleNearbyMatches + viewModel.visibleNationwideMatches).map(\.userId)
    }

    @MainActor
    private func openIncomingPokeProfileIfNeeded() async {
        guard let incomingPokeProfile else { return }
        defer { self.incomingPokeProfile = nil }

        let userId = incomingPokeProfile.userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userId.isEmpty else { return }

        if let match = await viewModel.resolveMatch(for: userId) {
            selectedMatch = match
        }

        if let pokeId = incomingPokeProfile.pokeId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pokeId.isEmpty {
            Task {
                try? await RidgitsAPIClient.shared.markPokeSeen(
                    pokeId: pokeId,
                    profileVisited: true
                )
            }
        }
    }

    @ViewBuilder
    private var pokeInboxBanner: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(pokeInbox.unseenCount) new \(pokeInbox.unseenCount == 1 ? "poke" : "pokes")")
                    .font(RidgitsTypography.label(14))
                if let latest = pokeInbox.receivedPokes.first(where: \.isActionable) {
                    Text(
                        RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
                            ? "\(latest.fromName) poked you — open Inbox to poke back or view their profile."
                            : "\(latest.fromName) poked you — tap to view their profile."
                    )
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
            }
        }
    }

    private var nearbyBluetoothBanner: some View {
        RidgitsCard {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color(hex: 0x059669))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(nearbyPresence.nearbyPeerCount) Ridgits \(nearbyPresence.nearbyPeerCount == 1 ? "person" : "people") nearby")
                        .font(RidgitsTypography.label(14))
                    Text("Detected nearby on your local network")
                        .font(RidgitsTypography.caption(11))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
            }
        }
    }

    private var nearbySection: some View {
        Group {
            // The photograph and the radius controls are one card when both show: the photograph on
            // top, the controls attached beneath it, sharing one rounded outline.
            VStack(spacing: 0) {
                if nearbyAccess.showsCloseMatchTeaser {
                    closeMatchesTeaser
                } else if nearbyAccess.showsPremiumCloseTeaser, viewModel.closeMatchCount > 0 {
                    premiumCloseMatchesTeaser
                }
                distanceSlider
            }
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            nearbyMatchesSection
        }
    }

    private var matchesHeader: some View {
        // Bottom-aligned with a fixed-height status so the row is the same height whether it shows
        // the spinner or the timestamp; otherwise the whole page shifts when a refresh starts or ends.
        HStack(alignment: .bottom, spacing: 10) {
            Text("Matches")
                .font(RidgitsTypography.display(32))
                .foregroundStyle(RidgitsColors.textHeadline)

            Spacer(minLength: 8)

            Group {
            if viewModel.isLoading {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(RidgitsColors.textSecondary)
                    Text("Updating")
                }
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Updating matches")
            }
            }
            .frame(height: 16)
            .padding(.bottom, 5)
        }
        .font(RidgitsTypography.eyebrow(11))
        .foregroundStyle(RidgitsColors.textMuted)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isLoading)
    }

    private var nearbyMatchesSection: some View {
        Group {
            if viewModel.isLoadingNearby && viewModel.nearbyMatches.isEmpty {
                MatchCardPlaceholderList(count: 3)
                    .accessibilityLabel("Finding matches near you")
            } else if viewModel.nearbyMatches.isEmpty && !viewModel.isLoading && !viewModel.isLoadingNearby {
                if viewModel.compatibilityFilter.isActive,
                   RidgitsFeatureFlags.compatibilityEnabled,
                   viewModel.unfilteredNearbyCount(access: nearbyAccess) > 0 {
                    filteredEmptyCard
                } else {
                    noNearbyCard
                }
            } else {
                paginatedMatchSection(
                    matches: viewModel.visibleNearbyMatches,
                    totalCount: viewModel.nearbyMatches.count,
                    canLoadMore: viewModel.canLoadMoreNearby,
                    onLoadMore: { viewModel.loadMoreNearby() },
                    locked: false,
                    allowInteraction: true
                )
            }
        }
    }

    private var filteredEmptyCard: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("No matches for these filters")
                    .font(RidgitsTypography.headline())
                Text("People are nearby, but none meet your minimum compatibility scores. Lower a slider or reset filters.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                RidgitsSquareButton(title: "Reset filters", style: .outlined) {
                    viewModel.resetCompatibilityFilter(access: nearbyAccess)
                }
            }
        }
    }

    private var closeMatchesTeaser: some View {
        let count = viewModel.closeMatchCount
        let radius = viewModel.closeMatchPreviewRadiusMiles
        return closeMatchTeaserCard(
            title: count > 0
                ? "\(count) \(count == 1 ? "match" : "matches") within \(radius) mi"
                : "See matches closer to you",
            subtitle: count > 0 ? "Unlock with Ridgits+" : "Ridgits+ searches from 10 mi",
            badgeTier: .plus,
            buttonTitle: "See them"
        ) {
            guard shouldPresentSubscriptionPaywall(requiredTier: .plus) else { return }
            presentSubscriptionPaywall(
                requiredTier: .plus,
                headline: "See nearby matches",
                subheadline: "Free members search 30–200 mi. Ridgits+ unlocks 10–200 mi by distance."
            )
        }
    }

    private var premiumCloseMatchesTeaser: some View {
        let count = viewModel.closeMatchCount
        return closeMatchTeaserCard(
            title: "\(count) \(count == 1 ? "match" : "matches") in your metro area",
            subtitle: "Unlock with Premium",
            badgeTier: .premium,
            buttonTitle: "Unlock"
        ) {
            presentSubscriptionPaywall(
                requiredTier: .premium,
                headline: "Unlock metro search",
                subheadline: RidgitsNearbyAccess.premiumMetroTeaserSubheadline() + " Upgrade to Premium to see and message metro matches."
            )
        }
    }

    /// The hidden matches as a row of large photographs you swipe through, then what they are and
    /// how to unlock them, on a plain white card. Tapping a photograph or the line opens the upgrade.
    private func closeMatchTeaserCard(
        title: String,
        subtitle: String,
        badgeTier: RidgitsSubscriptionTier,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            closeMatchCarousel(action: action)

            Button(action: action) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(RidgitsFont.font(19, .medium))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .fixedSize(horizontal: false, vertical: true)
                        // The plan's own badge sits beside its name.
                        HStack(spacing: 6) {
                            Text(subtitle)
                                .font(RidgitsFont.font(15, .regular))
                                .foregroundStyle(RidgitsColors.textSecondary)
                            RidgitsVerifiedBadge(tier: badgeTier, size: 16)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(RidgitsColors.textMuted)
                }
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title). \(subtitle)")
            .accessibilityHint(buttonTitle)
            .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RidgitsColors.surface)
        .overlay(alignment: .bottom) {
            // A hairline where the radius controls attach beneath.
            RidgitsSectionDivider()
        }
    }

    /// Large photographs in a row that snaps from one to the next as you swipe. A last tile counts
    /// any matches beyond the photographs shown.
    @ViewBuilder
    private func closeMatchCarousel(action: @escaping () -> Void) -> some View {
        let photos = viewModel.closeMatchPreviews.filter { !$0.image.isEmpty }
        let extra = max(viewModel.closeMatchCount - photos.count, 0)
        if !photos.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(photos) { preview in
                        Button(action: action) {
                            RidgitsCachedProfileImage(remoteURL: preview.image) {
                                RidgitsTile.stone
                            }
                            .frame(width: 168, height: 216)
                            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
                            .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                    if extra > 0 {
                        Button(action: action) {
                            Text("+\(extra)")
                                .font(RidgitsFont.font(34, .regular))
                                .foregroundStyle(RidgitsColors.textHeadline)
                                .frame(width: 168, height: 216)
                                .background(RidgitsTile.stone, in: RoundedRectangle(cornerRadius: RidgitsRadius.lg))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private var nearbyRadiusRangeLabel: String {
        RidgitsNearbyAccess.radiusRangeLabel(maxRadius: viewModel.maxDistance, access: nearbyAccess)
    }

    private var distanceSliderSubtitle: String {
        let total = viewModel.nearbyMatches.count
        let visible = viewModel.visibleNearbyMatches.count
        let inRange = viewModel.unfilteredNearbyCount(access: nearbyAccess)
        var parts: [String] = []

        if total > 0 {
            if total > visible {
                parts.append("Showing \(visible) of \(total)")
            } else {
                let noun = total == 1 ? "person" : "people"
                parts.append("\(total) \(noun)")
            }
        }

        if viewModel.compatibilityFilter.isActive, RidgitsFeatureFlags.compatibilityEnabled, inRange > total, total > 0 {
            parts.append("\(inRange) in range before filters")
        }

        parts.append(nearbyRadiusRangeLabel)
        return parts.joined(separator: " · ")
    }

    private var distanceSlider: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Text(distanceSliderSubtitle)
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .contentTransition(.numericText())
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 8)

                sortMenu

                if RidgitsFeatureFlags.compatibilityEnabled {
                    Button {
                        showCompatibilityFilter.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "line.3.horizontal.decrease")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Filter")
                                .font(RidgitsTypography.label(13))
                            if viewModel.compatibilityFilter.isActive {
                                Circle()
                                    .fill(RidgitsColors.ctaBlack)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RidgitsColors.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: RidgitsRadius.sm)
                                .stroke(RidgitsColors.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.sm))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .popover(isPresented: $showCompatibilityFilter, arrowEdge: .top) {
                        CompatibilityFilterPopover(
                            filter: $viewModel.compatibilityFilter,
                            onReset: {
                                viewModel.resetCompatibilityFilter(access: nearbyAccess)
                            }
                        )
                        .presentationCompactAdaptation(.popover)
                    }
                }
            }

            // One track with a segment per radius, in miles; the chosen one is filled. Holding 50
            // turns it into a dark, finer scale from 50 to 200, with a button to go back.
            HStack(spacing: 6) {
                if isFineRadius {
                    Button {
                        withAnimation(.snappy(duration: 0.3)) {
                            showsFineRadius = false
                            if RidgitsNearbyAccess.fineOnlyRadiusMiles.contains(viewModel.maxDistance) {
                                viewModel.maxDistance = RidgitsNearbyAccess.defaultRadiusMiles
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .frame(width: 48, height: 48)
                            .background(RidgitsTile.stone, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .accessibilityLabel("Back to all distances")
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }

            HStack(spacing: 0) {
                ForEach(radiusPresets, id: \.self) { preset in
                    radiusPresetChip(preset)
                }
            }
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { radiusTrackWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { _, width in radiusTrackWidth = width }
                }
            }
            // Drag along the track to scrub through the radii you have; locked ones are skipped.
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in scrubRadius(toX: value.location.x) }
            )
            .padding(4)
            .background(isFineRadius ? RidgitsTile.ink : RidgitsTile.stone, in: Capsule())
            }
            .animation(.snappy(duration: 0.3), value: isFineRadius)
            .sensoryFeedback(.impact(weight: .medium), trigger: showsFineRadius)
            .ridgitsSelectionHaptic(trigger: viewModel.maxDistance)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Search radius in miles")
        }
        .padding(16)
        .background(RidgitsColors.surface)
    }

    /// The fine scale shows while it is open, and whenever the chosen radius only exists on it.
    private var isFineRadius: Bool {
        showsFineRadius || RidgitsNearbyAccess.fineOnlyRadiusMiles.contains(viewModel.maxDistance)
    }

    private var radiusPresets: [Int] {
        isFineRadius ? RidgitsNearbyAccess.fineRadiusMiles : RidgitsNearbyAccess.radiusPresetMiles
    }

    @ViewBuilder
    private func radiusPresetChip(_ preset: Int) -> some View {
        let isLocked = RidgitsNearbyAccess.isLockedPreset(preset, access: nearbyAccess)
        let isSelected = !isLocked && viewModel.maxDistance == preset
        let isMetro = RidgitsNearbyAccess.isMetroPreset(preset)
        let fine = isFineRadius
        // On the main scale, 50 opens the finer scale when held; three dots under it say so.
        let opensFineScale = !fine && preset == RidgitsNearbyAccess.defaultRadiusMiles && !isLocked
        // The fine scale is inverted: a white thumb on a black track.
        let textColor: Color = fine
            ? (isSelected ? RidgitsTile.ink : .white.opacity(0.75))
            : (isSelected ? .white : (isLocked ? RidgitsColors.textMuted : RidgitsColors.textHeadline))

        Button {
            attemptRadiusChange(to: Double(preset))
        } label: {
            HStack(spacing: 3) {
                Text(isMetro ? "Metro" : "\(preset)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .semibold))
                }
            }
            .font(RidgitsTypography.label(14))
            .foregroundStyle(textColor)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .overlay(alignment: .bottom) {
                if opensFineScale {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(textColor.opacity(0.7))
                        .padding(.bottom, 3)
                        .accessibilityHidden(true)
                }
            }
            .background {
                if isSelected {
                    Capsule()
                        .fill(fine ? Color.white : RidgitsTile.ink)
                        .matchedGeometryEffect(id: "radius", in: radiusSelection)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isLoadingNearby)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                guard opensFineScale else { return }
                withAnimation(.snappy(duration: 0.3)) { showsFineRadius = true }
            }
        )
        .accessibilityLabel(isMetro ? "Metro area" : "\(preset) miles")
        .accessibilityHint(isLocked ? "Requires upgrade" : (opensFineScale ? "Hold for 75, 100 and 150 miles" : ""))
        .accessibilityAction(named: "More distances") {
            guard opensFineScale else { return }
            showsFineRadius = true
        }
    }

    /// Moves the selection to the segment under the finger, if that radius is unlocked.
    private func scrubRadius(toX x: CGFloat) {
        guard radiusTrackWidth > 0, !viewModel.isLoadingNearby else { return }
        let count = radiusPresets.count
        let index = min(max(Int(x / (radiusTrackWidth / CGFloat(count))), 0), count - 1)
        let preset = radiusPresets[index]
        guard !RidgitsNearbyAccess.isLockedPreset(preset, access: nearbyAccess),
              preset != viewModel.maxDistance else { return }
        attemptRadiusChange(to: Double(preset))
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $viewModel.sortOrder) {
                ForEach(MatchesSortOrder.allCases) { order in
                    Text(order.label).tag(order)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 12, weight: .semibold))
                Text("Sort")
                    .font(RidgitsTypography.label(13))
            }
            // Plain text button: it opens a menu, it isn't a setting that's on or off.
            .foregroundStyle(RidgitsColors.textHeadline)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
    }

    private var noNearbyCard: some View {
        RidgitsCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("No one nearby yet")
                    .font(RidgitsTypography.headline())
                Text("There aren't compatible people in the \(nearbyRadiusRangeLabel) range right now. Try a wider radius or browse nationwide matches below.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }
        }
    }

    private func paginatedMatchSection(
        matches: [RidgitsMatch],
        totalCount: Int,
        canLoadMore: Bool,
        onLoadMore: @escaping () -> Void,
        locked: Bool,
        allowInteraction: Bool,
        emptyMessage: String? = nil
    ) -> some View {
        VStack(spacing: 12) {
            matchSection(
                matches,
                locked: locked,
                allowInteraction: allowInteraction,
                emptyMessage: emptyMessage
            )

            if canLoadMore {
                // The same quiet stone capsule as "Show all" on Home.
                Button(action: onLoadMore) {
                    HStack(spacing: 8) {
                        Text("Load more")
                            .font(RidgitsFont.font(16, .medium))
                            .foregroundStyle(RidgitsColors.textHeadline)
                        Text("\(totalCount - matches.count) left")
                            .font(RidgitsFont.font(15, .regular))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(RidgitsTile.stone, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .accessibilityLabel("Load more matches, \(totalCount - matches.count) left")
            }
        }
    }

    private func matchSection(
        _ matches: [RidgitsMatch],
        locked: Bool,
        allowInteraction: Bool,
        emptyMessage: String? = nil
    ) -> some View {
        VStack(spacing: 12) {
            if matches.isEmpty {
                if let emptyMessage, !viewModel.isLoading, !viewModel.isLoadingNearby {
                    Text(emptyMessage)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                } else if emptyMessage != nil {
                    // Still fetching a list that has nothing cached: hold its place rather than leave a gap.
                    MatchCardPlaceholderList(count: 2)
                        .accessibilityLabel("Loading matches")
                }
            } else {
                ForEach(matches) { match in
                    MatchCard(
                        match: match,
                        locked: locked,
                        sentPoke: pokeInbox.sentPokeIdsByUser[match.userId] != nil,
                        messageClosedLabel: messagingViewModel.messagingClosedLabel(for: match),
                        hidePoke: RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
                            && messagingViewModel.messagingIsExpired(for: match),
                        onOpenProfile: {
                            guard allowInteraction, !locked else { return }
                            selectedMatch = match
                        },
                        onMessage: {
                            guard allowInteraction else { return }
                            requestMessage(to: match)
                        },
                        onPoke: {
                            guard allowInteraction else { return }
                            Task { await requestPoke(for: match) }
                        },
                        onUnpoke: {
                            guard allowInteraction else { return }
                            unpokeConfirmMatch = match
                        },
                        onTakeQuiz: allowInteraction && !locked ? {
                            Task { await openQuiz(for: match) }
                        } : nil
                    )
                }
            }
        }
    }

    private func composeSheet(for match: RidgitsMatch) -> some View {
        VStack(spacing: 0) {
            composeSheetDragIndicator

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    HStack {
                        Spacer()
                        Button("Cancel") {
                            composeMessage = ""
                            composeMatch = nil
                        }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                    }

                    composeSheetHeader(for: match)

                    composeMessageField

                    RidgitsPrimaryButton(
                        title: "Send request",
                        isDisabled: composeMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ) {
                        if RidgitsNearbyAccess.requiresUpgradeToMessage(
                            personAtDistanceMiles: match.distanceMiles,
                            access: nearbyAccess
                        ) {
                            let copy = RidgitsNearbyAccess.messagingPaywallCopy(forDistanceMiles: match.distanceMiles)
                            let requiredTier = RidgitsNearbyAccess.messagingUpsellTier(forDistanceMiles: match.distanceMiles)
                            presentSubscriptionPaywall(
                                requiredTier: requiredTier,
                                headline: copy.headline,
                                subheadline: copy.subheadline
                            )
                            return
                        }
                        Task {
                            guard gateMessagingAccess() else { return }
                            let trimmed = composeMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                            if RidgitsMessagingValidation.blocksEarlyPhoneNumber(text: trimmed, messageCount: 0) {
                                messagingViewModel.showEarlyPhoneNumberPrompt = true
                                return
                            }
                            do {
                                let conversationId = try await RidgitsFirebaseClient.shared.startConversation(
                                    toUserId: match.userId,
                                    message: trimmed
                                )
                                composeMessage = ""
                                composeMatch = nil
                                onOpenConversation?(match.userId, conversationId)
                            } catch let ridgitsError as RidgitsError {
                                composeMatch = nil
                                if ridgitsError.code == "EARLY_PHONE_NUMBER" {
                                    messagingViewModel.showEarlyPhoneNumberPrompt = true
                                } else if ridgitsError.code == "SUBSCRIPTION_REQUIRED" || ridgitsError.code == "MONTHLY_MESSAGE_LIMIT_REACHED" {
                                    openSubscriptionPaywallSheet()
                                } else if ridgitsError.code == "AGE_VERIFICATION_REQUIRED" || ridgitsError.code == "UNDERAGE" {
                                    showBirthYearPrompt = true
                                } else if ridgitsError.code == "IDENTITY_VERIFICATION_REQUIRED" {
                                    identityVerificationGate = .requiredPrompt
                                } else if ridgitsError.code == "PROFILE_PHOTO_IDENTITY_MISMATCH" {
                                    showProfilePhotoMatchAlert = true
                                } else if handleExistingConversationError(ridgitsError, match: match) {
                                    return
                                } else {
                                    viewModel.errorMessage = ridgitsError.localizedDescription
                                }
                            } catch {
                                composeMatch = nil
                                if handleExistingConversationError(error, match: match) {
                                    return
                                }
                                viewModel.errorMessage = error.localizedDescription
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .safeAreaPadding(.bottom, 16)
            }
        }
        .background(RidgitsColors.feedBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private func noQuizSheet(for match: RidgitsMatch) -> some View {
        NoQuizAvailableSheet(
            match: match,
            onViewProfile: {
                noQuizMatch = nil
                selectedMatch = match
            }
        )
    }

    private var composeSheetDragIndicator: some View {
        Capsule()
            .fill(RidgitsColors.textMuted.opacity(0.35))
            .frame(width: 36, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
    }

    private func composeSheetHeader(for match: RidgitsMatch) -> some View {
        VStack(spacing: 12) {
            RidgitsCachedProfileImage(remoteURL: match.image.isEmpty ? nil : match.image) {
                RidgitsColors.border
            }
            .frame(width: 88, height: 88)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Text("Message \(match.displayFirstName)")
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
                }

                if let miles = match.distanceMiles {
                    Text(String(format: "%.0f mi away", miles))
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }

                Text("Once they accept, you have 24 hours and \(RidgitsMessagingLimits.maxMessages) messages total.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var composeMessageField: some View {
        RidgitsMultilineTextEditor(
            text: $composeMessage,
            placeholder: "Say something to start the conversation…"
        )
    }

    private func handleExistingConversationError(_ error: Error, match: RidgitsMatch) -> Bool {
        let message = (error as? RidgitsError)?.localizedDescription ?? error.localizedDescription
        let normalized = message.lowercased()

        if normalized.contains("message limit reached")
            || normalized.contains("\(RidgitsMessagingLimits.maxMessages)-message") {
            messagingBlockedMessage =
                "You can't message them — you've already hit the \(RidgitsMessagingLimits.maxMessages)-message limit for this conversation."
            return true
        }
        if normalized.contains("expired") {
            messagingBlockedMessage = "You can't message them — this conversation has already expired."
            return true
        }
        guard normalized.contains("conversation already exists")
            || normalized.contains("awaiting approval") else {
            return false
        }
        onOpenConversation?(match.userId, nil)
        return true
    }
}

struct IncomingPokeProfile: Identifiable, Equatable {
    let userId: String
    let pokeId: String?

    var id: String {
        "\(userId):\(pokeId ?? "")"
    }
}

private struct CompatibilityFilterPopover: View {
    @Binding var filter: RidgitsCompatibilityFilter
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Filter by compatibility")
                    .font(RidgitsTypography.caption(11))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .textCase(.uppercase)
                    .tracking(0.8)
                Spacer()
                Button("Reset") { onReset() }
                    .font(RidgitsTypography.label(12))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }

            ForEach(RidgitsCompatibilityFilterDimension.allCases) { dimension in
                compatibilitySlider(for: dimension)
            }
        }
        .padding(16)
        .frame(width: 320)
        .background(RidgitsColors.surface)
    }

    private func compatibilitySlider(for dimension: RidgitsCompatibilityFilterDimension) -> some View {
        let value = dimension.minimum(from: filter)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(dimension.title)
                    .font(RidgitsTypography.body(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Spacer()
                Text("\(value)%")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .monospacedDigit()
            }

            Slider(
                value: Binding(
                    get: { Double(value) },
                    set: { newValue in
                        dimension.setMinimum(Int(newValue), on: &filter)
                    }
                ),
                in: 0...150,
                step: 5
            )
            .tint(RidgitsColors.ctaBlack)
        }
    }
}

private struct MatchCard: View {
    let match: RidgitsMatch
    let locked: Bool
    let sentPoke: Bool
    var messageClosedLabel: String? = nil
    var hidePoke = false
    let onOpenProfile: () -> Void
    let onMessage: () -> Void
    let onPoke: () -> Void
    let onUnpoke: () -> Void
    var onTakeQuiz: (() -> Void)? = nil

    /// Age and distance ("27 · 48 mi away"). Cities are not shown on match cards.
    private var factsSubtitle: String? {
        var parts: [String] = []
        if let age = match.age, age > 0 { parts.append("\(age)") }
        if let miles = match.distanceMiles { parts.append("\(Int(miles.rounded())) mi away") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static let maxTagsShown = 5

    private var tags: [String] { match.interests ?? [] }

    private var displayName: String {
        locked ? "Someone nearby" : match.displayFirstName
    }

    private var showsMessageButton: Bool {
        onTakeQuiz == nil
            && RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
            && messageClosedLabel == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            photo
            if !locked, !tags.isEmpty {
                RidgitsFlowLayout(spacing: 8) {
                    ForEach(tags.prefix(Self.maxTagsShown), id: \.self) { tag in
                        MatchTagChip(text: tag)
                    }
                    if tags.count > Self.maxTagsShown {
                        MatchTagChip(text: "+\(tags.count - Self.maxTagsShown)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { openCard() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Interests: \(tags.joined(separator: ", "))")
            }
            if onTakeQuiz == nil,
               RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled,
               let messageClosedLabel {
                Text(messageClosedLabel)
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textMuted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
                    .accessibilityLabel("Conversation \(messageClosedLabel.lowercased())")
            }
        }
        .padding(16)
        .background(RidgitsColors.surface)
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(RidgitsTypography.display(26))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .lineLimit(1)
                    if !locked {
                        RidgitsProfileTrustBadges(
                            subscriptionTier: match.subscriptionTier,
                            profilePhotoVerified: match.isProfilePhotoVerified,
                            showPhotoVerified: false,
                            badgeSize: 18
                        )
                    }
                }
                if !locked, factsSubtitle != nil {
                    // Age with a cake icon, then distance with a pin.
                    HStack(spacing: 12) {
                        if let age = match.age, age > 0 {
                            Label {
                                Text("\(age)")
                            } icon: {
                                Image(systemName: "birthday.cake")
                                    .font(.system(size: 13, weight: .regular))
                            }
                            .labelStyle(.titleAndIcon)
                            .accessibilityLabel("\(age) years old")
                        }
                        if let miles = match.distanceMiles {
                            Label {
                                Text("\(Int(miles.rounded())) mi away")
                            } icon: {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 13, weight: .regular))
                            }
                            .labelStyle(.titleAndIcon)
                        }
                    }
                    .font(RidgitsTypography.eyebrow(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
        }
        .contentShape(Rectangle())
        .onTapGesture { openCard() }
    }

    /// The photo leads the card. Quiz and poke sit on its bottom-right corner as round buttons;
    /// they are siblings of the tappable photo, not children, so a tap on one never opens the profile.
    private var photo: some View {
        Color.clear
            .aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                RidgitsCachedProfileImage(remoteURL: match.image.isEmpty ? nil : match.image) {
                    RidgitsColors.hoverSurface
                }
                .blur(radius: locked ? 24 : 0)
            }
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            .onTapGesture { openCard() }
            .accessibilityElement()
            .accessibilityLabel(locked ? "Photo hidden" : "\(displayName)'s photo")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens profile")
            // The overall match score is shown here even while the wider compatibility features
            // (filters, per-dimension breakdown) are switched off.
            .overlay(alignment: .topTrailing) {
                if !locked, match.compatibility.overall > 0 {
                    Text("\(match.compatibility.overall)% match")
                        .font(RidgitsTypography.eyebrow(11))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RidgitsColors.surface, in: Capsule())
                        .shadow(color: .black.opacity(0.15), radius: 6, y: 1)
                        .padding(12)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !locked {
                    HStack(spacing: 10) {
                        if let onTakeQuiz {
                            MatchCardPhotoButton(
                                systemImage: "questionmark.bubble.fill",
                                label: "Take \(displayName)'s quiz",
                                action: onTakeQuiz
                            )
                        } else if showsMessageButton {
                            MatchCardPhotoButton(
                                systemImage: "bubble.left.fill",
                                label: "Message \(displayName)",
                                action: onMessage
                            )
                        }
                        if !hidePoke {
                            MatchCardPhotoButton(
                                systemImage: sentPoke ? "hand.point.right.fill" : "hand.point.right",
                                label: sentPoke ? "Poked \(displayName). Delete poke" : "Poke \(displayName)",
                                tint: sentPoke ? RidgitsColors.pokeOrange : RidgitsColors.textHeadline,
                                action: sentPoke ? onUnpoke : onPoke
                            )
                        }
                    }
                    .padding(12)
                }
            }
    }

    private func openCard() {
        RidgitsHaptics.play(.light)
        if locked, RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
            onMessage()
        } else {
            onOpenProfile()
        }
    }
}

private struct MatchTagChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(RidgitsTypography.label(13))
            .foregroundStyle(RidgitsColors.textHeadline)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RidgitsColors.hoverSurface)
            .clipShape(Capsule())
    }
}

/// Round white button that sits on a match photo.
struct MatchCardPhotoButton: View {
    let systemImage: String
    let label: String
    var tint: Color = RidgitsColors.textHeadline
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(RidgitsColors.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Grey stand-ins shaped like match cards, shown while a list with nothing cached is loading.
private struct MatchCardPlaceholderList: View {
    let count: Int
    @State private var dimmed = false

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        block(width: 130, height: 18)
                        block(width: 170, height: 11)
                    }
                    RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                        .fill(RidgitsColors.hoverSurface)
                        .aspectRatio(4.0 / 5.0, contentMode: .fit)
                    block(width: nil, height: 11)
                }
                .padding(16)
                .background(RidgitsColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                        .stroke(RidgitsColors.dashboardBorder, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            }
        }
        .opacity(dimmed ? 0.55 : 1)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: dimmed)
        .onAppear { dimmed = true }
        .accessibilityElement(children: .ignore)
    }

    private func block(width: CGFloat?, height: CGFloat, radius: CGFloat = RidgitsRadius.sm) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(RidgitsColors.hoverSurface)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .frame(width: width, height: height)
    }
}
