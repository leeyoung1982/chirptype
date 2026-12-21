#!/usr/bin/env bash
set -euo pipefail

CONFIG="${1:-release}"
if [[ "$CONFIG" != "debug" && "$CONFIG" != "release" ]]; then
    echo "Usage: $0 [debug|release]" >&2
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ChirpType"
EXECUTABLE_NAME="ChirpType"
BUNDLE_ID="studio.butea.chirptype"
APP_DIR="${ROOT_DIR}/build/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

TOOLCHAIN_SWIFT="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
if [[ -x "$TOOLCHAIN_SWIFT" ]]; then
    SWIFT_BIN="$TOOLCHAIN_SWIFT"
else
    SWIFT_BIN="swift"
fi

SWIFT_FLAGS=()
if [[ "${SWIFT_SANDBOX_COMPAT:-0}" == "1" ]]; then
    SWIFT_FLAGS+=(--disable-sandbox --build-system native)
fi

echo "Building ${EXECUTABLE_NAME} (${CONFIG})..."
if [[ ${#SWIFT_FLAGS[@]} -gt 0 ]]; then
    "$SWIFT_BIN" build "${SWIFT_FLAGS[@]}" --package-path "$ROOT_DIR" -c "$CONFIG" --product "$EXECUTABLE_NAME"
    BIN_PATH="$("$SWIFT_BIN" build "${SWIFT_FLAGS[@]}" --package-path "$ROOT_DIR" -c "$CONFIG" --product "$EXECUTABLE_NAME" --show-bin-path)"
else
    "$SWIFT_BIN" build --package-path "$ROOT_DIR" -c "$CONFIG" --product "$EXECUTABLE_NAME"
    BIN_PATH="$("$SWIFT_BIN" build --package-path "$ROOT_DIR" -c "$CONFIG" --product "$EXECUTABLE_NAME" --show-bin-path)"
fi
BUILT_EXECUTABLE="${BIN_PATH}/${EXECUTABLE_NAME}"

if [[ ! -f "$BUILT_EXECUTABLE" ]]; then
    echo "Error: executable not found at ${BUILT_EXECUTABLE}" >&2
    exit 1
fi

echo "Assembling ${APP_DIR}..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILT_EXECUTABLE" "${MACOS_DIR}/${EXECUTABLE_NAME}"
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [[ -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
for icon_png in "${ROOT_DIR}/Resources/Icons"/menubarTemplate*.png; do
    if [[ -f "$icon_png" ]]; then
        cp "$icon_png" "${RESOURCES_DIR}/"
    fi
done

if [[ -f "${ROOT_DIR}/Resources/Brand/oops-avatar.png" ]]; then
    cp "${ROOT_DIR}/Resources/Brand/oops-avatar.png" "${RESOURCES_DIR}/oops-avatar.png"
fi

SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
    if security find-identity -p codesigning 2>/dev/null | grep -q "ChirpType Local Dev"; then
        SIGN_IDENTITY="ChirpType Local Dev"
    elif security find-identity -p codesigning 2>/dev/null | grep -q "Butea Voice Local Dev"; then
        SIGN_IDENTITY="Butea Voice Local Dev"
    fi
fi

if [[ "$SIGN_IDENTITY" == "-" || -z "$SIGN_IDENTITY" ]]; then
    echo "Using ad-hoc signature."
    echo "Tip: Create a self-signed 'ChirpType Local Dev' Code Signing cert in Keychain Access to keep Accessibility permission across rebuilds."
    codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_DIR"
else
    echo "Signing with identity: ${SIGN_IDENTITY}"
    codesign --force --deep --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP_DIR"
fi

echo "Verifying app signature..."
codesign --verify --deep --strict "$APP_DIR"
touch "$APP_DIR"
echo "Done: ${APP_DIR}"
