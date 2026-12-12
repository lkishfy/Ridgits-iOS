import SwiftUI
import FirebaseAuth

struct MakeRidgitView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @EnvironmentObject private var nearbyPresence: RidgitsNearbyPresenceService
    @State private var profile = RidgitsUserProfile.empty(uid: "")
    @State private var ridgits: [RidgitChallenge] = []
    @State private var activeRidgitIds: [String] = []
    @State private var showEditor = false
    @State private var editingRidgit: RidgitChallenge?
    @State private var deleteConfirmId: String?
    @State private var errorMessage: String?
    @State private var nearbySharePayload: RidgitSharePayload?
    @State private var showRidgitLimitPaywall = false
    @State private var showRidgitLimitAlert = false
    @State private var showRidgitSelection = false

    private var ridgitLimit: Int {
        RidgitsSubscriptionCatalog.maxRidgits(
            tier: ridgitsStore.membershipTier,
            isMembershipActive: ridgitsStore.isMembershipActive
        )
    }

    private var activeRidgitCount: Int {
        activeRidgitIds.filter { id in ridgits.contains(where: { $0.id == id }) }.count
    }

    private var canCreateMoreRidgits: Bool {
        activeRidgitCount < ridgitLimit
    }

    private var inactiveRidgitCount: Int {
        ridgits.count - activeRidgitCount
    }

    private var ridgitLimitPaywallTier: RidgitsSubscriptionTier {
        RidgitsSubscriptionCatalog.ridgitLimitPaywallTier(
            current: ridgitsStore.membershipTier,
            isMembershipActive: ridgitsStore.isMembershipActive
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ridgits")
                        .font(RidgitsTypography.display(34))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text("\(activeRidgitCount) of \(ridgitLimit) active")
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                .padding(.bottom, 2)

                if inactiveRidgitCount > 0 {
                    Text("\(inactiveRidgitCount) inactive. Upgrade to use them again.")
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }

                if !showEditor {
                    createCard
                }

                if showEditor {
                    RidgitEditorView(
                        profile: profile,
                        existing: editingRidgit,
                        ridgitLimit: ridgitLimit,
                        canCreateNew: canCreateMoreRidgits,
                        onLimitReached: handleRidgitLimitReached,
                        onCancel: cancelEditor,
                        onSaved: { await reload(forceRefresh: true) }
                    )
                }

                if !showEditor, !ridgits.isEmpty {
                    ForEach(ridgits) { ridgit in
                        ridgitRow(ridgit, isActive: RidgitSlotManager.isActive(ridgitId: ridgit.id, activeIds: activeRidgitIds))
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }
            }
            .ridgitsTabBarScrollTracking()
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .ridgitsFloatingTabBarPadding()
        }
        .coordinateSpace(name: "ridgitsTabScroll")
        .background(RidgitsColors.feedBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            applyCachedIfAvailable()
            await reload(forceRefresh: false)
        }
        .onChange(of: ridgitsStore.membershipTier) { _, _ in
            Task { await reload(forceRefresh: false) }
        }
        .onChange(of: ridgitsStore.isMembershipActive) { _, _ in
            Task { await reload(forceRefresh: false) }
        }
        .fullScreenCover(item: $nearbySharePayload) { payload in
            RidgitNearbyShareSenderSheet(payload: payload, availablePayloads: activeSharePayloads) { _ in
                nearbySharePayload = nil
            }
            .environmentObject(nearbyPresence)
        }
        .sheet(isPresented: $showRidgitLimitPaywall) {
            SubscriptionPaywallView(
                preferredBilling: .yearly,
                highlightTier: ridgitLimitPaywallTier,
                headline: "Create more Ridgits",
                subheadline: ridgitLimitPaywallSubheadline
            )
        }
        .fullScreenCover(isPresented: $showRidgitSelection) {
            RidgitSlotSelectionSheet(
                ridgits: ridgits,
                slotLimit: ridgitLimit,
                tierName: ridgitsStore.isMembershipActive ? ridgitsStore.membershipTier.displayName : "Free"
            ) { selected in
                await confirmActiveSelection(selected)
            }
        }
        .alert("Ridgit limit reached", isPresented: $showRidgitLimitAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Ultra members can create up to 5 active Ridgits. Delete one to make room for a new quiz.")
        }
    }

    private var ridgitLimitPaywallSubheadline: String {
        switch ridgitLimitPaywallTier {
        case .plus:
            return "Ridgits+ includes 2 Ridgits — \(ridgitsStore.priceLine(tier: .plus, billing: .yearly))/year."
        case .premium:
            return "Ridgits+ includes 2 Ridgits. Premium includes 3 — \(ridgitsStore.priceLine(tier: .premium, billing: .yearly))/year."
        case .ultra:
            return "Upgrade to Ultra for up to 5 Ridgits — \(ridgitsStore.priceLine(tier: .ultra, billing: .yearly))/year."
        default:
            return "Upgrade for more Ridgits."
        }
    }

    private func handleRidgitLimitReached() {
        if ridgitsStore.membershipTier.includesUltra && ridgitsStore.isMembershipActive {
            showRidgitLimitAlert = true
        } else {
            showRidgitLimitPaywall = true
        }
    }

    /// Start a new Ridgit: a dashed outline with a plus, which reads as "add one here".
    private var createCard: some View {
        Button {
            guard canCreateMoreRidgits else {
                handleRidgitLimitReached()
                return
            }
            editingRidgit = nil
            showEditor = true
        } label: {
            VStack(spacing: 14) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(RidgitsTile.ink, in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
                VStack(spacing: 4) {
                    Text("Create new Ridgit")
                        .font(RidgitsTypography.headline(18))
                        .foregroundStyle(RidgitsColors.textHeadline)
                    Text("A quiz that unlocks your socials for people who pass.")
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .padding(.horizontal, 16)
            .background(RidgitsColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.xl)
                    .strokeBorder(RidgitsColors.optionBorder, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
            .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
        }
        .buttonStyle(RidgitsHapticPlainButtonStyle())
    }

    private func ridgitRow(_ ridgit: RidgitChallenge, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
        // The Ridgit's backdrop runs across the top of the card.
        Color.clear
            .frame(height: 120)
            .frame(maxWidth: .infinity)
            .overlay {
                Image(ridgit.resolvedBackdrop.imageName)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            // Clipping hides the cropped part of the photo but it would still catch taps, and it
            // reaches up over the create card above.
            .allowsHitTesting(false)
            .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 16) {
            // Title, with the two management actions as quiet text links beside it.
            HStack(alignment: .center, spacing: 12) {
                Text(ridgit.title)
                    .font(RidgitsTypography.headline(20))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if deleteConfirmId == ridgit.id {
                    Button("Delete") {
                        Task { await deleteRidgit(ridgit.id) }
                    }
                    .font(RidgitsTypography.label(15))
                    .foregroundStyle(RidgitsColors.destructive)
                    Button("Cancel") { deleteConfirmId = nil }
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                } else {
                    if isActive {
                        Button("Edit") {
                            editingRidgit = ridgit
                            showEditor = true
                        }
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                    }
                    Button("Delete") { deleteConfirmId = ridgit.id }
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
            }

            if deleteConfirmId == ridgit.id {
                Text("Delete this Ridgit? This can't be undone.")
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.destructive)
            } else if !isActive {
                Text("Inactive. Upgrade to share or edit it.")
                    .font(RidgitsTypography.body(15))
                    .foregroundStyle(RidgitsColors.textSecondary)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(ridgit.questions.prefix(3).enumerated()), id: \.offset) { index, question in
                    if index > 0 { RidgitsSectionDivider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(RidgitsTypography.body(15))
                            .monospacedDigit()
                            .foregroundStyle(RidgitsColors.textMuted)
                            .frame(width: 14, alignment: .leading)
                        Text(question.question)
                            .font(RidgitsTypography.body(16))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 11)
                }
                if ridgit.questions.count > 3 {
                    RidgitsSectionDivider()
                    Text("+\(ridgit.questions.count - 3) more")
                        .font(RidgitsTypography.body(15))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .padding(.vertical, 11)
                        .padding(.leading, 26)
                }
            }

            if isActive {
                // One row: the main action takes the width, Preview sits beside it.
                HStack(spacing: 10) {
                    Button {
                        nearbySharePayload = sharePayload(for: ridgit)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 14, weight: .medium))
                            Text("Share nearby")
                                .font(RidgitsFont.font(16, .medium))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RidgitsTile.ink, in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .accessibilityHint("Shares by bumping phones with someone nearby")

                    NavigationLink {
                        RidgitQuizView(ridgitId: ridgit.id)
                    } label: {
                        Text("Preview")
                            .font(RidgitsFont.font(16, .medium))
                            .foregroundStyle(RidgitsColors.textHeadline)
                            .padding(.horizontal, 22)
                            .frame(height: 50)
                            .overlay(
                                RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                    .strokeBorder(RidgitsColors.optionBorder, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        }
        .ridgitsHomeCard()
        .opacity(isActive ? 1 : 0.6)
    }

    private var senderDisplayName: String {
        let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        return authManager.currentUser?.displayName ?? "Someone nearby"
    }

    private func sharePayload(for ridgit: RidgitChallenge) -> RidgitSharePayload {
        RidgitSharePayload(
            ridgitId: ridgit.id,
            title: ridgit.title,
            senderName: senderDisplayName,
            senderImageUrl: profile.image.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : profile.image,
            previewQuestion: ridgit.questions.first?.question
        )
    }

    /// All active Ridgits as share payloads, so the bump overlay can offer a picker.
    private var activeSharePayloads: [RidgitSharePayload] {
        ridgits
            .filter { RidgitSlotManager.isActive(ridgitId: $0.id, activeIds: activeRidgitIds) }
            .map { sharePayload(for: $0) }
    }

    private func cancelEditor() {
        showEditor = false
        editingRidgit = nil
    }

    private func applyCachedIfAvailable() {
        guard let uid = authManager.currentUser?.uid else { return }
        if let cachedProfile = RidgitsProfileCache.shared.profile(for: uid) {
            profile = cachedProfile
        }
        guard let cached = RidgitsRidgitListCache.shared.record(for: uid) else { return }
        ridgits = cached.ridgits
        activeRidgitIds = cached.activeRidgitIds
    }

    @MainActor
    private func reload(forceRefresh: Bool) async {
        guard let uid = authManager.currentUser?.uid else { return }
        let policy: RidgitsFirebaseClient.ProfileFetchPolicy = forceRefresh ? .networkOnly : .cacheFirst
        profile = (try? await RidgitsFirebaseClient.shared.fetchUserProfile(uid: uid, policy: policy)) ?? .empty(uid: uid)
        ridgits = await RidgitsFirebaseClient.shared.fetchRidgits(userId: uid, policy: policy)
        var ids = await RidgitsFirebaseClient.shared.fetchActiveRidgitIds(uid: uid, policy: policy)
        showEditor = false
        editingRidgit = nil

        if RidgitSlotManager.needsSelection(ridgits: ridgits, activeIds: ids, limit: ridgitLimit) {
            activeRidgitIds = ids
            showRidgitSelection = true
            return
        }

        if ids.isEmpty, !ridgits.isEmpty {
            ids = RidgitSlotManager.defaultActiveIds(from: ridgits, limit: ridgitLimit)
            try? await RidgitsFirebaseClient.shared.saveActiveRidgitIds(uid: uid, ids: ids)
        } else {
            let sanitized = RidgitSlotManager.sanitizedActiveIds(ids, ridgits: ridgits, limit: ridgitLimit)
            if sanitized != ids {
                ids = sanitized
                try? await RidgitsFirebaseClient.shared.saveActiveRidgitIds(uid: uid, ids: ids)
            }
        }

        let inactive = RidgitSlotManager.inactiveRidgits(from: ridgits, activeIds: ids)
        if ids.count < ridgitLimit, !inactive.isEmpty {
            let slots = ridgitLimit - ids.count
            let reactivated = inactive.prefix(slots).map(\.id)
            ids.append(contentsOf: reactivated)
            try? await RidgitsFirebaseClient.shared.saveActiveRidgitIds(uid: uid, ids: ids)
        }

        activeRidgitIds = ids
    }

    @MainActor
    private func confirmActiveSelection(_ selected: [String]) async {
        guard let uid = authManager.currentUser?.uid else { return }
        do {
            try await RidgitsFirebaseClient.shared.saveActiveRidgitIds(uid: uid, ids: selected)
            activeRidgitIds = selected
            showRidgitSelection = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteRidgit(_ id: String) async {
        guard let uid = authManager.currentUser?.uid else { return }
        do {
            try await RidgitsFirebaseClient.shared.deleteRidgit(id: id, userId: uid)
            deleteConfirmId = nil
            await reload(forceRefresh: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct RidgitEditorView: View {
    let profile: RidgitsUserProfile
    let existing: RidgitChallenge?
    let ridgitLimit: Int
    let canCreateNew: Bool
    let onLimitReached: () -> Void
    let onCancel: () -> Void
    let onSaved: () async -> Void

    @State private var title = ""
    @State private var questions: [RidgitQuestion] = [RidgitQuestion(question: "", options: ["", "", "", ""], correctAnswer: 0, numOptions: 4)]
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var backdropId = RidgitBackdrop.all[0].id
    @State private var about = ""

    private static let aboutLimit = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // The basics: what it is called, a line about it, and the photograph behind it.
            VStack(alignment: .leading, spacing: 18) {
                Text(existing == nil ? "New Ridgit" : "Edit Ridgit")
                    .font(RidgitsFont.font(24, .regular))
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .accessibilityAddTraits(.isHeader)

                labeled("Title") {
                    editorField("My NYC food quiz", text: $title)
                }

                labeled("Description", note: "Optional") {
                    editorField("Pass this and we'll get along", text: $about)
                        .onChange(of: about) { _, newValue in
                            if newValue.count > Self.aboutLimit {
                                about = String(newValue.prefix(Self.aboutLimit))
                            }
                        }
                }

                backdropPicker
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ridgitsHomeCard()

            ForEach(Array(questions.enumerated()), id: \.offset) { index, _ in
                questionEditor(index: index)
            }

            if questions.count < 10 {
                Button {
                    questions.append(RidgitQuestion(question: "", options: ["", "", "", ""], correctAnswer: 0, numOptions: 4))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Add question")
                            .font(RidgitsFont.font(16, .medium))
                        Text("\(questions.count) of 10")
                            .font(RidgitsFont.font(15, .regular))
                            .foregroundStyle(RidgitsColors.textSecondary)
                    }
                    .foregroundStyle(RidgitsColors.textHeadline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(RidgitsTile.stone, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }

            let cannotSave = isSaving || title.trimmingCharacters(in: .whitespaces).isEmpty
            VStack(spacing: 4) {
                Button {
                    Task { await save() }
                } label: {
                    Text(isSaving ? "Saving…" : (existing == nil ? "Create Ridgit" : "Save changes"))
                        .font(RidgitsFont.font(17, .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(RidgitsTile.ink, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .disabled(cannotSave)
                .opacity(cannotSave ? 0.4 : 1)

                Button(action: onCancel) {
                    Text("Cancel")
                        .font(RidgitsFont.font(16, .medium))
                        .foregroundStyle(RidgitsColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
            }

            RidgitPreviewCard(
                profile: profile,
                title: title.isEmpty ? "Your Ridgit title" : title,
                questions: questions,
                backdrop: RidgitBackdrop.resolve(saved: backdropId, ridgitId: existing?.id ?? ""),
                about: about
            )
        }
        .onAppear {
            if let existing {
                title = existing.title
                questions = existing.questions
                backdropId = existing.resolvedBackdrop.id
                about = existing.about ?? ""
            }
        }
    }

    /// A small label over a field, with an optional quiet note beside it.
    private func labeled<Content: View>(
        _ label: String,
        note: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(label)
                    .font(RidgitsFont.font(14, .medium))
                    .foregroundStyle(RidgitsColors.textHeadline)
                if let note {
                    Text(note)
                        .font(RidgitsFont.font(14, .regular))
                        .foregroundStyle(RidgitsColors.textMuted)
                }
            }
            content()
        }
    }

    /// A borderless field on a stone fill, the editor's one input style.
    private func editorField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(RidgitsFont.font(16, .regular))
            .foregroundStyle(RidgitsColors.textHeadline)
            .tint(RidgitsColors.ctaBlack)
            .colorScheme(.light)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(RidgitsTile.stone.opacity(0.6), in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
    }

    /// Pick the photograph people see behind this quiz.
    private var backdropPicker: some View {
        labeled("Backdrop") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(RidgitBackdrop.all) { option in
                        let isSelected = option.id == backdropId
                        Button {
                            backdropId = option.id
                        } label: {
                            Image(option.imageName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 72, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                                .overlay(
                                    RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                        .strokeBorder(isSelected ? RidgitsTile.ink : Color.clear, lineWidth: 3)
                                )
                                .overlay(alignment: .topTrailing) {
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 18))
                                            .foregroundStyle(.white, RidgitsTile.ink)
                                            .padding(6)
                                    }
                                }
                        }
                        .buttonStyle(RidgitsHapticPlainButtonStyle())
                        .accessibilityLabel("Backdrop \(option.id)")
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.horizontal, -18)
        }
    }

    /// One question on its own white card: the question, how many answers, the answers, and which is right.
    @ViewBuilder
    private func questionEditor(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Question \(index + 1)")
                    .font(RidgitsFont.font(20, .regular))
                    .foregroundStyle(RidgitsColors.textHeadline)
                Spacer()
                if questions.count > 1 {
                    Button("Remove") { questions.remove(at: index) }
                        .font(RidgitsFont.font(15, .medium))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
            }

            editorField(
                "What would I do on a weekend?",
                text: Binding(
                    get: { questions[index].question },
                    set: { questions[index].question = $0 }
                )
            )

            // How many answers: a small track, the same control as the radius on Matches.
            labeled("Answers") {
                HStack(spacing: 0) {
                    ForEach(2...5, id: \.self) { count in
                        let isSelected = questions[index].numOptions == count
                        Button {
                            var q = questions[index]
                            q.numOptions = count
                            while q.options.count < count { q.options.append("") }
                            if q.correctAnswer >= count { q.correctAnswer = 0 }
                            withAnimation(.snappy(duration: 0.25)) { questions[index] = q }
                        } label: {
                            Text("\(count)")
                                .font(RidgitsFont.font(15, .medium))
                                .foregroundStyle(isSelected ? .white : RidgitsColors.textHeadline)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background {
                                    if isSelected { Capsule().fill(RidgitsTile.ink) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(count) answers")
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(4)
                .background(RidgitsTile.stone, in: Capsule())
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(0..<questions[index].numOptions, id: \.self) { optionIndex in
                    let isCorrect = questions[index].correctAnswer == optionIndex
                    HStack(spacing: 10) {
                        Button {
                            questions[index].correctAnswer = optionIndex
                        } label: {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(isCorrect ? .white : .clear)
                                .frame(width: 30, height: 30)
                                .background(isCorrect ? RidgitsTile.ink : RidgitsTile.stone, in: Circle())
                                .frame(width: 44, height: 50)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RidgitsHapticPlainButtonStyle())
                        .accessibilityLabel(isCorrect ? "Answer \(optionIndex + 1) is the right answer" : "Make answer \(optionIndex + 1) the right answer")

                        editorField(
                            "Answer \(optionIndex + 1)",
                            text: Binding(
                                get: { questions[index].options.indices.contains(optionIndex) ? questions[index].options[optionIndex] : "" },
                                set: { newValue in
                                    while questions[index].options.count <= optionIndex {
                                        questions[index].options.append("")
                                    }
                                    questions[index].options[optionIndex] = newValue
                                }
                            )
                        )
                    }
                }
                Text("Tick the right answer.")
                    .font(RidgitsFont.font(14, .regular))
                    .foregroundStyle(RidgitsColors.textMuted)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ridgitsHomeCard()
    }

    @MainActor
    private func save() async {
        if existing == nil && !canCreateNew {
            onLimitReached()
            return
        }

        guard let uid = Auth.auth().currentUser?.uid else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            _ = try await RidgitsFirebaseClient.shared.saveRidgit(
                id: existing?.id,
                userId: uid,
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                questions: questions,
                profile: profile,
                backdrop: backdropId,
                about: about.trimmingCharacters(in: .whitespacesAndNewlines),
                activeSlotLimit: existing == nil ? ridgitLimit : nil
            )
            await onSaved()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A small version of what people see when they open this Ridgit: the backdrop, the title, and
/// the first question.
struct RidgitPreviewCard: View {
    let profile: RidgitsUserProfile
    let title: String
    let questions: [RidgitQuestion]
    var backdrop: RidgitBackdrop = RidgitBackdrop.all[0]
    var about: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Preview")
                .font(RidgitsFont.font(14, .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.2), in: Capsule())

            Spacer(minLength: 40)

            Text(title)
                .font(RidgitsFont.font(30, .regular))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            if !about.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(about)
                    .font(RidgitsFont.font(16, .regular))
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let first = questions.first(where: { !$0.question.isEmpty }) {
                Text(first.question)
                    .font(RidgitsFont.font(17, .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 8) {
                    ForEach(Array(first.activeOptions.enumerated()), id: \.offset) { _, option in
                        Text(option.isEmpty ? "Option" : option)
                            .font(RidgitsFont.font(16, .regular))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 46)
                            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
                    }
                }
                .padding(.top, 4)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            Image(backdrop.imageName)
                .resizable()
                .scaledToFill()
                .overlay(Color.black.opacity(0.4))
        }
        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.xl))
    }
}
