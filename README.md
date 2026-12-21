# CleanDr0p

A fast, lightweight native macOS drag-and-drop uninstaller built with **Swift 5.9+**, **SwiftUI**, and **AppKit** (targeting **macOS 13+**).

Drop any `.app` bundle or arbitrary folder into CleanDr0p to discover its associated leftover files across macOS Library locations, review exact paths and sizes, safely move items to the Trash (or delete permanently), and optionally retry permission-protected `/Library` leftovers with macOS administrator privileges.

---

## Features

- **Single-Window Dark-Mode Utility (~480×560)** with translucent `.ultraThinMaterial` + `NSVisualEffectView` vibrancy.
- **Drag-and-Drop + Browse (`⌘O`)**: Drop `.app` bundles, folders, or files onto the window or Dock icon, or click **Browse…**.
- **Comprehensive Leftover Discovery**:
  - Parses `Contents/Info.plist` for `CFBundleIdentifier`, `CFBundleName`, `CFBundleDisplayName`, `CFBundleExecutable`, `CFBundleShortVersionString`, and a safely filtered vendor token.
  - Scans user `~/Library` (`Application Support`, `Caches`, `Preferences` + `ByHost`, `Saved Application State`, `Logs`, `Containers`, `Group Containers`, `HTTPStorages`, `WebKit`, `Cookies`, `LaunchAgents`, `Application Scripts`).
  - Scans system `/Library` (`Application Support`, `Caches`, `Preferences`, `LaunchAgents`, `LaunchDaemons`, `Logs`, `PrivilegedHelperTools`).
  - Scans per-user caches/temp folders inside `/private/var/folders`, gracefully skipping permission-denied locations.
  - Supports dropped regular folders with recursive size calculation and optional exact-name matching (for unique names ≥ 5 characters, excluding generic names like `build`, `dist`, `src`, `temp`, `downloads`, `documents`, `desktop`).
- **Running App Guard**: Detects running processes via `NSWorkspace.shared.runningApplications` and offers one-click **Quit App**, **Force**, or automatic quit before removal.
- **Safety Guardrails**:
  - Hard-blocks system-critical roots (`/System`, `/usr`, `/bin`, `/sbin`, `/Library/Apple`, `/Applications`, `~/Library`, home directory, and Apple Cryptex system apps like Safari) and CleanDr0p itself.
  - Never follows symlinks outside target directories during size calculation or removal.
  - Single-prompt privileged removal fallback (`NSAppleScript` with `with administrator privileges`) using POSIX single-quoted paths and `chown -h` for safe Trash moves.
  - Zero-crash error handling: locked/skipped items are reported clearly in the completion summary.

---

## Quick Start (Apple Silicon & Intel macOS)

### Prerequisites
- macOS 13.0+ (Ventura or newer)
- Xcode 15+ or Swift 5.9+ Command Line Tools (`xcode-select --install`)

### Build & Run
```bash
# Build release bundle at ./build/CleanDr0p.app
./build.sh

# Build and install directly into /Applications/CleanDr0p.app
./build.sh --install

# Build, install, and launch
./build.sh --install --open

# Build a universal binary (arm64 + x86_64)
./build.sh --universal
```

### Run Unit Tests
```bash
swift test
```

### Open in Xcode
Open `Package.swift` directly in Xcode to inspect, debug, run previews, or execute tests.

---

## Entitlements & Full Disk Access

CleanDr0p is configured in `Resources/CleanDr0p.entitlements` with:
- `com.apple.security.app-sandbox = false` (App Sandbox disabled so it can scan and clean leftovers across `~/Library` and `/Library`).
- `com.apple.security.automation.apple-events = true` (used only when you click **Remove with Admin Privileges…** for protected `/Library` leftovers).

Some macOS directories (such as certain sandboxed `Containers`, `Group Containers`, or another user's `/private/var/folders`) are protected by TCC. CleanDr0p handles denied directories gracefully and displays a subtle **Full Disk Access…** shortcut when any folders are skipped:

1. Open **System Settings → Privacy & Security → Full Disk Access**.
2. Click **+**, choose `/Applications/CleanDr0p.app`, and toggle it **On**.
3. Re-run the scan in CleanDr0p.

---

## Project Structure

```text
CleanDr0p/
├── Package.swift
├── build.sh
├── Resources/
│   ├── Info.plist
│   └── CleanDr0p.entitlements
├── Scripts/
│   └── generate_icon.swift
├── Sources/
│   ├── CleanDr0pCore/
│   │   ├── Models/
│   │   │   └── ScanResult.swift
│   │   └── Services/
│   │       ├── SizeCalculator.swift
│   │       ├── ScannerService.swift
│   │       └── RemovalService.swift
│   └── CleanDr0p/
│       ├── CleanDr0pApp.swift
│       ├── ViewModels/
│       │   └── AppViewModel.swift
│       └── Views/
│           ├── WindowAccessor.swift
│           ├── ContentView.swift
│           ├── DropZoneView.swift
│           ├── ReviewView.swift
│           └── SummaryView.swift
└── Tests/
    └── CleanDr0pTests/
        ├── SafetyGuardrailsTests.swift
        ├── ScannerMatchingTests.swift
        └── SizeCalculatorTests.swift
```

---

## Verification Notes

This project was authored on Linux without a macOS `swiftc`/Xcode toolchain available in the build environment. Shell syntax, XML property lists, bracket balancing, macOS 13+ API usage, Swift concurrency rules, and public module exports were statically verified. On macOS, run `swift test` and `./build.sh` to compile and verify the bundle.
