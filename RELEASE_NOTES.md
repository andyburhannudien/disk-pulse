# DiskPulse 1.1.2

Released 2026-12-19

## What's New

- **Native SATA S.M.A.R.T. Telemetry via IOKit `ATASMARTLib`**: DiskPulse now reads the 512-byte ATA S.M.A.R.T. attribute table directly in user space (`IOAHCIBlockStorageDevice` → `IOATASMARTInterface`), without requiring `smartctl` or root privileges.
- **Full Health Percentage & Metrics for SATA SSDs**: SATA drives (such as SanDisk, SK hynix, Samsung, Crucial, and Intel) now display health percentage, wear level, temperature, power-on hours, power cycles, unsafe shutdowns, media errors, and TBW/TBR alongside NVMe drives.
- **Persistent Scan Cache & Log**: Added `ScanCacheStore` to save the latest scan snapshot (`~/Library/Application Support/DiskPulse/last-scan.json`) and append rotating scan summaries (`scan.log`, capped at 512 KB), preventing redundant hardware polling and displaying cached metrics immediately on launch.

## Bug Fixes

- **Fixed SATA S.M.A.R.T. disappearing after the first scan (`kIOReturnNoResources` / `0xe00002be`)**: Replaced `(*plugIn)->Release(plugIn)` with `IODestroyPlugInInterface(plugIn)` in `DiskPulseATASMART.c` (with a 50 ms retry) so `IOATASMARTUserClient` resources are properly released between refreshes instead of leaking after the first scan.
- **Prevented premature driver state changes**: `SMARTReadData` is now called directly before falling back to `SMARTEnableDisableOperations(true)`, and ATA S.M.A.R.T. reads continue even if `diskutil` reports `Not Supported`, updating `smartStatus` from the live IOKit result.
- **Resilient refresh handling**: `MonitorStore` preserves the last known S.M.A.R.T. metrics on transient read failures (matching by `deviceIdentifier`, or by `mediaName` and `totalSizeBytes` if BSD names shift).

## Known Issues

- BSD disk identifiers (`disk0`, `disk1`, `disk2`) can swap across reboots; `history.json` is still keyed by `deviceIdentifier`.
- When upgrading from an earlier 1.1.2 build, replace `/Applications/DiskPulse.app` (used by the LaunchAgent) with the latest `dist/DiskPulse.app` so login launches pick up the `IODestroyPlugInInterface` fix.

---

# DiskPulse 1.1.1

Released 2026-12-17

## What's New

- **Multi-storage health detection**: Added `BasicHealthStatus` (`VERIFIED`, `FAILING`, `UNSUPPORTED`, `UNKNOWN`) and `effectiveGrade` so non-NVMe drives (such as SATA SSDs) surface their S.M.A.R.T. health status across the sidebar, detail view, popover, and CLI.
- **Optional `smartctl` fallback**: Automatically reads extended SMART counters via `smartctl -a -j` when `smartmontools` is installed and `diskutil` does not expose NVMe keys.
- **Popover storage switcher**: Added a storage selector in the menu bar popover when multiple physical disks are connected.
- **Improved non-NVMe views**: Replaced misleading partition notices with accurate protocol, location, and S.M.A.R.T. status details in both the app and `diskpulse --all`.

---

# DiskPulse 1.1.0

Released 2026-10-21

DiskPulse 1.1.0 is the first release with a native macOS GUI. The command-line tool and the `DiskPulseCore` library remain available and share the same scanning engine.

## Highlights

- Native menu bar application for macOS 12 Monterey and later
- Popover summary and a full dashboard window
- Multi-disk support, with synthesized APFS containers filtered out
- Native notifications with per-rule cooldowns
- Launch at login, 24-hour history, and JSON export
- Versioned DMG packaging with SHA-256 checksums

## What's New

### Menu bar application

- Status item showing health percentage, temperature, or both.
- Warning icon when the drive reaches `WARNING` or `CRITICAL`.
- Popover with health gauge, wear, spare reserve, TBW/TBR, daily writes, power-on hours, media errors, and a temperature chart.
- Dashboard with a physical-disk sidebar and detailed health, thermal, endurance, and integrity sections.
- Diagnostic summary with actionable recommendations.
- Raw S.M.A.R.T. JSON with copy and export actions.
- Clickable GitHub link with a repository tooltip.

### Notifications and automation

- Thermal alerts with a configurable threshold.
- Spare-block, media-error, health-drop, and grade-drop alerts.
- Per-rule cooldowns persisted across launches.
- Launch at login via a user LaunchAgent.
- Optional history persistence at `~/Library/Application Support/DiskPulse/history.json`.

### Core and CLI

- Fixed 128-bit TBW/TBR calculation. The high data-unit word is now combined safely with the low word, and negative 64-bit values no longer trap.
- Added `dataUnitsWrittenTotal` and `dataUnitsReadTotal` to the JSON output. Existing keys remain unchanged.
- `--all` now skips synthesized APFS containers and other virtual disks.
- Added `DiskPulseScanner.scanAllDisks()` and a public SMART parser for library consumers.
- CLI version bumped to 1.1.0.

## Installation

**Requirements:** macOS 12.0 or later. This build is for Intel (`x86_64`); Apple Silicon Macs can run it through Rosetta 2 if installed.

1. Download `DiskPulse-1.1.0-macos-x86_64.dmg`.
2. Verify the checksum (optional but recommended):

   ```bash
   shasum -a 256 -c DiskPulse-1.1.0-macos-x86_64.dmg.sha256
   ```

3. Open the disk image.
4. Drag `DiskPulse.app` to the `Applications` folder.
5. Launch DiskPulse from Applications and use the menu bar icon.

The CLI is bundled inside the app:

```bash
/Applications/DiskPulse.app/Contents/Resources/diskpulse --version
diskpulse --json
```

## SHA-256

```text
779ecf31fb32f3c2bad12f6b5cda540c60880c7de9edce721e6d8425133a2ad1  DiskPulse-1.1.0-macos-x86_64.dmg
```

## Compatibility and Known Issues

- This artifact is built for `x86_64` only. A native Apple Silicon or universal build is not included in this release.
- The app is ad-hoc signed and not notarized. On other Macs, Gatekeeper may require **System Settings → Privacy & Security → Open Anyway**.
- Detailed metrics require NVMe S.M.A.R.T. data. Some SATA drives and USB enclosures do not expose it.
- History is collected only while the app is running, at most once per minute.
- The app is not sandboxed because it invokes `/usr/sbin/diskutil`; Mac App Store distribution is not supported.

## Feedback

Report bugs and feature requests at:

https://github.com/andyburhannudien/disk-pulse/issues

**Full Changelog:** https://github.com/andyburhannudien/disk-pulse/compare/c5b48f8...v1.1.0
