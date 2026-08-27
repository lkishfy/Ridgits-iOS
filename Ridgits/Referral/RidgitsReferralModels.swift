import Foundation

enum RidgitsReferralLimits {
    static let maxReferrals = 3
    static let bonusPacksPerFriend = 1
    static let qualificationWindowDays = 14

    static var referredUserQualificationMotivation: String {
        "Finish your personality quiz within \(qualificationWindowDays) days of signing up and you'll both unlock a free special quiz."
    }

    static func gateTitle(for slot: Int) -> String {
        "Locked · \(referralsRequiredLabel(for: slot))"
    }

    static func referralsRequiredLabel(for slot: Int) -> String {
        switch slot {
        case 1: return "1 referral"
        default: return "\(slot) referrals"
        }
    }

    static func gateMessage(for slot: Int, referralsCompleted: Int) -> String {
        let needed = max(slot - referralsCompleted, 1)
        if needed == 1 {
            return "Refer \(needed) more friend who finishes their quiz to unlock this special quiz. Share your code below."
        }
        return "Refer \(needed) more friends who finish their quiz to unlock this special quiz. Share your code below."
    }
}

enum RidgitsReferralStorage {
    private static func pendingKey(firebaseUid: String) -> String {
        "ridgits_pending_referral_code_\(firebaseUid)"
    }

    private static func welcomeSeenKey(firebaseUid: String) -> String {
        "ridgits_referral_welcome_seen_\(firebaseUid)"
    }

    static func savePendingCode(_ code: String, firebaseUid: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UserDefaults.standard.set(trimmed.uppercased(), forKey: pendingKey(firebaseUid: firebaseUid))
    }

    static func loadPendingCode(firebaseUid: String) -> String? {
        guard let raw = UserDefaults.standard.string(forKey: pendingKey(firebaseUid: firebaseUid)) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed.uppercased()
    }

    static func clearPendingCode(firebaseUid: String) {
        UserDefaults.standard.removeObject(forKey: pendingKey(firebaseUid: firebaseUid))
    }

    static func markWelcomeSeen(firebaseUid: String) {
        UserDefaults.standard.set(true, forKey: welcomeSeenKey(firebaseUid: firebaseUid))
    }

    static func hasSeenWelcome(firebaseUid: String) -> Bool {
        UserDefaults.standard.bool(forKey: welcomeSeenKey(firebaseUid: firebaseUid))
    }
}

struct RidgitsReferralProfile: Decodable, Equatable {
    let code: String
    let shareMessage: String
    let referralsCompleted: Int
    let maxReferrals: Int
    let bonusPacksPerFriend: Int
    let canEarnMoreReferrals: Bool
    let hasRedeemedReferralCode: Bool
    let redeemedReferralCode: String?
    let redeemedReferralStatus: String?
}

struct RidgitsReferralProfileResponse: Decodable {
    let referral: RidgitsReferralProfile
}

struct RidgitsReferralRedeemResponse: Decodable {
    let redeemed: Bool
    let alreadyRedeemed: Bool
    let grantedPackId: String?
    let bonusPending: Bool?
}

struct RidgitsReferralQualifyResponse: Decodable {
    let granted: Bool
    let grantedPackId: String?
}
