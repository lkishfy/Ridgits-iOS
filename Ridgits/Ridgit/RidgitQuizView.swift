import SwiftUI
import FirebaseAuth

struct RidgitQuizView: View {
    let ridgitId: String

    @EnvironmentObject private var authManager: AuthManager
    @State private var ridgit: RidgitChallenge?
    @State private var isLoading = true
    @State private var currentQuestion = 0
    @State private var selectedAnswers: [Int?] = []
    @State private var isComplete = false
    @State private var attempts = 0
    @State private var isSubscribed = false
    @State private var compatibility: RidgitsCompatibility?
    @State private var showCompatibilityUnavailable = false
    @State private var passSubmitError: String?

    /// The quiz opens on a cover; questions start once the person taps Start.
    @State private var hasStarted = false

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RidgitsTile.ink.ignoresSafeArea())
            } else if let ridgit {
                quizContent(ridgit)
            } else {
                VStack(spacing: 12) {
                    Text("This Ridgit no longer exists")
                        .font(RidgitsFont.font(22, .regular))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RidgitsTile.ink.ignoresSafeArea())
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // The page is a dark photograph edge to edge, so the bar is clear with light controls.
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    /// One thing per screen, set large in white over the Ridgit's own backdrop: a cover, then each
    /// question, then the result.
    @ViewBuilder
    private func quizContent(_ ridgit: RidgitChallenge) -> some View {
        // The photograph is a background, so it can never widen the page: placed in the stack
        // itself, a filled image pushed the text off the left edge.
        Group {
            Group {
                if !authManager.userIsLoggedIn {
                    cover(ridgit, note: "Sign in to Ridgits to take this quiz.", canStart: false)
                } else if isComplete {
                    resultPage(ridgit)
                } else if !hasStarted || ridgit.questions.isEmpty {
                    cover(
                        ridgit,
                        note: attempts > 0 ? "Not quite. Try again." : nil,
                        canStart: !ridgit.questions.isEmpty
                    )
                } else {
                    questionPage(ridgit)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .background {
            Color.black
                .overlay {
                    Image(ridgit.resolvedBackdrop.imageName)
                        .resizable()
                        .scaledToFill()
                }
                .overlay(Color.black.opacity(0.42))
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        // Full screen: the tab bar would sit on top of the Start button.
        .ridgitsHidesTabBar()
        .animation(.easeInOut(duration: 0.25), value: currentQuestion)
        .animation(.easeInOut(duration: 0.25), value: hasStarted)
        .animation(.easeInOut(duration: 0.25), value: isComplete)
    }

    // MARK: Cover

    private func cover(_ ridgit: RidgitChallenge, note: String?, canStart: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)

            HStack(spacing: 12) {
                profileImage(for: ridgit.profile)
                Text(RidgitsDisplaySanitize.displayFirstName(ridgit.profile.name))
                    .font(RidgitsFont.font(18, .medium))
                    .foregroundStyle(.white)
            }

            Text(ridgit.title)
                .font(RidgitsFont.font(44, .regular))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            // The creator's own description; the plain rule only when they didn't write one.
            Text(ridgit.about ?? "\(ridgit.questions.count) \(ridgit.questions.count == 1 ? "question" : "questions"). Get them all right to pass.")
                .font(RidgitsFont.font(17, .regular))
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)

            if let note {
                Text(note)
                    .font(RidgitsFont.font(16, .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.2), in: Capsule())
            }

            if let compatibility, compatibility.hasScores, authManager.userIsLoggedIn,
               RidgitsFeatureFlags.compatibilityEnabled {
                RidgitQuizCompatibilityCard(
                    creatorFirstName: RidgitsDisplaySanitize.displayFirstName(ridgit.profile.name),
                    compatibility: compatibility
                )
            }

            if canStart {
                Button {
                    currentQuestion = 0
                    hasStarted = true
                } label: {
                    primaryLabel(attempts > 0 ? "Try again" : "Start")
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .padding(.top, 8)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
    }

    // MARK: Question

    private func questionPage(_ ridgit: RidgitChallenge) -> some View {
        let question = ridgit.questions[currentQuestion]
        let selected = selectedAnswers.indices.contains(currentQuestion) ? selectedAnswers[currentQuestion] : nil
        let isLast = currentQuestion == ridgit.questions.count - 1

        return VStack(alignment: .leading, spacing: 18) {
            // One bar per question; filled up to the one on screen.
            HStack(spacing: 4) {
                ForEach(0..<ridgit.questions.count, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(index <= currentQuestion ? 1 : 0.3))
                        .frame(height: 3)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Question \(currentQuestion + 1) of \(ridgit.questions.count)")

            Spacer(minLength: 0)

            Text(question.question)
                .font(RidgitsFont.font(34, .regular))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
                .id(currentQuestion)
                .transition(.opacity)

            VStack(spacing: 10) {
                ForEach(Array(question.activeOptions.enumerated()), id: \.offset) { index, option in
                    let isSelected = selected == index
                    Button {
                        selectedAnswers[currentQuestion] = index
                    } label: {
                        HStack(spacing: 12) {
                            Text(option)
                                .font(RidgitsFont.font(18, .regular))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                        }
                        // The chosen answer turns solid white with dark text; the rest stay see-through.
                        .foregroundStyle(isSelected ? RidgitsTile.ink : .white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? Color.white : Color.white.opacity(0.18),
                            in: RoundedRectangle(cornerRadius: RidgitsRadius.lg)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: RidgitsRadius.lg))
                    }
                    .buttonStyle(RidgitsHapticPlainButtonStyle())
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }
            }
            .id("options-\(currentQuestion)")

            Button {
                advance(ridgit)
            } label: {
                primaryLabel(isLast ? "Submit" : "Next")
            }
            .buttonStyle(RidgitsHapticPlainButtonStyle())
            .disabled(selected == nil)
            .opacity(selected == nil ? 0.4 : 1)
        }
    }

    // MARK: Result

    private func resultPage(_ ridgit: RidgitChallenge) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(RidgitsTile.ink)
                .frame(width: 56, height: 56)
                .background(.white, in: Circle())
            Text("You passed")
                .font(RidgitsFont.font(44, .regular))
                .foregroundStyle(.white)
            Text("\(RidgitsDisplaySanitize.displayFirstName(ridgit.profile.name)) will see it in Inbox. Socials unlock once you both pass each other's quiz.")
                .font(RidgitsFont.font(17, .regular))
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            if let passSubmitError {
                Text(passSubmitError)
                    .font(RidgitsFont.font(15, .regular))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(RidgitsColors.destructive, in: RoundedRectangle(cornerRadius: RidgitsRadius.md))
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
    }

    private func primaryLabel(_ title: String) -> some View {
        Text(title)
            .font(RidgitsFont.font(17, .medium))
            .foregroundStyle(RidgitsTile.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(.white, in: Capsule())
            .contentShape(Capsule())
    }

    @ViewBuilder
    private func profileImage(for profile: RidgitsUserProfile) -> some View {
        RidgitsCachedProfileImage(remoteURL: profile.image.isEmpty ? nil : profile.image) {
            Color.white.opacity(0.2)
                .overlay(Image(systemName: "person.fill").foregroundStyle(.white))
        }
        .frame(width: 44, height: 44)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func advance(_ ridgit: RidgitChallenge) {
        if currentQuestion < ridgit.questions.count - 1 {
            currentQuestion += 1
            return
        }

        let allCorrect = ridgit.questions.enumerated().allSatisfy { index, question in
            selectedAnswers.indices.contains(index) && selectedAnswers[index] == question.correctAnswer
        }

        if allCorrect {
            isComplete = true
            Task { await recordPass(for: ridgit) }
        } else {
            attempts += 1
            currentQuestion = 0
            selectedAnswers = Array(repeating: nil, count: ridgit.questions.count)
            hasStarted = false
        }
    }

    @MainActor
    private func recordPass(for ridgit: RidgitChallenge) async {
        let answers = selectedAnswers.compactMap { $0 }
        guard answers.count == ridgit.questions.count else { return }
        do {
            let result = try await RidgitsAPIClient.shared.submitRidgitPass(ridgitId: ridgit.id, answers: answers)
            passSubmitError = nil
            if let result, result.mutualUnlock, let otherUserId = result.otherUserId {
                NotificationCenter.default.post(
                    name: .ridgitsShowSocialUnlock,
                    object: nil,
                    userInfo: ["otherUserId": otherUserId]
                )
            }
        } catch {
            passSubmitError = error.localizedDescription
        }
    }

    @MainActor
    private func load() async {
        isLoading = true
        defer { isLoading = false }
        ridgit = await RidgitsFirebaseClient.shared.fetchRidgit(id: ridgitId)
        if let ridgit {
            selectedAnswers = Array(repeating: nil, count: ridgit.questions.count)
            isSubscribed = await RidgitsFirebaseClient.shared.isUserSubscribed(uid: ridgit.userId)
            await loadCompatibility(for: ridgit)
        }
    }

    @MainActor
    private func loadCompatibility(for ridgit: RidgitChallenge) async {
        compatibility = nil
        showCompatibilityUnavailable = false

        guard authManager.userIsLoggedIn,
              let uid = Auth.auth().currentUser?.uid,
              uid != ridgit.userId else {
            return
        }

        if let scores = await RidgitsQuizCompatibility.compatibilityBetween(
            currentUserId: uid,
            otherUserId: ridgit.userId
        ), scores.hasScores {
            compatibility = scores
        } else {
            showCompatibilityUnavailable = true
        }
    }
}
