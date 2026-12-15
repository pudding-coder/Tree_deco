# 크리스마스 마켓 리뉴얼 (맵 아트)

투명벽 바깥을 유럽풍 크리스마스 마을로 두르고, 광장 부스(룰렛·물약·업그레이드)와 포토존을 같은 목조 마켓 스타일로 바꾼다. **게임 코드(`src/`)는 바꾸지 않는다.** 트리 꾸미기·재화·확률·아이템 id·데이터·뽑기/구매 UI는 그대로다.

맵은 플레이스 파일에 있고 Rojo는 Workspace를 건드리지 않는다(`docs/MAP.md`). 그래서 이 작업은 **Studio에서 아래 순서를 한 번 실행해야 맵에 나타난다.** GitHub에 올라간 것은 모델 원본(FBX·BLEND), 만드는 스크립트, 배치 스크립트, 미리보기다.

---

## 1. 무엇이 바뀌나

| 구역 | 내용 |
| --- | --- |
| 외곽 1열 | 투명벽 바로 바깥을 건물로 빙 두른다: 목조 주택 3종, 벽돌 주택 2종, 크리스마스 상점 2종, 좁고 높은 타운하우스 4종, 풍차 2채(포토존에서 150도·235도). 사이사이 소나무·연결 오두막·눈 언덕 |
| 벽 앞 | 벽과 1열 사이 작은 눈 언덕 18개 |
| 외곽 2열 | 1열 뒤로 더 크고 높은 건물 실루엣(배율 1.6~2.0) |
| 외곽 3열 | 소나무 숲 + 큰 눈 언덕, 그 밖은 눈 바닥(지름 약 820). 어느 쪽을 봐도 맵 끝·베이스플레이트가 보이지 않게 |
| 광장 부스 | 룰렛(빨강·크림, 아치형 3릴 기계 + 레버), 물약(초록·크림, 코르크 마개 물약병 선반, 진저브레드), 업그레이드(보라·크림, 별·위 화살표 진열). 셋 다 눈 덮인 박공지붕, 처마 솔잎 가랜드 + 금색 전구, 꼭대기 별, 기둥 위 리스, 간판 글자(`룰렛`·`물약`·`업그레이드`) |
| 포토존 | 리스 아치(금색 전구·리본·별) + 선물 상자 더미 2개 + 눈사람 |
| 불빛 | 기존 가로등·전구 줄 색을 따뜻한 금색(255, 213, 138)으로 통일 |
| 조명 | 보라·분홍 겨울 저녁(Atmosphere + 저녁 시간). 블룸은 약하게 |

그대로 두는 것: `PlotSpots`(트리 자리 12개), `PlotSpotPads`, `StarPole`, `MapWalls`(충돌 그대로), `MapPaths`, 랭킹판, `SpawnLocation`, 지형·바닥, 트리. 맵 크기도 바꾸지 않는다.

팔레트: Red `#B94B49` · Green `#315D48` · Cream `#F5E6CE` · Gold `#EEC477` · Wood `#80543D` · Snow `#E9EFF7` · Purple `#77739D` · Pink `#E5B0AC` · Navy `#343D59` (+ 음영용 보조색, `tools/blender/market_kit_lib.py`의 `PALETTE`)

### 미리보기 (Blender 렌더, Studio 화면 아님)

`assets/models/map/previews/`. 맵 치수는 `docs/MAP.md` 기본값(트리 자리 12개, 매트 지름 50, 벽 = 바깥 자리 + 45)으로 흉내 냈다. 배치는 Studio 스크립트와 **같은 계산**이다(아래 5장 검사에서 204개 자리가 모두 같음을 확인). 실제 플레이스의 부스·포토존 위치, 하늘(Roblox Sky), 재질 느낌은 다르다.

| 그림 | 무엇 |
| --- | --- |
| `01_aerial.png` | 조감도 |
| `02_topdown.png` | 위에서 본 배치 (1열·2열·숲 고리) |
| `03_player_to_stalls.png` | 플레이어 시점: 둘레길에서 부스 쪽 |
| `04_outward_045/135/225/315.png` | 트리 자리 사이에서 바깥 4방향 (360도 맵 끝 확인용) |
| `05_maxzoom_outward.png` | 카메라 최대 줌(128) 근처에서 바깥 방향 |
| `06~08_booth_*.png`, `11_roulette_machine.png` | 룰렛·물약·업그레이드 부스, 룰렛 기계 |
| `09_photozone.png` | 포토존 |
| `10_outer_buildings.png`, `12_kit_buildings.png` | 외곽 건물, 건물 모듈 모음 |

---

## 2. 파일

| 파일 | 무엇 |
| --- | --- |
| `assets/models/map/MarketBuildings.fbx` | 외곽 마을 모듈 17종 (건물 14 + 소나무 2 + 눈 언덕) |
| `assets/models/map/MarketStalls.fbx` | 부스 3종 + 룰렛 기계 + 리스 아치 + 선물 상자 더미 + 눈사람 |
| `assets/models/map/ChristmasMarketKit.blend` | 편집용 원본 (두 FBX 내용 전부) |
| `assets/models/map/ChristmasMarket_palette.png` | 색 그림(FBX 안에도 들어 있다) |
| `assets/models/map/ChristmasMarketKit.json` | 모듈 치수·삼각형 수 (배치 스크립트 표의 원본) |
| `assets/models/map/previews/*.png` | 미리보기 |
| `tools/blender/make_christmas_market.py` | 키트를 만드는 Blender 스크립트 (+ `market_kit_lib.py` 도형·팔레트) |
| `tools/blender/market_layout.py` | 외곽 배치 계산 (Studio 스크립트와 같은 계산, 미리보기용) |
| `tools/blender/render_market_preview.py` | 미리보기 렌더 |
| `tools/studio/christmas_market_layout.lua` | **배치 도구** (Command Bar) |
| `tools/studio/christmas_market_lighting.lua` | **조명 켜기·되돌리기** (Command Bar) |
| `tools/studio/mock/` | Studio 없이 두 스크립트를 가짜 맵에서 돌려 보는 검사 |

모듈마다 메시가 둘이다: `<이름>__Body`(색 그림) + `<이름>__Glow`(창문·전구. 배치 스크립트가 Neon 금색으로 바꾼다). 정면은 기존 맵 에셋과 같은 쪽(Blender -Y)이다.

---

## 3. Studio에 넣는 순서 (한 사람만)

> 원래 게임 플레이스에서 할 때는 **먼저 File → Save to File As로 백업**한다(`docs/ASSET_GUIDE.md` 2장). Publish는 확인이 끝나고 따로 정한다.

1. **Play를 멈춘 상태**에서 `assets/models/map/MarketBuildings.fbx`를 **Import 3D**로 불러온다. 창에서 **Anchored 체크**, 나머지 설정(축·크기)은 기본값 그대로. `MarketStalls.fbx`도 같은 방법으로.
   - 색은 FBX 안 그림으로 들어 있다. `recolor_fbx.lua`는 쓰지 않는다.
   - 불러온 두 모델은 Workspace에 그대로 둔다(다음 단계가 `ServerStorage.ChristmasMarketKit`로 옮긴다).
2. `tools/studio/christmas_market_layout.lua`를 VS Code나 GitHub에서 열어 **통째로 복사** → Command Bar에 붙여 넣고 Enter.
   - Output에 `[마켓] 검사: 트리 자리 12개 …`, `[마켓] 만들었습니다 …`가 나오면 된 것이다.
   - 노란 `[마켓]` 경고가 있으면 읽고 위치를 확인한다(예: 기존 부스가 없어 새 자리에 놓음, 다른 물건과 겹침).
3. `tools/studio/christmas_market_lighting.lua`를 같은 방법으로 실행 → `[조명] 저녁 조명을 켰습니다`.
4. 4장 확인 목록대로 Play로 확인 → 저장(`Cmd + S`).

다시 실행해도 된다: `MapDecor.ChristmasMarketRenewal` 폴더 **하나만** 지우고 새로 만든다(중복 없음). 그 밖의 오브젝트는 지우지 않는다. 숫자(맨 위 설정)를 고쳐 다시 돌리면 된다.

### 스크립트가 하는 일

1. `PlotSpots`·`MapWalls`(없으면 `Walls`)·`StarPole`을 검사한다. `PlotSpots`나 벽이 없으면 아무것도 만들지 않고 멈춘다. `StarPole`이 없으면 트리 자리들의 가운데를 쓴다.
2. 벽 조각들의 가장 바깥 모서리(가운데에서 가장 먼 곳)를 재서 그 바깥부터 건물을 놓는다. 바닥 높이는 벽 바로 안쪽 바닥 16곳을 재서 가운데 값. 포토존 방향은 트리 자리 사이 가장 크게 빈 곳(다른 맵 스크립트와 같은 계산).
3. 외곽 장식은 `CanCollide`·`CanQuery`·`CanTouch`를 끈다. 들어갈 수 없게 막는 것은 지금처럼 **투명벽**이다(벽은 건드리지 않는다). 2·3열과 창문 불빛은 그림자를 끈다.
4. 기존 `StallRoulette`·`StallPotion`·`StallUpgrade`·`PhotoArch`를 찾아, 그 자리·방향에 새 모델을 놓고 기존 것은 **`ServerStorage.ChristmasMarketRenewalBackup`으로 옮긴다**(지우지 않는다). 안에 `ProximityPrompt`·`ClickDetector`·스크립트가 있으면 옮기지 않고 그대로 두고, 그 새 모델은 만들지 않는다(경고가 나온다).
   - 지금 게임 코드에서 룰렛·물약·업그레이드는 **화면 메뉴 버튼**으로 열린다(`src/client/GachaUI.luau`). 맵의 부스 모델에는 코드가 붙어 있지 않다. 그래서 모델을 바꿔도 기능은 그대로다.
   - 기존 부스가 없으면 별 기둥에서 `STALL_RADIUS`(44) 떨어진 곳, 포토존 기준 180도·60도·-60도에 놓는다(바깥을 보게).
5. `MapLamps`와 `LampPost`·`StringLight` 모델 안 Neon 파트·불빛 색을 따뜻한 금색으로 바꾼다. 원래 색은 그 오브젝트의 속성 `CMR_OrigColor`에 적어 둔다.

### 주요 설정 (스크립트 맨 위)

| 값 | 뜻 |
| --- | --- |
| `SEED` | 바꾸면 건물 순서가 달라진다 (미리보기와 같게 하려면 `market_layout.py`도 같게) |
| `ROW1_GAP`, `ROW2_GAP`, `ROW3_GAP` | 벽 → 1열 → 2열 → 숲 거리 |
| `ROW1_SCALE`, `ROW2_SCALE`, `ROW3_SCALE` | 줄마다 크기 배율 범위 |
| `WINDMILL_ANGLES` | 풍차 자리 (포토존에서 시계방향 각도) |
| `USE_ROW2`, `USE_ROW3` | 모바일이 무거우면 `false` |
| `STALL_FACING` | `"keep"` 기존 부스 방향 그대로 · `"outward"` · `"inward"` |
| `TEAM_MACHINE_NAME`, `FIT_TEAM_MACHINE`, `TEAM_MACHINE_TURN` | 팀원 룰렛 기계 (아래) |
| `FLIP_FRONT` | 새 모델이 모두 뒤(창문·문이 바깥)를 보면 `true` |
| `UNIFY_WARM_LIGHTS` | 가로등·전구 줄 색 맞추기 |

### 팀원이 만든 룰렛 기계 연결하기

팀원이 Blender로 만든 붉은 아치형 3릴 기계 원본은 **이 저장소에 없다**(찾은 것은 예전 `StallRoulette.fbx`뿐이고, 이것은 기계가 아니라 가판대 전체다). 그래서 키트에 같은 콘셉트의 `RouletteMachine`(붉은 아치, 크림색 3릴, 오른쪽 레버, 금색 테두리 전구)을 넣어 두었다. 팀원 원본이 있으면:

1. 팀원 FBX를 Import 3D로 불러온다(정면이 Blender 앞 화면(-Y)을 보게 만든 모델이면 그대로, 아니면 아래 `TEAM_MACHINE_TURN`).
2. 불러온 모델 이름을 **`RouletteMachineTeam`**으로 바꾼다(Workspace에 둬도 되고 `ServerStorage.ChristmasMarketKit`에 넣어도 된다).
3. 배치 스크립트를 다시 실행한다. 룰렛 부스 가운데 받침 위에 놓이고 Output에 `팀원 룰렛 기계를 놓았습니다`가 나온다.
   - 높이는 키트 기계(약 9.3)에 맞춰 자동으로 키우거나 줄인다(`FIT_TEAM_MACHINE = false`면 원래 크기).
   - 뒤를 보면 `TEAM_MACHINE_TURN = 180`.
   - 원본을 저장소에도 올리려면 `assets/models/map/RouletteMachineTeam.fbx`로 넣는다.

### 조명 켜기·되돌리기

- 켜기: `christmas_market_lighting.lua`를 그대로 실행(`MODE = "apply"`). 처음 실행할 때 지금 조명(Lighting 속성 + `Atmosphere`·`BloomEffect`·`ColorCorrectionEffect`)을 `ServerStorage.ChristmasMarketLightingBackup`에 적어 둔다. 다시 실행해도 이 백업은 덮어쓰지 않는다.
- 되돌리기: 맨 위를 `MODE = "restore"`로 바꿔 실행 → 원래 값·효과로 돌아가고 백업이 지워진다.
- 하늘 그림(`Sky`)·에셋 ID는 쓰지 않는다. 노을색은 `ClockTime`(17.6)과 `Atmosphere`(분홍 Color, 보라 Decay)로 낸다. 블룸은 `Intensity 0.35`, `Threshold 1.4`로 약하게.

### 되돌리기 (맵)

`christmas_market_layout.lua` 맨 위를 `MODE = "remove"`로 바꿔 실행한다.

- `MapDecor.ChristmasMarketRenewal`을 지운다.
- `ChristmasMarketRenewalBackup`에 옮겨 둔 부스·아치를 원래 부모로 돌려놓는다(자리·방향 그대로).
- `CMR_OrigColor`를 적어 둔 가로등·전구 색을 원래대로 돌린다.
- `ServerStorage.ChristmasMarketKit`(불러온 키트)는 남긴다. 필요 없으면 직접 지운다.

---

## 4. 확인 목록 (Studio에서)

| 확인 | 어떻게 |
| --- | --- |
| 트리 자리 12개 | Test 탭에서 플레이어 2~3명 → 트리가 1, 2, 3번 자리에 차례로 서는지. Output에 `PlotSpots에 자리가 N개뿐입니다` 경고가 없는지 |
| 360도 맵 끝 | 트리 자리 사이에서 카메라를 한 바퀴 돌리고, 최대 줌(스크롤 끝)으로도 한 바퀴. 베이스플레이트 끝·빈 하늘 아래 바닥 끝이 안 보이는지 |
| 들어갈 수 없음 | 벽 쪽으로 달리고 점프 → 벽에서 막히는지 (외곽 건물은 충돌이 없고 벽이 막는다) |
| 룰렛 | 메뉴 `룰렛` 버튼 → 돌리기 → 결과·코인이 전과 같은지 |
| 물약·업그레이드 | 메뉴에서 물약 사기, 업그레이드 → 전과 같은지 |
| 카메라·동선 | 둘레길·세 갈래 길·포토존을 걸어 보고, 부스 앞에서 끼이지 않는지. 카메라가 건물에 막혀 확 당겨지지 않는지 |
| 모바일 | Studio **Test → Device**에서 휴대폰(예: iPhone SE)으로 바꿔 장식·간판 글자·화면 UI가 보이는지, 프레임이 떨어지지 않는지 |
| 재실행 | 배치 스크립트를 한 번 더 실행 → `MapDecor` 안에 `ChristmasMarketRenewal`이 **하나**뿐인지 |
| 방향 | 건물 창문·문이 광장을 보는지, 부스 정면(카운터·간판)이 통로를 보는지. 모두 반대면 `FLIP_FRONT = true` |

스크린샷(조감도·플레이어 시점·부스·외곽 건물)을 찍어 PR에 붙인다.

---

## 5. 검사 결과와 하지 못한 것

### 한 것 (이 저장소 안에서, Studio 없이)

- Blender(bpy 5.3)로 키트를 만들고 FBX를 다시 불러와 검사: 메시 43개(건물 31 + 부스 12), 이름·치수가 `ChristmasMarketKit.json`과 모두 같고, 색 그림이 FBX에 들어 있다.
- `bash tools/studio/mock/run_tests.sh <luau>`: 가짜 맵(트리 자리 12개, 원형 벽 64조각, 기존 부스·아치·가로등, 프롬프트가 붙은 부스 하나)에서
  - 배치 204곳이 `market_layout.py`(미리보기)와 이름·각도·반지름·배율까지 모두 같다. 204곳 모두 정면이 광장을 본다.
  - 두 번 실행해도 `ChristmasMarketRenewal`은 하나, 내용 수도 같다(512).
  - 프롬프트가 붙은 부스는 그대로 둔다. 나머지 부스·아치는 백업으로 옮겼다가 `remove`로 제자리에 돌아온다. 전구 색도 원래대로 돌아온다.
  - 조명: apply 두 번 → 처음 백업 유지, restore → 원래 시간·밝기·블룸이 돌아오고 추가한 효과는 사라진다.
- 성능(기본값, 가짜 맵 기준): 메시 파트 약 285개, 삼각형 약 13만 3천(외곽 11만 8천 + 광장 1만 5천), 새 PointLight 4개(부스 3 + 아치 1), 파티클 0개. 모듈 하나는 최대 약 4,900 삼각형(물약 부스).

### 하지 못한 것 (Studio에서 확인 필요)

- **Roblox Studio에서 실제로 실행하지 못했다.** Import 3D 결과(메시 이름·방향·색 그림), Command Bar 실행, 화면 모습은 확인하지 않았다. 위 검사는 흉내 낸 API로 계산과 폴더 정리만 본 것이다.
- **Blender 앱(GUI)에서 열어 보지 않았다.** `pip install bpy`(Blender 5.3 모듈)로 만들고 렌더했다. `.blend`는 Blender 4.2 이상에서 열린다(예전 버전은 확인하지 않음).
- 정면 방향: 기존 에셋과 같은 규칙(Blender -Y → Roblox +Z)으로 계산했지만 Import 3D에서 직접 보지 못했다. 반대로 보이면 `FLIP_FRONT = true`.
- 카메라: 외곽 장식은 충돌이 꺼져 있어 기본 카메라가 건물에 막혀 당겨지지 않을 것으로 본다(Roblox 카메라는 `CanCollide`가 꺼진 파트를 가림 판정에서 뺀다). Studio에서 확인 필요.
- 실제 플레이스의 벽 반지름·부스 위치·랭킹판 위치를 모른다. 부스가 다른 물건과 겹치면 스크립트가 경고만 한다.
- 모바일 프레임·가독성, 저녁 조명 아래 UI 대비는 기기에서 확인하지 않았다.
- 팀원 룰렛 기계 원본은 저장소에 없어 연결 방법만 넣었다.
- 실제 플레이스에 Publish하지 않았다.

---

## 6. 모델 다시 만들기·고치기 (Blender)

```bash
python3 -m pip install bpy   # 또는 Blender 앱의 -b -P 로 실행
```
```bash
python3 tools/blender/make_christmas_market.py -- assets/models/map
```
```bash
python3 tools/blender/render_market_preview.py -- assets/models/map 40
```

- `make_christmas_market.py`는 FBX·BLEND·팔레트·JSON을 다시 만들고, **`christmas_market_layout.lua` 안 `KIT` 표(`-- KIT_INFO_BEGIN` ~ `END`)도 새 치수로 바꿔 쓴다.** 모델을 고쳤으면 FBX를 Studio에 다시 불러오고(예전 `ChristmasMarketKit` 안 모델은 지운다) 배치 스크립트를 다시 실행한다.
- 새 건물 종류를 넣으려면 `BUILDINGS` 목록에 한 줄 추가하고, 배치에 쓰려면 `market_layout.py`와 `christmas_market_layout.lua`의 `ROW1_POOL`·`ROW2_POOL`에 이름을 같이 넣는다.
- Blender 앱으로 실행할 때: `/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/make_christmas_market.py -- assets/models/map`
