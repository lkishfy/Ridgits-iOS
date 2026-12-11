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
    @State private var showsAllCommunityArchetypes = false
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
                VStack(alignment: .leading, spacing: 36) {
                    homeHeader
                    communityBento
                    archetypeHero
                    if RidgitsFeatureFlags.quickToolsEnabled {
                        quickToolsSection
                    }
                    quizzesSection
                    suggestTile
                }
                .padding(.horizontal, 16)
                .onAppear { communityStats.startListening() }
                .onDisappear { communityStats.stopListening() }
                .ridgitsTabBarScrollTracking()
                .padding(.top, 12)
                .ridgitsFloatingTabBarPadding()
            }
            .coordinateSpace(name: "ridgitsTabScroll")
            .background(RidgitsTile.page)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(RidgitsTile.page, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)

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

    // MARK: Home (tile-based)

    /// Top bar: who you are on the left, a round invite button on the right.
    private var homeHeader: some View {
        HStack(spacing: 12) {
            RidgitsCachedProfileImage(remoteURL: (profile?.image.isEmpty == false) ? profile?.image : nil) {
                RidgitsTile.card
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(homeFirstName.isEmpty ? "Welcome back" : homeFirstName)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(RidgitsTile.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let profileCode {
                    profileCodeButton(profileCode)
                }
            }

            Spacer(minLength: 8)

            ShareLink(
                item: RidgitsAppLinks.appStoreURL,
                subject: Text("Ridgits"),
                message: Text("Take personality quizzes and find compatible people nearby — only on Ridgits.")
            ) {
                Image(systemName: "person.badge.plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(RidgitsTile.ink)
                    .frame(width: 44, height: 44)
                    .background(RidgitsTile.card, in: Circle())
            }
            .accessibilityLabel("Invite a friend")
        }
    }

    /// The code friends use to compare with you. Tapping copies it.
    private func profileCodeButton(_ code: String) -> some View {
        Button {
            UIPasteboard.general.string = code
            didCopyProfileCode = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                didCopyProfileCode = false
            }
        } label: {
            HStack(spacing: 5) {
                Text(didCopyProfileCode ? "Copied" : code)
                    .font(.system(size: 14, weight: .regular))
                    .monospacedDigit()
                Image(systemName: didCopyProfileCode ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .regular))
            }
            .foregroundStyle(RidgitsTile.dim)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityLabel(didCopyProfileCode ? "Profile code copied" : "Profile code \(code)")
        .accessibilityHint("Copies your code so a friend can compare with you")
    }

    private func homeSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 34, weight: .regular))
            .foregroundStyle(RidgitsTile.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// A flat block of colour with a small label at the top and its content below.
    private func homeTile<Content: View>(
        _ label: String,
        color: Color,
        minHeight: CGFloat = 0,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(RidgitsTile.ink)
            Spacer(minLength: 12)
            content()
        }
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .padding(16)
        .background(color, in: RoundedRectangle(cornerRadius: 26))
    }

    private var communityShare: (percent: Int, count: Int)? {
        guard let entry = communityStats.archetypeDistribution.first(where: { $0.name == archetypeName }),
              entry.count > 0 else { return nil }
        let total = max(communityStats.stats.totalCompleted, 1)
        return (Int((Double(entry.count) / Double(total) * 100).rounded()), entry.count)
    }

    private var visibleCommunityArchetypes: [ArchetypeDistributionEntry] {
        let all = communityStats.archetypeDistribution
        guard !showsAllCommunityArchetypes, all.count > 4 else { return all }
        var top = Array(all.prefix(4))
        if !top.contains(where: { $0.name == archetypeName }),
           let mine = all.first(where: { $0.name == archetypeName }) {
            top[3] = mine
        }
        return top
    }

    /// Community as a grid of colour tiles: the total, your share, the breakdown, then the top questions on images.
    private var communityBento: some View {
        VStack(alignment: .leading, spacing: 10) {
            homeSectionTitle("Community")
                .padding(.bottom, 6)

            HStack(spacing: 10) {
                homeTile("Quizzes completed", color: RidgitsTile.lime, minHeight: 150) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(communityStats.stats.totalCompleted.formatted())
                            .font(.system(size: 52, weight: .regular))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text("+\(communityStats.stats.displayedCompletedThisMonth.formatted()) this month")
                            .font(.system(size: 15, weight: .medium))
                    }
                    .foregroundStyle(RidgitsTile.ink)
                }
                .accessibilityElement(children: .combine)

                if let share = communityShare {
                    homeTile("Share your archetype", color: RidgitsTile.orange, minHeight: 150) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(share.percent)%")
                                .font(.system(size: 52, weight: .regular))
                                .monospacedDigit()
                            Text("\(share.count.formatted()) people")
                                .font(.system(size: 15, weight: .medium))
                        }
                        .foregroundStyle(RidgitsTile.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if !communityStats.archetypeDistribution.isEmpty {
                homeTile("Archetypes", color: RidgitsTile.card) {
                    VStack(spacing: 6) {
                        ForEach(Array(visibleCommunityArchetypes.enumerated()), id: \.element.id) { index, entry in
                            communityArchetypeRow(entry, index: index)
                        }
                        if communityStats.archetypeDistribution.count > 4 {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showsAllCommunityArchetypes.toggle()
                                }
                            } label: {
                                Text(showsAllCommunityArchetypes
                                     ? "Show fewer"
                                     : "Show all \(communityStats.archetypeDistribution.count)")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(RidgitsTile.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(RidgitsHapticPlainButtonStyle())
                        }
                    }
                }
            }

            if let question = communityStats.popularCommunityQuestion, question.upCount > 0 {
                homeImageCard(image: "AmbientDusk", label: "Top community question", text: question.questionText)
            }
            if let question = communityStats.popularOriginalQuestion, question.upCount > 0 {
                homeImageCard(image: "AmbientCopper", label: "Top original question", text: question.questionText)
            }
        }
    }

    private func communityArchetypeRow(_ entry: ArchetypeDistributionEntry, index: Int) -> some View {
        let total = max(communityStats.stats.totalCompleted, 1)
        let percent = Int((Double(entry.count) / Double(total) * 100).rounded())
        let isMine = entry.name == archetypeName
        return HStack(spacing: 8) {
            Text(entry.name)
                .font(.system(size: 17, weight: isMine ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if isMine {
                Text("You")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(RidgitsTile.ink, in: Capsule())
            }
            Spacer(minLength: 8)
            Text("\(percent)%")
                .font(.system(size: 17, weight: isMine ? .semibold : .regular))
                .monospacedDigit()
        }
        .foregroundStyle(RidgitsTile.ink)
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(RidgitsTile.rowColor(index), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.name)\(isMine ? ", your archetype" : ""): \(percent) percent")
    }

    /// Words over one of the ambient photographs. A flat dark veil keeps white text readable on any of them.
    private func homeImageCard(image: String, label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 40)
            Text(text)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.white)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .padding(18)
        .background {
            Image(image)
                .resizable()
                .scaledToFill()
                .overlay(Color.black.opacity(0.28))
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .accessibilityElement(children: .combine)
    }

    /// Your archetype over an ambient photograph, with its three actions as pills.
    private var archetypeHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your archetype")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.white.opacity(0.85))

            // Leaves the upper part of the photograph clear so its subject shows above the text.
            Spacer(minLength: 220)

            Text(archetypeName)
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)

            if !archetypeDescription.isEmpty {
                Text(archetypeDescription)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }

            HStack(spacing: 8) {
                archetypeHeroAction("Results", primary: true) {
                    Task { await openFullResults() }
                }
                archetypeHeroAction("Compare", primary: false) {
                    showCompareProfiles = true
                }
                archetypeHeroAction("Edit", primary: false) {
                    showModifyQuiz = true
                }
            }
            .padding(.top, 20)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(18)
        .background {
            Image("AmbientRider")
                .resizable()
                .scaledToFill()
                .overlay(Color.black.opacity(0.3))
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
    }

    private func archetypeHeroAction(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(primary ? RidgitsTile.ink : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(primary ? Color.white : Color.white.opacity(0.22), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    private var quizzesSection: some View {
        VStack(alignment: .leading, spacing: 22) {
            homeSectionTitle("Quizzes")
            quizCarousel("Unlock with friends", packs: RidgitsArchetypePack.referralCatalog, startIndex: 0)
            quizCarousel(
                "More archetypes",
                packs: RidgitsArchetypePack.catalog,
                startIndex: RidgitsArchetypePack.referralCatalog.count
            )
        }
    }

    /// A row of tall colour cards you swipe through sideways. It bleeds past the page margin so the
    /// next card peeks in and the row reads as scrollable.
    private func quizCarousel(_ title: String, packs: [RidgitsArchetypePack], startIndex: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(RidgitsTile.dim)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(packs.enumerated()), id: \.element.id) { index, pack in
                        quizCard(pack, backdrop: quizCardBackdrop(startIndex + index))
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    private enum QuizCardBackdrop {
        case color(Color)
        case image(String)

        /// Black on a colour tile, white on a photograph.
        var foreground: Color {
            switch self {
            case .color: return RidgitsTile.ink
            case .image: return .white
            }
        }
    }

    /// Photographs alternate with colour tiles. No photograph appears twice on Home: the hero,
    /// the question cards and the suggest card have their own, and each of these is used for one
    /// quiz card. Once they run out, the remaining cards are colour tiles.
    private func quizCardBackdrop(_ index: Int) -> QuizCardBackdrop {
        let images = [
            "AmbientStreet", "AmbientEmber", "AmbientMeadow", "AmbientGlow",
            "AmbientSky", "AmbientBloom", "AmbientHaze",
        ]
        let colors = [RidgitsTile.lilac, RidgitsTile.lime, RidgitsTile.orange, RidgitsTile.sky, RidgitsTile.peach]
        if index % 2 == 0, index / 2 < images.count {
            return .image(images[index / 2])
        }
        return .color(colors[index % colors.count])
    }

    private func quizCard(_ pack: RidgitsArchetypePack, backdrop: QuizCardBackdrop) -> some View {
        let hasAccess = hasPackAccess(pack)
        let result = hasAccess ? packProfile.result(for: pack) : nil
        let status: (icon: String, label: String)? = {
            if result != nil { return ("checkmark", "Done") }
            if hasAccess { return nil }
            if pack.isReferralOnly, let slot = pack.referralSlot {
                return ("lock.fill", RidgitsReferralLimits.referralsRequiredLabel(for: slot))
            }
            return ("lock.fill", "Locked")
        }()

        return Button {
            if result != nil {
                handleViewPackAnalysis(pack)
            } else {
                handlePackSelection(pack)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: RidgitsIconName.withoutStars(pack.icon))
                        .font(.system(size: 22, weight: .regular))
                    Spacer(minLength: 4)
                    if let status {
                        HStack(spacing: 4) {
                            Image(systemName: status.icon)
                                .font(.system(size: 10, weight: .semibold))
                            Text(status.label)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(backdrop.foreground.opacity(0.18), in: Capsule())
                    }
                }
                Spacer(minLength: 12)
                Text(result?.name ?? pack.title)
                    .font(.system(size: 22, weight: .regular))
                    .lineSpacing(1)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(backdrop.foreground)
            .padding(16)
            .frame(width: 168, height: 200, alignment: .topLeading)
            .background {
                switch backdrop {
                case .color(let color):
                    color
                case .image(let name):
                    Image(name)
                        .resizable()
                        .scaledToFill()
                        .overlay(Color.black.opacity(0.3))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26))
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityLabel("\(pack.title)\(status.map { ", \($0.label)" } ?? "")")
    }

    /// Suggest a question, over the pale dunes photograph. It is light enough to carry dark text,
    /// so it gets a white veil where the others get a dark one.
    private var suggestTile: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What should we ask next?")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(RidgitsTile.ink)
                .fixedSize(horizontal: false, vertical: true)

            if communityStats.questionSubmitStatus == .success {
                Label("Thanks, we got it", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(RidgitsTile.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(RidgitsTile.lime, in: Capsule())
            } else {
                TextField(
                    "",
                    text: $communityStats.questionDraft,
                    prompt: Text("Your question").foregroundStyle(RidgitsTile.dim),
                    axis: .vertical
                )
                .lineLimit(2...5)
                .font(.system(size: 17))
                .foregroundStyle(RidgitsTile.ink)
                .tint(RidgitsTile.ink)
                .padding(14)
                .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                .disabled(communityStats.isSubmittingQuestion)
                .onChange(of: communityStats.questionDraft) { _, newValue in
                    if newValue.count > 500 {
                        communityStats.questionDraft = String(newValue.prefix(500))
                    }
                }

                if communityStats.questionSubmitStatus == .error {
                    Text("That didn't send. Try again.")
                        .font(.system(size: 15))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                let isEmpty = communityStats.questionDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    Task { await communityStats.submitQuestionIdea() }
                } label: {
                    Text(communityStats.isSubmittingQuestion ? "Sending…" : "Send")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RidgitsTile.ink.opacity(isEmpty ? 0.3 : 1), in: Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .disabled(communityStats.isSubmittingQuestion || isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            Image("AmbientDune")
                .resizable()
                .scaledToFill()
                .overlay(Color.white.opacity(0.2))
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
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
