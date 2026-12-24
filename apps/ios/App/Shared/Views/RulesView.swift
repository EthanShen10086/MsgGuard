import DesignSystem
import SharedModels
import SwiftUI

struct RulesView: View {
    @Environment(AppState.self) private var appState
    @State private var newPattern = ""
    @State private var newRuleType: RuleType = .keywordBlock

    private var canEditCustomRules: Bool {
        EntitlementManager.shared.hasEntitlement(.customRules)
    }

    private let freeRuleLimit = 3

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "rules.filterTags")) {
                    ForEach(FilterTag.allCases) { tag in
                        Toggle(String(localized: String.LocalizationValue(tag.displayKey)), isOn: Binding(
                            get: { appState.filterConfig.enabledTags.contains(tag) },
                            set: { enabled in
                                if enabled {
                                    appState.filterConfig.enabledTags.insert(tag)
                                } else {
                                    appState.filterConfig.enabledTags.remove(tag)
                                }
                            }
                        ))
                    }
                }
                Section(String(localized: "rules.customRules")) {
                    if !canEditCustomRules {
                        Text(String(localized: "rules.proRequired"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Picker(String(localized: "rules.type"), selection: $newRuleType) {
                        Text(String(localized: "rules.type.keywordBlock")).tag(RuleType.keywordBlock)
                        Text(String(localized: "rules.type.keywordAllow")).tag(RuleType.keywordAllow)
                        Text(String(localized: "rules.type.numberBlock")).tag(RuleType.numberBlock)
                        Text(String(localized: "rules.type.numberAllow")).tag(RuleType.numberAllow)
                    }
                    .disabled(!canEditCustomRules)
                    TextField(String(localized: "rules.pattern"), text: $newPattern)
                        .disabled(!canEditCustomRules)
                    Button(String(localized: "rules.add")) {
                        let pattern = newPattern.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !pattern.isEmpty else { return }
                        guard canEditCustomRules || appState.filterConfig.rules.count < freeRuleLimit else { return }
                        let rule = BlockRule(type: newRuleType, pattern: pattern, priority: appState.filterConfig.rules.count)
                        appState.filterConfig.rules.append(rule)
                        newPattern = ""
                    }
                    .disabled((!canEditCustomRules && appState.filterConfig.rules.count >= freeRuleLimit)
                        || newPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if appState.filterConfig.rules.isEmpty {
                        Text(String(localized: "rules.empty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(appState.filterConfig.rules) { rule in
                        HStack {
                            Text("\(String(localized: String.LocalizationValue(rule.type.displayKey))): \(rule.pattern)")
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { rule.enabled },
                                set: { val in
                                    if let idx = appState.filterConfig.rules.firstIndex(where: { $0.id == rule.id }) {
                                        appState.filterConfig.rules[idx].enabled = val
                                    }
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                    .onDelete { indices in
                        appState.filterConfig.rules.remove(atOffsets: indices)
                    }
                }
            }
            .navigationTitle(String(localized: "tab.rules"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "rules.save")) {
                        Task { await appState.saveConfig() }
                    }
                }
            }
        }
    }
}
