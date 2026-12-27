import SwiftUI

/// Builds a control for every parameter a style declares.
struct StyleParameterFields: View {
    var parameters: [StyleParameter]
    /// The values stored for the style. Nil when none differs from its default.
    @Binding var stored: [String: StyleParameterValue]?

    var body: some View {
        ForEach(parameters) { parameter in
            switch parameter.kind {
            case .slider(let range, let usual):
                SettingsSlider(title: Text(parameter.title), value: number(parameter), range: range, usual: usual)
            case .toggle:
                Toggle(isOn: flag(parameter)) { Text(parameter.title) }
            case .color:
                ColorPicker(selection: color(parameter).color, supportsOpacity: false) { Text(parameter.title) }
            }
        }
    }

    private func value(_ parameter: StyleParameter) -> Binding<StyleParameterValue> {
        Binding(
            get: { parameter.resolve(stored?[parameter.id.rawValue]) },
            set: { value in
                var values = stored ?? [:]
                // Defaults are not stored, so a theme still matches after a control returns to its default.
                values[parameter.id.rawValue] = value == parameter.defaultValue ? nil : value
                stored = values.isEmpty ? nil : values
            })
    }

    private func number(_ parameter: StyleParameter) -> Binding<Double> {
        let value = value(parameter)
        return Binding(
            get: { if case .number(let number) = value.wrappedValue { number } else { 0 } },
            set: { value.wrappedValue = .number($0) })
    }

    private func flag(_ parameter: StyleParameter) -> Binding<Bool> {
        let value = value(parameter)
        return Binding(
            get: { if case .flag(let flag) = value.wrappedValue { flag } else { false } },
            set: { value.wrappedValue = .flag($0) })
    }

    private func color(_ parameter: StyleParameter) -> Binding<OrnamentColor> {
        let value = value(parameter)
        return Binding(
            get: { if case .color(let color) = value.wrappedValue { color } else { OrnamentColor(hex: 0xFFFFFF) } },
            set: { value.wrappedValue = .color($0) })
    }
}

extension StyleParameter {
    /// Sliders belong to the fine-tuning. Switches and colors are shown with the rest of the look.
    var isSlider: Bool {
        if case .slider = kind { true } else { false }
    }
}
