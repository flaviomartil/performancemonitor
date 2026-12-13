import Testing
import Foundation
@testable import PerformanceAppCore

@Suite struct ProviderAlertDeciderTests {
    @Test func oneBadPollDoesNotAlert() {
        var d = ProviderAlertDecider()
        do { let r = d.observe(.outage); #expect(r == nil) }
    }

    @Test func twoConsecutiveBadPollsAlertOnce() {
        var d = ProviderAlertDecider()
        _ = d.observe(.outage)
        do { let r = d.observe(.outage); #expect(r == .worsened(.outage)) }
        do { let r = d.observe(.outage); #expect(r == nil) }
        do { let r = d.observe(.outage); #expect(r == nil) }
    }

    @Test func aFlapIsIgnored() {
        var d = ProviderAlertDecider()
        _ = d.observe(.outage)
        do { let r = d.observe(.operational); #expect(r == nil) }
        do { let r = d.observe(.outage); #expect(r == nil) }
    }

    @Test func unavailableNeverAlertsAndIsNotAnOutage() {
        var d = ProviderAlertDecider()
        for _ in 0..<5 { do { let r = d.observe(nil); #expect(r == nil) } }
        do { let r = d.observe(.operational); #expect(r == nil) }
    }

    @Test func unavailableBetweenBadPollsDoesNotBreakTheStreak() {
        var d = ProviderAlertDecider()
        _ = d.observe(.degraded)
        do { let r = d.observe(nil); #expect(r == nil) }
        do { let r = d.observe(.degraded); #expect(r == .worsened(.degraded)) }
    }

    @Test func escalationFromDegradedToOutageAlerts() {
        var d = ProviderAlertDecider()
        _ = d.observe(.degraded); _ = d.observe(.degraded)
        _ = d.observe(.outage)
        do { let r = d.observe(.outage); #expect(r == .worsened(.outage)) }
    }

    @Test func easingFromOutageToDegradedIsQuietThenRecoveryIsReported() {
        var d = ProviderAlertDecider()
        _ = d.observe(.outage); _ = d.observe(.outage)
        _ = d.observe(.degraded)
        do { let r = d.observe(.degraded); #expect(r == nil) }
        _ = d.observe(.operational)
        do { let r = d.observe(.operational); #expect(r == .recovered) }
    }

    @Test func recoveryNeedsTwoPollsAndOnlyFollowsAnAlert() {
        var d = ProviderAlertDecider()
        _ = d.observe(.outage); _ = d.observe(.outage)
        do { let r = d.observe(.operational); #expect(r == nil) }
        do { let r = d.observe(.operational); #expect(r == .recovered) }
        do { let r = d.observe(.operational); #expect(r == nil) }
    }

    @Test func resetForgetsEverything() {
        var d = ProviderAlertDecider()
        _ = d.observe(.outage); _ = d.observe(.outage)
        d.reset()
        do { let r = d.observe(.operational); #expect(r == nil) }
        do { let r = d.observe(.operational); #expect(r == nil) }
    }
}

@Suite struct CopilotCreditAlertDeciderTests {
    let reset = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func belowTheThresholdDoesNotAlert() {
        var d = CopilotCreditAlertDecider()
        do { let r = d.observe(used: 89, included: 100, thresholdPercent: 90, resetDate: reset); #expect(!r) }
    }

    @Test func exactlyAtTheThresholdAlerts() {
        var d = CopilotCreditAlertDecider()
        do { let r = d.observe(used: 90, included: 100, thresholdPercent: 90, resetDate: reset); #expect(r) }
    }

    @Test func boundaryIsExactForAwkwardAllowances() {
        var d = CopilotCreditAlertDecider()
        // 90% of 300 is 270 exactly; 269 must not fire.
        do { let r = d.observe(used: 269, included: 300, thresholdPercent: 90, resetDate: reset); #expect(!r) }
        do { let r = d.observe(used: 270, included: 300, thresholdPercent: 90, resetDate: reset); #expect(r) }
    }

    @Test func alertsOncePerPeriod() {
        var d = CopilotCreditAlertDecider()
        do { let r = d.observe(used: 95, included: 100, thresholdPercent: 90, resetDate: reset); #expect(r) }
        do { let r = d.observe(used: 96, included: 100, thresholdPercent: 90, resetDate: reset); #expect(!r) }
        do { let r = d.observe(used: 100, included: 100, thresholdPercent: 90, resetDate: reset); #expect(!r) }
    }

    @Test func aNewResetDateAllowsTheNextAlert() {
        var d = CopilotCreditAlertDecider()
        _ = d.observe(used: 95, included: 100, thresholdPercent: 90, resetDate: reset)
        let next = reset.addingTimeInterval(30 * 86_400)
        do { let r = d.observe(used: 5, included: 100, thresholdPercent: 90, resetDate: next); #expect(!r) }
        do { let r = d.observe(used: 92, included: 100, thresholdPercent: 90, resetDate: next); #expect(r) }
    }

    @Test func fallingBelowAndCrossingAgainAlertsAgain() {
        var d = CopilotCreditAlertDecider()
        _ = d.observe(used: 95, included: 100, thresholdPercent: 90, resetDate: reset)
        do { let r = d.observe(used: 50, included: 100, thresholdPercent: 90, resetDate: reset); #expect(!r) }
        do { let r = d.observe(used: 91, included: 100, thresholdPercent: 90, resetDate: reset); #expect(r) }
    }

    @Test func worksWithoutAResetDate() {
        var d = CopilotCreditAlertDecider()
        do { let r = d.observe(used: 95, included: 100, thresholdPercent: 90, resetDate: nil); #expect(r) }
        do { let r = d.observe(used: 96, included: 100, thresholdPercent: 90, resetDate: nil); #expect(!r) }
    }

    @Test func noAllowanceNeverAlerts() {
        var d = CopilotCreditAlertDecider()
        do { let r = d.observe(used: 0, included: 0, thresholdPercent: 90, resetDate: reset); #expect(!r) }
    }
}

@Suite struct OllamaAlertDeciderTests {
    @Test func neverSeenRunningNeverAlerts() {
        var d = OllamaAlertDecider()
        for _ in 0..<5 { do { let r = d.observe(running: false); #expect(!r) } }
    }

    @Test func oneMissDoesNotAlert() {
        var d = OllamaAlertDecider()
        _ = d.observe(running: true)
        do { let r = d.observe(running: false); #expect(!r) }
        do { let r = d.observe(running: true); #expect(!r) }
        do { let r = d.observe(running: false); #expect(!r) }
    }

    @Test func twoMissesAfterRunningAlertOnce() {
        var d = OllamaAlertDecider()
        _ = d.observe(running: true)
        _ = d.observe(running: false)
        do { let r = d.observe(running: false); #expect(r) }
        do { let r = d.observe(running: false); #expect(!r) }
    }

    @Test func alertsAgainAfterItCameBackAndStoppedAgain() {
        var d = OllamaAlertDecider()
        _ = d.observe(running: true)
        _ = d.observe(running: false); _ = d.observe(running: false)
        _ = d.observe(running: true)
        _ = d.observe(running: false)
        do { let r = d.observe(running: false); #expect(r) }
    }

    @Test func resetForgetsThatItWasRunning() {
        var d = OllamaAlertDecider()
        _ = d.observe(running: true)
        d.reset()
        _ = d.observe(running: false)
        do { let r = d.observe(running: false); #expect(!r) }
    }
}
