import Combine
import DiskPulseCore
import Foundation

final class MonitorStore: ObservableObject {
    @Published private(set) var reports: [DiskReport] = []
    @Published private(set) var isScanning = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var history: [String: [ThermalSample]] = [:]

    @Published var selectedDiskID: String? {
        didSet { onUpdate?() }
    }

    let settings: AppSettings
    var onUpdate: (() -> Void)?

    private let historyStore: HistoryStore
    private let scanCacheStore = ScanCacheStore()
    private let notifications: NotificationService
    private let scanQueue = DispatchQueue(label: "dev.diskpulse.scan", qos: .utility)
    private let minimumManualRefreshInterval: TimeInterval = 5
    private var timer: Timer?
    private var previousReports: [String: DiskReport] = [:]

    init(settings: AppSettings, historyStore: HistoryStore, notifications: NotificationService) {
        self.settings = settings
        self.historyStore = historyStore
        self.notifications = notifications
        self.history = historyStore.samples
        self.selectedDiskID = settings.preferredDiskID

        if let cached = scanCacheStore.loadLatest(), !cached.reports.isEmpty {
            self.reports = cached.reports
            self.lastUpdated = cached.timestamp
            self.previousReports = Dictionary(cached.reports.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
            if self.selectedDiskID == nil {
                self.selectedDiskID = self.primaryReport?.id
            }
        }
    }

    var primaryReport: DiskReport? {
        if let preferred = settings.preferredDiskID,
           let match = reports.first(where: { $0.id == preferred }) {
            return match
        }
        return reports.first(where: { $0.isInternal && $0.isNVMe })
            ?? reports.first(where: { $0.isNVMe })
            ?? reports.first
    }

    var selectedReport: DiskReport? {
        if let id = selectedDiskID, let match = reports.first(where: { $0.id == id }) {
            return match
        }
        return primaryReport
    }

    func refresh(force: Bool = false) {
        guard !isScanning else { return }

        if let last = lastUpdated {
            let elapsed = Date().timeIntervalSince(last)
            let minAge = force ? minimumManualRefreshInterval : max(15, settings.refreshInterval * 0.8)
            if !reports.isEmpty && elapsed < minAge {
                return
            }
        }

        isScanning = true
        lastError = nil

        scanQueue.async { [weak self] in
            let scanned = DiskPulseScanner.scanAllDisks()
            DispatchQueue.main.async {
                self?.apply(scanned)
            }
        }
    }

    func startAutoRefresh() {
        stopAutoRefresh()

        let interval = settings.refreshInterval
        guard interval >= 5 else { return }

        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer.tolerance = min(5, interval * 0.1)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopAutoRefresh() {
        timer?.invalidate()
        timer = nil
    }

    func restartTimer() {
        startAutoRefresh()
    }

    func clearHistory() {
        historyStore.clear()
        history = [:]
    }

    private func apply(_ scanned: [DiskReport]) {
        isScanning = false

        guard !scanned.isEmpty else {
            lastError = "No disks could be scanned."
            onUpdate?()
            return
        }

        let merged = scanned.map { report -> DiskReport in
            guard report.nvmeMetrics == nil else { return report }
            let previous = previousReports[report.id]
                ?? previousReports.values.first(where: {
                    $0.mediaName == report.mediaName && $0.totalSizeBytes == report.totalSizeBytes && $0.nvmeMetrics != nil
                })
            guard let prev = previous, let prevMetrics = prev.nvmeMetrics else {
                return report
            }
            return DiskReport(
                deviceIdentifier: report.deviceIdentifier,
                deviceNode: report.deviceNode,
                mediaName: report.mediaName,
                protocolType: report.protocolType,
                isSolidState: report.isSolidState,
                isInternal: report.isInternal,
                totalSizeBytes: report.totalSizeBytes,
                totalSizeFormatted: report.totalSizeFormatted,
                smartStatus: prev.smartStatus,
                nvmeMetrics: prevMetrics
            )
        }

        let now = Date()
        reports = merged
        lastUpdated = now
        lastError = nil
        scanCacheStore.save(merged, at: now)

        historyStore.persistenceEnabled = settings.keepHistory
        for report in merged where report.nvmeMetrics != nil {
            history[report.id] = historyStore.record(report, at: now)
        }

        if let id = selectedDiskID, !merged.contains(where: { $0.id == id }) {
            selectedDiskID = nil
        }
        if selectedDiskID == nil {
            selectedDiskID = primaryReport?.id
        }

        notifications.evaluate(reports: merged, previous: previousReports, settings: settings)
        previousReports = Dictionary(merged.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        onUpdate?()
    }
}
