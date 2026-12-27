import Foundation

/// Reads and atomically replaces the settings JSON file in Application Support.
nonisolated struct SettingsStorage {
    static let defaultURL = URL.applicationSupportDirectory.appending(path: "Glowzy/settings.json")

    var url = Self.defaultURL

    /// Returns the defaults when there is no file yet.
    func load() throws -> GlowzySettings {
        guard FileManager.default.fileExists(atPath: url.path) else { return GlowzySettings() }
        let settings = try JSONDecoder().decode(GlowzySettings.self, from: Data(contentsOf: url))
        guard settings.version == GlowzySettings.currentVersion else { throw StorageError.unsupportedVersion }
        return settings.sanitized()
    }

    func save(_ settings: GlowzySettings) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: url, options: .atomic)
    }

    /// Renames a file that could not be read, so saving never destroys it.
    func setAsideUnreadableFile() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let name = url.deletingPathExtension().lastPathComponent
        let backup = url.deletingLastPathComponent().appending(path: "\(name)-unreadable-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: url, to: backup)
    }

    enum StorageError: LocalizedError {
        case unsupportedVersion

        var errorDescription: String? {
            String(localized: "The settings were made by a newer version of Glowzy. Update the app.")
        }
    }
}
