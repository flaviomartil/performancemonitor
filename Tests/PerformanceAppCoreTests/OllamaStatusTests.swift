import Testing
import Foundation
@testable import PerformanceAppCore

@Suite("OllamaStatus")
struct OllamaStatusTests {

    private func d(_ s: String) -> Data { Data(s.utf8) }

    @Test func versionIsReadFromTheVersionEndpoint() {
        #expect(OllamaParser.version(d(#"{"version":"0.5.7"}"#)) == "0.5.7")
        #expect(OllamaParser.version(d("<html>")) == nil)
        #expect(OllamaParser.version(d(#"{"other":1}"#)) == nil)
    }

    private let ps = """
    { "models": [
      { "name": "llama3.2:3b", "model": "llama3.2:3b", "size": 4000000000, "size_vram": 4000000000,
        "expires_at": "2026-12-12T20:30:00.5-06:00",
        "details": { "parameter_size": "3.2B", "quantization_level": "Q4_K_M" } },
      { "name": "qwen2.5:14b", "size": 10000000000, "size_vram": 2500000000,
        "details": { "parameter_size": "14.8B" } } ] }
    """

    @Test func loadedModelsListNameSizeAndDetails() throws {
        let models = try #require(OllamaParser.loadedModels(d(ps)))
        #expect(models.count == 2)
        #expect(models[0].name == "llama3.2:3b")
        #expect(models[0].sizeBytes == 4_000_000_000)
        #expect(models[0].parameterSize == "3.2B")
        #expect(models[0].quantization == "Q4_K_M")
        #expect(models[0].expiresAt != nil)
        #expect(models[1].quantization == nil)
        #expect(models[1].expiresAt == nil)
    }

    @Test func gpuShareIsTheFractionHeldInVideoMemory() throws {
        let models = try #require(OllamaParser.loadedModels(d(ps)))
        #expect(models[0].gpuFraction == 1)
        #expect(models[1].gpuFraction == 0.25)
    }

    @Test func nothingLoadedIsAnEmptyListNotAFailure() {
        #expect(OllamaParser.loadedModels(d(#"{"models":[]}"#))?.isEmpty == true)
        #expect(OllamaParser.loadedModels(d("nope")) == nil)
    }

    @Test func installedModelsAreCountedAndTheirSizesAdded() throws {
        let tags = #"{"models":[{"name":"a","size":1000},{"name":"b","size":2500}]}"#
        let i = try #require(OllamaParser.installed(d(tags)))
        #expect(i.count == 2)
        #expect(i.totalBytes == 3500)
        #expect(OllamaParser.installed(d("nope")) == nil)
    }

    @Test func unloadTimeReadsAsMinutesLeft() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(OllamaLoadedModel.unloadText(expiresAt: now.addingTimeInterval(4 * 60 + 20), now: now) == "unloads in 5 min")
        #expect(OllamaLoadedModel.unloadText(expiresAt: now.addingTimeInterval(30), now: now) == "unloads in under a minute")
        #expect(OllamaLoadedModel.unloadText(expiresAt: now.addingTimeInterval(-5), now: now) == "unloading")
        #expect(OllamaLoadedModel.unloadText(expiresAt: nil, now: now) == nil)
    }

    @Test func aFarFutureExpiryMeansStaysLoaded() {
        // Ollama reports "keep forever" as a date years away.
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(OllamaLoadedModel.unloadText(expiresAt: now.addingTimeInterval(86_400 * 365 * 5), now: now) == "stays loaded")
    }

    @Test func baseURLIsBuiltFromHostAndPort() {
        #expect(OllamaParser.baseURL(host: "127.0.0.1", port: 11434)?.absoluteString == "http://127.0.0.1:11434")
        #expect(OllamaParser.baseURL(host: " localhost ", port: 8080)?.absoluteString == "http://localhost:8080")
        #expect(OllamaParser.baseURL(host: "", port: 11434) == nil)
        #expect(OllamaParser.baseURL(host: "a b", port: 11434) == nil)
        #expect(OllamaParser.baseURL(host: "localhost", port: 0) == nil)
    }
}
