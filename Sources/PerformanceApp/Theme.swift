import SwiftUI
import Foundation
import AppKit
import PerformanceAppCore

extension NSApplication {
    // NSApp.windows always includes internal plumbing windows (NSStatusBarWindow
    // for each status item, the shared NSPopover's window, MenuBarExtra's hidden
    // anchor window) that report isVisible == true even when nothing user-facing
    // is on screen. Naively checking isVisible alone means "is another window
    // still open" is always true, so the accessory activation policy never gets
    // restored. Only standard titled windows (Settings, detail windows) count.
    func hasOtherVisibleTitledWindow(besides excluded: NSWindow) -> Bool {
        windows.contains {
            $0 !== excluded && $0.isVisible && $0.styleMask.contains(.titled)
        }
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: return String(localized: "Nominal")
        case .fair: return String(localized: "Fair")
        case .serious: return String(localized: "Serious")
        case .critical: return String(localized: "Critical")
        @unknown default: return String(localized: "Unknown")
        }
    }
    var color: Color {
        switch self {
        case .nominal: return DS.Severity.good
        case .fair: return DS.Severity.caution
        case .serious: return DS.Severity.elevated
        case .critical: return DS.Severity.critical
        @unknown default: return .gray
        }
    }
}

enum MetricTheme {
    static let cpu         = DS.Accent.cpu
    static let memory      = DS.Accent.memory
    static let networkDown = DS.Accent.networkDown
    static let networkUp   = DS.Accent.networkUp
    static let disk        = DS.Accent.disk
    static let temperature = DS.Accent.temperature
    static let gpu         = DS.Accent.gpu
    static let battery     = DS.Accent.battery
    static let diskWrite   = DS.Accent.diskWrite

    // Temperature colour thresholds vary by sensor category (CPU runs hotter than battery).
    static func sensorTempColor(_ celsius: Double, category: String) -> Color {
        switch TempSeverityMapper.severity(celsius: celsius, category: category) {
        case .normal:   return DS.Severity.good
        case .warning:  return DS.Severity.caution
        case .elevated: return DS.Severity.elevated
        case .critical: return DS.Severity.critical
        }
    }

    // Word form of the same severity bucket `sensorTempColor` renders as a colour,
    // so VoiceOver / colour-blind users get the same signal as the colour conveys.
    static func sensorTempSeverityWord(_ celsius: Double, category: String) -> String {
        switch TempSeverityMapper.severity(celsius: celsius, category: category) {
        case .normal:   return String(localized: "normal")
        case .warning:  return String(localized: "warning")
        case .elevated: return String(localized: "elevated")
        case .critical: return String(localized: "critical")
        }
    }
}
