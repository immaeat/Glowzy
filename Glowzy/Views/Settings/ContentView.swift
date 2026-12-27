import SwiftUI

struct ContentView: View {
    @Environment(GlowzyStore.self) private var store
    @State private var selectedSection: SettingsSection?
    @State private var showsWelcome = false

    private enum SettingsSection: Hashable {
        case general
        case surface(SurfaceID)
    }

    private func title(of section: SettingsSection?) -> Text {
        switch section {
        case .general, nil: Text("General")
        case .surface(let id): Text(store.targets.provider(for: id)?.descriptor.title ?? "Glowzy")
        }
    }

    /// The first surface until the user picks something else.
    private var currentSection: SettingsSection? {
        selectedSection ?? store.targets.providers.first.map { .surface($0.descriptor.id) }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { currentSection }, set: { selectedSection = $0 })) {
                ForEach(store.targets.providers.map(\.descriptor), id: \.id) { surface in
                    Label {
                        Text(surface.title)
                    } icon: {
                        Image(systemName: surface.symbol)
                    }
                    .badge(store.placement(for: surface.id).isEnabled ? Text("On") : nil)
                    .tag(SettingsSection.surface(surface.id))
                }
                Section {
                    Label("General", systemImage: "gearshape")
                        .tag(SettingsSection.general)
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("Glowzy")
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            settingsContent
                .id(currentSection)
                .frame(minWidth: 560, minHeight: 520)
                .navigationTitle(title(of: currentSection))
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, minHeight: 520)
        .onAppear { showsWelcome = store.settings.placements.isEmpty }
        .sheet(isPresented: $showsWelcome) { WelcomeView() }
        .alert(
            "The action could not be completed",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: {
                    if !$0 { store.errorMessage = nil }
                })
        ) {
            Button("OK") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var settingsContent: some View {
        switch currentSection {
        case .general, nil:
            GeneralSettingsView()
        case .surface(let id):
            if let surface = store.targets.provider(for: id) {
                SurfaceSettingsView(surface: surface)
            }
        }
    }
}
