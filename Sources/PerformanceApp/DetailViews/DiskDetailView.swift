import SwiftUI
import AppKit
import Charts
import PerformanceAppCore

// MARK: - Disk

private struct DiskButterflyChart: View {
    let readHistory:  [Double]
    let writeHistory: [Double]
    let readSpeed:    Double
    let writeSpeed:   Double

    private var sharedMax: Double { absoluteMax(readHistory, writeHistory) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(formatSpeed(readSpeed), systemImage: "arrow.down")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.Accent.disk)
                Text(String(localized: "Read")).font(.caption).foregroundStyle(DS.Ink.secondary)
                Spacer()
                Text(String(localized: "Write")).font(.caption).foregroundStyle(DS.Ink.secondary)
                Label(formatSpeed(writeSpeed), systemImage: "arrow.up")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.Accent.diskWrite)
            }
            HStack(spacing: 4) {
                VStack(spacing: 0) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(formatSpeed(sharedMax)).font(.caption2.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                        Spacer()
                        Text(formatSpeed(sharedMax / 2)).font(.caption2.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                        Spacer()
                    }
                    .frame(height: 90)
                    Text(formatSpeed(0)).font(.caption2.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .frame(height: 14)
                    VStack(alignment: .trailing, spacing: 0) {
                        Spacer()
                        Text(formatSpeed(sharedMax / 2)).font(.caption2.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                        Spacer()
                        Text(formatSpeed(sharedMax)).font(.caption2.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                    }
                    .frame(height: 90)
                }
                .frame(width: 56)
                VStack(spacing: 0) {
                    MetricChart(values: readHistory, fixedMax: sharedMax, showAxes: false, showGridLines: true, fillFrame: true, color: DS.Accent.disk, style: .area, accessibilityDescription: String(localized: "Disk read speed history")) { formatSpeed($0) }
                        .frame(height: 90)
                    DS.Ink.primary.opacity(0.25).frame(height: 1).frame(height: 14)
                    MetricChart(values: writeHistory, fixedMax: sharedMax, showAxes: false, showGridLines: true, fillFrame: true, color: DS.Accent.diskWrite, style: .area, accessibilityDescription: String(localized: "Disk write speed history")) { formatSpeed($0) }
                        .frame(height: 90)
                        .scaleEffect(y: -1)
                }
                .frame(height: 194)
            }
        }
    }
}

struct DiskDetailView: View {
    @ObservedObject var engine: MetricsEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DetailHeader(icon: MetricsEngine.Panel.disk.icon, title: String(localized: "Disk"), color: MetricTheme.disk)

            SectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "Storage")).font(.subheadline.weight(.semibold))
                        Spacer()
                        if let smart = engine.diskSmartStatus {
                            let ok = smart == "Verified"
                            Label(ok ? String(localized: "SMART OK") : smart, systemImage: ok ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ok ? DS.Severity.good : DS.Severity.critical)
                        }
                    }
                    if let wear = engine.diskWearInfo {
                        NVMeWearRow(wear: wear)
                    }
                    let visibleVolumes = engine.volumes.filter { engine.settings.showRemovableVolumes || !$0.isRemovable }
                    ForEach(visibleVolumes) { volume in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(volume.name).font(.caption).lineLimit(1)
                                if volume.isRemovable { Text(String(localized: "Removable")).font(.caption2).foregroundStyle(DS.Ink.secondary) }
                            }
                            DiskUsageBar(used: volume.totalGB - volume.freeGB, total: volume.totalGB)
                            HStack {
                                Text(String(format: String(localized: "%.1f GB used"), volume.totalGB - volume.freeGB))
                                    .font(.caption2).foregroundStyle(DS.Ink.secondary)
                                Spacer()
                                Text(String(format: String(localized: "%.1f GB free"), volume.freeGB))
                                    .font(.caption2).foregroundStyle(DS.Ink.secondary)
                            }
                        }
                    }
                }
            }

            SectionCard {
                DiskButterflyChart(
                    readHistory:  engine.diskReadHistory,
                    writeHistory: engine.diskWriteHistory,
                    readSpeed:    engine.diskReadKBps,
                    writeSpeed:   engine.diskWriteKBps
                )
            }

            SectionCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(String(localized: "Top Disk Usage"), systemImage: "internaldrive")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetricTheme.disk)
                        Spacer()
                        InfoButton(text: String(localized: "Shows combined read and write throughput for processes running under your user account.\n\nWithout administrator privileges macOS only reports disk activity for your own processes, so system processes are not listed and this is not a complete, system-wide ranking."))
                    }
                    if engine.topDiskProcesses.isEmpty {
                        Text(String(localized: "Measuring…")).font(.caption).foregroundStyle(DS.Ink.secondary)
                    } else {
                        ForEach(engine.topDiskProcesses) { proc in
                            HStack {
                                Text(proc.name).font(.caption).lineLimit(1)
                                Spacer()
                                Text(formatSpeed(proc.value)).font(.caption.monospacedDigit()).foregroundStyle(DS.Ink.secondary)
                            }
                        }
                    }
                }
            }

            Spacer()
        }
    }
}

// MARK: - NVMe wear level

/// Shows wear %, total bytes written, and power-on hours for the internal
/// SSD, read via IOKit's `IONVMeSMARTInterface` (no root required). Only
/// rendered when `engine.diskWearInfo` is non-nil — external/older drives
/// without a matching IOKit class simply don't show this row.
private struct NVMeWearRow: View {
    let wear: NVMeWearInfo

    var body: some View {
        HStack {
            Label(String(format: String(localized: "%ld%% wear"), wear.percentageUsed), systemImage: "battery.75percent")
                .font(.caption2).foregroundStyle(DS.Ink.secondary)
            Spacer()
            Text(String(format: String(localized: "%.1f TB written"), wear.totalBytesWrittenTB))
                .font(.caption2).foregroundStyle(DS.Ink.secondary)
            Spacer()
            Text(String(format: String(localized: "%ld h on"), wear.powerOnHours))
                .font(.caption2).foregroundStyle(DS.Ink.secondary)
        }
    }
}

// MARK: - Disk storage helpers

private struct DiskUsageBar: View {
    let used: Double
    let total: Double

    var body: some View {
        DashBar(fraction: used / max(total, 1), color: DS.Accent.disk, height: 10)
    }
}
