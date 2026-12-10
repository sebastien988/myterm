#!/usr/bin/env bash
# Build myterm.app and package it as a DMG. Must run on macOS.
#
#   scripts/build-macos-dmg.sh            # universal (Apple Silicon + Intel)
#   UNIVERSAL=0 scripts/build-macos-dmg.sh  # current architecture only
#
# Output: dist/myterm-<version>.dmg
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="myterm"
VERSION="$(grep -m1 '^version' Cargo.toml | sed -E 's/version *= *"([^"]+)"/\1/')"
DIST="dist"
APP="$DIST/$APP_NAME.app"
DMG="$DIST/$APP_NAME-$VERSION.dmg"

rm -rf "$DIST"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 1. Compile.
export MACOSX_DEPLOYMENT_TARGET=11.0
if [[ "${UNIVERSAL:-1}" == "1" ]]; then
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  cargo build --release --target aarch64-apple-darwin
  cargo build --release --target x86_64-apple-darwin
  lipo -create \
    target/aarch64-apple-darwin/release/$APP_NAME \
    target/x86_64-apple-darwin/release/$APP_NAME \
    -output "$APP/Contents/MacOS/$APP_NAME"
else
  cargo build --release
  cp target/release/$APP_NAME "$APP/Contents/MacOS/$APP_NAME"
fi

# 2. Info.plist.
sed "s/__VERSION__/$VERSION/g" macos/Info.plist > "$APP/Contents/Info.plist"

# 3. Icon (.icns) from the 1024px logo.
ICONSET="$DIST/$APP_NAME.iconset"
mkdir -p "$ICONSET"
SRC="docs/logo/icon-1024.png"
for size in 16 32 128 256 512; do
  sips -z $size $size "$SRC" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double "$SRC" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/$APP_NAME.icns"
rm -rf "$ICONSET"

# 4. Ad-hoc sign so it launches on Apple Silicon (no Developer ID needed).
codesign --force --deep --sign - "$APP"

# 5. DMG with a drag-to-Applications layout.
STAGE="$DIST/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"

echo "Built $DMG"
