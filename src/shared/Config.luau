-- 밸런스 값은 모두 이 파일 한 곳에만 둔다. 수치를 바꿀 때는 여기만 고친다.
-- GAME_RULES.md는 규칙과 공식만 설명하고 숫자는 이 파일의 변수 이름으로 가리킨다.
-- tools/balance_sim.py도 이 파일을 읽어서 쓴다 (값을 바꾼 뒤 시뮬레이션으로 확인).
--
-- 작성 규칙 (시뮬레이터가 읽을 수 있게):
--   Config.이름 = 값 -- 설명      (한 줄에 하나, 값은 숫자 또는 { 숫자, ... } 표)
--   [미구현] 표시는 아직 게임 코드에서 쓰지 않는 값이다. 바꿔도 게임에는 아직 반영되지 않는다.
--
-- 등급 번호: 1 커먼 · 2 언커먼 · 3 레어 · 4 에픽 · 5 레전더리 · 6 미스틱 · 7 시크릿
local Config = {}

Config.GameName = "Tree_deco"

----------------------------------------------------------------
-- 시작
----------------------------------------------------------------
Config.START_COINS = 1_000 -- 처음 접속할 때 주는 코인 (속도 업그레이드 1단계 + 코인 룰렛 약 6회. 시뮬레이션상 밸런스 영향 거의 없음)
Config.STUDIO_START_COINS = 1000 -- Studio 테스트용 시작 코인
Config.STUDIO_GIVE_TRAIT_SAMPLES = false -- Studio 테스트: 접속하면 특성마다 견본 장식(공·꼬마전구 줄·별)을 가방에 넣는다. 실제 서버에서는 동작하지 않는다
Config.STUDIO_GIVE_MODEL_SAMPLES = true -- Studio 테스트: 접속하면 DecorationModels에 모델이 있는 장식을 하나씩(기본 특성) 가방에 넣는다. 이미 가진 장식은 건너뛴다. 실제 서버에서는 동작하지 않는다
Config.DEMO_LUCK_NAMES = "" -- 시연용: 이 계정 이름 또는 UserId(여러 명이면 쉼표로 구분)는 Studio·실제 서버 모두에서 행운 배수에 DEMO_LUCK_MULT를 곱한다(상한 무시). 코인 룰렛 가격에는 넣지 않는다. 끄려면 ""
Config.DEMO_LUCK_MULT = 10 -- 시연 계정 행운 배수에 곱하는 값
Config.DEMO_GIVE_ALL_NAMES = "" -- 시연용: 이 계정 이름 또는 UserId(여러 명이면 쉼표로 구분)가 접속하면 Studio·실제 서버 모두에서 뽑을 수 있는 모든 장식을 하나씩(기본 특성) 가방에 넣고 가방 칸을 늘린다. 이미 가진 장식은 건너뛴다. 끄려면 ""
Config.STUDIO_GIVE_ALL_TREE_EFFECTS = true -- Studio 테스트: 접속하면 상점의 트리 효과·바닥 아이템을 전부 산 상태로 만든다(켜기는 상점에서). 실제 서버에서는 동작하지 않는다
Config.TEST_GIFT_NAMES = "buuuuuuooog" -- 테스트용: 이 계정 이름 또는 UserId(쉼표로 구분)가 접속하면 Studio·실제 서버 모두에서 TEST_GIFT_DECORATIONS를 하나씩(기본 특성) 가방에 넣고, 상점의 트리 효과·바닥 아이템을 전부 산 상태로 만든다(켜기는 상점에서). 이미 가방이나 트리에 있는 장식은 건너뛴다. 끄려면 ""
Config.TEST_GIFT_DECORATIONS = "LuckyFish,TakeLKeycap,BreadSeullangi,DubaiCookieKeyring,HanMochi,BukangiKeyring,EnterKey,GoldenKeyboard" -- 테스트로 넣어 줄 장식 id (쉼표로 구분)

----------------------------------------------------------------
-- 룰렛
----------------------------------------------------------------
Config.FREE_SPIN_COOLDOWN = 15 -- 무료 룰렛 쿨타임(초)
Config.REEL_STOP_TIME = 5 -- 한 번 돌릴 때 슬롯 3칸(레어도·장식·특성)이 모두 멈추는 기본 시간(초)
Config.REEL_SUSPENSE_MIN_RARITY = 3 -- 긴장 연출: 두 칸이 이 등급(급) 이상이고 남은 한 칸이 그보다 낮으면 마지막 칸을 따로 오래 돌린다 (레어)
Config.REEL_SUSPENSE_TIME = 5 -- 긴장 연출에서 앞 두 칸이 멈춘 뒤 마지막 칸이 더 도는 시간(초). REEL_STOP_TIME과 상관없다
Config.REEL_HOPE_MIN_RARITY = 3 -- 기대 연출: 첫째로 멈춘 칸이 이 등급(급) 이상이면 둘째 칸을 더 오래 돌린다 (레어)
Config.REEL_HOPE_EXTRA = 1.5 -- 기대 연출에서 둘째·마지막 칸이 더 도는 시간(초)
Config.REEL_REVERSE_MIN_N = 5 -- 역류(미스틱이 나올 뻔하다 거꾸로 튕김) 후보: 나온 결과물 전체 확률(특성 확률 × 크기 확률 × 장식 등급 확률(행운 포함))이 1/이 값 이하이고
Config.REEL_REVERSE_MAX_N = 20 -- 1/이 값 이상이면 후보 (약 1/10짜리 결과)
Config.REEL_REVERSE_RATE = 0.1 -- 역류가 나오는 판의 비율 (0.1 = 10번에 1번). 후보 판 중 일부만 역류시켜 맞춘다(행운에 따라 자동 계산). 역류하면 회전 시간이 약 3초 길어진다
Config.STUDIO_FORCE_REEL_ENDING = "" -- Studio 테스트: 룰렛 마지막 칸 연출 고정. "reverse"(역류) "fakeStop"(멈춘 척) "slow"(보통). 비우면 원래대로. 실제 서버에서는 동작하지 않는다
Config.COIN_SPIN_MIN_COST = 60 -- 코인 룰렛 최소 비용 (업그레이드 행운 배수를 곱함. 물약·게임패스는 비용을 올리지 않는다)
Config.COIN_SPIN_INCOME_SEC = 90 -- 코인 룰렛 비용 = 몇 초 치 수입인지

-- 등급별 확률 = 1 / N. 커먼은 나머지 확률이라 N이 없다.
Config.N_UNCOMMON = 5
Config.N_RARE = 25
Config.N_EPIC = 100
Config.N_LEGENDARY = 1_500
Config.N_MYSTIC = 12_000
Config.N_SECRET = 150_000

-- 등급별 기본 가치(코인) = 장식 가치
Config.BASE_VALUE_COMMON = 10
Config.BASE_VALUE_UNCOMMON = 25
Config.BASE_VALUE_RARE = 100
Config.BASE_VALUE_EPIC = 500
Config.BASE_VALUE_LEGENDARY = 8_000
Config.BASE_VALUE_MYSTIC = 100_000
Config.BASE_VALUE_SECRET = 1_500_000

-- 행운
Config.LUCK_MIN_RARITY = 3 -- 행운 배수가 적용되는 최소 등급 (레어)
Config.BOOST_LUCK_CAP = 3 -- 물약·게임패스 등 부스트 행운 합계 상한 (게임패스 ×2 × 물약 ×2 = ×4를 ×3으로 묶음)
Config.LUCK_TOTAL_CAP = 12 -- 최종 행운 배수 상한 (×12일 때 언커먼 이상 합계 약 81%. ×15.7을 넘으면 확률 합이 100%를 넘는다)

-- 크기 (룰렛 두 번째 칸). 특성처럼 장식과 따로 굴린다 (행운 미적용). 띠는 항상 보통
-- id   저장용 이름 (한 번 정하면 바꾸지 않기)
-- n    확률 분모 (20이면 1/20). 보통은 n이 없고 나머지 확률을 가져간다
-- scale 트리에 걸었을 때 크기 배수 (오너먼트 1.6배 넘으면 옆 장식과 겹치기 쉽다)
-- mult 가치 배수 (특성 배수와 곱한다)
-- 특성·크기 배수의 평균(약 1.07 × 1.05 ≈ 1.13)을 특성·크기가 생기기 전 평균(1.12)과 맞춰 둔다. 바꾸면 수입이 달라진다
Config.SIZES = {
	{ id = "Small", name = "작은", n = 20, scale = 0.7, mult = 1.1 },
	{ id = "Normal", name = "보통", scale = 1, mult = 1 },
	{ id = "Big", name = "큰", n = 8, scale = 1.3, mult = 1.2 },
	{ id = "Huge", name = "거대", n = 50, scale = 1.6, mult = 2 },
}

-- 발소리 (src/client/Footsteps.luau)
-- 눈(재질 Snow·Glacier, 또는 속성 Footstep = "Snow"가 붙은 파트) 위를 걸을 때 쓰는 소리. 비워 두면 기본 발소리 그대로
-- Creator Store → 오디오에서 "snow footsteps"처럼 반복 재생되는 걷기 소리를 골라 rbxassetid://숫자 로 적는다
-- 지금 쓰는 소리: Creator Store "Footstep - Snow 2"(zefyras74, 무료. 기본 발소리처럼 계속 반복된다)
Config.SNOW_FOOTSTEP_SOUND_ID = "rbxassetid://135918121539048"
Config.SNOW_FOOTSTEP_VOLUME = 0.6

-- 뽑기 효과음 (src/client/GachaUI.luau). 비워 두면("") 그 소리는 안 난다
Config.GACHA_CLICK_SOUND_ID = "rbxassetid://87437544236708" -- 뽑기 버튼을 누를 때 (딸깍)
Config.GACHA_SPIN_SOUND_ID = "rbxassetid://124593381403831" -- 슬롯이 도는 동안 계속 반복. 마지막 칸이 멈추기 직전에는 이 소리를 천천히 늘려서(PlaybackSpeed를 낮춰서) 감속 느낌을 준다
Config.GACHA_SPIN_SLOWEST_SPEED = 0.35 -- 마지막 칸이 멈추기 바로 직전, GACHA_SPIN_SOUND_ID를 이 배속까지 늦춘다
Config.GACHA_STOP_SOUND_ID = "rbxassetid://72953447589199" -- 칸이 멈출 때 (찰칵). 두 번째로 멈추는 칸은 GACHA_STOP_PITCH_2배로 음을 높여 재생
Config.GACHA_STOP_PITCH_2 = 1.3
Config.GACHA_REVERSE_SOUND_ID = "rbxassetid://86227568494434" -- 슬롯이 역류할 때 (휘리리릭)
-- 등급별 획득 효과음 (Common·Uncommon·Rare·Epic·Legendary·Mystic·Secret 순서. Rarity.luau 참고)
Config.GACHA_RARITY_SOUND_IDS = {
	"rbxassetid://135483737426662", -- Common: 톡
	"rbxassetid://104876050679091", -- Uncommon: 딸랑
	"rbxassetid://72777660773179", -- Rare: 띠링
	"rbxassetid://95448393681386", -- Epic: 마법 반짝임
	"rbxassetid://1846251212", -- Legendary: 웅장한 팡파르
	"rbxassetid://1836921744", -- Mystic: 신비로운 하프
	"rbxassetid://1846248272", -- Secret: 웅장한 종소리
}
Config.GACHA_SECRET_EXTRA_SOUND_ID = "rbxassetid://91181565749490" -- 시크릿일 때 종소리와 같이 터지는 폭죽
Config.GACHA_SFX_VOLUME = 0.6

-- 얼음 미끄러지기 (src/client/IceSlide.luau). 발밑에 얼음 파트(재질 Ice, 또는 속성 Slippery = true)가 있으면 움직이는 속도가 천천히 바뀐다
Config.ICE_SLIDE_GRIP = 2 -- 1초에 원하는 속도를 따라잡는 빠르기. 작을수록 많이 미끄러진다(1이면 많이, 6이면 거의 안 미끄러짐). 0이면 끔
Config.ICE_SPEED_MULT = 1.3 -- 얼음 위에서 걷는 속도 배율 (1이면 땅과 같음)

-- 하늘·눈 (보기만 바뀐다. 게임 결과와 상관없음)
-- 하늘은 낮 → 노을 → 저녁 → 밤 → 저녁 → 노을 → 낮 순서로 계속 왔다갔다한다. 단계별 색은 src/client/Weather.luau의 SKY_LOOKS
-- 눈은 서버가 정한 때(src/server/Weather.luau)에 모든 사람 화면에서 같이 내린다
Config.SKY_CYCLE_ENABLED = true -- false면 하늘을 바꾸지 않고 Studio의 Lighting 설정을 그대로 쓴다
Config.SKY_DAY_SECONDS = 100 -- 낮에 머무는 시간(초)
Config.SKY_SUNSET_SECONDS = 50 -- 노을에 머무는 시간(초). 한 바퀴에 두 번 지난다(저녁으로 갈 때, 낮으로 돌아올 때)
Config.SKY_EVENING_SECONDS = 140 -- 저녁에 머무는 시간(초). 한 바퀴에 두 번 지난다. 저녁이 가장 길게 보이도록 가장 길게 둔다
Config.SKY_NIGHT_SECONDS = 100 -- 밤에 머무는 시간(초)
Config.SKY_CHANGE_SECONDS = 30 -- 한 단계에서 다음 단계로 천천히 넘어가는 시간(초). 한 바퀴 = 낮 + 노을×2 + 저녁×2 + 밤 + 이 값×6 (지금 약 13분)
Config.SNOW_ENABLED = true -- false면 눈이 내리지 않는다
Config.SNOW_CLEAR_SECONDS = { 90, 240 } -- 눈이 그친 뒤 다시 내릴 때까지 걸리는 시간(초) {최소, 최대} 사이에서 무작위
Config.SNOW_FALL_SECONDS = { 60, 150 } -- 눈이 한 번 내리는 시간(초) {최소, 최대} 사이에서 무작위
Config.SNOW_FADE_SECONDS = 10 -- 눈이 서서히 많아지거나 그치는 데 걸리는 시간(초)
Config.SNOW_RATE = 140 -- 눈이 가장 많이 올 때 1초에 나오는 눈송이 수 (내 주변 SNOW_AREA 넓이 안에서)
Config.SNOW_AREA = 160 -- 눈이 내리는 정사각형 한 변(스터드). 내 카메라를 따라다닌다
Config.SNOW_TEXTURE = "rbxassetid://92676423649432" -- 눈송이 그림 (assets/textures/snowflake.png)

-- 배경음악 (src/client/Music.luau)
-- 무작위 곡부터 시작해 아래 순서대로 돌아가며 반복한다. 비워 두면({}) 음악이 나오지 않는다
-- Creator Store → 오디오에서 고른 곡을 rbxassetid://숫자 로 적는다 (APMOfficial·DistrokidOfficial 곡은 게임에 써도 된다)
Config.MUSIC_PLAYLIST = {
	"rbxassetid://121227716866760", -- Jingle Bells (Music Box), 3분 51초
	"rbxassetid://117654061589364", -- We Wish You A Merry Christmas Music Box, 1분 42초
	"rbxassetid://1838435608", -- Silent Night Music Box, 1분 14초
	"rbxassetid://92380458685408", -- Deck The Halls Music Box Lullaby, 1분 33초
	"rbxassetid://108527968439772", -- 12 Days Of Christmas Music Box Lullaby, 1분 13초
}
Config.MUSIC_VOLUME = 0.3 -- 0~1. 오르골 소리는 날카로워서 낮게 둔다

-- 연출·공지
Config.EFFECT_MIN_RARITY = 3 -- 이 등급 이상: 본인 화면 연출 (레어)
Config.SERVER_ANNOUNCE_MIN_RARITY = 4 -- 이 등급 이상: 서버 전체 공지 (에픽)
Config.GLOBAL_ANNOUNCE_MIN_RARITY = 6 -- 이 등급 이상: 모든 서버 공지 (미스틱)

----------------------------------------------------------------
-- 가방
----------------------------------------------------------------
Config.BAG_BASE_SLOTS = 50 -- 기본 가방 칸 수 (종류·특성 확정 후 재검토)
Config.BAG_MAX_SLOTS = 500 -- 확장 포함 최대 칸 수 (저장 데이터 크기 제한, 미검증)
Config.BAG_EXPAND_SLOTS = 25 -- 확장 1회당 늘어나는 칸 수
Config.BAG_EXPAND_COST_BASE = 5_000 -- [미구현] 첫 코인 확장 비용 (미검증)
Config.BAG_EXPAND_COST_GROWTH = 3 -- [미구현] 확장할 때마다 비용에 곱하는 배수 (미검증)
Config.SELL_RATE = 0.25 -- 판매 가격 = 장식 가치 × SELL_RATE (소수점 버림, 최소 1)
Config.AUTO_SELL_MAX_OPTION = 5 -- 자동 판매를 켤 수 있는 최고 등급 (레전더리). 이보다 높은 등급은 항상 잠겨 있다
Config.DEFAULT_LOCK_MIN_RARITY = 5 -- 처음부터 잠겨 있는 최소 등급 (레전더리 이상)
Config.SELL_CONFIRM_MIN_RARITY = 4 -- 모두 판매에 이 등급 이상이 섞이면 한 번 더 눌러야 판다 (에픽)
Config.AUTO_SELL_ONLY_BASE_TRAIT = true -- true면 특성이 붙거나 크기가 보통이 아닌 장식은 자동 판매하지 않는다

----------------------------------------------------------------
-- 트리·서버
----------------------------------------------------------------
Config.SERVER_MAX_PLAYERS = 16 -- 서버당 최대 인원(= 플롯 자리 수). 실제 인원 제한은 Roblox 게임 설정에서도 같이 바꿔야 한다
Config.PLOT_KEEP_SECONDS = 300 -- 나간 사람의 트리를 남겨 두는 시간(초). 그 안에 같은 서버로 돌아오면 같은 자리를 받는다
Config.MAX_TOPPER = 1 -- 토퍼 최대 개수
Config.MAX_ORNAMENT = 10 -- 오너먼트 최대 개수
Config.MAX_GARLAND = 3 -- 띠 최대 개수 (가정)

----------------------------------------------------------------
-- 트리 효과 상점 (꾸미기 전용. 수입·트리 가치에 영향 없음)
-- 목록은 src/shared/Catalog/TreeEffects.luau. 가격은 여기에 id로 적는다
----------------------------------------------------------------
Config.MAX_FLOOR_ITEMS = 4 -- 바닥 아이템을 동시에 켤 수 있는 개수 (트리 효과는 항상 1개)
Config.TREE_EFFECT_COST = { -- 코인 가격. 없는 id는 코인으로 살 수 없다
	Grass = 5_000,
	FallenLeaves = 8_000,
	StrawberryRug = 20_000,
	Confetti = 30_000,
	Fire = 80_000,
	MagicCircle = 150_000,
	Lightning = 300_000,
	-- 아래는 시뮬레이터의 무과금 시간당 수입(1시간째 약 1.3만, 5시간째 15만, 10시간째 90만, 20시간째 340만)에 맞췄다
	TeddyBear = 10_000,
	GiftPile = 15_000,
	Snowman = 25_000,
	CherryBlossom = 40_000,
	Butterflies = 60_000,
	WalkingCats = 100_000,
	MoneyRain = 120_000,
	Aurora = 200_000,
	UFO = 500_000,
}
Config.TREE_EFFECT_ROBUX_PRICE = { -- 로벅스 가격 (코인으로도 살 수 있다). 새로 넣으면 아래 ROBUX_PRICES에도 Effect<id>로 넣는다
	MagicCircle = 99,
	Lightning = 149,
}

----------------------------------------------------------------
-- 수익·투표
----------------------------------------------------------------
Config.INCOME_RATE = 0.001 -- 트리 가치 대비 초당 수입 비율 (장식 1개가 약 17분에 본전)
Config.POP_MULT_BASE = 1.0 -- 투표 0표일 때 인기 배수
Config.POP_PER_VOTE = 0.01 -- 1표당 인기 배수 증가량
Config.POP_MULT_MAX = 3.0 -- 인기 배수 상한 (0.01씩이면 200표에서 도달)
Config.DISPLAY_BONUS_PER_MIN = 0.01 -- 연속 전시 1분당 보너스 증가량
Config.DISPLAY_BONUS_MAX = 1.3 -- 전시 시간 보너스 상한 (0.01씩이면 30분에서 도달)
Config.VOTES_PER_DAY = 10 -- 1인당 하루 투표권 수
Config.VOTES_PER_TREE_PER_DAY = 1 -- 같은 트리에 하루에 줄 수 있는 표 수
Config.VOTE_RESET_HOUR_UTC = 0 -- 투표권 초기화 시각 (UTC 시. 0이면 한국 09:00, 미국 서부 16:00)
Config.VOTE_REWARD_MIN = 50 -- 투표 1회당 최소 보상 코인 (미검증)
Config.VOTE_REWARD_INCOME_SEC = 30 -- 투표 보상 = 투표한 사람의 몇 초 치 수입인지 (미검증)
Config.VOTE_PROMPT_DISTANCE = 20 -- 남의 트리에서 이 거리(스터드) 안에 들어가면 투표 버튼이 뜬다. 트리 밑동 기준

----------------------------------------------------------------
-- 업그레이드
-- 단계 수는 COST 표의 길이다. MULT 표는 0단계(업그레이드 전)부터라 COST보다 1개 많다.
----------------------------------------------------------------
Config.LUCK_COST = { 1_500, 6_000, 20_000, 60_000, 160_000, 400_000, 900_000, 2_000_000, 4_500_000, 10_000_000 } -- 행운 단계별 비용
Config.LUCK_MULT = { [0] = 1.0, 1.2, 1.4, 1.6, 1.9, 2.2, 2.6, 3.0, 3.5, 4.2, 5.0 } -- 행운 단계별 배수
Config.SPEED_COST = { 600, 3_000, 12_000, 40_000, 120_000 } -- 속도 단계별 비용
Config.SPEED_TIME_MULT = { [0] = 1.0, 0.9, 0.8, 0.7, 0.6, 0.5 } -- 속도 단계별 회전·멈춤 시간 배수
Config.SPEED_COOLDOWN_MULT = { [0] = 1.0, 0.9, 0.8, 0.7, 0.6, 0.5 } -- 속도 단계별 무료 쿨타임 배수

-- 물약 (코인으로 사든 로벅스로 사든 효과는 같다)
Config.POTION_MIN_COST = 2_000 -- 코인 물약 최소 가격 (미검증)
Config.POTION_COST_INCOME_SEC = 300 -- 코인 물약 가격 = 몇 초 치 수입인지 (미검증)
Config.POTION_DURATION = 600 -- 물약 지속 시간(초). 이미 켜져 있을 때 사면 남은 시간에 더한다
Config.POTION_LUCK_MULT = 2 -- 물약 행운 배수 (BOOST_LUCK_CAP 적용)
Config.POTION_SPEED_MULT = 0.75 -- 물약 속도 배수 (시간에 곱함)

----------------------------------------------------------------
-- 빙어 낚시 (GAME_RULES.md '빙어 낚시'). 낚시 아이템 이름·모양은 Catalog/Decorations.luau의 source = "Fishing" 줄
-- 낚시 아이템은 룰렛에서 나오지 않는다. 트리 가치 = 판매 가격 ÷ SELL_RATE (판매 가격이 그대로 나오게)
----------------------------------------------------------------
Config.FISH_ITEMS = { -- [장식 id] = { chance = 확률(%), sell = 판매 가격(코인) }. chance 합이 100이어야 한다
	FishSmelt = { chance = 65, sell = 10 }, -- 일반 빙어 (커먼)
	FishOldBoot = { chance = 20, sell = 5 }, -- 썩은 장화 (커먼)
	FishSantaSmelt = { chance = 10, sell = 50 }, -- 산타 빙어 (레어)
	FishGoldenSmelt = { chance = 4, sell = 250 }, -- 황금 빙어 (레전더리)
	FishTralalero = { chance = 0.9, sell = 1_000 }, -- 트랄랄레로 (미스틱)
	FishGalaxySmelt = { chance = 0.1, sell = 5_000 }, -- 은하수 빙어 (시크릿)
}
Config.FISHING_BITE_MIN = 3 -- 찌를 내린 뒤 입질까지 최소 시간(초)
Config.FISHING_BITE_MAX = 7 -- 입질까지 최대 시간(초)
Config.FISHING_BITE_WINDOW = 2 -- 입질 뒤 이 시간(초) 안에 낚시 버튼을 누르지 않으면 물고기가 도망간다
Config.FISHING_LAG_ALLOWANCE = 0.4 -- 누른 시각이 서버에 닿기까지 봐주는 시간(초)
-- 힘겨루기: 장력은 0~1. 누르면 오르고 놓으면 내려가며, 빙어가 당기는 힘이 더해진다 (src/shared/Fishing.luau)
Config.FISHING_TENSION_RISE = 0.55 -- 누르고 있을 때 장력이 오르는 빠르기(/초)
Config.FISHING_TENSION_FALL = 0.5 -- 놓았을 때 장력이 내려가는 빠르기(/초)
Config.FISHING_FISH_PULL = 0.24 -- 빙어가 당기는 힘의 세기
Config.FISHING_GREEN_LOW = 0.34 -- 안정(초록) 구간 아래 끝
Config.FISHING_GREEN_HIGH = 0.72 -- 안정(초록) 구간 위 끝
Config.FISHING_GOOD_TIME = 3 -- 초록 구간에 모두 합쳐 이만큼(초) 있으면 낚는다
Config.FISHING_SLIP_TIME = 2 -- 초록 구간 밖에 이어서 이만큼(초) 있으면 놓친다
Config.FISHING_REEL_LIMIT = 20 -- 힘겨루기가 이보다 길어지면 놓친다(초)
Config.FISHING_SUCCESS_TIME = 1.5 -- 낚은 뒤 다음 찌를 던지기까지(초)
Config.FISHING_FAIL_TIME = 1.2 -- 놓친 뒤 다음 찌를 던지기까지(초)
Config.FISHING_START_DISTANCE = 12 -- 얼음 구멍에서 이 거리(스터드) 안이어야 낚시를 시작할 수 있다
Config.FISHING_LEAVE_DISTANCE = 6 -- 낚시를 시작한 자리에서 이만큼 움직이면 낚시가 취소된다
Config.FISHING_REQUEST_GAP = 0.25 -- 낚시 요청 사이 최소 간격(초). 이보다 빠른 요청은 무시한다

----------------------------------------------------------------
-- 빙어튀김 포장마차 요리 (GAME_RULES.md '포장마차'). 요리 이름은 Catalog/Foods.luau
-- buff: "luck"(룰렛 행운에 곱함, BOOST_LUCK_CAP 적용) · "speed"(회전·쿨타임 시간에 곱함) · "income"(트리 수입에 곱함)
-- 같은 종류 버프는 하나만 켜진다. 더 약한 요리는 만들 수 없고, 같거나 더 강하면 새로 바꾼다(시간은 더하지 않음)
----------------------------------------------------------------
-- 세기는 로벅스 상품보다 훨씬 약하게: 물약(ROBUX_PRICES.Potion1, 10분)·게임패스는 행운 +100%(POTION_LUCK_MULT·GAMEPASS_LUCK_MULT),
-- 속도 물약은 약 +33%(POTION_SPEED_MULT). 낚시는 공짜이고 황금 빙어도 자주 잡히므로 요리는 그 1/12 안팎만 준다
Config.FOOD_RECIPES = { -- [요리 id] = { needs = { [재료 장식 id] = 개수 }, buff, mult, duration(초) }
	FriedSmelt = { needs = { FishSmelt = 5 }, buff = "luck", mult = 1.03, duration = 300 }, -- 빙어튀김: 행운 +3% 5분
	SmeltSkewer = { needs = { FishSmelt = 3 }, buff = "speed", mult = 1 / 1.03, duration = 300 }, -- 빙어꼬치: 속도 +3% 5분
	SmeltStew = { needs = { FishSmelt = 8 }, buff = "income", mult = 1.05, duration = 600 }, -- 빙어탕: 트리 수익 +5% 10분
	GoldenFriedSmelt = { needs = { FishGoldenSmelt = 1 }, buff = "luck", mult = 1.08, duration = 300 }, -- 황금 빙어튀김: 행운 +8% 5분
}
Config.FOOD_COOK_DISTANCE = 20 -- 포장마차 주인에게서 이 거리(스터드) 안이어야 요리할 수 있다
Config.FOOD_COOK_TIME = 1.4 -- 요리하는 연출 시간(초). 이 시간 뒤에 판매대 위에 음식이 나온다 (버프는 요리를 누를 때 바로 켜진다)
Config.FOOD_EAT_BITES = 3 -- 요리 모델(ReplicatedStorage.FoodModels)이 없을 때 단순한 접시의 입 수. 요리 모델은 안의 Bite1~3 조각 수만큼 먹는다
Config.FOOD_EAT_BITE_TIME = 2.0 -- 음식을 한 번 누르면 한 조각을 젓가락으로 집어 두 번 베어 먹는 시간(초). 먹는 애니메이션이 2초라 바꾸면 그만큼 빠르기가 바뀐다
Config.FOOD_EAT_REACH = 8 -- 접시에서 이 거리(스터드) 안에 있어야 음식을 눌러 먹을 수 있다
Config.FOOD_PLATE_LINGER = 2 -- 다 먹은 빈 접시가 남아 있는 시간(초)
Config.FOOD_PLATE_WAIT = 90 -- 음식을 누르지 않고 이만큼(초) 지나면 먹다 만 접시를 치운다 (마지막으로 먹은 때부터)

----------------------------------------------------------------
-- 눈뭉치 (GAME_RULES.md '눈뭉치'). 재미용이라 코인·장식에는 영향이 없다
----------------------------------------------------------------
Config.SNOWBALL_GROUND_COUNT = 40 -- 광장 바닥에 떨어져 있는 눈뭉치 수
Config.SNOWBALL_PATH_MAX = 4 -- 그중 길(광장 보도) 위에 놓이는 최대 수. 나머지는 눈 위
Config.SNOWBALL_RESPAWN_SECONDS = 2 -- 모자라면 이 시간(초)마다 하나씩 새로 떨어진다
Config.SNOWBALL_AREA_RADIUS = 110 -- 광장 가운데에서 이 거리(스터드) 안에 떨어진다 (트리 자리 앞까지)
Config.SNOWBALL_SPACING = 6 -- 눈뭉치끼리 최소 간격(스터드)
Config.SNOWBALL_PICKUP_DISTANCE = 3.5 -- 이만큼 가까이 가면 저절로 줍는다
Config.SNOWBALL_CARRY_MAX = 5 -- 한 번에 들 수 있는 수
Config.SNOWBALL_THROW_COOLDOWN = 0.5 -- 던지고 다시 던질 수 있을 때까지(초)
Config.SNOWBALL_SPEED = 80 -- 날아가는 빠르기(스터드/초)
Config.SNOWBALL_GRAVITY = 60 -- 아래로 휘는 정도
Config.SNOWBALL_RANGE = 90 -- 겨냥할 수 있는 최대 거리(스터드)
Config.SNOWBALL_HIT_RADIUS = 2.8 -- 몸통 가운데에서 이 거리 안을 지나가면 맞은 것으로 친다

----------------------------------------------------------------
-- 트리 장난 (GAME_RULES.md '트리 장난'). 재미용이라 코인·장식·트리 가치·투표에는 영향이 없고 저장하지 않는다
----------------------------------------------------------------
Config.PRANK_COOLDOWN = 150 -- 장난을 한 번 한 뒤 다시 할 수 있을 때까지(초). 불 끄기는 기다리지 않는다
Config.PRANK_PROTECT_SECONDS = 120 -- 장난이 끝난 트리를 이 시간(초) 동안 지킨다
Config.PRANK_FIRE_SECONDS = 90 -- 불이 저절로 꺼질 때까지(초)
Config.PRANK_GRAVITY_SECONDS = 60 -- 뒤집힌 트리가 돌아올 때까지(초)
Config.PRANK_TISSUE_SECONDS = 60 -- 휴지가 저절로 없어질 때까지(초)
Config.PRANK_USE_DISTANCE = 12 -- 트리 밑동 가운데에서 이 거리(스터드) 안에서 쓸 수 있다
Config.PRANK_STAND_DISTANCE = 6 -- 거치대에서 아이템을 집을 수 있는 거리
Config.PRANK_FILL_DISTANCE = 8 -- 얼음 구멍에서 물을 담을 수 있는 거리
Config.PRANK_SPLASH_DISTANCE = 8 -- 다른 사람에게 물을 뿌릴 수 있는 거리
Config.PRANK_DISTANCE_SLACK = 4 -- 서버가 거리를 검사할 때 더 봐주는 거리 (움직이는 중의 차이)
Config.PRANK_FIRE_GROW_SECONDS = 8 -- 작은 불꽃이 다 커질 때까지(초)
Config.PRANK_CHAR_START = 9 -- 불이 붙고 이만큼 뒤부터 트리가 그을린다(초)
Config.PRANK_CHAR_SECONDS = 14 -- 완전히 그을릴 때까지 걸리는 시간(초)

----------------------------------------------------------------
-- 로벅스 (상품 이름·설명은 src/shared/RobuxProducts.luau)
-- 실제 결제 가격은 Roblox 대시보드 값이다. 아래 가격을 바꾸면 tools/deploy/robux_products.py를 돌려 대시보드에도 넣는다.
-- 화면에는 Roblox에서 그 사람에게 적용되는 가격을 불러와 보여 준다. 대시보드에서 Managed pricing(자동 가격 최적화·지역별 가격)을 켜면 사람마다 다를 수 있다.
-- 원화는 400 R$ ≈ $4.99, $1 ≈ ₩1,350 기준 (1 R$ ≈ ₩17)
----------------------------------------------------------------
Config.ROBUX_SPIN_DAILY_LIMIT = 300 -- 로벅스 룰렛 하루 구매 상한(회). 상한까지 사면 첫 시크릿까지 약 7일
Config.GAMEPASS_LUCK_MULT = 2 -- 행운 게임패스 행운 배수 (BOOST_LUCK_CAP 적용)
Config.GAMEPASS_SPEED_MULT = 0.7 -- 속도 게임패스 속도 배수 (물약과 같이 쓰면 ×0.525)

Config.ROBUX_PRICES = { -- [상품 key] = 기준 가격(R$)
	PassLuck = 149, -- 행운 게임패스 (약 ₩2,510)
	PassSpeed = 49, -- 속도 게임패스 (약 ₩830)
	PassAuto = 99, -- 자동 돌리기 게임패스 (약 ₩1,670)
	Spin50 = 49, -- 룰렛 50회 (약 ₩830)
	Spin300 = 249, -- 룰렛 300회, 50회 6번보다 약 15% 저렴 (약 ₩4,190)
	Potion1 = 39, -- 물약 1개 (약 ₩660)
	Potion5 = 149, -- 물약 5개, 1개씩보다 약 25% 저렴 (약 ₩2,510)
	BagExpand = 49, -- 가방 확장 1회 (약 ₩830)
	EffectMagicCircle = Config.TREE_EFFECT_ROBUX_PRICE.MagicCircle,
	EffectLightning = Config.TREE_EFFECT_ROBUX_PRICE.Lightning,
}
-- [상품 key] = 대시보드 id. 0이거나 없으면 화면에 '준비 중'으로 보인다 (tools/deploy/robux_products.py가 채운다)
Config.ROBUX_IDS = {
	PassLuck = 2132287239,
	PassAuto = 2129597020,
	PassSpeed = 2130505692,
	Spin50 = 3750475898,
	Spin300 = 3750475922,
	Potion1 = 3750475940,
	Potion5 = 3750475959,
	BagExpand = 3750475973,
	EffectMagicCircle = 3750475989,
	EffectLightning = 3750476004,
}

----------------------------------------------------------------
-- 값 확인 (표 길이가 안 맞으면 게임 시작 때 바로 알려준다)
----------------------------------------------------------------
assert(#Config.LUCK_MULT == #Config.LUCK_COST, "LUCK_MULT는 LUCK_COST보다 1개 많아야 한다 (0단계 포함)")
assert(#Config.SPEED_TIME_MULT == #Config.SPEED_COST, "SPEED_TIME_MULT는 SPEED_COST보다 1개 많아야 한다 (0단계 포함)")
assert(#Config.SPEED_COOLDOWN_MULT == #Config.SPEED_COST, "SPEED_COOLDOWN_MULT는 SPEED_COST보다 1개 많아야 한다 (0단계 포함)")
do
	local total = 0
	for _, fish in Config.FISH_ITEMS do
		total += fish.chance
	end
	assert(math.abs(total - 100) < 1e-6, "FISH_ITEMS의 chance 합은 100이어야 한다 (지금 " .. total .. ")")
end

return Config
