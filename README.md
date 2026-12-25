# CleanDr0p

A fast, lightweight native macOS drag-and-drop uninstaller and project cleaner built with **Swift 5.9+**, **SwiftUI**, and **AppKit** (targeting **macOS 13+**), featuring an **Obsidian Glass** interface and one-click **GitHub Releases auto-updates**.

Drop any `.app` bundle, project folder, standalone file (`.dmg`, `.pkg`, `.zip`, scripts), or multiple items at once into CleanDr0p to uncover associated caches, editor/Xcode/AI-agent state, dotfiles, incoming symlinks, and items created around the same time.

---

## Features

- **Obsidian Glass Design (~488×580):** Translucent dark frosted glass with inline traffic-light header alignment, reactive ambient spotlight, animated concentric radar-ring drop hero, specular 1px top-highlight cards, tactile custom checkboxes, and row hover actions.
- **One-Click Auto-Updater (`⌘U`):**
  - Silently checks the rolling `latest` GitHub Release manifest on launch.
  - Highlights the header **Update** pill when a newer commit is published on `main`.
  - Compact popover shows installed vs. latest version/SHA, recent commit notes, live download progress, SHA-256 verification (`CryptoKit`), atomic `.app` swap (with admin fallback if needed), and automatic relaunch.
- **Multi-Item Drag-and-Drop + Browse (`⌘O`):** Drop `.app` bundles, project folders, standalone files, or multiple items together onto the window or Dock icon, or click **Browse…**.
- **Hybrid Linked-Item & Temporal Discovery:**
  - **Live Scan Phases & Cancel:** Streams real-time phase status (*Inspecting target & project manifests…*, *Checking Xcode, editor & agent workspaces…*, *Scanning Library locations & dotfiles…*, *Running Spotlight & creation-time correlation…*, *Calculating disk sizes…*).
  - **Project & Dev-Tool Linkage (High Confidence — checked by default):**
    - Parses `package.json`, `Package.swift`, `*.xcodeproj` / `project.pbxproj`, `pyproject.toml`, `Cargo.toml`, and `.git/config`.
    - Matches exact paths/IDs in **Xcode DerivedData** (`info.plist` `WorkspacePath`), **Xcode Archives**, **VS Code / Cursor / Windsurf** `workspaceStorage`, **Claude Code** (`~/.claude/projects`), **Python virtualenvs** (`.project` & Poetry/Pipenv), and **XDG/dotfile configs** (`~/.config`, `~/.cache`, `~/.local/share`, `~/.<name>`).
  - **macOS App Leftovers (High Confidence — checked by default):**
    - Parses `Contents/Info.plist`, filters generic vendor/app tokens, and scans all 20 user/system `~/Library` & `/Library` directories plus `/private/var/folders`.
  - **Possibly Related (Heuristic — unchecked by default):**
    - Collapsible review section with an instant **`±15m` / `±1h` / `±24h`** creation-time window switcher (default `±15m`, powered by direct smart-location scans + macOS Spotlight `mdfind`).
    - Smart noise filtering excludes Apple/personal stores (`Mail`, `Messages`, `Photos`, `Keychains`, `Safari`, `group.com.apple.*`) and deep `node_modules`/`.git`/`.build` internals; capped at the 50 closest items sorted by `|Δt|`.
    - Also finds delimited sibling names (e.g., `MyProject-backup`, `MyProject_assets`), Spotlight name matches, related dotfiles, and **incoming symlinks only** (never follows outgoing symlinks to delete external targets).
- **Running App Guard:** Detects running processes via `NSWorkspace.shared.runningApplications` and offers one-click **Quit App**, **Force**, or automatic quit before removal.
- **Safety Guardrails:**
  - Hard-blocks system roots (`/System`, `/usr`, `/bin`, `/sbin`, `/Library/Apple`, `/Applications`, `~/Library`, home root, Apple Cryptex apps, CleanDr0p itself) plus sensitive home directories/files (`~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, `~/Library/Keychains`, `Mail`, `Messages`, `Safari`, `~/.zshrc`, `~/.gitconfig`, `~/.config` root, `DerivedData` root).
  - Never follows symlinks outside targets during size calculation or removal.
  - Single-prompt privileged removal fallback (`NSAppleScript` with `with administrator privileges`) using POSIX single-quoted paths and `chown -h` for safe Trash moves.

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

---

## Entitlements & Full Disk Access

CleanDr0p is configured in `Resources/CleanDr0p.entitlements` with:
- `com.apple.security.app-sandbox = false` (allows scanning/cleaning leftovers across `~/Library`, `/Library`, and dev-tool locations).
- `com.apple.security.automation.apple-events = true` (used only for privileged `/Library` removal or admin-swapping an update inside a root-owned `/Applications`).

For TCC-protected directories, open **System Settings → Privacy & Security → Full Disk Access**, add `/Applications/CleanDr0p.app`, toggle it **On**, and re-run the scan.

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
│   │       ├── ProjectInspector.swift
│   │       ├── DeepDiscoveryService.swift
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
        ├── ProjectInspectorTests.swift
        ├── DeepDiscoveryTests.swift
        ├── SizeCalculatorTests.swift
        └── UpdaterServiceTests.swift
```
