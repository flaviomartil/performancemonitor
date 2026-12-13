import Testing
@testable import PerformanceAppCore

@Suite("TempSeverityMapper")
struct TempSeverityTests {

    @Test func cpuThresholds() {
        #expect(TempSeverityMapper.severity(celsius: 59, category: "CPU") == .normal)
        #expect(TempSeverityMapper.severity(celsius: 60, category: "CPU") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 74, category: "CPU") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 75, category: "CPU") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 89, category: "CPU") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 90, category: "CPU") == .critical)
    }

    @Test func gpuThresholdsMatchCPUForAppleSilicon() {
        // GPU and CPU share the Apple Silicon die/thermal envelope, so the same
        // thresholds are used intentionally. Keep explicit GPU coverage so this
        // does not regress to an unintended default bucket.
        #expect(TempSeverityMapper.severity(celsius: 59, category: "GPU") == .normal)
        #expect(TempSeverityMapper.severity(celsius: 60, category: "GPU") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 74, category: "GPU") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 75, category: "GPU") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 89, category: "GPU") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 90, category: "GPU") == .critical)
    }

    @Test func batteryThresholdsAreStricter() {
        #expect(TempSeverityMapper.severity(celsius: 34, category: "Battery") == .normal)
        #expect(TempSeverityMapper.severity(celsius: 35, category: "Battery") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 44, category: "Battery") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 45, category: "Battery") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 54, category: "Battery") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 55, category: "Battery") == .critical)
    }

    @Test func unknownCategoryFallsBackToDefaultThresholds() {
        #expect(TempSeverityMapper.severity(celsius: 39, category: "Storage") == .normal)
        #expect(TempSeverityMapper.severity(celsius: 40, category: "Storage") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 54, category: "Storage") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 55, category: "Storage") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 69, category: "Storage") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 70, category: "Storage") == .critical)
    }

    @Test func emptyCategoryUsesDefaultThresholds() {
        #expect(TempSeverityMapper.severity(celsius: 0, category: "") == .normal)
    }
}

@Suite("TempSeverity categories")
struct TempSeverityCategoryTests {
    @Test func aBatteryReadingIsJudgedBySTheBatteryScaleNotTheCPUOne() {
        // 40 C is unremarkable for a CPU but warm for a battery: a tile that
        // colours every sensor with the CPU scale shows the battery green too long.
        #expect(TempSeverityMapper.severity(celsius: 40, category: "CPU") == .normal)
        #expect(TempSeverityMapper.severity(celsius: 40, category: "Battery") == .warning)
        #expect(TempSeverityMapper.severity(celsius: 50, category: "Battery") == .elevated)
        #expect(TempSeverityMapper.severity(celsius: 50, category: "CPU") == .normal)
    }

    @Test func theGPUSharesTheCPUScale() {
        for celsius in stride(from: 20.0, through: 100.0, by: 5.0) {
            #expect(TempSeverityMapper.severity(celsius: celsius, category: "GPU")
                    == TempSeverityMapper.severity(celsius: celsius, category: "CPU"))
        }
    }
}
