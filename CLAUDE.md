# Tree_deco 작업 규칙

로블록스 크리스마스 트리 꾸미기 게임. Rojo로 `src/`를 Studio에 동기화한다.

## 꼭 지킬 것

- **UI에 이모지를 쓰지 않는다.** 화면에 보이는 글자(버튼, 라벨, 공지, 토스트)와 장식·특성 목록 모두 해당. 아이콘이 필요하면 글자로 쓴다(예: `코인 120`, `잠금`, `[서버]`).
- **플레이어에게 보이는 문장은 `~습니다`/`~입니다` 말투로 쓴다.** 부탁은 `~해 주세요`. 버튼처럼 짧은 이름은 명사형(`무료 돌리기`, `잠그기`).
- 장식·특성 `id`는 출시 후 바꾸거나 지우지 않는다. 그만 나오게 하려면 `retired = true`.
- 밸런스 숫자는 `src/shared/Config.luau`에만 둔다. `GAME_RULES.md`는 변수 이름으로 가리킨다.
- 게임 결과(뽑기, 판매, 코인)는 항상 서버에서 정한다.
- **게시(배포)해 달라고 하면 묻지 않고 작업 브랜치를 `main`에 병합한 뒤 `main`에서 게시한다.** 순서는 `docs/WORKFLOW.md`의 "배포" 절.
- **`main`에 병합할 때는 시연용 설정을 끈다.** `Config.luau`의 `DEMO_LUCK_NAMES`, `DEMO_GIVE_ALL_NAMES`, `STUDIO_FORCE_REEL_ENDING`을 `""`로 바꾼 커밋을 넣고 병합한다. 작업 브랜치에서는 켜 둔 채로 둔다.

## 위치

| 무엇 | 파일 |
| --- | --- |
| 게임 규칙 | `GAME_RULES.md` |
| 밸런스 값 | `src/shared/Config.luau` |
| 장식·특성 목록 | `src/shared/Catalog/Decorations.luau`, `Traits.luau` (추가 방법: `docs/ADDING_ITEMS.md`) |
| 트리 효과 상점 목록 | `src/shared/Catalog/TreeEffects.luau` (가격은 `Config.luau`, 기본 효과 모양은 `src/server/TreeFx.luau`) |
| 등급 이름·색 | `src/shared/Rarity.luau` (확률·가치는 `Config.luau`) |
| 로벅스 결제(게임패스·개발자 상품·확률 정보) | `GAME_RULES.md`의 "로벅스 결제" (목록 `src/shared/RobuxProducts.luau`, 가격·id는 `Config.luau`의 `ROBUX_*`, 지급 `src/server/RobuxService.luau`, 화면 `src/client/RobuxShopUI.luau`, Roblox 등록·가격 맞추기 `tools/deploy/robux_products.py`) |
| 특성 글자색 | `src/client/GachaUI.luau`의 `TRAIT_COLORS` |
| 화면 UI 아이콘·색·글자·위치 | `docs/UI.md` (아이콘 id는 `src/client/GachaUI.luau`의 `ICONS`) |
| 배경음악 곡 목록·음량 | `src/shared/Config.luau`의 `MUSIC_PLAYLIST` (재생은 `src/client/Music.luau`) |
| 밸런스 시뮬레이터 | `tools/balance_sim.py` |
| 작업 시작·마무리 순서 | `docs/WORKFLOW.md` |
| 배포(실제 게임에 올리기) | `docs/WORKFLOW.md`의 "배포" 절 (스크립트는 `tools/deploy/`, 사용자가 말할 때만 `main`에서) |
| 에셋·맵 꾸미기 팀 매뉴얼(Studio) | `docs/ASSET_GUIDE.md` (Command Bar 스크립트는 `tools/studio/`) |
| 장식 3D 모델 넣기·바꾸기·방향 맞추기(Studio) | `docs/DECORATION_MODELS.md` (모델은 플레이스 파일의 `ReplicatedStorage.DecorationModels`) |
| 장식 모델 현황(Creator Store에서 넣은 것·Blender로 만든 것) | `docs/DECORATION_MODEL_STATUS.md` |
| 광장 둘레 눈밭 마켓 부스(앞뒤 양면 네 개: 룰렛·트리효과·물약·업그레이드, Blender. 룰렛은 슬롯머신 여섯 대와 앉는 의자, 룰렛을 돌리면 릴도 돎(`src/client/SlotReels.luau`). 버튼은 부스마다 하나만: 룰렛은 앉았을 때, 물약·업그레이드는 가까이, 트리효과는 안에서(`src/client/BoothPrompts.luau`). 둘레 눈밭은 트리효과 부스에 오너먼트 공 아치와 큰 트리만(`tools/deploy/booth_decor.luau`), 지나는 전구 줄은 처마 끝에 묶음) | `docs/MAP.md` 2-6 (모델 `tools/blender/make_market_booths2.py`, 맵에 넣기 `tools/deploy/place_market_booths2.luau`, 배포 `MARKET_BOOTHS2=build/models`) |
| 마켓 부스 둘레 눈밭 장식(Blender, 사탕·오너먼트·장난감·마법·리더보드 시상식)과 업그레이드 부스를 도는 기차 | `docs/MAP.md` 2-6 "부스 둘레 눈밭" (모델 `tools/blender/make_booth_yards.py`·`yard_kit.py`, 맵에 넣기 `tools/deploy/place_booth_yards.luau`, 배포 `BOOTH_YARDS=build/models`, 기차 `src/client/BoothTrain.luau`) |
| 광장 리더보드 부스(Blender, 앞뒤가 똑같은 정면, 판에 전체 서버 트리 가치 1~3위) | `docs/MAP.md` 2-6 "리더보드 부스" (모델 `tools/blender/make_leaderboard_booth.py`, 판 글자 `src/server/LeaderboardBooth.luau`, 배포 `LEADERBOARD_BOOTH=build/models`) |
| 빙어 낚시(얼음 구멍 미니게임·낚시 아이템)·포장마차 요리 버프 | `GAME_RULES.md`의 "빙어 낚시"·"포장마차" (서버 `src/server/FishingService.luau`·`FoodService.luau`, 화면 `src/client/FishingUI.luau`, 확률·가격·요리는 `Config.luau`의 `FISH_ITEMS`·`FOOD_RECIPES`, 요리 이름 `src/shared/Catalog/Foods.luau`). 낚시 3D 모습 `src/client/FishingFx.luau`, 장력 공식 `src/shared/Fishing.luau`, 낚싯대·찌·의자·양동이 모델 `tools/blender/make_fishing_kit.py`(맵에 넣기 `tools/deploy/place_fishing_kit.luau`, 배포 `FISHING_KIT=build/models`) |
| 포장마차 요리 3D 모델(Blender, 텍스처 구움)·먹는 동작 | `docs/MAP.md` 2-2 "포장마차 요리 모델" (모델 `tools/blender/make_smelt_dishes.py`, 게임 `ReplicatedStorage.FoodModels`, 먹는 동작 `src/client/EatAnim.luau`) |
| 눈뭉치 줍기·던지기 | `GAME_RULES.md`의 "눈뭉치" (서버 `src/server/SnowballService.luau`, 화면 `src/client/SnowballUI.luau`, 숫자는 `Config.luau`의 `SNOWBALL_*`) |
| 트리 장난(성냥·중력봉·휴지·양동이)과 거치대 | `GAME_RULES.md`의 "트리 장난" (서버 `src/server/PrankService.luau`, 모습 `src/client/PrankFx.luau`, 버튼 `src/client/PrankUI.luau`, 숫자는 `Config.luau`의 `PRANK_*`, 모델 `tools/blender/make_prank_items.py`, 맵에 넣기·거치대 자리 `tools/deploy/place_pranks.luau`, 배포 `PRANKS=build/models`) |
| 빙어 낚시 얼음 구멍 물 모양(Blender)과 움직임 | `docs/MAP.md` 2-2 (모델 `tools/blender/make_ice_hole.py`, 맵에 넣기 `tools/deploy/place_ice_holes.luau`, 움직임 `src/client/IceWater.luau`) |
| 낚시 아이템 3D 모델(Blender) | `tools/blender/make_fishing_items.py` (`docs/DECORATION_MODEL_STATUS.md`) |
| 빙어 체험 존 포장마차 트럭(Blender, 간판 "포장마차", 안은 분식 트럭처럼, Creator Store 음식 소품 `assets/models/store`, 주인은 Roblox NPC: `FoodService.luau`의 `VENDOR_LOOK`) | `docs/MAP.md` 2-2 "포장마차 트럭" (모델 `tools/blender/make_food_truck.py`, 맵에 넣기 `tools/deploy/place_food_truck.luau`) |
| 빙어 체험 존 소품(빙어 상자·얼음 블록·썰매·건조대·벤치는 Blender, 펭귄·눈사람·텐트·모닥불·소나무 등은 Creator Store) | `docs/MAP.md` 2-2 "빙어 체험 존 소품" (모델 `tools/blender/make_ice_zone_props.py`, 맵에 넣기 `tools/deploy/place_ice_zone_props.luau`, 결과 `IceFishingZone.Decor`) |
| 빙어 체험 존 입구 문(Blender, 입체 글자 "빙어 체험존", 걸어서 지나감) | `docs/MAP.md` 2-2 "입구 문" (모델 `tools/blender/make_ice_gate.py`, 맵에 넣기 `tools/deploy/place_ice_gate.luau`, 결과 `IceFishingZone.Gate`) |
| 빙어 체험 존 통나무 산장(Blender, 안에 들어갈 수 있음) | `docs/MAP.md` 2-2 "통나무 산장" (모델 `tools/blender/make_log_cabin.py`, 맵에 넣기 `tools/deploy/place_log_cabin.luau`) |
| 맵·트리 자리·투명벽 | `docs/MAP.md` (맵은 플레이스 파일에 있고 Rojo는 Workspace를 건드리지 않음) |
| 바닥(눈 바닥·보도블럭·입체 눈) | `tools/studio/ground_paving.lua` (`docs/MAP.md` 2-1-d, 전후 같은 시점 찍기는 `tools/studio/camera_views.lua`) |
| 하늘(낮·노을·저녁·밤)·눈 | 시간은 `Config.luau`의 `SKY_*`·`SNOW_*`, 색은 `src/client/Weather.luau`의 `SKY_LOOKS`, 눈 박자는 `src/server/Weather.luau` (`docs/MAP.md` 2-4) |
