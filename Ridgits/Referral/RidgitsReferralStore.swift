import Foundation
import UIKit

@MainActor
final class RidgitsReferralStore: ObservableObject {
    @Published private(set) var referralProfile: RidgitsReferralProfile?
    @Published private(set) var referralMessage: String?
    @Published private(set) var isLoadingReferral = false
    @Published private(set) var referralLoadFailed = false
    @Published private(set) var isRedeemingReferral = false

    var hasRedeemedReferralCode: Bool {
        referralProfile?.hasRedeemedReferralCode == true
    }

    var redeemedReferralCode: String? {
        referralProfile?.redeemedReferralCode
    }

    var redeemedReferralStatusMessage: String {
        switch referralProfile?.redeemedReferralStatus {
        case "granted":
            return "Referral complete. You and your friend both unlocked a free special quiz."
        case "expired":
            return "Your last referral expired. Enter a new code below."
        case "pending":
            return RidgitsReferralLimits.referredUserQualificationMotivation
        default:
            return "This referral code is linked to your account and can't be changed."
        }
    }

    private var loadTask: Task<Void, Never>?
    private var lastLoadedAt: Date?
    private static let cacheTTL: TimeInterval = 5 * 60

    func loadReferral(force: Bool = false) async {
        if !force,
           referralProfile != nil,
           let lastLoadedAt,
           Date().timeIntervalSince(lastLoadedAt) < Self.cacheTTL {
            return
        }

        if let loadTask {
            await loadTask.value
            return
        }

        let task = Task { @MainActor in
            await performLoadReferral()
        }
        loadTask = task
        await task.value
        loadTask = nil
    }

    private func performLoadReferral() async {
        isLoadingReferral = true
        if referralProfile == nil {
            referralLoadFailed = false
        }
        defer { isLoadingReferral = false }

        do {
            let response = try await RidgitsAPIClient.shared.fetchReferralProfile()
            referralProfile = response.referral
            referralLoadFailed = false
            referralMessage = nil
            lastLoadedAt = Date()
        } catch let error as RidgitsError where error.code == "RATE_LIMITED" {
            #if DEBUG
            print("[Referral] API load failed: \(error.localizedDescription)")
            #endif
            if referralProfile == nil {
                referralLoadFailed = true
                referralMessage = error.localizedDescription
            }
        } catch {
            #if DEBUG
            print("[Referral] API load failed: \(error.localizedDescription)")
            #endif
            referralProfile = nil
            referralLoadFailed = true
            referralMessage = error.localizedDescription
        }
    }

    @discardableResult
    func redeemReferralCode(_ code: String, source: String = "profile") async -> Bool {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            referralMessage = "Enter a referral code to redeem."
            return false
        }

        if hasRedeemedReferralCode {
            referralMessage = "You've already redeemed a referral code. Each account can only use one."
            return false
        }

        isRedeemingReferral = true
        referralMessage = nil
        defer { isRedeemingReferral = false }

        do {
            let response = try await RidgitsAPIClient.shared.redeemReferralCode(trimmed, source: source)
            if response.redeemed {
                if response.bonusPending == true {
                    referralMessage = "Referral code redeemed. \(RidgitsReferralLimits.referredUserQualificationMotivation)"
                } else {
                    referralMessage = "Referral code redeemed. Thanks for joining with a friend's invite."
                }
                await loadReferral(force: true)
                return true
            } else if response.alreadyRedeemed {
                referralMessage = "You've already redeemed a referral code. Each account can only use one."
            }
            await loadReferral(force: true)
            return false
        } catch let error as RidgitsError {
            switch error {
            case .serverCoded(let message, _):
                referralMessage = message.isEmpty ? "That referral code isn't valid." : message
            case .server(let message):
                referralMessage = message.isEmpty ? "That referral code isn't valid." : message
            default:
                referralMessage = "Could not redeem referral code. Try again."
            }
            return false
        } catch {
            referralMessage = "Could not redeem referral code. Try again."
            return false
        }
    }

    func redeemPendingReferralIfNeeded(firebaseUid: String) async {
        guard let pendingCode = RidgitsReferralStorage.loadPendingCode(firebaseUid: firebaseUid) else { return }

        let redeemed = await redeemReferralCode(pendingCode, source: "signup")
        if redeemed || hasRedeemedReferralCode {
            RidgitsReferralStorage.clearPendingCode(firebaseUid: firebaseUid)
        } else if let message = referralMessage,
                  message.contains("isn't valid") || message.contains("not found") || message.contains("Invalid") {
            RidgitsReferralStorage.clearPendingCode(firebaseUid: firebaseUid)
        }
    }

    func qualifyReferralIfNeeded() async {
        _ = try? await RidgitsAPIClient.shared.qualifyReferral()
        await loadReferral(force: true)
    }

    func copyReferralCodeToClipboard() {
        guard let code = referralProfile?.code else { return }
        UIPasteboard.general.string = code
        referralMessage = "Referral code copied."
    }

    func shareReferralMessage() -> String? {
        referralProfile?.shareMessage
    }

    func reset() {
        referralProfile = nil
        referralMessage = nil
        referralLoadFailed = false
        isLoadingReferral = false
        isRedeemingReferral = false
        loadTask?.cancel()
        loadTask = nil
        lastLoadedAt = nil
    }
}
