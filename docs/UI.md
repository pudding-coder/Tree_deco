# 화면 UI 고치기

화면 UI(룰렛, 가방, 상점 등)는 Studio에서 끌어다 놓은 것이 아니라 **코드로 만든다**. 파일은 `src/client/GachaUI.luau` 하나다.
그래서 UI 팩의 Frame을 StarterGui에 넣어도 우리 화면에는 나오지 않는다. 팩에서 쓰는 것은 **이미지 id**뿐이다.

---

## 1. 아이콘 바꾸기 (가장 쉬움)

`GachaUI.luau` 위쪽의 `ICONS` 표만 고치면 된다. 지금 아이콘은 Creator Store의 **Christmas UI Pack - Free UI**(135557987871060, AlgerDev, 상업용 무료)다.

```lua
local ICONS = {
	bag = "rbxassetid://136785519217549", -- 가방 버튼 (SantaInventory)
	upgrade = "rbxassetid://74625341470928", -- 업그레이드 버튼 (ChristmasRebirth)
	tree = "rbxassetid://86028028381924", -- 꾸미기 버튼 (ChristmasTree)
	roulette = "rbxassetid://76366665969113", -- 룰렛 버튼 (ChristmasGift)
	shop = "rbxassetid://83042688022671", -- 상점 버튼 (ChristmasShop)
	coins = "rbxassetid://88596992466779", -- 오른쪽 위 코인 칸 (SnowCoins)
	close = "rbxassetid://112915668676397", -- 창 닫기 X 버튼 (SnowyClose)
	leaderboard = "rbxassetid://119429872398295", -- 순위 버튼 (FestiveTrophy)
	music = "rbxassetid://97340698373521", -- 설정 창 배경음악 줄 (CarolMusic)
	settings = "rbxassetid://138953308128297", -- 코인 칸 오른쪽 설정 버튼 (WinterSettings)
	goTree = "rbxassetid://105422012481831", -- 이동: 내 트리 (GingerbreadHome)
	goPlaza = "rbxassetid://98727369297434", -- 이동: 광장 (Creator Store PinPointer, 빨간 핀)
	goFishing = "rbxassetid://102305201020426", -- 이동: 빙어 체험 (Creator Store 낚싯대 꽂힌 양동이)
}
```

광장·빙어 체험 아이콘은 Creator Store의 공개 이미지(빨간 핀 PinPointer 108900641027782, 낚싯대 꽂힌 양동이 96387211429214)다. 직접 그려 올린 `assets/textures/ui/IconPlaza.png`·`IconFishing.png`·`IconTree.png`(98206181675035 등)는 게임에서 보이지 않아 뺐다.

**팩 이미지 사용 권한**: 이 팩의 이미지는 만든 사람 계정에 비공개로 올라가 있어서, Studio에서 Toolbox로 팩을 **한 번 넣고 Publish**해야 이 게임에서 보인다(넣은 모델은 지워도 된다). 권한이 없어 못 불러오면 `ICONS_FALLBACK`의 예전 아이콘(Basic_UI_Pack)이 대신 나온다.

- 다른 그림으로: 따옴표 안 숫자만 바꾼다. 팩의 다른 아이콘 id는 표 바로 위 주석에 있다.
- 아이콘 빼기: `""`로 둔다. 닫기 버튼은 다시 `X` 글자로 나온다.
- 크기: `MENU_ICON_SIZE = 54` (오른쪽 메뉴 칸 아이콘, 픽셀).
- 메뉴 칸에서 아이콘을 `""`로 빼면 이름만 가운데에 크게 나온다.
- 꾸미기·광장·빙어 체험 아이콘은 UI 팩과 비슷하게 직접 그린 것이다. 원본은 `assets/textures/ui/IconTree.svg`·`IconPlaza.svg`·`IconFishing.svg`(256×256 PNG도 같이 있음). 고쳐서 다시 올리려면 `python3 tools/deploy/upload_textures.py assets/textures/ui build/ui IconPlaza`(올린 id는 `build/ui/textures.json`, 이미 있는 이름은 그 줄을 지우고 돌린다).

### 새 이미지 id 찾기

| 어디서 | 방법 |
| --- | --- |
| UI 팩 안 | Explorer에서 ImageLabel 클릭 → Properties의 **Image** 칸 (`rbxassetid://숫자`) |
| 내 PNG | Studio **Asset Manager → Images → Bulk Import** → 올린 이미지 오른쪽 클릭 → **Copy Asset ID** |
| Toolbox | 이미지(Decal) 넣기 → Properties의 Texture 칸 숫자. Decal id와 Image id가 다를 수 있으니 화면에 안 나오면 Asset Manager로 올린다 |

---

## 2. 색 바꾸기

`GachaUI.luau` 위쪽 `COLORS` 표.

| 이름 | 쓰이는 곳 |
| --- | --- |
| `panel` | 창 배경 (밝은 파랑) |
| `panelLight` | 창 안 버튼 배경 |
| `green` | 돌리기·사기 같은 주 버튼 |
| `gold` | 코인 글자, 공지 테두리 |
| `text` / `subText` | 기본 글자 / 흐린 글자 |

`Color3.fromRGB(빨강, 초록, 파랑)` 숫자(0~255)만 바꾼다.

---

## 2-1. 창·버튼 모양 (`THEME`, `MENU_COLORS`)

`GachaUI.luau` 위쪽 `THEME` 표가 모든 창과 버튼에 한꺼번에 적용된다.

| 이름 | 뜻 | 지금 값 |
| --- | --- | --- |
| `font` | 버튼·창 제목 글꼴. `Font.new("rbxasset://fonts/families/글꼴이름.json", Enum.FontWeight.Bold)`. 한글은 Roblox 기본 한글 글꼴로 나오고 굵기만 따라간다 | `FredokaOne`, Bold |
| `outline` | 창·버튼 테두리 색, 글자 테두리 색 | 진한 남색 (26, 28, 62) |
| `panelOutline` / `buttonOutline` | 테두리 두께 (0이면 없음) | 3 / 3 |
| `panelRadius` | 창 모서리 둥글기 | 18 |
| `shine` | 버튼 아래 절반 어둡기. 위 절반은 밝고 가운데에서 딱 나뉘는 만화풍 알약 버튼. 1이면 한 색, 작을수록 진함 | 0.72 |
| `gloss` | 버튼 왼쪽 위 흰 반짝이 투명도. 1이면 없음 | 0.35 |
| `hoverScale` / `pressScale` | 마우스 올림 / 누름 때 크기 배율. 1이면 움직이지 않음 | 1.05 / 0.93 |

`MENU_COLORS`는 메뉴 `>` 버튼(`menu`), 설정 버튼(`settings`), 설정 창 음악 버튼(`music`/`musicOff`), 순위 창 고른 탭(`leaderboard`) 색이다.

### 오른쪽 메뉴

오른쪽 위에는 코인 칸과 **설정** 버튼(톱니)이 있고, 그 아래 세로 판에 칸이 **3개씩** 나온다. 판 아래 `>` 버튼을 누르면 다음 묶음으로 넘어가고, 마지막 다음은 처음으로 돌아온다. 판 아래쪽 점이 지금 몇 번째 묶음인지 보여 준다.

| 묶음 | 칸 |
| --- | --- |
| 1 | 룰렛 · 가방 · 꾸미기 (창 열기. 꾸미기는 내 트리 창) |
| 2 | 업그레이드 · 상점 · 순위 (창 열기) |
| 3 | 내 트리 · 광장 · 빙어 체험 (그곳으로 이동) |

- 묶음과 칸 순서: `buildMenu`의 `ui.menuPages` 표.
- 칸 모양: `menuTile` (위에 아이콘, 아래 이름). 룰렛 창이 열려 있으면 룰렛 칸 테두리가 금색이 된다.
- 값(`GachaUI.luau` 위쪽):

| 이름 | 뜻 |
| --- | --- |
| `MENU_TOP` | 화면 위에서 코인 칸까지 거리(픽셀). Roblox 위쪽 막대를 피한다 |
| `MENU_WIDTH` | 코인 칸 폭 |
| `MENU_PANEL_WIDTH` / `MENU_TILE_HEIGHT` / `MENU_GAP` | 메뉴 판 폭 / 칸 높이 / 칸 사이 간격 |

**이동 칸**은 서버(`TreeService.luau`의 `onTravel`)가 자리를 정해 옮긴다. 의자에 앉아 있으면 일으킨 뒤 옮기고, 한 번 누르면 2초 동안 다시 이동할 수 없다(`TRAVEL_COOLDOWN`).

| 칸 | 도착하는 곳 |
| --- | --- |
| 내 트리 | 내 트리 앞 (처음 들어왔을 때와 같은 자리) |
| 광장 | `Workspace.TravelSpots.Plaza` 파트 → 없으면 `SpawnLocation` → 없으면 큰 원 가운데(`MapWalls`의 `MainCenter`) |
| 빙어 체험 | `Workspace.TravelSpots.Fishing` 파트 → 없으면 빙어 체험 존 입구 바로 밖(가운데에서 큰 원 쪽으로 `TRAVEL_FISHING_DIST` 스터드), 호수를 바라봄 |

도착 자리를 직접 정하려면 Studio에서 `Workspace`에 `TravelSpots` 폴더를 만들고 `Plaza`, `Fishing` 이름의 Part(Anchored, CanCollide 끔, Transparency 1)를 놓는다. 파트 앞면(Front)이 바라보는 방향이 된다. 바닥 높이는 서버가 재서 맞춘다.

### 설정

코인 칸 오른쪽 톱니 버튼을 누르면 설정 창이 열린다. 지금은 **배경음악** 켜기·끄기 하나다(`켜짐`/`꺼짐`, 꺼지면 회색). 만드는 곳은 `buildSettings`. 곡 목록과 음량은 `Config.luau`의 `MUSIC_PLAYLIST`, `MUSIC_VOLUME`이다. 플레이어 목록(오른쪽 위 Roblox 기본 UI)은 겹쳐서 `Main.client.luau`에서 숨긴다.

## 2-2. 창 테두리 그림 (`FRAMES`)

창은 `panel()`로 만들고, 테두리 그림을 9-slice로 늘여 씌운다. 값은 `GachaUI.luau` 위쪽 `FRAMES`.

| 이름 | 그림 | 쓰는 곳 |
| --- | --- | --- |
| `cane` | 사탕 지팡이 줄무늬 + 네 모서리 호랑가시나무, 가운데는 비어 있어 남색 창 배경이 보임 (Creator Store 15245201558) | 기본값. 룰렛·확률표·가방·업그레이드·상점·순위·내 트리 창, 낚시 창 |
| `ice` | 위에 눈이 쌓이고 아래에 고드름이 달린 얼음판 (Creator Store 77176756472474). 밝아서 글자는 진한 남색 | 코인 칸 |

그림은 아이콘 팩처럼 만화풍으로 고른다(실사 사진풍 테두리는 아이콘과 어울리지 않아 뺐다).

- 창마다 바꾸려면 `panel({ Frame = "ice", ... })`처럼 `Frame`을 준다. `"none"`이면 예전 모양(남색 판 + 테두리선).
- 모든 창 기본값은 `DEFAULT_FRAME`.
- `scale`은 테두리 두께 배율, `out`은 창 바깥으로 내미는 픽셀, `slice`는 원본 그림에서 늘이지 않는 모서리를 뺀 가운데 칸(픽셀).

## 2-3. 룰렛 창 슬롯머신 틀 (`SLOT_FRAME`, `SLOT_WINDOW_W`)

룰렛 창의 릴 3칸(특성·크기·장식)은 금색 슬롯머신 틀(Creator Store 95758913233385, 오른쪽 손잡이)의 창 3개에 맞춰 놓는다. 틀은 손잡이까지 룰렛 창 안에 꼭 맞게 늘어나고, 칸 폭은 틀의 창 폭을 따른다.

| 이름 | 뜻 |
| --- | --- |
| `SLOT_WINDOW_W` | 룰렛 창 폭 (지금 660). 넓히면 틀과 릴 칸이 같이 커진다 |
| `inset` | 칸을 틀의 창보다 안쪽으로 들이는 픽셀 (금색 테두리가 보이게) |
| `windows` / `top` / `bottom` | 원본 그림(549x452)에서 창 3개의 위치. 틀 그림을 바꾸면 같이 고친다 |
| `cropLeft` | 원본 왼쪽 위 검은 줄을 잘라 내는 폭 |

틀 세로 크기는 릴 높이(96)에 맞춰 정해진다. 룰렛 창 높이는 394이고, 오른쪽 위 행운·회전 글자는 손잡이 자리를 비워 둔다. 닫기 버튼(`ui.slotClose`)은 손잡이를 피해 창 오른쪽 위 모서리에 걸쳐 있다.

## 2-4. 가방 창 구역 · 룰렛 손에 들기

- 가방 칸은 **토퍼 · 가랜드 · 오너먼트** 구역으로 나뉜다. 구역마다 색 띠 제목(`토퍼  3종`)이 있고, 구역 안 순서는 전과 같다(등급 높은 것, 가치 높은 것 먼저). 구역 이름·색·순서는 `GachaUI.luau`의 `BAG_SECTIONS`. 장식이 없는 구역은 안 나온다.
- 룰렛 창: 릴이 멈추면 상태 글자 오른쪽에 `손에 들기` 버튼이 나와 방금 뽑은 장식을 바로 든다(들고 있으면 `내려놓기`). 자동 판매된 장식이면 안 나오고, 팔거나 트리에 걸어 가방에서 없어지면 사라진다.

## 2-5. 창 열기 규칙 · 확률표 자리

- 상점에서 산 효과는 스위치로 켜고 끈다(`makeSwitch`·`setSwitch`, 크기는 `SWITCH`). 초록·손잡이 오른쪽이 켜짐, 회색·손잡이 왼쪽이 꺼짐이다.
- 창은 한 번에 하나만 열린다. 룰렛·가방·꾸미기·업그레이드·상점·순위·설정 중 하나를 열면 나머지는 닫힌다(`closeOthers`).
- 룰렛 확률표: 가로 화면은 왼쪽 아래, 세로 화면은 룰렛 창 바로 위에 왼쪽 끝을 맞춰 뜬다(`placeOdds`, 화면 방향이 바뀌면 다시 놓는다).

## 3. 글자 바꾸기

`GachaUI.luau`에서 바꿀 글자(예: `"무료 돌리기"`)를 검색해 따옴표 안만 고친다.
규칙(`CLAUDE.md`): 이모지 쓰지 않기, 문장은 `~습니다`/`~해 주세요`, 버튼은 명사형(`잠그기`).

트리 위 이름표와 트리 앞 투표 버튼(`투표하기`)은 화면 UI가 아니라 서버가 만든다.
광장 부스 버튼(`룰렛 열기`·`물약 열기`·`업그레이드 열기`·`트리 효과 열기`)은 `src/client/BoothPrompts.luau`가 부스의 `PromptSpot`(앞·뒤·안에 여럿)에 단다. 가장 가까운 하나만 보인다. 누르면 `GachaUI.OpenBoothWindow`로 룰렛 창, 업그레이드 창, 상점 창(트리 효과)을 연다([MAP.md](MAP.md) 2-6).
- 이름표 글자, 투표 버튼 이름: `src/server/TreeService.luau`의 `buildPlot`, `updateSign`
- 투표 버튼 아래 작은 글자(`남은 투표권 7`, `오늘 투표했습니다`): `src/client/VotePrompts.luau`
- 투표 알림 글자: `GachaUI.luau`의 `onVoteResult`, `onVoteReceived`, 거절 이유는 `src/server/VoteService.luau`
- 순위 창: 탭 이름은 `GachaUI.luau`의 `LEADERBOARD_TABS`, 1·2·3위 글자색은 `RANK_COLORS`, 안내 글은 `refreshLeaderboard`

---

## 4. 위치·크기

버튼마다 `build○○Button` 함수 안의 두 줄.

```lua
Size = UDim2.fromOffset(200, 56), -- 가로 200, 세로 56 픽셀
Position = UDim2.new(0, 16, 1, -84), -- 왼쪽에서 16, 아래에서 84 픽셀 위
```

화면 크기에 맞춰 전체가 자동으로 줄고 늘어난다(`UIScale`). 폰 화면은 Studio **Test → Device**에서 기기를 골라 확인한다.

---

## 확인

1. 고치고 저장 → Rojo가 Studio로 옮긴다.
2. **Play**로 확인. 화면에 빨간 오류가 나면 Output을 보고, 바로 윗줄 쉼표·따옴표 짝을 확인한다.
3. 큰 변경(새 창, 배치 바꾸기, 버튼 모양을 팩 이미지로)은 Claude에게 "상점 창을 이렇게 바꿔 줘"처럼 말한다.
