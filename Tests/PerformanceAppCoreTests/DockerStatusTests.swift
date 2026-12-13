import Testing
import Foundation
@testable import PerformanceAppCore

@Suite("Docker")
struct DockerStatusTests {
    private func d(_ s: String) -> Data { Data(s.utf8) }

    // MARK: Containers

    private let list = """
    [{"Id":"a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d2e3f4a5b6c7d8e9f0a1b2","Names":["/web"],"Image":"nginx:1.27",
      "ImageID":"sha256:00","Command":"nginx","Created":1700000000,"State":"running","Status":"Up 2 hours"},
     {"Id":"ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff","Names":["/db","/web/db"],"Image":"postgres:16",
      "State":"running","Status":"Up 5 minutes (healthy)"},
     {"Id":"0123456789abcdef","Names":[],"Image":"alpine","State":"running","Status":"Up 1 second"}]
    """

    @Test func readsTheRunningContainers() throws {
        let c = try #require(DockerParser.containers(d(list)))
        #expect(c.count == 3)
        #expect(c[0].id.hasPrefix("a1b2c3"))
        #expect(c[0].name == "web")
        #expect(c[0].image == "nginx:1.27")
        #expect(c[0].status == "Up 2 hours")
        #expect(c[1].name == "db")                 // the first name, without its leading slash
    }

    @Test func aContainerWithoutANameIsKnownByItsShortId() throws {
        let c = try #require(DockerParser.containers(d(list)))
        #expect(c[2].name == "0123456789ab")
    }

    @Test func anEmptyListIsNoContainersNotAnError() {
        #expect(DockerParser.containers(d("[]")) == [])
    }

    @Test func somethingElseIsNotADockerList() {
        #expect(DockerParser.containers(d(#"{"message":"page not found"}"#)) == nil)
        #expect(DockerParser.containers(d("<html>")) == nil)
        #expect(DockerParser.containers(Data()) == nil)
    }

    // MARK: Stats

    private func stats(total: Int, system: Int, cpus: Int? = 4, usage: Int, extra: String) -> Data {
        let online = cpus.map { #","online_cpus":\#($0)"# } ?? ""
        return d(#"{"cpu_stats":{"cpu_usage":{"total_usage":\#(total),"percpu_usage":[1,2]},"system_cpu_usage":\#(system)\#(online)},"memory_stats":{"usage":\#(usage),"stats":{\#(extra)},"limit":8000000000}}"#)
    }

    @Test func readsCPUCountersAndMemoryFromCgroupV2() throws {
        let s = try #require(DockerParser.stats(stats(total: 2_000_000_000, system: 40_000_000_000, usage: 52_428_800,
                                                      extra: #""inactive_file":10485760,"anon":1"#)))
        #expect(s.cpuTotal == 2_000_000_000)
        #expect(s.systemTotal == 40_000_000_000)
        #expect(s.onlineCPUs == 4)
        #expect(s.memoryBytes == 41_943_040)       // usage minus inactive_file
    }

    @Test func memoryOnCgroupV1SubtractsCache() throws {
        let s = try #require(DockerParser.stats(stats(total: 1, system: 2, usage: 10_000_000, extra: #""cache":4000000"#)))
        #expect(s.memoryBytes == 6_000_000)
    }

    @Test func memoryNeverGoesNegative() throws {
        let s = try #require(DockerParser.stats(stats(total: 1, system: 2, usage: 100, extra: #""inactive_file":500"#)))
        #expect(s.memoryBytes == 0)
    }

    @Test func memoryWithNoBreakdownIsTheUsage() throws {
        let s = try #require(DockerParser.stats(stats(total: 1, system: 2, usage: 777, extra: "")))
        #expect(s.memoryBytes == 777)
    }

    @Test func withoutOnlineCPUsItCountsThePerCPUList() throws {
        let s = try #require(DockerParser.stats(stats(total: 1, system: 2, cpus: nil, usage: 1, extra: "")))
        #expect(s.onlineCPUs == 2)
    }

    @Test func notStatsIsNil() {
        #expect(DockerParser.stats(d(#"{"hello":1}"#)) == nil)
        #expect(DockerParser.stats(d("nope")) == nil)
    }

    // MARK: CPU percent

    private func sample(total: Int, system: Int, cpus: Int = 4) -> DockerStatsSample {
        DockerStatsSample(cpuTotal: total, systemTotal: system, onlineCPUs: cpus, memoryBytes: 0)
    }

    @Test func cpuPercentUsesTheChangeBetweenTwoOfOurOwnSamples() {
        // 1 s of CPU in 20 s of system time on 4 cores: (1/20) * 4 * 100 = 20%.
        let p = DockerCPU.percent(previous: sample(total: 1_000_000_000, system: 20_000_000_000),
                                  current: sample(total: 2_000_000_000, system: 40_000_000_000))
        #expect(p == 20)
    }

    @Test func noPreviousSampleMeansNoFigureYet() {
        // one-shot stats carry no usable precpu data, so a first sample says nothing.
        #expect(DockerCPU.percent(previous: nil, current: sample(total: 5, system: 10)) == nil)
    }

    @Test func noSystemTimePassedMeansNoFigure() {
        #expect(DockerCPU.percent(previous: sample(total: 1, system: 100), current: sample(total: 2, system: 100)) == nil)
    }

    @Test func countersThatWentBackwardsMeanTheContainerRestarted() {
        #expect(DockerCPU.percent(previous: sample(total: 900, system: 900), current: sample(total: 10, system: 1000)) == nil)
    }

    @Test func aBusyMultiCoreContainerCanExceed100() {
        let p = DockerCPU.percent(previous: sample(total: 0, system: 0, cpus: 4),
                                  current: sample(total: 10_000_000_000, system: 10_000_000_000, cpus: 4))
        #expect(p == 400)
    }

    // MARK: Sockets

    @Test func socketsAreTriedInTheDocumentedOrder() {
        let paths = DockerEngine.socketCandidates(home: "/Users/me", override: nil)
        #expect(paths == ["/var/run/docker.sock", "/Users/me/.docker/run/docker.sock",
                          "/Users/me/.colima/default/docker.sock", "/Users/me/.orbstack/run/docker.sock"])
    }

    @Test func anOverrideIsTriedFirstAndOnlyWhenNotBlank() {
        #expect(DockerEngine.socketCandidates(home: "/h", override: "/tmp/x.sock").first == "/tmp/x.sock")
        #expect(DockerEngine.socketCandidates(home: "/h", override: "  ").first == "/var/run/docker.sock")
        #expect(DockerEngine.socketCandidates(home: "/h", override: "~/d.sock").first == "/h/d.sock")
    }

    // MARK: HTTP over the socket

    @Test func readsAContentLengthResponse() throws {
        let raw = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nOK"
        let r = try #require(DockerHTTP.parse(d(raw)))
        #expect(r.status == 200)
        #expect(String(decoding: r.body, as: UTF8.self) == "OK")
    }

    @Test func readsAChunkedResponse() throws {
        let raw = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6;ext=1\r\n world\r\n0\r\n\r\n"
        let r = try #require(DockerHTTP.parse(d(raw)))
        #expect(String(decoding: r.body, as: UTF8.self) == "hello world")
    }

    @Test func headerNamesAreCaseInsensitive() throws {
        let raw = "HTTP/1.1 200 OK\r\ntransfer-encoding: Chunked\r\n\r\n3\r\nabc\r\n0\r\n\r\n"
        #expect(String(decoding: try #require(DockerHTTP.parse(d(raw))).body, as: UTF8.self) == "abc")
    }

    @Test func aBodyWithNoLengthRunsToTheEnd() throws {
        let raw = "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n[{\"a\":1}]"
        #expect(String(decoding: try #require(DockerHTTP.parse(d(raw))).body, as: UTF8.self) == "[{\"a\":1}]")
    }

    @Test func aNon200StatusIsReported() throws {
        let raw = "HTTP/1.1 404 Not Found\r\nContent-Length: 9\r\n\r\nnot found"
        #expect(try #require(DockerHTTP.parse(d(raw))).status == 404)
    }

    @Test func aTruncatedResponseIsNotAnswerEnoughToUse() {
        #expect(DockerHTTP.parse(d("HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nshort")) == nil)
        #expect(DockerHTTP.parse(d("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhel")) == nil)
        #expect(DockerHTTP.parse(d("garbage")) == nil)
        #expect(DockerHTTP.parse(Data()) == nil)
    }
}
