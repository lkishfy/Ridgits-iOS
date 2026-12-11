import SwiftUI

struct AdditionalArchetypesSection: View {
    @EnvironmentObject private var ridgitsStore: RidgitsStore

    let packProfile: RidgitsPackProfile
    let ownsBundle: Bool
    @Binding var showAll: Bool
    let onSelectPack: (RidgitsArchetypePack) -> Void
    let onViewAnalysis: (RidgitsArchetypePack) -> Void

    private static let collapsedCount = 3

    private var visiblePacks: [RidgitsArchetypePack] {
        if showAll {
            return RidgitsArchetypePack.catalog
        }
        return Array(RidgitsArchetypePack.catalog.prefix(Self.collapsedCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("More archetypes")
                    .font(RidgitsTypography.headline(22))
                    .foregroundStyle(RidgitsColors.textHeadline)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 6)

            ForEach(Array(visiblePacks.enumerated()), id: \.element.id) { index, pack in
                if index > 0 {
                    RidgitsSectionDivider().padding(.leading, 72)
                }
                row(for: pack)
            }

            if RidgitsArchetypePack.catalog.count > Self.collapsedCount {
                RidgitsSectionDivider()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showAll.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(showAll
                             ? "Show fewer"
                             : "Show all \(RidgitsArchetypePack.catalog.count)")
                            .font(RidgitsTypography.label(15))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .rotationEffect(.degrees(showAll ? 180 : 0))
                    }
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func row(for pack: RidgitsArchetypePack) -> some View {
        let hasAccess = packProfile.hasAccess(
            to: pack,
            ownsBundle: ownsBundle,
            membershipTier: ridgitsStore.membershipTier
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
                } else if let tier = pack.requiredMembershipTier {
                    // The membership badge shows which plan opens this quiz.
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(RidgitsColors.textSecondary)
                        RidgitsVerifiedBadge(tier: tier, size: 22)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .overlay(Capsule().stroke(RidgitsColors.border, lineWidth: 1))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Locked. Needs a membership")
                } else {
                    QuizPackStatus(kind: .take)
                }
            }
        }
    }
}

struct CommunitySection: View {
    /// Home shows the community's numbers at the top and the two ways to take part at the bottom.
    enum Part {
        case stats
        case inviteAndSuggest
    }

    let userArchetypeName: String
    let part: Part
    /// Owned by Home so both parts share one live feed.
    @ObservedObject var statsViewModel: CommunityStatsViewModel
    @State private var showsAllArchetypes = false

    private static let collapsedArchetypeCount = 3

    /// The biggest few, always including yours, until "Show all" is tapped.
    private var visibleArchetypes: [ArchetypeDistributionEntry] {
        let all = statsViewModel.archetypeDistribution
        guard !showsAllArchetypes, all.count > Self.collapsedArchetypeCount else { return all }
        var top = Array(all.prefix(Self.collapsedArchetypeCount))
        if !top.contains(where: { $0.name == userArchetypeName }),
           let mine = all.first(where: { $0.name == userArchetypeName }) {
            top.append(mine)
        }
        return top
    }

    var body: some View {
        switch part {
        case .stats:
            VStack(alignment: .leading, spacing: 12) {
                RidgitsSectionLabel(title: "Community")
                if statsViewModel.isLoading {
                    Text("Loading community stats…")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 40)
                        .ridgitsHomeCard()
                } else {
                    communityCard
                    ForEach(popularQuestions, id: \.label) { item in
                        RidgitsStatementCard(label: item.label, text: "\u{201C}\(item.question)\u{201D}")
                    }
                }
            }
        case .inviteAndSuggest:
            VStack(alignment: .leading, spacing: 28) {
                inviteCard
                suggestQuestionBlock
                    .padding(20)
                    .ridgitsHomeCard()
            }
        }
    }

    /// The one dark block on Home, so the invite stands apart from everything informational.
    private var inviteCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(RidgitsColors.charcoal)
                .frame(width: 52, height: 52)
                .background(RidgitsColors.trieAccent, in: Circle())
                .accessibilityHidden(true)

            Text("Invite your friends")
                .font(RidgitsTypography.display(26))
                .foregroundStyle(.white)

            ShareLink(
                item: RidgitsAppLinks.appStoreURL,
                subject: Text("Ridgits"),
                message: Text("Take personality quizzes and find compatible people nearby — only on Ridgits.")
            ) {
                Text("Invite someone")
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.charcoal)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(.white, in: Capsule())
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 26)
        .background(RidgitsColors.charcoal)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    /// The total, then where you sit in it: the count means more next to your own archetype.
    private var communityCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(statsViewModel.stats.totalCompleted.formatted())
                    .font(RidgitsTypography.display(64))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .monospacedDigit()
                Text("quizzes completed")
                    .font(RidgitsTypography.body(17))
                    .foregroundStyle(RidgitsColors.textSecondary)
                monthlyActivityBadge
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .accessibilityElement(children: .combine)

            if let userShareLine {
                RidgitsFullWidthDivider()
                Text(userShareLine)
                    .font(RidgitsTypography.display(22))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }

            if !statsViewModel.archetypeDistribution.isEmpty {
                RidgitsFullWidthDivider()
                VStack(spacing: 16) {
                    ForEach(visibleArchetypes) { entry in
                        archetypeRow(entry)
                    }
                    if statsViewModel.archetypeDistribution.count > visibleArchetypes.count || showsAllArchetypes {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showsAllArchetypes.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(showsAllArchetypes
                                     ? "Show fewer"
                                     : "Show all \(statsViewModel.archetypeDistribution.count)")
                                    .font(RidgitsTypography.label(15))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .rotationEffect(.degrees(showsAllArchetypes ? 180 : 0))
                            }
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RidgitsHapticPlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 8)
            }
        }
        .ridgitsHomeCard()
    }

    private var userShareLine: String? {
        guard let entry = statsViewModel.archetypeDistribution.first(where: { $0.name == userArchetypeName }),
              entry.count > 0 else { return nil }
        let total = max(statsViewModel.stats.totalCompleted, 1)
        let percent = Int((Double(entry.count) / Double(total) * 100).rounded())
        return "\(percent)% share your archetype."
    }

    private var monthlyActivityBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(RidgitsColors.forestGreen)
                .frame(width: 7, height: 7)

            Text("\(statsViewModel.stats.displayedCompletedThisMonth.formatted()) this month")
                .font(RidgitsTypography.label(14))
                .foregroundStyle(RidgitsColors.forestGreenDark)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RidgitsColors.forestGreenLight)
        .clipShape(Capsule())
    }

    private var popularQuestions: [(label: String, question: String)] {
        var items: [(label: String, question: String)] = []
        if let question = statsViewModel.popularCommunityQuestion, question.upCount > 0 {
            items.append(("Top community question", question.questionText))
        }
        if let question = statsViewModel.popularOriginalQuestion, question.upCount > 0 {
            items.append(("Top original question", question.questionText))
        }
        return items
    }

    private var suggestQuestionBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What should we ask next?")
                .font(RidgitsTypography.display(24))
                .foregroundStyle(RidgitsColors.textHeadline)

            if statsViewModel.questionSubmitStatus == .success {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(Color(hex: 0x22C55E))
                    Text("Thanks for your suggestion!")
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(Color(hex: 0x16A34A))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color(hex: 0xF0FDF4))
                .overlay(
                    RoundedRectangle(cornerRadius: RidgitsRadius.md)
                        .stroke(Color(hex: 0x86EFAC), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
            } else {
                VStack(spacing: 10) {
                    TextField(
                        "Your question",
                        text: $statsViewModel.questionDraft,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                    .font(RidgitsTypography.body(16))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(RidgitsColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: RidgitsRadius.md)
                            .stroke(RidgitsColors.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    .disabled(statsViewModel.isSubmittingQuestion)
                    .onChange(of: statsViewModel.questionDraft) { _, newValue in
                        if newValue.count > 500 {
                            statsViewModel.questionDraft = String(newValue.prefix(500))
                        }
                    }

                    if statsViewModel.questionSubmitStatus == .error {
                        Text("Something went wrong. Please try again.")
                            .font(RidgitsTypography.caption(14))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    HStack {
                        Text("\(statsViewModel.questionDraft.count)/500")
                            .font(RidgitsTypography.caption(13))
                            .foregroundStyle(RidgitsColors.textMuted)

                        Spacer()

                        Button {
                            Task { await statsViewModel.submitQuestionIdea() }
                        } label: {
                            Text(statsViewModel.isSubmittingQuestion ? "Sending…" : "Submit")
                                .font(RidgitsTypography.label(15))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(RidgitsColors.ctaBlack)
                                .clipShape(Capsule())
                                .opacity(
                                    statsViewModel.isSubmittingQuestion
                                        || statsViewModel.questionDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? 0.5
                                        : 1
                                )
                        }
                        .buttonStyle(RidgitsHapticPlainButtonStyle())
                        .disabled(
                            statsViewModel.isSubmittingQuestion
                                || statsViewModel.questionDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }
            }
        }
    }

    private func archetypeRow(_ entry: ArchetypeDistributionEntry) -> some View {
        let total = max(statsViewModel.stats.totalCompleted, 1)
        let share = Double(entry.count) / Double(total)
        let isUserArchetype = entry.name == userArchetypeName

        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text(entry.name)
                    .font(.system(size: 15, weight: isUserArchetype ? .semibold : .regular))
                    .foregroundStyle(isUserArchetype ? RidgitsColors.textHeadline : RidgitsColors.textSecondary)
                if isUserArchetype {
                    Text("You")
                        .font(RidgitsTypography.label(11))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(RidgitsColors.forestGreen, in: Capsule())
                }
                Spacer(minLength: 8)
                Text("\(Int((share * 100).rounded()))%")
                    .font(.system(size: 15, weight: isUserArchetype ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isUserArchetype ? RidgitsColors.textHeadline : RidgitsColors.textSecondary)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(RidgitsColors.hoverSurface)
                    Capsule()
                        .fill(isUserArchetype ? RidgitsColors.forestGreen : Color(hex: 0xCFCFCF))
                        .frame(width: max(6, geometry.size.width * share))
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.name)\(isUserArchetype ? ", your archetype" : ""): \(Int((share * 100).rounded())) percent")
    }
}
