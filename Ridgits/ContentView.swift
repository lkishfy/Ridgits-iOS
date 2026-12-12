import SwiftUI
import AuthenticationServices
import FirebaseAuth
import GoogleSignIn

struct ContentView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var ridgitsStore: RidgitsStore
    @EnvironmentObject private var referralStore: RidgitsReferralStore

    @State private var currentAppleNonce: String?
    @State private var showError = false
    @State private var errorMessage: String?
    @State private var quizCompleted = false
    @State private var profileComplete = false
    @State private var isBootstrapping = false
    @State private var showEmailAuthSheet = false
    @State private var sessionReady = false
    @State private var needsBirthYear = false
    @State private var needsReferralWelcome = false
    @State private var showQuizIntro = true
    @State private var hasExistingQuizProgress = false
    @State private var hasFiredOnboardingCompleted = false
    /// True once the person finishes the quiz or profile step in this session, which is what
    /// separates someone new from an existing member signing in.
    @State private var finishedOnboardingThisSession = false
    @State private var showHowRidgitsWorks = false

    var body: some View {
        Group {
            if authManager.isCheckingAuthState || isBootstrapping {
                RidgitsLoadingView()
            } else if !authManager.userIsLoggedIn {
                loginView
            } else if ridgitsStore.isLoadingAccess && !sessionReady {
                RidgitsLoadingView()
            } else if needsReferralWelcome {
                ReferralWelcomeView {
                    needsReferralWelcome = false
                }
                .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "referral_welcome"]) }
            } else if authManager.requiresEmailVerification && !ridgitsStore.skipsOnboarding {
                // App Review / QA (`RIDGITS_BYPASS_EMAILS`) skip this gate so reviewers
                // aren't stuck if the demo account isn't marked email-verified in Firebase.
                EmailVerificationPromptView()
                    .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "email_verification"]) }
            } else if needsBirthYear {
                BirthYearPromptView {
                    needsBirthYear = false
                }
                .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "birth_year"]) }
            } else if !quizCompleted {
                if showQuizIntro {
                    QuizIntroView {
                        showQuizIntro = false
                    }
                    .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "quiz_intro"]) }
                } else {
                    QuizView(mode: .onboarding) {
                        finishedOnboardingThisSession = true
                        quizCompleted = true
                    }
                    .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "quiz"]) }
                }
            } else if !profileComplete {
                ProfileSetupView {
                    finishedOnboardingThisSession = true
                    profileComplete = true
                }
                .onAppear { RidgitsPosthog.capture("onboarding_step_viewed", properties: ["step": "profile_setup"]) }
            } else {
                DashboardView()
                    .onAppear {
                        if !hasFiredOnboardingCompleted {
                            hasFiredOnboardingCompleted = true
                            RidgitsPosthog.capture("onboarding_completed")
                        }
                        presentHowRidgitsWorksIfNew()
                    }
            }
        }
        .task(id: authManager.userIsLoggedIn) {
            if authManager.userIsLoggedIn {
                await bootstrapSession()
            } else {
                quizCompleted = false
                profileComplete = false
                sessionReady = false
                needsReferralWelcome = false
                showQuizIntro = true
                hasExistingQuizProgress = false
                hasFiredOnboardingCompleted = false
                finishedOnboardingThisSession = false
                showHowRidgitsWorks = false
                ridgitsStore.reset()
                referralStore.reset()
            }
        }
        .alert("Error", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Something went wrong.")
        }
        .fullScreenCover(isPresented: $showHowRidgitsWorks) {
            HowRidgitsWorksView(celebrates: true)
        }
        .sheet(isPresented: $showEmailAuthSheet) {
            EmailAuthSheet(
                onSignIn: { email, password in
                    try await authManager.signInWithEmail(email: email, password: password)
                },
                onSignUp: { email, password, birthYear in
                    try await authManager.createAccountWithEmail(
                        email: email,
                        password: password,
                        birthYear: birthYear
                    )
                }
            )
        }
    }

    private var loginView: some View {
        LoginView(
            onAppleRequest: configureAppleRequest,
            onAppleCompletion: handleAppleSignIn,
            onGoogleSignIn: signInWithGoogle,
            onEmailSignIn: { showEmailAuthSheet = true }
        )
    }

    /// Shows the intro once per account on this device, and only to someone who has just finished
    /// onboarding. Accounts that skip onboarding (App Review) never get it automatically; anyone
    /// can reopen it from Settings.
    private func presentHowRidgitsWorksIfNew() {
        guard finishedOnboardingThisSession,
              !ridgitsStore.skipsOnboarding,
              let uid = authManager.currentUser?.uid,
              !HowRidgitsWorksStorage.hasSeen(firebaseUid: uid) else { return }
        // Marked as seen when it is shown, so it can never come up a second time.
        HowRidgitsWorksStorage.markSeen(firebaseUid: uid)
        showHowRidgitsWorks = true
    }

    private func bootstrapSession() async {
        isBootstrapping = true
        defer {
            isBootstrapping = false
            sessionReady = true
        }
        await ridgitsStore.bootstrap()
        guard let uid = authManager.currentUser?.uid else { return }

        if let anonymousCode = UserDefaults.standard.string(forKey: "ridgits_pending_referral_code_anonymous"),
           !anonymousCode.isEmpty {
            RidgitsReferralStorage.savePendingCode(anonymousCode, firebaseUid: uid)
            UserDefaults.standard.removeObject(forKey: "ridgits_pending_referral_code_anonymous")
        }

        await referralStore.loadReferral()

        if ridgitsStore.skipsOnboarding {
            quizCompleted = true
            profileComplete = true
            needsBirthYear = false
            needsReferralWelcome = false
            return
        }

        let progress = try? await RidgitsFirebaseClient.shared.fetchQuizProgress(uid: uid)
        let answeredCount = progress.map { QuizCatalog.personalityAnsweredCount(in: $0.answers) } ?? 0
        hasExistingQuizProgress = answeredCount > 0
        showQuizIntro = !hasExistingQuizProgress
        let answeredEnough = answeredCount >= QuizCatalog.onboardingSkipThreshold
        let quizDoneFromServer = (try? await RidgitsFirebaseClient.shared.isQuizCompleted(uid: uid)) ?? false
        let quizDoneFromProgress = progress?.completed == true

        if answeredEnough && !quizDoneFromServer {
            if (try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)) == true {
                authManager.onboardingCompleted = true
            }
        } else if quizDoneFromProgress && !quizDoneFromServer {
            if (try? await RidgitsFirebaseClient.shared.ensureQuizCompletionRecorded(uid: uid)) == true {
                authManager.onboardingCompleted = true
            }
        }

        quizCompleted = authManager.onboardingCompleted
            || quizDoneFromServer
            || quizDoneFromProgress
            || answeredEnough
        let profile = try? await RidgitsFirebaseClient.shared.fetchUserProfile(uid: uid)
        profileComplete = profile?.isCompleteForMatching ?? false
        needsBirthYear = await authManager.needsBirthYear()
        needsReferralWelcome = !quizCompleted
            && !RidgitsReferralStorage.hasSeenWelcome(firebaseUid: uid)
            && !referralStore.hasRedeemedReferralCode
    }

    private func configureAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = AppleSignInNonce.randomNonceString()
        currentAppleNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = AppleSignInNonce.sha256(nonce)
    }

    private func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
            showError = true
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = currentAppleNonce,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Invalid Apple sign-in response"
                showError = true
                return
            }
            Task {
                do {
                    try await authManager.signInWithApple(
                        idToken: token,
                        nonce: nonce,
                        fullName: credential.fullName
                    )
                } catch {
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
        }
    }

    private func signInWithGoogle() {
        guard let presenter = RidgitsPresentation.topViewController() else {
            errorMessage = "Unable to present Google Sign-In"
            showError = true
            return
        }
        Task {
            do {
                try await authManager.signInWithGoogle(presenting: presenter)
            } catch {
                errorMessage = Self.googleSignInErrorMessage(error)
                showError = true
            }
        }
    }

    private static func googleSignInErrorMessage(_ error: Error) -> String {
        if let gidError = error as? GIDSignInError, gidError.code == .canceled {
            return "Google Sign-In was canceled."
        }

        let description = error.localizedDescription.lowercased()
        if description.contains("network connection was lost")
            || description.contains("connection error")
            || description.contains("not connected to internet")
            || description.contains("timed out") {
            return "Couldn't reach Google to finish sign-in. Check your connection and try again."
        }

        return error.localizedDescription
    }
}

// MARK: - How Ridgits works

/// Remembers, per account on this device, that the "How Ridgits works" intro has been shown.
enum HowRidgitsWorksStorage {
    private static func seenKey(firebaseUid: String) -> String {
        "ridgits_how_it_works_seen_\(firebaseUid)"
    }

    static func markSeen(firebaseUid: String) {
        UserDefaults.standard.set(true, forKey: seenKey(firebaseUid: firebaseUid))
    }

    static func hasSeen(firebaseUid: String) -> Bool {
        UserDefaults.standard.bool(forKey: seenKey(firebaseUid: firebaseUid))
    }
}

/// Full-screen screen shown once after onboarding, where it congratulates the person on finishing
/// their archetype quiz and says what to do next, and again any time from Settings, where it is
/// titled "How Ridgits works". A photograph on top, three short points and a single button.
struct HowRidgitsWorksView: View {
    /// True right after onboarding: leads with congratulations instead of the plain title.
    var celebrates = false

    @Environment(\.dismiss) private var dismiss

    private struct Point: Identifiable {
        let id: Int
        let title: String
        let detail: String
    }

    private let points = [
        Point(id: 1, title: "Make your quiz", detail: "Write a few questions only your kind of person would get right."),
        Point(id: 2, title: "Pass theirs", detail: "When you both pass each other's quiz, you see each other's socials."),
        Point(id: 3, title: "Talk it through", detail: "Peer support is a live call with a real person about dating and relationships."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            // The photograph fills whatever height the text leaves. It is a pale image, so the
            // words sit below it on the page colour in dark type instead of on top of it.
            Color.clear
                .frame(minHeight: 160)
                .overlay {
                    Image("AmbientDrift")
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView(showsIndicators: false) { text }
                }

                Button {
                    dismiss()
                } label: {
                    Text(celebrates ? "Let's go" : "Got it")
                        .font(RidgitsFont.font(17, .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(RidgitsTile.ink, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .padding(.top, 32)
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 24)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RidgitsTile.page.ignoresSafeArea())
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(celebrates ? "You found your archetype" : "How Ridgits works")
                .font(RidgitsFont.font(36, .regular))
                .foregroundStyle(RidgitsTile.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if celebrates {
                Text("Nice work. Here's what to do next.")
                    .font(RidgitsFont.font(17, .regular))
                    .foregroundStyle(RidgitsTile.dim)
                    .padding(.top, 6)
            }

            VStack(alignment: .leading, spacing: 20) {
                ForEach(points) { point in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text("\(point.id)")
                            .font(RidgitsFont.font(20, .regular))
                            .foregroundStyle(RidgitsTile.dim)
                            .frame(width: 18, alignment: .leading)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(point.title)
                                .font(RidgitsFont.font(20, .medium))
                                .foregroundStyle(RidgitsTile.ink)
                            Text(point.detail)
                                .font(RidgitsFont.font(16, .regular))
                                .foregroundStyle(RidgitsTile.dim)
                                .lineSpacing(3)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(point.id). \(point.title). \(point.detail)")
                }
            }
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24)
    }
}
