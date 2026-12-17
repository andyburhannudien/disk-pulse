import DiskPulseCore
import Foundation
import os

struct CachedScanSnapshot: Codable {
    let timestamp: Date
    let reports: [DiskReport]
}

final class ScanCacheStore {
    static let maxLogBytes: UInt64 = 512 * 1024 // 512 KB

    private let cacheURL: URL
    private let logURL: URL
    private let logger = Logger(subsystem: "dev.diskpulse", category: "scancache")

    init() {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = base.appendingPathComponent("DiskPulse", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        self.cacheURL = directory.appendingPathComponent("last-scan.json")
        self.logURL = directory.appendingPathComponent("scan.log")
    }

    func loadLatest() -> CachedScanSnapshot? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(CachedScanSnapshot.self, from: data)
        } catch {
            logger.error("Failed to load scan cache: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func save(_ reports: [DiskReport], at date: Date) {
        let snapshot = CachedScanSnapshot(timestamp: date, reports: reports)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            logger.error("Failed to save scan cache: \(error.localizedDescription, privacy: .public)")
        }

        appendLog(reports, at: date)
    }

    func clear() {
        try? FileManager.default.removeItem(at: cacheURL)
        try? FileManager.default.removeItem(at: logURL)
    }

    private func appendLog(_ reports: [DiskReport], at date: Date) {
        let iso = ISO8601DateFormatter().string(from: date)
        let summaries = reports.map { report -> String in
            if let m = report.nvmeMetrics {
                return "\(report.deviceIdentifier)(\(report.protocolType)): \(m.healthPercentage)% \(m.healthGrade.rawValue) temp=\(String(format: "%.1fC", m.temperatureCelsius)) tbw=\(String(format: "%.2fTB", m.tbw))"
            }
            return "\(report.deviceIdentifier)(\(report.protocolType)): SMART=\(report.smartStatus)"
        }
        let line = "[\(iso)] " + summaries.joined(separator: " | ") + "\n"

        guard let lineData = line.data(using: .utf8) else { return }

        if let attrs = try? FileManager.default.attributesOfItem(atPath: logURL.path),
           let size = attrs[.size] as? UInt64,
           size > Self.maxLogBytes {
            // Keep the newest half when rotating
            if let existing = try? Data(contentsOf: logURL),
               existing.count > Int(Self.maxLogBytes / 2) {
                let tail = existing.suffix(Int(Self.maxLogBytes / 2))
                try? tail.write(to: logURL, options: .atomic)
            }
        }

        if FileManager.default.fileExists(atPath: logURL.path),
           let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: lineData)
        } else {
            try? lineData.write(to: logURL, options: .atomic)
        }
    }
}
