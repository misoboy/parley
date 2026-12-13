#!/bin/zsh
# Xcode 없이 Command Line Tools만 있을 때는 테스트 매크로 플러그인 경로를 직접 알려 줘야 한다.
set -euo pipefail
cd "${0:A:h:h}"

PLUGINS="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
if [[ -d "$PLUGINS" ]]; then
  swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@"
else
  swift test "$@"
fi
