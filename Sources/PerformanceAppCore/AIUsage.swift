import Foundation

// MARK: - GitHub Copilot

/// The Copilot credit allowance, from GitHub's `copilot_internal/user` response.
/// That endpoint is what Copilot's own clients use; it is not a documented API,
/// so `parse` returns nil for anything it does not recognise.
public struct CopilotQuota: Equatable, Sendable {
    public let plan: String?
    public let used: Int
    public let included: Int
    public let remaining: Int
    public let resetDate: Date?

    /// 0 to 1, clamped, for a bar.
    public var fractionUsed: Double {
        guard included > 0 else { return 0 }
        return min(max(Double(used) / Double(included), 0), 1)
    }

    public static func parse(_ data: Data) -> CopilotQuota? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let snapshots = root["quota_snapshots"] as? [String: Any],
              let premium = snapshots["premium_interactions"] as? [String: Any],
              let included = (premium["entitlement"] as? NSNumber)?.intValue, included > 0 else { return nil }
        func int(_ key: String) -> Int { (premium[key] as? NSNumber)?.intValue ?? 0 }
        let used = int("credits_used")
        let remaining = (premium["remaining"] as? NSNumber)?.intValue ?? max(included - used, 0)
        let reset = (root["quota_reset_date_utc"] as? String).flatMap {
            ISO8601DateFormatter.withFractionalSeconds.date(from: $0) ?? ISO8601DateFormatter().date(from: $0)
        }
        return CopilotQuota(plan: root["copilot_plan"] as? String, used: used, included: included,
                            remaining: remaining, resetDate: reset)
    }
}

// MARK: - Claude Code, from its own local logs

/// What one assistant message cost, read from a line of Claude Code's
/// `~/.claude/projects/**/*.jsonl` logs.
public struct ClaudeUsageEntry: Equatable, Sendable {
    public let id: String
    public let timestamp: Date
    public let input: Int
    public let output: Int
    public let cacheWrite: Int
    public let cacheRead: Int

    fileprivate var total: Int { input + output + cacheWrite + cacheRead }
}

public enum ClaudeUsageParser {
    /// nil for any line that is not an assistant message with usage figures.
    public static func entry(fromLine line: String) -> ClaudeUsageEntry? {
        guard line.contains("\"usage\""),
              let object = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
              let message = object["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let stamp = object["timestamp"] as? String,
              let date = ISO8601DateFormatter.withFractionalSeconds.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp)
        else { return nil }
        func int(_ key: String) -> Int { (usage[key] as? NSNumber)?.intValue ?? 0 }
        let id = (message["id"] as? String) ?? (object["uuid"] as? String) ?? stamp
        return ClaudeUsageEntry(id: id, timestamp: date, input: int("input_tokens"), output: int("output_tokens"),
                                cacheWrite: int("cache_creation_input_tokens"), cacheRead: int("cache_read_input_tokens"))
    }
}

public struct ClaudeUsageTotals: Equatable, Sendable {
    public var input = 0
    public var output = 0
    public var cacheWrite = 0
    public var cacheRead = 0
    public var messages = 0

    /// Tokens the model actually read fresh or wrote. Cache reads are left out:
    /// they repeat the same context every turn and would drown the real figure.
    public var newTokens: Int { input + output + cacheWrite }
}

public enum ClaudeUsageAggregator {
    /// Sums the entries inside `[start, end)`. A message the log repeats, or
    /// writes again as it streams, counts once, at its largest.
    public static func totals(_ entries: [ClaudeUsageEntry], from start: Date, to end: Date?) -> ClaudeUsageTotals {
        var best: [String: ClaudeUsageEntry] = [:]
        for e in entries where e.timestamp >= start && (end.map { e.timestamp < $0 } ?? true) {
            if let old = best[e.id], old.total >= e.total { continue }
            best[e.id] = e
        }
        var t = ClaudeUsageTotals()
        for e in best.values {
            t.input += e.input; t.output += e.output
            t.cacheWrite += e.cacheWrite; t.cacheRead += e.cacheRead
            t.messages += 1
        }
        return t
    }

    /// Midnight UTC on the first of the month containing `date`.
    public static func monthStartUTC(containing date: Date) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: cal.dateComponents([.year, .month], from: date))!
    }
}

// MARK: - A spending limit the user types in

/// A budget whose "spent" figure the user keeps up to date by hand, because the
/// real balance lives in an account the app cannot read.
public struct SpendBudget: Equatable, Sendable {
    public var spent: Double
    public var limit: Double

    public init(spent: Double, limit: Double) { self.spent = spent; self.limit = limit }

    public var fraction: Double {
        guard limit > 0 else { return 0 }
        return min(max(spent / limit, 0), 1)
    }
}

public enum ResetCountdown {
    /// Whole days from `now` to `reset`, rounded up, never negative.
    public static func days(until reset: Date, from now: Date) -> Int {
        max(Int((reset.timeIntervalSince(now) / 86_400).rounded(.up)), 0)
    }
}

extension ISO8601DateFormatter {
    static let withFractionalSeconds: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

public enum TokenFormat {
    /// 999, 1.3K, 48K, 2.4M, 3.1B: one decimal under ten of a unit, none above.
    public static func compact(_ n: Int) -> String {
        let v = Double(n)
        func f(_ x: Double, _ unit: String) -> String {
            x < 10 ? String(format: "%.1f%@", x, unit) : String(format: "%.0f%@", x, unit)
        }
        if v >= 1_000_000_000 { return f(v / 1_000_000_000, "B") }
        if v >= 1_000_000 { return f(v / 1_000_000, "M") }
        if v >= 1_000 { return f(v / 1_000, "K") }
        return "\(n)"
    }
}

// MARK: - Menu bar

public enum CopilotMenuBarMode: String, CaseIterable, Sendable {
    case percentUsed, creditsLeft
}

/// What the menu bar shows for the Copilot allowance. Core returns only the
/// figure ("87%", "2.5K"); the app adds the words, so they can be translated.
public enum CopilotMenuBar {
    /// nil when there is no quota to show: the menu bar then says it does not know.
    public static func figure(_ quota: CopilotQuota?, mode: CopilotMenuBarMode) -> String? {
        guard let quota else { return nil }
        switch mode {
        case .percentUsed:
            guard quota.included > 0 else { return nil }
            var percent = Int((quota.fractionUsed * 100).rounded())
            // Rounding up to 100 would say "all used" while some is left.
            if percent == 100 && quota.used < quota.included { percent = 99 }
            return "\(percent)%"
        case .creditsLeft:
            return TokenFormat.compact(max(quota.remaining, 0))
        }
    }

    /// Amber from 75% used and red from 90%, the same as the AI Usage bar.
    /// Compared in whole numbers so the boundaries are exact.
    public static func severity(_ quota: CopilotQuota?) -> ThresholdSeverity {
        guard let quota, quota.included > 0 else { return .normal }
        if quota.used * 100 >= quota.included * 90 { return .critical }
        if quota.used * 100 >= quota.included * 75 { return .warning }
        return .normal
    }
}
