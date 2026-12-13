import Testing
@testable import PerformanceAppCore

@Suite("PublicIPDisplay")
struct PublicIPDisplayTests {

    @Test func disabledShowsOff() {
        #expect(PublicIPDisplay.status(enabled: false, ip: nil) == .off)
        #expect(PublicIPDisplay.status(enabled: false, ip: "1.2.3.4") == .off)
    }

    @Test func enabledWithoutValueShowsLoading() {
        #expect(PublicIPDisplay.status(enabled: true, ip: nil) == .loading)
        #expect(PublicIPDisplay.status(enabled: true, ip: "") == .loading)
    }

    @Test func enabledWithValueShowsValue() {
        #expect(PublicIPDisplay.status(enabled: true, ip: "203.0.113.9") == .value("203.0.113.9"))
    }
}
