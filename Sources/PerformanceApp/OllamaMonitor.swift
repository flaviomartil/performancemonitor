import Foundation
import PerformanceAppCore

/// Asks a local Ollama server what it is doing, for the dashboard's Ollama tile.
/// Read-only: it only ever issues GETs, and only to the host and port the user
/// has set (127.0.0.1:11434 by default). It polls from the tile's `.task`, so
/// nothing is sent while the dashboard is closed.
@MainActor
final class OllamaMonitor: ObservableObject {
    enum State: Equatable {
        case checking
        case notRunning
        case running(version: String, loaded: [OllamaLoadedModel], installed: OllamaInstalled?)
    }

    @Published private(set) var state: State = .checking
    @Published var host: String { didSet { defaults.set(host, forKey: Keys.host) } }
    @Published var port: Int { didSet { defaults.set(port, forKey: Keys.port) } }

    private enum Keys { static let host = "ollama.host", port = "ollama.port" }
    private let defaults = UserDefaults.standard
    private static let interval: Duration = .seconds(5)

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 2
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    init() {
        let d = UserDefaults.standard
        host = d.string(forKey: Keys.host) ?? "127.0.0.1"
        let stored = d.integer(forKey: Keys.port)
        port = stored == 0 ? 11434 : stored
    }

    var address: String { "\(host):\(port)" }

    func poll() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: Self.interval)
        }
    }

    func refresh() async {
        guard let base = OllamaParser.baseURL(host: host, port: port) else { state = .notRunning; return }
        guard let versionData = await get(base, "api/version"),
              let version = OllamaParser.version(versionData) else {
            state = .notRunning
            return
        }
        async let psData = get(base, "api/ps")
        async let tagData = get(base, "api/tags")
        let loaded = await psData.flatMap(OllamaParser.loadedModels) ?? []
        let installed = await tagData.flatMap(OllamaParser.installed)
        state = .running(version: version, loaded: loaded, installed: installed)
    }

    private func get(_ base: URL, _ path: String) async -> Data? {
        guard let (data, response) = try? await session.data(from: base.appendingPathComponent(path)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
