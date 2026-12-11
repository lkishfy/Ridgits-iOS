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

    /// Live Situationship Support: real consultants, Calendly times, Apple purchases and calls.
    /// When `false`, the Support tab runs on built-in sample data and nothing is charged or saved.
    static let supportLiveBookingEnabled = true
}
