import SwiftUI

/// Section colours for the progress bar: the deep, quiet tile colours, one per section.
enum QuizCategoryColors {
    static let track = RidgitsTile.stone

    static func color(for category: String) -> Color {
        switch category {
        case "Communication": return RidgitsTile.navy
        case "Intimacy": return RidgitsTile.oxblood
        case "Values": return RidgitsTile.forest
        case "Social": return RidgitsTile.graphite
        case "Commitment": return RidgitsTile.ink
        default: return RidgitsTile.graphite
        }
    }
}

struct QuizView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var referralStore: RidgitsReferralStore
    @StateObject private var viewModel: QuizViewModel
    @State private var preferredSelection: Set<Int> = []
    @State private var importance: QuizImportance = .somewhat
    @State private var showCategorySheet = false
    @State private var preferencePanelExpanded = false
    @State private var updatedResultsProfile: RidgitsUserProfile?
    @State private var showSignOutConfirmation = false
    @State private var isSigningOut = false
    @State private var showPersonalityFeaturesIntro = false

    var mode: QuizMode
    var onCompleted: (() -> Void)?
    var onDismiss: (() -> Void)?

    init(mode: QuizMode = .onboarding, onCompleted: (() -> Void)? = nil, onDismiss: (() -> Void)? = nil) {
        self.mode = mode
        self.onCompleted = onCompleted
        self.onDismiss = onDismiss
        _viewModel = StateObject(wrappedValue: QuizViewModel(mode: mode))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                RidgitsColors.feedBackground.ignoresSafeArea()

                if let presentation = viewModel.updatedResultsPresentation {
                    updatedResultsView(presentation)
                } else if viewModel.isLoading {
                    ProgressView("Loading your quiz…")
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsTile.dim)
                } else if mode == .modify && viewModel.cardViewMode == .list {
                    modifyListMode
                } else {
                    cardMode
                }

                if mode == .onboarding,
                   !viewModel.isLoading,
                   viewModel.updatedResultsPresentation == nil {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        onboardingBottomBar
                    }
                    .opacity(preferencePanelExpanded ? 0 : 1)
                    .allowsHitTesting(!preferencePanelExpanded)
                    .ignoresSafeArea(edges: .bottom)
                }

                if preferencePanelExpanded {
                    preferencePanelOverlay
                }
            }
            .animation(.preferencePanel, value: preferencePanelExpanded)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(preferencePanelExpanded ? .hidden : .visible, for: .navigationBar)
            .toolbar { quizToolbarContent }
            .sheet(isPresented: $showCategorySheet) {
                categoryBrowseSheet
            }
            .sheet(isPresented: $showPersonalityFeaturesIntro) {
                QuizPersonalityFeaturesIntroSheet()
            }
        }
        .task { await viewModel.bootstrap() }
        .onChange(of: viewModel.currentQuestionIndex) { _, _ in
            withAnimation(.preferencePanel) {
                preferencePanelExpanded = false
            }
            syncPreferenceStateFromRecord()
        }
        .onDisappear {
            guard !viewModel.didComplete, viewModel.hasBootstrapped, viewModel.canPersistForCurrentUser else { return }
            Task { await viewModel.saveProgressForExit() }
        }
        .onChange(of: viewModel.didComplete) { _, completed in
            if completed {
                RidgitsHaptics.play(.success)
                Task {
                    if mode == .onboarding {
                        if let uid = authManager.currentUser?.uid {
                            try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)
                        }
                        await referralStore.qualifyReferralIfNeeded()
                        onCompleted?()
                        onDismiss?()
                    }
                }
            }
        }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .alert("Sign out of Ridgits?", isPresented: $showSignOutConfirmation) {
            Button("Sign Out", role: .destructive) {
                Task { await signOutFromQuiz() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your quiz progress will be saved so you can pick up where you left off.")
        }
    }

    @MainActor
    private func signOutFromQuiz() async {
        guard !isSigningOut else { return }
        isSigningOut = true
        defer { isSigningOut = false }
        await viewModel.saveProgressForExit()
        do {
            try authManager.signOut()
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }

    private func handleContinueFromQuestion() {
        let fromDemographics = mode == .onboarding
            && viewModel.currentQuestion.category == "Demographics"
        viewModel.goNext()
        if fromDemographics {
            showPersonalityFeaturesIntro = true
        }
    }

    private func updatedResultsView(_ presentation: QuizFullResultsPresentation) -> some View {
        QuizFullResultsView(
            archetypeName: presentation.archetypeName,
            archetypeDescription: presentation.archetypeDescription,
            scores: presentation.scores,
            profile: updatedResultsProfile ?? presentation.profile,
            insights: presentation.insights,
            previousArchetypeName: presentation.previousArchetypeName,
            showsUpdatedTitle: true,
            embedInNavigationStack: false,
            onDone: finishUpdatedResults
        )
        .task(id: viewModel.didComplete) {
            guard updatedResultsProfile == nil,
                  let uid = authManager.currentUser?.uid else { return }
            updatedResultsProfile = try? await RidgitsFirebaseClient.shared.fetchUserProfile(uid: uid)
        }
    }

    private func finishUpdatedResults() {
        Task {
            if let uid = authManager.currentUser?.uid {
                _ = try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)
            }
            onCompleted?()
            onDismiss?()
        }
    }

    @ToolbarContentBuilder
    private var quizToolbarContent: some ToolbarContent {
        if viewModel.updatedResultsPresentation != nil {
            ToolbarItem(placement: .principal) {
                Text("Updated Results")
                    .font(RidgitsTypography.label(13))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { finishUpdatedResults() }
                    .font(RidgitsTypography.label(12))
            }
        } else {
            toolbarContent
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if mode == .modify {
            ToolbarItem(placement: .topBarLeading) {
                Button("Close") {
                    Task {
                        await viewModel.saveProgressForExit()
                        onDismiss?()
                    }
                }
                .font(RidgitsFont.font(16, .medium))
                .foregroundStyle(RidgitsTile.ink)
                .disabled(viewModel.isLoading)
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text("Modify Quiz")
                        .font(RidgitsFont.font(16, .medium))
                    Text("\(viewModel.personalityAnsweredCount) of \(viewModel.totalPersonalityQuestions) answered")
                        .font(RidgitsFont.font(12, .regular))
                        .foregroundStyle(RidgitsColors.textMuted)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                modifyToolbarMenu
            }
        } else {
            ToolbarItem(placement: .principal) {
                Text("Personality Quiz")
                    .font(RidgitsTypography.label(13))
            }
            ToolbarItem(placement: .topBarTrailing) {
                signOutButton
            }
            .hideToolbarGlassBackgroundIfAvailable()
        }
    }

    private var signOutButton: some View {
        Button("Sign out") {
            showSignOutConfirmation = true
        }
        .font(RidgitsTypography.label(12))
        .foregroundStyle(RidgitsColors.textSecondary)
        .buttonStyle(.plain)
        .disabled(isSigningOut || viewModel.isLoading)
    }

    private var modifyToolbarMenu: some View {
        Menu {
            Picker("View", selection: $viewModel.cardViewMode) {
                ForEach(QuizCardViewMode.allCases) { viewMode in
                    Text(viewMode.label).tag(viewMode)
                }
            }

            Toggle(
                isOn: Binding(
                    get: { viewModel.hideAnsweredQuestions },
                    set: { viewModel.toggleHideAnswered($0) }
                )
            ) {
                Label("Hide answered", systemImage: "eye.slash")
            }

            Button {
                showCategorySheet = true
            } label: {
                Label("Browse categories", systemImage: "square.grid.2x2")
            }

            Divider()

            Button {
                Task { await viewModel.completeQuiz() }
            } label: {
                Label("Update results", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(viewModel.isSaving || !viewModel.canFinish)
        } label: {
            // The navigation bar gives every item its own container, so this is the bare symbol:
            // a stone circle inside that container read as a button within a button.
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(RidgitsTile.ink)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Quiz options")
    }

    private var quizCommunityBadge: some View {
        quizCommunityBadge(compact: false)
    }

    private func quizCommunityBadge(compact: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "person.2.fill")
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
            Text("Community")
                .font(RidgitsTypography.label(compact ? 11 : 12))
        }
        .foregroundStyle(RidgitsTile.forest)
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 3 : 4)
        .background(RidgitsTile.stone)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.sm))
        .accessibilityLabel("Community question")
    }

    private var showsPersonalityFeatures: Bool {
        viewModel.currentQuestion.category != "Demographics"
    }

    private var cardMode: some View {
        VStack(spacing: 0) {
            quizProgressHeader

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if viewModel.currentQuestion.userSubmitted {
                        quizCommunityBadge
                    }
                    modifyQuestionBlock
                    modifyFeatureChips
                    optionsList
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .padding(.bottom, onboardingBottomScrollPadding)
            }

            if mode == .modify {
                quizBottomChrome
            }
        }
        .onAppear { syncPreferenceStateFromRecord() }
    }

    private var onboardingBottomScrollPadding: CGFloat {
        guard mode == .onboarding, !preferencePanelExpanded else { return 0 }
        if showsMultiSelectContinueBar { return 88 }
        if showsPreferencePanel { return 76 }
        return 0
    }

    @ViewBuilder
    private var onboardingBottomBar: some View {
        VStack(spacing: 0) {
            if showsMultiSelectContinueBar {
                multiSelectContinueBar
            } else if showsPreferencePanel {
                onboardingPreferenceCollapsedBar
            }
        }
    }

    private var bottomHomeIndicatorPadding: CGFloat {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first(where: \.isKeyWindow) else {
            return 0
        }
        return window.safeAreaInsets.bottom
    }

    private var showsPrimaryFooter: Bool {
        mode == .modify
    }

    private var quizBottomChrome: some View {
        ZStack(alignment: .bottom) {
            if mode == .modify {
                modifyUpdateFooter
            }

            if showsMultiSelectContinueBar && !preferencePanelExpanded {
                multiSelectContinueBar
                    .padding(.bottom, showsPrimaryFooter ? quizPrimaryFooterHeight : 0)
            } else if showsPreferencePanel {
                preferenceCollapsedBar
                    .opacity(preferencePanelExpanded ? 0 : 1)
                    .allowsHitTesting(!preferencePanelExpanded)
                    .padding(.bottom, showsPrimaryFooter ? quizPrimaryFooterHeight : 0)
            }
        }
    }

    private var quizPrimaryFooterHeight: CGFloat { 72 }

    private var showsPreferencePanel: Bool {
        viewModel.currentQuestion.category != "Demographics"
    }

    private var showsMultiSelectContinueBar: Bool {
        guard viewModel.canAdvance else { return false }
        let question = viewModel.currentQuestion
        return viewModel.isMultiSelectActive(for: question) || question.multiSelect
    }

    private var modifyListMode: some View {
        List {
            ForEach(viewModel.orderedIndices, id: \.self) { index in
                let question = viewModel.questions[index]
                let record = viewModel.answers[question.id]
                Button {
                    if let poolIndex = viewModel.activePool.firstIndex(of: index) {
                        viewModel.poolPosition = poolIndex
                        viewModel.cardViewMode = .card
                    }
                } label: {
                    modifyListRow(question: question, record: record)
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                .listRowSeparator(.visible)
                .listRowBackground(RidgitsColors.surface)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(RidgitsColors.feedBackground)
        .safeAreaInset(edge: .bottom) {
            modifyUpdateFooter
        }
    }

    private func modifyListRow(question: QuizQuestion, record: QuizAnswerRecord?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(question.category)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsTile.dim)

                    if question.userSubmitted {
                        quizCommunityBadge(compact: true)
                    }
                }

                Text(question.text)
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if let record, record.hasAnswer {
                    Text(answerSummary(record, question: question))
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsTile.dim)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        if record.dealbreaker {
                            modifyListTag("Dealbreaker", tint: RidgitsTile.oxblood)
                        }
                        if (record.answers?.count ?? 0) > 1 {
                            modifyListTag("Multi-select", tint: RidgitsTile.navy)
                        }
                    }
                } else {
                    Text("Not answered")
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsTile.dim)
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(RidgitsColors.textMuted)
                .padding(.top, 4)
        }
        .contentShape(Rectangle())
    }

    private func modifyListTag(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(RidgitsTypography.label(12))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RidgitsTile.stone)
            .clipShape(Capsule())
    }

    private var quizProgressHeader: some View {
        modifyCompactProgress
    }

    private var modifyCompactProgress: some View {
        VStack(spacing: 8) {
            if showsPersonalityFeatures {
                categoryProgressHeader
            } else {
                demographicsProgressHeader
            }

            HStack(alignment: .center, spacing: 12) {
                quizNavIconButton(
                    systemName: "arrow.left",
                    accessibilityLabel: "Back",
                    isEnabled: viewModel.poolPosition > 0
                ) {
                    viewModel.goBack()
                }

                Text("Question \(viewModel.displayedQuestionNumber) of \(viewModel.displayedQuestionTotal)")
                    .font(RidgitsTypography.caption(13))
                    .foregroundStyle(RidgitsTile.dim)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)

                quizNavIconButton(
                    systemName: mode == .onboarding && viewModel.canFinish ? "checkmark" : "arrow.right",
                    accessibilityLabel: mode == .onboarding && viewModel.canFinish ? "Finish" : "Next",
                    isEnabled: viewModel.canAdvance || (mode == .onboarding && viewModel.canFinish)
                ) {
                    viewModel.goNext()
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
        .background(RidgitsColors.surface)
    }

    private var progressSegmentMode: QuizMode {
        mode
    }

    /// Section name on the left, answered count on the right, bar underneath.
    private func progressCaption(title: String, answered: Int, total: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(RidgitsTypography.label(14))
                .foregroundStyle(RidgitsTile.ink)
            Spacer(minLength: 8)
            Text("\(answered)/\(total) answered")
                .font(RidgitsTypography.caption(13))
                .foregroundStyle(RidgitsTile.dim)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var demographicsProgressHeader: some View {
        let total = max(viewModel.demographicsQuestionTotal, 1)
        let answered = viewModel.demographicsAnsweredCount
        let fillFraction = min(max(Double(answered) / Double(total), 0), 1)

        return VStack(spacing: 8) {
            progressCaption(title: "Getting started", answered: answered, total: total)

            GeometryReader { geo in
                Capsule()
                    .fill(QuizCategoryColors.track)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(RidgitsTile.ink)
                            .frame(width: geo.size.width * fillFraction)
                    }
                    .clipShape(Capsule())
                    .animation(.easeInOut(duration: 0.3), value: fillFraction)
            }
            .frame(height: 8)
        }
        .padding(.horizontal, 20)
    }

    private var categoryProgressHeader: some View {
        let segments = QuizCatalog.progressSegments(mode: progressSegmentMode)
        let activeCategory = viewModel.currentQuestion.category
        let stats = viewModel.categoryProgress[activeCategory] ?? (0, 0)

        return VStack(spacing: 8) {
            progressCaption(title: activeCategory, answered: stats.answered, total: stats.total)

            // One segment per section. The current section is the tall, full-strength one.
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    categorySegmentBar(
                        category: segment.category,
                        isActive: segment.category == activeCategory
                    )
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
    }

    private func categorySegmentBar(category: String, isActive: Bool) -> some View {
        let stats = viewModel.categoryProgress[category] ?? (0, 0)
        let fillFraction = stats.total > 0
            ? min(max(Double(stats.answered) / Double(stats.total), 0), 1)
            : 0
        let color = QuizCategoryColors.color(for: category)

        return GeometryReader { geo in
            Capsule()
                .fill(QuizCategoryColors.track)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(color.opacity(isActive ? 1 : 0.45))
                        .frame(width: geo.size.width * fillFraction)
                }
                .clipShape(Capsule())
                .animation(.easeInOut(duration: 0.3), value: fillFraction)
        }
        .frame(maxWidth: .infinity)
        .frame(height: isActive ? 8 : 4)
        .animation(.easeInOut(duration: 0.2), value: isActive)
    }

    private var modifyQuestionBlock: some View {
        Text(viewModel.currentQuestion.text)
            .font(RidgitsTypography.headline(24))
            .foregroundStyle(RidgitsColors.textHeadline)
            .fixedSize(horizontal: false, vertical: true)
            .lineSpacing(2)
    }

    private var modifyFeatureChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsPersonalityFeatures {
                HStack(alignment: .center, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            let record = viewModel.answers[viewModel.currentQuestion.id]

                            modifyFeatureChip(
                                title: "Dealbreaker",
                                icon: "exclamationmark.triangle.fill",
                                active: record?.dealbreaker == true,
                                enabled: true,
                                activeColor: RidgitsTile.oxblood
                            ) {
                                viewModel.toggleDealbreaker(for: viewModel.currentQuestion)
                            }

                            modifyFeatureChip(
                                title: multiSelectChipTitle,
                                icon: "checklist",
                                active: viewModel.isMultiSelectActive(for: viewModel.currentQuestion),
                                enabled: viewModel.canActivateMultiSelect(for: viewModel.currentQuestion) ||
                                    viewModel.isMultiSelectActive(for: viewModel.currentQuestion),
                                activeColor: RidgitsTile.navy
                            ) {
                                viewModel.activateMultiSelect(for: viewModel.currentQuestion)
                            }
                        }
                    }

                    if mode == .modify {
                        modifyIconFeatureChip(
                            icon: "forward.end",
                            accessibilityLabel: "Skip"
                        ) {
                            viewModel.skipQuestion()
                        }
                    }
                }

                if viewModel.isMultiSelectActive(for: viewModel.currentQuestion) {
                    modifyListTag("Tap multiple answers", tint: RidgitsColors.textSecondary)
                }
            } else if viewModel.currentQuestion.multiSelect {
                modifyListTag("Tap multiple answers", tint: RidgitsColors.textSecondary)
            }
        }
    }

    private var multiSelectChipTitle: String {
        if viewModel.isMultiSelectActive(for: viewModel.currentQuestion) {
            return "Multi-select on"
        }
        return "Multi-select · \(viewModel.freePassesRemaining) left"
    }

    private func modifyFeatureChip(
        title: String,
        icon: String,
        active: Bool,
        enabled: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(RidgitsTypography.label(13))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(chipForeground(active: active, enabled: enabled))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(chipBackground(active: active, activeColor: activeColor))
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
        .disabled(!enabled)
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .layoutPriority(1)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// On: a deep fill with white text. Off: a white card with black text.
    private func chipForeground(active: Bool, enabled: Bool) -> Color {
        if active { return .white }
        return enabled ? RidgitsTile.ink : RidgitsTile.dim
    }

    private func chipBackground(active: Bool, activeColor: Color) -> Color {
        active ? activeColor : RidgitsColors.surface
    }

    private func modifyIconFeatureChip(
        icon: String,
        accessibilityLabel: String,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(enabled ? RidgitsTile.ink : RidgitsTile.dim)
                .frame(width: 44, height: 44)
                .background(RidgitsColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        }
        .disabled(!enabled)
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .layoutPriority(1)
        .accessibilityLabel(accessibilityLabel)
    }

    private var categoryBrowseSheet: some View {
        NavigationStack {
            ScrollView {
                categoryBrowse
                    .padding(20)
            }
            .background(RidgitsColors.feedBackground)
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showCategorySheet = false }
                        .font(RidgitsTypography.label(12))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Answer rows, here and in the ideal-answer panel. A choice is not an action, so it never
    /// looks like the black Save button: every row is a white card with a ring on the right, and
    /// the chosen one gains a black outline and a filled tick in the ring.
    private func answerRow(
        _ title: String,
        detail: String? = nil,
        selected: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(RidgitsFont.font(15, selected ? .medium : .regular))
                    .foregroundStyle(RidgitsTile.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsTile.dim)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(selected ? Color.white : Color.clear)
                .frame(width: 24, height: 24)
                .background(selected ? RidgitsTile.ink : Color.clear, in: Circle())
                .overlay(Circle().strokeBorder(selected ? Color.clear : RidgitsTile.stone, lineWidth: 1.5))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(RidgitsColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        .overlay(
            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                .strokeBorder(selected ? RidgitsTile.ink : Color.clear, lineWidth: 1.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var optionsList: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.currentQuestion.options) { option in
                let selected = viewModel.isSelected(option.value, for: viewModel.currentQuestion)
                Button {
                    viewModel.recordAnswer(optionValue: option.value)
                    syncPreferenceStateFromRecord()
                } label: {
                    answerRow(option.label, selected: selected)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var categoryBrowse: some View {
        VStack(alignment: .leading, spacing: 12) {
            if mode != .modify {
                Text("Browse by category")
                    .font(RidgitsTypography.sectionLabel(13))
                    .foregroundStyle(RidgitsTile.dim)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(QuizCatalog.personalityCategories, id: \.self) { category in
                    let stats = viewModel.categoryProgress[category] ?? (0, 0)
                    let isCurrent = viewModel.selectedCategory == category
                    Button {
                        viewModel.selectCategory(isCurrent ? nil : category)
                        showCategorySheet = false
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(category)
                                .font(RidgitsTypography.label(15))
                                .foregroundStyle(isCurrent ? Color.white : RidgitsTile.ink)
                            Text("\(stats.answered)/\(stats.total) answered")
                                .font(RidgitsTypography.caption(13))
                                .foregroundStyle(isCurrent ? Color.white.opacity(0.75) : RidgitsTile.dim)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(14)
                        .background(isCurrent ? QuizCategoryColors.color(for: category) : RidgitsColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                }
            }

            if viewModel.selectedCategory != nil {
                Button("Show all categories") {
                    viewModel.selectCategory(nil)
                    showCategorySheet = false
                }
                .font(RidgitsTypography.label(14))
                .foregroundStyle(RidgitsTile.ink)
                .frame(minHeight: 44)
            }
        }
        .padding(.top, mode == .modify ? 0 : 8)
    }

    private func quizNavIconButton(
        systemName: String,
        accessibilityLabel: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? RidgitsTile.ink : RidgitsTile.dim)
                .frame(width: 36, height: 36)
                .background(Circle().fill(RidgitsTile.stone))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .accessibilityLabel(accessibilityLabel)
    }

    private var modifyUpdateFooter: some View {
        RidgitsPrimaryButton(
            title: "Update Results",
            isLoading: viewModel.isSaving,
            isDisabled: !viewModel.canFinish
        ) {
            Task { await viewModel.completeQuiz() }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(RidgitsColors.surface)
    }

    /// The secondary action on the question screen: a folder tab above the white container that
    /// holds the filled black primary button.
    private var preferenceCollapsedBarLabel: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Choose their ideal answer")
                .font(RidgitsFont.font(16, .medium))
                .foregroundStyle(RidgitsTile.ink)
            Text("Optional")
                .font(RidgitsFont.font(14, .regular))
                .foregroundStyle(RidgitsTile.dim)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RidgitsTile.ink)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Choose their ideal answer, optional")
    }

    /// Like the tab of a manila folder: no outline, just a deeper tone than the page, tucked
    /// behind the white container below, whose rounded top edge laps over the tab's foot.
    private var preferenceCollapsedBar: some View {
        let tab = UnevenRoundedRectangle(
            topLeadingRadius: RidgitsRadius.xl,
            topTrailingRadius: RidgitsRadius.xl
        )
        let lap: CGFloat = 16
        return Button {
            openPreferencePanel()
        } label: {
            preferenceCollapsedBarLabel
                .padding(.bottom, lap)
                .background(Self.idealAnswerTone, in: tab)
                .overlay(alignment: .bottom) {
                    // The top of the white container, drawn here so it overlaps the tab.
                    tab.fill(RidgitsColors.surface)
                        .frame(height: lap)
                }
                .contentShape(tab)
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private var multiSelectContinueBar: some View {
        RidgitsPrimaryButton(
            title: "Continue",
            isLoading: viewModel.isSaving,
            isDisabled: !viewModel.canAdvance
        ) {
            handleContinueFromQuestion()
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16 + bottomHomeIndicatorPadding)
        .frame(maxWidth: .infinity)
        .background {
            RidgitsColors.surface
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var onboardingPreferenceCollapsedBar: some View {
        Button {
            openPreferencePanel()
        } label: {
            preferenceCollapsedBarLabel
                .padding(.top, 12)
                .padding(.horizontal, 20)
                .padding(.bottom, 12 + bottomHomeIndicatorPadding)
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: RidgitsRadius.lg,
                topTrailingRadius: RidgitsRadius.lg
            )
            .fill(RidgitsTile.stone)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private var preferencePanelOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.16)
                .ignoresSafeArea()
                .onTapGesture { closePreferencePanel() }
                .transition(.opacity)

            preferenceFullScreenPanel
                .transition(.preferencePanelSlide)
        }
    }

    /// The deeper warm grey shared by the ideal-answer tab and the sheet it opens.
    private static let idealAnswerTone = Color(hex: 0xDAD7D1)

    private var preferenceFullScreenPanel: some View {
        VStack(spacing: 0) {
            preferenceFullScreenHeader

            ScrollView {
                preferencePanelScrollContent
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
            }

            preferencePanelSaveFooter
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The rounded sheet shape is the background itself and runs to the bottom of the screen.
        // Clipping the panel instead cut the fill off above the home indicator, leaving a grey band.
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: RidgitsRadius.lg,
                topTrailingRadius: RidgitsRadius.lg
            )
            // The same tone as the tab that opens it, so the tab reads as growing into the sheet.
            .fill(Self.idealAnswerTone)
            .ignoresSafeArea(edges: .bottom)
        )
    }

    private var preferenceFullScreenHeader: some View {
        ZStack {
            HStack {
                Button {
                    closePreferencePanel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(RidgitsTile.ink)
                        .frame(width: 36, height: 36)
                        .background(RidgitsColors.surface)
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .accessibilityLabel("Dismiss")

                Spacer(minLength: 0)
            }

            VStack(spacing: 2) {
                Text("Their ideal answer")
                    .font(RidgitsTypography.label(16))
                    .foregroundStyle(RidgitsTile.ink)
                    .multilineTextAlignment(.center)
                Text("Optional")
                    .font(RidgitsTypography.caption(13))
                    .foregroundStyle(RidgitsTile.dim)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func openPreferencePanel() {
        RidgitsHaptics.play(.light)
        viewModel.preparePreferenceDefaultsIfNeeded()
        syncPreferenceStateFromRecord()
        if preferredSelection.isEmpty, let record = viewModel.answers[viewModel.currentQuestion.id] {
            if let multi = record.answers {
                preferredSelection = Set(multi)
            } else if let single = record.answer {
                preferredSelection = [single]
            }
        }
        withAnimation(.preferencePanel) {
            preferencePanelExpanded = true
        }
    }

    private func closePreferencePanel() {
        RidgitsHaptics.play(.light)
        withAnimation(.preferencePanel) {
            preferencePanelExpanded = false
        }
    }

    private var preferencePanelScrollContent: some View {
        let question = viewModel.currentQuestion
        let record = viewModel.answers[question.id]

        return VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(question.text)
                    .font(RidgitsTypography.headline(18))
                    .foregroundStyle(RidgitsTile.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let record, record.hasAnswer {
                    Text("Your answer: \(answerSummary(record, question: question))")
                        .font(RidgitsTypography.caption(13))
                        .foregroundStyle(RidgitsTile.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(question.options) { option in
                    let selected = preferredSelection.contains(option.value)
                    Button {
                        if selected { preferredSelection.remove(option.value) }
                        else { preferredSelection.insert(option.value) }
                        RidgitsHaptics.play(.selection)
                    } label: {
                        answerRow(option.label, selected: selected)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("How important is this?")
                    .font(RidgitsTypography.sectionLabel(13))
                    .foregroundStyle(RidgitsTile.dim)

                ForEach(QuizImportance.allCases) { level in
                    Button {
                        importance = level
                        RidgitsHaptics.play(.selection)
                    } label: {
                        answerRow(level.label, detail: level.subtitle, selected: importance == level)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var preferencePanelSaveFooter: some View {
        RidgitsPrimaryButton(
            title: "Save",
            // An ideal answer only exists alongside the person's own answer, so there is
            // nothing to save until the question is answered.
            isDisabled: preferredSelection.isEmpty
                || viewModel.answers[viewModel.currentQuestion.id]?.hasAnswer != true
        ) {
            viewModel.applyPreference(preferred: preferredSelection, importance: importance)
            closePreferencePanel()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func syncPreferenceStateFromRecord() {
        if let record = viewModel.answers[viewModel.currentQuestion.id] {
            preferredSelection = Set(record.preferredAnswers)
            importance = QuizImportance(rawValue: record.importance) ?? .somewhat
        } else {
            preferredSelection = []
            importance = .somewhat
        }
    }

    private func answerSummary(_ record: QuizAnswerRecord, question: QuizQuestion) -> String {
        let values = record.answers ?? record.answer.map { [$0] } ?? []
        let labels = values.compactMap { value in
            question.options.first(where: { $0.value == value })?.label
        }
        return labels.joined(separator: ", ")
    }
}

private extension ToolbarContent {
    @ToolbarContentBuilder
    func hideToolbarGlassBackgroundIfAvailable() -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

private extension Animation {
    static let preferencePanel = Animation.spring(response: 0.52, dampingFraction: 0.9, blendDuration: 0.14)
}

private extension AnyTransition {
    static var preferencePanelSlide: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 48)),
            removal: .opacity.combined(with: .offset(y: 32))
        )
    }
}
