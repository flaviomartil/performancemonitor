import Foundation
import PerformanceAppCore

/// Feeds the dashboard's AI Usage tile.
///
/// - Copilot: one request to GitHub with a token the user pasted (kept in the
///   Keychain), every ten minutes while the tile is on screen.
/// - Claude Code: reads its own log files on this Mac. No network.
/// - Claude spend: a figure the user types in; the real balance is in an
///   account this app cannot read.
///
/// Like the other on-demand tiles it does nothing until the tile is on screen:
/// `poll()` runs from the tile's `.task`, which SwiftUI cancels when it leaves.
@MainActor
final class AIUsageMonitor: ObservableObject {
    enum CopilotState: Equatable {
        case noToken
        case loading
        case ready(CopilotQuota, fetched: Date)
        case failed(String)
    }

    struct ClaudeLocal: Equatable {
        var month: ClaudeUsageTotals
        var today: ClaudeUsageTotals
        var scanned: Date
    }

    @Published private(set) var copilot: CopilotState = .noToken
    @Published private(set) var claude: ClaudeLocal?
    @Published private(set) var isRefreshing = false

    // The typed-in Claude figures.
    @Published var claudeSpent: Double { didSet { defaults.set(claudeSpent, forKey: Keys.spent); touchManual() } }
    @Published var claudeLimit: Double { didSet { defaults.set(claudeLimit, forKey: Keys.limit); touchManual() } }
    @Published var claudeResets: Date { didSet { defaults.set(claudeResets, forKey: Keys.resets); touchManual() } }
    @Published private(set) var claudeUpdated: Date?

    private enum Keys {
        static let spent = "ai.claude.spent", limit = "ai.claude.limit"
        static let resets = "ai.claude.resets", updated = "ai.claude.updated"
    }

    private let defaults = UserDefaults.standard
    static let tokenAccount = "github-copilot-token"
    private let token = KeychainStore(account: AIUsageMonitor.tokenAccount)
    private static let interval: Duration = .seconds(600)
    private static let freshness: TimeInterval = 60

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()
    private var fileCache: [URL: (stamp: Date, size: Int, entries: [ClaudeUsageEntry])] = [:]
    private var lastCopilotCheck: Date?
    private var loadingManual = true
    private var background: Task<Void, Never>?
    private var visiblePollers = 0

    init() {
        let d = UserDefaults.standard
        claudeSpent = d.double(forKey: Keys.spent)
        claudeLimit = d.double(forKey: Keys.limit)
        claudeResets = (d.object(forKey: Keys.resets) as? Date) ?? Date()
        claudeUpdated = d.object(forKey: Keys.updated) as? Date
        loadingManual = false
        if token.read() == nil { copilot = .noToken } else { copilot = .loading }
    }

    var hasToken: Bool { token.read() != nil }
    var hasClaudeBudget: Bool { claudeLimit > 0 }
    var claudeBudget: SpendBudget { SpendBudget(spent: claudeSpent, limit: claudeLimit) }

    private func touchManual() {
        guard !loadingManual else { return }
        claudeUpdated = Date()
        defaults.set(claudeUpdated, forKey: Keys.updated)
    }

    // MARK: Token

    func saveToken(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        token.write(trimmed)
        copilot = .loading
        Task { await refresh() }
    }

    func removeToken() {
        token.delete()
        copilot = .noToken
    }

    // MARK: Polling

    func poll() async {
        visiblePollers += 1
        defer { visiblePollers -= 1 }
        while !Task.isCancelled {
            if lastCopilotCheck.map({ Date().timeIntervalSince($0) > Self.freshness }) ?? true {
                await refresh()
            } else {
                await scanClaude()
            }
            try? await Task.sleep(for: Self.interval)
        }
    }

    /// Who wants the Copilot allowance checked without the tile on screen.
    enum BackgroundClient: Hashable {
        /// The "Copilot credits running low" notification, every ten minutes.
        case creditAlert
        /// The Copilot menu bar item, every fifteen minutes.
        case menuBar
    }

    private var backgroundClients: Set<BackgroundClient> = []
    private static let menuBarInterval: Duration = .seconds(900)

    /// Keeps checking the Copilot allowance without the tile, for as long as any
    /// client wants it; the polling stops when the last one lets go. Only the one
    /// GitHub request: the local Claude log scan stays tied to the tile. The
    /// tile's own `poll()` takes over while it is shown, so they never double up.
    func setBackgroundPolling(_ on: Bool, for client: BackgroundClient) {
        let before = backgroundClients
        if on { backgroundClients.insert(client) } else { backgroundClients.remove(client) }
        guard backgroundClients != before else { return }
        background?.cancel()
        background = nil
        guard !backgroundClients.isEmpty else { return }
        let interval = backgroundClients.contains(.creditAlert) ? Self.interval : Self.menuBarInterval
        background = Task {
            while !Task.isCancelled {
                if visiblePollers == 0, !isRefreshing,
                   lastCopilotCheck.map({ Date().timeIntervalSince($0) > Self.freshness }) ?? true {
                    await fetchCopilot()
                }
                try? await Task.sleep(for: interval)
            }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        async let local: Void = scanClaude()
        await fetchCopilot()
        await local
    }

    private func fetchCopilot() async {
        guard let secret = token.read() else { copilot = .noToken; return }
        lastCopilotCheck = Date()
        var request = URLRequest(url: URL(string: "https://api.github.com/copilot_internal/user")!)
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("PerformanceMonitor", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200:
                if let quota = CopilotQuota.parse(data) {
                    copilot = .ready(quota, fetched: Date())
                } else {
                    copilot = .failed(String(localized: "This account has no Copilot credit allowance."))
                }
            case 401, 403, 404:
                copilot = .failed(String(localized: "GitHub rejected the token. Paste a new one."))
            default:
                copilot = .failed(String(localized: "Couldn't check"))
            }
        } catch {
            copilot = .failed(String(localized: "Couldn't check"))
        }
    }

    // MARK: Claude Code logs

    private func scanClaude() async {
        let cache = fileCache
        let result = await Task.detached(priority: .utility) { Self.scan(cache: cache) }.value
        fileCache = result.cache
        claude = result.local
    }

    nonisolated private static func scan(cache: [URL: (stamp: Date, size: Int, entries: [ClaudeUsageEntry])])
        -> (cache: [URL: (stamp: Date, size: Int, entries: [ClaudeUsageEntry])], local: ClaudeLocal?) {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]) else { return (cache, nil) }

        let now = Date()
        let monthStart = ClaudeUsageAggregator.monthStartUTC(containing: now)
        let dayStart = Calendar.current.startOfDay(for: now)
        let cutoff = min(monthStart, dayStart)

        var next: [URL: (stamp: Date, size: Int, entries: [ClaudeUsageEntry])] = [:]
        var all: [ClaudeUsageEntry] = []
        var sawFiles = false
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let modified = values.contentModificationDate, modified >= cutoff else { continue }
            sawFiles = true
            let size = values.fileSize ?? 0
            if let hit = cache[url], hit.stamp == modified, hit.size == size {
                next[url] = hit
                all += hit.entries
                continue
            }
            var entries: [ClaudeUsageEntry] = []
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                text.enumerateLines { line, _ in
                    if let e = ClaudeUsageParser.entry(fromLine: line), e.timestamp >= cutoff { entries.append(e) }
                }
            }
            next[url] = (modified, size, entries)
            all += entries
        }
        guard sawFiles || FileManager.default.fileExists(atPath: root.path) else { return (next, nil) }
        return (next, ClaudeLocal(
            month: ClaudeUsageAggregator.totals(all, from: monthStart, to: nil),
            today: ClaudeUsageAggregator.totals(all, from: dayStart, to: nil),
            scanned: now))
    }
}
