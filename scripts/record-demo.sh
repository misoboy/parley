#!/bin/zsh
# README에 넣는 움직이는 화면(docs/images/demo-ko.gif, demo-en.gif)을 다시 만든다.
# 실제 에이전트로 토론을 한 번 돌리면서 창을 1초마다 받아 ffmpeg로 묶는다. 내 토론 기록은 건드리지 않는다.
#
#   ./scripts/record-demo.sh "주제" "claude:sonnet,antigravity:gemini-4-carbon-low" dark ko
#   ./scripts/record-demo.sh "A topic" "claude:sonnet,claude:haiku" dark en
set -euo pipefail
cd "${0:A:h:h}"

TOPIC="${1:-회원 12명인 동네 독서 모임의 내년 상반기 운영 방안}"
AGENTS="${2:-claude:sonnet,claude:haiku}"
THEME="${3:-dark}"
LANGUAGE="${4:-ko}"
command -v ffmpeg >/dev/null || { echo "ffmpeg가 필요합니다 (brew install ffmpeg)"; exit 1; }

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Parley"
WORK="$(mktemp -d)"
mkdir -p "$WORK/home" "$WORK/frames"

PARLEY_HOME="$WORK/home" PARLEY_THEME="$THEME" PARLEY_LANG="$LANGUAGE" PARLEY_WINDOW=1280x800 \
PARLEY_SNAPSHOT="$WORK/frames/f" PARLEY_SNAPSHOT_INTERVAL=1 PARLEY_SNAPSHOT_ALL=1 \
PARLEY_AUTOSTART="$TOPIC" PARLEY_AGENTS="$AGENTS" PARLEY_MAX_ROUNDS=3 PARLEY_ON_ATTENTION=finish \
  "$BIN" >/dev/null 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

echo "토론을 녹화하는 중입니다. 결과물 초안이 나오면 끝납니다."
for _ in {1..300}; do
  sleep 4
  if grep -qs '"awaitingApproval"' "$WORK"/home/*/session.json 2>/dev/null; then break; fi
done
sleep 6
kill $PID 2>/dev/null || true

mkdir -p docs/images
ffmpeg -y -loglevel error -framerate 6 -start_number 0 -i "$WORK/frames/f-%04d.png" \
  -vf "tpad=stop_mode=clone:stop_duration=3,scale=1100:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  "docs/images/demo-$LANGUAGE.gif"
echo "완성: docs/images/demo-$LANGUAGE.gif"
