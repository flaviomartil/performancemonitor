import Foundation

/// One finished run of macOS's `networkQuality` tool.
public struct SpeedTestResult: Equatable, Sendable {
    public enum Rating: Equatable, Sendable { case low, medium, high }

    public let downloadBitsPerSecond: Double
    public let uploadBitsPerSecond: Double
    /// Idle round-trip time to the test server, in milliseconds.
    public let baseLatencyMs: Double
    /// Round trips per minute while the line is busy. Higher is better.
    public let responsivenessRPM: Double
    public let interface: String?

    /// Apple's bands for responsiveness: under 200 is low, 200 up to 1000 is
    /// medium, 1000 and over is high.
    public static func rating(forRPM rpm: Double) -> Rating {
        rpm >= 1000 ? .high : rpm >= 200 ? .medium : .low
    }

    public var rating: Rating { Self.rating(forRPM: responsivenessRPM) }

    /// Bits per second as "99 Mbps", one decimal under 10, "1.2 Gbps" from 1000 up.
    public static func formatMbps(_ bitsPerSecond: Double) -> String {
        let mbps = bitsPerSecond / 1_000_000
        if mbps >= 1000 { return String(format: "%.1f Gbps", mbps / 1000) }
        if mbps < 10 && mbps > 0 { return String(format: "%.1f Mbps", mbps) }
        return String(format: "%.0f Mbps", mbps)
    }
}

public enum SpeedTestParser {
    /// Reads the JSON `networkQuality -c` prints. Returns nil unless it holds a
    /// download figure; the other keys fall back to zero.
    public static func parse(_ data: Data) -> SpeedTestResult? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let down = (object["dl_throughput"] as? NSNumber)?.doubleValue else { return nil }
        func number(_ key: String) -> Double { (object[key] as? NSNumber)?.doubleValue ?? 0 }
        return SpeedTestResult(
            downloadBitsPerSecond: down,
            uploadBitsPerSecond: number("ul_throughput"),
            baseLatencyMs: number("base_rtt"),
            responsivenessRPM: number("responsiveness"),
            interface: object["interface_name"] as? String)
    }
}

/// The dial behind the running speed test: how fast the line is right now, set
/// against a scale that grows only as far as it has to.
public enum SpeedGaugeScale {
    private static let steps: [Double] = [10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10_000, 25_000]

    /// The smallest readable top-of-dial that holds `mbps`. Past the last step it
    /// keeps going in the same 2.5× rhythm, so any real speed fits.
    public static func ceiling(forMbps mbps: Double) -> Double {
        var top = steps.last!
        if let fit = steps.first(where: { $0 >= mbps }) { return fit }
        while top < mbps { top *= 2.5 }
        return top
    }

    /// The network sampler reports kilobytes (decimal) per second.
    public static func megabits(fromKBps kbps: Double) -> Double { kbps * 8 / 1000 }

    /// How far round the dial, 0 to 1.
    public static func fraction(mbps: Double, ceiling: Double) -> Double {
        guard ceiling > 0 else { return 0 }
        return min(max(mbps / ceiling, 0), 1)
    }
}
