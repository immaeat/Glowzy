import SwiftUI

/// A calm sky behind previews. Lights and both dark and pale strands stay visible on it.
struct DecorationBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    private var colors: [Color] {
        colorScheme == .dark
            ? [Color(red: 0.17, green: 0.20, blue: 0.38), Color(red: 0.32, green: 0.22, blue: 0.42)]
            : [Color(red: 0.55, green: 0.68, blue: 0.87), Color(red: 0.78, green: 0.70, blue: 0.86)]
    }

    var body: some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
