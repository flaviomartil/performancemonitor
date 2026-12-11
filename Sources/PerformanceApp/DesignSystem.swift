import SwiftUI
import AppKit
import Charts

// MARK: - Tokens

/// The dashboard look in one place: layered near-black surfaces, one accent per
/// metric, and a small set of radii and spacings. Every colour is adaptive, so
/// the Light and System appearance settings keep working; Dark is the tuned one.
enum DS {
    enum Surface {
        static let background = dynamic(dark: 0x0B0D12, light: 0xF3F4F7)
        static let card       = dynamic(dark: 0x14171F, light: 0xFFFFFF)
        static let raised     = dynamic(dark: 0x1D212C, light: 0xE9ECF1)
    }

    enum Ink {
        static let primary   = dynamic(dark: 0xF2F4F8, light: 0x11141A)
        static let secondary = dynamic(dark: 0x9AA3B2, light: 0x566070)
        static let tertiary  = dynamic(dark: 0x7A8497, light: 0x6B7585)
    }

    /// The edge of every card and container.
    static let hairline = dynamic(dark: 0xFFFFFF, light: 0x000000, darkAlpha: 0.08, lightAlpha: 0.08)

    /// One accent per metric. Tuned to read on the dark surfaces without glaring.
    enum Accent {
        static let cpu         = dynamic(dark: 0x4C9AFF, light: 0x1F6FE0)
        static let memory      = dynamic(dark: 0xA78BFA, light: 0x7C4FE0)
        static let disk        = dynamic(dark: 0x7C86FF, light: 0x4A55E0)
        static let diskWrite   = dynamic(dark: 0xD28BFF, light: 0x9B3FD0)
        static let gpu         = dynamic(dark: 0x2DD4EE, light: 0x0A8FA6)
        static let networkDown = dynamic(dark: 0x34D399, light: 0x12945F)
        static let networkUp   = dynamic(dark: 0xFB923C, light: 0xD2680F)
        static let temperature = dynamic(dark: 0xF87171, light: 0xD13B3B)
        static let battery     = dynamic(dark: 0x4ADE80, light: 0x1C9B4D)
        static let bluetooth   = dynamic(dark: 0x60A5FA, light: 0x2563C9)
    }

    /// Severity colours, tuned for dark surfaces. Never the only signal: callers
    /// pair them with a word or an icon.
    enum Severity {
        static let good     = dynamic(dark: 0x34D399, light: 0x12945F)
        static let caution  = dynamic(dark: 0xFACC15, light: 0xA67C00)
        static let elevated = dynamic(dark: 0xFB923C, light: 0xD2680F)
        static let critical = dynamic(dark: 0xF87171, light: 0xD13B3B)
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

    /// A colour that resolves per appearance without a view needing to ask.
    static func dynamic(dark: UInt32, light: UInt32,
                        darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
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

    init(accent: Color, height: CGFloat? = nil, interactive: Bool = true, @ViewBuilder content: () -> Content) {
        self.accent = accent
        self.height = height
        self.interactive = interactive
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
        content
            .padding(DS.Space.m)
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

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.chip, style: .continuous)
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
