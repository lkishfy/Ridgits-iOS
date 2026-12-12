import Foundation
import FirebaseAuth

@MainActor
final class RidgitsDeepLinkRouter: ObservableObject {
    @Published private(set) var pendingRidgitId: String?
    @Published private(set) var pendingRoute: RidgitsEngagementRoute?

    @Published private(set) var identityReturnReceived = false

    func handle(_ url: URL) -> Bool {
        if RidgitsAppLinks.isIdentityCompleteURL(url) {
            guard RidgitsFeatureFlags.messagingAndIdentityVerificationEnabled else { return false }
            guard IdentityVerificationCoordinator.shared.isVerifying else { return false }
            identityReturnReceived = true
            NotificationCenter.default.post(name: RidgitsAppLinks.identityVerificationCompleteNotification, object: nil)
            RidgitsPosthog.capture("deep_link_opened", properties: ["route": "identity_complete"])
            return true
        }
        if let referralCode = RidgitsAppLinks.parseReferralCode(from: url) {
            if let uid = FirebaseAuth.Auth.auth().currentUser?.uid {
                RidgitsReferralStorage.savePendingCode(referralCode, firebaseUid: uid)
            } else {
                UserDefaults.standard.set(referralCode, forKey: "ridgits_pending_referral_code_anonymous")
            }
            RidgitsPosthog.capture("deep_link_opened", properties: ["route": "referral"])
            return true
        }
        if let id = RidgitsAppLinks.parseRidgitId(from: url) {
            pendingRidgitId = id
            pendingRoute = .ridgit(id: id)
            RidgitsPosthog.capture("deep_link_opened", properties: ["route": "ridgit"])
            return true
        }
        if let packId = RidgitsAppLinks.parsePackId(from: url) {
            pendingRoute = .pack(id: packId)
            RidgitsPosthog.capture("deep_link_opened", properties: ["route": "pack"])
            return true
        }
        return false
    }

    func route(to engagementRoute: RidgitsEngagementRoute) {
        pendingRoute = engagementRoute
        switch engagementRoute {
        case .ridgit(let id):
            pendingRidgitId = id
        case .pack, .home, .matches, .messages, .inbox, .socialUnlock, .support:
            break
        }
        RidgitsPosthog.capture("deep_link_opened", properties: [
            "route": engagementRoute.analyticsRouteName,
        ])
    }

    func clearPendingRidgit() {
        pendingRidgitId = nil
    }

    func clearPendingRoute() {
        pendingRoute = nil
    }
}
