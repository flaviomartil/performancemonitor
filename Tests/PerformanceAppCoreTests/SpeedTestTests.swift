import Testing
import Foundation
@testable import PerformanceAppCore

@Suite("SpeedTest")
struct SpeedTestTests {

    /// What `networkQuality -c` prints, cut down to the keys we read.
    private let sample = """
    { "base_rtt" : 69.27, "dl_throughput" : 98999744, "ul_throughput" : 12339275,
      "responsiveness" : 183.5, "interface_name" : "en0", "other": { "x": 1 } }
    """

    @Test func parsesThroughputLatencyAndResponsiveness() throws {
        let r = try #require(SpeedTestParser.parse(Data(sample.utf8)))
        #expect(r.downloadBitsPerSecond == 98_999_744)
        #expect(r.uploadBitsPerSecond == 12_339_275)
        #expect(abs(r.baseLatencyMs - 69.27) < 0.001)
        #expect(abs(r.responsivenessRPM - 183.5) < 0.001)
        #expect(r.interface == "en0")
    }

    @Test func outputWithoutThroughputIsNotAResult() {
        #expect(SpeedTestParser.parse(Data(#"{"base_rtt": 20}"#.utf8)) == nil)
    }

    @Test func garbageIsNotAResult() {
        #expect(SpeedTestParser.parse(Data("not json".utf8)) == nil)
        #expect(SpeedTestParser.parse(Data()) == nil)
    }

    @Test func aMissingUploadReadsAsZeroNotAFailure() throws {
        let r = try #require(SpeedTestParser.parse(Data(#"{"dl_throughput": 5000000}"#.utf8)))
        #expect(r.uploadBitsPerSecond == 0)
    }

    @Test func responsivenessIsRatedTheWayAppleDoes() {
        #expect(SpeedTestResult.rating(forRPM: 150) == .low)
        #expect(SpeedTestResult.rating(forRPM: 200) == .medium)
        #expect(SpeedTestResult.rating(forRPM: 999) == .medium)
        #expect(SpeedTestResult.rating(forRPM: 1000) == .high)
    }

    @Test func throughputIsShownInMegabitsWithSensiblePrecision() {
        #expect(SpeedTestResult.formatMbps(98_999_744) == "99 Mbps")
        #expect(SpeedTestResult.formatMbps(4_260_000) == "4.3 Mbps")
        #expect(SpeedTestResult.formatMbps(0) == "0 Mbps")
    }

    @Test func gigabitSpeedsSwitchUnit() {
        #expect(SpeedTestResult.formatMbps(1_200_000_000) == "1.2 Gbps")
    }
}

@Suite("SpeedGaugeScale")
struct SpeedGaugeScaleTests {

    @Test func theScaleRoundsUpToAReadableCeiling() {
        #expect(SpeedGaugeScale.ceiling(forMbps: 0) == 10)
        #expect(SpeedGaugeScale.ceiling(forMbps: 9) == 10)
        #expect(SpeedGaugeScale.ceiling(forMbps: 11) == 25)
        #expect(SpeedGaugeScale.ceiling(forMbps: 99) == 100)
        #expect(SpeedGaugeScale.ceiling(forMbps: 101) == 250)
        #expect(SpeedGaugeScale.ceiling(forMbps: 940) == 1000)
    }

    @Test func aValueExactlyOnACeilingStaysOnIt() {
        #expect(SpeedGaugeScale.ceiling(forMbps: 100) == 100)
    }

    @Test func beyondTheTopStepTheScaleKeepsGrowing() {
        #expect(SpeedGaugeScale.ceiling(forMbps: 12_000) == 25_000)
    }

    @Test func kilobytesPerSecondBecomeMegabitsPerSecond() {
        #expect(SpeedGaugeScale.megabits(fromKBps: 12_500) == 100)
        #expect(SpeedGaugeScale.megabits(fromKBps: 0) == 0)
    }

    @Test func fractionIsClampedToTheDial() {
        #expect(SpeedGaugeScale.fraction(mbps: 50, ceiling: 100) == 0.5)
        #expect(SpeedGaugeScale.fraction(mbps: 500, ceiling: 100) == 1)
        #expect(SpeedGaugeScale.fraction(mbps: -3, ceiling: 100) == 0)
    }
}

@Suite("SpeedTestHistory")
struct SpeedTestHistoryTests {
    private func result(_ mbps: Double, interface: String? = "en0") -> SpeedTestResult {
        SpeedTestResult(downloadBitsPerSecond: mbps * 1_000_000, uploadBitsPerSecond: mbps * 500_000,
                        baseLatencyMs: 12, responsivenessRPM: 900, interface: interface)
    }
    private func at(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(n) * 60) }

    @Test func startsEmpty() {
        let h = SpeedTestHistory()
        #expect(h.entries.isEmpty)
        #expect(h.downloadSeriesMbps().isEmpty)
        #expect(h.recent(3).isEmpty)
    }

    @Test func newestComesFirst() {
        var h = SpeedTestHistory()
        h.add(result(10), at: at(1)); h.add(result(20), at: at(2)); h.add(result(30), at: at(3))
        #expect(h.entries.map(\.date) == [at(3), at(2), at(1)])
        #expect(h.recent(2).map(\.date) == [at(3), at(2)])
    }

    @Test func keepsOnlyTheLastThirty() {
        var h = SpeedTestHistory()
        for i in 1...35 { h.add(result(Double(i)), at: at(i)) }
        #expect(h.entries.count == 30)
        #expect(h.entries.first?.date == at(35))
        #expect(h.entries.last?.date == at(6))      // runs 1 to 5 were trimmed
    }

    @Test func theChartSeriesIsOldestFirstInMbps() {
        var h = SpeedTestHistory()
        h.add(result(10), at: at(1)); h.add(result(40), at: at(2)); h.add(result(25), at: at(3))
        #expect(h.downloadSeriesMbps() == [10, 40, 25])
    }

    @Test func theInterfaceNameIsNotKept() {
        var h = SpeedTestHistory()
        h.add(result(10, interface: "en0"), at: at(1))
        #expect(h.entries[0].result.interface == nil)
    }

    @Test func clearEmptiesIt() {
        var h = SpeedTestHistory()
        h.add(result(10), at: at(1))
        h.clear()
        #expect(h.entries.isEmpty)
    }

    @Test func roundTripsThroughJSON() throws {
        var h = SpeedTestHistory()
        h.add(result(10), at: at(1)); h.add(result(20), at: at(2))
        let back = SpeedTestHistory.decode(try #require(h.encoded()))
        #expect(back == h)
    }

    @Test func decodingToleratesUnknownKeysAndAMissingInterface() {
        let json = #"{"entries":[{"date":1800000000,"result":{"downloadBitsPerSecond":5000000,"uploadBitsPerSecond":1000000,"baseLatencyMs":9,"responsivenessRPM":300,"futureField":true},"another":1}],"version":2}"#
        let h = SpeedTestHistory.decode(Data(json.utf8))
        #expect(h.entries.count == 1)
        #expect(h.entries[0].result.interface == nil)
        #expect(h.entries[0].result.downloadBitsPerSecond == 5_000_000)
    }

    @Test func garbageDecodesToEmptyRatherThanFailing() {
        #expect(SpeedTestHistory.decode(Data("not json".utf8)).entries.isEmpty)
        #expect(SpeedTestHistory.decode(Data()).entries.isEmpty)
    }

    @Test func anOverlongStoredListIsTrimmedOnLoad() throws {
        // A file written by a build that kept more.
        let entries = (1...40).map { SpeedTestEntry(result: result(Double($0), interface: nil), date: at(41 - $0)) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(["entries": entries])
        #expect(SpeedTestHistory.decode(data).entries.count == 30)
    }
}
