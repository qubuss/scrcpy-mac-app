# Scrcpy Mac App — Project Context & Session Handoff

## Project Overview

**Repo:** `~/Projects/scrcpy-mac-app/`  
**Purpose:** Lightweight macOS `.app` wrapper for [scrcpy](https://github.com/Genymobile/scrcpy) CLI tool, so it can be launched from the macOS Dock instead of terminal.  
**License:** MIT  
**Author:** JakubFryga (GitHub)  
**Created:** 13 Feb 2026

## Current State

### ✅ Done

- Created `.app` bundle structure (`Scrcpy.app/Contents/{MacOS,Resources,Info.plist}`)
- **Full interactive GUI** via `zsh` + `osascript` (native macOS dialogs) — ~350 lines
  - Main menu loop with action picker
  - Device auto-detection via `adb devices -l` + `adb shell getprop`
  - Multi-device picker (`choose from list`) with model/Android/battery info
  - Settings wizard (FPS, bitrate, resolution, codec, toggles) persisted to `~/.config/scrcpy-app/config`
  - Screenshot capture via `adb exec-out screencap -p`, saved to `~/Pictures/Scrcpy/`
  - Screen recording (mirror + `--record`)
  - Device info dialog (model, manufacturer, Android, SDK, battery, resolution, IP)
  - Wireless ADB connect dialog (IP:port input)
  - Prerequisite checking with helpful error dialogs (missing scrcpy/adb/brew)
  - CLI passthrough mode (args bypass GUI)
  - Logging to `~/.config/scrcpy-app/scrcpy.log` with 1MB rotation
  - Recent device memory
- Custom icon: user-provided PNG → converted to `.icns` via `iconutil`
- `install.sh` — one-click installer
- `README.md` with full feature list, settings table, install/uninstall instructions
- Credits & Acknowledgments section with Apache 2.0 attribution for scrcpy
- `.gitignore`, `LICENSE` (MIT)
- Bundle ID: `com.jakubfryga.scrcpy-app`
- Git repo initialized, initial commit (`64b22d1`)

### ⚠️ Needs Attention

- The installed `~/Applications/Scrcpy.app` needs updating — run `./install.sh`
- No GitHub remote added yet

### ❌ TODO

1. **Create GitHub repo** `scrcpy-mac-app` on GitHub
2. **Add remote & push:** `git remote add origin git@github.com:JakubFryga/scrcpy-mac-app.git && git push -u origin main`
3. **Test install.sh** from scratch (clone → install → verify Dock icon + GUI flow)
4. **Add screenshot/demo GIF** to README
5. **Consider future enhancements:**
   - SwiftUI rewrite for richer GUI
   - Sparkle auto-updates (requires Apple Developer account)
   - `uninstall.sh` script
   - Homebrew Cask formula
   - Preset profiles (e.g. "High Quality", "Low Latency")

## File Structure

```
scrcpy-mac-app/
├── .gitignore
├── LICENSE                          # MIT
├── README.md                        # Full project docs
├── PROJECT_CONTEXT.md               # This file — session handoff context
├── install.sh                       # One-click installer (chmod +x)
├── assets/
│   └── icon.png                     # Source icon (682×611 PNG, RGBA)
└── Scrcpy.app/
    └── Contents/
        ├── Info.plist               # Bundle ID: com.jakubfryga.scrcpy-app
        ├── MacOS/
        │   └── scrcpy-launcher      # Interactive shell script (~350 lines)
        └── Resources/
            └── AppIcon.icns         # Compiled from icon.png (128, 256, 512px)

~/.config/scrcpy-app/               # Created on first run
├── config                           # User settings (key=value, source-able)
├── recent_device                    # Last used device serial
└── scrcpy.log                       # Debug log (1MB rotation)

~/Pictures/Scrcpy/                   # Screenshots saved here
```

## Technical Details

### scrcpy-launcher script

Full interactive GUI wrapper (~350 lines of zsh + osascript). Key components:

- **Prerequisite check** — verifies `brew`, `scrcpy`, `adb`; shows native macOS alert with install instructions
- **Main menu loop** — `choose from list` with actions, runs until user quits
- **Device detection** — parses `adb devices -l`, gathers getprop info (model, manufacturer, Android version)
- **Multi-device picker** — `choose from list` with device details, auto-selects if only one device
- **Settings wizard** — sequential `choose from list` / `display dialog` for all scrcpy config options
- **Config persistence** — `~/.config/scrcpy-app/config` (key=value, loaded via `source`)
- **Screenshot** — `adb exec-out screencap -p`, saved to `~/Pictures/Scrcpy/`
- **Screen recording** — scrcpy `--record` flag to user-chosen file
- **Wireless ADB** — `display dialog` with text input for IP:port, calls `adb connect`
- **Device info** — detailed dialog with model, Android, SDK, battery, resolution, IP
- **CLI passthrough** — if launched with args, skips GUI and runs scrcpy directly
- **Logging** — `tee` to `~/.config/scrcpy-app/scrcpy.log`, 1MB log rotation

### Icon conversion pipeline

```bash
# Source: assets/icon.png (682×611)
# Resize to iconset sizes:
sips -z 512 512 icon.png --out AppIcon.iconset/icon_512x512.png
sips -z 256 256 icon.png --out AppIcon.iconset/icon_256x256.png
sips -z 128 128 icon.png --out AppIcon.iconset/icon_128x128.png
# Convert to icns:
iconutil -c icns AppIcon.iconset -o AppIcon.icns
```

Note: `sips -s format icns` directly does NOT work — must use `iconutil` with an `.iconset` folder.

### install.sh behavior

1. Checks `scrcpy` is installed (exits if not)
2. Warns if `adb` is missing
3. Copies `Scrcpy.app` to `~/Applications/`
4. Sets executable permission on launcher
5. Registers with macOS LaunchServices (`lsregister`)

### Prerequisites

- `brew install scrcpy`
- `brew install android-platform-tools` (for adb)
- macOS 12+

## Git History

```
64b22d1 Initial commit: scrcpy macOS Dock wrapper
```

## Context from Previous Session

- This project was born from a quick need during Flutter development — user was using `scrcpy` in terminal to mirror Android device and wanted a Dock shortcut.
- The original `.app` was first created directly in `~/Applications/` with the default scrcpy icon, then refactored into this standalone repo with a custom icon and proper README for GitHub sharing.
- The custom icon was provided by the user (`~/Downloads/Image-Icon-kopia.png`).

---

**Use this file as context when starting a new chat session about this project.**
