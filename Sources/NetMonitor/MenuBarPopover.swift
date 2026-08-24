import NetMonitorCore
import SwiftUI
import AppKit

struct MenuBarPopover: View {
    @ObservedObject var engine: NetMonitorEngine
    @ObservedObject var system: SystemMonitor
    @ObservedObject var settings: AppSettings
    @ObservedObject var popoverManager = PopoverManager.shared
    @EnvironmentObject var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) var colorScheme
    enum ProcessSortMode: String, CaseIterable {
        case cpuPerCore = "By CPU"
        case cpuTotal = "By CPU Total"
        case memory = "By Memory"
        case network = "By Network"

        var label: String {
            switch self {
            case .cpuPerCore: return "By CPU"
            case .cpuTotal: return "By CPU Total"
            case .memory: return "By Memory"
            case .network: return "By Network"
            }
        }
    }
    @State private var processSortMode: ProcessSortMode = .cpuPerCore

    private var theme: ThemeColors { colorScheme == .dark ? .dark : .light }
    private static let bentoCardHeight: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerSection
            speedGridSection
            if settings.menuShowDailyTraffic {
                trafficStripSection
            }
            metricsGridSection
            secondaryGridSection
            if settings.menuShowTopProcesses {
                topProcessesSection
            }
            actionsSection
        }
        .padding(.vertical, Spacing.sm)
        .frame(minWidth: 380, maxWidth: .infinity)
        .background(theme.appBg)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            GeometryReader { proxy in
                Color.clear
                    .onChange(of: proxy.size) { _, newSize in
                        PopoverManager.shared.contentSize = newSize
                    }
            }
        )
        .onAppear {
            DispatchQueue.global(qos: .utility).async { [weak system] in
                system?.processMonitor.isActive = true
            }
        }
        .onDisappear {
            DispatchQueue.global(qos: .utility).async { [weak system] in
                system?.processMonitor.isActive = false
            }
        }
        .onChange(of: settings.menuShowTopProcesses) { _, show in
            if !show { system.processMonitor.isActive = false }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            if popoverManager.hasMoved {
                closeButton
            }
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.downloadColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: "network").foregroundColor(.downloadColor).font(.system(size: 16))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("NetMonitor").font(.system(size: 14, weight: .semibold)).foregroundColor(theme.textPrimary)
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.statusActive)
                        .frame(width: 8, height: 8)
                        .shadow(color: .statusActive.opacity(0.6), radius: 4)
                    Text(L10n.tr("Monitoring"))
                        .font(.system(size: 11)).foregroundColor(theme.textSecondary)
                }
            }
            Spacer()
            pinButton
        }
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
    }

    private var closeButton: some View {
        Button {
            PopoverManager.shared.panel?.orderOut(nil)
            system.processMonitor.isActive = false
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 16))
                .foregroundColor(theme.textMuted.opacity(0.6))
        }
        .buttonStyle(.plain)
        .help(L10n.tr("Close"))
        .accessibilityLabel(L10n.tr("Close"))
    }

    private var pinButton: some View {
        Button {
            popoverManager.togglePin()
        } label: {
            Image(systemName: popoverManager.isPinned ? "pin.fill" : "pin")
                .font(.system(size: 14))
                .foregroundColor(popoverManager.isPinned ? .downloadColor : theme.textMuted.opacity(0.6))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(popoverManager.isPinned ? L10n.tr("Unpin") : L10n.tr("Pin"))
        .accessibilityLabel(popoverManager.isPinned ? L10n.tr("Unpin") : L10n.tr("Pin"))
    }

    // MARK: - Bento Card Helpers

    private func bentoCardHeader(icon: String, label: String, color: Color? = nil, trailing: String? = nil) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(AppFont.cardHeader)
                .foregroundColor(color ?? theme.textMuted)
            Text(label)
                .font(AppFont.cardHeader)
                .foregroundColor(theme.textMuted)
                .textCase(.uppercase)
                .tracking(AppFont.cardHeaderTracking)
            Spacer(minLength: 4)
            if let trailing = trailing {
                Text(trailing)
                    .font(AppFont.cardTrailing)
                    .foregroundColor(theme.textMuted)
            }
        }
    }

    private func tempText(_ t: Double?) -> String {
        guard let t = t, t > 0 else { return "--°C" }
        return "\(String(format: "%.0f", t))°C"
    }

    private func speedParts(_ bps: Double) -> (value: String, unit: String) {
        switch settings.displayUnit {
        case .kb:
            return (String(format: "%.1f", bps / 1024), "KB/s")
        case .mb:
            return (String(format: "%.2f", bps / 1024 / 1024), "MB/s")
        case .auto:
            if bps < 0 { return ("0.0", "KB/s") }
            let kbps = bps / 1024
            if kbps < 1024 { return (String(format: "%.1f", kbps), "KB/s") }
            return (String(format: "%.1f", kbps / 1024), "MB/s")
        }
    }

    private func openTrafficStatistics() {
        openWindow(id: "trafficStats")
        NSApp.activate()
    }

    // MARK: - Speed Grid (2-col hero cards)

    private var speedGridSection: some View {
        HStack(spacing: 10) {
            speedCard(isDownload: true)
            speedCard(isDownload: false)
        }
        .padding(.horizontal, Spacing.md)
    }

    private func speedCard(isDownload: Bool) -> some View {
        let color = isDownload ? Color.downloadColor : Color.uploadColor
        let icon = isDownload ? "arrow.down" : "arrow.up"
        let speed = isDownload ? engine.currentDownSpeed : engine.currentUpSpeed
        let history = isDownload ? engine.downHistory : engine.upHistory
        let times = isDownload ? engine.downHistoryTimes : engine.upHistoryTimes
        let parts = speedParts(speed)
        let label = isDownload ? L10n.tr("Download") : L10n.tr("Upload")
        return BentoCard(minHeight: Self.bentoCardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                bentoCardHeader(icon: icon, label: label, color: color, trailing: L10n.tr("This Session"))
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(parts.value)
                        .font(AppFont.metricValue)
                        .foregroundColor(color)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(parts.unit)
                        .font(AppFont.metricUnit)
                        .foregroundColor(theme.textMuted)
                }
                if history.count >= 2 {
                    MiniSparkLine(data: history, times: times, color: color, showAxis: false, showPeak: false,
                                  fixedMax: speedChartMax(peak: history.max() ?? 0),
                                  formatValue: { v in formatSpeed(v, unit: settings.displayUnit) })
                        .frame(height: 20)
                        .accessibilityLabel(label)
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textMuted.opacity(0.08))
                        .frame(height: 20)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { openTrafficStatistics() }
        .contextMenu {
            Button {
                openTrafficStatistics()
            } label: {
                Label(L10n.tr("View Details"), systemImage: "chart.bar.fill")
            }
        }
        .help(L10n.tr("View Traffic Details"))
    }

    // MARK: - Traffic Totals Strip

    private var trafficStripSection: some View {
        BentoCard {
            HStack(spacing: 14) {
                trafficStripGroup(label: L10n.tr("Today"), down: engine.todayDown, up: engine.todayUp)
                Spacer(minLength: 4)
                trafficStripGroup(label: L10n.tr("This Session"), down: engine.totalSessionDown, up: engine.totalSessionUp)
            }
        }
        .padding(.horizontal, Spacing.md)
    }

    private func trafficStripGroup(label: String, down: UInt64, up: UInt64) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 10)).foregroundColor(theme.textMuted)
            Text("↓ \(formatBytes(down, dataUnit: settings.dataUnit))")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundColor(.downloadColor)
            Text("↑ \(formatBytes(up, dataUnit: settings.dataUnit))")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundColor(.uploadColor)
        }
    }

    // MARK: - Metric Grids (CPU/MEM + GPU/Temp)

    private var metricsGridSection: some View {
        HStack(spacing: 10) {
            metricCard(label: "CPU", icon: "cpu",
                       value: String(format: "%.1f", system.cpuUsage), color: .cpuColor,
                       data: system.cpuHistory, times: system.cpuHistoryTimes, temp: system.thermal.cpuTemperature)
            metricCard(label: "MEM", icon: "memorychip",
                       value: String(format: "%.1f", system.memoryUsage), color: .memoryColor,
                       data: system.memoryHistory, times: system.memoryHistoryTimes, temp: system.thermal.memoryTemperature)
        }
        .padding(.horizontal, Spacing.md)
    }

    private var secondaryGridSection: some View {
        HStack(spacing: 10) {
            metricCard(label: "GPU", icon: "display",
                       value: system.gpuAvailable ? String(format: "%.1f", system.gpuUsage) : "--",
                       color: .gpuColor,
                       data: system.gpuHistory, times: system.gpuHistoryTimes, temp: system.thermal.gpuTemperature,
                       hasData: system.gpuAvailable)
            temperatureCard
        }
        .padding(.horizontal, Spacing.md)
    }

    private func metricCard(label: String, icon: String, value: String, color: Color,
                            data: [Double], times: [Date], temp: Double?, hasData: Bool = true) -> some View {
        BentoCard(minHeight: Self.bentoCardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                bentoCardHeader(icon: icon, label: label, color: color, trailing: tempText(temp))
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(value)
                        .font(AppFont.metricValue)
                        .foregroundColor(color)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text("%").font(AppFont.metricUnit).foregroundColor(theme.textMuted)
                }
                if hasData && data.count >= 2 {
                    MiniSparkLine(data: data, times: times, color: color, showAxis: false, showPeak: false, fixedMax: 100)
                        .frame(height: 20)
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textMuted.opacity(0.08))
                        .frame(height: 20)
                }
            }
        }
    }

    private var temperatureCard: some View {
        let cpu = system.thermal.cpuTemperature
        let main = cpu.map { String(format: "%.0f", $0) } ?? "--"
        return BentoCard(minHeight: Self.bentoCardHeight) {
            VStack(alignment: .leading, spacing: 6) {
                bentoCardHeader(icon: "thermometer", label: L10n.tr("Temperature"), color: nil)
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(main)
                        .font(AppFont.metricValue)
                        .foregroundColor(cpu != nil ? .temperatureColor : theme.textMuted)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text("°C").font(AppFont.metricUnit).foregroundColor(theme.textMuted)
                }
                HStack(spacing: 14) {
                    tempMini("GPU", system.thermal.gpuTemperature, .gpuColor)
                    tempMini("MEM", system.thermal.memoryTemperature, .memoryColor)
                }
            }
        }
    }

    private func tempMini(_ label: String, _ t: Double?, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text(label).foregroundColor(theme.textMuted)
            Text(t.map { String(format: "%.0f°", $0) } ?? "--°")
                .foregroundColor(color)
        }
        .font(AppFont.metricUnit)
    }

    // MARK: - Top Processes

    private var sortedProcesses: [ProcessSnapshot] {
        let count = settings.menuTopProcessesCount
        switch processSortMode {
        case .cpuPerCore: return Array(system.processMonitor.topByCPU.prefix(count))
        case .cpuTotal: return Array(system.processMonitor.topByCPUTotal.prefix(count))
        case .memory: return Array(system.processMonitor.topByMemory.prefix(count))
        case .network: return Array(system.processMonitor.topByNetwork.prefix(count))
        }
    }

    private var topProcessesSection: some View {
        BentoCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "app.badge").font(.system(size: 11))
                        Text(L10n.tr("Top Processes")).font(.system(size: 11))
                    }
                    .foregroundColor(theme.textMuted)

                    activityMonitorButton

                    Spacer()
                    processSortToggle
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    openWindow(id: "settings")
                    NSApp.activate()
                }

                let processes = sortedProcesses
                VStack(spacing: 2) {
                    if processes.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "tray")
                            Text(L10n.tr("No Process Data Yet"))
                        }
                        .font(.system(size: 11))
                        .foregroundColor(theme.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    } else {
                        ForEach(Array(processes.enumerated()), id: \.element.pid) { _, snap in
                            processRow(snap)
                        }
                        if let selfSnap = system.processMonitor.selfInfo {
                            Divider().opacity(0.15).padding(.vertical, 2)
                            selfProcessRow(selfSnap)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.md)
    }

    private var activityMonitorButton: some View {
        Button {
            let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 11))
                Text(L10n.tr("Activity Monitor"))
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(.downloadColor)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.downloadColor.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private var processSortToggle: some View {
        HStack(spacing: 0) {
            ForEach(ProcessSortMode.allCases, id: \.self) { mode in
                Button(L10n.tr(mode.label)) {
                    withAnimation(.easeInOut(duration: 0.15)) { processSortMode = mode }
                }
                .font(.system(size: 9, weight: .medium))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(processSortMode == mode ? Color.downloadColor.opacity(0.15) : Color.clear)
                .foregroundColor(processSortMode == mode ? .downloadColor : theme.textMuted.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
        .buttonStyle(.plain)
    }

    private func processRow(_ snap: ProcessSnapshot) -> some View {
        HStack(spacing: 8) {
            if let icon = processIcon(for: snap.pid) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                RoundedRectangle(cornerRadius: 3)
                    .fill(theme.textMuted.opacity(0.2))
                    .frame(width: 16, height: 16)
            }

            Text(processDisplayName(for: snap))
                .font(.system(size: 12))
                .foregroundColor(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer()

            if processSortMode == .network {
                Text(formatNetworkSpeed(snap.downloadBytes, isDownload: true))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.downloadColor)
                    .frame(width: 72, alignment: .trailing)
                Text(formatNetworkSpeed(snap.uploadBytes, isDownload: false))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.uploadColor)
                    .frame(width: 72, alignment: .trailing)
            } else {
                let cpuValue = processSortMode == .cpuTotal
                    ? snap.cpuPercent / Double(system.processMonitor.processorCount)
                    : snap.cpuPercent
                Text(String(format: "%.1f%%", cpuValue))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(cpuPercentColor(cpuValue))

                Text(formatBytes(snap.rssBytes, dataUnit: settings.dataUnit))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.memoryColor)
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(theme.appBg.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func formatNetworkSpeed(_ bytesPerSec: Double, isDownload: Bool) -> String {
        let prefix = isDownload ? "↓" : "↑"
        return "\(prefix)\(formatSpeed(bytesPerSec))"
    }

    private func selfProcessRow(_ snap: ProcessSnapshot) -> some View {
        HStack(spacing: 8) {
            if let icon = NSRunningApplication.current.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.downloadColor.opacity(0.3))
                    .frame(width: 16, height: 16)
            }

            Text("NetMonitor")
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)

            Spacer()

            if processSortMode == .network {
                Text(formatNetworkSpeed(snap.downloadBytes, isDownload: true))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.downloadColor)
                    .frame(width: 72, alignment: .trailing)
                Text(formatNetworkSpeed(snap.uploadBytes, isDownload: false))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.uploadColor)
                    .frame(width: 72, alignment: .trailing)
            } else {
                let cpuValue = processSortMode == .cpuTotal
                    ? snap.cpuPercent / Double(system.processMonitor.processorCount)
                    : snap.cpuPercent
                Text(String(format: "%.1f%%", cpuValue))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(cpuPercentColor(cpuValue))

                Text(formatBytes(snap.rssBytes, dataUnit: settings.dataUnit))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.memoryColor)
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Color.downloadColor.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func cpuPercentColor(_ pct: Double) -> Color {
        if pct < 10 { return .downloadColor }
        if pct < 40 { return .cpuColor }
        return .errorColor
    }

    private static let iconCache = NSCache<NSNumber, NSImage>()
    private static let nameCacheLimit = 200
    private static let nameCacheLock = NSLock()
    private static var nameCache: [Int32: String] = [:]
    private static var nameCachePIDs: Set<Int32> = []

    private func processIcon(for pid: Int32) -> NSImage? {
        let key = NSNumber(value: pid)
        if let cached = Self.iconCache.object(forKey: key) { return cached }
        guard let icon = NSRunningApplication(processIdentifier: pid)?.icon else { return nil }
        Self.iconCache.setObject(icon, forKey: key)
        return icon
    }

    private func processDisplayName(for snap: ProcessSnapshot) -> String {
        Self.nameCacheLock.lock()
        defer { Self.nameCacheLock.unlock() }
        if let cached = Self.nameCache[snap.pid] { return cached }
        if let app = NSRunningApplication(processIdentifier: snap.pid), let name = app.localizedName, !name.isEmpty {
            if Self.nameCache.count >= Self.nameCacheLimit {
                Self.nameCache.removeAll()
            }
            Self.nameCache[snap.pid] = name
            return name
        }
        return snap.name
    }

    private static func invalidateProcessCache() {
        iconCache.removeAllObjects()
        nameCacheLock.lock(); nameCache.removeAll(); nameCacheLock.unlock()
    }

    // MARK: - Actions

    private var actionsSection: some View {
        HStack(spacing: 2) {
            bottomActionRow(icon: "gearshape", text: L10n.tr("Settings")) {
                openWindow(id: "settings")
                NSApp.activate()
            }
            bottomActionRow(icon: "chart.bar.fill", text: L10n.tr("Traffic Stats")) {
                openWindow(id: "trafficStats")
                NSApp.activate()
            }
            Spacer(minLength: 16)
            bottomActionRow(icon: "xmark", text: L10n.tr("Exit"), destructive: true) {
                engine.stop(); system.stop()
                DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.md)
    }

    private func bottomActionRow(icon: String, text: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(destructive ? .errorColor : theme.textMuted)
                Text(text)
                    .font(.system(size: 12))
                    .foregroundColor(destructive ? .errorColor : theme.textSecondary)
            }
            .frame(width: 72)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.glass(.ghost))
        .accessibilityLabel(text)
    }
}
