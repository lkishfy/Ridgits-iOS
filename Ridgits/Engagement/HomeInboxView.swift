import SwiftUI

/// Full inbox tab — pokes and quiz activity with swipe archive / delete.
struct HomeInboxView: View {
    @EnvironmentObject private var pokeInbox: RidgitsPokeInbox
    @Environment(\.dismiss) private var dismiss

    var isEmbeddedInTab: Bool = false

    @ObservedObject var matchesViewModel: MatchesViewModel

    @Binding var selectedMatch: RidgitsMatch?
    @Binding var pokeConfirmMatch: RidgitsMatch?
    @Binding var unpokeConfirmMatch: RidgitsMatch?
    @Binding var showPokePackPaywall: Bool
    @Binding var errorMessage: String?

    @State private var filter: InboxFilter = .all
    @State private var activeQuizRidgitId: String?
    @State private var passerActiveRidgitIds: [String: String] = [:]

    private var allReceived: [RidgitsPoke] { pokeInbox.receivedPokesSorted }
    private var newReceived: [RidgitsPoke] { pokeInbox.actionableReceivedPokes }
    private var earlierReceived: [RidgitsPoke] {
        allReceived.filter { !$0.isActionable }
    }
    private var allSent: [RidgitsPoke] { pokeInbox.sentPokesSorted }

    private var allQuizPasses: [RidgitsRidgitPass] { pokeInbox.receivedRidgitPassesSorted }
    private var newQuizPasses: [RidgitsRidgitPass] { pokeInbox.actionableRidgitPasses }
    private var earlierQuizPasses: [RidgitsRidgitPass] {
        allQuizPasses.filter { !$0.isActionable }
    }

    private var hasAnyActivity: Bool {
        !allReceived.isEmpty || !allSent.isEmpty || !allQuizPasses.isEmpty
    }

    private var isFilteredEmpty: Bool {
        switch filter {
        case .all:
            return allReceived.isEmpty && allSent.isEmpty && allQuizPasses.isEmpty
        case .unread:
            return newReceived.isEmpty && newQuizPasses.isEmpty
        }
    }

    private var pokeSubtitle: String {
        RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
            ? "Poked you"
            : "Poked you · Take their quiz"
    }

    var body: some View {
        if isEmbeddedInTab {
            inboxContent
        } else {
            NavigationStack {
                inboxContent
            }
        }
    }

    @ViewBuilder
    private var inboxContent: some View {
        Group {
            if isFilteredEmpty && filter == .all && !hasAnyActivity {
                emptyState
            } else if isFilteredEmpty {
                filteredEmptyState
            } else {
                inboxList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(InboxTabChrome(isEmbeddedInTab: isEmbeddedInTab))
        .background(RidgitsColors.feedBackground.ignoresSafeArea())
        .toolbar {
            if !isEmbeddedInTab {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .toolbar(isEmbeddedInTab ? .hidden : .visible, for: .navigationBar)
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
        .task {
            await refreshPasserRidgitIds()
        }
        .onChange(of: pokeInbox.receivedRidgitPasses.map(\.id)) { _, _ in
            Task { await refreshPasserRidgitIds() }
        }
    }

    // MARK: - List

    private var inboxList: some View {
        List {
            Section {
                inboxPageHeader
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(RidgitsColors.feedBackground)
            }

            if !newQuizPasses.isEmpty || !newReceived.isEmpty {
                Section {
                    if !newQuizPasses.isEmpty {
                        quizUnlockHint
                            .listRowBackground(RidgitsTile.stone)
                            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                            .listRowSeparator(.hidden)
                    }

                    ForEach(newQuizPasses) { pass in
                        ridgitPassRow(pass)
                    }

                    ForEach(newReceived) { poke in
                        receivedPokeRow(poke)
                    }
                } header: {
                    sectionLabel("New")
                }
            }

            if filter == .all, !earlierQuizPasses.isEmpty || !earlierReceived.isEmpty {
                Section {
                    ForEach(earlierQuizPasses) { pass in
                        ridgitPassRow(pass)
                    }

                    ForEach(earlierReceived) { poke in
                        receivedPokeRow(poke)
                    }
                } header: {
                    sectionLabel("Earlier")
                }
            }

            if filter == .all, !allSent.isEmpty {
                Section {
                    ForEach(allSent) { poke in
                        sentPokeRow(poke)
                    }
                } header: {
                    sectionLabel("Sent")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(RidgitsColors.feedBackground)
    }

    @ViewBuilder
    private func ridgitPassRow(_ pass: RidgitsRidgitPass) -> some View {
        RidgitPassInboxRow(
            pass: pass,
            passerHasQuiz: passerActiveRidgitIds[pass.passerUserId] != nil,
            onViewProfile: { Task { await openPassProfile(pass) } },
            onTakeQuiz: { Task { await takePasserQuiz(pass) } }
        )
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if pass.isActionable {
                Button {
                    Task { await archiveRidgitPass(pass) }
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }
                .tint(RidgitsColors.textSecondary)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                Task { await deleteRidgitPass(pass) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(RidgitsColors.surface)
    }

    @ViewBuilder
    private func receivedPokeRow(_ poke: RidgitsPoke) -> some View {
        PokeInboxRow(
            poke: poke,
            sentPokeBack: pokeInbox.sentPokeIdsByUser[poke.fromUserId] != nil,
            subtitle: pokeSubtitle,
            onViewProfile: { Task { await openPokeProfile(poke) } },
            onPokeBack: { Task { await pokeBack(poke) } }
        )
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if poke.isActionable {
                Button {
                    Task { await archiveReceivedPoke(poke) }
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }
                .tint(RidgitsColors.textSecondary)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                Task { await deleteReceivedPoke(poke) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(RidgitsColors.surface)
    }

    @ViewBuilder
    private func sentPokeRow(_ poke: RidgitsPoke) -> some View {
        SentPokeInboxRow(
            poke: poke,
            onViewProfile: { Task { await openSentPokeProfile(poke) } }
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await deleteSentPoke(poke) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(RidgitsColors.surface)
    }

    // MARK: - Header

    /// The page's title over a photograph, with the unread count as a chip, then the filter.
    private var inboxPageHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            inboxHero

            if hasAnyActivity {
                Picker("Filter", selection: $filter) {
                    ForEach(InboxFilter.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    /// Plain page title, the same as the Ridgits and Peer support pages, with one line under it.
    private var inboxHero: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Inbox")
                    .font(RidgitsTypography.display(34))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .accessibilityAddTraits(.isHeader)
                if pokeInbox.unseenCount > 0 {
                    Text("\(pokeInbox.unseenCount) new")
                        .font(RidgitsFont.font(13, .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(RidgitsTile.ink, in: Capsule())
                }
            }
            Text("Pokes and quiz passes")
                .font(RidgitsTypography.body(15))
                .foregroundStyle(RidgitsColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }

    // MARK: - Empty states

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            inboxHero
            // A white card with the tray icon, so an empty Inbox still looks like the rest of the app.
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "tray")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(width: 44, height: 44)
                    .background(RidgitsTile.stone, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing yet")
                        .font(RidgitsFont.font(17, .medium))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("Pokes and quiz passes show up here.")
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .ridgitsHomeCard()
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var filteredEmptyState: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(RidgitsColors.textMuted)
            Text("You're all caught up")
                .font(RidgitsTypography.headline(17))
                .foregroundStyle(RidgitsColors.textHeadline)
            Text("No unread pokes or quiz updates.")
                .font(RidgitsTypography.body(15))
                .foregroundStyle(RidgitsColors.textSecondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 32)
    }

    // MARK: - Sub-views

    private var quizUnlockHint: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RidgitsTile.ink)
                .clipShape(Circle())

            Text("Pass each other's quiz to unlock socials.")
                .font(RidgitsTypography.body(15))
                .foregroundStyle(RidgitsColors.textHeadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(RidgitsTypography.label(15))
            .foregroundStyle(RidgitsColors.textSecondary)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 4, trailing: 0))
    }

    // MARK: - Actions

    @MainActor
    private func refreshPasserRidgitIds() async {
        let userIds = Set(pokeInbox.receivedRidgitPasses.map(\.passerUserId))
        var updated = passerActiveRidgitIds
        for userId in userIds where updated[userId] == nil {
            let ridgits = await RidgitsFirebaseClient.shared.fetchRidgits(userId: userId, policy: .cacheFirst)
            if let ridgitId = ridgits.first?.id {
                updated[userId] = ridgitId
            }
        }
        passerActiveRidgitIds = updated
    }

    @MainActor
    private func openPassProfile(_ pass: RidgitsRidgitPass) async {
        try? await RidgitsAPIClient.shared.markRidgitPassSeen(passId: pass.id, profileVisited: true)
        if let match = await matchesViewModel.resolveMatch(for: pass.passerUserId) {
            if isEmbeddedInTab {
                selectedMatch = match
            } else {
                dismiss()
                try? await Task.sleep(for: .milliseconds(350))
                selectedMatch = match
            }
        }
    }

    @MainActor
    private func takePasserQuiz(_ pass: RidgitsRidgitPass) async {
        try? await RidgitsAPIClient.shared.markRidgitPassSeen(passId: pass.id, profileVisited: false)
        if let ridgitId = passerActiveRidgitIds[pass.passerUserId] {
            activeQuizRidgitId = ridgitId
            return
        }
        let ridgits = await RidgitsFirebaseClient.shared.fetchRidgits(userId: pass.passerUserId, policy: .cacheFirst)
        guard let ridgitId = ridgits.first?.id else {
            errorMessage = "This user has no quiz created yet!"
            return
        }
        passerActiveRidgitIds[pass.passerUserId] = ridgitId
        activeQuizRidgitId = ridgitId
    }

    @MainActor
    private func archiveRidgitPass(_ pass: RidgitsRidgitPass) async {
        do {
            try await RidgitsAPIClient.shared.markRidgitPassSeen(passId: pass.id, profileVisited: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteRidgitPass(_ pass: RidgitsRidgitPass) async {
        do {
            try await RidgitsAPIClient.shared.dismissRidgitPass(passId: pass.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func openPokeProfile(_ poke: RidgitsPoke) async {
        try? await RidgitsAPIClient.shared.markPokeSeen(pokeId: poke.id, profileVisited: true)
        if let match = await matchesViewModel.resolveMatch(for: poke.fromUserId) {
            if isEmbeddedInTab {
                selectedMatch = match
            } else {
                dismiss()
                try? await Task.sleep(for: .milliseconds(350))
                selectedMatch = match
            }
        }
    }

    @MainActor
    private func openSentPokeProfile(_ poke: RidgitsPoke) async {
        if let match = await matchesViewModel.resolveMatch(for: poke.toUserId) {
            if isEmbeddedInTab {
                selectedMatch = match
            } else {
                dismiss()
                try? await Task.sleep(for: .milliseconds(350))
                selectedMatch = match
            }
        }
    }

    @MainActor
    private func pokeBack(_ poke: RidgitsPoke) async {
        try? await RidgitsAPIClient.shared.markPokeSeen(pokeId: poke.id, profileVisited: false)
        guard let match = await matchesViewModel.resolveMatch(for: poke.fromUserId) else { return }
        await requestPoke(for: match)
    }

    @MainActor
    private func archiveReceivedPoke(_ poke: RidgitsPoke) async {
        do {
            try await RidgitsAPIClient.shared.markPokeSeen(pokeId: poke.id, profileVisited: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteReceivedPoke(_ poke: RidgitsPoke) async {
        do {
            try await RidgitsAPIClient.shared.dismissReceivedPoke(pokeId: poke.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteSentPoke(_ poke: RidgitsPoke) async {
        do {
            try await RidgitsAPIClient.shared.unpoke(pokeId: poke.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func requestPoke(for match: RidgitsMatch) async {
        let alreadySent = pokeInbox.sentPokeIdsByUser[match.userId] != nil
        switch await matchesViewModel.preflightPoke(alreadySent: alreadySent) {
        case .alreadySent: break
        case .noCredits:   showPokePackPaywall = true
        case .ready:       pokeConfirmMatch = match
        }
    }
}

private enum InboxFilter: CaseIterable {
    case all
    case unread

    var title: String {
        switch self {
        case .all: return "All"
        case .unread: return "Unread"
        }
    }
}

private struct InboxTabChrome: ViewModifier {
    let isEmbeddedInTab: Bool

    func body(content: Content) -> some View {
        if isEmbeddedInTab {
            content
                .coordinateSpace(name: "ridgitsTabScroll")
                .ridgitsTabBarScrollTracking()
                .ridgitsFloatingTabBarPadding()
        } else {
            content
                .navigationTitle("Inbox")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
