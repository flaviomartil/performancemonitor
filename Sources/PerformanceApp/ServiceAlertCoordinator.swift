import Foundation
import Combine
import PerformanceAppCore

/// Sends the notifications for the Services, AI Usage and Ollama tiles.
///
/// Those monitors normally only run while their tile is on screen, which is no
/// use for an alert. Each alert here is opt-in (Settings → Alerts, off by
/// default), and turning one on starts that one monitor's background polling;
/// turning it off, or switching all alerts off, stops it again. With every
/// toggle off nothing is requested while the dashboard is closed.
///
/// Whether to notify is decided by the pure deciders in `PerformanceAppCore`;
/// this class only wires them to the monitors and to `AlertService`.
@MainActor
final class ServiceAlertCoordinator {
    private let alerts: AlertService
    private let services: ServiceStatusMonitor
    private let ai: AIUsageMonitor
    private let ollama: OllamaMonitor
    private var cancellables = Set<AnyCancellable>()

    private var outageOn = false
    private var copilotOn = false
    private var ollamaOn = false

    private var providerDeciders: [String: ProviderAlertDecider] = [:]
    private var copilotDecider = CopilotCreditAlertDecider()
    private var ollamaDecider = OllamaAlertDecider()

    init(alerts: AlertService, services: ServiceStatusMonitor, ai: AIUsageMonitor, ollama: OllamaMonitor) {
        self.alerts = alerts
        self.services = services
        self.ai = ai
        self.ollama = ollama

        // Switches: start or stop the monitor's own background polling.
        follow(alerts.$serviceOutageAlerts) { [weak self] on in
            guard let self else { return }
            outageOn = on
            providerDeciders = [:]
            on ? services.startBackgroundPolling() : services.stopBackgroundPolling()
        }
        follow(alerts.$copilotCreditAlerts) { [weak self] on in
            guard let self else { return }
            copilotOn = on
            copilotDecider.reset()
            on ? ai.startBackgroundPolling() : ai.stopBackgroundPolling()
        }
        follow(alerts.$ollamaStoppedAlerts) { [weak self] on in
            guard let self else { return }
            ollamaOn = on
            ollamaDecider.reset()
            on ? ollama.startBackgroundPolling() : ollama.stopBackgroundPolling()
        }

        // Readings: one observation per poll, whoever made the poll.
        services.$readings.sink { [weak self] in self?.observe(readings: $0) }.store(in: &cancellables)
        ai.$copilot.sink { [weak self] in self?.observe(copilot: $0) }.store(in: &cancellables)
        ollama.$state.sink { [weak self] in self?.observe(ollama: $0) }.store(in: &cancellables)
    }

    /// A toggle counts only while the master "enable all alerts" switch is on.
    private func follow(_ toggle: Published<Bool>.Publisher, _ apply: @escaping (Bool) -> Void) {
        toggle.combineLatest(alerts.$allAlertsEnabled) { $0 && $1 }
            .removeDuplicates()
            .sink(receiveValue: apply)
            .store(in: &cancellables)
    }

    // MARK: Providers

    private func observe(readings: [String: ServiceStatusMonitor.Reading]) {
        guard outageOn else { return }
        for provider in ServiceStatusMonitor.providers {
            var health: ServiceHealth?
            var status: ProviderStatus?
            switch readings[provider.id] {
            case .status(let s)?: health = s.health; status = s
            case .unavailable?:   health = nil
            case .loading?, nil:  continue
            }
            var decider = providerDeciders[provider.id] ?? ProviderAlertDecider()
            let transition = decider.observe(health)
            providerDeciders[provider.id] = decider
            guard let transition, let status else { continue }
            switch transition {
            case .worsened(.outage):
                alerts.post(title: String(format: String(localized: "%@ reports an outage"), provider.name),
                            body: status.summary, kind: "service-\(provider.id)")
            case .worsened:
                alerts.post(title: String(format: String(localized: "%@ reports a problem"), provider.name),
                            body: status.summary, kind: "service-\(provider.id)")
            case .recovered:
                alerts.post(title: String(format: String(localized: "%@ is back to normal"), provider.name),
                            body: status.summary, kind: "service-\(provider.id)")
            }
        }
    }

    // MARK: Copilot

    private func observe(copilot: AIUsageMonitor.CopilotState) {
        guard copilotOn, case .ready(let quota, _) = copilot else { return }
        let threshold = alerts.copilotAlertThresholdPercent
        guard copilotDecider.observe(used: quota.used, included: quota.included,
                                     thresholdPercent: threshold, resetDate: quota.resetDate) else { return }
        let percent = Int((quota.fractionUsed * 100).rounded(.down))
        let left = quota.remaining.formatted()
        let body: String
        if let reset = quota.resetDate {
            body = String(format: String(localized: "%@ credits left, resets %@"), left,
                          reset.formatted(.dateTime.month(.abbreviated).day()))
        } else {
            body = String(format: String(localized: "%@ credits left"), left)
        }
        alerts.post(title: String(format: String(localized: "Copilot credits at %d%%"), percent),
                    body: body, kind: "copilot")
    }

    // MARK: Ollama

    private func observe(ollama state: OllamaMonitor.State) {
        guard ollamaOn else { return }
        let running: Bool
        switch state {
        case .checking: return
        case .notRunning: running = false
        case .running: running = true
        }
        guard ollamaDecider.observe(running: running) else { return }
        alerts.post(title: String(localized: "Ollama stopped responding"),
                    body: String(format: String(localized: "No answer from %@"), ollama.address),
                    kind: "ollama")
    }
}
