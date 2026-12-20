# 화면 UI 고치기

화면 UI(룰렛, 가방, 상점 등)는 Studio에서 끌어다 놓은 것이 아니라 **코드로 만든다**. 파일은 `src/client/GachaUI.luau` 하나다.
그래서 UI 팩의 Frame을 StarterGui에 넣어도 우리 화면에는 나오지 않는다. 팩에서 쓰는 것은 **이미지 id**뿐이다.

---

## 1. 아이콘 바꾸기 (가장 쉬움)

`GachaUI.luau` 위쪽의 `ICONS` 표만 고치면 된다.

```lua
local ICONS = {
	bag = "rbxassetid://95338657327605", -- 가방 버튼
	upgrade = "rbxassetid://113532507482722", -- 업그레이드 버튼
	tree = "rbxassetid://100186608972356", -- 내 트리 버튼
	roulette = "rbxassetid://104915011936755", -- 룰렛 버튼
	shop = "rbxassetid://132000942692847", -- 상점 버튼
	coins = "rbxassetid://132123388448433", -- 코인 칸
	close = "rbxassetid://93352627659643", -- 창 닫기 X
	leaderboard = "rbxassetid://122400187905753", -- 순위 버튼
	music = "rbxassetid://125047975849256", -- 음악 켜기·끄기 버튼
}
```

- 다른 그림으로: 따옴표 안 숫자만 바꾼다. 팩의 다른 아이콘 id는 표 바로 위 주석에 있다.
- 아이콘 빼기: `""`로 둔다. 닫기 버튼은 다시 `X` 글자로 나온다.
- 크기: `MENU_ICON_SIZE = 36` (메뉴 버튼 아이콘, 픽셀).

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
| `panel` | 창·메뉴 버튼 배경 |
| `panelLight` | 창 안 버튼 배경 |
| `green` | 돌리기·사기 같은 주 버튼 |
| `gold` | 코인 글자, 공지 테두리 |
| `robux` | 로벅스로 사는 버튼 (룰렛 창 아래 줄, 업그레이드 창의 로벅스 물약·게임패스, 가방 확장) |
| `text` / `subText` | 기본 글자 / 흐린 글자 |

`Color3.fromRGB(빨강, 초록, 파랑)` 숫자(0~255)만 바꾼다.

---

## 2-1. 창·버튼 모양 (`THEME`, `MENU_COLORS`)

`GachaUI.luau` 위쪽 `THEME` 표가 모든 창과 버튼에 한꺼번에 적용된다.

| 이름 | 뜻 | 지금 값 |
| --- | --- | --- |
| `font` | 버튼·창 제목 글꼴. `Font.new("rbxasset://fonts/families/글꼴이름.json", Enum.FontWeight.Bold)`. 한글은 Roblox 기본 한글 글꼴로 나오고 굵기만 따라간다 | `FredokaOne`, Bold |
| `outline` | 창·버튼 테두리 색 | 진한 남색 |
| `panelOutline` / `buttonOutline` | 테두리 두께 (0이면 없음) | 3 / 2.5 |
| `panelRadius` | 창 모서리 둥글기 | 18 |
| `shine` | 버튼 아래쪽 어둡기. 1이면 광택 없음, 작을수록 진함 | 0.78 |
| `hoverScale` / `pressScale` | 마우스 올림 / 누름 때 크기 배율. 1이면 움직이지 않음 | 1.05 / 0.93 |

`MENU_COLORS`는 오른쪽 위 메뉴 버튼(룰렛·가방·내 트리·업그레이드·상점·순위·음악, 메뉴 펼치기) 색이다.

### 오른쪽 위 메뉴

코인 칸 아래 `메뉴` 버튼을 누르면 버튼들이 아래로 펼쳐진다. 값은 `GachaUI.luau` 위쪽.

| 이름 | 뜻 |
| --- | --- |
| `MENU_TOP` | 화면 위에서 코인 칸까지 거리(픽셀). Roblox 위쪽 막대를 피한다 |
| `MENU_WIDTH` / `MENU_BUTTON_HEIGHT` / `MENU_GAP` | 버튼 폭 / 높이 / 간격 |
| `MENU_START_OPEN` | `true`면 처음부터 펼쳐 둔다 |

버튼 순서는 `buildMenu`의 `ui.menuButtons` 줄 순서다. 맨 아래 `음악` 버튼은 배경음악을 끄고 켠다(`음악 켜짐`/`음악 꺼짐`, 꺼지면 회색). 곡 목록과 음량은 `Config.luau`의 `MUSIC_PLAYLIST`, `MUSIC_VOLUME`이다. 플레이어 목록(오른쪽 위 Roblox 기본 UI)은 겹쳐서 `Main.client.luau`에서 숨긴다.

## 3. 글자 바꾸기

`GachaUI.luau`에서 바꿀 글자(예: `"무료 돌리기"`)를 검색해 따옴표 안만 고친다.
규칙(`CLAUDE.md`): 이모지 쓰지 않기, 문장은 `~습니다`/`~해 주세요`, 버튼은 명사형(`잠그기`).

트리 위 이름표와 트리 앞 투표 버튼(`투표하기`)은 화면 UI가 아니라 서버가 만든다.
광장 부스 앞 버튼(`룰렛 열기`·`물약 열기`·`업그레이드 열기`)은 `src/client/BoothPrompts.luau`가 부스의 `PromptSpot`에 단다. 누르면 `GachaUI.OpenBoothWindow`로 룰렛 창이나 업그레이드 창을 연다([MAP.md](MAP.md) 2-6).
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

## 5. 로벅스 버튼이 있는 곳

| 창 | 버튼 | 만드는 곳 |
| --- | --- | --- |
| 룰렛 창 | 무료·코인 돌리기 아래 한 줄: `보유 룰렛 N회 돌리기` · `50회` · `300회` · `자동 돌리기` | `buildSlot`의 `RobuxRow` |
| 업그레이드 창 | 물약 아래 두 줄: `물약 (로벅스)` 1개·5개, `게임패스` 행운·속도·자동 돌리기 (창이 넘치면 아래로 굴린다) | `buildUpgradeWindow`의 `multiRow` |
| 가방 창 | 닫기 버튼 왼쪽 `+25칸 · 로벅스 49` | `buildInventory`의 `BagExpand` |

글자와 켜고 끄기는 `refreshRobuxButtons`·`refreshRobuxUpgrades`가 정한다. 상품 id가 0이면 `준비 중`, 이미 가진 게임패스는 `보유 중`, 유료 랜덤 상품을 못 파는 지역이면 룰렛 묶음이 `구매 불가`, 하루 상한에 닿으면 `오늘 상한`.

---

## 확인

1. 고치고 저장 → Rojo가 Studio로 옮긴다.
2. **Play**로 확인. 화면에 빨간 오류가 나면 Output을 보고, 바로 윗줄 쉼표·따옴표 짝을 확인한다.
3. 큰 변경(새 창, 배치 바꾸기, 버튼 모양을 팩 이미지로)은 Claude에게 "상점 창을 이렇게 바꿔 줘"처럼 말한다.
