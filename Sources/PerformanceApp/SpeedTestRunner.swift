import Foundation
import PerformanceAppCore

/// Runs macOS's own `networkQuality` tool, once, when asked. Nothing here ever
/// starts a test by itself: the only entry point is `run()`, called from the
/// dashboard tile's button.
@MainActor
final class SpeedTestRunner: ObservableObject {
    enum State: Equatable {
        case idle
        case running(since: Date)
        case finished(SpeedTestResult, Date)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    /// The last few results, kept between launches. Only ever added to by a test
    /// the user ran; nothing here schedules one.
    @Published private(set) var history: SpeedTestHistory

    private static let historyKey = "speedtest.history"

    init() {
        history = UserDefaults.standard.data(forKey: Self.historyKey).map(SpeedTestHistory.decode) ?? SpeedTestHistory()
    }

    func clearHistory() {
        history.clear()
        UserDefaults.standard.removeObject(forKey: Self.historyKey)
    }

    private func remember(_ result: SpeedTestResult, at date: Date) {
        history.add(result, at: date)
        UserDefaults.standard.set(history.encoded(), forKey: Self.historyKey)
    }

    /// Longest a run may take. The tool normally finishes sooner.
    fileprivate static let maximumSeconds = 25

    private var process: Process?
    private var cancelled = false

    var isRunning: Bool { if case .running = state { return true } else { return false } }

    /// Longest a run may take, for a progress bar.
    static var duration: TimeInterval { TimeInterval(maximumSeconds) }

    func run() {
        guard !isRunning else { return }
        cancelled = false
        state = .running(since: Date())

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        proc.arguments = ["-c", "-M", String(Self.maximumSeconds)]
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        process = proc

        Task.detached(priority: .utility) { [weak self] in
            var data = Data()
            var launchError: Error?
            do {
                try proc.run()
                // Read before waiting so a full pipe can never stall the tool.
                data = out.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
            } catch {
                launchError = error
            }
            let status = launchError == nil ? proc.terminationStatus : -1
            await self?.finish(data: data, status: status)
        }
    }

    func cancel() {
        guard isRunning else { return }
        cancelled = true
        process?.terminate()
    }

    private func finish(data: Data, status: Int32) {
        process = nil
        if cancelled {
            state = .idle
        } else if let result = SpeedTestParser.parse(data) {
            let now = Date()
            remember(result, at: now)
            state = .finished(result, now)
        } else {
            state = .failed(status == 0
                ? String(localized: "The test finished without a result.")
                : String(localized: "The test could not run. Check your connection and try again."))
        }
    }
}
