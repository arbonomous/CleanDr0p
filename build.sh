#!/usr/bin/env bash
set -euo pipefail

APP_NAME="CleanDr0p"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

INSTALL_TO_APPS=false
UNIVERSAL=false
OPEN_AFTER_BUILD=false

for arg in "$@"; do
    case "$arg" in
        --install)
            INSTALL_TO_APPS=true
            ;;
        --universal)
            UNIVERSAL=true
            ;;
        --open)
            OPEN_AFTER_BUILD=true
            ;;
        -h|--help)
            cat <<EOF
Usage: ./build.sh [options]

Options:
  --install     Copy ${APP_NAME}.app to /Applications/${APP_NAME}.app
  --universal   Build a universal binary (arm64 + x86_64)
  --open        Launch ${APP_NAME}.app after building
  -h, --help    Show this help message
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            echo "Run './build.sh --help' for usage." >&2
            exit 1
            ;;
    esac
done

ARCH_FLAGS=()
if [ "$UNIVERSAL" = true ]; then
    ARCH_FLAGS+=(--arch arm64 --arch x86_64)
fi

echo "==> Building ${APP_NAME} (Release)..."
if [ "${#ARCH_FLAGS[@]}" -gt 0 ]; then
    swift build -c release "${ARCH_FLAGS[@]}" --package-path "$SCRIPT_DIR"
    BIN_DIR="$(swift build -c release "${ARCH_FLAGS[@]}" --package-path "$SCRIPT_DIR" --show-bin-path)"
else
    swift build -c release --package-path "$SCRIPT_DIR"
    BIN_DIR="$(swift build -c release --package-path "$SCRIPT_DIR" --show-bin-path)"
fi

EXECUTABLE_SRC="$BIN_DIR/$APP_NAME"
if [ ! -f "$EXECUTABLE_SRC" ]; then
    echo "Error: Built executable not found at $EXECUTABLE_SRC" >&2
    exit 1
fi

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE_SRC" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$SCRIPT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

if [ -f "$SCRIPT_DIR/Scripts/generate_icon.swift" ] && command -v iconutil >/dev/null 2>&1; then
    echo "==> Generating AppIcon.icns..."
    if swift "$SCRIPT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"; then
        if iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"; then
            echo "    App icon embedded."
        else
            echo "    Warning: iconutil failed; continuing without custom icon." >&2
        fi
    else
        echo "    Warning: icon generation script failed; continuing without custom icon." >&2
    fi
    rm -rf "$ICONSET_DIR"
else
    echo "    Note: iconutil not found; skipping custom icon generation."
fi

if command -v codesign >/dev/null 2>&1; then
    echo "==> Ad-hoc code signing with entitlements..."
    codesign --force --deep --sign - \
        --entitlements "$SCRIPT_DIR/Resources/CleanDr0p.entitlements" \
        "$APP_BUNDLE"
else
    echo "    Warning: codesign not found; bundle left unsigned." >&2
fi

TARGET_APP="$APP_BUNDLE"
if [ "$INSTALL_TO_APPS" = true ]; then
    echo "==> Installing to /Applications/${APP_NAME}.app..."
    rm -rf "/Applications/${APP_NAME}.app"
    cp -R "$APP_BUNDLE" "/Applications/${APP_NAME}.app"
    TARGET_APP="/Applications/${APP_NAME}.app"
    echo "==> Installed: $TARGET_APP"
else
    echo "==> Build complete: $APP_BUNDLE"
    echo "    Tip: Run './build.sh --install' or drag build/${APP_NAME}.app into /Applications."
fi

if [ "$OPEN_AFTER_BUILD" = true ] && command -v open >/dev/null 2>&1; then
    echo "==> Launching ${TARGET_APP}..."
    open "$TARGET_APP"
fi
