import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers
import PerformanceAppCore

/// How the dashboard-only tiles look in Settings. The tiles draw themselves;
/// this is only the name, icon and colour for the show/hide and reorder cards.
extension DashboardTile: Transferable {
    var title: String {
        switch self {
        case .speedTest: String(localized: "Speed Test")
        case .services:  String(localized: "Services")
        case .aiUsage:   String(localized: "AI Usage")
        case .ollama:    "Ollama"
        }
    }

    var icon: String {
        switch self {
        case .speedTest: "speedometer"
        case .services:  "cloud"
        case .aiUsage:   "sparkles"
        case .ollama:    "cpu"
        }
    }

    var color: Color {
        switch self {
        case .speedTest: MetricTheme.networkDown
        case .services:  DS.Accent.bluetooth
        case .aiUsage:   DS.Accent.memory
        case .ollama:    DS.Accent.gpu
        }
    }

    /// JSON, not plain text: a panel card also accepts plain text, and a tile
    /// dropped on one of those must not be mistaken for a panel.
    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
