import SwiftUI

/// The menu under the menu bar icon: only what is switched every day. The look and permissions are in the settings.
struct GlowzyMenu: View {
    @Environment(GlowzyStore.self) private var store

    /// The surfaces that can be switched right now. The others wait for permission in the settings.
    private var surfaces: [SurfaceDescriptor] {
        store.targets.providers.map(\.descriptor).filter { !store.needsAccessibility($0.id) }
    }

    var body: some View {
        Toggle(
            "Show decorations",
            isOn: Binding(get: { !store.settings.isHidden }, set: { _ in store.toggleHidden() }))
        Toggle(
            "Animate lights",
            isOn: Binding(get: { !store.settings.isPaused }, set: { _ in store.togglePaused() })
        )
        .disabled(store.settings.isHidden)
        Divider()
        ForEach(surfaces, id: \.id) { surface in
            Toggle(isOn: isEnabled(surface.id)) { Text(surface.title) }
        }
        .disabled(store.settings.isHidden)
        Divider()
        OpenSettingsButton("Settings…").keyboardShortcut(",")
        Divider()
        Button("About") {
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel()
        }
        Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private func isEnabled(_ surface: SurfaceID) -> Binding<Bool> {
        Binding(
            get: { store.placement(for: surface).isEnabled },
            set: {
                var placement = store.placement(for: surface)
                placement.isEnabled = $0
                store.setPlacement(placement)
            })
    }
}
