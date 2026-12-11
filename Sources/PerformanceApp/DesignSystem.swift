import SwiftUI
import AppKit
import Charts
import PerformanceAppCore

// MARK: - Tokens

/// The theme the whole app is drawn in. Read by every `DS` colour at the moment
/// it is resolved, so changing it and redrawing is all a theme switch takes.
/// Only ever written on the main thread, by `SettingsStore`.
enum ActiveTheme {
    static var definition: ThemeDefinition = ThemeCatalog.theme(id: ThemeCatalog.defaultID)

    /// One `Color` per token, made once. Each is a dynamic colour that reads
    /// `definition` when it is resolved, so a theme change reaches every cached
    /// colour without clearing anything, and views that read a token again do
    /// not see a "new" colour on every redraw.
    static var tokens: [AnyHashable: Color] = [:]

    static func palette(for appearance: NSAppearance) -> ThemePalette {
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return definition.palette(isDark: isDark)
    }
}

/// The dashboard look in one place: layered surfaces, one accent per metric, and
/// a small set of radii and spacings. Colours come from the active theme and
/// resolve per appearance, so Light, Dark and every theme share these names.
enum DS {
    enum Surface {
        static var background: Color { themed(\.background) }
        static var card: Color       { themed(\.card) }
        static var raised: Color     { themed(\.raised) }
    }

    enum Ink {
        static var primary: Color   { themed(\.inkPrimary) }
        static var secondary: Color { themed(\.inkSecondary) }
        static var tertiary: Color  { themed(\.inkTertiary) }
    }

    /// The edge of every card and container.
    static var hairline: Color {
        if let c = ActiveTheme.tokens["hairline"] { return c }
        let c = Color(nsColor: NSColor(name: nil) { appearance in
            let p = ActiveTheme.palette(for: appearance)
            return NSColor(hex: p.hairline, alpha: p.hairlineAlpha)
        })
        ActiveTheme.tokens["hairline"] = c
        return c
    }

    /// One accent per metric.
    enum Accent {
        static var cpu: Color         { themed(\.cpu) }
        static var memory: Color      { themed(\.memory) }
        static var disk: Color        { themed(\.disk) }
        static var diskWrite: Color   { themed(\.diskWrite) }
        static var gpu: Color         { themed(\.gpu) }
        static var networkDown: Color { themed(\.networkDown) }
        static var networkUp: Color   { themed(\.networkUp) }
        static var temperature: Color { themed(\.temperature) }
        static var battery: Color     { themed(\.battery) }
        static var bluetooth: Color   { themed(\.bluetooth) }
    }

    /// Severity colours. Never the only signal: callers pair them with a word or an icon.
    enum Severity {
        static var good: Color     { themed(\.good) }
        static var caution: Color  { themed(\.caution) }
        static var elevated: Color { themed(\.elevated) }
        static var critical: Color { themed(\.critical) }
    }

    enum Radius {
        static let card: CGFloat = 16
        static let chip: CGFloat = 8
    }

    enum Space {
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
    }

    private static func themed(_ keyPath: KeyPath<ThemePalette, UInt32>) -> Color {
        if let c = ActiveTheme.tokens[keyPath] { return c }
        let c = Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: ActiveTheme.palette(for: appearance)[keyPath: keyPath])
        })
        ActiveTheme.tokens[keyPath] = c
        return c
    }
}

private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Theme switching

/// Re-identifies a window's content when the theme changes. SwiftUI skips
/// redrawing subviews whose inputs did not change, and a theme change alters
/// no input, so without this part of a window would keep the old colours until
/// something else redrew it.
struct ThemedRoot: ViewModifier {
    @ObservedObject var settings: SettingsStore

    func body(content: Content) -> some View {
        content
            // Text with no colour of its own, and controls, take the theme's too.
            .foregroundStyle(DS.Ink.primary)
            .tint(DS.Accent.cpu)
            .id(settings.appTheme)
    }
}

/// The window's colour scheme, kept in step with the Appearance setting and the
/// theme. A plain `.preferredColorScheme(settings.preferredColorScheme)` is read
/// once and goes stale when a dark-only theme is picked while the window is open.
struct ThemedColorScheme: ViewModifier {
    @ObservedObject var settings: SettingsStore

    func body(content: Content) -> some View {
        content.preferredColorScheme(settings.preferredColorScheme)
    }
}

extension View {
    /// Apply after the window's own background so that background is re-themed too.
    func themed(_ settings: SettingsStore) -> some View {
        modifier(ThemedRoot(settings: settings))
    }

    func appColorScheme(_ settings: SettingsStore) -> some View {
        modifier(ThemedColorScheme(settings: settings))
    }
}

// MARK: - Card

/// The container every metric lives in: a layered surface, a faint wash of the
/// accent in the corner, and a hairline gradient edge that brightens on hover.
struct DashCard<Content: View>: View {
    let accent: Color
    /// A fixed height keeps a row of cards uniform; nil lets the content decide.
    let height: CGFloat?
    /// Only cards that can be clicked react to the pointer; a hover glow on a
    /// static section would promise an action that is not there.
    let interactive: Bool
    let content: Content

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Padding and corners grow with the dashboard; 1 everywhere else.
    @Environment(\.dashScale) private var s

    init(accent: Color, height: CGFloat? = nil, interactive: Bool = true, @ViewBuilder content: () -> Content) {
        self.accent = accent
        self.height = height
        self.interactive = interactive
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.card * s, style: .continuous)
        content
            .padding(DS.Space.m * s)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .background {
                shape.fill(DS.Surface.card)
                    .overlay {
                        shape.fill(LinearGradient(
                            colors: [accent.opacity(hovering ? 0.16 : 0.09), .clear],
                            startPoint: .topLeading, endPoint: UnitPoint(x: 0.6, y: 0.6)))
                    }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(
                    colors: [accent.opacity(hovering ? 0.6 : 0.34), DS.hairline],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .contentShape(shape)
            .onHover { inside in
                guard interactive else { return }
                if reduceMotion { hovering = inside }
                else { withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
            }
    }
}

/// Press feedback for cards and buttons that are `Button`s.
struct DashPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

/// A quiet pill for footer actions: no chrome until the pointer is over it.
struct DashPillButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.medium))
            .foregroundStyle(hovering ? DS.Ink.primary : DS.Ink.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(DS.Surface.raised.opacity(hovering || configuration.isPressed ? 1 : 0)))
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

// MARK: - Icon chip and header

struct DashIconChip: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 24
    @Environment(\.dashScale) private var s

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.chip * s, style: .continuous)
                .fill(color.opacity(0.16))
            Image(systemName: systemName)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct DashSectionHeader: View {
    let icon: String
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            DashIconChip(systemName: icon, color: color, size: 26)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.Ink.primary)
                .lineLimit(1)
        }
    }
}

// MARK: - Hero value

/// The one big number on a card. Digits are tabular so the width does not
/// jitter, and a changing value rolls instead of snapping.
struct HeroValue: View {
    let text: String
    var unit: String? = nil
    let color: Color
    var size: CGFloat = 26

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String, unit: String? = nil, color: Color, size: CGFloat = 26) {
        self.text = text
        self.unit = unit
        self.color = color
        self.size = size
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(text)
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(DS.Ink.primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let unit {
                Text(unit)
                    .font(.system(size: max(size * 0.45, 10), weight: .medium, design: .rounded))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: text)
        // "45" and "%" are one reading, not two things to swipe through.
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Ring

/// A progress ring with a gradient arc and a soft glow at the leading end.
struct GlowRing: View {
    let value: Double   // 0–100
    let color: Color
    var lineWidth: CGFloat = 8
    var size: CGFloat = 60

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fraction: CGFloat { CGFloat(min(max(value / 100.0, 0), 1)) }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    AngularGradient(colors: [color.opacity(0.55), color],
                                    center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * Double(max(fraction, 0.01)))),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.45), radius: 3)
            Text(String(format: "%.0f%%", value))
                .font(.system(size: size * 0.22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(DS.Ink.primary)
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(String(format: "%.0f%%", value))
    }
}

/// Existing call sites keep their name.
typealias RingGaugeView = GlowRing

// MARK: - Sparkline

/// A history line with a gradient fill, a faint glow, and a dot on "now".
/// Decorative unless given an accessibility description, like `MetricChart`.
struct GlowSparkline: View {
    let values: [Double]
    let color: Color
    var fixedMax: Double? = nil
    var accessibilityDescription: String = ""
    var valueFormatter: (Double) -> String = { String(format: "%.1f", $0) }

    private var upperBound: Double {
        let bound = fixedMax ?? max((values.max() ?? 0) * 1.2, 1)
        return max(bound, 0.001)
    }

    var body: some View {
        Chart {
            ForEach(values.indices, id: \.self) { i in
                AreaMark(x: .value("Time", i), y: .value("Value", values[i]))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.24), color.opacity(0.0)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", i), y: .value("Value", values[i]))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = values.indices.last {
                PointMark(x: .value("Time", last), y: .value("Value", values[last]))
                    .symbolSize(28)
                    .foregroundStyle(color)
            }
        }
        .chartYScale(domain: 0...upperBound)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .shadow(color: color.opacity(0.35), radius: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(accessibilityDescription.isEmpty)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityValue("\(valueFormatter(values.last ?? 0)) currently, range 0 to \(valueFormatter(upperBound))")
    }
}

// MARK: - Bars

/// A rounded horizontal bar with a gradient fill, for per-core and usage rows.
struct DashBar: View {
    let fraction: Double   // 0...1
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.14))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(geo.size.width * CGFloat(min(max(fraction, 0), 1)), fraction > 0 ? height : 0))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
