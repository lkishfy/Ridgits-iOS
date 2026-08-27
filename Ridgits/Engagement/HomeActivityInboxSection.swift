import SwiftUI

/// Pokes + quiz activity inbox surfaced on the home tab (especially when Messages is hidden).
struct HomeActivityInboxSection: View {
    @EnvironmentObject private var pokeInbox: RidgitsPokeInbox

    @ObservedObject var matchesViewModel: MatchesViewModel
    @Binding var selectedMatch: RidgitsMatch?
    @Binding var pokeConfirmMatch: RidgitsMatch?
    @Binding var unpokeConfirmMatch: RidgitsMatch?
    @Binding var showPokePackPaywall: Bool
    @Binding var errorMessage: String?

    var onViewAll: () -> Void

    private let homePreviewLimit = 5

    private var inboxBadgeCount: Int {
        pokeInbox.unseenCount
    }

    private var previewReceivedPokes: [RidgitsPoke] {
        let actionable = pokeInbox.actionableReceivedPokes
        let seen = pokeInbox.receivedPokesSorted.filter { !$0.isActionable }
        return Array((actionable + seen).prefix(homePreviewLimit))
    }

    private var hasInboxActivity: Bool {
        !pokeInbox.receivedPokesSorted.isEmpty || !pokeInbox.sentPokesSorted.isEmpty
    }

    private var pokeSubtitle: String {
        RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled
            ? "Poked you"
            : "Poked you · Take their quiz"
    }

    var body: some View {
        RidgitsDashboardCard(edgeToEdge: true) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)

                Rectangle()
                    .fill(RidgitsColors.border)
                    .frame(height: 1)

                if hasInboxActivity {
                    quizUnlockHint
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 4)

                    ForEach(previewReceivedPokes) { poke in
                        PokeInboxRow(
                            poke: poke,
                            sentPokeBack: pokeInbox.sentPokeIdsByUser[poke.fromUserId] != nil,
                            subtitle: pokeSubtitle,
                            onViewProfile: { Task { await openPokeProfile(poke) } },
                            onPokeBack: { Task { await pokeBack(poke) } }
                        )

                        if poke.id != previewReceivedPokes.last?.id {
                            Rectangle()
                                .fill(RidgitsColors.borderLight)
                                .frame(height: 1)
                                .padding(.leading, 72)
                        }
                    }

                    if pokeInbox.receivedPokesSorted.count > homePreviewLimit {
                        seeAllButton
                    }
                } else {
                    emptyInbox
                        .padding(16)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(width: 32, height: 32)

                if inboxBadgeCount > 0 {
                    Text(inboxBadgeCount > 99 ? "99+" : "\(inboxBadgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, inboxBadgeCount > 9 ? 4 : 0)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(RidgitsColors.destructive)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Inbox")
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)

                Text("Pokes and quiz updates")
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }

            Spacer(minLength: 0)

            if hasInboxActivity {
                Button(action: onViewAll) {
                    Text("Matches")
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .underline()
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        }
    }

    private var quizUnlockHint: some View {
        HStack(spacing: 10) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: 0x7C3AED))
                .frame(width: 28, height: 28)
                .background(Color(hex: 0xEDE9FE))
                .clipShape(Circle())

            Text("Pass each other's Ridgit quiz to unlock Instagram or TikTok in the app.")
                .font(RidgitsTypography.caption(12))
                .foregroundStyle(RidgitsColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Color(hex: 0xF5F3FF))
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }

    private var seeAllButton: some View {
        Button(action: onViewAll) {
            Text("See all pokes in Matches")
                .font(RidgitsTypography.label(13))
                .foregroundStyle(RidgitsColors.textHeadline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .overlay(alignment: .top) {
            Rectangle()
                .fill(RidgitsColors.borderLight)
                .frame(height: 1)
        }
    }

    private var emptyInbox: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.slash")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(RidgitsColors.textMuted)
                .frame(width: 36, height: 36)
                .background(RidgitsColors.hoverSurface)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("No pokes or quiz updates yet")
                    .font(RidgitsTypography.label(14))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Text("When someone pokes you or passes your quiz, it shows up here.")
                    .font(RidgitsTypography.caption(12))
                    .foregroundStyle(RidgitsColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @MainActor
    private func openPokeProfile(_ poke: RidgitsPoke) async {
        try? await RidgitsAPIClient.shared.markPokeSeen(
            pokeId: poke.id,
            profileVisited: true
        )

        if let match = await matchesViewModel.resolveMatch(for: poke.fromUserId) {
            selectedMatch = match
        }
    }

    @MainActor
    private func pokeBack(_ poke: RidgitsPoke) async {
        try? await RidgitsAPIClient.shared.markPokeSeen(
            pokeId: poke.id,
            profileVisited: false
        )

        guard let match = await matchesViewModel.resolveMatch(for: poke.fromUserId) else { return }
        await requestPoke(for: match)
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
    private func requestPoke(for match: RidgitsMatch) async {
        let alreadySent = pokeInbox.sentPokeIdsByUser[match.userId] != nil
        switch await matchesViewModel.preflightPoke(alreadySent: alreadySent) {
        case .alreadySent:
            return
        case .noCredits:
            showPokePackPaywall = true
        case .ready:
            pokeConfirmMatch = match
        }
    }
}
