# Scrcpy Mac App

A native macOS **menu bar app** for [scrcpy](https://github.com/Genymobile/scrcpy) — mirror your Android screen with one click from the menu bar.

<p align="center">
  <img src="assets/icon.png" width="128" alt="Scrcpy App Icon">
</p>

## What is this?

This is **not** scrcpy itself. It's a lightweight native Swift menu bar app (189KB!) that wraps the `scrcpy` command-line tool, giving you a clean macOS-native experience:

- 📱 **Menu bar app** — lives in your menu bar with an iPhone icon, no Dock clutter
- 🔍 **Auto-detect devices** — shows connected Android devices with model, battery level & status
- ⚡ **One-click mirroring** — click a device to start/stop mirroring instantly
- 📸 **Screenshots** — capture device screen (⌘⇧7 global hotkey or menu)
- 🎥 **Screen recording** — record sessions to MP4 with save dialog
- ⚙️ **Settings** — configure FPS, bitrate, codec, toggles from a submenu
- 🔌 **Wireless ADB** — connect to devices over Wi-Fi
- ℹ️ **Device info** — view model, Android version, battery, resolution, IP
- 🚀 **Launch at Login** — optional auto-start via Settings
- 🔄 **Background polling** — automatically detects device connect/disconnect
- 🎯 **Global hotkey** — ⌘⇧7 for instant screenshots

## Supported Devices

> **Android only.** scrcpy uses ADB (Android Debug Bridge) and does not support iOS devices.  
> For iPhone mirroring on macOS, use the built-in **iPhone Mirroring** (macOS Sequoia + iOS 18) or **QuickTime Player** (USB → File → New Movie Recording).

## Prerequisites

- **macOS 12.0 Monterey** or later
- `scrcpy` installed via Homebrew:

```bash
brew install scrcpy
```

This will also install `adb` automatically.

## Installation

### Quick install

```bash
git clone https://github.com/JakubFryga/scrcpy-mac-app.git
cd scrcpy-mac-app
./install.sh
```

### Manual install

1. Copy `Scrcpy.app` to `~/Applications/`
2. Remove quarantine flag: `xattr -cr ~/Applications/Scrcpy.app`
3. Open the app — look for the 📱 icon in your menu bar

### First launch

If macOS shows "app is damaged" or "unidentified developer":
- **Option 1**: Run `xattr -cr Scrcpy.app` (the install script does this automatically)
- **Option 2**: Right-click → Open → Open (one time only)
- **Option 3**: System Settings → Privacy & Security → "Open Anyway"

## Usage

1. Connect your Android device via **USB** or set up **Wi-Fi debugging**
2. Click the **📱 icon** in your menu bar
3. The menu shows your connected devices — click to:
   - **📱 Mirror** — start mirroring a device
   - **⏹ Stop Mirroring** — stop the active session (shown in red)
   - **📸 Screenshot** — capture the device screen
   - **🎥 Record Screen** — record to MP4 (choose save location)
   - **ℹ️ Device Info** — view device specs
   - **🔌 Wireless Connect** — connect via IP address
   - **⚙️ Settings** — adjust all options
4. The icon changes to 📡 when actively mirroring

### Global Hotkey

Press **⌘⇧7** anywhere to take a screenshot of the connected device. Requires Accessibility permission (you'll be prompted on first use).

### CLI Fallback

The `scrcpy-launcher` script is still included for direct CLI usage:

```bash
./Scrcpy.app/Contents/MacOS/scrcpy-launcher --max-fps 60 --bit-rate 2M
```

## How it works

The app is a single-file **native Swift binary** compiled with `swiftc` (no Xcode project needed):

1. **NSStatusItem** — menu bar icon using SF Symbols
2. **NSMenuDelegate** — dynamically builds the menu on click
3. **Process** — runs `adb` and `scrcpy` as child processes
4. **ConfigManager** — reads/writes `~/.config/scrcpy-app/config` (backward compatible with v1)
5. **CGEvent tap** — global hotkey (⌘⇧7) for screenshots
6. **Timer** — background polling every 5s for device changes
7. **LaunchAgent** — optional launch at login

### Building from source

```bash
# Requires Xcode Command Line Tools
xcode-select --install

# Build
./build.sh

# Run
open Scrcpy.app
```

## Settings

Configurable from the **⚙️ Settings** submenu or by editing `~/.config/scrcpy-app/config`:

| Setting | Default | Description |
|---|---|---|
| `MAX_FPS` | `60` | Frame rate limit (0 = unlimited) |
| `BIT_RATE` | `8M` | Video bitrate |
| `MAX_SIZE` | `0` | Max resolution in px (0 = unlimited) |
| `VIDEO_CODEC` | `h264` | Video codec: `h264`, `h265`, or `av1` |
| `STAY_AWAKE` | `false` | Keep device awake while mirroring |
| `TURN_SCREEN_OFF` | `false` | Turn off device screen while mirroring |
| `SHOW_TOUCHES` | `false` | Show touch indicators on device |
| `NO_AUDIO` | `false` | Disable audio forwarding |
| `ALWAYS_ON_TOP` | `false` | Keep scrcpy window on top |
| `SCREENSHOT_DIR` | `~/Pictures/Scrcpy` | Where screenshots are saved |
| `RECORD_DIR` | `~/Desktop` | Last recording save location |
| `LAUNCH_AT_LOGIN` | `false` | Auto-start on login |
| `SCREENSHOT_HOTKEY` | `cmd+shift+7` | Global screenshot shortcut |

## Project structure

```
scrcpy-mac-app/
├── README.md
├── LICENSE
├── IMPLEMENTATION_PLAN.md          # Architecture & design decisions
├── PROJECT_CONTEXT.md
├── build.sh                        # Compile Swift → binary + codesign
├── install.sh                      # Install to ~/Applications
├── ScrcpyMenuBar.swift             # Main app source (single file!)
├── assets/
│   └── icon.png                    # App icon source
└── Scrcpy.app/
    └── Contents/
        ├── Info.plist               # macOS app metadata (LSUIElement=true)
        ├── MacOS/
        │   ├── ScrcpyMenuBar        # Compiled Swift binary (189KB)
        │   └── scrcpy-launcher      # CLI fallback (3-line shell script)
        └── Resources/
            └── AppIcon.icns         # Compiled app icon

~/.config/scrcpy-app/                # Created on first run
├── config                           # User settings (key=value)
├── recent_device                    # Last used device serial
└── scrcpy.log                       # Debug log

~/Pictures/Scrcpy/                   # Screenshots saved here
```

## Upgrading from v1

If you used the v1 shell-script-based Dock app:
- Your settings in `~/.config/scrcpy-app/config` are **fully preserved**
- Simply run `./install.sh` — it replaces the old version
- The app now lives in the **menu bar** instead of the Dock
- All v1 config keys are supported, plus new v2 keys

## Uninstall

```bash
rm -rf ~/Applications/Scrcpy.app
rm -rf ~/.config/scrcpy-app          # settings & logs
rm -rf ~/Pictures/Scrcpy             # screenshots (optional)
rm -f ~/Library/LaunchAgents/com.jakubfryga.scrcpy-app.plist  # login item
```

## Credits & Acknowledgments

This project is an independent, unofficial macOS wrapper. It does **not** contain or modify any scrcpy source code — it simply launches the `scrcpy` binary installed on your system.

- **[scrcpy](https://github.com/Genymobile/scrcpy)** — created by [Romain Vimont (rom1v)](https://github.com/rom1v) and [Genymobile](https://github.com/Genymobile)  
  Licensed under the [Apache License 2.0](https://github.com/Genymobile/scrcpy/blob/master/LICENSE)  
  Copyright © 2018 Genymobile, 2018–2026 Romain Vimont

This project is **not** affiliated with, endorsed by, or sponsored by Genymobile or the scrcpy authors.

## License

This wrapper is licensed under the **MIT License** — see [LICENSE](LICENSE) for details.
