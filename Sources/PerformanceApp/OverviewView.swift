import SwiftUI
import AppKit
import Charts
import PerformanceAppCore

struct OverviewView: View {
    @ObservedObject var engine: MetricsEngine
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @AppStorage("card.cpuStyle")    private var cpuStyle:    CardChartStyle = .area
    @AppStorage("card.memoryStyle") private var memoryStyle: CardChartStyle = .area
    @AppStorage("card.diskStyle")   private var diskStyle:   CardChartStyle = .area

    private var visiblePanels: [MetricsEngine.Panel] {
        engine.settings.panelOrder.filter { !engine.settings.hiddenPanels.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(String(localized: "System Overview"))
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .foregroundStyle(DS.Ink.primary)
                Spacer()
                Button {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "dashboard")
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(DashPillButtonStyle())
                .help(String(localized: "Dashboard"))
                .accessibilityLabel(String(localized: "Dashboard"))
            }
            .padding(.top, 14)
            .padding(.horizontal, 14)

            VerdictBanner(engine: engine, alerts: engine.alerts, openPanel: openDetail)
                .padding(.horizontal, 14)

            VStack(spacing: 10) {
                ForEach(MetricsEngine.panelLayout(visiblePanels)) { row in
                    if let full = row.full {
                        fullWidthCard(for: full)
                    } else {
                        HStack(spacing: 10) {
                            if let a = row.first { gridCard(for: a) }
                            if let b = row.second { gridCard(for: b) }
                            else { Color.clear }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)

            Rectangle().fill(DS.hairline).frame(height: 1).padding(.horizontal, 14)

            HStack {
                Button {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                    // Activation policy resets to .accessory in SettingsView's
                    // WindowFocuser when the window actually closes, not on a timer.
                } label: {
                    Label(String(localized: "Settings"), systemImage: "gearshape")
                }
                .buttonStyle(DashPillButtonStyle())
                Spacer()
                Button {
                    engine.floatingDashboard?.toggle()
                } label: {
                    Label(String(localized: "Floating panel"), systemImage: "macwindow.on.rectangle")
                }
                .buttonStyle(DashPillButtonStyle())
                .help(String(localized: "A small always-on-top readout, visible over full-screen apps"))
                Spacer()
                Button { NSApplication.shared.terminate(nil) } label: {
                    Label(String(localized: "Quit"), systemImage: "power")
                }
                .buttonStyle(DashPillButtonStyle())
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .frame(width: 380)
        .background(DS.Surface.background)
        .themed(engine.settings)
    }


    @ViewBuilder
    private func gridCard(for panel: MetricsEngine.Panel) -> some View {
        switch panel {
        case .cpu:
            OverviewCard(
                title: String(localized: "CPU"), icon: MetricsEngine.Panel.cpu.icon, color: MetricTheme.cpu,
                heroText: String(format: "%.0f", engine.cpuUsagePercent), heroUnit: "%",
                history: engine.cpuHistory, unit: "%", fixedMax: 100,
                percentValue: engine.cpuUsagePercent,
                style: $cpuStyle, allowGauge: true
            ) { openDetail(.cpu) }
        case .memory:
            OverviewCard(
                title: String(localized: "Memory"), icon: MetricsEngine.Panel.memory.icon, color: MetricTheme.memory,
                heroText: String(format: "%.1f", engine.memoryUsedGB),
                heroUnit: String(format: String(localized: "/ %.0f GB"), engine.memoryTotalGB),
                history: engine.memoryHistory, unit: "GB", fixedMax: max(engine.memoryTotalGB, 1),
                percentValue: engine.memoryTotalGB > 0 ? (engine.memoryUsedGB / engine.memoryTotalGB) * 100 : 0,
                style: $memoryStyle, allowGauge: true
            ) { openDetail(.memory) }
        case .disk:
            DiskCard(engine: engine, style: $diskStyle) { openDetail(.disk) }
        case .thermal:
            ThermalCard(state: engine.thermalState, cpuTemp: engine.cpuTemperatureC,
                        gpuTemp: engine.gpuTemperatureC, batteryTemp: engine.batteryTemperatureC
            ) { openDetail(.thermal) }
        case .gpu:
            GPUCard(name: engine.gpuName, usagePercent: engine.gpuUsagePercent,
                    history: engine.gpuHistory, displays: engine.displays) { openDetail(.gpu) }
        case .battery:
            if let percent = engine.batteryPercent {
                let watts = engine.batteryVoltage.flatMap { v in
                    engine.batteryAmperage.map { a in v * abs(Double(a)) / 1000 }
                }
                BatteryCard(percent: percent, isCharging: engine.batteryIsCharging,
                            powerSourceName: engine.powerSourceName,
                            timeRemainingMinutes: engine.batteryTimeRemainingMinutes,
                            watts: watts) { openDetail(.battery) }
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func fullWidthCard(for panel: MetricsEngine.Panel) -> some View {
        switch panel {
        case .network:
            NetworkOverviewCard(engine: engine) { openDetail(.network) }
        case .bluetooth:
            BluetoothOverviewCard(devices: engine.bluetoothDevices) { openDetail(.bluetooth) }
        default:
            EmptyView()
        }
    }

    private func openDetail(_ panel: MetricsEngine.Panel) {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "detail", value: panel)
    }
}

private func formatSpeedCompact(_ kbps: Double) -> String {
    kbps > 1024 ? String(format: "%.1fMB/s", kbps / 1024) : String(format: "%.0fKB/s", kbps)
}


// MARK: - Card chart style

enum CardChartStyle: String, CaseIterable, Identifiable {
    case area, gauge
    var id: String { rawValue }
    var label: String {
        switch self {
        case .area:  return String(localized: "Area")
        case .gauge: return String(localized: "Gauge")
        }
    }
    var systemImage: String {
        switch self {
        case .area:  return "chart.bar.fill"
        case .gauge: return "gauge.with.dots.needle.50percent"
        }
    }

}

// Fixed height shared by every grid card so all rows look uniform.
private let cardHeight: CGFloat = 138

// MARK: - Generic overview card

private struct OverviewCard: View {
    let title: String
    let icon: String
    let color: Color
    let heroText: String
    let heroUnit: String?
    let history: [Double]
    let unit: String
    let fixedMax: Double?
    let percentValue: Double?
    @Binding var style: CardChartStyle
    let allowGauge: Bool
    var valueFormatter: (Double) -> String = { String(format: "%.1f", $0) }
    let action: () -> Void

    private var availableStyles: [CardChartStyle] {
        allowGauge ? CardChartStyle.allCases : CardChartStyle.allCases.filter { $0 != .gauge }
    }

    var body: some View {
        DashCard(accent: color, height: cardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(icon: icon, title: title, color: color) {
                    Menu {
                        ForEach(availableStyles) { s in
                            Button { style = s } label: {
                                Label(s.label, systemImage: s.systemImage)
                            }
                        }
                    } label: {
                        Image(systemName: style.systemImage).font(.system(size: 10)).foregroundStyle(DS.Ink.tertiary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 16)
                }
                if style == .gauge, let percent = percentValue {
                    HStack {
                        Spacer()
                        GlowRing(value: percent, color: color, lineWidth: 7, size: 68)
                        Spacer()
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    HeroValue(heroText, unit: heroUnit, color: color)
                    GlowSparkline(values: history, color: color, fixedMax: fixedMax,
                                  accessibilityDescription: String(format: String(localized: "%@ history"), title),
                                  valueFormatter: valueFormatter)
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

/// Icon chip, title and an optional trailing control: the top row of every card.
private struct CardHeader<Trailing: View>: View {
    let icon: String
    let title: String
    let color: Color
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 7) {
            DashIconChip(systemName: icon, color: color, size: 22)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(DS.Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
            Spacer(minLength: 4)
            trailing()
        }
    }
}

// MARK: - Thermal card

private struct ThermalCard: View {
    let state: ProcessInfo.ThermalState
    let cpuTemp: Double?
    let gpuTemp: Double?
    let batteryTemp: Double?
    let action: () -> Void

    private var hottest: Double? { [cpuTemp, gpuTemp, batteryTemp].compactMap { $0 }.max() }

    var body: some View {
        Button(action: action) {
            DashCard(accent: state.color, height: cardHeight) {
                VStack(alignment: .leading, spacing: 6) {
                    CardHeader(icon: "thermometer.medium", title: String(localized: "Thermal"), color: state.color) { EmptyView() }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let top = hottest {
                            HeroValue(String(format: "%.0f", top), unit: "°C", color: tempColor(top))
                        }
                        Spacer(minLength: 2)
                        // The state word is the card's only non-colour severity signal,
                        // so it gets its own room rather than competing with the title.
                        HStack(spacing: 4) {
                            Circle().fill(state.color).frame(width: 6, height: 6).accessibilityHidden(true)
                            Text(state.label).font(.caption2).foregroundStyle(DS.Ink.secondary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        if let t = cpuTemp { tempRow("cpu", String(localized: "CPU"), t) }
                        if let t = gpuTemp { tempRow("cube.transparent", String(localized: "GPU"), t) }
                        if let t = batteryTemp { tempRow("battery.75percent", String(localized: "Bat"), t) }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(DashPressStyle())
    }

    private func tempColor(_ celsius: Double) -> Color {
        switch celsius {
        case ..<60:  return DS.Severity.good
        case ..<80:  return DS.Severity.caution
        case ..<95:  return DS.Severity.elevated
        default:     return DS.Severity.critical
        }
    }

    // Mirrors tempColor's thresholds in words, so the severity conveyed by
    // colour alone is also available to VoiceOver / colour-blind users.
    private func tempSeverityWord(_ celsius: Double) -> String {
        switch celsius {
        case ..<60:  return String(localized: "normal")
        case ..<80:  return String(localized: "warm")
        case ..<95:  return String(localized: "hot")
        default:     return String(localized: "critical")
        }
    }

    private func tempRow(_ icon: String, _ label: String, _ celsius: Double) -> some View {
        let color = tempColor(celsius)
        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 12)
            Text(label)
                .font(.caption2)
                .foregroundStyle(DS.Ink.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(String(format: "%.0f°C", celsius))
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(DS.Ink.primary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(String(format: String(localized: "%ld°C, %@"), Int(celsius.rounded()), tempSeverityWord(celsius)))
    }
}

// MARK: - Disk card

private struct DiskCard: View {
    @ObservedObject var engine: MetricsEngine
    @Binding var style: CardChartStyle
    let action: () -> Void

    private let readColor  = DS.Accent.disk
    private let writeColor = DS.Accent.diskWrite

    private var usedPercent: Double {
        engine.diskTotalGB > 0 ? ((engine.diskTotalGB - engine.diskFreeGB) / engine.diskTotalGB) * 100 : 0
    }

    var body: some View {
        DashCard(accent: readColor, height: cardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(icon: MetricsEngine.Panel.disk.icon, title: String(localized: "Disk"), color: readColor) {
                    Menu {
                        ForEach(CardChartStyle.allCases) { s in
                            Button { style = s } label: {
                                Label(s.label, systemImage: s.systemImage)
                            }
                        }
                    } label: {
                        Image(systemName: style.systemImage).font(.system(size: 10)).foregroundStyle(DS.Ink.tertiary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 16)
                }
                if style == .gauge {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 2) {
                            HeroValue(String(format: "%.0f", engine.diskFreeGB), unit: "GB", color: readColor, size: 22)
                            Text(String(format: String(localized: "free of %ld GB"), Int(engine.diskTotalGB)))
                                .font(.caption2).foregroundStyle(DS.Ink.secondary).lineLimit(1)
                        }
                        Spacer()
                        GlowRing(value: usedPercent, color: readColor, lineWidth: 7, size: 64)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    HStack(spacing: 12) {
                        speedLabel("R", engine.diskReadKBps,  readColor)
                        speedLabel("W", engine.diskWriteKBps, writeColor)
                    }
                    DiskButterflyChart(
                        readHistory:  engine.diskReadHistory,
                        writeHistory: engine.diskWriteHistory,
                        readColor:    readColor,
                        writeColor:   writeColor
                    )
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }

    private func speedLabel(_ label: String, _ kbps: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption2.weight(.bold)).foregroundStyle(color)
            Text(formatSpeedCompact(kbps))
                .font(.system(.caption, design: .rounded).monospacedDigit().weight(.semibold))
                .foregroundStyle(DS.Ink.primary)
                .lineLimit(1)
        }
    }
}

private struct DiskButterflyChart: View {
    let readHistory:  [Double]
    let writeHistory: [Double]
    let readColor:    Color
    let writeColor:   Color

    private var sharedMax: Double { absoluteMax(readHistory, writeHistory) }

    var body: some View {
        VStack(spacing: 0) {
            MetricChart(values: readHistory, fixedMax: sharedMax, showAxes: false, fillFrame: true, color: readColor, style: .area, accessibilityDescription: String(localized: "Disk read speed history"), valueFormatter: formatSpeedCompact)
            DS.hairline.frame(height: 1)
            MetricChart(values: writeHistory, fixedMax: sharedMax, showAxes: false, fillFrame: true, color: writeColor, style: .area, accessibilityDescription: String(localized: "Disk write speed history"), valueFormatter: formatSpeedCompact)
                .scaleEffect(y: -1)
        }
    }
}

// MARK: - Battery card

private struct BatteryCard: View {
    let percent: Int
    let isCharging: Bool
    let powerSourceName: String
    let timeRemainingMinutes: Int?
    let watts: Double?
    let action: () -> Void

    private var color: Color {
        if isCharging { return DS.Accent.battery }
        if percent < 20 { return DS.Severity.critical }
        if percent < 50 { return DS.Severity.elevated }
        return DS.Accent.battery
    }

    // Only the number's colour flags a low battery today — say it in words too.
    private var batteryAccessibilityValue: String {
        guard !isCharging else { return String(format: String(localized: "%ld percent, charging"), percent) }
        if percent < 20 { return String(format: String(localized: "%ld percent, low battery"), percent) }
        return String(format: String(localized: "%ld percent"), percent)
    }

    // Time + wattage detail; nil when there's nothing meaningful to show
    private var detailText: String? {
        if isCharging {
            // macOS reports 0 min when nearly full — skip the time in that case
            let wattStr = watts.map { String(format: String(localized: "%.0fW charging"), $0) }
            if let m = timeRemainingMinutes, m > 5 {
                let h = m / 60, mins = m % 60
                let timeStr = h > 0
                    ? String(format: String(localized: "%ldh %ldm to full"), h, mins)
                    : String(format: String(localized: "%ldm to full"), mins)
                return [timeStr, wattStr].compactMap { $0 }.joined(separator: " · ")
            }
            return wattStr
        } else {
            // On battery — time remaining is what matters; skip the draw wattage
            guard let m = timeRemainingMinutes else { return nil }
            let h = m / 60, mins = m % 60
            return h > 0
                ? String(format: String(localized: "%ldh %ldm remaining"), h, mins)
                : String(format: String(localized: "%ldm remaining"), mins)
        }
    }

    var body: some View {
        Button(action: action) {
            DashCard(accent: color, height: cardHeight) {
                VStack(alignment: .leading, spacing: 6) {
                    CardHeader(icon: isCharging ? "battery.100percent.bolt" : "battery.75percent",
                               title: String(localized: "Battery"), color: color) { EmptyView() }
                    HeroValue(String(format: "%ld", percent), unit: "%", color: color)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(localized: "Battery"))
                        .accessibilityValue(batteryAccessibilityValue)
                    DashBar(fraction: Double(percent) / 100, color: color)
                    Text(isCharging ? String(localized: "Charging") : String(localized: "On Battery"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isCharging ? DS.Accent.battery : DS.Ink.secondary)
                        .lineLimit(1)
                    if let detail = detailText {
                        Text(detail)
                            .font(.caption2).foregroundStyle(DS.Ink.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(DashPressStyle())
    }
}

// MARK: - GPU card

private enum GPUCardStyle: String, CaseIterable, Identifiable {
    case area, gauge, info
    var id: String { rawValue }
    var label: String {
        switch self {
        case .area:  return String(localized: "Chart")
        case .gauge: return String(localized: "Gauge")
        case .info:  return String(localized: "Info")
        }
    }
    var systemImage: String {
        switch self {
        case .area:  return "chart.bar.fill"
        case .gauge: return "gauge.with.dots.needle.50percent"
        case .info:  return "info.circle"
        }
    }
}

private struct GPUCard: View {
    let name: String
    let usagePercent: Double
    let history: [Double]
    let displays: [DisplayInfo]
    let action: () -> Void

    @State private var style: GPUCardStyle = .area

    private let color = DS.Accent.gpu

    var body: some View {
        DashCard(accent: color, height: cardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(icon: "cube.transparent", title: String(localized: "GPU & Displays"), color: color) {
                    Menu {
                        ForEach(GPUCardStyle.allCases) { s in
                            Button { style = s } label: { Label(s.label, systemImage: s.systemImage) }
                        }
                    } label: {
                        Image(systemName: style.systemImage).font(.system(size: 10)).foregroundStyle(DS.Ink.tertiary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 16)
                }
                switch style {
                case .area:
                    HeroValue(String(format: "%.0f", usagePercent), unit: "%", color: color)
                    GlowSparkline(values: history, color: color, fixedMax: 100,
                                  accessibilityDescription: String(localized: "GPU usage history"),
                                  valueFormatter: { String(format: "%.0f%%", $0) })
                        .frame(maxHeight: .infinity)
                case .gauge:
                    HStack {
                        Spacer()
                        GlowRing(value: usagePercent, color: color, lineWidth: 7, size: 68)
                        Spacer()
                    }
                    .frame(maxHeight: .infinity)
                case .info:
                    Text(name)
                        .font(.system(.callout, design: .rounded)).fontWeight(.semibold)
                        .foregroundStyle(DS.Ink.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if displays.isEmpty {
                        Text(String(localized: "No display info"))
                            .font(.caption2).foregroundStyle(DS.Ink.secondary)
                    } else {
                        ForEach(displays) { d in
                            HStack(spacing: 4) {
                                Image(systemName: d.isMain ? "display" : "display.2")
                                    .font(.caption2).foregroundStyle(color)
                                Text(d.name)
                                    .font(.caption2).lineLimit(1).foregroundStyle(DS.Ink.secondary)
                                if d.isMain {
                                    Text(String(localized: "main")).font(.caption2).foregroundStyle(color.opacity(0.8))
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

// MARK: - Network overview (full width, with IPs)

private struct NetworkOverviewCard: View {
    @ObservedObject var engine: MetricsEngine
    let action: () -> Void

    var body: some View {
        DashCard(accent: MetricTheme.networkDown) {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                DashIconChip(systemName: MetricsEngine.Panel.network.icon, color: MetricTheme.networkDown, size: 22)
                Text(String(localized: "Network")).font(.caption.weight(.medium)).foregroundStyle(DS.Ink.secondary)
                Image(systemName: engine.isVPNActive ? "lock.shield.fill" : "lock.shield")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(engine.isVPNActive
                        ? (engine.vpnIsFortiClient ? DS.Accent.cpu : DS.Severity.good)
                        : DS.Ink.tertiary)
                    .accessibilityLabel(engine.isVPNActive
                        ? (engine.vpnIsFortiClient ? String(localized: "VPN active, FortiClient") : String(localized: "VPN active"))
                        : String(localized: "VPN inactive"))
                Spacer()
                HStack(spacing: 5) {
                    let visibleIfaces = engine.localInterfaces.filter { $0.kind != .vpn }
                    if visibleIfaces.isEmpty && engine.isConnected {
                        Image(systemName: "network")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.Severity.good)
                            .accessibilityLabel(String(localized: "Connected"))
                    } else {
                        ForEach(visibleIfaces) { iface in
                            let isHotspot = iface.kind == .wifi && engine.isLikelyHotspot
                            let ifaceLabel = isHotspot ? String(localized: "Personal Hotspot") : iface.displayName
                            Image(systemName: isHotspot ? "personalhotspot" : iface.icon)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(iface.isPrimary ? DS.Severity.good : DS.Ink.secondary)
                                .accessibilityLabel(iface.isPrimary
                                    ? String(format: String(localized: "%@, primary connection"), ifaceLabel)
                                    : ifaceLabel)
                        }
                    }
                }
                HStack(spacing: 10) {
                    Label(formatSpeedCompact(engine.downloadSpeedKBps), systemImage: "arrow.down")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetricTheme.networkDown)
                    Label(formatSpeedCompact(engine.uploadSpeedKBps), systemImage: "arrow.up")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetricTheme.networkUp)
                }
                Circle()
                    .fill(engine.isConnected ? DS.Severity.good : DS.Severity.critical)
                    .frame(width: 7, height: 7)
                    .accessibilityLabel(engine.isConnected ? String(localized: "Connected") : String(localized: "Disconnected"))
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(DS.Ink.tertiary)
            }

            DS.hairline.frame(height: 1)

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if engine.localInterfaces.isEmpty {
                        CopyableIPRow(icon: "network", label: String(localized: "Local IP"), value: "—")
                    } else {
                        ForEach(engine.localInterfaces) { iface in
                            CopyableIPRow(icon: iface.icon, label: iface.displayName, value: iface.address,
                                          iconColor: iface.isPrimary ? DS.Severity.good : DS.Ink.secondary)
                        }
                    }
                    CopyableIPRow(icon: "globe", label: String(localized: "Public IP"), value: {
                        switch PublicIPDisplay.state(lookupEnabled: engine.settings.publicIPEnabled, address: engine.publicIP) {
                        case .off:             return String(localized: "Off")
                        case .lookingUp:       return String(localized: "Looking up…")
                        case .address(let ip): return ip
                        }
                    }())
                }
                if let rssi = engine.wifiRSSI {
                    Spacer()
                    WiFiSignalBars(rssi: rssi)
                }
            }
        }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

// MARK: - Bluetooth overview (full width, connected rows)

struct BluetoothOverviewCard: View {
    let devices: [BluetoothDevice]
    let action: () -> Void

    private var connected: [BluetoothDevice] { devices.filter { $0.isConnected } }

    var body: some View {
        DashCard(accent: DS.Accent.bluetooth) {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                DashIconChip(systemName: "dot.radiowaves.left.and.right", color: DS.Accent.bluetooth, size: 22)
                Text(String(localized: "Bluetooth")).font(.caption.weight(.medium)).foregroundStyle(DS.Ink.secondary)
                Spacer()
                Text(String(format: String(localized: "%ld connected"), connected.count)).font(.caption2).foregroundStyle(DS.Ink.secondary)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(DS.Ink.tertiary)
            }

            if connected.isEmpty {
                Text(String(localized: "No devices connected")).font(.caption).foregroundStyle(DS.Ink.secondary)
            } else {
                ForEach(connected) { device in
                    HStack(spacing: 8) {
                        Image(systemName: device.icon).font(.system(size: 12)).foregroundStyle(DS.Accent.bluetooth).frame(width: 16)
                        Text(device.name).font(.caption).foregroundStyle(DS.Ink.primary).lineLimit(1)
                        Spacer()
                        if device.batteryLeft != nil || device.batteryRight != nil || device.batteryCase != nil {
                            HStack(spacing: 4) {
                                if let l = device.batteryLeft  { EarbudBatteryPill("L", l) }
                                if let r = device.batteryRight { EarbudBatteryPill("R", r) }
                                if let c = device.batteryCase  { EarbudBatteryPill(String(localized: "Case"), c) }
                            }
                        } else if let pct = device.batteryPercent {
                            HStack(spacing: 3) {
                                Image(systemName: batterySystemImage(pct)).font(.caption2).foregroundStyle(pct < 20 ? DS.Severity.critical : pct < 40 ? DS.Severity.elevated : DS.Severity.good)
                                Text(String(format: "%ld%%", pct)).font(.caption.monospacedDigit()).foregroundStyle(pct < 20 ? DS.Severity.critical : DS.Ink.secondary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(String(localized: "Battery"))
                            .accessibilityValue(pct < 20 ? String(format: String(localized: "%ld percent, low"), pct) : String(format: String(localized: "%ld percent"), pct))
                        }
                    }
                }
            }
        }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }

}
