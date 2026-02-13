# Scrcpy Mac App Wrapper

A lightweight macOS `.app` wrapper for [scrcpy](https://github.com/Genymobile/scrcpy) — so you can launch it from the Dock like a regular app instead of typing commands in the terminal.

<p align="center">
  <img src="assets/icon.png" width="128" alt="Scrcpy App Icon">
</p>

## What is this?

This is **not** scrcpy itself. It's a simple macOS application bundle (`.app`) that wraps the `scrcpy` command-line tool, allowing you to:

- 🖥️ Launch scrcpy from the **Dock**
- 🔍 Find it in **Spotlight** / **Launchpad**
- 📌 Pin it to the Dock with a nice icon

## Prerequisites

You need `scrcpy` installed via Homebrew:

```bash
brew install scrcpy
```

Optionally, install `adb` if not already present:

```bash
brew install android-platform-tools
```

## Installation

### Quick install

```bash
git clone https://github.com/YOUR_USERNAME/scrcpy-mac-app.git
cd scrcpy-mac-app
chmod +x install.sh
./install.sh
```

### Manual install

1. Copy `Scrcpy.app` to `~/Applications/`
2. Make the launcher executable:
   ```bash
   chmod +x ~/Applications/Scrcpy.app/Contents/MacOS/scrcpy-launcher
   ```
3. Add to Dock — open Finder, navigate to `~/Applications`, drag **Scrcpy** to your Dock

## Usage

1. Connect your Android device via **USB** or set up **Wi-Fi debugging**
2. Click the **Scrcpy** icon in your Dock
3. Your device screen will be mirrored ✨

## How it works

The `.app` bundle contains a simple shell script that:

1. Adds Homebrew paths to `$PATH`
2. Runs `scrcpy` with any passed arguments

That's it. No magic, no dependencies, no background services.

## Project structure

```
scrcpy-mac-app/
├── README.md
├── install.sh              # One-click installer
├── assets/
│   └── icon.png            # App icon source
└── Scrcpy.app/
    └── Contents/
        ├── Info.plist       # macOS app metadata
        ├── MacOS/
        │   └── scrcpy-launcher   # Shell script entry point
        └── Resources/
            └── AppIcon.icns      # Compiled app icon
```

## Uninstall

```bash
rm -rf ~/Applications/Scrcpy.app
```

## Credits

- [scrcpy](https://github.com/Genymobile/scrcpy) by Genymobile — the actual screen mirroring tool
- This wrapper just makes it more convenient on macOS

## License

MIT — do whatever you want with it.
