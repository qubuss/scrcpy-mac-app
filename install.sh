#!/bin/zsh
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Scrcpy.app"
INSTALL_DIR="$HOME/Applications"

echo "🔍 Checking prerequisites..."

# Check if scrcpy is installed
if ! command -v scrcpy &>/dev/null; then
    echo "❌ scrcpy is not installed."
    echo "   Install it with: brew install scrcpy"
    exit 1
fi

SCRCPY_PATH="$(which scrcpy)"
echo "✅ scrcpy found at: $SCRCPY_PATH"

# Check if adb is available
if ! command -v adb &>/dev/null; then
    echo "⚠️  adb not found. Install it with: brew install android-platform-tools"
fi

echo ""
echo "📦 Installing $APP_NAME to $INSTALL_DIR..."

# Kill running instance if any
pkill -f ScrcpyMenuBar 2>/dev/null && echo "   Stopped running instance..." && sleep 1 || true

# Create install directory if needed
mkdir -p "$INSTALL_DIR"

# Remove old version if exists
if [[ -d "$INSTALL_DIR/$APP_NAME" ]]; then
    echo "   Removing previous installation..."
    rm -rf "$INSTALL_DIR/$APP_NAME"
fi

# Copy app bundle
cp -R "$SCRIPT_DIR/$APP_NAME" "$INSTALL_DIR/$APP_NAME"

# Make executables executable
chmod +x "$INSTALL_DIR/$APP_NAME/Contents/MacOS/ScrcpyMenuBar"
chmod +x "$INSTALL_DIR/$APP_NAME/Contents/MacOS/scrcpy-launcher"

# Clear quarantine flag (Gatekeeper bypass for unsigned app)
xattr -cr "$INSTALL_DIR/$APP_NAME" 2>/dev/null || true

# Register with macOS
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALL_DIR/$APP_NAME"

echo ""
echo "✅ Installed! You can find Scrcpy in:"
echo "   📁 $INSTALL_DIR/$APP_NAME"
echo ""
echo "Scrcpy v2.0 runs as a menu bar app (no Dock icon)."
echo "Look for the 📱 icon in your menu bar!"
echo ""
echo "To launch: open $INSTALL_DIR/$APP_NAME"
echo ""
echo "🎉 Done!"
