import Foundation

/// A running container, from `GET /containers/json`.
public struct DockerContainer: Equatable, Sendable {
    public let id: String
    public let name: String
    public let image: String
    /// Docker's own words, such as "Up 2 hours (healthy)".
    public let status: String
}

/// One reading of a container's counters, from `GET /containers/{id}/stats`.
public struct DockerStatsSample: Equatable, Sendable {
    /// Total CPU time the container has used, in nanoseconds.
    public let cpuTotal: Int
    /// Total CPU time the whole machine has had, in nanoseconds.
    public let systemTotal: Int
    public let onlineCPUs: Int
    /// Memory in use without the page cache the kernel can take back.
    public let memoryBytes: Int

    public init(cpuTotal: Int, systemTotal: Int, onlineCPUs: Int, memoryBytes: Int) {
        self.cpuTotal = cpuTotal; self.systemTotal = systemTotal
        self.onlineCPUs = onlineCPUs; self.memoryBytes = memoryBytes
    }
}

/// Reads the engine API's JSON. Each returns nil when the data is not what that
/// endpoint serves, so a different program on the socket is never mistaken for
/// Docker.
public enum DockerParser {
    public static func containers(_ data: Data) -> [DockerContainer]? {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        var out: [DockerContainer] = []
        for item in list {
            guard let id = item["Id"] as? String else { return nil }
            let first = (item["Names"] as? [String])?.first.map { $0.hasPrefix("/") ? String($0.dropFirst()) : $0 }
            out.append(DockerContainer(id: id,
                                       name: (first?.isEmpty == false ? first : nil) ?? String(id.prefix(12)),
                                       image: (item["Image"] as? String) ?? "",
                                       status: (item["Status"] as? String) ?? ""))
        }
        return out
    }

    public static func stats(_ data: Data) -> DockerStatsSample? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cpu = root["cpu_stats"] as? [String: Any],
              let memory = root["memory_stats"] as? [String: Any] else { return nil }
        func int(_ dict: [String: Any]?, _ key: String) -> Int? { (dict?[key] as? NSNumber)?.intValue }
        let usage = cpu["cpu_usage"] as? [String: Any]
        let cpus = int(cpu, "online_cpus") ?? (usage?["percpu_usage"] as? [Any])?.count ?? 1
        let breakdown = memory["stats"] as? [String: Any]
        // cgroup v2 reports inactive_file, v1 reports cache.
        let reclaimable = int(breakdown, "inactive_file") ?? int(breakdown, "cache") ?? 0
        return DockerStatsSample(cpuTotal: int(usage, "total_usage") ?? 0,
                                 systemTotal: int(cpu, "system_cpu_usage") ?? 0,
                                 onlineCPUs: max(cpus, 1),
                                 memoryBytes: max((int(memory, "usage") ?? 0) - reclaimable, 0))
    }
}

public enum DockerCPU {
    /// CPU use between two of our own samples: (container time / machine time)
    /// x cores x 100, so one core fully busy is 100. A one-shot stats call has no
    /// usable "previous" reading of its own, which is why the caller keeps the
    /// last sample per container. nil when there is nothing to compare, or the
    /// counters went backwards (the container restarted).
    public static func percent(previous: DockerStatsSample?, current: DockerStatsSample) -> Double? {
        guard let previous else { return nil }
        let cpuDelta = current.cpuTotal - previous.cpuTotal
        let systemDelta = current.systemTotal - previous.systemTotal
        guard cpuDelta >= 0, systemDelta > 0 else { return nil }
        return Double(cpuDelta) / Double(systemDelta) * Double(current.onlineCPUs) * 100
    }
}

public enum DockerEngine {
    /// Where an engine's socket may be, most likely first: Docker's own, Docker
    /// Desktop's, Colima's, OrbStack's. A path the user typed goes before them.
    public static func socketCandidates(home: String, override: String?) -> [String] {
        var paths = ["/var/run/docker.sock", "\(home)/.docker/run/docker.sock",
                     "\(home)/.colima/default/docker.sock", "\(home)/.orbstack/run/docker.sock"]
        if let typed = override?.trimmingCharacters(in: .whitespacesAndNewlines), !typed.isEmpty {
            paths.insert(typed.hasPrefix("~/") ? home + typed.dropFirst() : typed, at: 0)
        }
        return paths
    }
}

public struct DockerHTTPResponse: Equatable, Sendable {
    public let status: Int
    public let body: Data
}

/// Just enough HTTP/1.1 to read the engine's replies off a socket: a status
/// line, headers, and a body that is chunked, has a Content-Length, or runs to
/// the end of the connection.
public enum DockerHTTP {
    /// nil when the reply is not complete yet or is not HTTP.
    public static func parse(_ data: Data) -> DockerHTTPResponse? {
        let separator = Data("\r\n\r\n".utf8)
        guard let split = data.range(of: separator) else { return nil }
        let head = String(decoding: data[data.startIndex..<split.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        let statusLine = lines.removeFirst().split(separator: " ")
        guard statusLine.count >= 2, statusLine[0].hasPrefix("HTTP/"), let status = Int(statusLine[1]) else { return nil }

        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let rest = data[split.upperBound...]

        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            guard let body = dechunk(Data(rest)) else { return nil }
            return DockerHTTPResponse(status: status, body: body)
        }
        if let length = headers["content-length"].flatMap({ Int($0) }) {
            guard rest.count >= length else { return nil }
            return DockerHTTPResponse(status: status, body: Data(rest.prefix(length)))
        }
        return DockerHTTPResponse(status: status, body: Data(rest))
    }

    private static func dechunk(_ data: Data) -> Data? {
        var out = Data()
        var index = data.startIndex
        let crlf = Data("\r\n".utf8)
        while true {
            guard let eol = data.range(of: crlf, in: index..<data.endIndex) else { return nil }
            let sizeText = String(decoding: data[index..<eol.lowerBound], as: UTF8.self)
                .split(separator: ";", maxSplits: 1).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            guard let size = Int(sizeText, radix: 16) else { return nil }
            index = eol.upperBound
            if size == 0 { return out }
            guard data.distance(from: index, to: data.endIndex) >= size + 2 else { return nil }
            out.append(data[index..<data.index(index, offsetBy: size)])
            index = data.index(index, offsetBy: size + 2)
        }
    }
}
