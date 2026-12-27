import SwiftUI

/// The settings screen of one surface: a preview that stays in place, themes and the details of the look.
struct SurfaceSettingsView: View {
    private static let previewHeight: CGFloat = 150

    @Environment(GlowzyStore.self) private var store
    var surface: any SurfaceProvider

    private var descriptor: SurfaceDescriptor { surface.descriptor }

    private var placement: Binding<Placement> {
        Binding(
            get: { store.placement(for: descriptor.id) }, set: { store.setPlacement($0) })
    }

    var body: some View {
        VStack(spacing: 0) {
            preview
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 4)
            Form {
                if let notice = store.notice(for: placement.wrappedValue) { noticeSection(notice) }
                themeSection
                DecorationSettingsFields(decoration: placement.decoration, behavior: descriptor.behavior)
                if descriptor.supportsApplicationFilter { WindowApplicationSettings() }
                FineTuningSection(decoration: placement.decoration, behavior: descriptor.behavior)
            }
            .formStyle(.grouped)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Toggle(isOn: placement.isEnabled) { Text(descriptor.enableTitle) }
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
                    .padding(.trailing, 6)
                    .disabled(!store.canEnable(descriptor.id))
                    .help(Text(descriptor.enableTitle))
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var preview: some View {
        DecorationPreview(
            decoration: placement.wrappedValue.decoration, styles: store.styles, surface: surface,
            targets: store.targets.snapshot.targets[descriptor.id] ?? [], paused: store.settings.isPaused
        )
        .background { DecorationBackdrop() }
        .frame(height: Self.previewHeight)
        .clipShape(.rect(cornerRadius: 16))
        .opacity(placement.wrappedValue.isEnabled ? 1 : 0.55)
        .accessibilityLabel(
            placement.wrappedValue.decoration.ornamentStyle == .off
                ? Text("Decoration preview")
                : Text("Decoration preview. Move the pointer across the ornaments to push them."))
    }

    private var themeSection: some View {
        Section {
            ThemeGallery(
                selection: store.styles.theme(matching: placement.wrappedValue.decoration)?.id, columns: 4
            ) { theme in
                var updated = placement.wrappedValue
                theme.apply(to: &updated.decoration)
                placement.wrappedValue = updated
            }
            .padding(.vertical, 6)
        } header: {
            HStack {
                Text("Theme")
                Spacer()
                Button("Apply Everywhere") { store.applyEverywhere(placement.wrappedValue.decoration) }
                    .controlSize(.small)
                    .help("Use this look for the menu bar, the Dock and windows")
            }
        }
    }

    private func noticeSection(_ notice: String) -> some View {
        Section {
            LabeledContent {
                if store.settings.isHidden {
                    Button("Show Decorations") { store.toggleHidden() }
                } else if store.needsAccessibility(descriptor.id) {
                    Button("Allow Accessibility Access…") { store.targets.requestAccessibility() }
                }
            } label: {
                Label(notice, systemImage: "info.circle")
            }
        }
    }
}
