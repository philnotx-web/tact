#!/usr/bin/env bash
#
# Builds Tact.app and a DMG.
#
#   ./build.sh            → build/Tact.app and build/Tact-<version>.dmg
#   ./build.sh --run      → build, then open the app
#   ./build.sh --install  → build, then copy Tact.app to /Applications and open it
#   ./build.sh --dev      → a build that can record videos and pictures (TACT_DEMO, …).
#                           No DMG: this one is not for others.
#   UNIVERSAL=1 ./build.sh → Apple silicon + Intel (needs full Xcode)
#
# Requirements: macOS 14 or later and Xcode or the Command Line Tools
# (install with: xcode-select --install). Xcode 26 or later gives you the
# native Liquid Glass material; older toolchains fall back to vibrancy.

set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Tact"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
ADAPTER_SRC="Vendor/MediaRemoteAdapter"
FRAMEWORK="$BUILD_DIR/MediaRemoteAdapter.framework"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Support/Info.plist)

RUN=0
INSTALL=0
DEV=0
for arg in "$@"; do
  case "$arg" in
    --run) RUN=1 ;;
    --install) INSTALL=1 ;;
    --dev) DEV=1 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

step() { printf "\n\033[1m→ %s\033[0m\n" "$1"; }

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift wasn't found. Install Xcode or run: xcode-select --install"
  exit 1
fi

step "Swift: $(swift --version 2>&1 | head -n 1)"

# 1. Compile the app
SWIFT_FLAGS=(-c release)
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  SWIFT_FLAGS+=(--arch arm64 --arch x86_64)
fi
step "Compiling Tact"
swift build "${SWIFT_FLAGS[@]}"
BIN_DIR=$(swift build "${SWIFT_FLAGS[@]}" --show-bin-path)

# 2. Compile the MediaRemote adapter (same sources and flags as its CMakeLists.txt).
#    Always universal: it's loaded into /usr/bin/perl, which runs natively.
step "Compiling MediaRemoteAdapter.framework"
rm -rf "$FRAMEWORK"
mkdir -p "$FRAMEWORK/Versions/A/Resources"
xcrun clang -dynamiclib -fobjc-arc -fvisibility=default -O2 \
  -mmacosx-version-min=14.0 -arch arm64 -arch x86_64 \
  -I "$ADAPTER_SRC/include" -I "$ADAPTER_SRC/src" \
  "$ADAPTER_SRC"/src/adapter/*.m \
  "$ADAPTER_SRC/src/private/MediaRemote.m" \
  "$ADAPTER_SRC/src/utility/Debounce.m" \
  "$ADAPTER_SRC/src/utility/helpers.m" \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
  -o "$FRAMEWORK/Versions/A/MediaRemoteAdapter"
cat > "$FRAMEWORK/Versions/A/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
	<key>CFBundleIdentifier</key><string>app.tact.MediaRemoteAdapter</string>
	<key>CFBundleName</key><string>MediaRemoteAdapter</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>0.1</string>
	<key>CFBundleVersion</key><string>0.1.0</string>
</dict>
</plist>
PLIST
ln -sfh A "$FRAMEWORK/Versions/Current"
ln -sfh Versions/Current/MediaRemoteAdapter "$FRAMEWORK/MediaRemoteAdapter"
ln -sfh Versions/Current/Resources "$FRAMEWORK/Resources"

# 3. Assemble the app bundle
step "Assembling $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
# Without the notes for the debugger: they name the folders on the Mac that built it.
strip -S "$APP/Contents/MacOS/$APP_NAME"
# Tact only uses libraries of macOS. The folders the linker noted for others (this Mac's
# developer tools, the app's own folder) go, so nobody can put a library there.
otool -l "$APP/Contents/MacOS/$APP_NAME" | awk '/LC_RPATH/ { r = 1 } r && $1 == "path" { sub(/^ *path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print; r = 0 }' | sort -u | while read -r rpath; do
  [[ "$rpath" == /usr/lib/swift ]] || install_name_tool -delete_rpath "$rpath" "$APP/Contents/MacOS/$APP_NAME" 2>/dev/null
done
cp Support/Info.plist "$APP/Contents/Info.plist"
if [[ $DEV == 1 ]]; then
  /usr/libexec/PlistBuddy -c "Add :TactDevelopment bool true" "$APP/Contents/Info.plist"
fi
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp "$ADAPTER_SRC/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/mediaremote-adapter.pl"
cp -R "$FRAMEWORK" "$APP/Contents/Frameworks/"
cp "$ADAPTER_SRC/LICENSE" "$APP/Contents/Resources/MediaRemoteAdapter-LICENSE.txt"   # BSD: goes with every copy
printf "APPL????" > "$APP/Contents/PkgInfo"

# 4. Sign. With the local certificate "Tact Local Signing" in the keychain, every
#    build has the same identity, so macOS keeps permissions (Accessibility, keychain
#    access) across rebuilds. Without it, Tact is signed ad-hoc and permissions have
#    to be granted again after each build. Override with SIGN_IDENTITY=…
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]] && security find-certificate -c "Tact Local Signing" >/dev/null 2>&1; then
  SIGN_IDENTITY="Tact Local Signing"
fi
if [[ -n "$SIGN_IDENTITY" ]]; then
  step "Signing ($SIGN_IDENTITY)"
else
  step "Signing (ad-hoc)"
  SIGN_IDENTITY="-"
fi
#    The hardened runtime keeps other software from loading code into Tact, which could
#    then use Tact's permissions. The entitlements name the three things Tact may ask for.
codesign --force --timestamp=none --options runtime --sign "$SIGN_IDENTITY" "$APP/Contents/Frameworks/MediaRemoteAdapter.framework"
codesign --force --timestamp=none --options runtime --entitlements Support/Tact.entitlements --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
SIGNATURE=$(codesign -dv "$APP" 2>&1)
if [[ "$SIGNATURE" != *"(runtime)"* && "$SIGNATURE" != *",runtime)"* ]]; then
  echo "The hardened runtime is missing. This build must not go out."
  exit 1
fi

# 5. DMG with an Applications shortcut
DMG="$BUILD_DIR/$APP_NAME-$VERSION.dmg"
if [[ $DEV == 0 ]]; then
step "Creating DMG"
STAGING="$BUILD_DIR/dmg"
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGING"
fi

step "Done"
echo "  App: $APP"
if [[ $DEV == 0 ]]; then echo "  DMG: $DMG"; else echo "  For recordings only"; fi

if [[ $INSTALL == 1 ]]; then
  step "Installing to /Applications"
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  open "/Applications/$APP_NAME.app"
elif [[ $RUN == 1 ]]; then
  open "$APP"
fi
