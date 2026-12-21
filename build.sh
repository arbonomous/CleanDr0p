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

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if [ "$UNIVERSAL" = true ]; then
    echo "==> Building ${APP_NAME} (Release • arm64)..."
    swift build -c release --arch arm64 --package-path "$SCRIPT_DIR"
    ARM_BIN_DIR="$(swift build -c release --arch arm64 --package-path "$SCRIPT_DIR" --show-bin-path)"
    ARM_BIN="$ARM_BIN_DIR/$APP_NAME"

    echo "==> Building ${APP_NAME} (Release • x86_64)..."
    swift build -c release --arch x86_64 --package-path "$SCRIPT_DIR"
    X86_BIN_DIR="$(swift build -c release --arch x86_64 --package-path "$SCRIPT_DIR" --show-bin-path)"
    X86_BIN="$X86_BIN_DIR/$APP_NAME"

    if [ ! -f "$ARM_BIN" ]; then
        echo "Error: Built arm64 executable not found at $ARM_BIN" >&2
        exit 1
    fi
    if [ ! -f "$X86_BIN" ]; then
        echo "Error: Built x86_64 executable not found at $X86_BIN" >&2
        exit 1
    fi

    echo "==> Creating universal binary with lipo..."
    lipo -create "$ARM_BIN" "$X86_BIN" -output "$MACOS_DIR/$APP_NAME"
    chmod +x "$MACOS_DIR/$APP_NAME"

    BUILT_ARCHS="$(lipo -archs "$MACOS_DIR/$APP_NAME")"
    echo "    Slices: $BUILT_ARCHS"
    case " $BUILT_ARCHS " in
        *" arm64 "*) ;;
        *) echo "Error: Universal binary missing arm64 slice ($BUILT_ARCHS)" >&2; exit 1 ;;
    esac
    case " $BUILT_ARCHS " in
        *" x86_64 "*) ;;
        *) echo "Error: Universal binary missing x86_64 slice ($BUILT_ARCHS)" >&2; exit 1 ;;
    esac
else
    echo "==> Building ${APP_NAME} (Release)..."
    swift build -c release --package-path "$SCRIPT_DIR"
    BIN_DIR="$(swift build -c release --package-path "$SCRIPT_DIR" --show-bin-path)"
    EXECUTABLE_SRC="$BIN_DIR/$APP_NAME"

    if [ ! -f "$EXECUTABLE_SRC" ]; then
        echo "Error: Built executable not found at $EXECUTABLE_SRC" >&2
        exit 1
    fi

    cp "$EXECUTABLE_SRC" "$MACOS_DIR/$APP_NAME"
    chmod +x "$MACOS_DIR/$APP_NAME"
fi

cp "$SCRIPT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

STAMPED_BUILD_NUMBER="${BUILD_NUMBER:-$(git -C "$SCRIPT_DIR" rev-list --count HEAD 2>/dev/null || echo "1")}"
STAMPED_COMMIT_SHA="${COMMIT_SHA:-$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || echo "dev")}"
STAMPED_SHORT_SHA="${SHORT_SHA:-$(git -C "$SCRIPT_DIR" rev-parse --short=7 HEAD 2>/dev/null || echo "dev")}"
STAMPED_BUILD_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

if [ -x /usr/libexec/PlistBuddy ]; then
    echo "==> Stamping build metadata (build ${STAMPED_BUILD_NUMBER} • ${STAMPED_SHORT_SHA})..."
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${STAMPED_BUILD_NUMBER}" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CleanDr0pCommitSHA ${STAMPED_COMMIT_SHA}" "$CONTENTS_DIR/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CleanDr0pCommitSHA string ${STAMPED_COMMIT_SHA}" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CleanDr0pShortSHA ${STAMPED_SHORT_SHA}" "$CONTENTS_DIR/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CleanDr0pShortSHA string ${STAMPED_SHORT_SHA}" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CleanDr0pBuildDate ${STAMPED_BUILD_DATE}" "$CONTENTS_DIR/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CleanDr0pBuildDate string ${STAMPED_BUILD_DATE}" "$CONTENTS_DIR/Info.plist"
else
    echo "    Note: PlistBuddy not found; skipping metadata stamping."
fi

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
