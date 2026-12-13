#!/bin/zsh
# 만든 앱이 실제로 떠서 창을 그리는지 확인한다. 토론 기록은 임시 폴더를 쓴다.
# 사용: ./scripts/smoke-test.sh [Parley.app 경로]   (기본: build/Parley.app)
set -euo pipefail

ROOT="${0:A:h:h}"
APP="${1:-$ROOT/build/Parley.app}"
BIN="$APP/Contents/MacOS/Parley"
WORK="$(mktemp -d)"

PARLEY_HOME="$WORK/home" PARLEY_SNAPSHOT="$WORK/shot" PARLEY_SNAPSHOT_INTERVAL=1 "$BIN" >"$WORK/out.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true; rm -rf "$WORK"' EXIT

for _ in {1..40}; do
    if [[ -s "$WORK/shot-latest.png" ]]; then
        echo "확인: 창이 떴습니다 ($(stat -f %z "$WORK/shot-latest.png") bytes)"
        exit 0
    fi
    if ! kill -0 $PID 2>/dev/null; then
        echo "앱이 바로 끝났습니다." >&2
        cat "$WORK/out.log" >&2
        exit 1
    fi
    sleep 1
done

echo "40초 안에 창이 뜨지 않았습니다." >&2
cat "$WORK/out.log" >&2
exit 1
