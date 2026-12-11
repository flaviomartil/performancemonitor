import Testing
@testable import PerformanceAppCore

@Suite("ViewerGate")
struct ViewerGateTests {

    @Test func nothingIsVisibleToStartWith() {
        let gate = ViewerGate<String>()
        #expect(!gate.isVisible("cpu"))
    }

    @Test func aFirstViewerMakesItVisibleAndReportsTheChange() {
        var gate = ViewerGate<String>()
        let c1 = gate.set(true, item: "cpu", source: .detail)
        #expect(c1)
        #expect(gate.isVisible("cpu"))
    }

    @Test func settingTheSameThingTwiceReportsNothingTheSecondTime() {
        var gate = ViewerGate<String>()
        _ = gate.set(true, item: "cpu", source: .detail)
        let c2 = gate.set(true, item: "cpu", source: .detail)
        #expect(!c2)
        let c3 = gate.set(false, item: "cpu", source: .detail)
        #expect(c3)
        let c4 = gate.set(false, item: "cpu", source: .detail)
        #expect(!c4)
    }

    @Test func aSecondSourceKeepsItVisibleWhenTheFirstLeaves() {
        var gate = ViewerGate<String>()
        _ = gate.set(true, item: "cpu", source: .detail)
        // Already visible, so a second viewer is not a change.
        let c5 = gate.set(true, item: "cpu", source: .dashboard)
        #expect(!c5)
        // The detail window closes; the dashboard still needs the samplers.
        let c6 = gate.set(false, item: "cpu", source: .detail)
        #expect(!c6)
        #expect(gate.isVisible("cpu"))
        // Only when the last viewer leaves does it stop.
        let c7 = gate.set(false, item: "cpu", source: .dashboard)
        #expect(c7)
        #expect(!gate.isVisible("cpu"))
    }

    @Test func itemsAreIndependent() {
        var gate = ViewerGate<String>()
        _ = gate.set(true, item: "cpu", source: .dashboard)
        #expect(!gate.isVisible("memory"))
        let c8 = gate.set(true, item: "memory", source: .detail)
        #expect(c8)
        _ = gate.set(false, item: "cpu", source: .dashboard)
        #expect(gate.isVisible("memory"))
    }

    @Test func removingAViewerThatWasNeverThereChangesNothing() {
        var gate = ViewerGate<String>()
        let c9 = gate.set(false, item: "cpu", source: .dashboard)
        #expect(!c9)
        _ = gate.set(true, item: "cpu", source: .detail)
        let c10 = gate.set(false, item: "cpu", source: .dashboard)
        #expect(!c10)
        #expect(gate.isVisible("cpu"))
    }

    @Test func aSourceCanBeAskedAboutOnItsOwn() {
        var gate = ViewerGate<String>()
        _ = gate.set(true, item: "network", source: .dashboard)
        #expect(gate.isVisible("network"))
        #expect(gate.isVisible("network", source: .dashboard))
        // The dashboard is looking, but no detail window is: work only a detail
        // window shows (per-process rates, listening ports) has no reason to run.
        #expect(!gate.isVisible("network", source: .detail))
    }

    @Test func aDetailWindowOpeningUnderTheDashboardIsVisibleToItsOwnSource() {
        var gate = ViewerGate<String>()
        _ = gate.set(true, item: "network", source: .dashboard)
        let overall = gate.set(true, item: "network", source: .detail)
        #expect(!overall)   // already visible overall: no shared work to start
        #expect(gate.isVisible("network", source: .detail))
    }
}
