import Foundation
import FirebaseAuth
import FirebaseAppCheck

struct RidgitsAccountAccess: Decodable {
    let hasNearbyAccess: Bool
    let subscriptionExpiresAt: String?
    let subscriptionSource: String?
    let subscriptionTier: String?
    /// `ultimate` for Ridgits Ultimate, which the server stores as the Ultra tier.
    var subscriptionPlan: String? = nil
    let identityVerificationStatus: String?
    let identityVerifiedAt: String?
    let phoneVerificationStatus: String?
    let phoneVerifiedAt: String?
    let profilePhotoIdentityMatchStatus: String?
    let profilePhotoIdentityMatchAt: String?
    let profilePhotoIdentityMatchScore: Double?
    let canSubscribe: Bool?
    let canMessage: Bool?
    let skipOnboarding: Bool?
}

struct RidgitsLinkPurchaseResult: Decodable {
    let linked: Bool
    let idempotent: Bool
}

struct RidgitsNearbyMatchesResult {
    let matches: [RidgitsMatch]
    let closeMatchCount: Int
    let closeMatches: [RidgitsCloseMatchPreview]
}

struct RidgitsCloseMatchPreview: Identifiable, Equatable, Codable, Hashable {
    let userId: String
    let name: String
    let image: String

    var id: String { userId }

    static func fromDictionary(_ dict: [String: Any]) -> RidgitsCloseMatchPreview? {
        guard let userId = dict["userId"] as? String else { return nil }
        let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let image = (dict["image"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.lowercased() != "anonymous", !image.isEmpty else { return nil }
        return RidgitsCloseMatchPreview(userId: userId, name: name, image: image)
    }
}

struct RidgitsSignupValidation {
    let ok: Bool
    let error: String?
    let code: String?
}

struct RidgitsRidgitPassResult {
    let passId: String
    let alreadyRecorded: Bool
    let mutualUnlock: Bool
    let otherUserId: String?

    static func fromDictionary(_ data: [String: Any]) -> RidgitsRidgitPassResult? {
        guard let passId = data["passId"] as? String else { return nil }
        return RidgitsRidgitPassResult(
            passId: passId,
            alreadyRecorded: data["alreadyRecorded"] as? Bool ?? false,
            mutualUnlock: data["mutualUnlock"] as? Bool ?? false,
            otherUserId: data["otherUserId"] as? String
        )
    }
}

@MainActor
final class RidgitsAPIClient {
    static let shared = RidgitsAPIClient()

    private init() {}

    private var baseURL: URL {
        #if DEBUG
        let secretNames = ["Secrets", "Secrets.example"]
        #else
        let secretNames = ["Secrets"]
        #endif
        for name in secretNames {
            if let path = Bundle.main.path(forResource: name, ofType: "plist"),
               let secrets = NSDictionary(contentsOfFile: path) as? [String: Any],
               let urlString = secrets["ridgitsApiBaseURL"] as? String,
               let url = URL(string: urlString) {
                return url
            }
        }
        return URL(string: "https://ridgits-api.vercel.app")!
    }

    func fetchAccountAccess() async throws -> RidgitsAccountAccess {
        let data = try await authorizedRequest(path: "/api/account/access", method: "GET", body: nil)
        return RidgitsAccountAccess(
            hasNearbyAccess: data["hasNearbyAccess"] as? Bool ?? false,
            subscriptionExpiresAt: data["subscriptionExpiresAt"] as? String,
            subscriptionSource: data["subscriptionSource"] as? String,
            subscriptionTier: data["subscriptionTier"] as? String,
            subscriptionPlan: data["subscriptionPlan"] as? String,
            identityVerificationStatus: data["identityVerificationStatus"] as? String,
            identityVerifiedAt: data["identityVerifiedAt"] as? String,
            phoneVerificationStatus: data["phoneVerificationStatus"] as? String,
            phoneVerifiedAt: data["phoneVerifiedAt"] as? String,
            profilePhotoIdentityMatchStatus: data["profilePhotoIdentityMatchStatus"] as? String,
            profilePhotoIdentityMatchAt: data["profilePhotoIdentityMatchAt"] as? String,
            profilePhotoIdentityMatchScore: data["profilePhotoIdentityMatchScore"] as? Double,
            canSubscribe: data["canSubscribe"] as? Bool,
            canMessage: data["canMessage"] as? Bool,
            skipOnboarding: data["skipOnboarding"] as? Bool
        )
    }

    func fetchIdentityStatus() async throws -> RidgitsIdentityStatus {
        let data = try await authorizedRequest(path: "/api/identity/status", method: "GET", body: nil)
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsIdentityStatus.self, from: json)
    }

    func createIdentityVerificationSession() async throws -> RidgitsIdentitySessionResponse {
        let data = try await authorizedRequest(path: "/api/identity/session", method: "POST", body: [:])
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsIdentitySessionResponse.self, from: json)
    }

    func matchProfilePhotoToIdentity() async throws -> RidgitsProfilePhotoMatchResult {
        let data = try await authorizedRequest(path: "/api/identity/match-profile-photo", method: "POST", body: [:])
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsProfilePhotoMatchResult.self, from: json)
    }

    func registerProfilePhoto(imageUrl: String) async throws -> RidgitsRegisterProfilePhotoResult {
        let data = try await authorizedRequest(
            path: "/api/profile/register-photo",
            method: "POST",
            body: ["imageUrl": imageUrl]
        )
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsRegisterProfilePhotoResult.self, from: json)
    }

    func syncPublicProfile() async throws {
        _ = try await authorizedRequest(path: "/api/profile/sync-public", method: "POST", body: [:])
    }

    func fetchUnlockedSocialInfo(for userId: String) async throws -> RidgitsSocialInfo? {
        let data = try await authorizedRequest(
            path: "/api/profile/social?userId=\(userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? userId)",
            method: "GET",
            body: nil
        )
        let handle = (data["socialHandle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let platform = RidgitsSocialPlatform.from(storageValue: data["socialPlatform"] as? String)
        let info = RidgitsSocialInfo(platform: platform, handle: handle)
        return info.isEmpty ? nil : info
    }

    func fetchPairSocialUnlock(for userId: String) async throws -> RidgitsPairSocialUnlock? {
        let data = try await authorizedRequest(
            path: "/api/ridgits/pair-social?userId=\(userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? userId)",
            method: "GET",
            body: nil
        )
        return RidgitsPairSocialUnlock.fromDictionary(data)
    }

    func linkPurchase(
        transactionId: String,
        productId: String,
        signedTransactionInfo: String,
        restoring: Bool = false
    ) async throws -> RidgitsLinkPurchaseResult {
        var body: [String: Any] = [
            "transactionId": transactionId,
            "productId": productId,
            "signedTransactionInfo": signedTransactionInfo,
        ]
        if restoring {
            body["restoring"] = true
        }
        let data = try await authorizedRequest(
            path: "/api/iap/link-purchase",
            method: "POST",
            body: body
        )
        return RidgitsLinkPurchaseResult(
            linked: data["linked"] as? Bool ?? false,
            idempotent: data["idempotent"] as? Bool ?? false
        )
    }

    func syncRenewalPreference(
        renewalProductId: String,
        signedRenewalInfo: String?
    ) async throws -> Bool {
        var body: [String: Any] = ["renewalProductId": renewalProductId]
        if let signedRenewalInfo, !signedRenewalInfo.isEmpty {
            body["signedRenewalInfo"] = signedRenewalInfo
        }
        let data = try await authorizedRequest(
            path: "/api/iap/sync-renewal",
            method: "POST",
            body: body
        )
        return data["synced"] as? Bool ?? false
    }

    func findMatches(
        maxDistance: Int,
        previewCloseMatches: Bool = false
    ) async throws -> RidgitsNearbyMatchesResult {
        var body: [String: Any] = ["maxDistance": maxDistance]
        if previewCloseMatches {
            body["previewCloseMatches"] = true
        }
        let data = try await authorizedRequest(
            path: "/api/matches/nearby",
            method: "POST",
            body: body
        )
        return RidgitsNearbyMatchesResult(
            matches: parseMatches(data["matches"]),
            closeMatchCount: data["closeMatchCount"] as? Int ?? data["hiddenNearbyCount"] as? Int ?? 0,
            closeMatches: parseCloseMatchPreviews(data["closeMatches"])
        )
    }

    func getTopNationwideMatches(limit: Int = 50, forceRefresh: Bool = false) async throws -> [RidgitsMatch] {
        var body: [String: Any] = ["limit": limit]
        if forceRefresh {
            body["forceRefresh"] = true
        }
        let data = try await authorizedRequest(
            path: "/api/matches/nationwide",
            method: "POST",
            body: body
        )
        return parseMatches(data["matches"])
    }

    func startConversation(toUserId: String, message: String) async throws -> String {
        let data = try await authorizedRequest(
            path: "/api/messaging/start",
            method: "POST",
            body: ["toUserId": toUserId, "message": message]
        )
        guard let conversationId = data["conversationId"] as? String else {
            throw RidgitsError.server("Could not start conversation.")
        }
        return conversationId
    }

    func approveConversation(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/approve",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func declineConversation(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/decline",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func withdrawConversation(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/withdraw",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func sendMessage(conversationId: String, message: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/send",
            method: "POST",
            body: ["conversationId": conversationId, "message": message]
        )
    }

    func markConversationRead(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/read",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func flagConversation(conversationId: String, reason: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/flag",
            method: "POST",
            body: ["conversationId": conversationId, "reason": reason]
        )
    }

    func archiveConversation(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/archive",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func unarchiveConversation(conversationId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/messaging/unarchive",
            method: "POST",
            body: ["conversationId": conversationId]
        )
    }

    func markQuizComplete() async throws {
        _ = try await authorizedRequest(path: "/api/quiz/complete", method: "POST", body: [:])
    }

    func fetchMessagingQuota() async throws -> RidgitsMonthlyMessageQuota {
        let data = try await authorizedRequest(path: "/api/messaging/quota", method: "GET", body: nil)
        let quota = data["quota"] as? [String: Any] ?? [:]
        guard let parsed = RidgitsMonthlyMessageQuota.fromDictionary(quota) else {
            throw RidgitsError.decoding
        }
        return parsed
    }

    func fetchPokeCredits() async throws -> RidgitsPokeCredits {
        let data = try await authorizedRequest(path: "/api/pokes/quota", method: "GET", body: nil)
        let credits = data["credits"] as? [String: Any] ?? [:]
        guard let parsed = RidgitsPokeCredits.fromDictionary(credits) else {
            throw RidgitsError.decoding
        }
        return parsed
    }

    func registerDevice(deviceId: String, fcmToken: String, appVersion: String?, deviceModel: String?) async throws {
        var body: [String: Any] = [
            "deviceId": deviceId,
            "fcmToken": fcmToken,
            "platform": "ios",
        ]
        if let appVersion { body["appVersion"] = appVersion }
        if let deviceModel { body["deviceModel"] = deviceModel }
        _ = try await authorizedRequest(path: "/api/notifications/register-device", method: "POST", body: body)
    }

    func unregisterDevice(deviceId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/notifications/register-device",
            method: "DELETE",
            body: ["deviceId": deviceId]
        )
    }

    func fetchNotificationPreferences() async throws -> RidgitsNotificationPreferences {
        let data = try await authorizedRequest(path: "/api/notifications/preferences", method: "GET", body: nil)
        let prefs = data["preferences"] as? [String: Any] ?? [:]
        return RidgitsNotificationPreferences.fromDictionary(prefs)
    }

    func updateNotificationPreferences(_ preferences: RidgitsNotificationPreferences) async throws -> RidgitsNotificationPreferences {
        let data = try await authorizedRequest(
            path: "/api/notifications/preferences",
            method: "PATCH",
            body: preferences.asDictionary()
        )
        let prefs = data["preferences"] as? [String: Any] ?? [:]
        return RidgitsNotificationPreferences.fromDictionary(prefs)
    }

    func recordNotificationOpened(type: String, metadata: [String: String]) async throws {
        _ = try await authorizedRequest(
            path: "/api/notifications/preferences",
            method: "POST",
            body: ["type": type, "metadata": metadata]
        )
    }

    func sendPoke(toUserId: String) async throws -> String {
        let data = try await authorizedRequest(
            path: "/api/pokes/send",
            method: "POST",
            body: ["toUserId": toUserId]
        )
        guard let pokeId = data["pokeId"] as? String else {
            throw RidgitsError.server("Could not send poke.")
        }
        return pokeId
    }

    /// Tells the server someone opened the quiz of a member who has not made one, so that member
    /// can be told people are trying. The server counts each pair once a week.
    func reportQuizInterest(toUserId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/ridgits/quiz-interest",
            method: "POST",
            body: ["toUserId": toUserId]
        )
    }

    func unpoke(pokeId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/pokes/unpoke",
            method: "POST",
            body: ["pokeId": pokeId]
        )
    }

    func dismissReceivedPoke(pokeId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/pokes/dismiss",
            method: "POST",
            body: ["pokeId": pokeId]
        )
    }

    func markPokeSeen(pokeId: String, profileVisited: Bool = false) async throws {
        _ = try await authorizedRequest(
            path: "/api/pokes/seen",
            method: "POST",
            body: ["pokeId": pokeId, "profileVisited": profileVisited]
        )
    }

    func submitRidgitPass(ridgitId: String, answers: [Int]) async throws -> RidgitsRidgitPassResult? {
        let data = try await authorizedRequest(
            path: "/api/ridgits/pass",
            method: "POST",
            body: ["ridgitId": ridgitId, "answers": answers]
        )
        return RidgitsRidgitPassResult.fromDictionary(data)
    }

    func markRidgitPassSeen(passId: String, profileVisited: Bool = false) async throws {
        _ = try await authorizedRequest(
            path: "/api/ridgits/pass/seen",
            method: "POST",
            body: ["passId": passId, "profileVisited": profileVisited]
        )
    }

    func dismissRidgitPass(passId: String) async throws {
        _ = try await authorizedRequest(
            path: "/api/ridgits/pass/dismiss",
            method: "POST",
            body: ["passId": passId]
        )
    }

    func deleteAccount() async throws {
        _ = try await authorizedRequest(path: "/api/account/delete", method: "DELETE", body: nil)
    }

    func fetchReferralProfile() async throws -> RidgitsReferralProfileResponse {
        let data = try await authorizedRequest(path: "/api/referrals/profile", method: "GET", body: nil)
        let json = try JSONSerialization.data(withJSONObject: data)
        let decoder = JSONDecoder()
        return try decoder.decode(RidgitsReferralProfileResponse.self, from: json)
    }

    func redeemReferralCode(_ referralCode: String, source: String = "profile") async throws -> RidgitsReferralRedeemResponse {
        let data = try await authorizedRequest(
            path: "/api/referrals/redeem",
            method: "POST",
            body: ["referralCode": referralCode, "source": source]
        )
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsReferralRedeemResponse.self, from: json)
    }

    func qualifyReferral() async throws -> RidgitsReferralQualifyResponse {
        let data = try await authorizedRequest(path: "/api/referrals/qualify", method: "POST", body: [:])
        let json = try JSONSerialization.data(withJSONObject: data)
        return try JSONDecoder().decode(RidgitsReferralQualifyResponse.self, from: json)
    }

    func saveBirthYear(_ birthYear: Int) async throws {
        _ = try await authorizedRequest(path: "/api/profile/birth-year", method: "POST", body: ["birthYear": birthYear])
    }

    /// Authoritative pre-signup / post-OAuth check (disposable email, minimum-age birth year).
    /// Unauthenticated — safe to call before a Firebase Auth account exists.
    func validateSignup(email: String? = nil, birthYear: Int? = nil) async throws -> RidgitsSignupValidation {
        var body: [String: Any] = [:]
        if let email { body["email"] = email }
        if let birthYear { body["birthYear"] = birthYear }

        var request = URLRequest(url: baseURL.appendingPathComponent("/api/auth/validate-signup"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 20
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RidgitsError.server("Invalid response")
        }
        let json = (try? JSONSerialization.jsonObject(with: responseData) as? [String: Any]) ?? [:]

        guard (200...299).contains(http.statusCode) else {
            let message = json["error"] as? String ?? "Could not validate signup (\(http.statusCode))"
            if let code = json["code"] as? String {
                throw RidgitsError.serverCoded(message: message, code: code)
            }
            throw RidgitsError.server(message)
        }

        return RidgitsSignupValidation(
            ok: json["ok"] as? Bool ?? true,
            error: json["error"] as? String,
            code: json["code"] as? String
        )
    }

    // MARK: - Situationship Support

    func fetchSupportCatalog() async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coaches", method: "GET", body: nil)
    }

    func fetchSupportBookings() async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/bookings", method: "GET", body: nil)
    }

    func createSupportBooking(coachId: String, startTime: String, timezone: String) async throws -> [String: Any] {
        try await authorizedRequest(
            path: "/api/support/bookings",
            method: "POST",
            // The app shows the "this is not therapy" notice and books only after the member accepts it.
            body: ["coachId": coachId, "startTime": startTime, "timezone": timezone, "acknowledgedNotTherapy": true]
        )
    }

    func rescheduleSupportBooking(id: String, startTime: String) async throws -> [String: Any] {
        try await authorizedRequest(
            path: "/api/support/bookings/\(id)/reschedule",
            method: "POST",
            body: ["startTime": startTime]
        )
    }

    /// A short-lived pass into the booking's private audio room, for the member or their coach.
    func joinSupportCall(bookingId: String) async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/calls/\(bookingId)/join", method: "POST", body: [:])
    }

    /// For a coach: their upcoming calls. For everyone else: `isCoach` is false.
    func fetchSupportCoachSchedule() async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach", method: "GET", body: nil)
    }

    /// Sets the signed-in coach's own photo for their Support card.
    func uploadSupportCoachPhoto(imageBase64: String) async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach/photo", method: "POST", body: ["imageBase64": imageBase64])
    }

    /// A consultant switches their own bookings on or off.
    func setSupportCoachTakingBookings(_ takingBookings: Bool) async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach", method: "PATCH", body: ["takingBookings": takingBookings])
    }

    /// The transcript of one of the signed-in consultant's finished calls.
    func fetchSupportTranscript(bookingId: String) async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/bookings/\(bookingId)/transcript", method: "GET", body: nil)
    }

    /// A consultant connects their own Calendly. With only a token it lists their event types;
    /// with an event type as well it saves the connection.
    func connectSupportCoachCalendly(token: String, eventTypeURI: String?) async throws -> [String: Any] {
        var body: [String: Any] = ["token": token]
        if let eventTypeURI { body["eventTypeUri"] = eventTypeURI }
        return try await authorizedRequest(path: "/api/support/coach/calendly", method: "POST", body: body)
    }

    func disconnectSupportCoachCalendly() async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach/calendly", method: "DELETE", body: nil)
    }

    /// A consultant edits the bio on their own card.
    func updateSupportCoachBio(_ bio: String) async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach", method: "PATCH", body: ["bio": bio])
    }

    /// A consultant's document inbox.
    func fetchSupportCoachDocuments() async throws -> [String: Any] {
        try await authorizedRequest(path: "/api/support/coach/documents", method: "GET", body: nil)
    }

    func signSupportCoachDocument(id: String, signedName: String, signatureImageBase64: String) async throws -> [String: Any] {
        try await authorizedRequest(
            path: "/api/support/coach/documents/\(id)/sign",
            method: "POST",
            body: ["signedName": signedName, "signatureImageBase64": signatureImageBase64]
        )
    }

    private func parseMatches(_ value: Any?) -> [RidgitsMatch] {
        guard let matches = value as? [[String: Any]] else { return [] }
        return matches.compactMap(RidgitsMatch.fromDictionary)
    }

    private func parseCloseMatchPreviews(_ value: Any?) -> [RidgitsCloseMatchPreview] {
        guard let matches = value as? [[String: Any]] else { return [] }
        return matches.compactMap(RidgitsCloseMatchPreview.fromDictionary)
    }

    private func authorizedRequest(
        path: String,
        method: String,
        body: [String: Any]?
    ) async throws -> [String: Any] {
        try await performAuthorizedRequest(path: path, method: method, body: body, forceRefreshAppCheck: false)
    }

    private func performAuthorizedRequest(
        path: String,
        method: String,
        body: [String: Any]?,
        forceRefreshAppCheck: Bool
    ) async throws -> [String: Any] {
        guard let user = Auth.auth().currentUser else {
            throw RidgitsError.notAuthenticated
        }

        let token = try await user.getIDToken()
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 300

        do {
            let appCheckToken = try await AppCheck.appCheck().token(forcingRefresh: forceRefreshAppCheck)
            request.setValue(appCheckToken.token, forHTTPHeaderField: "X-Firebase-AppCheck")
        } catch {
            print("[App Check] Failed to fetch token for \(method) \(path): \(error.localizedDescription)")
            #if DEBUG
            print("[App Check] Register the debug token from Xcode console in Firebase → App Check → iOS → Manage debug tokens")
            #endif
        }

        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RidgitsError.server("Invalid response")
        }

        let json = (try? JSONSerialization.jsonObject(with: responseData) as? [String: Any]) ?? [:]
        if http.statusCode == 401,
           json["code"] as? String == "APP_CHECK_INVALID",
           !forceRefreshAppCheck {
            return try await performAuthorizedRequest(
                path: path,
                method: method,
                body: body,
                forceRefreshAppCheck: true
            )
        }

        guard (200...299).contains(http.statusCode) else {
            let rawMessage = json["error"] as? String ?? "Request failed (\(http.statusCode))"
            let code = json["code"] as? String
            let message = RidgitsCustomerFacingError.sanitize(rawMessage, code: code)
            RidgitsFirestoreIndexErrorLogging.logIfMissingIndex(rawMessage, context: "\(method) \(path)")
            if let code {
                throw RidgitsError.serverCoded(message: message, code: code)
            }
            throw RidgitsError.server(message)
        }
        return json
    }
}
