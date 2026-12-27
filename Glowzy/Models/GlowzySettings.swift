import Foundation

/// The decoration chosen for one kind of surface.
nonisolated struct Placement: Codable, Equatable, Identifiable {
    var id = UUID()
    var surface: SurfaceID
    var decoration = Decoration()
    var isEnabled = true

    func sanitized() -> Self {
        var result = self
        result.decoration = decoration.sanitized()
        return result
    }
}

extension Placement {
    private nonisolated enum CodingKeys: String, CodingKey {
        case id, anchor, decoration, isEnabled
    }

    /// The surface is stored nested, so the file has room for more ways to choose a target.
    private nonisolated struct Anchor: Codable {
        var kind: SurfaceID
    }

    nonisolated init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id),
            surface: try values.decode(Anchor.self, forKey: .anchor).kind,
            decoration: try values.decode(Decoration.self, forKey: .decoration),
            isEnabled: try values.decode(Bool.self, forKey: .isEnabled))
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(Anchor(kind: surface), forKey: .anchor)
        try values.encode(decoration, forKey: .decoration)
        try values.encode(isEnabled, forKey: .isEnabled)
    }
}

/// The versioned settings document. It holds one placement per surface and a custom palette they all share.
nonisolated struct GlowzySettings: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var placements: [Placement]
    var isHidden: Bool
    var isPaused: Bool
    var customPaletteColors: [OrnamentColor]
    var limitsWindowApplications: Bool
    /// Names of the chosen applications by bundle identifier.
    var selectedWindowApplications: [String: String]

    init(
        version: Int = Self.currentVersion, placements: [Placement] = [], isHidden: Bool = false,
        isPaused: Bool = false, customPaletteColors: [OrnamentColor] = Decoration.defaultCustomColors,
        limitsWindowApplications: Bool = false, selectedWindowApplications: [String: String] = [:]
    ) {
        self.version = version
        self.placements = placements
        self.isHidden = isHidden
        self.isPaused = isPaused
        self.customPaletteColors = customPaletteColors
        self.limitsWindowApplications = limitsWindowApplications
        self.selectedWindowApplications = selectedWindowApplications
        synchronizeCustomPalette()
    }

    private enum CodingKeys: String, CodingKey {
        case version, placements, isHidden, isPaused, customPaletteColors
        case limitsWindowApplications, selectedWindowApplications
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: try values.decode(Int.self, forKey: .version),
            placements: try values.decode([Placement].self, forKey: .placements),
            isHidden: try values.decode(Bool.self, forKey: .isHidden),
            isPaused: try values.decode(Bool.self, forKey: .isPaused),
            customPaletteColors: try values.decodeIfPresent([OrnamentColor].self, forKey: .customPaletteColors)
                ?? Decoration.defaultCustomColors,
            limitsWindowApplications: try values.decodeIfPresent(Bool.self, forKey: .limitsWindowApplications) ?? false,
            selectedWindowApplications: try values.decodeIfPresent(
                [String: String].self, forKey: .selectedWindowApplications) ?? [:])
    }

    /// The applications whose windows may be decorated. Nil allows all of them.
    var windowApplicationIDs: Set<String>? {
        limitsWindowApplications ? Set(selectedWindowApplications.keys) : nil
    }

    /// Bounds every value and keeps the first placement of each surface.
    func sanitized() -> Self {
        var result = self
        var surfaces = Set<SurfaceID>()
        var identifiers = Set<UUID>()
        result.placements = placements.filter {
            surfaces.insert($0.surface).inserted && identifiers.insert($0.id).inserted
        }.map { $0.sanitized() }
        result.synchronizeCustomPalette()
        return result
    }

    mutating func synchronizeCustomPalette() {
        customPaletteColors = Decoration.sanitizedCustomColors(customPaletteColors)
        for index in placements.indices {
            placements[index].decoration.customColors = customPaletteColors
        }
    }
}
