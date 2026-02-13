# Implementation Progress — Scrcpy Menu Bar App v2.0

> Tracking file for implementation sessions. Updated after each completed step.

---

## Session 1 — 2026-02-13

### Starting State
- Project has v1 shell-script-based Dock app (671-line `scrcpy-launcher` bash script)
- Info.plist points to `scrcpy-launcher`, `LSUIElement` = false (shows in Dock)
- Config at `~/.config/scrcpy-app/config` (key=value format)
- `install.sh` exists, copies app to `~/Applications`
- Assets: `icon.png`, `AppIcon.icns` present

### Phase 1 — MVP: Menu Bar Icon + Device Mirror/Stop

| Step | Status | Notes |
|------|--------|-------|
| 1.1 Project Skeleton | ✅ Done | AppDelegate, NSStatusItem with SF Symbol `iphone`, basic NSMenu |
| 1.2 Config Manager | ✅ Done | ConfigManager class, read/write key=value, backward compatible |
| 1.3 Prerequisite Check | ✅ Done | NSAlert if scrcpy/adb missing, PATH includes homebrew |
| 1.4 Device Discovery | ✅ Done | adb devices parsing, getprop for model/battery/resolution/IP |
| 1.5 Dynamic Menu | ✅ Done | NSMenuDelegate, device list with status, mirror/stop items |
| 1.6 Mirror / Stop | ✅ Done | Process tracking, PID, config-based args, log output |
| 1.7 Info.plist Update | ✅ Done | CFBundleExecutable=ScrcpyMenuBar, LSUIElement=true, v2.0 |
| 1.8 Simplify scrcpy-launcher | ✅ Done | 3-line CLI fallback (old saved as .v1.bak then removed) |
| 1.9 Create build.sh | ✅ Done | swiftc compile, strip, codesign, verify |
| Build & Test MVP | ✅ Done | 153KB binary, compiles cleanly, runs in menu bar |

### Phase 2 — Full Features

| Step | Status | Notes |
|------|--------|-------|
| 2.1 Screenshot | ✅ Done | adb exec-out screencap, saves to SCREENSHOT_DIR with timestamp |
| 2.2 Screen Recording | ✅ Done | NSSavePanel, scrcpy --record, SIGINT to stop, remembers dir |
| 2.3 Device Info | ✅ Done | NSAlert with model/manufacturer/android/battery/res/serial/IP, copy to clipboard |
| 2.4 Wireless ADB | ✅ Done | osascript text input dialog, adb connect, notification result |
| 2.5 Settings Submenu | ✅ Done | All config keys: text input, codec picker, toggles, folder picker, launch at login |

### Phase 3 — Polish & UX

| Step | Status | Notes |
|------|--------|-------|
| 3.1 Background Timer | ✅ Done | 5s polling, icon update, process death detection |
| 3.2 Global Hotkey | ✅ Done | ⌘⇧7 for screenshot, CGEvent tap, accessibility prompt |
| 3.3 Launch at Login | ✅ Done | LaunchAgent plist toggle from Settings |
| 3.4 Notifications | ✅ Done | osascript display notification for all events |
| 3.5 Multi-Device Support | ✅ Done | Shows all devices, active device highlighted, one mirror at a time |
| 3.6 Error Handling | ✅ Done | Process crash detection, reconnect, prerequisite alerts |

### Phase 4 — Packaging & Distribution

| Step | Status | Notes |
|------|--------|-------|
| 4.1 build.sh Finalization | ✅ Done | strip, codesign scrcpy-launcher + binary, verify |
| 4.2 install.sh Update | ✅ Done | xattr -cr, kill running instance, ScrcpyMenuBar binary, v2 messaging |
| 4.3 GitHub Release | ⬜ Not Started | Manual step: create tag, ZIP, release notes |
| 4.4 README v2 Rewrite | ✅ Done | Updated for menu bar app, v2 features, build from source, upgrade guide |

### Build Info
- **Binary size**: 190KB (all features + fixes)
- **Compilation**: Clean, zero warnings
- **Swift target**: arm64-apple-macos12.0
- **Codesign**: Ad-hoc, binary verified

### Bugfixes (Session 1)
1. **Screenshot deadlock** — `readDataToEndOfFile()` moved before `waitUntilExit()` (pipe buffer was filling up on large screenshots causing deadlock)
2. **Notification opens Script Editor** — replaced `osascript` notifications with native `UNUserNotificationCenter`
3. **Notification click does nothing** — added `UNUserNotificationCenterDelegate`, clicking opens Finder with screenshot/recording file selected
