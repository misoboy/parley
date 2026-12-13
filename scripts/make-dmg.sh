#!/bin/zsh
# build/Parley.app 을 내려받아 설치할 수 있는 DMG로 묶는다.
# 먼저 `PARLEY_UNIVERSAL=1 ./scripts/bundle.sh release` 로 앱을 만들어 둔다.
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
APP="$ROOT/build/Parley.app"
DMG="$ROOT/build/Parley-$VERSION.dmg"

if [[ ! -d "$APP" ]]; then
    echo "build/Parley.app 이 없습니다. 먼저 ./scripts/bundle.sh release 를 실행하세요." >&2
    exit 1
fi

BUILT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
if [[ "$BUILT" != "$VERSION" ]]; then
    echo "앱 버전($BUILT)이 VERSION 파일($VERSION)과 다릅니다. 앱을 다시 빌드하세요." >&2
    exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# ditto 는 서명과 확장 속성을 그대로 옮긴다
ditto "$APP" "$STAGE/Parley.app"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/scripts/dmg-readme.txt" "$STAGE/Read me first - 먼저 읽어 주세요.txt"

rm -f "$DMG"
# 새 macOS 는 diskutil image 를 권하지만 macOS 14, 15 에는 없어서 hdiutil 을 쓴다
hdiutil create -volname "Parley $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" 2> >(grep -v "is deprecated" >&2) >/dev/null

(cd "$ROOT/build" && shasum -a 256 "Parley-$VERSION.dmg" > "Parley-$VERSION.dmg.sha256")
echo "완성: $DMG"
cat "$DMG.sha256"
