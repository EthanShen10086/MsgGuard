import Foundation

public enum AppConstants {
    public static let appGroupID = "group.com.ethanshen.msgguard"
    public static let bundleID = "com.ethanshen.msgguard"

    public enum UserDefaultsKeys {
        public static let extensionEnabled = "extensionEnabled"
        public static let onboardingCompleted = "onboardingCompleted"
        public static let blockedCountToday = "blockedCountToday"
        public static let blockedCountTotal = "blockedCountTotal"
        public static let lastBlockedDate = "lastBlockedDate"
        public static let cloudLLMEnabled = "cloudLLMEnabled"
        public static let preferredLocale = "preferredLocale"
        public static let userMode = "userMode"
        public static let lastTraceID = "lastTraceID"
        public static let mailSpamActionPolicy = "mailSpamActionPolicy"
        public static let messageFilterLastActivity = "messageFilterLastActivity"
        public static let mailExtensionLastActivity = "mailExtensionLastActivity"
    }

    public enum AppGroupFiles {
        public static let rulesManifest = "rules_manifest.json"
        public static let bayesModel = "bayes_model.json"
        public static let statsSnapshot = "stats_snapshot.json"
        public static let coreMLModel = "spam_classifier.mlmodelc"
        public static let callBlocklist = "call_blocklist.json"
    }

    public enum URLSchemes {
        public static let base = "msgguard"
        public static let dashboard = "msgguard://dashboard"
        public static let settings = "msgguard://settings"
    }
}

// MARK: - macOS Mail spam handling policy

/// What the macOS Mail extension does with a message classified as spam.
///
/// Stored as a raw string in the shared App Group `UserDefaults`
/// (`AppConstants.appGroupID`) under `AppConstants.UserDefaultsKeys.mailSpamActionPolicy`.
public enum MailSpamActionPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Flag the message (red flag) and leave it in the inbox. Safest; nothing moves.
    case flag
    /// Move the message to the account's Junk mailbox (recoverable, trains Mail's junk filter).
    case moveToJunk
    /// Move the message to the account's Trash mailbox (legacy behaviour).
    case moveToTrash

    public var id: String { rawValue }

    /// Safe default for new installs and unknown/corrupt stored values.
    public static let defaultPolicy: MailSpamActionPolicy = .moveToJunk

    /// Resolves a stored raw value. Missing, empty or unknown values fall back to `defaultPolicy`.
    public static func resolve(storedValue: String?) -> MailSpamActionPolicy {
        guard let storedValue else { return defaultPolicy }
        let normalized = storedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return defaultPolicy }
        if let exact = MailSpamActionPolicy(rawValue: normalized) { return exact }
        // Tolerate legacy / loosely written values.
        switch normalized.lowercased() {
        case "flag", "mark", "markonly", "flagonly": return .flag
        case "junk", "movetojunk", "spam": return .moveToJunk
        case "trash", "movetotrash", "delete": return .moveToTrash
        default: return defaultPolicy
        }
    }

    /// Loads the policy from the shared App Group defaults.
    public static func load(appGroupID: String = AppConstants.appGroupID) -> MailSpamActionPolicy {
        let defaults = UserDefaults(suiteName: appGroupID)
        return resolve(storedValue: defaults?.string(forKey: AppConstants.UserDefaultsKeys.mailSpamActionPolicy))
    }

    /// Persists the policy to the shared App Group defaults.
    public func save(appGroupID: String = AppConstants.appGroupID) {
        UserDefaults(suiteName: appGroupID)?.set(rawValue, forKey: AppConstants.UserDefaultsKeys.mailSpamActionPolicy)
    }
}

// MARK: - Extension activity heartbeat

/// Extensions record a timestamp in the App Group each time the system calls them.
/// The host apps read it as evidence that the extension is enabled and working.
/// Apple provides no public API for an app to query whether its message filter /
/// Mail extension is enabled, so observed activity is the best available signal.
public enum ExtensionActivity {
    public static func recordMessageFilterActivity(at date: Date = Date(), appGroupID: String = AppConstants.appGroupID) {
        record(key: AppConstants.UserDefaultsKeys.messageFilterLastActivity, at: date, appGroupID: appGroupID)
    }

    public static func recordMailExtensionActivity(at date: Date = Date(), appGroupID: String = AppConstants.appGroupID) {
        record(key: AppConstants.UserDefaultsKeys.mailExtensionLastActivity, at: date, appGroupID: appGroupID)
    }

    public static func messageFilterLastActivity(appGroupID: String = AppConstants.appGroupID) -> Date? {
        lastActivity(key: AppConstants.UserDefaultsKeys.messageFilterLastActivity, appGroupID: appGroupID)
    }

    public static func mailExtensionLastActivity(appGroupID: String = AppConstants.appGroupID) -> Date? {
        lastActivity(key: AppConstants.UserDefaultsKeys.mailExtensionLastActivity, appGroupID: appGroupID)
    }

    private static func record(key: String, at date: Date, appGroupID: String) {
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return }
        defaults.set(date.timeIntervalSince1970, forKey: key)
        let countKey = key + "Count"
        defaults.set(defaults.integer(forKey: countKey) + 1, forKey: countKey)
    }

    private static func lastActivity(key: String, appGroupID: String) -> Date? {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              defaults.object(forKey: key) != nil else { return nil }
        let ts = defaults.double(forKey: key)
        guard ts > 0 else { return nil }
        return Date(timeIntervalSince1970: ts)
    }
}
