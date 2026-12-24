import DesignSystem
import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @State private var step = 0

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 12)
            Image(systemName: steps[step].icon)
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(steps[step].title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(steps[step].subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if step == steps.count - 1 {
                setupPanel
            }
            Spacer(minLength: 12)

            MGPrimaryButton(step < steps.count - 1 ? "onboarding.next" : "onboarding.finish") {
                if step < steps.count - 1 {
                    step += 1
                } else {
                    appState.completeOnboarding()
                }
            }
            .padding(.horizontal)

            if step == steps.count - 1 {
                Button(String(localized: "onboarding.skip")) {
                    appState.skipExtensionSetup()
                }
                .font(.callout)
            }

            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { index in
                    Circle()
                        .fill(index == step ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.bottom)
            .accessibilityLabel(String(localized: "onboarding.progress \(step + 1) \(steps.count)"))
        }
        .onAppear { appState.refreshExtensionStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { appState.refreshExtensionStatus() }
        }
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                stepRow(1, String(localized: "onboarding.howto.1"))
                stepRow(2, String(localized: "onboarding.howto.2"))
                stepRow(3, String(localized: "onboarding.howto.3"))
            }

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label(String(localized: "onboarding.openSettings"), systemImage: "gear")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            ExtensionStatusBanner()

            Toggle(String(localized: "onboarding.confirmEnabled"), isOn: Binding(
                get: { appState.extensionEnabled },
                set: { appState.markExtensionEnabled($0) }
            ))
            .font(.callout)
        }
        .padding()
        .background(MGTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private func stepRow(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number).")
                .font(.callout.monospacedDigit().bold())
                .foregroundStyle(Color.accentColor)
            Text(text)
                .font(.callout)
        }
    }

    private var steps: [(icon: String, title: String, subtitle: String)] {
        [
            ("shield.lefthalf.filled", String(localized: "onboarding.step1.title"), String(localized: "onboarding.step1.subtitle")),
            ("message.badge.fill", String(localized: "onboarding.step2.title"), String(localized: "onboarding.step2.subtitle")),
            ("gearshape.2.fill", String(localized: "onboarding.step3.title"), String(localized: "onboarding.step3.subtitle")),
        ]
    }
}

/// Live status of the Message Filter extension based on the App Group heartbeat,
/// with a manual re-check. Shared by onboarding, dashboard and settings.
struct ExtensionStatusBanner: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(String(localized: "extension.recheck")) {
                appState.refreshExtensionStatus()
            }
            .font(.caption.bold())
            .buttonStyle(.borderless)
        }
        .padding(10)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        if appState.extensionVerifiedActive { return "checkmark.shield.fill" }
        return appState.extensionEnabled ? "clock.badge.questionmark" : "exclamationmark.shield.fill"
    }

    private var color: Color {
        if appState.extensionVerifiedActive { return .green }
        return .orange
    }

    private var title: String {
        if appState.extensionVerifiedActive { return String(localized: "extension.status.verified") }
        if appState.extensionEnabled { return String(localized: "extension.status.pending") }
        return String(localized: "extension.status.unknown")
    }

    private var detail: String {
        if let last = appState.messageFilterLastActivity {
            return String(localized: "extension.status.lastActivity") + " " + last.formatted(date: .abbreviated, time: .shortened)
        }
        return String(localized: "extension.status.hint")
    }
}
