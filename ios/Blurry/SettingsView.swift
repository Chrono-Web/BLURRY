import SwiftUI

/// The remembered choices, the introduction, privacy, and who made Blurry.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    Picker(L.search, selection: $store.level) {
                        ForEach(Store.levelKeys, id: \.self) { Text(L.levelLabel($0)).tag($0) }
                    }
                    Picker(L.cover, selection: $store.mode) {
                        Text(L.modeSolid).tag("solid")
                        Text(L.modePixel).tag("pixel")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L.margin)
                        MarginSlider(padding: $store.padding)
                    }
                    Button(L.restoreDefaults) {
                        store.level = "high"
                        store.mode = "solid"
                        store.padding = 0.25
                    }
                } header: {
                    Text(L.defaults)
                } footer: {
                    Text(L.settingsEffect)
                }

                Section {
                    Label(L.offline, systemImage: "lock")
                } header: {
                    Text(L.privacyTitle)
                } footer: {
                    Text(L.settingsPrivacy)
                }

                Section {
                    NavigationLink(L.aboutPage) { AboutView() }
                    Button(L.restartGuide) {
                        dismiss()
                        store.restartOnboarding()
                    }
                    Link(L.updates, destination: releasesURL)
                    LabeledContent(L.version, value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                } header: {
                    Text(L.aboutTitle)
                } footer: {
                    Text(L.updatesDescription)
                }
            }
            .navigationTitle(L.settingsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L.close) { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// How far the cover goes beyond the face: the same range everywhere.
struct MarginSlider: View {
    @Binding var padding: Double

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $padding, in: 0...0.6, step: 0.05)
                .accessibilityLabel(L.margin)
            Text(padding, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
    }
}
