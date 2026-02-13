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
- Shell launcher script at `Scrcpy.app/Contents/MacOS/scrcpy-launcher` — adds Homebrew paths, runs `scrcpy`
- Custom icon: user-provided PNG → converted to `.icns` via `iconutil`
- `install.sh` — one-click installer that copies to `~/Applications/`, sets permissions, registers with LaunchServices
- `README.md` with description, install instructions, usage, project structure, uninstall
- `.gitignore`, `LICENSE` (MIT)
- Git repo initialized, initial commit done (`64b22d1`)
- Also installed a copy to `~/Applications/Scrcpy.app` (from earlier session, may need update)

### ⚠️ Needs Attention
- **README.md** contains `YOUR_USERNAME` placeholder — needs to be replaced with actual GitHub username before publishing
- The earlier `~/Applications/Scrcpy.app` (installed manually before the repo was created) uses the old scrcpy default icon, not the custom one. Running `./install.sh` will fix this.
- No GitHub remote added yet

### ❌ TODO
1. **Replace `YOUR_USERNAME`** in README.md with actual GitHub username (JakubFryga?)
2. **Create GitHub repo** `scrcpy-mac-app` on GitHub
3. **Add remote & push:** `git remote add origin git@github.com:USERNAME/scrcpy-mac-app.git && git push -u origin main`
4. **Test install.sh** from scratch (clone → install → verify Dock icon + launch)
5. **Consider enhancements:**
   - Add CLI args support (e.g., `--max-fps`, `--bit-rate`) via config file or multiple app variants
   - Add `uninstall.sh`
   - Add screenshot/demo GIF to README
   - Add Homebrew Cask formula for even easier distribution
   - Support Intel Macs (`/usr/local/bin` path — already included in launcher)

## File Structure

```
scrcpy-mac-app/
├── .gitignore
├── LICENSE                          # MIT
├── README.md                        # Project docs (has YOUR_USERNAME placeholder!)
├── install.sh                       # One-click installer (chmod +x)
├── assets/
│   └── icon.png                     # Source icon (682×611 PNG, RGBA)
└── Scrcpy.app/
    └── Contents/
        ├── Info.plist               # Bundle ID: com.genymobile.scrcpy.launcher
        ├── MacOS/
        │   └── scrcpy-launcher      # Shell script: exports PATH, runs scrcpy
        └── Resources/
            └── AppIcon.icns         # Compiled from icon.png (128, 256, 512px)
```

## Technical Details

### scrcpy-launcher script
```bash
#!/bin/zsh
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
scrcpy "$@" 2>&1
```
- Supports both Apple Silicon (`/opt/homebrew/bin`) and Intel (`/usr/local/bin`)
- Passes through CLI arguments (`"$@"`)
- Redirects stderr to stdout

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
