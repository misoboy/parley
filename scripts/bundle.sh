#!/bin/zsh
# swift build 결과물을 Parley.app 묶음으로 조립한다. Xcode 없이 Command Line Tools만으로 동작.
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

CONFIG="${1:-release}"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"

# PARLEY_UNIVERSAL=1 이면 애플 실리콘과 인텔 맥 양쪽에서 도는 실행 파일을 만든다 (배포용)
FLAGS=(-c "$CONFIG")
if [[ "${PARLEY_UNIVERSAL:-0}" == "1" ]]; then
    FLAGS+=(--arch arm64 --arch x86_64)
fi
swift build "${FLAGS[@]}"

BIN="$(swift build "${FLAGS[@]}" --show-bin-path)/Parley"
APP="$ROOT/build/Parley.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Parley"

# 아이콘은 scripts/make-icon.swift 로 만들어 커밋해 둔 것을 복사한다
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Parley</string>
    <key>CFBundleDisplayName</key><string>Parley</string>
    <key>CFBundleIdentifier</key><string>local.parley.app</string>
    <key>CFBundleExecutable</key><string>Parley</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHumanReadableCopyright</key><string>Copyright © 2026 misoboy and Parley contributors. GPL-3.0-or-later. Original project: github.com/misoboy/parley</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "경고: 임시 서명 실패 (실행에는 지장 없을 수 있음)"
touch "$APP"  # Finder와 Dock이 아이콘을 다시 읽게 한다
echo "완성: $APP ($VERSION, $(lipo -archs "$APP/Contents/MacOS/Parley"))"
