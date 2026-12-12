import Foundation
import PerformanceAppCore

/// Reads the main cloud providers' public status feeds for the dashboard's
/// Services tile. It never runs on its own: the tile calls `poll()` from a
/// `.task`, which SwiftUI cancels when the tile leaves the screen, so no request
/// is made while the dashboard is closed.
@MainActor
final class ServiceStatusMonitor: ObservableObject {
    struct Provider: Identifiable {
        let id: String
        let name: String
        let feed: URL
        let page: URL
        let parse: @Sendable (Data) -> ProviderStatus?
    }

    enum Reading: Equatable {
        case loading
        case status(ProviderStatus)
        /// The feed could not be fetched or understood. Never shown as healthy.
        case unavailable
    }

    static let providers: [Provider] = [
        Provider(id: "github", name: "GitHub",
                 feed: URL(string: "https://www.githubstatus.com/api/v2/status.json")!,
                 page: URL(string: "https://www.githubstatus.com")!, parse: { StatusFeedParser.github($0) }),
        Provider(id: "azure", name: "Azure",
                 feed: URL(string: "https://azure.status.microsoft/en-us/status/feed/")!,
                 page: URL(string: "https://azure.status.microsoft/en-us/status")!, parse: { StatusFeedParser.azure($0) }),
        Provider(id: "aws", name: "AWS",
                 feed: URL(string: "https://health.aws.amazon.com/public/currentevents")!,
                 page: URL(string: "https://health.aws.amazon.com/health/status")!, parse: { StatusFeedParser.aws($0) }),
        Provider(id: "gcp", name: "Google Cloud",
                 feed: URL(string: "https://status.cloud.google.com/incidents.json")!,
                 page: URL(string: "https://status.cloud.google.com")!, parse: { StatusFeedParser.gcp($0) }),
    ]

    @Published private(set) var readings: [String: Reading] = [:]
    @Published private(set) var lastChecked: Date?
    @Published private(set) var isRefreshing = false

    private var background: Task<Void, Never>?
    private var visiblePollers = 0
    private static let interval: Duration = .seconds(300)
    private static let freshness: TimeInterval = 60

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.httpAdditionalHeaders = ["User-Agent": "PerformanceMonitor"]
        return URLSession(configuration: config)
    }()

    func reading(for provider: Provider) -> Reading { readings[provider.id] ?? .loading }

    /// Checks now (unless a check ran in the last minute), then every five
    /// minutes until the calling task is cancelled.
    func poll() async {
        visiblePollers += 1
        defer { visiblePollers -= 1 }
        while !Task.isCancelled {
            if lastChecked.map({ Date().timeIntervalSince($0) > Self.freshness }) ?? true {
                await refresh()
            }
            try? await Task.sleep(for: Self.interval)
        }
    }

    /// Keeps checking without the tile, for the outage alert. The tile's own
    /// `poll()` takes over while it is on screen, so the two never double up.
    func startBackgroundPolling() {
        guard background == nil else { return }
        background = Task {
            while !Task.isCancelled {
                if visiblePollers == 0, lastChecked.map({ Date().timeIntervalSince($0) > Self.freshness }) ?? true {
                    await refresh()
                }
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func stopBackgroundPolling() {
        background?.cancel()
        background = nil
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let session = self.session
        let results = await withTaskGroup(of: (String, Reading).self) { group in
            for p in Self.providers {
                group.addTask {
                    guard let (data, response) = try? await session.data(from: p.feed),
                          (response as? HTTPURLResponse)?.statusCode == 200,
                          let status = p.parse(data) else { return (p.id, .unavailable) }
                    return (p.id, .status(status))
                }
            }
            var out: [String: Reading] = [:]
            for await (id, reading) in group { out[id] = reading }
            return out
        }
        readings = results
        lastChecked = Date()
    }
}
