import SwiftUI

/// Shown until something is set up: pick a look and the places to decorate.
struct WelcomeView: View {
    @Environment(GlowzyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var theme = ThemeID.classicGarland
    @State private var surfaces: Set<SurfaceID> = [.menuBar]

    private var needsAccessibility: Bool { surfaces.contains { store.needsAccessibility($0) } }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Welcome to Glowzy").font(.title.bold())
                Text("Pick a look and choose what to decorate. You can change everything later.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            themes
            GroupBox {
                VStack(spacing: 10) {
                    ForEach(store.targets.providers.map(\.descriptor), id: \.id) { descriptor in
                        SurfaceSwitch(
                            descriptor: descriptor,
                            isOn: Binding(
                                get: { surfaces.contains(descriptor.id) },
                                set: {
                                    if $0 { surfaces.insert(descriptor.id) } else { surfaces.remove(descriptor.id) }
                                }))
                    }
                }
                .padding(8)
            }
            if needsAccessibility {
                Text("Windows and the Dock need Accessibility access. macOS will ask for it next.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Not Now", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Decorate") { finish() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(surfaces.isEmpty)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 580)
    }

    /// All themes at once while they fit on a small screen, and a scrolling list after that.
    @ViewBuilder
    private var themes: some View {
        let gallery = ThemeGallery(selection: theme, columns: 4) { theme = $0.id }
        if store.styles.themes.count <= 12 {
            gallery
        } else {
            ScrollView { gallery.padding(4) }.frame(height: 300)
        }
    }

    private func finish() {
        guard let theme = store.styles.themes.first(where: { $0.id == theme }) else { return }
        let asksForAccess = needsAccessibility
        store.setUp(theme: theme, surfaces: surfaces)
        dismiss()
        if asksForAccess { store.targets.requestAccessibility() }
    }
}
