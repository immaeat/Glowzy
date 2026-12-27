import SwiftUI

/// What the two ends of a slider mean.
struct SliderScale {
    var minimum: Text
    var maximum: Text

    init(_ minimum: LocalizedStringKey, _ maximum: LocalizedStringKey) {
        self.minimum = Text(minimum)
        self.maximum = Text(maximum)
    }

    static let amount = Self("Less", "More")
    static let size = Self("Small", "Large")
    static let stiffness = Self("Soft", "Stiff")
}

/// A slider with named ends and a mark at the usual value. It records one undo step for the whole drag.
struct SettingsSlider: View {
    @Environment(GlowzyStore.self) private var store
    var title: Text
    @Binding var value: Double
    var range: ClosedRange<Double>
    var usual: Double
    var scale: SliderScale

    init(
        _ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, usual: Double,
        scale: SliderScale = .amount
    ) {
        self.init(title: Text(title), value: value, range: range, usual: usual, scale: scale)
    }

    init(
        title: Text, value: Binding<Double>, range: ClosedRange<Double>, usual: Double, scale: SliderScale = .amount
    ) {
        self.title = title
        _value = value
        self.range = range
        self.usual = usual
        self.scale = scale
    }

    var body: some View {
        LabeledContent {
            Slider(value: $value, in: range) {
                title
            } minimumValueLabel: {
                scale.minimum.font(.caption).foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .trailing)
            } maximumValueLabel: {
                scale.maximum.font(.caption).foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
            } ticks: {
                SliderTick(usual)
            } onEditingChanged: {
                if $0 { store.beginGesture() } else { store.endGesture() }
            }
            .labelsHidden()
            .frame(width: 300)
        } label: {
            title
        }
    }
}

extension Binding where Value == OrnamentColor {
    /// The color as SwiftUI shows it in a color well, stored back in sRGB.
    var color: Binding<Color> {
        Binding<Color>(
            get: { Color(nsColor: wrappedValue.nsColor) },
            set: { color in
                guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                wrappedValue = OrnamentColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
            })
    }
}
