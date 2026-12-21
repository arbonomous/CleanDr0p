# CleanDr0p

A fast, lightweight native macOS drag-and-drop uninstaller built with **Swift 5.9+**, **SwiftUI**, and **AppKit** (targeting **macOS 13+**), featuring an **Obsidian Glass** interface and one-click **GitHub Releases auto-updates**.

Drop any `.app` bundle or arbitrary folder into CleanDr0p to discover its associated leftover files across macOS Library locations, review exact paths and sizes, safely move items to the Trash (or delete permanently), and optionally retry permission-protected `/Library` leftovers with macOS administrator privileges.

---

## Features

- **Obsidian Glass Design (~488×580):** Raycast-inspired dark translucent glass canvas with reactive top radial ambient spotlight, specular 1px top-highlight cards, animated concentric radar-ring drop hero with a bespoke droplet emblem, tactile custom checkboxes, and row hover actions.
- **One-Click Auto-Updater (`⌘U`):**
  - Silently checks the rolling `latest` GitHub Release manifest on launch (zero API rate-limit issues).
  - Highlights the header **Update** pill with a glowing cyan indicator when a newer commit is published.
  - Compact popover shows installed vs. latest version/SHA, recent commit notes, live download progress, SHA-256 verification (`CryptoKit`), atomic `.app` swap (with admin fallback if needed), and automatic relaunch.
- **Drag-and-Drop + Browse (`⌘O`):** Drop `.app` bundles, folders, or files onto the window or Dock icon, or click **Browse…**.
- **Comprehensive Leftover Discovery:**
  - Parses `Contents/Info.plist` for `CFBundleIdentifier`, `CFBundleName`, `CFBundleDisplayName`, `CFBundleExecutable`, `CFBundleShortVersionString`, and a safely filtered vendor token.
  - Scans user `~/Library` (`Application Support`, `Caches`, `Preferences` + `ByHost`, `Saved Application State`, `Logs`, `Containers`, `Group Containers`, `HTTPStorages`, `WebKit`, `Cookies`, `LaunchAgents`, `Application Scripts`).
  - Scans system `/Library` (`Application Support`, `Caches`, `Preferences`, `LaunchAgents`, `LaunchDaemons`, `Logs`, `PrivilegedHelperTools`).
  - Scans per-user caches/temp folders inside `/private/var/folders`, gracefully skipping permission-denied locations.
  - Supports dropped regular folders with recursive size calculation and optional exact-name matching (for unique names ≥ 5 characters, excluding generic names like `build`, `dist`, `src`, `temp`, `downloads`, `documents`, `desktop`).
- **Running App Guard:** Detects running processes via `NSWorkspace.shared.runningApplications` and offers one-click **Quit App**, **Force**, or automatic quit before removal.
- **Safety Guardrails:**
  - Hard-blocks system-critical roots (`/System`, `/usr`, `/bin`, `/sbin`, `/Library/Apple`, `/Applications`, `~/Library`, home directory, and Apple Cryptex system apps like Safari) and CleanDr0p itself.
  - Never follows symlinks outside target directories during size calculation or removal.
  - Single-prompt privileged removal fallback (`NSAppleScript` with `with administrator privileges`) using POSIX single-quoted paths and `chown -h` for safe Trash moves.
  - Zero-crash error handling: locked/skipped items are reported clearly in the completion summary.

---

## Quick Start

### Option A: Download Prebuilt Universal App (Recommended)
Every push to `main` triggers [`.github/workflows/release.yml`](.github/workflows/release.yml), which runs `swift test`, builds a universal (`arm64` + `x86_64`) `CleanDr0p.app`, computes SHA-256, and publishes to the rolling [`latest` GitHub Release](https://github.com/arbonomous/CleanDr0p/releases/tag/latest).

Download `CleanDr0p-universal.zip`, unzip, drag `CleanDr0p.app` to `/Applications`, and launch. Future updates appear automatically inside the app's **Update** pill.

### Option B: Build from Source (Apple Silicon & Intel macOS)
Requires macOS 13.0+ and Xcode 15+ (or Swift 5.9+ Command Line Tools).

```bash
git clone https://github.com/arbonomous/CleanDr0p.git ~/CleanDr0p
cd ~/CleanDr0p
swift test
./build.sh --install --open
```

Other build flags:
```bash
# Build local release bundle at ./build/CleanDr0p.app
./build.sh

# Build a universal binary (arm64 + x86_64) via lipo
./build.sh --universal
```

---

## Entitlements & Full Disk Access

CleanDr0p is configured in `Resources/CleanDr0p.entitlements` with:
- `com.apple.security.app-sandbox = false` (App Sandbox disabled so it can scan and clean leftovers across `~/Library` and `/Library`).
- `com.apple.security.automation.apple-events = true` (used only for privileged `/Library` leftover removal or admin-swapping an update inside a root-owned `/Applications`).

Some macOS directories (such as sandboxed `Containers`, `Group Containers`, or another user's `/private/var/folders`) are protected by TCC. CleanDr0p handles denied directories gracefully and shows a **Full Disk Access…** shortcut when folders are skipped:

1. Open **System Settings → Privacy & Security → Full Disk Access**.
2. Click **+**, choose `/Applications/CleanDr0p.app`, and toggle it **On**.
3. Re-run the scan in CleanDr0p.

---

## Project Structure

```text
CleanDr0p/
├── .github/workflows/
│   └── release.yml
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
│   │       ├── RemovalService.swift
│   │       └── UpdaterService.swift
│   └── CleanDr0p/
│       ├── CleanDr0pApp.swift
│       ├── ViewModels/
│       │   └── AppViewModel.swift
│       └── Views/
│           ├── DesignSystem.swift
│           ├── WindowAccessor.swift
│           ├── UpdatePopoverView.swift
│           ├── ContentView.swift
│           ├── DropZoneView.swift
│           ├── ReviewView.swift
│           └── SummaryView.swift
└── Tests/
    └── CleanDr0pTests/
        ├── SafetyGuardrailsTests.swift
        ├── ScannerMatchingTests.swift
        ├── SizeCalculatorTests.swift
        └── UpdaterServiceTests.swift
```
