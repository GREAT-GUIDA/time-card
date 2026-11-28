extends RefCounted

const L := preload("res://interface_text.gd")

enum Id { BANK, ON_PLAY, RESERVE, SLOW_DRAIN, EXTRA_DRAW, CARD_GAIN, DESTROY, MULTIPLY, FUSE, ADVANCE, EXTRA_PAGES, DEPOSIT_STAMP, LOVE_LETTER, LIFE }
const INSCRIPTIONS := {Id.EXTRA_PAGES: "抽2张牌", Id.DEPOSIT_STAMP: "免费存入10秒"}
const DATA := {
	Id.LIFE: ["生命","进阶你的初始存款和取款"],
	Id.LOVE_LETTER: ["情书","将一张爱加入你的卡组。"],
	Id.BANK: ["基础","存款速度提高 60%。"],
	Id.ON_PLAY: ["胜利","每打出一张牌，获得 1 秒。"],
	Id.RESERVE: ["理解","增加一个保留格。"],
	Id.SLOW_DRAIN: ["仁慈","剩余时间的自然消耗速度降低 10%。"],
	Id.EXTRA_DRAW: ["智慧","回合开始时额外抽 1 张牌。"],
	Id.CARD_GAIN: ["荣耀","从卡牌中直接获得的时间增加 40%。"],
	Id.DESTROY: ["严厉","销毁牌组中的 2 张牌。"],
	Id.MULTIPLY: ["王国","将牌组中的 1 张牌复制为 4 份。"],
	Id.FUSE: ["美丽","将牌组中的 2 张牌融合为 1 张。"],
	Id.EXTRA_PAGES: ["知识","为牌组中的一张牌添加「抽2张牌」。"],
	Id.DEPOSIT_STAMP: ["存印","为牌组中的一张牌添加「免费存入10秒」。"],
	Id.ADVANCE: ["王冠","直接获得 %d 秒。"],
}

const ENGLISH_NAMES := {
	Id.BANK: "Yesod",
	Id.ON_PLAY: "Netzach",
	Id.RESERVE: "Binah",
	Id.SLOW_DRAIN: "Chesed",
	Id.EXTRA_DRAW: "Chokhmah",
	Id.CARD_GAIN: "Hod",
	Id.DESTROY: "Gevurah",
	Id.MULTIPLY: "Malkuth",
	Id.FUSE: "Tiferet",
	Id.EXTRA_PAGES: "Da'at",
	Id.ADVANCE: "Kether",
}

static func display_name(id: int) -> String:
	if L.english and ENGLISH_NAMES.has(id):
		return ENGLISH_NAMES[id]
	return L.t(DATA[id][0])

const ICONS := preload("res://relic_icons.svg")

static func draw_icon(surface: CanvasItem, id: int, center: Vector2, color: Color):
	# Atlas cells follow the stable relic IDs, independently of display order.
	var cell := Rect2((id%4)*64,floori(id/4.0)*64,64,64)
	surface.draw_texture_rect_region(ICONS,Rect2(center-Vector2(16,16),Vector2(32,32)),cell,color)

static func available_ids() -> Array:
	return [
		Id.ADVANCE, Id.EXTRA_DRAW, Id.RESERVE, Id.SLOW_DRAIN, Id.DESTROY,
		Id.FUSE, Id.ON_PLAY, Id.CARD_GAIN, Id.BANK, Id.MULTIPLY, Id.EXTRA_PAGES, Id.LIFE,
	]

static func draw_three(owned: Array, rng: RandomNumberGenerator, eligible_for_life := false) -> Array:
	var pool := available_ids()
	if not eligible_for_life: pool.erase(Id.LIFE)
	for relic in owned:
		pool.erase(relic)
		if INSCRIPTIONS.has(relic):
			for other in INSCRIPTIONS: pool.erase(other)
	preload("res://run_random.gd").shuffle(pool,rng)
	return pool.slice(0,3)

static func targets(relic: int) -> int:
	match relic:
		Id.MULTIPLY, Id.EXTRA_PAGES, Id.DEPOSIT_STAMP: return 1
		Id.DESTROY, Id.FUSE: return 2
	return 0
