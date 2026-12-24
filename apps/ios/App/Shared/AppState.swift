import BlocklistStore
import FilterEngine
import Foundation
import SharedModels

@MainActor
@Observable
final class AppState {
    var filterConfig = FilterConfig()
    var stats = FilterStats()
    var samples: [SampleEntry] = []
    var extensionEnabled = false
    var onboardingCompleted = false
    var userMode: UserMode = .standard
    var lastTraceID = ""
    /// Last time the system invoked the Message Filter extension (App Group heartbeat).
    var messageFilterLastActivity: Date?
    /// User chose "Set up later" during onboarding.
    var onboardingSkippedSetup = false
    var isPro: Bool { EntitlementManager.shared.isPro }

    private let store = BlocklistStore()
    private var engine = HybridFilterEngine()

    init() {
        loadUserDefaults()
    }

    func loadAll() async {
        do {
            filterConfig = try await store.loadConfig()
            stats = try await store.loadStats()
            if let modelData = try await store.loadBayesModel(locale: filterConfig.locale) {
                engine.loadBayesModel(from: modelData)
            }
            if let url = try? await store.coreMLCompiledURL(locale: filterConfig.locale),
               FileManager.default.fileExists(atPath: url.path) {
                engine.loadCoreML(from: url)
            }
        } catch {
            ErrorPresenter.shared.present(MGError.store(.containerUnavailable))
        }
    }

    func saveConfig() async {
        do {
            try await store.saveConfig(filterConfig)
            if filterConfig.iCloudSyncEnabled, EntitlementManager.shared.hasEntitlement(.autoSync) {
                await CloudSyncService.shared.pushConfig(filterConfig)
            }
            if let modelData = engine.exportBayesModel() {
                try await store.saveBayesModel(modelData, locale: filterConfig.locale)
            }
            AnalyticsManager.shared.track(.settingsChanged(key: "config", value: "saved"))
        } catch {
            ErrorPresenter.shared.present(MGError.filter(.ruleSaveFailed))
        }
    }

    func submitSample(text: String, label: MessageCategory) async {
        engine.trainSample(text: text, category: label)
        samples.insert(SampleEntry(text: text, label: label), at: 0)
        if let modelData = engine.exportBayesModel() {
            try? await store.saveBayesModel(modelData, locale: filterConfig.locale)
        }
        AnalyticsManager.shared.track(.sampleSubmitted(label: label.rawValue))
    }

    func markExtensionEnabled(_ enabled: Bool) {
        extensionEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: AppConstants.UserDefaultsKeys.extensionEnabled)
        AnalyticsManager.shared.track(.extensionEnabledChanged(enabled: enabled))
    }

    func completeOnboarding() {
        onboardingCompleted = true
        UserDefaults.standard.set(true, forKey: AppConstants.UserDefaultsKeys.onboardingCompleted)
        AnalyticsManager.shared.track(.onboardingCompleted)
    }

    func refreshStats() async {
        stats = (try? await store.loadStats()) ?? stats
        refreshExtensionStatus()
    }

    /// Reads the extension heartbeat written by the Message Filter extension.
    /// Apple offers no public API to query whether an SMS filter is enabled, so
    /// observed extension activity is the strongest available evidence.
    func refreshExtensionStatus() {
        messageFilterLastActivity = ExtensionActivity.messageFilterLastActivity()
    }

    /// True when the extension has actually processed at least one message.
    var extensionVerifiedActive: Bool { messageFilterLastActivity != nil }

    func skipExtensionSetup() {
        onboardingSkippedSetup = true
        completeOnboarding()
    }

    private func loadUserDefaults() {
        let defaults = UserDefaults.standard
        extensionEnabled = defaults.bool(forKey: AppConstants.UserDefaultsKeys.extensionEnabled)
        onboardingCompleted = defaults.bool(forKey: AppConstants.UserDefaultsKeys.onboardingCompleted)
        if let mode = defaults.string(forKey: AppConstants.UserDefaultsKeys.userMode),
           let parsed = UserMode(rawValue: mode) {
            userMode = parsed
        }
    }
}
