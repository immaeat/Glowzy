import SwiftUI

/// A still picture of a decoration on the preview sky.
struct DecorationThumbnail: View {
    private static let renderDelay: Duration = .milliseconds(80)

    @Environment(GlowzyStore.self) private var store
    @State private var rendered: CGImage?
    var decoration: Decoration
    var size: CGSize

    var body: some View {
        DecorationBackdrop()
            .overlay {
                if let image = store.thumbnails.cachedImage(of: decoration, size: size) ?? rendered {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }
            }
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .clipped()
            .task(id: decoration) {
                // Dragging a color changes the picture many times a second. Only the last change is drawn.
                if rendered != nil { try? await Task.sleep(for: Self.renderDelay) }
                guard !Task.isCancelled else { return }
                rendered = store.thumbnails.image(of: decoration, size: size)
            }
    }
}

/// The themes as pictures. Used by the settings and the welcome screen.
struct ThemeGallery: View {
    private static let pictureSize = CGSize(width: 132, height: 66)

    @Environment(GlowzyStore.self) private var store
    var selection: ThemeID?
    var columns: Int
    var onSelect: (DecorationTheme) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(store.styles.themes, id: \.id) { theme in
                let isSelected = selection == theme.id
                Button {
                    onSelect(theme)
                } label: {
                    VStack(spacing: 5) {
                        DecorationThumbnail(decoration: Self.sample(of: theme), size: Self.pictureSize)
                            .selectableTile(isSelected: isSelected, cornerRadius: 10)
                        Text(theme.title)
                            .font(.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(height: 15)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(Text(theme.title))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private static func sample(of theme: DecorationTheme) -> Decoration {
        var decoration = Decoration()
        theme.apply(to: &decoration)
        decoration.ornamentSpacing = 28
        decoration.sagAmount = 1.7
        return decoration
    }
}

/// One choice of a `TilePicker`.
struct TileOption<ID: Hashable>: Identifiable {
    var id: ID
    var title: LocalizedStringResource
    /// The look the tile shows. Nil shows a crossed circle.
    var decoration: Decoration?
}

/// Picks a style by its picture. The name is shown on hover and read by VoiceOver.
struct TilePicker<ID: Hashable>: View {
    /// As many as fit next to the title in the narrowest settings window. More styles continue on the next row.
    private let tilesPerRow = 5
    private let tileSize = CGSize(width: 72, height: 40)
    /// Larger than the tile, so that the look is drawn smaller and has room around it.
    private let pictureSize = CGSize(width: 99, height: 55)

    var title: LocalizedStringKey
    var options: [TileOption<ID>]
    @Binding var selection: ID

    var body: some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 10) {
                ForEach(Array(stride(from: 0, to: options.count, by: tilesPerRow)), id: \.self) { start in
                    HStack(spacing: 8) {
                        ForEach(options[start..<min(start + tilesPerRow, options.count)]) { tile($0) }
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let selected = options.first(where: { $0.id == selection }) {
                    Text(selected.title).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func tile(_ option: TileOption<ID>) -> some View {
        Button {
            selection = option.id
        } label: {
            picture(of: option)
                .frame(width: tileSize.width, height: tileSize.height)
                .selectableTile(isSelected: option.id == selection, cornerRadius: 8)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(Text(option.title))
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(option.id == selection ? .isSelected : [])
    }

    @ViewBuilder
    private func picture(of option: TileOption<ID>) -> some View {
        if let decoration = option.decoration {
            DecorationThumbnail(decoration: decoration, size: pictureSize)
        } else {
            Image(systemName: "circle.slash")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
    }
}

extension View {
    /// Rounds a picture and outlines it with the accent color while it is selected.
    fileprivate func selectableTile(isSelected: Bool, cornerRadius: CGFloat) -> some View {
        clipShape(.rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: cornerRadius + 3)
                        .stroke(Color.accentColor, lineWidth: 2.5)
                        .padding(-3)
                }
            }
    }
}
