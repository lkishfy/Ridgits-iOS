import SwiftUI
import UIKit
import FirebaseAuth
import FirebaseFirestore

struct DashboardView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @EnvironmentObject private var deepLinkRouter: RidgitsDeepLinkRouter
    @EnvironmentObject private var nearbyPresence: RidgitsNearbyPresenceService
    @EnvironmentObject private var pokeInbox: RidgitsPokeInbox
    @EnvironmentObject private var referralStore: RidgitsReferralStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastDashboardLoad: Date?
    @State private var didCopyProfileCode = false
    @StateObject private var communityStats = CommunityStatsViewModel()
    @State private var profile: RidgitsUserProfile?
    @State private var packProfile = RidgitsPackProfile()
    @State private var archetypeName = "Your Archetype"
    @State private var archetypeDescription = "Complete your quiz to unlock your Ridgits archetype."
    @State private var profileCode: String?
    @State private var showAllArchetypes = false
    @State private var selectedTab = 0
    @StateObject private var supportStore = SupportStore()
    @State private var showMessageAnalysis = false
    @State private var showCompatibilityReadout = false
    @State private var showModifyQuiz = false
    @State private var showCompareProfiles = false
    @State private var fullResultsPresentation: QuizFullResultsPresentation?
    @State private var showSubscriptionPaywall = false
    @State private var subscriptionPaywallHeadline = "Choose your plan"
    @State private var subscriptionPaywallSubheadline: String?
    @State private var subscriptionPaywallHighlight: RidgitsSubscriptionTier?
    @State private var quizIncompleteAlert = false
    @State private var packAnalysisPresentation: PackAnalysisPresentation?
    @State private var packQuizPresentation: PackQuizPresentation?
    @State private var referralGatePresentation: ReferralQuizGatePresentation?
    @State private var incomingRidgit: IncomingRidgit?
    @State private var incomingPokeProfile: IncomingPokeProfile?
    @State private var homeInboxSelectedMatch: RidgitsMatch?
    @State private var homePokeConfirmMatch: RidgitsMatch?
    @State private var homeUnpokeConfirmMatch: RidgitsMatch?
    @State private var showHomePokePackPaywall = false
    @State private var homeInboxError: String?
    @State private var socialUnlockOtherUserId: String?
    @State private var incomingInboxPass: IncomingInboxPass?
    @State private var showNearbyShareReceiver = false
    @StateObject private var messagingViewModel = MessagingViewModel()
    @StateObject private var matchesViewModel = MatchesViewModel()
    @StateObject private var tabBarScroll = RidgitsTabBarScrollState()

    private var messagesTabBadge: Int {
        guard RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled else { return 0 }
        return messagingViewModel.inactiveRequestCount
    }

    var body: some View {
        ZStack {
            RidgitsColors.feedBackground.ignoresSafeArea()

            tabContent
                .environmentObject(tabBarScroll)
                .environmentObject(messagingViewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    RidgitsGlassTabBar(
                        selectedTab: RidgitsTab(rawValue: selectedTab) ?? .home,
                        onSelect: { tab in
                            selectedTab = tab.rawValue
                            tabBarScroll.reset()
                        },
                        compactProgress: tabBarScroll.compactProgress,
                        profileImageURL: profile?.image,
                        inboxBadge: pokeInbox.unseenCount,
                        matchesBadge: 0,
                        messagesBadge: messagesTabBadge
                    )
                    .padding(.bottom, 6)
                }
        }
        .onChange(of: selectedTab) { _, newValue in
            tabBarScroll.reset()
            RidgitsPosthog.capture("tab_selected", properties: [
                "tab": (RidgitsTab(rawValue: newValue) ?? .home).analyticsName,
            ])
        }
        .onAppear {
            RidgitsPosthog.capture("dashboard_viewed")
            hydrateCachedProfile()
        }
        .onAppear {
            if let uid = authManager.currentUser?.uid {
                matchesViewModel.hydrateFromCache(
                    uid: uid,
                    access: RidgitsNearbySearchAccess.from(store: ridgitsStore)
                )
            }
        }
        .task {
            hydrateCachedProfile()
            if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
                messagingViewModel.startListening()
            }
            await loadDashboardData()
            refreshNearbyPresence()
            if let uid = authManager.currentUser?.uid {
                pokeInbox.startListening(userId: uid)
            }
            RidgitsPushNotificationService.shared.requestAuthorizationAndRegister()
            await RidgitsPushNotificationService.shared.syncTokenWithBackend()
        }
        .task {
            // Start fetching matches now so the Matches tab is already current when it's opened.
            await matchesViewModel.load(access: RidgitsNearbySearchAccess.from(store: ridgitsStore))
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshAfterReturningToForeground() }
        }
        .onChange(of: deepLinkRouter.pendingRidgitId) { _, ridgitId in
            guard let ridgitId else { return }
            incomingRidgit = IncomingRidgit(id: ridgitId)
            deepLinkRouter.clearPendingRidgit()
        }
        .onChange(of: deepLinkRouter.pendingRoute) { _, route in
            guard let route else { return }
            switch route {
            case .home:
                selectedTab = RidgitsTab.home.rawValue
            case .matches(let pokeFromUserId, let pokeId):
                selectedTab = RidgitsTab.matches.rawValue
                if let pokeFromUserId, !pokeFromUserId.isEmpty {
                    incomingPokeProfile = IncomingPokeProfile(
                        userId: pokeFromUserId,
                        pokeId: pokeId
                    )
                }
            case .messages:
                selectedTab = RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
                    ? RidgitsTab.messages.rawValue
                    : RidgitsTab.matches.rawValue
            case .inbox(let passerUserId, let passId):
                selectedTab = RidgitsTab.inbox.rawValue
                if let passerUserId, !passerUserId.isEmpty {
                    incomingInboxPass = IncomingInboxPass(userId: passerUserId, passId: passId)
                }
            case .socialUnlock(let otherUserId):
                socialUnlockOtherUserId = otherUserId
            case .ridgit(let id):
                incomingRidgit = IncomingRidgit(id: id)
            case .pack(let id):
                selectedTab = RidgitsTab.home.rawValue
                openPackFromDeepLink(packId: id)
            case .support:
                selectedTab = RidgitsTab.support.rawValue
                Task { await supportStore.load() }
            }
            deepLinkRouter.clearPendingRoute()
        }
        .task(id: incomingInboxPass?.id) {
            await openIncomingInboxPassIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .ridgitsShowSocialUnlock)) { notification in
            if let otherUserId = notification.userInfo?["otherUserId"] as? String, !otherUserId.isEmpty {
                socialUnlockOtherUserId = otherUserId
            }
        }
        .onChange(of: ridgitsStore.membershipTier) { _, _ in
            refreshNearbyPresence()
        }
        .onChange(of: ridgitsStore.isMembershipActive) { _, _ in
            refreshNearbyPresence()
        }
        .sheet(item: $packAnalysisPresentation) { presentation in
            PackAnalysisView(pack: presentation.pack, result: presentation.result)
        }
        .sheet(item: $packQuizPresentation) { presentation in
            NavigationStack {
                PackQuizView(
                    pack: presentation.pack,
                    forceRetake: presentation.forceRetake,
                    onCompleted: {
                        Task { await reloadPackProfile() }
                    },
                    onDismiss: {
                        packQuizPresentation = nil
                    }
                )
            }
        }
        .sheet(item: $referralGatePresentation) { presentation in
            ReferralQuizGateSheet(slot: presentation.slot, pack: presentation.pack)
                .environmentObject(referralStore)
        }
        .onChange(of: nearbyPresence.sharePhase) { _, phase in
            switch phase {
            case .incomingInvite, .received:
                showNearbyShareReceiver = true
            case .idle, .failed:
                showNearbyShareReceiver = false
            default:
                break
            }
        }
        .fullScreenCover(isPresented: $showNearbyShareReceiver) {
            RidgitNearbyShareReceiverOverlay(
                onOpenRidgit: { ridgitId in
                    incomingRidgit = IncomingRidgit(id: ridgitId)
                    showNearbyShareReceiver = false
                },
                onDismiss: {
                    showNearbyShareReceiver = false
                }
            )
            .environmentObject(nearbyPresence)
        }
        .sheet(item: $incomingRidgit) { route in
            NavigationStack {
                RidgitQuizView(ridgitId: route.id)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { incomingRidgit = nil }
                        }
                    }
            }
        }
        .sheet(isPresented: Binding(
            get: { socialUnlockOtherUserId != nil },
            set: { if !$0 { socialUnlockOtherUserId = nil } }
        )) {
            if let otherUserId = socialUnlockOtherUserId {
                QuizMutualSocialUnlockSheet(
                    otherUserId: otherUserId,
                    onDismiss: { socialUnlockOtherUserId = nil }
                )
            }
        }
        .onDisappear {
            pokeInbox.stopListening()
            if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
                messagingViewModel.stopListening()
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch RidgitsTab(rawValue: selectedTab) ?? .home {
        case .home:
            homeTab
        case .inbox:
            NavigationStack {
                HomeInboxView(
                    isEmbeddedInTab: true,
                    matchesViewModel: matchesViewModel,
                    selectedMatch: $homeInboxSelectedMatch,
                    pokeConfirmMatch: $homePokeConfirmMatch,
                    unpokeConfirmMatch: $homeUnpokeConfirmMatch,
                    showPokePackPaywall: $showHomePokePackPaywall,
                    errorMessage: $homeInboxError
                )
                .environmentObject(pokeInbox)
                .navigationDestination(item: $homeInboxSelectedMatch) { match in
                    MatchProfileView(
                        match: match,
                        onMessage: {
                            guard RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled else { return }
                            selectedTab = RidgitsTab.messages.rawValue
                            messagingViewModel.requestOpenConversation(with: match.userId, conversationId: nil)
                            homeInboxSelectedMatch = nil
                        },
                        onPoke: {
                            Task { await requestHomeInboxPoke(for: match) }
                        },
                        onUnpoke: {
                            homeUnpokeConfirmMatch = match
                        }
                    )
                }
            }
            .background(RidgitsColors.feedBackground.ignoresSafeArea())
            .sheet(isPresented: $showHomePokePackPaywall) {
                PokePackPaywallView {
                    Task { await matchesViewModel.refreshPokeCredits() }
                }
            }
            .alert("Send poke?", isPresented: homePokeConfirmAlertPresented) {
                Button("Send poke") {
                    guard let match = homePokeConfirmMatch else { return }
                    homePokeConfirmMatch = nil
                    Task { await matchesViewModel.sendPoke(to: match) }
                }
                Button("Cancel", role: .cancel) {
                    homePokeConfirmMatch = nil
                }
            } message: {
                if let match = homePokeConfirmMatch {
                    Text(matchesViewModel.pokeConfirmationMessage(for: match.displayFirstName))
                }
            }
            .alert("Delete poke?", isPresented: homeUnpokeConfirmAlertPresented) {
                Button("Delete", role: .destructive) {
                    guard let match = homeUnpokeConfirmMatch,
                          let pokeId = pokeInbox.sentPokeIdsByUser[match.userId] else {
                        homeUnpokeConfirmMatch = nil
                        return
                    }
                    homeUnpokeConfirmMatch = nil
                    Task { await matchesViewModel.unpoke(pokeId: pokeId) }
                }
                Button("Cancel", role: .cancel) {
                    homeUnpokeConfirmMatch = nil
                }
            } message: {
                if let match = homeUnpokeConfirmMatch {
                    Text("Delete your poke to \(match.displayFirstName)?")
                }
            }
            .alert("Error", isPresented: homeInboxErrorPresented) {
                Button("OK") { homeInboxError = nil }
            } message: {
                Text(homeInboxError ?? "")
            }
        case .matches:
            NavigationStack {
                MatchesView(
                    viewModel: matchesViewModel,
                    incomingPokeProfile: $incomingPokeProfile,
                    onOpenConversation: RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
                        ? { userId, conversationId in
                            selectedTab = RidgitsTab.messages.rawValue
                            messagingViewModel.requestOpenConversation(with: userId, conversationId: conversationId)
                        }
                        : nil
                )
            }
        case .ridgit:
            NavigationStack { MakeRidgitView() }
        case .messages:
            if RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled {
                NavigationStack {
                    MessagesView(
                        viewModel: messagingViewModel,
                        matchesViewModel: matchesViewModel,
                        incomingPokeProfile: $incomingPokeProfile
                    )
                }
            } else {
                homeTab
            }
        case .support:
            NavigationStack {
                SupportView()
                    .environmentObject(supportStore)
            }
        case .profile:
            NavigationStack { ProfileView() }
        }
    }

    private var homeTab: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                // Community first, then you, then what you can do next.
                VStack(alignment: .leading, spacing: 28) {
                    homeHeader
                        .padding(.horizontal, 16)
                    CommunitySection(
                        userArchetypeName: archetypeName,
                        part: .stats,
                        statsViewModel: communityStats
                    )
                    .padding(.horizontal, 16)
                    archetypeSection
                        .padding(.horizontal, 16)
                    if RidgitsFeatureFlags.quickToolsEnabled {
                        quickToolsSection
                    }
                    moreQuizzesSection
                        .padding(.horizontal, 16)
                    CommunitySection(
                        userArchetypeName: archetypeName,
                        part: .inviteAndSuggest,
                        statsViewModel: communityStats
                    )
                    .padding(.horizontal, 16)
                }
                .onAppear { communityStats.startListening() }
                .onDisappear { communityStats.stopListening() }
                .ridgitsTabBarScrollTracking()
                .padding(.top, 12)
                .ridgitsFloatingTabBarPadding()
            }
            .coordinateSpace(name: "ridgitsTabScroll")
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    RidgitsNavLogoView(
                        membershipTier: ridgitsStore.membershipTier,
                        isMembershipActive: ridgitsStore.isMembershipActive
                    )
                }
            }
            .sheet(isPresented: $showSubscriptionPaywall) {
                SubscriptionPaywallView(
                    preferredBilling: .yearly,
                    highlightTier: subscriptionPaywallHighlight,
                    headline: subscriptionPaywallHeadline,
                    subheadline: subscriptionPaywallSubheadline
                )
            }
            .sheet(item: $fullResultsPresentation) { presentation in
                QuizFullResultsView(
                    archetypeName: presentation.archetypeName,
                    archetypeDescription: presentation.archetypeDescription,
                    scores: presentation.scores,
                    profile: presentation.profile,
                    insights: presentation.insights
                )
            }
            .sheet(isPresented: $showCompareProfiles) {
                CompareProfilesView()
            }
            .sheet(isPresented: $showMessageAnalysis) {
                MessageAnalysisView()
            }
            .sheet(isPresented: $showCompatibilityReadout) {
                CompatibilityReadoutView()
            }
            .alert("Complete your quiz first", isPresented: $quizIncompleteAlert) {
                Button("Take Quiz") { showModifyQuiz = true }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Finish your personality quiz to view full results and compare profiles.")
            }
            .fullScreenCover(isPresented: $showModifyQuiz, onDismiss: {
                Task { await handleModifyQuizDismissed() }
            }) {
                QuizView(mode: .modify) {
                    Task { await loadDashboardData() }
                } onDismiss: {
                    showModifyQuiz = false
                }
            }
        }
    }

    private var ownsArchetypeBundle: Bool {
        RidgitsArchetypePack.paidPackIds.allSatisfy { id in
            packProfile.purchasedPacks.contains(id) || packProfile.unlockedPacks.contains(id)
        }
    }

    private var homePokeConfirmAlertPresented: Binding<Bool> {
        Binding(
            get: { homePokeConfirmMatch != nil },
            set: { if !$0 { homePokeConfirmMatch = nil } }
        )
    }

    private var homeUnpokeConfirmAlertPresented: Binding<Bool> {
        Binding(
            get: { homeUnpokeConfirmMatch != nil },
            set: { if !$0 { homeUnpokeConfirmMatch = nil } }
        )
    }

    private var homeInboxErrorPresented: Binding<Bool> {
        Binding(
            get: { homeInboxError != nil },
            set: { if !$0 { homeInboxError = nil } }
        )
    }

    @MainActor
    private func requestHomeInboxPoke(for match: RidgitsMatch) async {
        let alreadySent = pokeInbox.sentPokeIdsByUser[match.userId] != nil
        switch await matchesViewModel.preflightPoke(alreadySent: alreadySent) {
        case .alreadySent:
            return
        case .noCredits:
            showHomePokePackPaywall = true
        case .ready:
            homePokeConfirmMatch = match
        }
    }

    private var quickToolsSection: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            quickToolCard(icon: "message", title: "Messages", subtitle: "Analyze chats") {
                showMessageAnalysis = true
            }
            quickToolCard(icon: "waveform.path.ecg", title: "Compatibility", subtitle: "Get a readout before you meet") {
                showCompatibilityReadout = true
            }
        }
        .padding(.horizontal, 16)
    }

    private func quickToolCard(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                    .fill(RidgitsColors.hoverSurface)
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(RidgitsColors.textHeadline)
                    )
                Text(title)
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(RidgitsTypography.caption(11))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .padding(14)
            .background(RidgitsColors.surface)
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                    .stroke(RidgitsColors.optionBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var homeFirstName: String {
        let name = (profile?.name ?? authManager.currentUser?.displayName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.split(separator: " ").first.map(String.init) ?? ""
    }

    private var homeHeader: some View {
        HStack(spacing: 14) {
            RidgitsCachedProfileImage(remoteURL: (profile?.image.isEmpty == false) ? profile?.image : nil) {
                RidgitsColors.hoverSurface
            }
            .frame(width: 48, height: 48)
            .clipShape(Circle())
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(homeFirstName.isEmpty ? "Welcome back" : homeFirstName)
                    .font(RidgitsTypography.display(32))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let profileCode {
                    profileCodeButton(profileCode)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The code friends use to compare with you. It lives with your name; tapping copies it.
    private func profileCodeButton(_ code: String) -> some View {
        Button {
            UIPasteboard.general.string = code
            didCopyProfileCode = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                didCopyProfileCode = false
            }
        } label: {
            HStack(spacing: 6) {
                Text(didCopyProfileCode ? "Copied" : "Code \(code)")
                    .font(RidgitsTypography.eyebrow(12))
                    .textCase(.uppercase)
                    .tracking(1)
                Image(systemName: didCopyProfileCode ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .regular))
            }
            .foregroundStyle(RidgitsColors.textSecondary)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityLabel(didCopyProfileCode ? "Profile code copied" : "Profile code \(code)")
        .accessibilityHint("Copies your code so a friend can compare with you")
    }

    private var archetypeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            RidgitsSectionLabel(title: "Your archetype")
            archetypeStatementCard
        }
    }

    /// Names the archetype first, then describes it, with one button to read the rest.
    private var archetypeStatementCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text(archetypeName)
                    .font(RidgitsTypography.display(32))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .fixedSize(horizontal: false, vertical: true)

                if !archetypeDescription.isEmpty {
                    Text(archetypeDescription)
                        .font(RidgitsTypography.body(16))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                Task { await openFullResults() }
            } label: {
                HStack(spacing: 8) {
                    Text("Full results")
                        .font(RidgitsTypography.label(15))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(RidgitsColors.ctaBlack, in: Capsule())
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())

            // Secondary actions: always visible, but quieter than the main button.
            VStack(spacing: 0) {
                Rectangle()
                    .fill(RidgitsColors.forestGreen.opacity(0.18))
                    .frame(height: 1)
                HStack(spacing: 0) {
                    archetypeSecondaryAction("Compare", icon: "person.2") {
                        showCompareProfiles = true
                    }
                    Rectangle()
                        .fill(RidgitsColors.forestGreen.opacity(0.18))
                        .frame(width: 1, height: 20)
                    archetypeSecondaryAction("Edit answers", icon: "slider.horizontal.3") {
                        showModifyQuiz = true
                    }
                }
            }
            .padding(.bottom, -8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        // A flat tint so the card isn't plain white. No gradients.
        .background(RidgitsColors.forestGreenLight)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(RidgitsColors.forestGreen.opacity(0.18), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func archetypeSecondaryAction(
        _ title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                Text(title)
                    .font(RidgitsTypography.label(14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(RidgitsColors.forestGreenDark)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    private var moreQuizzesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            RidgitsSectionLabel(title: "More quizzes")
            ReferralQuizzesSection(
                packProfile: packProfile,
                onSelectPack: handlePackSelection,
                onViewAnalysis: handleViewPackAnalysis
            )
            .ridgitsHomeCard()

            AdditionalArchetypesSection(
                packProfile: packProfile,
                ownsBundle: ownsArchetypeBundle,
                showAll: $showAllArchetypes,
                onSelectPack: handlePackSelection,
                onViewAnalysis: handleViewPackAnalysis
            )
            .ridgitsHomeCard()
        }
    }

    private func hasPackAccess(_ pack: RidgitsArchetypePack) -> Bool {
        packProfile.hasAccess(
            to: pack,
            ownsBundle: ownsArchetypeBundle,
            membershipTier: ridgitsStore.membershipTier,
            referralsCompleted: referralStore.referralProfile?.referralsCompleted ?? 0
        )
    }

    private func referralGateSlot(for pack: RidgitsArchetypePack) -> Int? {
        guard pack.isReferralOnly, !hasPackAccess(pack), let slot = pack.referralSlot else { return nil }
        let completed = referralStore.referralProfile?.referralsCompleted ?? 0
        guard completed < slot else { return nil }
        return slot
    }

    private func handlePackSelection(_ pack: RidgitsArchetypePack) {
        if hasPackAccess(pack) {
            openPackQuiz(pack)
            return
        }
        if let slot = referralGateSlot(for: pack) {
            referralGatePresentation = ReferralQuizGatePresentation(id: slot, slot: slot, pack: pack)
            return
        }
        guard !pack.isReferralOnly else { return }
        presentArchetypeSubscriptionPaywall(for: pack)
    }

    private func handleViewPackAnalysis(_ pack: RidgitsArchetypePack) {
        guard hasPackAccess(pack) else {
            if let slot = referralGateSlot(for: pack) {
                referralGatePresentation = ReferralQuizGatePresentation(id: slot, slot: slot, pack: pack)
                return
            }
            guard !pack.isReferralOnly else { return }
            presentArchetypeSubscriptionPaywall(for: pack)
            return
        }
        guard let result = packProfile.result(for: pack) else {
            openPackQuiz(pack)
            return
        }
        packAnalysisPresentation = PackAnalysisPresentation(
            id: pack.id,
            pack: pack,
            result: result
        )
    }

    private func openPackFromDeepLink(packId: String) {
        let pack = RidgitsArchetypePack.catalog.first(where: { $0.id == packId })
            ?? RidgitsArchetypePack.referralCatalog.first(where: { $0.id == packId })
        guard let pack else { return }
        if hasPackAccess(pack) {
            openPackQuiz(pack)
        } else if let slot = referralGateSlot(for: pack) {
            referralGatePresentation = ReferralQuizGatePresentation(id: slot, slot: slot, pack: pack)
        } else if !pack.isReferralOnly {
            presentArchetypeSubscriptionPaywall(for: pack)
        }
    }

    private func presentArchetypeSubscriptionPaywall(for pack: RidgitsArchetypePack) {
        if pack.ultraOnly {
            subscriptionPaywallHighlight = .ultra
            subscriptionPaywallHeadline = "Take \(pack.title)"
            subscriptionPaywallSubheadline = "Ultra unlocks exclusive archetype quizzes — \(ridgitsStore.priceLine(tier: .ultra, billing: .yearly))/year."
        } else {
            subscriptionPaywallHighlight = .premium
            subscriptionPaywallHeadline = "Take \(pack.title)"
            subscriptionPaywallSubheadline = "Premium unlocks additional archetype quizzes — \(ridgitsStore.priceLine(tier: .premium, billing: .yearly))/year."
        }
        showSubscriptionPaywall = true
    }

    private func openPackQuiz(_ pack: RidgitsArchetypePack, forceRetake: Bool = false) {
        packQuizPresentation = PackQuizPresentation(
            id: pack.id,
            pack: pack,
            forceRetake: forceRetake
        )
    }

    @MainActor
    private func openFullResults() async {
        guard let uid = authManager.currentUser?.uid else { return }
        do {
            guard let progress = try await RidgitsFirebaseClient.shared.fetchQuizProgress(uid: uid),
                  progress.completed || QuizCatalog.hasEnoughPersonalityAnswers(in: progress.answers) else {
                quizIncompleteAlert = true
                return
            }
            fullResultsPresentation = QuizFullResultsPresentation(
                archetypeName: archetypeName,
                archetypeDescription: archetypeDescription,
                scores: RidgitsQuizCompatibility.dimensionAverages(from: progress),
                profile: profile,
                insights: RidgitsQuizCompatibility.insights(from: progress)
            )
        } catch {
            quizIncompleteAlert = true
        }
    }

    @MainActor
    private func handleModifyQuizDismissed() async {
        showModifyQuiz = false
        guard let uid = authManager.currentUser?.uid else { return }
        _ = try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)
        await loadDashboardData()
    }

    @MainActor
    /// The app is usually resumed, not relaunched, so nothing on screen would otherwise reload.
    /// Matches decide for themselves whether their cached lists are old enough to fetch again.
    private func refreshAfterReturningToForeground() async {
        guard authManager.currentUser != nil else { return }
        if let lastDashboardLoad, Date().timeIntervalSince(lastDashboardLoad) > 5 * 60 {
            await loadDashboardData()
        } else {
            await ridgitsStore.refreshAccessInBackground()
        }
        await matchesViewModel.load(access: RidgitsNearbySearchAccess.from(store: ridgitsStore))
    }

    /// Each piece is independent, so they load together and Home fills in as fast as its slowest
    /// request instead of the sum of all of them.
    private func loadDashboardData() async {
        lastDashboardLoad = Date()
        guard let uid = authManager.currentUser?.uid else {
            await ridgitsStore.refreshAccessInBackground()
            return
        }

        if profileCode == nil, let cachedCode = RidgitsProfileCache.shared.profileCode(for: uid) {
            profileCode = cachedCode
        }

        async let profileLoad: Void = loadProfile()
        async let accessLoad: Void = ridgitsStore.refreshAccessInBackground()
        async let archetypeLoad: Void = loadArchetype(uid: uid)
        async let codeLoad = RidgitsFirebaseClient.shared.fetchProfileCode(uid: uid)
        async let packLoad = RidgitsFirebaseClient.shared.fetchPackProfile(uid: uid)

        if let code = await codeLoad {
            profileCode = code
        }
        packProfile = await packLoad
        _ = await (profileLoad, accessLoad, archetypeLoad)

        refreshNearbyPresence()
    }

    /// The archetype is read from the quiz record, so any repair to that record has to land first.
    private func loadArchetype(uid: String) async {
        _ = try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)
        if let archetype = await RidgitsFirebaseClient.shared.fetchQuizArchetype(uid: uid) {
            archetypeName = archetype.name
            if !archetype.description.isEmpty {
                archetypeDescription = archetype.description
            }
        }
    }

    private func refreshNearbyPresence() {
        let displayName = profile?.name ?? authManager.currentUser?.displayName ?? ""
        let uid = authManager.currentUser?.uid
        nearbyPresence.updateShareListening(
            isSignedIn: authManager.userIsLoggedIn,
            displayName: displayName,
            userId: uid
        )
        let hasAccess = ridgitsStore.hasExtendedNearbyRadius || ridgitsStore.hasWebSubscription
        nearbyPresence.updateEligibility(
            isSignedIn: authManager.userIsLoggedIn,
            profileComplete: profile?.isCompleteForMatching ?? false,
            hasNearbyAccess: hasAccess,
            displayName: displayName,
            userId: uid
        )
    }

    private func hydrateCachedProfile() {
        guard let uid = authManager.currentUser?.uid else { return }
        if profile == nil, let cached = RidgitsProfileCache.shared.profile(for: uid) {
            profile = cached
        }
        if profileCode == nil, let cachedCode = RidgitsProfileCache.shared.profileCode(for: uid) {
            profileCode = cachedCode
            refreshNearbyPresence()
        }
    }

    private func loadProfile() async {
        guard let uid = authManager.currentUser?.uid else { return }
        if profile == nil, let cached = RidgitsProfileCache.shared.profile(for: uid) {
            profile = cached
        }
        if let loaded = try? await RidgitsFirebaseClient.shared.fetchUserProfile(uid: uid) {
            profile = loaded
        }
    }

    private func reloadPackProfile() async {
        guard let uid = authManager.currentUser?.uid else { return }
        packProfile = await RidgitsFirebaseClient.shared.fetchPackProfile(uid: uid)
    }

    @MainActor
    private func openIncomingInboxPassIfNeeded() async {
        guard let incomingInboxPass else { return }
        defer { self.incomingInboxPass = nil }

        let userId = incomingInboxPass.userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userId.isEmpty else { return }

        if let match = await matchesViewModel.resolveMatch(for: userId) {
            homeInboxSelectedMatch = match
        }

        if let passId = incomingInboxPass.passId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !passId.isEmpty {
            try? await RidgitsAPIClient.shared.markRidgitPassSeen(passId: passId, profileVisited: true)
        }
    }
}

private struct IncomingInboxPass: Identifiable, Equatable {
    let userId: String
    let passId: String?

    var id: String {
        "\(userId):\(passId ?? "")"
    }
}

private struct IncomingRidgit: Identifiable {
    let id: String
}
