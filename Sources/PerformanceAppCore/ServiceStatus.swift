import Foundation

/// How a cloud provider says it is doing, worst last so `max` picks the worst.
public enum ServiceHealth: Int, Comparable, Sendable {
    case operational, degraded, outage
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// What one provider's public status feed says right now.
public struct ProviderStatus: Equatable, Sendable {
    public let health: ServiceHealth
    /// What is affected, one entry per open incident. Empty when all is well.
    public let incidents: [String]
    /// One line for the tile.
    public let headline: String

    public init(health: ServiceHealth, incidents: [String], headline: String? = nil) {
        self.health = health
        self.incidents = incidents
        self.headline = headline ?? Self.defaultHeadline(incidents)
    }

    private static func defaultHeadline(_ incidents: [String]) -> String {
        switch incidents.count {
        case 0: return "All systems operational"
        case 1: return incidents[0]
        default: return "\(incidents.count) incidents: " + incidents.joined(separator: ", ")
        }
    }
}

/// Reads the four providers' status feeds. Each returns nil when the data is not
/// what that feed publishes, so a changed or error page is never shown as "all
/// clear".
public enum StatusFeedParser {

    /// Atlassian Statuspage: `api/v2/status.json`.
    public static func github(_ data: Data) -> ProviderStatus? {
        guard let root = json(data) as? [String: Any],
              let status = root["status"] as? [String: Any],
              let indicator = status["indicator"] as? String,
              let description = status["description"] as? String else { return nil }
        let health: ServiceHealth
        switch indicator {
        case "none": health = .operational
        case "minor": health = .degraded
        default: health = .outage
        }
        return ProviderStatus(health: health, incidents: health == .operational ? [] : [description],
                              headline: description)
    }

    /// Google Cloud: `incidents.json`, every incident ever; the open ones have no `end`.
    public static func gcp(_ data: Data) -> ProviderStatus? {
        guard let list = json(data) as? [[String: Any]] else { return nil }
        let open = list.filter { $0["end"] == nil }
        let names = open.map { ($0["service_name"] as? String) ?? "Google Cloud" }
        let worst: ServiceHealth = open.contains { ($0["status_impact"] as? String) == "SERVICE_OUTAGE" }
            ? .outage : (open.isEmpty ? .operational : .degraded)
        return ProviderStatus(health: worst, incidents: names)
    }

    /// AWS Health: `public/currentevents`. UTF-16, an array, empty when clear.
    /// Status "0" is resolved, "2" a performance issue, "3" a disruption.
    public static func aws(_ data: Data) -> ProviderStatus? {
        guard let text = decodeUTF16OrUTF8(data) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return ProviderStatus(health: .operational, incidents: []) }
        guard let list = json(Data(trimmed.utf8)) as? [[String: Any]] else { return nil }
        var names: [String] = []
        var worst = ServiceHealth.operational
        for event in list {
            let code = "\(event["status"] ?? "")"
            if code == "0" { continue }
            let service = (event["service_name"] as? String) ?? "AWS"
            names.append((event["region_name"] as? String).map { "\(service) (\($0))" } ?? service)
            worst = max(worst, code == "3" ? .outage : .degraded)
        }
        return ProviderStatus(health: worst, incidents: names)
    }

    /// Azure status: the RSS feed lists what is currently posted. Items that
    /// say RESOLVED are history, not news.
    public static func azure(_ data: Data) -> ProviderStatus? {
        let reader = RSSTitles()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse() else { return nil }
        let open = reader.itemTitles.filter { !$0.localizedCaseInsensitiveContains("resolved") }
        return ProviderStatus(health: open.isEmpty ? .operational : .degraded, incidents: open)
    }

    // MARK: helpers

    private static func json(_ data: Data) -> Any? { try? JSONSerialization.jsonObject(with: data) }

    private static func decodeUTF16OrUTF8(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        return String(data: data, encoding: .utf8)
    }

    private final class RSSTitles: NSObject, XMLParserDelegate {
        var itemTitles: [String] = []
        private var inItem = false
        private var inTitle = false
        private var current = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            if name == "item" { inItem = true }
            if inItem && name == "title" { inTitle = true; current = "" }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if inTitle { current += string } }
        func parser(_ parser: XMLParser, foundCDATA data: Data) {
            if inTitle { current += String(decoding: data, as: UTF8.self) }
        }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "title" && inTitle {
                inTitle = false
                itemTitles.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            if name == "item" { inItem = false }
        }
    }
}
