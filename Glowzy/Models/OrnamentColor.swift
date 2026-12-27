/// An sRGB color as it is stored in the settings file.
nonisolated struct OrnamentColor: Codable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(hex: UInt32) {
        let channelMask: UInt32 = 0xFF
        let channelMaximum = Double(channelMask)
        red = Double((hex >> 16) & channelMask) / channelMaximum
        green = Double((hex >> 8) & channelMask) / channelMaximum
        blue = Double(hex & channelMask) / channelMaximum
    }

    func sanitized() -> Self {
        Self(
            red: red.clamped(to: 0...1, fallback: 1),
            green: green.clamped(to: 0...1, fallback: 1),
            blue: blue.clamped(to: 0...1, fallback: 1))
    }
}

extension Double {
    nonisolated func clamped(to range: ClosedRange<Double>, fallback: Double) -> Double {
        isFinite ? min(range.upperBound, max(range.lowerBound, self)) : fallback
    }
}
