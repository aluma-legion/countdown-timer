#!/bin/bash
# Builds "mac/build/Countdown Timer.app" for Apple and Intel Macs. Needs Xcode or its command line tools.
set -euo pipefail
pids=()
cd "$(dirname "$0")"

APP="build/Countdown Timer.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/icon.iconset

for arch in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" main.swift -o "build/$arch" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
lipo -create build/arm64 build/x86_64 -output "$APP/Contents/MacOS/CountdownTimer"
rm build/arm64 build/x86_64
cp ../index.html "$APP/Contents/Resources/"

# Mac icons have a clear margin around them; widening the viewBox adds it.
sed -e 's/viewBox="0 0 512 512"/viewBox="-50 -50 612 612"/' -e 's/width="512" height="512" viewBox/width="1024" height="1024" viewBox/' ../icon.svg > build/icon.svg
sips -s format png build/icon.svg --out build/icon.png >/dev/null
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out build/icon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon.png --out build/icon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/icon.iconset -o "$APP/Contents/Resources/icon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Countdown Timer</string>
  <key>CFBundleIdentifier</key><string>local.countdown-timer</string>
  <key>CFBundleExecutable</key><string>CountdownTimer</string>
  <key>CFBundleIconFile</key><string>icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

rm -rf build/icon.*
codesign --force --sign - "$APP"
echo "Built mac/$APP"
