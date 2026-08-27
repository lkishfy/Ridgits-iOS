import Foundation
import PostHog

enum RidgitsPosthog {
    private static let appName = "ios_ridgits"
    private static var didInit = false

    static func configure() {
        guard !didInit else { return }
        // Prefer Info.plist; fall back to Secrets.plist
        let apiKey = Self.stringConfig(key: "POSTHOG_API_KEY")
            ?? Self.secretsString(key: "posthogApiKey")
        guard let apiKey, !apiKey.isEmpty else { return }
        let host = Self.stringConfig(key: "POSTHOG_HOST")
            ?? Self.secretsString(key: "posthogHost")
            ?? "https://us.i.posthog.com"

        let config = PostHogConfig(projectToken: apiKey, host: host)
        config.captureApplicationLifecycleEvents = true
        config.captureScreenViews = false
        config.sessionReplay = false
        config.personProfiles = .identifiedOnly

        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.register(["app": appName, "platform": "ios"])
        didInit = true
    }

    static var isEnabled: Bool { didInit }

    static func capture(_ event: String, properties: [String: Any] = [:]) {
        guard isEnabled else { return }
        var merged = properties
        merged["app"] = appName
        PostHogSDK.shared.capture(event, properties: merged)
    }

    static func captureScreen(_ screen: String, properties: [String: Any] = [:]) {
        var merged = properties
        merged["screen"] = screen
        capture("ios_screen_viewed", properties: merged)
    }

    static func identify(userId: String, email: String? = nil, name: String? = nil, properties: [String: Any] = [:]) {
        guard isEnabled else { return }
        var props = properties
        props["app"] = appName
        props["platform"] = "ios"
        if let email, !email.isEmpty { props["email"] = email }
        if let name, !name.isEmpty { props["name"] = name }
        PostHogSDK.shared.identify(userId, userProperties: props)
        PostHogSDK.shared.register(["app": appName, "platform": "ios"])
    }

    static func resetIdentity() {
        guard isEnabled else { return }
        PostHogSDK.shared.reset()
        PostHogSDK.shared.register(["app": appName, "platform": "ios"])
    }

    private static func stringConfig(key: String) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    private static func secretsString(key: String) -> String? {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
              let raw = dict[key] as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
