import AppKit
import SwiftUI

@main
struct MsgGuardMailHostApp: App {
    var body: some Scene {
        WindowGroup {
            MailHostView()
        }
        Settings {
            MailHostView()
        }
    }
}

// MARK: - Shared App Group access
//
// The host target does not link the SharedModels package (see project.pbxproj), so the
// small set of shared keys is mirrored here. Keep in sync with
// `SharedModels/AppConstants.swift` and `SharedModels.MailSpamActionPolicy`.

enum HostShared {
    static let appGroupID = "group.com.ethanshen.msgguard"
    static let policyKey = "mailSpamActionPolicy"
    static let mailActivityKey = "mailExtensionLastActivity"
    static let statsSnapshotFile = "stats_snapshot.json"

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupID) }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }
}

/// Mirror of `SharedModels.MailSpamActionPolicy` (same raw values / storage key).
enum MailSpamActionPolicy: String, CaseIterable, Identifiable {
    case flag
    case moveToJunk
    case moveToTrash

    var id: String { rawValue }

    static let defaultPolicy: MailSpamActionPolicy = .moveToJunk

    static func resolve(storedValue: String?) -> MailSpamActionPolicy {
        guard let storedValue else { return defaultPolicy }
        let normalized = storedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = MailSpamActionPolicy(rawValue: normalized) { return exact }
        switch normalized.lowercased() {
        case "flag", "mark", "markonly", "flagonly": return .flag
        case "junk", "movetojunk", "spam": return .moveToJunk
        case "trash", "movetotrash", "delete": return .moveToTrash
        default: return defaultPolicy
        }
    }

    static func load() -> MailSpamActionPolicy {
        resolve(storedValue: HostShared.defaults?.string(forKey: HostShared.policyKey))
    }

    func save() {
        HostShared.defaults?.set(rawValue, forKey: HostShared.policyKey)
    }
}

/// Minimal decoding of the shared stats snapshot written by `SyncConfigLoader.saveStatsIncrement`.
struct HostStatsSnapshot: Decodable {
    var blockedToday: Int = 0
    var blockedTotal: Int = 0
    var lastUpdated: Date?

    enum CodingKeys: String, CodingKey {
        case blockedToday, blockedTotal, lastUpdated
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blockedToday = try c.decodeIfPresent(Int.self, forKey: .blockedToday) ?? 0
        blockedTotal = try c.decodeIfPresent(Int.self, forKey: .blockedTotal) ?? 0
        lastUpdated = try c.decodeIfPresent(Date.self, forKey: .lastUpdated)
    }

    static func load() -> HostStatsSnapshot {
        guard let url = HostShared.containerURL?.appendingPathComponent(HostShared.statsSnapshotFile),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(HostStatsSnapshot.self, from: data) else {
            return HostStatsSnapshot()
        }
        return decoded
    }
}

// MARK: - Lightweight bilingual copy (host target has no .strings resources)

private enum L {
    static var isChinese: Bool {
        (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("zh")
    }

    static func t(_ en: String, _ zh: String) -> String {
        isChinese ? zh : en
    }
}

// MARK: - Model

@MainActor
@Observable
final class MailHostModel {
    var policy: MailSpamActionPolicy = .defaultPolicy
    var lastActivity: Date?
    var stats = HostStatsSnapshot()
    var lastChecked: Date?

    var appGroupAvailable: Bool {
        HostShared.containerURL != nil
    }

    func refresh() {
        policy = MailSpamActionPolicy.load()
        if let defaults = HostShared.defaults, defaults.object(forKey: HostShared.mailActivityKey) != nil {
            let ts = defaults.double(forKey: HostShared.mailActivityKey)
            lastActivity = ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        } else {
            lastActivity = nil
        }
        stats = HostStatsSnapshot.load()
        lastChecked = Date()
    }

    func setPolicy(_ newValue: MailSpamActionPolicy) {
        policy = newValue
        newValue.save()
    }

    func openMail() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

// MARK: - Views

struct MailHostView: View {
    @State private var model = MailHostModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                statusBanner
                setupSteps
                policySection
                statsSection
                footerLinks
            }
            .padding(24)
        }
        .frame(minWidth: 520, minHeight: 560)
        .onAppear { model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("MsgGuard Mail")
                .font(.largeTitle.bold())
            Text(L.t(
                "Filter spam in Mail with on-device AI. You choose what happens to detected spam.",
                "用设备端 AI 过滤「邮件」中的垃圾邮件，检测到的垃圾邮件如何处理由你决定。"
            ))
            .foregroundStyle(.secondary)
        }
    }

    private var statusBanner: some View {
        let active = model.lastActivity != nil
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: active ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.title2)
                .foregroundStyle(active ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                if let last = model.lastActivity {
                    Text(L.t("Extension is working", "扩展正在工作"))
                        .font(.headline)
                    Text(L.t("Last message checked: ", "最近一次处理邮件：") + last.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                } else {
                    Text(L.t("No extension activity detected yet", "尚未检测到扩展活动"))
                        .font(.headline)
                    Text(L.t(
                        "Enable MsgGuard Mail in Mail → Settings → Extensions, then check for new mail and click Re-check.",
                        "请在「邮件 → 设置 → 扩展」中启用 MsgGuard Mail，然后收取新邮件并点击「重新检查」。"
                    ))
                    .foregroundStyle(.secondary)
                }
                if !model.appGroupAvailable {
                    Text(L.t(
                        "Shared App Group is unavailable, so settings can't be shared with the extension. Reinstall the app or check signing.",
                        "共享 App Group 不可用，设置无法与扩展共享。请重新安装应用或检查签名。"
                    ))
                    .foregroundStyle(.red)
                }
                if let checked = model.lastChecked {
                    Text(L.t("Checked: ", "检查时间：") + checked.formatted(date: .omitted, time: .standard))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Button(L.t("Re-check", "重新检查")) { model.refresh() }
        }
        .padding()
        .background((active ? Color.green : Color.orange).opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var setupSteps: some View {
        GroupBox(L.t("Setup", "启用步骤")) {
            VStack(alignment: .leading, spacing: 8) {
                Label(L.t("Open the Mail app.", "打开「邮件」App。"), systemImage: "1.circle")
                Label(L.t("Choose Mail → Settings… → Extensions.", "选择「邮件 → 设置… → 扩展」。"), systemImage: "2.circle")
                Label(L.t("Turn on “MsgGuard Mail”.", "勾选启用「MsgGuard Mail」。"), systemImage: "3.circle")
                Label(L.t("Receive a new email, then return here — the status above updates automatically.", "收取一封新邮件后回到这里，上方状态会自动更新。"), systemImage: "4.circle")
                HStack {
                    Button(L.t("Open Mail", "打开邮件")) { model.openMail() }
                    Button(L.t("Re-check Status", "重新检查状态")) { model.refresh() }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    private var policySection: some View {
        GroupBox(L.t("When a message is classified as spam", "当邮件被识别为垃圾邮件时")) {
            VStack(alignment: .leading, spacing: 10) {
                Picker(L.t("Action", "处理方式"), selection: Binding(
                    get: { model.policy },
                    set: { model.setPolicy($0) }
                )) {
                    Text(L.t("Flag only", "仅标记")).tag(MailSpamActionPolicy.flag)
                    Text(L.t("Move to Junk", "移入垃圾邮件")).tag(MailSpamActionPolicy.moveToJunk)
                    Text(L.t("Move to Trash", "移入废纸篓")).tag(MailSpamActionPolicy.moveToTrash)
                }
                .pickerStyle(.radioGroup)

                Text(explanation(for: model.policy))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(L.t(
                    "Default for new installs: Move to Junk. Changes apply to the next incoming message.",
                    "新安装默认：移入垃圾邮件。更改对下一封收到的邮件生效。"
                ))
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    private func explanation(for policy: MailSpamActionPolicy) -> String {
        switch policy {
        case .flag:
            return L.t(
                "Safest: the message stays in your inbox with a red flag so you can review it.",
                "最安全：邮件保留在收件箱并加上红色旗标，方便你人工复核。"
            )
        case .moveToJunk:
            return L.t(
                "Recommended: the message moves to Junk, stays readable, and helps Mail learn. You can move it back anytime.",
                "推荐：邮件移入「垃圾邮件」，仍可查看，并帮助邮件学习识别；随时可以移回收件箱。"
            )
        case .moveToTrash:
            return L.t(
                "The message moves to Trash. Trash may be emptied automatically depending on your Mail settings — review it regularly.",
                "邮件移入「废纸篓」。根据邮件设置，废纸篓可能会被自动清空，请定期检查。"
            )
        }
    }

    private var statsSection: some View {
        GroupBox(L.t("Activity", "处理统计")) {
            HStack(spacing: 32) {
                VStack(alignment: .leading) {
                    Text("\(model.stats.blockedToday)").font(.title.bold())
                    Text(L.t("Spam handled today", "今日处理垃圾邮件")).font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    Text("\(model.stats.blockedTotal)").font(.title.bold())
                    Text(L.t("Total spam handled", "累计处理垃圾邮件")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(6)
        }
    }

    private var footerLinks: some View {
        HStack(spacing: 16) {
            if let support = URL(string: "https://msgguard.app/support/") {
                Link(L.t("Support", "帮助与支持"), destination: support)
            }
            if let privacy = URL(string: "https://msgguard.app/privacy/") {
                Link(L.t("Privacy Policy", "隐私政策"), destination: privacy)
            }
            Spacer()
        }
        .font(.callout)
    }
}
