# 작업 시작·마무리 순서

매번 작업을 시작할 때와 노트북을 끄기 전에 이 순서대로 한다.

---

## 시작할 때

1. **최신 코드 받기**
   ```bash
   cd ~/Tree_deco && git pull
   ```
2. **Rojo 켜기** — 이 터미널 창은 작업 내내 그대로 둔다.
   ```bash
   rojo serve
   ```
   `Address already in use` 오류가 나면 예전 Rojo를 끄고 다시 켠다.
   ```bash
   pkill rojo
   ```
3. **Studio 연결** — 게임을 열고, Play 중이 **아닐 때** **Plugins → Rojo → Connect**.
   빨간 **Disconnect** 버튼과 `Synced ...`가 보이면 연결된 것이다.
4. 작업 시작.

---

## 끝낼 때 (노트북 끄기 전)

### 1. VS Code 저장

- `Cmd + Option + S` — 열린 파일 전부 저장
- 탭 이름 옆에 `●`가 남아 있지 않은지 확인

### 2. Studio 정리

- Play 중이면 ■ **Stop**
- Studio 안에서 직접 바꾼 것(맵, 3D 모델, 게임 설정)이 있으면 `Cmd + S`로 저장
  - 코드는 GitHub에 있으므로 Studio에서 따로 저장하지 않아도 된다.
- **Publish는 실제 게임에 올릴 때만** 한다.

### 3. 고친 파일 올리기

VS Code에서 파일을 고쳤을 때만 한다.

```bash
cd ~/Tree_deco && git status
```

`nothing to commit`이 나오면 올릴 것이 없다 → 4번으로.
바뀐 파일이 나오면 아래를 한 줄씩 실행한다.

```bash
git add -A
```
```bash
git commit -m "무엇을 바꿨는지 짧게"
```
```bash
git pull
```
```bash
git push
```

> `git pull`에서 `CONFLICT`가 나오면 더 진행하지 말고 그 화면을 Claude에게 보낸다.

### 4. Rojo 끄기

`rojo serve` 창에서 `Ctrl + C`.
끄지 않고 노트북을 닫으면 다음에 `Address already in use` 오류가 날 수 있다.

### 5. Claude에게 알리기 (선택)

올린 것이 있으면 "올렸어"라고 알려준다. Claude가 작업 전에 받아서 충돌을 막는다.

---

## 자주 겪는 문제

| 증상 | 해결 |
| --- | --- |
| Studio에 코드가 안 바뀜 (Output의 `Main:줄번호`가 그대로) | Rojo 창에서 Disconnect → Connect. 그래도 안 되면 `pkill rojo` 후 `rojo serve` |
| Connect 누르면 `Http requests can only be executed by game server` | Play 중이다. ■ Stop 후 Connect |
| `git pull`에서 `CONFLICT` | `git rebase --abort` 후 Claude에게 화면 전달 |
| VS Code 왼쪽에 `src` 폴더가 없음 | 다른 폴더를 연 것. 터미널에서 `open -a "Visual Studio Code" ~/Tree_deco` |
| Output에 `[카탈로그 오류]` | 장식·특성 파일 오타. [ADDING_ITEMS.md](ADDING_ITEMS.md) 8번 참고 |

---

## 팀 작업

### 브랜치 규칙

- `main`은 모두가 보는 기준이다. **`main`에 직접 올리지 않는다.**
- 각자 `main`에서 자기 브랜치를 만들어 작업하고, 끝나면 PR로 `main`에 합친다.
- 브랜치 이름: `이름/작업내용` (예: `minji/new-decorations`). Claude는 `claude/...` 브랜치를 쓴다.
- 남의 브랜치에는 올리지 않는다.

```
main ─────●──────────●──────────●───→
           \        /  \        /
 claude/... ●──●──●     \      /
                         \    /
 이름/작업내용            ●──●
```

### 처음 합류할 때 (팀원)

1. 저장소 주인에게 GitHub 저장소(**Settings → Collaborators**)와 Roblox 게임(Studio의 **Collaborate**) 초대를 받는다.
2. 내려받기
   ```bash
   cd ~ && git clone https://github.com/pudding-coder/Tree_deco.git
   ```
3. Rokit 설치 (한 번만), Rojo 설치
   ```bash
   curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
   ```
   터미널을 다시 열고
   ```bash
   cd ~/Tree_deco && rokit install && rojo plugin install
   ```
4. VS Code에서 `~/Tree_deco` 폴더를 연다. (확장: Luau Language Server)

### 새 작업 시작 (팀원)

```bash
cd ~/Tree_deco && git checkout main && git pull
```
```bash
git checkout -b 이름/작업내용
```

작업한 뒤 처음 올릴 때:

```bash
git add -A && git commit -m "무엇을 바꿨는지" && git push -u origin 이름/작업내용
```

GitHub 저장소 페이지에 뜨는 **Compare & pull request** 버튼으로 PR을 만든다. 저장소 주인이 확인하고 합친다.

### Rojo는 한 플레이스에 한 명만

같은 플레이스에 두 사람이 동시에 Rojo **Connect**하면 서로의 코드로 덮어쓴다.

- **각자 테스트용 플레이스를 따로 쓴다.** Studio에서 새 Baseplate를 만들어 **Publish**(새 게임으로) → 거기에 Rojo 연결.
  저장(DataStore) 테스트도 하려면 그 플레이스의 **Game Settings → Security → Enable Studio Access to API Services**를 켠다.
- 원래 게임 플레이스에는 `main`이 확정된 뒤 **한 사람만** 연결해서 반영하고 Publish한다.

### 같은 파일을 동시에 고치지 않기

장식 목록(`Decorations.luau`), `Config.luau`처럼 여럿이 자주 고치는 파일은 작업 전에 누가 고칠지 말해 두면 충돌이 줄어든다.
충돌이 나면 `git rebase --abort`(또는 `git merge --abort`) 후 Claude에게 화면을 보낸다.

---

## 언제 main에 합치나

Studio에서 동작을 확인한 기능이 하나 끝났을 때, Publish 직전, 며칠 쉬기 전.
Claude에게 "병합해줘"라고 하면 PR을 만들고 합친다.

---

## 배포 (실제 게임에 올리기)

Claude에게 "배포해줘"라고 하면 `main`의 코드를 실제 게임(크리스마스 트리 뽑기)에 올린다. Studio를 열 필요가 없다.
작업 브랜치에 병합 안 된 변경이 있으면 Claude가 먼저 `main`에 병합하고 올린다(따로 묻지 않는다).

| 항목 | 값 |
| --- | --- |
| Universe ID | `10776362805` |
| 시작 Place ID | `87097145384714` |
| 스크립트 | `tools/deploy/deploy.sh`, `tools/deploy/merge.luau` |
| API 키 | Open Cloud 키 `클로드`: `universe-places` write, `legacy-asset` manage, `universe.place` write(서버 인원), `game-pass`·`developer-product` write(로벅스 상품). Claude 클라우드 환경의 네트워크 비밀값(`apis.roblox.com`, `x-api-key`)에 저장 |

**하는 일**

1. `Config.luau`의 시연용 설정 세 개가 `""`인지 확인한다. 아니면 멈춘다.
2. 지금 `main`이고 `origin/main`과 같은지 확인한다.
3. 지금 게임에 올라가 있는 플레이스를 내려받는다(맵, `DecorationModels`, `TreeEffectModels`, `StarterGui` 포함). `build/deploy/live-*.rbxl`로 남겨 둔다.
4. `rojo build`로 코드를 만들고, 내려받은 플레이스에서 Rojo가 관리하는 네 곳(`ReplicatedStorage.Shared`, `ReplicatedStorage.Remotes`, `ServerScriptService.Server`, `StarterPlayerScripts.Client`)만 바꾼다. 나머지는 손대지 않는다.
5. Open Cloud로 Published 버전을 올린다.

```bash
tools/deploy/deploy.sh            # 확인만 (올리지 않음)
tools/deploy/deploy.sh --publish  # 실제로 올림
```

**지킬 것**

- **맵·3D 모델을 Studio에서 고쳤으면 배포 전에 Studio에서 Publish까지 해 둔다.** 배포는 마지막으로 게시된 플레이스를 받아서 쓰므로, Publish하지 않은 맵 수정은 빠진다.
- Studio에서 Publish할 때 Rojo가 옛 코드로 연결돼 있었어도 괜찮다. 다음 배포 때 코드는 `main`으로 바뀐다.
- 되돌릴 때: Creator Dashboard → 플레이스 → 버전 기록에서 이전 버전으로 되돌리거나, `build/deploy/live-*.rbxl`을 다시 올린다.
- **새 장식 모델(Blender) 같이 넣기**: `python3 tools/deploy/upload_models.py assets/models/decorations build/models <id> ...`로 FBX를 올리고 `.rbxm`을 받은 뒤, `INSERT_MODELS="<id>=build/models/<id>.rbxm ..." tools/deploy/deploy.sh --publish`로 배포하면 지금 게임의 `DecorationModels`에 넣어서 올린다. API 키에 **Assets API Read·Write** 권한이 있어야 한다. 한 번 넣어 올린 모델은 다음 배포부터 그대로 남는다.
- **빙어 체험 존 포장마차 트럭 넣기·바꾸기**: `FOOD_TRUCK=build/models/FoodTruck.rbxm tools/deploy/deploy.sh --publish`. 지금 게임 맵의 `MapDecor`에 트럭을 놓는다(있으면 새로). 자세한 것은 [MAP.md](MAP.md) 2-2의 "포장마차 트럭".
- **낚시 아이템 모델 넣기**: 색 표가 다르므로 `MODEL_COLORS=assets/models/decorations/fishing_items_colors.json INSERT_MODELS="FishSmelt=build/models/FishSmelt.rbxm ..."`로 넣는다(`FishTralalero`는 이미 있는 `TralaleroKeyring` 모델을 쓰므로 넣지 않는다).
- **광장 마켓 부스 네 개 넣기·바꾸기**: `MARKET_BOOTHS2=build/models tools/deploy/deploy.sh --publish`. 지금 게임 맵의 `MapDecor.MarketBooths`를 새 부스 네 개로 바꾼다. 자세한 것은 [MAP.md](MAP.md) 2-6.
- **리더보드 부스만 넣기·바꾸기**: `LEADERBOARD_BOOTH=build/models tools/deploy/deploy.sh --publish`. 다른 부스는 건드리지 않는다. 자세한 것은 [MAP.md](MAP.md) 2-6의 "리더보드 부스".
- **부스 둘레 눈밭 장식과 기차 넣기·바꾸기**: `BOOTH_YARDS=build/models tools/deploy/deploy.sh --publish` (`Yard2*.rbxm` 다섯 개). 부스를 다시 놓을 때도 같이 준다. 자세한 것은 [MAP.md](MAP.md) 2-6의 "부스 둘레 눈밭".
- **빙어 체험 존 통나무 산장 넣기·바꾸기**: `LOG_CABIN=build/models/LogCabin.rbxm tools/deploy/deploy.sh --publish`. 지금 게임 맵의 `IceFishingZone`에 산장을 놓고(있으면 새로) 울타리 입구·길을 맞춘다. 자세한 것은 [MAP.md](MAP.md) 2-2의 "통나무 산장".
- **빙어 체험 존 입구 문 넣기·바꾸기**: `ICE_GATE=build/models/IceGate.rbxm tools/deploy/deploy.sh --publish`. 옛 간판 `IceFishingZone.Gate`를 새 문으로 바꾼다. 자세한 것은 [MAP.md](MAP.md) 2-2의 "입구 문".
- **상점 트리 효과 모델 넣기·바꾸기**: `TREE_EFFECTS=assets/models/tree_effects tools/deploy/deploy.sh --publish`. 자세한 것은 [ADDING_ITEMS.md](ADDING_ITEMS.md) 6-1.
- **트리 자리 다시 놓기**: `PLOT_LAYOUT=1 tools/deploy/deploy.sh --publish`. 지금 게임 맵의 `PlotSpots`·`PlotSpotPads`를 길(빙어 체험 존 길·포토존 길)과 겹치지 않게 원 둘레에 다시 놓는다. 자세한 것은 [MAP.md](MAP.md) 1장의 "지금 맵: 16자리".
- 처음 쓰는 컴퓨터에서 직접 돌릴 때는 `rokit install`로 rojo·lune을 받고 `ROBLOX_API_KEY`에 키를 넣는다.
