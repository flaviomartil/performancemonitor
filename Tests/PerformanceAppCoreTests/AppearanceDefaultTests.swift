import Testing
@testable import PerformanceAppCore

@Suite("AppearanceDefault")
struct AppearanceDefaultTests {

    @Test func aFreshInstallStartsDark() {
        #expect(AppearanceDefault.startsDark(hasStoredChoice: false, isExistingUser: false))
    }

    @Test func anExistingUserWhoNeverChoseKeepsTheSystemAppearance() {
        #expect(!AppearanceDefault.startsDark(hasStoredChoice: false, isExistingUser: true))
    }

    @Test func aStoredChoiceIsNeverOverridden() {
        #expect(!AppearanceDefault.startsDark(hasStoredChoice: true, isExistingUser: false))
        #expect(!AppearanceDefault.startsDark(hasStoredChoice: true, isExistingUser: true))
    }
}
