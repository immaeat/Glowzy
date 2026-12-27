import SwiftUI

/// A switch for one surface with its symbol and name.
struct SurfaceSwitch: View {
    var descriptor: SurfaceDescriptor
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                Text(descriptor.title).frame(maxWidth: .infinity, alignment: .leading)
            } icon: {
                Image(systemName: descriptor.symbol).frame(width: 22)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}
