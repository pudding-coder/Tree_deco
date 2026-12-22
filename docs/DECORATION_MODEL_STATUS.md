# 장식 모델 현황 (Creator Store에서 넣은 것 · Blender로 만든 것)

흰 공(임시 모양)으로 보이던 장식 37개를 Creator Store에서 찾았다(2026-12-17). 넣는 스크립트는 `tools/studio/decoration_models_store.lua`, 방법은 `docs/DECORATION_MODELS.md`의 "Creator Store 모델 한꺼번에 넣기".

- 넣은 것 29개 (그중 비슷한 것으로 넣은 것 7개)
- 없어서 넣지 않은 것 8개: Blender로 직접 만들었다(아래 "Blender로 만든 것")

주소: `https://create.roblox.com/store/asset/<에셋 ID>`

## 빙어 낚시 아이템 (Blender 5개 + 기존 모델 1개)

`tools/blender/make_fishing_items.py`로 만들었다(2026-12-20). 파일은 `assets/models/decorations/<id>.fbx`·`.blend`, 미리보기 `<id>_preview.png`, 다섯 개 한꺼번에 `fishing_items_preview.png`, 색 표 `fishing_items_colors.json`.
색 이름이 `Metal`로 끝나면 금속, `Neon`으로 끝나면 네온 재질로 넣는다(`insert_models.luau`).

| 등급 | id | 이름 | 모양 | 올린 모델 에셋 |
| --- | --- | --- | --- | --- |
| Common | `FishSmelt` | 일반 빙어 | 실제 빙어처럼 가늘고 긴 몸, 올리브색 등·은색 옆·푸른 옆줄 | 128517565432849 |
| Common | `FishOldBoot` | 썩은 장화 | 낡은 갈색 장화, 끈·이끼·물방울 | 89936916025566 |
| Rare | `FishSantaSmelt` | 산타 빙어 | 일반 빙어 + 작은 산타 모자 | 119871904149769 |
| Legendary | `FishGoldenSmelt` | 황금 빙어 | 금속 금색 몸 (게임 안에서 금빛 반짝이) | 125052952762099 |
| Mystic | `FishTralalero` | 트랄랄레로 | 기존 `TralaleroKeyring` 모델을 쓴다(`model = "TralaleroKeyring"`) | 기존 것 |
| Secret | `FishGalaxySmelt` | 은하수 빙어 | 보라·파랑 몸, 네온 별 (게임 안에서 별 파티클) | 76053822566023 |

- 2026-12-20 v280에 올려 게임에 넣었다. 다시 만들면 `upload_models.py`로 올리고 `MODEL_COLORS=assets/models/decorations/fishing_items_colors.json INSERT_MODELS=...`로 넣는다(`docs/WORKFLOW.md`의 "배포" 절).

## 포장마차 요리 (Blender 4개, 텍스처)

장식이 아니라 포장마차에서 요리하면 판매대 위에 나오는 모델이다. `tools/blender/make_smelt_dishes.py`로 만들고 텍스처를 구워 입혔다(2026-12-20).
에셋 ID·다시 넣는 순서는 `docs/MAP.md` 2-2 "포장마차 요리 모델". 게임에서는 `ReplicatedStorage.FoodModels`.

| id | 이름 | 모델 에셋 |
| --- | --- | --- |
| `FriedSmelt` | 빙어튀김 | 101377640549588 |
| `SmeltSkewer` | 빙어꼬치 | 140023801293358 |
| `SmeltStew` | 빙어탕 | 73599749340248 |
| `GoldenFriedSmelt` | 황금 빙어튀김 | 79467628699063 |

## 빙어 체험 존 소품 (Blender 5개 + Creator Store 8개)

장식이 아니라 맵 소품이다. 빙어 상자·얼음 블록·나무 썰매·빙어 건조대·휴식 벤치는 `tools/blender/make_ice_zone_props.py`로 만들었고(2026-12-21), 펭귄·눈사람·텐트·낚싯대 걸이·나무통·장작·모닥불·눈 덮인 소나무는 Creator Store 무료 모델이다.
에셋 ID·자리·다시 넣는 순서는 `docs/MAP.md` 2-2 "빙어 체험 존 소품". 게임에서는 `Workspace.IceFishingZone.Decor`.

## Blender로 만든 것 (8개)

Creator Store에 없던 8개는 시안 그림을 보고 `tools/blender/make_keyring_set.py`로 만들었다. 파일은 `assets/models/decorations/<id>.fbx`·`.blend`, 미리보기는 `<id>_preview.png`, 8개 한꺼번에는 `keyring_set_preview.png`.

| 종류 | 등급 | id | 이름 | 모양 | 올린 모델 에셋 ID |
| --- | --- | --- | --- | --- | --- |
| 오너먼트 | Uncommon | `LuckyFish` | 액막이 명태 | 흰 실로 X자로 감은 마른 명태, 배 아래 빨간 술 | 79105525571636 |
| 오너먼트 | Rare | `TakeLKeycap` | L을 가져가 키캡 | 흰 키캡, 검은 L | 134029634853944 |
| 오너먼트 | Rare | `BreadSeullangi` | 빵 슬랑이 | 윤기 나는 둥근 빵. 꼭대기 진한 갈색에서 아래 크림색으로 부드럽게 퍼지는 그라데이션(그림 `BreadGrad.png`) | 121663954674195 |
| 오너먼트 | Rare | `DubaiCookieKeyring` | 두바이 쫀득쿠키 키링 | 초콜릿 겉면, 한 입 베어 문 자리에 피스타치오 속과 바삭한 면, 위에 피스타치오 조각 | 125399214254392 |
| 오너먼트 | Rare | `HanMochi` | 한정선 찹쌀떡 | 보라 보자기 + 끈 + "한정선" 꼬리표와 블루베리 | 81706586968703 |
| 오너먼트 | Epic | `BukangiKeyring` | 부캉이 키링 | 통통한 파란 상어, 크게 웃으며 벌린 입과 흰 이빨, 분홍 볼, 남색 아가미 선, 세일러 모자 | 100261834383257 |
| 오너먼트 | Epic | `EnterKey` | Enter키 | 넓은 흰 키캡, "Enter ↵" | 76980565167685 |
| 띠 | Mystic | `GoldenKeyboard` | 황금 키보드 줄 | 금색 키캡 Q W E R T Y와 금별을 차례대로 단다 | 95253311091789 |

- 키링 고리(빨간 끈 + 금색 고리)는 뺐다. 다시 달려면 `make_keyring_set.py`의 `KEYRING_RING = True`로 다시 만든다.
- 색은 색마다 MeshPart를 나눠 칠한다(빵 몸통만 그라데이션 그림을 FBX에 넣어 텍스처로 쓰고, 색은 흰색)(파트 이름 끝 = 색 이름, 색 값은 `keyring_set_colors.json`). 색을 바꾸려면 `make_keyring_set.py`의 `COLORS`를 고치고 다시 만들거나, Studio에서 그 MeshPart의 `Color`만 바꾼다.
- 띠 `GoldenKeyboard`는 안에 Model 7개(`1Q` ~ `6Y`, `7Star`)가 있고 속성 `BeadCycle`이 켜져 있다. 띠는 이 7개를 이름 순서대로 번갈아 단다(`TreeService.luau`의 `renderGarland`).
- 2026-12-17 올려서 게임에 넣었다(모델 에셋은 게임 주인 계정 것). 같은 날 빵 그라데이션·부캉이 모양을 고치고 고리를 빼서 다시 올렸다(위 표가 지금 쓰는 에셋 ID).
- 올리고 넣는 순서: `tools/deploy/upload_models.py`로 FBX를 모델 에셋으로 올리고 `.rbxm`을 받는다 → 배포할 때 `INSERT_MODELS`로 `DecorationModels`에 넣는다(`docs/WORKFLOW.md`의 "배포" 절).

## 비슷한 것으로 넣은 것 (7개)

똑같은 모델이 없어 가장 가까운 것을 넣었다. 마음에 안 들면 바꾸거나 빼도 된다.

| 종류 | 등급 | id | 이름 | 넣은 모델 | 에셋 ID |
| --- | --- | --- | --- | --- | --- |
| 오너먼트 | Common | `Noob` | 로블록스 뉴비 스킨 키링 | 뉴비 피규어(키링 고리 없음) | 80194092692694 |
| 토퍼 | Uncommon | `IceBingsu` | 빙수 | Halo-Halo(필리핀 빙수) | 1007404712 |
| 오너먼트 | Uncommon | `NoEntrySign` | 관계자 외 출입금지 표지판 | 빨간 진입금지 도로 표지판(글자 없음) | 1686584845 |
| 띠 | Uncommon | `Tinsel` | 반짝이 띠 | 금색 나선 반짝이 리본을 줄에 반복 | 159714170 |
| 오너먼트 | Epic | `BusinessHoursSign` | 영업 중 표지판 | 네온 OPEN 간판 | 1596037791 |
| 오너먼트 | Legendary | `TralaleroKeyring` | 트랄랄레로 트랄랄라 키링 | 트랄랄레로 피규어(키링 고리 없음) | 111854862176457 |
| 띠 | Legendary | `AuroraRibbon` | 오로라 리본 | 연보라 리본을 줄에 반복 | 4147864335 |

## 그대로 맞는 모델을 넣은 것 (22개)

| 종류 | 등급 | id | 이름 | 스토어 이름 / 만든 사람 | 에셋 ID |
| --- | --- | --- | --- | --- | --- |
| 오너먼트 | Common | `DotPresentBox` | 도트무늬 선물상자 | Gift of the Christmas Birthday / Tyler_inzk (흰 바탕 빨간 무늬) | 11746359784 |
| 오너먼트 | Common | `Snowflake` | 눈꽃 | Snowflake / H_uskys | 3251705941 |
| 오너먼트 | Common | `PresentBox` | 선물상자 | Gift Box / oqywiwhwg (빨간 바탕 눈꽃 무늬) | 15297567420 |
| 오너먼트 | Uncommon | `Gingerbread` | 진저브레드맨 | CHARACTER_Gingerbread Man / TheMr_Eager | 16323546147 |
| 오너먼트 | Uncommon | `Snowman` | 눈사람 | Snowman / Elliott_RBLX | 192140614 |
| 오너먼트 | Uncommon | `Stocking` | 크리스마스 양말 | Christmas Stocking / Astrra | 12614627403 |
| 오너먼트 | Uncommon | `Donut` | 도넛 | Obby Spinning Donut / redDevi1 | 13742217239 |
| 오너먼트 | Uncommon | `ChristmasRingDonut` | 크리스마스 링 도넛 | Day 4: Christmas Donut Hat / Azibuhh | 564892183 |
| 띠 | Uncommon | `DonutGarland` | 도넛 띠 | Sweet Choco Donut / MetaverseEngedi | 107066701950749 |
| 토퍼 | Rare | `SantaHat` | 산타 모자 | Santa Hat / lordlesha | 717529054 |
| 오너먼트 | Rare | `CuteSnowman` | 귀여운 눈사람 | Cute SnowMan / vikitor567 | 5760375852 |
| 띠 | Rare | `KeycapGarland` | 키캡 줄 | Keycap / HonzaSC66 | 136114739124766 |
| 토퍼 | Epic | `Angel` | 천사 | Angel Creature / cube3D | 107723081577505 |
| 띠 | Epic | `CandyCaneChain` | 사탕지팡이 줄 | Candy Cane / Conigin | 4517715767 |
| 띠 | Epic | `NeonLights` | 네온 전구 줄 | Christmas Tree Lights / Darknesschaos | 41756458 |
| 토퍼 | Legendary | `BombardiroTopper` | 봄바르디로 크로코딜로 | Bombardiro crocodilo / NoStart | 111138597903728 |
| 토퍼 | Mystic | `SantaSleigh` | 산타 썰매 | Santa Sleigh! / TheBeterDev | 11590155491 |
| 오너먼트 | Mystic | `CrystalSnowflake` | 크리스탈 눈꽃 | ice topper! / Imbued | 19750555 |
| 오너먼트 | Mystic | `SantaWithSleigh` | 썰매를 탄 산타 | Santa's sleigh with reindeers / saulitoelchido2011 | 11800452962 |
| 오너먼트 | Mystic | `HeartPresentBox` | 하트무늬 선물상자 | Heart Valentine Chocolate Box [Red] / Rhysisadougus3 | 82447893844853 |
| 토퍼 | Secret | `GiantTungSahur` | 거대 퉁퉁퉁 사후르 | Tung Tung Tung Sahur / ArrogantArgon | 138151705692565 |
| 오너먼트 | Secret | `GalaxyOrb` | 은하수 구슬 | Galaxy Orb / cube3D | 125503433480279 |

## 띠(Garland)

띠는 모델 하나를 게임이 줄을 따라 여러 개 매달아 띠 모양을 만든다(`TreeService.luau`의 `GARLAND_BEAD_*`). 그래서 띠에는 줄에 매달 작은 모델 하나를 넣었다: 반짝이 띠는 금색 나선 리본, 도넛 띠는 초코 도넛, 키캡 줄은 파스텔 키캡, 사탕지팡이 줄은 사탕지팡이, 네온 전구 줄은 빨간 전구, 오로라 리본은 연보라 리본.

## 확인할 것

- 방향은 미리보기로 맞췄지만 몇몇 모델은 미리보기에서 메시가 안 보여 섬네일로만 판단했다(CrystalSnowflake, ChristmasRingDonut, Stocking, Snowman, PresentBox, DotPresentBox, HeartPresentBox, Tinsel, NeonLights). Studio에서 트리에 걸어 보고 옆이나 뒤를 보면 `Decorations.luau`의 `turn`으로 고친다.
- `SantaWithSleigh`(썰매를 탄 산타)는 순록이 길게 늘어선 모델이라 가장 긴 변을 2.3스터드에 맞추면 아주 가늘게 보인다. 작으면 `size`를 키운다.
- 선물상자 2종(`PresentBox`, `DotPresentBox`)은 처음 고른 단순한 모델이 크고 투박해서 무늬 있는 모델로 바꾸고 `size = 0.7`로 줄였다(하트무늬 선물상자는 0.8). 2026-12-17 오너먼트 크기를 통일하면서 `size`를 뺐다(모든 오너먼트가 같은 크기 규칙을 따른다). Creator Store 후보 중 `78858973490229`(Valentines Day Gift)는 `Package/TextureConfiguration` 백도어가 들어 있어 쓰지 않았다.
