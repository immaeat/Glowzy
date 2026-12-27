import Foundation

nonisolated enum StyleParameterTag {}
typealias StyleParameterID = StyleID<StyleParameterTag>

/// A stored value of a style parameter. In the settings file it is a number, a boolean or an RGB object.
nonisolated enum StyleParameterValue: Codable, Hashable {
    case number(Double)
    case flag(Bool)
    case color(OrnamentColor)

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else {
            self = .color(try value.decode(OrnamentColor.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let number): try container.encode(number)
        case .flag(let flag): try container.encode(flag)
        case .color(let color): try container.encode(color)
        }
    }
}

/// A setting that a style offers in the settings window. The window builds the control from this description.
///
/// Declare parameters as static constants of the style, list them in `parameters` and read them in `applying(_:)`.
struct StyleParameter: Identifiable {
    enum Kind {
        case slider(range: ClosedRange<Double>, defaultValue: Double)
        case toggle(defaultValue: Bool)
        case color(defaultValue: OrnamentColor)
    }

    let id: StyleParameterID
    let title: LocalizedStringResource
    let kind: Kind

    static func slider(
        _ id: String, title: LocalizedStringResource, range: ClosedRange<Double>, defaultValue: Double
    ) -> Self {
        precondition(range.contains(defaultValue), "The default of '\(id)' is outside its range.")
        return Self(
            id: StyleParameterID(rawValue: id), title: title, kind: .slider(range: range, defaultValue: defaultValue))
    }

    static func toggle(_ id: String, title: LocalizedStringResource, defaultValue: Bool) -> Self {
        Self(id: StyleParameterID(rawValue: id), title: title, kind: .toggle(defaultValue: defaultValue))
    }

    static func color(_ id: String, title: LocalizedStringResource, defaultValue: OrnamentColor) -> Self {
        Self(id: StyleParameterID(rawValue: id), title: title, kind: .color(defaultValue: defaultValue))
    }

    var defaultValue: StyleParameterValue {
        switch kind {
        case .slider(_, let value): .number(value)
        case .toggle(let value): .flag(value)
        case .color(let value): .color(value)
        }
    }

    /// Returns a value of the right kind and range. A missing or mismatched value becomes the default.
    func resolve(_ stored: StyleParameterValue?) -> StyleParameterValue {
        switch (kind, stored) {
        case (.slider(let range, let fallback), .number(let number)?):
            .number(number.clamped(to: range, fallback: fallback))
        case (.toggle, .flag?):
            stored ?? defaultValue
        case (.color, .color(let color)?):
            .color(color.sanitized())
        default:
            defaultValue
        }
    }
}

/// The parameter values a decoration stores for one style, keyed by parameter identifier.
struct StyleParameterValues {
    var stored: [String: StyleParameterValue] = [:]

    func number(_ parameter: StyleParameter) -> Double {
        if case .number(let value) = parameter.resolve(stored[parameter.id.rawValue]) { return value }
        return 0
    }

    func flag(_ parameter: StyleParameter) -> Bool {
        if case .flag(let value) = parameter.resolve(stored[parameter.id.rawValue]) { return value }
        return false
    }

    func color(_ parameter: StyleParameter) -> OrnamentColor {
        if case .color(let value) = parameter.resolve(stored[parameter.id.rawValue]) { return value }
        return OrnamentColor(hex: 0xFFFFFF)
    }
}
