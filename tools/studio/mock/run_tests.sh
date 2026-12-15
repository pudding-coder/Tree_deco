#!/usr/bin/env bash
# christmas_market_layout.lua · christmas_market_lighting.lua를 Studio 없이 가짜 맵에서 돌려 검사한다.
# 필요: luau (https://github.com/luau-lang/luau/releases 의 luau 실행 파일), python3
# 실행: bash tools/studio/mock/run_tests.sh [luau 경로]
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
LUAU="${1:-luau}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

build() { # $1 스크립트, $2 검사 본문, $3 출력
	{ cat "$HERE/roblox_mock.luau"; printf 'SCRIPT = [==['; cat "$1"; printf ']==]\n'; cat "$2"; } > "$3"
}
build "$REPO/tools/studio/christmas_market_layout.lua" "$HERE/layout_test.luau" "$TMP/layout.luau"
build "$REPO/tools/studio/christmas_market_lighting.lua" "$HERE/lighting_test.luau" "$TMP/lighting.luau"

echo "== layout"
"$LUAU" "$TMP/layout.luau" > "$TMP/layout.out"
grep -E "^CHECK|^\[마켓\] 만들었습니다|^WARN" "$TMP/layout.out" | sort -u
echo "== layout vs market_layout.py (Blender 미리보기와 같은 배치인지)"
python3 "$HERE/compare_layout.py" "$TMP/layout.out"
echo "== lighting"
"$LUAU" "$TMP/lighting.luau" | grep "^CHECK"
