import Foundation
import PerformanceAppCore

/// Asks a local Docker engine what is running, for the dashboard's Docker tile.
///
/// Read-only, and it never leaves the Mac: it talks to the engine's unix socket
/// (see `DockerSocket`), not the network, and only with GET. It polls from the
/// tile's `.task`, so nothing is sent while the dashboard is closed or the tile
/// is hidden.
@MainActor
final class DockerMonitor: ObservableObject {
    struct Row: Equatable, Identifiable {
        let id: String
        let name: String
        let image: String
        let status: String
        /// nil until we have two samples of our own to compare.
        let cpuPercent: Double?
        let memoryBytes: Int
    }

    enum State: Equatable {
        case checking
        /// None of the usual sockets exists.
        case notFound
        /// A socket exists but nothing sensible answered on it.
        case notRunning(socket: String)
        case running(total: Int, rows: [Row])
    }

    @Published private(set) var state: State = .checking
    /// A socket path to try before the usual ones. Empty means just the usual ones.
    @Published var socketOverride: String { didSet { defaults.set(socketOverride, forKey: Keys.socket) } }

    private enum Keys { static let socket = "docker.socket" }
    private let defaults = UserDefaults.standard
    private static let interval: Duration = .seconds(5)
    /// Stats cost one request per container, so only this many are read.
    private static let statsLimit = 6

    private var previous: [String: DockerStatsSample] = [:]

    init() { socketOverride = UserDefaults.standard.string(forKey: Keys.socket) ?? "" }

    func poll() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: Self.interval)
        }
    }

    func refresh() async {
        let override = socketOverride
        let home = NSHomeDirectory()
        let found = await Task.detached(priority: .utility) {
            DockerEngine.socketCandidates(home: home, override: override)
                .first { FileManager.default.fileExists(atPath: $0) }
        }.value
        guard let socket = found else {
            previous = [:]
            state = .notFound
            return
        }

        let listed = await Task.detached(priority: .utility) { () -> [DockerContainer]? in
            guard let ping = DockerSocket.get("/_ping", socket: socket), ping.status == 200,
                  String(decoding: ping.body, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "OK",
                  let reply = DockerSocket.get("/containers/json", socket: socket), reply.status == 200
            else { return nil }
            return DockerParser.containers(reply.body)
        }.value
        guard let containers = listed else {
            previous = [:]
            state = .notRunning(socket: socket)
            return
        }

        let sampled = Array(containers.prefix(Self.statsLimit))
        let samples = await withTaskGroup(of: (String, DockerStatsSample?).self) { group in
            for container in sampled {
                group.addTask {
                    let reply = DockerSocket.get("/containers/\(container.id)/stats?stream=false&one-shot=true", socket: socket)
                    return (container.id, reply.flatMap { $0.status == 200 ? DockerParser.stats($0.body) : nil })
                }
            }
            var out: [String: DockerStatsSample] = [:]
            for await (id, sample) in group { if let sample { out[id] = sample } }
            return out
        }

        let rows = sampled.map { c -> Row in
            let sample = samples[c.id]
            return Row(id: c.id, name: c.name, image: c.image, status: c.status,
                       cpuPercent: sample.flatMap { DockerCPU.percent(previous: previous[c.id], current: $0) },
                       memoryBytes: sample?.memoryBytes ?? 0)
        }
        previous = samples        // containers that went away drop out of the memory here
        state = .running(total: containers.count, rows: rows.sorted {
            ($0.cpuPercent ?? -1, $0.memoryBytes) > ($1.cpuPercent ?? -1, $1.memoryBytes)
        })
    }
}
