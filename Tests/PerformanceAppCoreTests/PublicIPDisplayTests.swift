import Testing
@testable import PerformanceAppCore

@Suite("PublicIPDisplay")
struct PublicIPDisplayTests {
    @Test func aSwitchedOffLookupReadsOffNotLookingUp() {
        #expect(PublicIPDisplay.state(lookupEnabled: false, address: nil) == .off)
    }

    @Test func offWinsEvenIfAnOldAddressIsStillAround() {
        #expect(PublicIPDisplay.state(lookupEnabled: false, address: "1.2.3.4") == .off)
    }

    @Test func enabledWithNoAnswerYetIsLookingUp() {
        #expect(PublicIPDisplay.state(lookupEnabled: true, address: nil) == .lookingUp)
        #expect(PublicIPDisplay.state(lookupEnabled: true, address: "") == .lookingUp)
    }

    @Test func enabledWithAnAddressShowsIt() {
        #expect(PublicIPDisplay.state(lookupEnabled: true, address: "203.0.113.7") == .address("203.0.113.7"))
    }
}
