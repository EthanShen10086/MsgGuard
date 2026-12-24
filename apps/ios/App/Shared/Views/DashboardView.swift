import DesignSystem
import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ExtensionStatusBanner()
                    MGCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(String(localized: "stats.overview"))
                                .font(.headline)
                            Text(String(localized: "dashboard.blockedToday \(appState.stats.blockedToday)"))
                            Text(String(localized: "dashboard.blockedTotal \(appState.stats.blockedTotal)"))
                                .foregroundStyle(.secondary)
                            if appState.stats.blockedTotal == 0 {
                                Text(String(localized: "dashboard.emptyStats"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    MGPrimaryButton(String(localized: "dashboard.refreshStats")) {
                        Task { await appState.refreshStats() }
                    }
                    MGPrimaryButton(String(localized: "dashboard.manageExtension")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(String(localized: "tab.home"))
            .task { await appState.refreshStats() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { appState.refreshExtensionStatus() }
            }
        }
    }
}
