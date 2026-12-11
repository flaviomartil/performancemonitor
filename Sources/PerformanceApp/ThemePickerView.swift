import SwiftUI
import PerformanceAppCore

/// The theme chooser in Settings: one chip per theme, each drawn in its own colours.
struct ThemePicker: View {
    @ObservedObject var settings: SettingsStore
    @Environment(\.colorScheme) private var colorScheme

    private let columns = [GridItem(.adaptive(minimum: 124), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(ThemeCatalog.all) { theme in
                ThemeChip(theme: theme,
                          isDark: colorScheme == .dark,
                          selected: settings.appTheme == theme.id) {
                    settings.appTheme = theme.id
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ThemeChip: View {
    let theme: ThemeDefinition
    let isDark: Bool
    let selected: Bool
    let action: () -> Void

    // The chip shows the theme as it would look, so it uses the theme's own
    // palette rather than the app's current tokens.
    private var palette: ThemePalette { theme.palette(isDark: isDark) }
    private func swatch(_ hex: UInt32) -> Color { Color(hex: hex) }

    private var title: String {
        theme.id == ThemeCatalog.defaultID ? String(localized: "Default") : theme.name
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(swatch(palette.inkPrimary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    // By position, not by colour: two swatches can share a colour.
                    let colors = [palette.cpu, palette.memory, palette.networkDown, palette.networkUp, palette.temperature]
                    ForEach(colors.indices, id: \.self) { i in
                        Circle().fill(swatch(colors[i])).frame(width: 9, height: 9)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(swatch(palette.card), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? swatch(palette.cpu) : swatch(palette.inkPrimary).opacity(0.15),
                                  lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
