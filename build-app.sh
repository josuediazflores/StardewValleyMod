#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="Stardew Mod Manager"
OUTPUT_DIR="$PWD/build"
SIGN_IDENTITY="${SMM_SIGN_IDENTITY:-}"
NOTARY_PROFILE="${SMM_NOTARY_PROFILE:-}"
MODE="${1:-}"
case "$MODE" in
    ""|--release) ;;
    *) echo "Usage: bash build-app.sh [--release]" >&2; exit 2 ;;
esac

HEAD_TAG=$(git describe --tags --exact-match --match 'v[0-9]*' HEAD 2>/dev/null || true)
if [[ "$MODE" == "--release" ]]; then
    [[ -n "$HEAD_TAG" && -n "$SIGN_IDENTITY" && -n "$NOTARY_PROFILE" ]] || {
        echo "Publishing requires a version tag, SMM_SIGN_IDENTITY and SMM_NOTARY_PROFILE." >&2
        exit 1
    }
    [[ -z "$(git status --porcelain)" ]] || {
        echo "Build the release from a clean checkout of $HEAD_TAG." >&2
        exit 1
    }
    APP_VERSION="${HEAD_TAG#v}"
else
    # Build a candidate before creating its public tag.
    BASE_TAG=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || echo v0.0.0)
    APP_VERSION="${SMM_BUILD_VERSION:-${BASE_TAG#v}}"
fi
[[ "$APP_VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "Invalid app version: $APP_VERSION" >&2; exit 1; }

# File Provider may attach Finder metadata in synced checkouts. Sign and zip in
# a local staging directory before copying the final artifacts to build/.
STAGE=$(mktemp -d /private/tmp/stardew-mod-manager-build.XXXXXXXX)
trap 'rm -rf "$STAGE"' EXIT
APP_DIR="$STAGE/$APP_NAME.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$OUTPUT_DIR"

echo "Building $APP_NAME $APP_VERSION for Apple Silicon and Intel..."
BINARIES=()
for arch in arm64 x86_64; do
    swift build -c release --arch "$arch"
    BIN_DIR=$(swift build -c release --arch "$arch" --show-bin-path)
    BINARIES+=("$BIN_DIR/StardewModManager")
done
lipo -create "${BINARIES[@]}" -output "$APP_DIR/Contents/MacOS/StardewModManager"
lipo "$APP_DIR/Contents/MacOS/StardewModManager" -verify_arch arm64 x86_64

BUNDLE_NAME="StardewModManager_StardewModManager.bundle"
RESOURCE_BUNDLE="$APP_DIR/Contents/MacOS/$BUNDLE_NAME"
ditto --norsrc --noextattr --noacl "$BIN_DIR/$BUNDLE_NAME" "$RESOURCE_BUNDLE"
cp -X StardewModManager/Resources/AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"

# Create Info.plist
cat > "$APP_DIR/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Stardew Mod Manager</string>
    <key>CFBundleDisplayName</key>
    <string>Stardew Mod Manager</string>
    <key>CFBundleIdentifier</key>
    <string>com.stardewmodmanager.app</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>StardewModManager</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <!-- All API/CDN endpoints are HTTPS; only the embedded Nexus web view may load mixed content -->
        <key>NSAllowsArbitraryLoadsInWebContent</key>
        <true/>
    </dict>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Stardew Mod Manager uses local network to sync modpacks with nearby players.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_smm-sync._tcp</string>
    </array>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>NXM Protocol</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>nxm</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

if [[ -n "$SIGN_IDENTITY" ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$RESOURCE_BUNDLE"
    codesign --force --timestamp --options runtime --entitlements StardewModManager.entitlements --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    echo "Local build uses an ad hoc signature."
    codesign --force --deep --sign - "$APP_DIR"
fi
codesign --verify --all-architectures --deep --strict "$APP_DIR"

ZIP_PATH="$STAGE/Stardew.Mod.Manager.zip"
ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"
if [[ "$MODE" == "--release" ]]; then
    xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP_DIR"
    xcrun stapler validate "$APP_DIR"
    spctl -a -t exec -vv "$APP_DIR"
    rm "$ZIP_PATH"
    ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"
fi

# Validate the exact ZIP consumed by both distribution sites.
ditto -xk "$ZIP_PATH" "$STAGE/check"
CHECK_APP="$STAGE/check/$APP_NAME.app"
codesign --verify --all-architectures --strict --deep "$CHECK_APP"
lipo "$CHECK_APP/Contents/MacOS/StardewModManager" -verify_arch arm64 x86_64
if [[ "$MODE" == "--release" ]]; then
    xcrun stapler validate "$CHECK_APP"
    spctl -a -t exec -vv "$CHECK_APP"
fi

# Keep the previous build available until the new archive is complete.
rm -rf "$OUTPUT_DIR/$APP_NAME.app"
ditto --norsrc --noextattr --noacl "$APP_DIR" "$OUTPUT_DIR/$APP_NAME.app"
cp "$ZIP_PATH" "$OUTPUT_DIR/Stardew.Mod.Manager.zip"
cp "$ZIP_PATH" "$OUTPUT_DIR/$APP_NAME.zip"
echo "Built $OUTPUT_DIR/$APP_NAME.app and $OUTPUT_DIR/Stardew.Mod.Manager.zip"

if [[ "$MODE" == "--release" ]]; then
    gh release create "$HEAD_TAG" "$ZIP_PATH#$APP_NAME.zip" --verify-tag --title "$HEAD_TAG" --generate-notes --latest
fi
