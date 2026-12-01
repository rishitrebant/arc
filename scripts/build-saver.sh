#!/bin/bash
#
# Builds ARC's screen saver: dist/ARC.saver
#
#   ./scripts/build-saver.sh            build it
#   ./scripts/build-saver.sh install    build it and copy it to
#                                       ~/Library/Screen Savers
#
# Then pick "ARC" in System Settings → Screen Saver. It shows a big clock
# and what's playing; the ARC app has to be running to supply the music.

set -euo pipefail

cd "$(dirname "$0")/.."

OUT="dist/ARC.saver"
TMP="$(mktemp -d)"

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS"

for ARCH in arm64 x86_64; do
    swiftc scripts/saver/ARCSaver.swift \
        -module-name ARCSaver -parse-as-library \
        -target "$ARCH-apple-macos14.0" \
        -emit-library -Xlinker -bundle \
        -framework ScreenSaver -framework SwiftUI -framework AppKit \
        -o "$TMP/ARCSaver-$ARCH"
done

lipo -create "$TMP"/ARCSaver-arm64 "$TMP"/ARCSaver-x86_64 -output "$OUT/Contents/MacOS/ARCSaver"

cat > "$OUT/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>ARCSaver</string>
    <key>CFBundleIdentifier</key><string>com.island.app.saver</string>
    <key>CFBundleName</key><string>ARC</string>
    <key>CFBundlePackageType</key><string>BNDL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>ARCSaverView</string>
</dict>
</plist>
PLIST

IDENTITY="-"
security find-identity -p codesigning | grep -q '"ARC Signing"' && IDENTITY="ARC Signing"
codesign --force --sign "$IDENTITY" "$OUT"

echo "✓ $OUT"

if [ "${1:-}" = "install" ]; then
    mkdir -p "$HOME/Library/Screen Savers"
    rm -rf "$HOME/Library/Screen Savers/ARC.saver"
    cp -R "$OUT" "$HOME/Library/Screen Savers/"
    echo "✓ Installed. Choose “ARC” in System Settings → Screen Saver."
fi
