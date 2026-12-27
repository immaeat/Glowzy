import SwiftUI
import UniformTypeIdentifiers

/// Chooses the applications whose windows get a decoration.
struct WindowApplicationSettings: View {
    @Environment(GlowzyStore.self) private var store
    @State private var isChoosingApplication = false

    var body: some View {
        Section("Apps") {
            Picker(
                "Show the garland in",
                selection: Binding(
                    get: { store.settings.limitsWindowApplications },
                    set: { store.setLimitsWindowApplications($0) })
            ) {
                Text("All apps").tag(false)
                Text("Selected apps only").tag(true)
            }
            if store.settings.limitsWindowApplications {
                let selected = store.settings.selectedWindowApplications
                let available = store.targets.runningApplications.filter { selected[$0.key] == nil }
                ForEach(sortedIDs(in: selected), id: \.self) { bundleID in
                    let name = selected[bundleID] ?? bundleID
                    LabeledContent {
                        Button {
                            store.removeWindowApplication(bundleID: bundleID)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(name) from the list")
                    } label: {
                        Text(name)
                    }
                }
                Menu("Add App") {
                    ForEach(sortedIDs(in: available), id: \.self) { bundleID in
                        let name = available[bundleID] ?? bundleID
                        Button(name) { store.addWindowApplication(bundleID: bundleID, name: name) }
                    }
                    if !available.isEmpty { Divider() }
                    Button("Choose an .app File…") { isChoosingApplication = true }
                }
                .fileImporter(isPresented: $isChoosingApplication, allowedContentTypes: [.applicationBundle]) {
                    store.addWindowApplication(from: $0)
                }
            }
        }
    }

    private func sortedIDs(in applications: [String: String]) -> [String] {
        applications.keys.sorted { first, second in
            let comparison = (applications[first] ?? first).localizedStandardCompare(applications[second] ?? second)
            return comparison == .orderedSame ? first < second : comparison == .orderedAscending
        }
    }
}
