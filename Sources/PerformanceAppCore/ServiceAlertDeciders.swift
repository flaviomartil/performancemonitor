import Foundation

// Decide when the Services, AI Usage and Ollama tiles should send a
// notification. Each decider sees one observation per poll and answers whether
// to notify now; none of them touches the network, a clock or UserNotifications.

/// What a provider's health did, once it has held for two polls in a row.
public enum ProviderTransition: Equatable, Sendable {
    case worsened(ServiceHealth)
    case recovered
}

/// One provider. A new health level must be seen on two consecutive polls
/// before it counts, so a single bad fetch cannot raise an alert. A poll that
/// could not read the feed (`nil`) says nothing about the provider: it is not an
/// outage, and it neither extends nor breaks a streak.
public struct ProviderAlertDecider: Sendable {
    private var confirmed: ServiceHealth = .operational
    private var candidate: ServiceHealth?
    private var streak = 0

    public init() {}

    public mutating func observe(_ health: ServiceHealth?) -> ProviderTransition? {
        guard let health else { return nil }
        guard health != confirmed else {
            candidate = nil
            streak = 0
            return nil
        }
        if health == candidate { streak += 1 } else { candidate = health; streak = 1 }
        guard streak >= 2 else { return nil }

        let previous = confirmed
        confirmed = health
        candidate = nil
        streak = 0
        if health > previous { return .worsened(health) }
        return health == .operational ? .recovered : nil
    }

    public mutating func reset() { self = ProviderAlertDecider() }
}

/// Copilot credits. Alerts once when usage reaches the threshold, and arms again
/// when the allowance resets or usage drops back under the threshold.
public struct CopilotCreditAlertDecider: Sendable {
    private var period: Date?
    private var alerted = false

    public init() {}

    public mutating func observe(used: Int, included: Int, thresholdPercent: Int, resetDate: Date?) -> Bool {
        if resetDate != period {
            period = resetDate
            alerted = false
        }
        // Integer arithmetic, so 270 of 300 is exactly 90%.
        guard included > 0, used * 100 >= thresholdPercent * included else {
            alerted = false
            return false
        }
        guard !alerted else { return false }
        alerted = true
        return true
    }

    public mutating func reset() { self = CopilotCreditAlertDecider() }
}

/// A local Ollama server. Alerts when it stops answering after having been seen
/// running, on the second miss in a row. Never alerts for a server that was not
/// running to begin with.
public struct OllamaAlertDecider: Sendable {
    private var seenRunning = false
    private var misses = 0
    private var alerted = false

    public init() {}

    public mutating func observe(running: Bool) -> Bool {
        if running {
            seenRunning = true
            misses = 0
            alerted = false
            return false
        }
        guard seenRunning, !alerted else { return false }
        misses += 1
        guard misses >= 2 else { return false }
        alerted = true
        return true
    }

    public mutating func reset() { self = OllamaAlertDecider() }
}
