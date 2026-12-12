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
