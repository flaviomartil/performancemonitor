import Foundation
/// One complete set of colours for the dashboard look. Colours are 0xRRGGBB.
public struct ThemePalette: Equatable, Sendable {
    // Surfaces, from the window behind to the card on top.
    public var background: UInt32
    public var card: UInt32
    public var raised: UInt32
    // Text levels.
    public var inkPrimary: UInt32
    public var inkSecondary: UInt32
    public var inkTertiary: UInt32
    /// The edge of cards: this colour at `hairlineAlpha`.
    public var hairline: UInt32
    public var hairlineAlpha: Double
    // One accent per metric.
    public var cpu: UInt32
    public var memory: UInt32
    public var disk: UInt32
    public var diskWrite: UInt32
    public var gpu: UInt32
    public var networkDown: UInt32
    public var networkUp: UInt32
    public var temperature: UInt32
    public var battery: UInt32
    public var bluetooth: UInt32
    // Severity, from fine to bad.
    public var good: UInt32
    public var caution: UInt32
    public var elevated: UInt32
    public var critical: UInt32

    /// Every colour that has to stand out against the card, named for failure messages.
    public var accentsAndSeverity: [(String, UInt32)] {
        [("cpu", cpu), ("memory", memory), ("disk", disk), ("diskWrite", diskWrite), ("gpu", gpu),
         ("networkDown", networkDown), ("networkUp", networkUp), ("temperature", temperature),
         ("battery", battery), ("bluetooth", bluetooth),
         ("good", good), ("caution", caution), ("elevated", elevated), ("critical", critical)]
    }
}

public enum AppearanceChoice: String, CaseIterable, Sendable {
    case system, light, dark
}

public struct ThemeDefinition: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let dark: ThemePalette
    /// nil for a theme that only exists in dark.
    public let light: ThemePalette?

    public var isDarkOnly: Bool { light == nil }

    /// A dark-only theme falls back to its dark palette when asked for light.
    public func palette(isDark: Bool) -> ThemePalette {
        isDark ? dark : (light ?? dark)
    }

    /// The theme wins over the Appearance setting: a dark-only theme is always
    /// dark, and a theme with both follows the user's choice.
    public func effectiveAppearance(user: AppearanceChoice) -> AppearanceChoice {
        isDarkOnly ? .dark : user
    }
}

/// WCAG relative-luminance contrast, used to keep every theme readable.
public enum ThemeContrast {
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
