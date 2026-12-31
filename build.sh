#!/bin/bash
# Đóng thành .app vì macOS chỉ cấp quyền nghe âm thanh hệ thống cho app có Info.plist.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/HaloBeat.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>studio.naai.halo-beat</string>
<key>CFBundleName</key><string>HaloBeat</string>
<key>CFBundleExecutable</key><string>halo-beat</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.4</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>14.2</string>
<key>LSUIElement</key><true/>
<key>NSAudioCaptureUsageDescription</key><string>Nghe nhạc máy đang phát để đèn Halo sáng theo âm lượng. Không ghi lại âm thanh.</string>
</dict></plist>
P
swiftc -O -swift-version 5 -target arm64-apple-macosx14.2 Sources/*.swift -o "$APP/Contents/MacOS/halo-beat" \
  -F/System/Library/PrivateFrameworks -framework IOMobileFramebuffer -framework IOKit -framework CoreAudio -framework ScreenCaptureKit -framework AppKit
# Chứng chỉ cố định để macOS giữ quyền qua các lần build.
codesign --force --sign "${HALO_SIGN_ID:-HomeMonitor Development}" "$APP"
