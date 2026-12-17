import DiskPulseATASMART
import Foundation
import os

public struct NVMeSMARTMetrics: Codable, Sendable {
    public let availableSpare: Int
    public let availableSpareThreshold: Int
    public let percentageUsed: Int
    public let temperatureKelvin: Int
    public let temperatureCelsius: Double
    public let temperatureFahrenheit: Double

    public let dataUnitsWrittenRaw: UInt64
    public let dataUnitsReadRaw: UInt64
    public let tbw: Double // Terabytes Written
    public let tbr: Double // Terabytes Read

    public let hostReadCommands: UInt64
    public let hostWriteCommands: UInt64

    public let controllerBusyTimeMinutes: UInt64
    public let powerCycles: UInt64
    public let powerOnHours: UInt64
    public let unsafeShutdowns: UInt64
    public let mediaErrors: UInt64
    public let numErrorInfoEntries: UInt64

    /// Full 128-bit data-unit counters, safe above the 64-bit boundary.
    public let dataUnitsWrittenTotal: Double
    public let dataUnitsReadTotal: Double

    public init(
        availableSpare: Int,
        availableSpareThreshold: Int,
        percentageUsed: Int,
        temperatureKelvin: Int,
        temperatureCelsius: Double,
        temperatureFahrenheit: Double,
        dataUnitsWrittenRaw: UInt64,
        dataUnitsReadRaw: UInt64,
        tbw: Double,
        tbr: Double,
        hostReadCommands: UInt64,
        hostWriteCommands: UInt64,
        controllerBusyTimeMinutes: UInt64,
        powerCycles: UInt64,
        powerOnHours: UInt64,
        unsafeShutdowns: UInt64,
        mediaErrors: UInt64,
        numErrorInfoEntries: UInt64,
        dataUnitsWrittenTotal: Double = 0,
        dataUnitsReadTotal: Double = 0
    ) {
        self.availableSpare = availableSpare
        self.availableSpareThreshold = availableSpareThreshold
        self.percentageUsed = percentageUsed
        self.temperatureKelvin = temperatureKelvin
        self.temperatureCelsius = temperatureCelsius
        self.temperatureFahrenheit = temperatureFahrenheit
        self.dataUnitsWrittenRaw = dataUnitsWrittenRaw
        self.dataUnitsReadRaw = dataUnitsReadRaw
        self.tbw = tbw
        self.tbr = tbr
        self.hostReadCommands = hostReadCommands
        self.hostWriteCommands = hostWriteCommands
        self.controllerBusyTimeMinutes = controllerBusyTimeMinutes
        self.powerCycles = powerCycles
        self.powerOnHours = powerOnHours
        self.unsafeShutdowns = unsafeShutdowns
        self.mediaErrors = mediaErrors
        self.numErrorInfoEntries = numErrorInfoEntries
        self.dataUnitsWrittenTotal = dataUnitsWrittenTotal
        self.dataUnitsReadTotal = dataUnitsReadTotal
    }

    public var healthPercentage: Int {
        return max(0, 100 - percentageUsed)
    }

    public var dailyWriteRateGB: Double {
        guard powerOnHours > 0 else { return 0 }
        let totalGigabytes = tbw * 1024.0
        let days = Double(powerOnHours) / 24.0
        return totalGigabytes / max(1.0, days)
    }

    public var thermalStatus: String {
        if temperatureCelsius < 45 {
            return "Cool"
        } else if temperatureCelsius < 60 {
            return "Normal"
        } else if temperatureCelsius < 70 {
            return "Warm"
        } else {
            return "Hot (Warning)"
        }
    }

    public var isThermalWarning: Bool {
        return temperatureCelsius >= 65
    }

    public var isSpareCritical: Bool {
        return availableSpare < availableSpareThreshold
    }

    public var healthGrade: HealthGrade {
        if mediaErrors > 0 || isSpareCritical {
            return .critical
        } else if percentageUsed >= 90 || availableSpare < 80 {
            return .warning
        } else if percentageUsed >= 70 {
            return .fair
        } else if percentageUsed >= 20 {
            return .good
        } else {
            return .excellent
        }
    }
}

public enum HealthGrade: String, Codable, Sendable, CaseIterable {
    case excellent = "EXCELLENT"
    case good = "GOOD"
    case fair = "FAIR"
    case warning = "WARNING"
    case critical = "CRITICAL"

    /// Higher values are worse. Used to detect degradation between scans.
    public var severityRank: Int {
        switch self {
        case .excellent: return 0
        case .good: return 1
        case .fair: return 2
        case .warning: return 3
        case .critical: return 4
        }
    }
}

public enum BasicHealthStatus: String, Codable, Sendable {
    case verified = "VERIFIED"
    case failing = "FAILING"
    case unsupported = "UNSUPPORTED"
    case unknown = "UNKNOWN"
}

public struct DiskReport: Codable, Identifiable, Sendable {
    public let deviceIdentifier: String
    public let deviceNode: String
    public let mediaName: String
    public let protocolType: String
    public let isSolidState: Bool
    public let isInternal: Bool
    public let totalSizeBytes: Int64
    public let totalSizeFormatted: String
    public let smartStatus: String
    public let nvmeMetrics: NVMeSMARTMetrics?

    public var id: String { deviceIdentifier }

    public var isNVMe: Bool {
        return nvmeMetrics != nil
    }

    public var basicHealthStatus: BasicHealthStatus {
        let normalized = smartStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized == "verified" {
            return .verified
        } else if normalized.contains("fail") {
            return .failing
        } else if normalized.contains("not supported") {
            return .unsupported
        }
        return .unknown
    }

    public var effectiveGrade: HealthGrade? {
        if let metrics = nvmeMetrics {
            return metrics.healthGrade
        }
        switch basicHealthStatus {
        case .verified:
            return .good
        case .failing:
            return .critical
        case .unsupported, .unknown:
            return nil
        }
    }

    public var healthSummaryLabel: String {
        if let metrics = nvmeMetrics {
            return "\(metrics.healthPercentage)%"
        }
        return smartStatus
    }

    public init(
        deviceIdentifier: String,
        deviceNode: String,
        mediaName: String,
        protocolType: String,
        isSolidState: Bool,
        isInternal: Bool,
        totalSizeBytes: Int64,
        totalSizeFormatted: String,
        smartStatus: String,
        nvmeMetrics: NVMeSMARTMetrics?
    ) {
        self.deviceIdentifier = deviceIdentifier
        self.deviceNode = deviceNode
        self.mediaName = mediaName
        self.protocolType = protocolType
        self.isSolidState = isSolidState
        self.isInternal = isInternal
        self.totalSizeBytes = totalSizeBytes
        self.totalSizeFormatted = totalSizeFormatted
        self.smartStatus = smartStatus
        self.nvmeMetrics = nvmeMetrics
    }
}

public class DiskPulseScanner {
    private static let logger = Logger(subsystem: "dev.diskpulse", category: "scanner")

    /// NVMe specification: one data unit is 1000 × 512 bytes.
    public static let dataUnitBytes: Double = 512_000.0

    public static func getDiskIdentifiers() -> [String] {
        guard let data = runDiskutil(["list", "-plist"]),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let allDisks = plist["WholeDisks"] as? [String] else {
            logger.error("Unable to list whole disks; falling back to disk0")
            return ["disk0"]
        }
        return allDisks
    }

    /// Scans every physical whole disk, removes duplicates, and puts internal NVMe drives first.
    public static func scanAllDisks() -> [DiskReport] {
        var seen = Set<String>()
        var reports: [DiskReport] = []

        for identifier in getDiskIdentifiers() where seen.insert(identifier).inserted {
            guard let plist = infoPlist(identifier) else { continue }

            // Skip synthesized APFS containers/volumes; they inherit the physical disk's SMART data.
            guard (plist["VirtualOrPhysical"] as? String) != "Virtual" else { continue }

            reports.append(makeReport(from: plist, identifier: identifier))
        }

        return reports.sorted { lhs, rhs in
            if lhs.isInternal != rhs.isInternal { return lhs.isInternal }
            if lhs.isNVMe != rhs.isNVMe { return lhs.isNVMe }
            if (lhs.effectiveGrade != nil) != (rhs.effectiveGrade != nil) {
                return lhs.effectiveGrade != nil
            }
            return lhs.deviceIdentifier.localizedStandardCompare(rhs.deviceIdentifier) == .orderedAscending
        }
    }

    /// Prefers the boot/internal NVMe disk, then any internal disk, then the first disk found.
    public static func primaryDiskIdentifier() -> String? {
        let reports = scanAllDisks()
        if let boot = reports.first(where: { $0.deviceIdentifier == "disk0" && $0.isNVMe }) {
            return boot.deviceIdentifier
        }
        return reports.first(where: { $0.isInternal && $0.isNVMe })?.deviceIdentifier
            ?? reports.first(where: { $0.isInternal })?.deviceIdentifier
            ?? reports.first?.deviceIdentifier
    }

    public static func inspectDisk(_ identifier: String) -> DiskReport? {
        guard let plist = infoPlist(identifier) else { return nil }
        return makeReport(from: plist, identifier: identifier)
    }

    private static func infoPlist(_ identifier: String) -> [String: Any]? {
        guard let data = runDiskutil(["info", "-plist", identifier]),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist
    }

    private static func makeReport(from plist: [String: Any], identifier: String) -> DiskReport {
        let devId = plist["DeviceIdentifier"] as? String ?? identifier
        let devNode = plist["DeviceNode"] as? String ?? "/dev/\(identifier)"
        let mediaName = plist["MediaName"] as? String ?? (plist["IORegistryEntryName"] as? String ?? "Unknown Drive")
        let proto = plist["BusProtocol"] as? String ?? "Unknown"
        let isSSD = plist["SolidState"] as? Bool ?? false
        let isInternal = plist["Internal"] as? Bool ?? false
        let sizeBytes = int64Value(plist["TotalSize"]) ?? int64Value(plist["Size"]) ?? 0
        var smartStatus = plist["SMARTStatus"] as? String ?? "Unknown"

        var nvmeMetrics: NVMeSMARTMetrics? = nil
        var ataThresholdExceeded = false
        if let smartDict = plist["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] as? [String: Any] {
            nvmeMetrics = metrics(from: smartDict)
        }
        if nvmeMetrics == nil {
            let ata = metricsFromATASMART(identifier: devId)
            if let ataMetrics = ata.metrics {
                nvmeMetrics = ataMetrics
                ataThresholdExceeded = ata.thresholdExceeded
                if smartStatus.lowercased() == "not supported" || smartStatus.lowercased() == "unknown" {
                    smartStatus = ataThresholdExceeded ? "Failing" : "Verified"
                }
            }
        }
        if nvmeMetrics == nil && smartStatus.lowercased() != "not supported" {
            nvmeMetrics = metricsFromSmartctl(identifier: devId)
        }

        let sizeGB = Double(sizeBytes) / 1_000_000_000.0
        let sizeFormatted = String(format: "%.1f GB", sizeGB)

        return DiskReport(
            deviceIdentifier: devId,
            deviceNode: devNode,
            mediaName: mediaName,
            protocolType: proto,
            isSolidState: isSSD,
            isInternal: isInternal,
            totalSizeBytes: sizeBytes,
            totalSizeFormatted: sizeFormatted,
            smartStatus: smartStatus,
            nvmeMetrics: nvmeMetrics
        )
    }

    /// Parses the `SMARTDeviceSpecificKeysMayVaryNotGuaranteed` dictionary from `diskutil info -plist`.
    public static func metrics(from smartDictionary: [String: Any]) -> NVMeSMARTMetrics? {
        guard smartDictionary["PERCENTAGE_USED"] != nil
                || smartDictionary["AVAILABLE_SPARE"] != nil
                || smartDictionary["DATA_UNITS_WRITTEN_0"] != nil else {
            return nil
        }

        let spare = intValue(smartDictionary["AVAILABLE_SPARE"]) ?? 100
        let spareThreshold = intValue(smartDictionary["AVAILABLE_SPARE_THRESHOLD"]) ?? 0
        let percentageUsed = intValue(smartDictionary["PERCENTAGE_USED"]) ?? 0

        let tempKelvin = intValue(smartDictionary["TEMPERATURE"]) ?? 273
        let tempC = Double(tempKelvin) - 273.15
        let tempF = (tempC * 9.0 / 5.0) + 32.0

        let writtenLow = uint64Value(smartDictionary["DATA_UNITS_WRITTEN_0"])
        let writtenHigh = uint64Value(smartDictionary["DATA_UNITS_WRITTEN_1"])
        let writtenTotal = totalDataUnits(low: writtenLow, high: writtenHigh)

        let readLow = uint64Value(smartDictionary["DATA_UNITS_READ_0"])
        let readHigh = uint64Value(smartDictionary["DATA_UNITS_READ_1"])
        let readTotal = totalDataUnits(low: readLow, high: readHigh)

        let tbw = writtenTotal * dataUnitBytes / 1_000_000_000_000.0
        let tbr = readTotal * dataUnitBytes / 1_000_000_000_000.0

        return NVMeSMARTMetrics(
            availableSpare: spare,
            availableSpareThreshold: spareThreshold,
            percentageUsed: percentageUsed,
            temperatureKelvin: tempKelvin,
            temperatureCelsius: tempC,
            temperatureFahrenheit: tempF,
            dataUnitsWrittenRaw: writtenLow,
            dataUnitsReadRaw: readLow,
            tbw: tbw,
            tbr: tbr,
            hostReadCommands: uint64Value(smartDictionary["HOST_READ_COMMANDS_0"]),
            hostWriteCommands: uint64Value(smartDictionary["HOST_WRITE_COMMANDS_0"]),
            controllerBusyTimeMinutes: uint64Value(smartDictionary["CONTROLLER_BUSY_TIME_0"]),
            powerCycles: uint64Value(smartDictionary["POWER_CYCLES_0"]),
            powerOnHours: uint64Value(smartDictionary["POWER_ON_HOURS_0"]),
            unsafeShutdowns: uint64Value(smartDictionary["UNSAFE_SHUTDOWNS_0"]),
            mediaErrors: uint64Value(smartDictionary["MEDIA_ERRORS_0"]),
            numErrorInfoEntries: uint64Value(smartDictionary["NUM_ERROR_INFO_LOG_ENTRIES_0"]),
            dataUnitsWrittenTotal: writtenTotal,
            dataUnitsReadTotal: readTotal
        )
    }

    public struct ATAAttribute: Sendable {
        public let id: UInt8
        public let currentValue: UInt8
        public let worstValue: UInt8
        public let rawValue: UInt64

        public init(id: UInt8, currentValue: UInt8, worstValue: UInt8, rawValue: UInt64) {
            self.id = id
            self.currentValue = currentValue
            self.worstValue = worstValue
            self.rawValue = rawValue
        }
    }

    private static func metricsFromATASMART(identifier: String) -> (metrics: NVMeSMARTMetrics?, thresholdExceeded: Bool) {
        let result = identifier.withCString { cStr in
            diskpulse_read_ata_smart(cStr)
        }
        guard result.found, result.smart_capable, result.attribute_count > 0 else {
            return (nil, false)
        }

        let tupleMirror = Mirror(reflecting: result.attributes)
        var attrs: [ATAAttribute] = []
        attrs.reserveCapacity(Int(result.attribute_count))
        for (index, child) in tupleMirror.children.enumerated() {
            if index >= Int(result.attribute_count) { break }
            if let a = child.value as? DiskPulseATAAttribute {
                attrs.append(ATAAttribute(
                    id: a.attribute_id,
                    currentValue: a.current_value,
                    worstValue: a.worst_value,
                    rawValue: a.raw_value
                ))
            }
        }

        return (metrics(fromATAAttributes: attrs, thresholdExceeded: result.threshold_exceeded), result.threshold_exceeded)
    }

    /// Maps standard ATA S.M.A.R.T. attributes (from SATA SSDs) into `NVMeSMARTMetrics`.
    public static func metrics(fromATAAttributes attributes: [ATAAttribute], thresholdExceeded: Bool = false) -> NVMeSMARTMetrics? {
        guard !attributes.isEmpty else { return nil }
        let byID = Dictionary(attributes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        // Remaining life / health % (prioritize standard SSD wear attributes)
        let remainingHealth: Int
        if let a231 = byID[231], a231.currentValue <= 100 {
            // SSD Life Left (Kingston / SandForce / Crucial)
            remainingHealth = Int(a231.currentValue)
        } else if let a169 = byID[169], a169.currentValue <= 100 {
            // Remaining Life Left (SK hynix / Phison)
            remainingHealth = Int(a169.currentValue)
        } else if let a201 = byID[201], a201.currentValue <= 100 {
            // Percent Lifetime Remaining (SanDisk / WD)
            remainingHealth = Int(a201.currentValue)
        } else if let a202 = byID[202], a202.currentValue <= 100 {
            // Percentage of Lifetime Used / Remaining (Crucial / Micron)
            remainingHealth = Int(a202.currentValue)
        } else if let a177 = byID[177], a177.currentValue <= 100 {
            // Wear Leveling Count (Samsung / SK hynix)
            remainingHealth = Int(a177.currentValue)
        } else if let a233 = byID[233], a233.currentValue <= 100 {
            // Media Wearout Indicator (Intel / Micron)
            remainingHealth = Int(a233.currentValue)
        } else if let a173 = byID[173], a173.currentValue <= 100 {
            // Average Block Erase Count normalized value (SanDisk)
            remainingHealth = Int(a173.currentValue)
        } else {
            remainingHealth = 100
        }

        let percentageUsed = max(0, min(100, 100 - remainingHealth))

        // Spare reserve
        let spare: Int
        if thresholdExceeded {
            spare = 0
        } else if let a232 = byID[232], a232.currentValue <= 100 {
            spare = Int(a232.currentValue)
        } else if let a180 = byID[180], a180.currentValue <= 100 {
            spare = Int(a180.currentValue)
        } else {
            spare = 100
        }
        let spareThreshold = thresholdExceeded ? 10 : 0

        // Temperature (ID 194 Temperature_Celsius or ID 190 Airflow_Temperature_Cel)
        let tempC: Double
        if let tempAttr = byID[194] ?? byID[190] {
            let lowByte = Int(tempAttr.rawValue & 0xFF)
            if lowByte > 0 && lowByte < 110 {
                tempC = Double(lowByte)
            } else if tempAttr.currentValue > 0 && tempAttr.currentValue < 110 {
                tempC = Double(tempAttr.currentValue)
            } else {
                tempC = 30.0
            }
        } else {
            tempC = 30.0
        }
        let tempK = Int(round(tempC + 273.15))
        let tempF = (tempC * 9.0 / 5.0) + 32.0

        // Operational counters
        let powerOnHours = (byID[9]?.rawValue ?? 0) & 0xFFFF_FFFF
        let powerCycles = (byID[12]?.rawValue ?? 0) & 0xFFFF_FFFF
        let unsafeShutdowns = ((byID[174] ?? byID[192])?.rawValue ?? 0) & 0xFFFF_FFFF

        // Errors: Reallocated (5), Uncorrectable (187), Offline Uncorrectable (198)
        let reallocated = byID[5]?.rawValue ?? 0
        let uncorrectable = byID[187]?.rawValue ?? 0
        let offlineUncorrectable = byID[198]?.rawValue ?? 0
        let mediaErrors = reallocated + uncorrectable + offlineUncorrectable

        // Host writes/reads (ID 241 / 242)
        // Standard ATA 241/242 is 512-byte LBAs when large (>100M), or GiB when smaller (e.g. SanDisk ID 249 GiB)
        let raw241 = byID[241]?.rawValue ?? 0
        let raw242 = byID[242]?.rawValue ?? 0
        let tbw: Double
        let writtenUnits: UInt64
        if raw241 > 100_000_000 {
            let bytes = Double(raw241) * 512.0
            tbw = bytes / 1_000_000_000_000.0
            writtenUnits = UInt64(bytes / dataUnitBytes)
        } else if let raw249 = byID[249]?.rawValue, raw249 > 0 {
            // SanDisk Total_Writes_GiB
            let bytes = Double(raw249) * 1_073_741_824.0
            tbw = bytes / 1_000_000_000_000.0
            writtenUnits = UInt64(bytes / dataUnitBytes)
        } else if raw241 > 0 {
            // 32MiB units (common on some SATA controllers)
            let bytes = Double(raw241) * 33_554_432.0
            tbw = bytes / 1_000_000_000_000.0
            writtenUnits = UInt64(bytes / dataUnitBytes)
        } else {
            tbw = 0
            writtenUnits = 0
        }

        let tbr: Double
        let readUnits: UInt64
        if raw242 > 100_000_000 {
            let bytes = Double(raw242) * 512.0
            tbr = bytes / 1_000_000_000_000.0
            readUnits = UInt64(bytes / dataUnitBytes)
        } else if raw242 > 0 {
            let bytes = Double(raw242) * 33_554_432.0
            tbr = bytes / 1_000_000_000_000.0
            readUnits = UInt64(bytes / dataUnitBytes)
        } else {
            tbr = 0
            readUnits = 0
        }

        return NVMeSMARTMetrics(
            availableSpare: spare,
            availableSpareThreshold: spareThreshold,
            percentageUsed: percentageUsed,
            temperatureKelvin: tempK,
            temperatureCelsius: tempC,
            temperatureFahrenheit: tempF,
            dataUnitsWrittenRaw: writtenUnits,
            dataUnitsReadRaw: readUnits,
            tbw: tbw,
            tbr: tbr,
            hostReadCommands: 0,
            hostWriteCommands: 0,
            controllerBusyTimeMinutes: 0,
            powerCycles: powerCycles,
            powerOnHours: powerOnHours,
            unsafeShutdowns: unsafeShutdowns,
            mediaErrors: mediaErrors,
            numErrorInfoEntries: 0,
            dataUnitsWrittenTotal: Double(writtenUnits),
            dataUnitsReadTotal: Double(readUnits)
        )
    }

    private static func metricsFromSmartctl(identifier: String) -> NVMeSMARTMetrics? {
        let candidates = ["/opt/homebrew/bin/smartctl", "/usr/local/bin/smartctl", "/usr/bin/smartctl"]
        guard let executable = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["-a", "-j", "/dev/\(identifier)"]
        process.standardError = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            return parseSmartctlJSON(json)
        } catch {
            return nil
        }
    }

    private static func parseSmartctlJSON(_ json: [String: Any]) -> NVMeSMARTMetrics? {
        if let nvmeLog = json["nvme_smart_health_information_log"] as? [String: Any] {
            let spare = intValue(nvmeLog["available_spare"]) ?? 100
            let spareThreshold = intValue(nvmeLog["available_spare_threshold"]) ?? 0
            let percentageUsed = intValue(nvmeLog["percentage_used"]) ?? 0
            let tempC = Double(intValue(nvmeLog["temperature"]) ?? 25)
            let tempK = Int(round(tempC + 273.15))
            let tempF = (tempC * 9.0 / 5.0) + 32.0
            let writtenUnits = uint64Value(nvmeLog["data_units_written"])
            let readUnits = uint64Value(nvmeLog["data_units_read"])

            return NVMeSMARTMetrics(
                availableSpare: spare,
                availableSpareThreshold: spareThreshold,
                percentageUsed: percentageUsed,
                temperatureKelvin: tempK,
                temperatureCelsius: tempC,
                temperatureFahrenheit: tempF,
                dataUnitsWrittenRaw: writtenUnits,
                dataUnitsReadRaw: readUnits,
                tbw: Double(writtenUnits) * dataUnitBytes / 1_000_000_000_000.0,
                tbr: Double(readUnits) * dataUnitBytes / 1_000_000_000_000.0,
                hostReadCommands: uint64Value(nvmeLog["host_reads"]),
                hostWriteCommands: uint64Value(nvmeLog["host_writes"]),
                controllerBusyTimeMinutes: uint64Value(nvmeLog["controller_busy_time"]),
                powerCycles: uint64Value(nvmeLog["power_cycles"]),
                powerOnHours: uint64Value(nvmeLog["power_on_hours"]),
                unsafeShutdowns: uint64Value(nvmeLog["unsafe_shutdowns"]),
                mediaErrors: uint64Value(nvmeLog["media_errors"]),
                numErrorInfoEntries: uint64Value(nvmeLog["num_err_log_entries"]),
                dataUnitsWrittenTotal: Double(writtenUnits),
                dataUnitsReadTotal: Double(readUnits)
            )
        }

        let tempDict = json["temperature"] as? [String: Any]
        let powerOnDict = json["power_on_time"] as? [String: Any]
        let powerCycleCount = uint64Value(json["power_cycle_count"])
        guard tempDict != nil || powerOnDict != nil else { return nil }

        let tempC = Double(intValue(tempDict?["current"]) ?? 30)
        let tempK = Int(round(tempC + 273.15))
        let tempF = (tempC * 9.0 / 5.0) + 32.0
        let powerOnHours = uint64Value(powerOnDict?["hours"])

        var percentageUsed = 0
        if let ataTable = (json["ata_smart_attributes"] as? [String: Any])?["table"] as? [[String: Any]] {
            for attr in ataTable {
                let id = intValue(attr["id"])
                let name = (attr["name"] as? String ?? "").lowercased()
                if id == 231 || id == 233 || name.contains("wear") || name.contains("ssd_life_left") {
                    if let val = intValue(attr["value"]), val >= 0, val <= 100 {
                        percentageUsed = name.contains("used") ? val : max(0, 100 - val)
                        break
                    }
                }
            }
        }

        return NVMeSMARTMetrics(
            availableSpare: 100,
            availableSpareThreshold: 0,
            percentageUsed: percentageUsed,
            temperatureKelvin: tempK,
            temperatureCelsius: tempC,
            temperatureFahrenheit: tempF,
            dataUnitsWrittenRaw: 0,
            dataUnitsReadRaw: 0,
            tbw: 0,
            tbr: 0,
            hostReadCommands: 0,
            hostWriteCommands: 0,
            controllerBusyTimeMinutes: 0,
            powerCycles: powerCycleCount,
            powerOnHours: powerOnHours,
            unsafeShutdowns: 0,
            mediaErrors: 0,
            numErrorInfoEntries: 0
        )
    }

    private static func runDiskutil(_ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice

        let pipe = Pipe()
        process.standardOutput = pipe

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {
                logger.error("diskutil \(arguments.joined(separator: " "), privacy: .public) exited with \(process.terminationStatus)")
                return nil
            }
            return data
        } catch {
            logger.error("Failed to run diskutil: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func totalDataUnits(low: UInt64, high: UInt64) -> Double {
        return Double(high) * 18_446_744_073_709_551_616.0 + Double(low)
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    private static func uint64Value(_ value: Any?) -> UInt64 {
        if let value = value as? UInt64 { return value }
        if let value = value as? Int { return UInt64(bitPattern: Int64(value)) }
        if let value = value as? NSNumber { return value.uint64Value }
        return 0
    }

    private static func int64Value(_ value: Any?) -> Int64? {
        if let value = value as? Int64 { return value }
        if let value = value as? Int { return Int64(value) }
        if let value = value as? NSNumber { return value.int64Value }
        return nil
    }
}
