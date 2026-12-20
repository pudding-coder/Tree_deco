--[[
	빙어튀김 포장마차 요리 목록 ― 화면에 보이는 이름과 순서만 둔다.
	재료·버프·지속 시간은 Config.luau의 FOOD_RECIPES에 같은 id로 적는다.

	id    저장용 이름 (켜 둔 버프가 이 id로 저장된다). 한 번 정하면 바꾸지 말 것
	name  화면에 보이는 이름
	desc  메뉴에 보이는 짧은 설명 (~습니다 말투)
]]

return {
	{ id = "FriedSmelt", name = "빙어튀김", desc = "바삭하게 튀긴 빙어입니다" },
	{ id = "SmeltSkewer", name = "빙어꼬치", desc = "빙어를 꼬치에 꿰어 구웠습니다" },
	{ id = "SmeltStew", name = "빙어탕", desc = "얼큰하고 뜨끈한 국물입니다" },
	{ id = "GoldenFriedSmelt", name = "황금 빙어튀김", desc = "황금 빙어로 만든 특별한 튀김입니다" },
}
