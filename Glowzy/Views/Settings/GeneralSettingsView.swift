import SwiftUI

struct GeneralSettingsView: View {
    @Environment(GlowzyStore.self) private var store

    var body: some View {
        Form {
            Section {
                Toggle(
                    "Show decorations",
                    isOn: Binding(
                        get: { !store.settings.isHidden },
                        set: { _ in
                            store.toggleHidden()
                        }))
                Toggle(
                    "Animate lights",
                    isOn: Binding(
                        get: { !store.settings.isPaused },
                        set: { _ in
                            store.togglePaused()
                        }))
                Toggle(
                    "Open at login",
                    isOn: Binding(
                        get: { store.launchAtLogin },
                        set: {
                            store.setLaunchAtLogin($0)
                        }))
                if store.loginNeedsApproval {
                    Button("Allow Opening in macOS Settings") { store.openLoginSettings() }
                }
            }
            Section {
                LabeledContent {
                    Button("Open Accessibility Settings…") { store.targets.requestAccessibility() }
                } label: {
                    Label(
                        store.targets.accessibilityGranted ? "Access granted" : "Windows and the Dock need permission",
                        systemImage: store.targets.accessibilityGranted ? "checkmark.shield" : "hand.raised")
                }
            } header: {
                Text("Accessibility")
            } footer: {
                Text("The menu bar can be decorated without permission. Screen recording is never needed.")
                    .foregroundStyle(.secondary)
            }
            Section {
            } footer: {
                Text("Decorations hide in full-screen apps. Closing this window keeps Glowzy in the menu bar.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
