import DesignSystem
import SharedModels
import SwiftUI

struct SamplesView: View {
    @Environment(AppState.self) private var appState
    @State private var sampleText = ""
    @State private var selectedLabel: MessageCategory = .spam
    @State private var submitted = false

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "samples.feed")) {
                    TextField(String(localized: "samples.paste"), text: $sampleText, axis: .vertical)
                        .onChange(of: sampleText) { _, _ in submitted = false }
                        .lineLimit(3 ... 6)
                    Picker(String(localized: "samples.label"), selection: $selectedLabel) {
                        ForEach(MessageCategory.allCases, id: \.self) { cat in
                            Text(String(localized: String.LocalizationValue(cat.displayKey))).tag(cat)
                        }
                    }
                    MGPrimaryButton(String(localized: "samples.submit")) {
                        let text = sampleText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        Task {
                            await appState.submitSample(text: text, label: selectedLabel)
                            sampleText = ""
                            submitted = true
                        }
                    }
                    if submitted {
                        Label(String(localized: "samples.submitted"), systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                Section(String(localized: "samples.history")) {
                    if appState.samples.isEmpty {
                        Text(String(localized: "samples.empty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(appState.samples) { sample in
                        VStack(alignment: .leading) {
                            Text(sample.text).lineLimit(2)
                            Text(String(localized: String.LocalizationValue(sample.label.displayKey)))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "tab.samples"))
        }
    }
}
