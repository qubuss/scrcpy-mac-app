#!/bin/zsh
# ─────────────────────────────────────────────────────────────
# build.sh — Compile ScrcpyMenuBar.swift into macOS app bundle
# Usage: ./build.sh
# ─────────────────────────────────────────────────────────────

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SWIFT_FILE="$SCRIPT_DIR/ScrcpyMenuBar.swift"
OUTPUT="$SCRIPT_DIR/Scrcpy.app/Contents/MacOS/ScrcpyMenuBar"

echo "🔨 Building ScrcpyMenuBar..."

# Check for swiftc
if ! command -v swiftc &>/dev/null; then
    echo "❌ swiftc not found. Install Xcode Command Line Tools:"
    echo "   xcode-select --install"
    exit 1
fi

# Compile
echo "   Compiling $SWIFT_FILE..."
swiftc "$SWIFT_FILE" \
    -target arm64-apple-macos12.0 \
    -O \
    -framework Cocoa \
    -o "$OUTPUT"

echo "   ✅ Compiled to $OUTPUT"

# Strip debug symbols
echo "   Stripping debug symbols..."
strip "$OUTPUT"

# Ad-hoc codesign
echo "   Signing..."
codesign --force --sign - "$SCRIPT_DIR/Scrcpy.app/Contents/MacOS/scrcpy-launcher" 2>/dev/null || true
codesign --force --sign - "$OUTPUT"

# Verify binary
echo "   Verifying..."
codesign --verify "$OUTPUT" && echo "   ✅ Binary signature valid" || echo "   ⚠️  Binary signature verification failed"

# File info
echo ""
echo "📦 Build complete!"
ls -lh "$OUTPUT"
echo ""
echo "To run: open $SCRIPT_DIR/Scrcpy.app"
echo "To install: ./install.sh"
