import SwiftUI
import FirebaseCore
import GoogleSignIn

@main
struct RidgitsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var authManager = AuthManager()
    @StateObject private var ridgitsStore = RidgitsStore()
    @StateObject private var referralStore = RidgitsReferralStore()
    @StateObject private var deepLinkRouter = RidgitsDeepLinkRouter()
    @StateObject private var nearbyPresence = RidgitsNearbyPresenceService()
    @StateObject private var pokeInbox = RidgitsPokeInbox()

    init() {
        AppDelegate.pushService = RidgitsPushNotificationService.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .buttonStyle(RidgitsHapticPlainButtonStyle())
                .environmentObject(authManager)
                .environmentObject(ridgitsStore)
                .environmentObject(referralStore)
                .environmentObject(deepLinkRouter)
                .environmentObject(nearbyPresence)
                .environmentObject(pokeInbox)
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    // Google OAuth redirect must be handled here in SwiftUI apps;
                    // otherwise token exchange to oauth2.googleapis.com can fail.
                    if GIDSignIn.sharedInstance.handle(url) {
                        return
                    }
                    _ = deepLinkRouter.handle(url)
                }
                .onChange(of: deepLinkRouter.identityReturnReceived) { _, received in
                    guard received else { return }
                    Task { await ridgitsStore.refreshAccessInBackground() }
                }
                .onAppear {
                    RidgitsPushNotificationService.shared.configure(deepLinkRouter: deepLinkRouter)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                nearbyPresence.handleAppBecameActive()
                RidgitsPosthog.capture("app_became_active")
                RidgitsPushNotificationService.shared.requestAuthorizationAndRegister()
                Task { await RidgitsPushNotificationService.shared.syncTokenWithBackend() }
            case .background:
                nearbyPresence.handleAppEnteredBackground()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var pushService: RidgitsPushNotificationService?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        RidgitsFont.registerAll()
        RidgitsFirebaseBootstrap.configureAppCheck()
        FirebaseApp.configure()
        configureGoogleSignIn()

        RidgitsPosthog.configure()
        RidgitsPosthog.capture("app_opened", properties: ["cold_start": true])

        if let remoteNotification = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
            Task { @MainActor in
                Self.pushService?.handleNotificationPayload(remoteNotification)
            }
        }

        for scene in application.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.backgroundColor = .white
            }
        }

        return true
    }

    private func configureGoogleSignIn() {
        GIDSignIn.sharedInstance.configuration = RidgitsFirebaseBootstrap.googleSignInConfiguration()
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            Self.pushService?.handleDeviceToken(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("[RidgitsPush] APNs registration failed:", error.localizedDescription)
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        if GIDSignIn.sharedInstance.handle(url) {
            return true
        }
        if RidgitsAppLinks.isIdentityCompleteURL(url) {
            NotificationCenter.default.post(
                name: RidgitsAppLinks.identityVerificationCompleteNotification,
                object: url
            )
            return true
        }
        return false
    }
}
