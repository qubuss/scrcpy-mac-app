# Implementation Plan — Scrcpy Menu Bar App v2.0

> **Goal**: Replace the current shell-script-based Dock app with a **native Swift menu bar app** (like OneMenu).  
> **Technology**: Swift compiled with `swiftc -framework Cocoa` — no Xcode project needed.  
> **Distribution**: GitHub Releases → user downloads ZIP → drags to Applications → done.  
> **Language**: English

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│                    ScrcpyMenuBar.swift                   │
│                     (~500–600 lines)                     │
├─────────────────────────────────────────────────────────┤
│  AppDelegate (NSApplicationDelegate)                    │
│  ├── NSStatusItem (menu bar icon: SF Symbol "iphone")   │
│  ├── NSMenu + NSMenuDelegate (dynamic menu on click)    │
│  ├── Timer (5s) — polls adb devices + scrcpy PID        │
│  ├── Process — runs adb, scrcpy, osascript              │
│  ├── CGEvent tap — global hotkey ⌘⇧7 (screenshot)      │
│  └── Config manager (read/write key=value file)         │
└─────────────────────────────────────────────────────────┘
```

### File Structure After Implementation

```
scrcpy-mac-app/
├── README.md                          # Updated for v2
├── IMPLEMENTATION_PLAN.md             # This file
├── LICENSE
├── PROJECT_CONTEXT.md
├── build.sh                           # NEW — compiles Swift → binary + codesigns
├── install.sh                         # UPDATED — xattr -cr, new binary name
├── assets/
│   └── icon.png
└── Scrcpy.app/
    └── Contents/
        ├── Info.plist                 # UPDATED — LSUIElement=true, ScrcpyMenuBar
        ├── MacOS/
        │   ├── ScrcpyMenuBar          # NEW — compiled Swift binary
        │   └── scrcpy-launcher        # SIMPLIFIED — 3-line CLI fallback
        └── Resources/
            └── AppIcon.icns

~/.config/scrcpy-app/                  # Unchanged location, backward compatible
├── config                             # Extended with new keys
├── recent_device
└── scrcpy.log
```

---

## Design Decisions (Finalized)

| Decision | Choice | Rationale |
|---|---|---|
| Menu bar icon | SF Symbol `iphone` | Native, auto dark/light, no asset files needed, macOS 11+ |
| CLI fallback | Keep 3-line `scrcpy-launcher` | Safety net if binary doesn't work; minimal maintenance |
| Launch at Login | ✅ Yes, via LaunchAgent | Plist in `~/Library/LaunchAgents/`, toggled from Settings |
| Global hotkey | ⌘⇧7 for screenshot | Via CGEvent tap + Accessibility permission prompt |
| Language | English | UI and all strings |
| Screenshot folder | Configurable (`SCREENSHOT_DIR`) | NSOpenPanel folder picker in Settings, default `~/Pictures/Scrcpy/` |
| Recording folder | Remembers last used (`RECORD_DIR`) | NSSavePanel for each recording, remembers directory |
| Supported devices | Android only | scrcpy is Android-only (ADB-based) |
| Min macOS | 12.0 Monterey | SF Symbols 3, modern Swift features |

---

## Config Keys (v2 — backward compatible with v1)

| Key | Default | Source | Description |
|---|---|---|---|
| `MAX_FPS` | `60` | v1 | Frame rate limit |
| `BIT_RATE` | `8M` | v1 | Video bitrate |
| `MAX_SIZE` | `0` | v1 | Max resolution px (0=unlimited) |
| `VIDEO_CODEC` | `h264` | v1 | h264 / h265 / av1 |
| `STAY_AWAKE` | `false` | v1 | Keep device awake |
| `TURN_SCREEN_OFF` | `false` | v1 | Turn off screen while mirroring |
| `SHOW_TOUCHES` | `false` | v1 | Show touch indicators |
| `NO_AUDIO` | `false` | v1 | Disable audio |
| `ALWAYS_ON_TOP` | `false` | v1 | Window always on top |
| `SCREENSHOT_DIR` | `~/Pictures/Scrcpy` | **v2 new** | Where screenshots are saved |
| `RECORD_DIR` | `~/Desktop` | **v2 new** | Last recording save location |
| `LAUNCH_AT_LOGIN` | `false` | **v2 new** | Auto-start on login |
| `SCREENSHOT_HOTKEY` | `cmd+shift+7` | **v2 new** | Global screenshot shortcut |

---

## Implementation Phases

---

### Phase 1 — MVP: Menu Bar Icon + Device Mirror/Stop
**Estimated: ~200 lines Swift**

#### 1.1 Project Skeleton
- [ ] Create `ScrcpyMenuBar.swift` with minimal `AppDelegate`
- [ ] `NSApplication.shared` setup (no main window, no dock icon)
- [ ] `NSStatusItem` with SF Symbol `iphone` in menu bar
- [ ] Basic `NSMenu` with: "No devices", separator, "Quit"
- [ ] Create `build.sh`:
  ```bash
  swiftc ScrcpyMenuBar.swift \
    -target arm64-apple-macos12.0 \
    -O -framework Cocoa \
    -o Scrcpy.app/Contents/MacOS/ScrcpyMenuBar
  codesign --force --sign - Scrcpy.app/Contents/MacOS/ScrcpyMenuBar
  ```

#### 1.2 Config Manager
- [ ] `ConfigManager` class — read/write `~/.config/scrcpy-app/config`
- [ ] Parse key=value format (backward compatible with v1 shell config)
- [ ] Provide defaults for all keys
- [ ] `load()`, `save(key, value)`, `get(key) -> String`

#### 1.3 Prerequisite Check
- [ ] On launch: check `scrcpy` and `adb` exist in PATH
- [ ] If missing: show `NSAlert` with install instructions (`brew install scrcpy`)
- [ ] Check PATH includes `/opt/homebrew/bin` and `/usr/local/bin`

#### 1.4 Device Discovery
- [ ] `runCommand(_ args: [String]) -> String` helper using `Process` + `Pipe`
- [ ] `getDevices() -> [(serial: String, status: String)]` — parse `adb devices`
- [ ] `getDeviceInfo(serial:) -> DeviceInfo` — model, Android ver, battery via `adb shell getprop`
- [ ] Called on menu open (via `NSMenuDelegate.menuWillOpen`)

#### 1.5 Dynamic Menu (NSMenuDelegate)
- [ ] On `menuWillOpen`: refresh device list
- [ ] Show connected devices with model name + status indicator
- [ ] "📱 Mirror [device]" action → starts scrcpy
- [ ] "⏹ Stop Mirroring" (shown only when active, red) → kills scrcpy PID
- [ ] Status text in menu: "🟢 Mirroring: Pixel 7" or "⚪ Not connected"
- [ ] Separator + "Quit" at bottom

#### 1.6 Mirror / Stop
- [ ] `startMirror(serial:)` — build args from config, run `scrcpy` via `Process` in background
- [ ] Track `Process` reference and PID
- [ ] `stopMirror()` — `process.terminate()`, reset state
- [ ] On scrcpy exit: update menu, show notification if unexpected exit

#### 1.7 Info.plist Update
- [ ] `CFBundleExecutable` → `ScrcpyMenuBar`
- [ ] `LSUIElement` → `true` (no dock icon, menu bar only)
- [ ] `CFBundleVersion` → `2.0`
- [ ] `CFBundleShortVersionString` → `2.0`

#### 1.8 Simplify scrcpy-launcher
- [ ] Revert to 3-line CLI passthrough:
  ```bash
  #!/bin/zsh
  export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
  exec scrcpy "$@"
  ```

**✅ Phase 1 milestone**: App lives in menu bar, shows device list, can mirror/stop. No dock icon.

---

### Phase 2 — Full Features
**Estimated: ~200 lines additional**

#### 2.1 Screenshot
- [ ] `takeScreenshot(serial:)` — `adb exec-out screencap -p > file.png`
- [ ] Save to `SCREENSHOT_DIR` with timestamp filename
- [ ] macOS notification on success (via `NSUserNotification` or `osascript`)
- [ ] Menu item: "📸 Screenshot" (grayed out if no device)

#### 2.2 Screen Recording
- [ ] "🎥 Record Screen" menu item
- [ ] `NSSavePanel` to choose output file (default: `RECORD_DIR`, format: `.mp4`)
- [ ] Start scrcpy with `--record=file.mp4`
- [ ] "⏹ Stop Recording" replaces it when active
- [ ] Remember directory in `RECORD_DIR` config

#### 2.3 Device Info
- [ ] "ℹ️ Device Info" menu item
- [ ] Gather: model, manufacturer, Android version, SDK, battery, resolution, serial, IP
- [ ] Display via `osascript` dialog (keeps it simple, no extra UI code)

#### 2.4 Wireless ADB Connect
- [ ] "🔌 Wireless Connect..." menu item
- [ ] `osascript` text input dialog for IP:port
- [ ] Run `adb connect IP:port`, show result in notification

#### 2.5 Settings Submenu
- [ ] "⚙️ Settings ▸" as NSMenu submenu
- [ ] Items for each setting with current value shown
- [ ] Click → `osascript` dialog to change value (list picker or text input)
- [ ] Settings list:
  - FPS (text input, default 60)
  - Bitrate (text input, default 8M)
  - Max Size (text input, default 0)
  - Video Codec (dropdown: h264/h265/av1)
  - Stay Awake (toggle ✓/✗)
  - Turn Screen Off (toggle)
  - Show Touches (toggle)
  - No Audio (toggle)
  - Always On Top (toggle)
  - Screenshot Folder (NSOpenPanel folder picker)
  - Launch at Login (toggle + LaunchAgent management)

**✅ Phase 2 milestone**: Feature-complete, parity with v1 shell script + improvements.

---

### Phase 3 — Polish & UX
**Estimated: ~100 lines additional**

#### 3.1 Background Timer (5s polling)
- [ ] `Timer.scheduledTimer` every 5 seconds
- [ ] Check `adb devices` → update icon: `iphone` (idle) vs `iphone.radiowaves.left.and.right` (connected)
- [ ] Check scrcpy PID alive → update menu state, handle unexpected exit
- [ ] Debounce / skip if menu is open

#### 3.2 Global Hotkey (⌘⇧7 — Screenshot)
- [ ] `CGEvent.tapCreate` with event mask for key down
- [ ] Detect ⌘⇧7 combo → trigger `takeScreenshot` for active/last device
- [ ] Request Accessibility permission on first use:
  - Check `AXIsProcessTrusted()`
  - If not: open System Preferences → Privacy → Accessibility
  - Show alert explaining why
- [ ] Configurable key combo in config (`SCREENSHOT_HOTKEY`)

#### 3.3 Launch at Login
- [ ] LaunchAgent plist at `~/Library/LaunchAgents/com.jakubfryga.scrcpy-app.plist`
- [ ] Toggle from Settings: create/remove plist file
- [ ] Plist content:
  ```xml
  <plist version="1.0">
  <dict>
      <key>Label</key>
      <string>com.jakubfryga.scrcpy-app</string>
      <key>ProgramArguments</key>
      <array>
          <string>/Applications/Scrcpy.app/Contents/MacOS/ScrcpyMenuBar</string>
      </array>
      <key>RunAtLoad</key>
      <true/>
  </dict>
  </plist>
  ```

#### 3.4 Notifications
- [ ] Use `osascript -e 'display notification ...'` for:
  - Screenshot saved (with path)
  - Recording started/stopped
  - Device connected/disconnected
  - Scrcpy crashed unexpectedly
  - Wireless connect success/failure

#### 3.5 Multi-Device Support
- [ ] When multiple devices connected: submenu per device
- [ ] Each device shows: model name, serial, battery %
- [ ] Can mirror one at a time (show which is active)
- [ ] Screenshot/record targets the active mirrored device (or shows picker)

#### 3.6 Error Handling & Edge Cases
- [ ] scrcpy crash → notification + reset state + offer restart
- [ ] USB disconnect during mirror → detect via timer, clean up
- [ ] adb server not running → auto-start with `adb start-server`
- [ ] Multiple app instances → detect and prevent (lock file or NSRunningApplication check)
- [ ] Config file corrupt → reset to defaults with warning

**✅ Phase 3 milestone**: Production-ready, polished UX.

---

### Phase 4 — Packaging & Distribution
**Estimated: No Swift code, just scripts and docs**

#### 4.1 build.sh Finalization
- [ ] Compile for both architectures? (arm64 for M-series, x86_64 for Intel)
  - Option A: Universal binary via `lipo` (larger but works everywhere)
  - Option B: arm64 only (most modern Macs)
  - **Decision**: arm64 only for now, add Intel if requested
- [ ] Strip debug symbols: `strip ScrcpyMenuBar`
- [ ] Ad-hoc codesign: `codesign --force --sign - --deep Scrcpy.app`
- [ ] Verify: `codesign --verify Scrcpy.app`

#### 4.2 install.sh Update
- [ ] Add `xattr -cr` for Gatekeeper bypass (unsigned app)
- [ ] Check for ScrcpyMenuBar binary instead of just scrcpy-launcher
- [ ] Kill running instance before overwriting
- [ ] Offer to enable Launch at Login

#### 4.3 GitHub Release Setup
- [ ] Create release ZIP: `Scrcpy.app` only (no source files needed)
- [ ] Tag versioning: `v2.0.0`
- [ ] Release notes template
- [ ] README instructions for download-and-drag install

#### 4.4 README v2 Rewrite
- [ ] Update description: "menu bar app" instead of "Dock app"
- [ ] New screenshots/GIFs of menu bar UI
- [ ] Updated feature list
- [ ] Installation: download ZIP vs git clone
- [ ] First launch: right-click → Open (Gatekeeper)
- [ ] Supported Devices: Android only
- [ ] Troubleshooting section
- [ ] Updated project structure

**✅ Phase 4 milestone**: Ready for public release on GitHub.

---

## Implementation Order

```
Phase 1 ──────────────────────────────────────────────────
  1.1  Project skeleton (AppDelegate, NSStatusItem)
  1.2  Config manager (read/write ~/.config/scrcpy-app/config)
  1.3  Prerequisite check (scrcpy & adb in PATH)
  1.4  Device discovery (adb devices + getprop)
  1.5  Dynamic menu (NSMenuDelegate, device list)
  1.6  Mirror / Stop (Process, PID tracking)
  1.7  Info.plist update
  1.8  Simplify scrcpy-launcher (3-line fallback)
       ↓ BUILD & TEST MVP ↓

Phase 2 ──────────────────────────────────────────────────
  2.1  Screenshot (adb screencap, save to dir)
  2.2  Screen recording (NSSavePanel, --record flag)
  2.3  Device info (osascript dialog)
  2.4  Wireless ADB (osascript text input, adb connect)
  2.5  Settings submenu (all config keys)
       ↓ BUILD & TEST FULL FEATURES ↓

Phase 3 ──────────────────────────────────────────────────
  3.1  Background timer (device polling, PID check)
  3.2  Global hotkey ⌘⇧7 (CGEvent, Accessibility)
  3.3  Launch at Login (LaunchAgent plist)
  3.4  Notifications (osascript display notification)
  3.5  Multi-device support (submenus)
  3.6  Error handling & edge cases
       ↓ BUILD & TEST POLISH ↓

Phase 4 ──────────────────────────────────────────────────
  4.1  build.sh finalization (strip, codesign, verify)
  4.2  install.sh update (xattr, kill old, binary check)
  4.3  GitHub Release (ZIP, tag, release notes)
  4.4  README v2 rewrite
       ↓ PUBLISH v2.0.0 ↓
```

---

## Key Technical Notes

### Compiling Without Xcode
```bash
# Install Xcode Command Line Tools (one time)
xcode-select --install

# Compile
swiftc ScrcpyMenuBar.swift \
  -target arm64-apple-macos12.0 \
  -O \
  -framework Cocoa \
  -o Scrcpy.app/Contents/MacOS/ScrcpyMenuBar

# Sign (ad-hoc, no developer account)
codesign --force --sign - Scrcpy.app/Contents/MacOS/ScrcpyMenuBar
```

### Why No Xcode Project?
- Single Swift file (~500 lines) doesn't need a project
- `swiftc` compiles directly from terminal
- No `.xcodeproj`, no schemes, no build settings to manage
- User never compiles — they download the pre-built binary

### Gatekeeper Bypass (First Launch)
Users downloading from GitHub will see "app is damaged" or "unidentified developer":
1. `install.sh` runs `xattr -cr Scrcpy.app` automatically
2. Or user right-clicks → Open → Open (one time)
3. Or: System Preferences → Privacy → "Open Anyway"

### Backward Compatibility
- Config file at `~/.config/scrcpy-app/config` stays the same location
- All v1 keys preserved, v2 adds new ones
- Users upgrading from v1 keep their settings
- `scrcpy-launcher` still works as CLI fallback

---

## Risk Assessment

| Risk | Impact | Mitigation |
|---|---|---|
| SF Symbols not available (macOS < 11) | Icon missing | Fallback to text "📱" in status bar |
| CGEvent tap denied (no Accessibility) | No global hotkey | Graceful fallback, clear permission prompt |
| `swiftc` not installed | Can't build | Check in build.sh, prompt `xcode-select --install` |
| scrcpy updates break args | Mirror fails | Use stable, documented flags only |
| User has Intel Mac | Won't run | Phase 4: add Universal binary option |
| adb not in PATH | No devices found | Explicit PATH setup, helpful error message |

---

*Plan version: 1.0 — Created 2026-02-13*
