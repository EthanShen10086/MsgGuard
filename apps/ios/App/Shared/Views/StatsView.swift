import Charts
import DesignSystem
import SwiftUI

struct StatsView: View {
    @Environment(AppState.self) private var appState

    private var showAdvancedStats: Bool {
        EntitlementManager.shared.hasEntitlement(.advancedStats)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MGCard {
                        VStack(alignment: .leading) {
                            Text(String(localized: "stats.overview"))
                                .font(.headline)
                            Text(String(localized: "dashboard.blockedToday \(appState.stats.blockedToday)"))
                            Text(String(localized: "dashboard.blockedTotal \(appState.stats.blockedTotal)"))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if showAdvancedStats, !appState.stats.byCategory.isEmpty {
                        Chart {
                            ForEach(appState.stats.byCategory.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                                BarMark(x: .value(String(localized: "stats.chart.category"), String(localized: String.LocalizationValue("category.\(key)"))), y: .value(String(localized: "stats.chart.count"), value))
                            }
                        }
                        .frame(height: 200)
                        .padding()
                    } else if showAdvancedStats {
                        Text(String(localized: "stats.empty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding()
                    } else if !showAdvancedStats {
                        Text(String(localized: "stats.proRequired"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding()
                    }
                }
                .padding()
            }
            .navigationTitle(String(localized: "tab.stats"))
            .task { await appState.refreshStats() }
        }
    }
}
