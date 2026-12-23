#!/usr/bin/env bash
# Tree_deco 배포 스크립트. 사용법은 docs/WORKFLOW.md의 "배포" 절을 본다.
#
#   tools/deploy/deploy.sh            # 확인만: 내려받기 + 빌드 + 합치기까지 하고 올리지 않는다
#   tools/deploy/deploy.sh --publish  # 실제 게임에 Published 버전으로 올린다 (main에서만)
#
# 필요한 것: rojo, lune(0.11 이상), curl, python3
# API 키는 환경변수 ROBLOX_API_KEY로 받는다. Claude 클라우드 세션에서는 프록시가 키를 넣으므로 비워 둬도 된다.
set -euo pipefail

UNIVERSE_ID="${UNIVERSE_ID:-10776362805}"
PLACE_ID="${PLACE_ID:-87097145384714}"
API_KEY="${ROBLOX_API_KEY:-proxy-injected}"

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/build/deploy"
ROJO="${ROJO:-rojo}"
LUNE="${LUNE:-lune}"

PUBLISH=0
[[ "${1:-}" == "--publish" ]] && PUBLISH=1

die() { echo "중단: $*" >&2; exit 1; }

cd "$ROOT"
mkdir -p "$OUT"
STAMP="$(date +%Y%m%d-%H%M%S)"

# 1. 시연용 설정이 꺼져 있는지 (CLAUDE.md 규칙)
for key in DEMO_LUCK_NAMES DEMO_GIVE_ALL_NAMES STUDIO_FORCE_REEL_ENDING; do
  grep -Eq "^Config\.$key = \"\"" src/shared/Config.luau \
    || die "Config.luau의 $key가 \"\"이 아닙니다. 시연용 설정을 끄고 배포해야 합니다."
done
echo "[확인] 시연용 설정 꺼짐"

# 2. 실제 게임에 올릴 때는 main, 커밋 안 된 변경 없음, origin/main과 같음
COMMIT="$(git rev-parse --short HEAD)"
if [[ $PUBLISH == 1 ]]; then
  [[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || die "main 브랜치에서만 배포합니다."
  [[ -z "$(git status --porcelain -- src default.project.json)" ]] || die "src에 커밋 안 된 변경이 있습니다."
  git fetch -q origin main
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || die "origin/main과 다릅니다. pull/push 후 다시 해 주세요."
  echo "[확인] main = origin/main ($COMMIT)"
fi

# 3. 지금 게임 플레이스 내려받기 (맵 포함). 되돌릴 때 쓰도록 남겨 둔다.
LIVE="$OUT/live-$STAMP.rbxl"
LOC="$(curl -sf -H "x-api-key: $API_KEY" \
  "https://apis.roblox.com/asset-delivery-api/v1/assetId/$PLACE_ID" \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["location"])')" \
  || die "플레이스 위치를 받지 못했습니다 (API 키의 legacy-asset 권한 확인)."
curl -sf --compressed -o "$LIVE" "$LOC" || die "플레이스 파일을 받지 못했습니다."
[[ "$(head -c 8 "$LIVE")" == "<roblox!" ]] || die "받은 파일이 플레이스 파일이 아닙니다."
echo "[받음] $LIVE ($(wc -c < "$LIVE") bytes)"

# 4. 코드 빌드 + 합치기
CODE="$OUT/code-$STAMP.rbxl"
MERGED="$OUT/deploy-$STAMP-$COMMIT.rbxl"
"$ROJO" build default.project.json -o "$CODE" >/dev/null
BASE="$LIVE"
# 새 장식 모델 넣기 (선택): INSERT_MODELS="LuckyFish=build/models/LuckyFish.rbxm ..." (tools/deploy/upload_models.py로 받은 것)
if [[ -n "${INSERT_MODELS:-}" ]]; then
  BASE="$OUT/withmodels-$STAMP.rbxl"
  # shellcheck disable=SC2086
  "$LUNE" run tools/deploy/insert_models.luau "$LIVE" "$BASE" "${MODEL_COLORS:-assets/models/decorations/keyring_set_colors.json}" $INSERT_MODELS
fi
# 포장마차 요리 모델 넣기 (선택): FOOD_MODELS="FriedSmelt=build/models/FriedSmelt.rbxm ..." (tools/deploy/insert_food_models.luau)
#   텍스처 이미지 ID는 build/models/textures.json (tools/deploy/upload_textures.py)
if [[ -n "${FOOD_MODELS:-}" ]]; then
  NEXT="$OUT/withfood-$STAMP.rbxl"
  # shellcheck disable=SC2086
  "$LUNE" run tools/deploy/insert_food_models.luau "$BASE" "$NEXT" assets/models/food/FoodDishes_sizes.json "${FOOD_TEXTURES:-build/models/textures.json}" $FOOD_MODELS
  BASE="$NEXT"
fi
# 빙어 체험 존 통나무 산장 넣기 (선택): LOG_CABIN=build/models/LogCabin.rbxm (tools/deploy/place_log_cabin.luau)
if [[ -n "${LOG_CABIN:-}" ]]; then
  NEXT="$OUT/withcabin-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_log_cabin.luau "$BASE" "$NEXT" "$LOG_CABIN" assets/models/map/LogCabin_colors.json
  BASE="$NEXT"
fi
# 광장 마켓 부스 세 개 넣기 (선택): MARKET_BOOTHS=build/models (BoothRoulette·BoothPotion·BoothUpgrade.rbxm이 든 폴더, tools/deploy/place_market_booths.luau)
if [[ -n "${MARKET_BOOTHS:-}" ]]; then
  NEXT="$OUT/withbooths-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_market_booths.luau "$BASE" "$NEXT" "$MARKET_BOOTHS" assets/models/map/MarketBooths_colors.json
  BASE="$NEXT"
fi
# 새 마켓 부스 네 개 넣기 (선택, 옛 MarketBooths를 바꾼다): MARKET_BOOTHS2=build/models
#   (Booth2Roulette·Booth2Potion·Booth2Upgrade·Booth2TreeFx·Booth2Leaderboard.rbxm이 든 폴더, tools/deploy/place_market_booths2.luau)
if [[ -n "${MARKET_BOOTHS2:-}" ]]; then
  NEXT="$OUT/withbooths2-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_market_booths2.luau "$BASE" "$NEXT" "$MARKET_BOOTHS2" assets/models/map/MarketBooths2_colors.json assets/models/store
  BASE="$NEXT"
fi
# 리더보드 부스만 넣기·바꾸기 (선택, 다른 부스는 그대로): LEADERBOARD_BOOTH=build/models (Booth2Leaderboard.rbxm이 든 폴더)
#   다른 부스도 같이 다시 놓으려면 BOOTHS2_ONLY=Booth2Leaderboard,Booth2Upgrade
if [[ -n "${LEADERBOARD_BOOTH:-}" ]]; then
  NEXT="$OUT/withleaderboard-$STAMP.rbxl"
  BOOTHS2_ONLY="${BOOTHS2_ONLY:-Booth2Leaderboard}" "$LUNE" run tools/deploy/place_market_booths2.luau "$BASE" "$NEXT" "$LEADERBOARD_BOOTH" assets/models/map/MarketBooths2_colors.json
  BASE="$NEXT"
fi
# 빙어 체험 존 포장마차 트럭 넣기 (선택): FOOD_TRUCK=build/models/FoodTruck.rbxm (tools/deploy/place_food_truck.luau)
if [[ -n "${FOOD_TRUCK:-}" ]]; then
  NEXT="$OUT/withtruck-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_food_truck.luau "$BASE" "$NEXT" "$FOOD_TRUCK" assets/models/map/FoodTruck_colors.json assets/models/store
  BASE="$NEXT"
fi
# 빙어 체험 존 소품 넣기 (선택): ICE_ZONE_PROPS=build/models (FishCrate·IceBlocks·WoodSled·DryingRack·SnowBench.rbxm이 든 폴더,
#   tools/deploy/place_ice_zone_props.luau. Creator Store 모델은 assets/models/store)
if [[ -n "${ICE_ZONE_PROPS:-}" ]]; then
  NEXT="$OUT/withiceprops-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_ice_zone_props.luau "$BASE" "$NEXT" "$ICE_ZONE_PROPS" assets/models/map/IceZoneProps_colors.json assets/models/store
  BASE="$NEXT"
fi
# 빙어 낚시 얼음 구멍 모양 바꾸기 (선택): ICE_HOLES=build/models/IceHole.rbxm (tools/deploy/place_ice_holes.luau)
if [[ -n "${ICE_HOLES:-}" ]]; then
  NEXT="$OUT/withiceholes-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_ice_holes.luau "$BASE" "$NEXT" "$ICE_HOLES" assets/models/map/IceHole_colors.json
  BASE="$NEXT"
fi
# 빙어 체험 존 입구 문 넣기 (선택): ICE_GATE=build/models/IceGate.rbxm (tools/deploy/place_ice_gate.luau)
if [[ -n "${ICE_GATE:-}" ]]; then
  NEXT="$OUT/withicegate-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_ice_gate.luau "$BASE" "$NEXT" "$ICE_GATE" assets/models/map/IceGate_colors.json
  BASE="$NEXT"
fi
# 트리 자리 다시 놓기 (선택): PLOT_LAYOUT=1 (tools/deploy/layout_plot_spots.luau. 길과 겹치지 않게 원 둘레에 Config의 자리 수만큼)
if [[ -n "${PLOT_LAYOUT:-}" ]]; then
  NEXT="$OUT/withplots-$STAMP.rbxl"
  "$LUNE" run tools/deploy/layout_plot_spots.luau "$BASE" "$NEXT"
  BASE="$NEXT"
fi
# 마켓 부스 둘레 꾸미기와 기차 (선택): BOOTH_YARDS=build/models (tools/deploy/place_booth_yards.luau. 부스를 다시 놓았으면 이것도 꼭 같이 준다)
if [[ -n "${BOOTH_YARDS:-}" ]]; then
  NEXT="$OUT/withyards-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_booth_yards.luau "$BASE" "$NEXT" "$BOOTH_YARDS" assets/models/map
  BASE="$NEXT"
fi
# 트리 장난 아이템과 거치대 (선택): PRANKS=build/models (tools/deploy/place_pranks.luau)
if [[ -n "${PRANKS:-}" ]]; then
  NEXT="$OUT/withpranks-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_pranks.luau "$BASE" "$NEXT" "$PRANKS" assets/models/map/PrankItems.json
  BASE="$NEXT"
fi
# 빙어 낚시 도구 (선택): FISHING_KIT=build/models (tools/deploy/place_fishing_kit.luau)
if [[ -n "${FISHING_KIT:-}" ]]; then
  NEXT="$OUT/withfishingkit-$STAMP.rbxl"
  "$LUNE" run tools/deploy/place_fishing_kit.luau "$BASE" "$NEXT" "$FISHING_KIT" assets/models/map/FishingKit.json
  BASE="$NEXT"
fi
# 상점 트리 효과 모델 넣기 (선택): TREE_EFFECTS=assets/models/tree_effects (tools/deploy/insert_tree_effects.luau)
if [[ -n "${TREE_EFFECTS:-}" ]]; then
  NEXT="$OUT/witheffects-$STAMP.rbxl"
  "$LUNE" run tools/deploy/insert_tree_effects.luau "$BASE" "$NEXT" "$TREE_EFFECTS"
  BASE="$NEXT"
fi
"$LUNE" run tools/deploy/merge.luau "$BASE" "$CODE" "$MERGED"

if [[ $PUBLISH == 0 ]]; then
  echo "[확인만] 올리지 않았습니다. 결과 파일: $MERGED"
  exit 0
fi

# 5. 올리기
RESP="$(curl -s -w '\n%{http_code}' -X POST \
  -H "x-api-key: $API_KEY" -H "Content-Type: application/octet-stream" \
  --data-binary @"$MERGED" \
  "https://apis.roblox.com/universes/v1/$UNIVERSE_ID/places/$PLACE_ID/versions?versionType=Published")"
CODE_HTTP="$(tail -n1 <<<"$RESP")"
BODY="$(sed '$d' <<<"$RESP")"
[[ "$CODE_HTTP" == "200" ]] || die "게시 실패 (HTTP $CODE_HTTP): $BODY"
echo "[게시 완료] $BODY  커밋 $COMMIT"
echo "되돌리려면: 이전 파일 $LIVE 를 같은 방법으로 올리거나 Creator Dashboard의 버전 기록에서 되돌립니다."
