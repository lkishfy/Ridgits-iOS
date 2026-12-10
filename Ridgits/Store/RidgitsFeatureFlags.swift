import Foundation

/// Compile-time feature toggles for staged rollouts.
enum RidgitsFeatureFlags {
    /// When `false`, messaging and Stripe identity verification are hidden.
    static let messagingAndIdentityVerificationEnabled = false

    /// When `false`, compatibility scores, filters, and readouts are hidden.
    static let compatibilityEnabled = false

    /// When `false`, Quick Tools (message analysis, compatibility readout) are hidden
    /// and omitted from membership paywall benefits.
    static let quickToolsEnabled = false

    /// When `false`, the Support tab runs on built-in sample data: nothing is charged or saved.
    /// Turn on once ridgits-api's support routes are deployed, the coaches are connected to
    /// Calendly, and the `RidgitsSupportCall30` product exists in App Store Connect.
    static var supportLiveBookingEnabled: Bool {
        #if DEBUG
        // Debug builds can turn live booking on for testing without changing what ships:
        // xcrun simctl spawn booted defaults write com.ridgits.app RidgitsSupportLive -bool YES
        if UserDefaults.standard.bool(forKey: "RidgitsSupportLive") { return true }
        #endif
        return false
    }
}
