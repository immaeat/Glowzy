import AppKit
import SwiftUI

@main
struct GlowzyApp: App {
    @NSApplicationDelegateAdaptor(GlowzyAppDelegate.self) private var delegate
    private var store: GlowzyStore { delegate.store }

    var body: some Scene {
        Window("Glowzy", id: SettingsWindow.id) {
            ContentView().environment(store)
        }
        .defaultSize(width: 820, height: 760)
        .windowResizability(.contentMinSize)
        // Once something is decorated, Glowzy starts quietly in the menu bar, also at login.
        .defaultLaunchBehavior(store.isDecorating ? .suppressed : .presented)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appSettings) {
                OpenSettingsButton("Settings…").keyboardShortcut(",")
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { store.undo() }.keyboardShortcut("z").disabled(!store.canUndo)
                Button("Redo") { store.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!store.canRedo)
            }
        }
        MenuBarExtra {
            GlowzyMenu().environment(store)
        } label: {
            MenuBarLabel { delegate.openSettings = $0 }
        }
    }
}

private enum SettingsWindow {
    static let id = "main"
}

/// The menu bar icon is the only view that always exists, so it hands SwiftUI's window action to the delegate.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow
    let onReady: (@escaping () -> Void) -> Void

    var body: some View {
        Image("MenuBarGarland")
            .accessibilityLabel("Glowzy")
            .onAppear { onReady { openWindow(id: SettingsWindow.id) } }
    }
}

struct OpenSettingsButton: View {
    @Environment(\.openWindow) private var openWindow
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Button(title) {
            openWindow(id: SettingsWindow.id)
            NSApp.activate()
        }
    }
}

final class GlowzyAppDelegate: NSObject, NSApplicationDelegate {
    private static let isHostingTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    let store = GlowzyStore()
    var openSettings: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !Self.isHostingTests { store.start() }
    }
    func applicationDidBecomeActive(_ notification: Notification) { store.refreshLoginItem() }
    /// Opening the app again shows the settings, even when the menu bar icon is hidden or out of reach.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings?()
        sender.activate()
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { store.stop() }
}
