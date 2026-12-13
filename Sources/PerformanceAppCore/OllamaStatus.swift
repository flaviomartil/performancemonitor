import Foundation

/// A model Ollama currently holds in memory, from `/api/ps`.
public struct OllamaLoadedModel: Equatable, Sendable {
    public let name: String
    public let sizeBytes: Int
    public let vramBytes: Int
    public let parameterSize: String?
    public let quantization: String?
    public let expiresAt: Date?

    /// Share of the model held in GPU memory, 0 to 1.
    public var gpuFraction: Double {
        guard sizeBytes > 0 else { return 0 }
        return min(max(Double(vramBytes) / Double(sizeBytes), 0), 1)
    }

    /// When the model leaves memory, as a state the app words in the user's
    /// language. Ollama reports "keep forever" as an expiry years away, which
    /// reads as staying loaded.
    public static func unload(expiresAt: Date?, now: Date) -> OllamaUnload? {
        guard let expiresAt else { return nil }
        let seconds = expiresAt.timeIntervalSince(now)
        if seconds <= 0 { return .unloading }
        if seconds > 86_400 * 30 { return .staysLoaded }
        if seconds < 60 { return .underMinute }
        return .inMinutes(Int((seconds / 60).rounded(.up)))
    }
}

public enum OllamaUnload: Equatable, Sendable {
    case unloading, staysLoaded, underMinute
    case inMinutes(Int)
}

public struct OllamaInstalled: Equatable, Sendable {
    public let count: Int
    public let totalBytes: Int
}

/// Reads the responses of Ollama's local API. Each returns nil when the data is
/// not what that endpoint serves, so a different program on the port is never
/// mistaken for Ollama.
public enum OllamaParser {
    public static func version(_ data: Data) -> String? {
        (object(data)?["version"]) as? String
    }

    public static func loadedModels(_ data: Data) -> [OllamaLoadedModel]? {
        guard let list = object(data)?["models"] as? [[String: Any]] else { return nil }
        return list.compactMap { m in
            guard let name = m["name"] as? String else { return nil }
            let details = m["details"] as? [String: Any]
            let expiry = (m["expires_at"] as? String).flatMap {
                ISO8601DateFormatter.withFractionalSeconds.date(from: $0) ?? ISO8601DateFormatter().date(from: $0)
            }
            return OllamaLoadedModel(
                name: name,
                sizeBytes: (m["size"] as? NSNumber)?.intValue ?? 0,
                vramBytes: (m["size_vram"] as? NSNumber)?.intValue ?? 0,
                parameterSize: details?["parameter_size"] as? String,
                quantization: details?["quantization_level"] as? String,
                expiresAt: expiry)
        }
    }

    public static func installed(_ data: Data) -> OllamaInstalled? {
        guard let list = object(data)?["models"] as? [[String: Any]] else { return nil }
        return OllamaInstalled(count: list.count,
                               totalBytes: list.reduce(0) { $0 + ((($1["size"]) as? NSNumber)?.intValue ?? 0) })
    }

    /// `http://host:port`, or nil if either is not usable.
    public static func baseURL(host: String, port: Int) -> URL? {
        let h = host.trimmingCharacters(in: .whitespaces)
        guard !h.isEmpty, (1...65_535).contains(port) else { return nil }
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = h
        parts.port = port
        return parts.url
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
