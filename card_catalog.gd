extends RefCounted

# IDs stay stable across hand, deck, discard and reserve.
enum Id {
	DEPOSIT,
	WITHDRAW,
	SEARCH,
	EXTRA_TIME,
	QUICK_DEPOSIT,
	INTEREST,
	REDRAW,
	SPLIT_WITHDRAW,
	NEUTRALIZE,
	JACKPOT,
	UNEASE,
	FRUIT,
	COPY,
	INSTALLMENT,
	CAPITAL,
	DEVIL,
	MORTGAGE,
	INGENUITY,
	CURSE,
	REBATE,
	CHECKOUT,
	POCKET_WATCH,
	ADJOURN,
	ACCELERATE,
	LEAP,
	HANDOFF,
	LOAN,
	FINANCING,
	REWIND,
	TONY,
	PLANNING,
	INSURANCE,
	BULLET_TIME,
	LOVE,
	FLEX_WITHDRAW,
	SEVERITY,
	MERCY,
	EQUILIBRIUM,
	ENTHRALLED,
	FERVOR,
	SALARY,
	UNSUBSCRIBE,
	ROLL_CALL,
	DEATH_KNELL,
	STAND_IN,
	ENVY,
	LIGHTSPEED,
	JUMP,
	MADNESS,
	IPO,
	ENCORE,
	ADV_DEPOSIT,
	ADV_WITHDRAW,
}
enum Tier { BASIC, A, B, C, RELIC }

const STARTING_DECK := {Id.DEPOSIT: 6, Id.WITHDRAW: 4, Id.SEARCH: 1, Id.LEAP: 1}

const CARDS := {
	Id.LIGHTSPEED: {
		"title":"光速", "icon":47, "color":Color("#dec89d"), "tier":Tier.B,
		"description":"取出 10 秒存款\n若这是本回合的第一张牌，免费存入 10 秒缓存", "compact":"取10首张存10",
	},
	Id.JUMP: {
		"title":"跳跃", "icon":48, "color":Color("#b5cbb6"), "tier":Tier.B,
		"description":"支付 10 秒，存入缓存\n发牌倒计时减少 10 秒", "compact":"存10倒计时减10",
	},
	Id.MADNESS: {
		"title":"疯狂", "icon":49, "color":Color("#cbaab9"), "tier":Tier.B,
		"description":"移除保留牌的打出耗时\n打出 1 次后变为诅咒", "compact":"保留牌免耗时\n变为诅咒",
	},
	Id.DEPOSIT: {
		"title": "存款", "icon": 0, "color": Color("#bee0a3"), "tier": Tier.BASIC,
		"description": "支付 5 秒，存入缓存", "compact": "存5秒",
	},
	Id.WITHDRAW: {
		"title": "取款", "icon": 1, "color": Color("#f3b794"), "tier": Tier.BASIC,
		"description": "取出 10 秒存款", "compact": "取10秒",
	},
	Id.SEARCH: {
		"title": "检索", "icon": 2, "color": Color("#b9cee8"), "tier": Tier.C,
		"description": "支付 5 秒，抽 4 张牌", "compact": "付5秒抽4",
	},
	Id.EXTRA_TIME: {
		"title": "加时", "icon": 3, "color": Color("#dac9eb"), "tier": Tier.B,
		"description": "获得 5 秒", "compact": "加5秒",
	},
	Id.QUICK_DEPOSIT: {
		"title": "快存", "icon": 4, "color": Color("#eeb389"), "tier": Tier.A,
		"description": "立即处理 5 秒缓存", "compact": "处理5秒缓存",
	},
	Id.INTEREST: {
		"title": "利息", "icon": 5, "color": Color("#efd594"), "tier": Tier.B,
		"description": "每 10 秒存款免费存入 2 秒缓存，最多 10 秒", "compact": "利息存入缓存",
	},
	Id.REDRAW: {
		"title": "换手", "icon": 6, "color": Color("#afcee1"), "tier": Tier.B,
		"description": "弃掉其他手牌，抽等量牌", "compact": "弃牌等量抽",
	},
	Id.SPLIT_WITHDRAW: {
		"title": "拆分取款", "icon": 7, "color": Color("#f1c59d"), "tier": Tier.B,
		"description": "取出 10 秒存款，抽 1 张牌\n打出后返回手牌", "compact": "取10抽1回手",
	},
	Id.NEUTRALIZE: {
		"title": "中和", "icon": 8, "color": Color("#d8c99d"), "tier": Tier.A,
		"description": "取出 10 秒存款，转入缓存", "compact": "取10转缓存",
	},
	Id.JACKPOT: {
		"title": "大奖", "icon": 9, "color": Color("#c8b8e1"), "tier": Tier.C,
		"description": "存款有一半概率翻倍，一半概率减半", "compact": "翻倍或减半",
	},
	Id.UNEASE: {
		"title": "不安", "icon": 10, "color": Color("#c4c6d4"), "tier": Tier.B,
		"description": "作为最后一张手牌打出时，获得 5 秒，抽 4 张牌", "compact": "独张加5抽4",
	},
	Id.FRUIT: {
		"title": "果实", "icon": 11, "color": Color("#ecd49f"), "tier": Tier.C,
		"description": "回合结束时，若在保留格，免费存入 10 秒\n每阶段结束，秒数增加 5 秒", "compact": "保留免费存10秒",
	},
	Id.COPY: {
		"title": "复制", "icon": 12, "color": Color("#d3c6e8"), "tier": Tier.B,
		"description": "打出保留格卡牌的复制品", "compact": "复制保留牌",
	},
	Id.INSTALLMENT: {
		"title": "大额存款", "icon": 13, "color": Color("#add4c3"), "tier": Tier.B,
		"description": "支付 10 秒，存入缓存\n抽 2 张牌", "compact": "存10抽2",
	},
	Id.CAPITAL: {
		"title": "资本积累", "icon": 14, "color": Color("#a4c98e"), "tier": Tier.C,
		"description": "支付 15 秒，存入 30 秒", "compact": "付15存30",
	},
	Id.DEVIL: {
		"title": "恶魔", "icon": 15, "color": Color("#e7b4ac"), "tier": Tier.C,
		"description": "弃掉其他手牌，每张获得 5 秒", "compact": "弃牌每张加5秒",
	},
	Id.MORTGAGE: {
		"title": "抵押", "icon": 16, "color": Color("#a4c3cf"), "tier": Tier.A,
		"description": "弃掉保留牌，抽 2 张牌", "compact": "弃保留抽2",
	},
	Id.INGENUITY: {
		"title": "奇巧", "icon": 17, "color": Color("#dfc0ac"), "tier": Tier.C,
		"description": "被丢弃时获得 15 秒", "compact": "弃掉加15秒",
	},
	Id.CURSE: {
		"title": "诅咒", "icon": 18, "color": Color("#b78283"), "tier": Tier.BASIC,
		"description": "失去 5 秒", "compact": "失去5秒",
	},
	Id.REBATE: {
		"title": "回扣", "icon": 19, "color": Color("#d8d29a"), "tier": Tier.B,
		"description": "获得本回合存入过的缓存一半的时间", "compact": "本回合缓存取半",
	},
	Id.CHECKOUT: {
		"title": "结账", "icon": 20, "color": Color("#e9ab82"), "tier": Tier.B,
		"description": "取出至多 10 秒存款，若取空，额外获得 10 秒", "compact": "最多取10取空加10",
	},
	Id.POCKET_WATCH: {
		"title": "怀表", "icon": 21, "color": Color("#b0d6a7"), "tier": Tier.A,
		"description": "若缓存区为空，免费存入 10 秒缓存", "compact": "无缓存时存10",
	},
	Id.ADJOURN: {
		"title": "散会", "icon": 22, "color": Color("#d1c5db"), "tier": Tier.C,
		"description": "支付发牌倒计时的一半，立即结束回合", "compact": "付半数倒计时",
	},
	Id.ACCELERATE: {
		"title": "加速", "icon": 23, "color": Color("#edbd98"), "tier": Tier.C,
		"description": "立即处理一半缓存", "compact": "处理一半缓存",
	},
	Id.LEAP: {
		"title": "跃迁", "icon": 24, "color": Color("#c8c5df"), "tier": Tier.BASIC,
		"description": "发牌倒计时减 5 秒", "compact": "倒计时减5",
	},
	Id.HANDOFF: {
		"title": "交接", "icon": 25, "color": Color("#b1d1a4"), "tier": Tier.B,
		"description": "支付 10 秒，存入 10 秒\n被保留时，价格降低 5 秒", "compact": "付10秒存10保留减费",
	},
	Id.LOAN: {
		"title": "贷款", "icon": 26, "color": Color("#efb097"), "tier": Tier.C,
		"seconds": 15, "description": "取出 15 秒存款，可以取到负数", "compact": "取15秒可取负",
	},
	Id.FINANCING: {
		"title": "融资", "icon": 27, "color": Color("#e4bbab"), "tier": Tier.B,
		"description": "取出 20 秒\n抽 4 张牌", "compact": "取20秒抽4",
	},
	Id.REWIND: {
		"title": "时计倒", "icon": 28, "color": Color("#cbbfe1"), "tier": Tier.C,
		"description": "补满发牌倒计时，获得补足时间的一半", "compact": "补满倒计时",
	},
	Id.TONY: {
		"title": "东尼", "icon": 29, "color": Color("#abbfdc"), "tier": Tier.B,
		"description": "下回合开始时抽 4 张牌", "compact": "下回合抽4",
	},
	Id.PLANNING: {
		"title": "规划", "icon": 30, "color": Color("#c4c8ad"), "tier": Tier.C,
		"description": "均分你的剩余时间、存款和缓存", "compact": "均分时间存款缓存",
	},
	Id.INSURANCE: {
		"title": "保险", "icon": 31, "color": Color("#e3c890"), "tier": Tier.B,
		"description": "时间将要耗尽时，获得 10 秒并丢弃此牌", "compact": "耗尽时加10秒",
	},
	Id.BULLET_TIME: {
		"title": "子弹时间", "icon":33, "color":Color("#c5b7dc"), "tier":Tier.C,
		"description": "本回合获得时间翻倍，不能再抽牌", "compact": "获时翻倍禁抽",
	},
	Id.FLEX_WITHDRAW: {
		"title": "灵活取款", "icon": 35, "color": Color("#e6bba2"), "tier": Tier.A,
		"description": "取出 5 秒存款\n抽 1 张牌", "compact": "取5抽1",
	},
	Id.SEVERITY: {
		"title": "燃烧", "icon": 36, "color": Color("#e5ad9d"), "tier": Tier.C,
		"description": "保留牌描述中的秒数 ×2\n将 1 张诅咒加入你的卡组", "compact": "保留牌秒数×2\n加入1张诅咒",
	},
	Id.MERCY: {
		"title": "欺诈", "icon": 37, "color": Color("#beb1d5"), "tier": Tier.C,
		"description": "时间获取永久增加 5%\n将 1 张诅咒加入你的卡组", "compact": "获时永久+5%\n加入1张诅咒",
	},
	Id.EQUILIBRIUM: {
		"title": "毒药", "icon": 38, "color": Color("#c9cf9e"), "tier": Tier.C,
		"description": "获得当前回合所需秒数\n将 1 张诅咒加入你的卡组", "compact": "获得整回合耗时\n加入1张诅咒",
	},
	Id.LOVE: {
		"title": "爱", "icon":34, "color":Color("#d7bfd8"), "tier":Tier.RELIC,
		"description": "获得 5 秒\n抽 2 张牌", "compact": "加5秒抽2",
	},
	Id.ENTHRALLED: {
		"title": "入迷", "icon": 39, "color": Color("#cdb9d8"), "tier": Tier.B,
		"description": "获得 10 秒，打出 3 次后变为诅咒", "compact": "加10秒，3次后变诅咒",
	},
	Id.SALARY: {
		"title": "薪水", "icon": 41, "color": Color("#aecfab"), "tier": Tier.A,
		"description": "下回合开始时，免费存入 5 秒", "compact": "下回合存5秒",
	},
	Id.FERVOR: {
		"title": "狂热", "icon": 40, "color": Color("#d39b91"), "tier": Tier.C,
		"description": "打出后永久销毁此牌", "compact": "永久销毁",
	},
	Id.UNSUBSCRIBE: {
		"title": "退订", "icon": 42, "color": Color("#decaac"), "tier": Tier.B,
		"description": "每有一张手牌因时间不足无法打出，\n获得 5 秒", "compact": "每张时间不足加5秒",
	},
	Id.ROLL_CALL: {
		"title": "点名", "icon": 43, "color": Color("#accbd6"), "tier": Tier.B,
		"description": "将保留牌的所有同名牌放入手牌", "compact": "同名牌入手",
	},
	Id.DEATH_KNELL: {
		"title": "催命", "icon": 44, "color": Color("#c99e9c"), "tier": Tier.C,
		"description": "为手牌中的所有诅咒添加「获得 5 秒」", "compact": "手中诅咒附加5秒",
	},
	Id.STAND_IN: {
		"title": "替身", "icon": 45, "color": Color("#c5b3cd"), "tier": Tier.B,
		"description": "将保留牌的复制加入卡组\n打出 1 次后变为诅咒", "compact": "复制保留牌入组\n变为诅咒",
	},
	Id.ENVY: {
		"title": "嫉妒", "icon": 46, "color": Color("#b5bf9a"), "tier": Tier.C,
		"description": "随机变化所有其他手牌\n将 1 张诅咒加入你的卡组", "compact": "变化其他手牌\n加入1张诅咒",
	},
	Id.IPO: {
		"title": "上市", "icon": 50, "color": Color("#becfa8"), "tier": Tier.C,
		"description": "支付 20 秒，存入缓存\n将所有取款牌放入手牌", "compact": "存20秒\n取款牌入手",
	},
	Id.ENCORE: {"title":"专注","description":"抽 4 张牌\n本回合不能再抽牌","compact":"抽4\n本回合禁抽","tier":Tier.B,"color":Color("#b9c3df"),"icon":51},
	Id.ADV_DEPOSIT: {"title":"进阶存款","description":"支付 5 秒，存入 10 秒","compact":"付5存10","tier":Tier.BASIC,"color":Color("#acd39a"),"icon":0},
	Id.ADV_WITHDRAW: {"title":"进阶取款","description":"取出至多 20 秒存款","compact":"取至多20秒","tier":Tier.BASIC,"color":Color("#eeb18c"),"icon":1},
}

const WITHDRAWAL_CARDS := [Id.ADV_WITHDRAW,Id.WITHDRAW,Id.SPLIT_WITHDRAW,Id.FLEX_WITHDRAW,Id.NEUTRALIZE,Id.CHECKOUT,Id.LOAN,Id.FINANCING,Id.LIGHTSPEED]

const CURSE_MARKED := [Id.SEVERITY,Id.MERCY,Id.EQUILIBRIUM,Id.ENVY]

# Within each tier, keep cards that support the same decisions next to each other.
const ALBUM_EFFECT_ORDER := [
	Id.INSTALLMENT, Id.CAPITAL, Id.HANDOFF, Id.POCKET_WATCH, Id.SALARY,
	Id.INTEREST, Id.REBATE, Id.FRUIT, Id.JUMP, Id.QUICK_DEPOSIT, Id.ACCELERATE,
	Id.NEUTRALIZE, Id.LIGHTSPEED, Id.FLEX_WITHDRAW, Id.SPLIT_WITHDRAW,
	Id.CHECKOUT, Id.FINANCING, Id.LOAN, Id.IPO, Id.JACKPOT, Id.PLANNING,
	Id.TONY, Id.ENCORE, Id.UNEASE, Id.REDRAW, Id.INGENUITY, Id.DEVIL,
	Id.MORTGAGE, Id.ROLL_CALL, Id.COPY, Id.STAND_IN, Id.MADNESS,
	Id.EXTRA_TIME, Id.ENTHRALLED, Id.UNSUBSCRIBE, Id.INSURANCE,
	Id.REWIND, Id.ADJOURN, Id.BULLET_TIME, Id.FERVOR, Id.DEATH_KNELL,
]

static func album_order() -> Array:
	var cards := STARTING_DECK.keys()
	for tier in [Tier.A,Tier.B,Tier.C]:
		for id in ALBUM_EFFECT_ORDER:
			if CARDS[id].tier==tier: cards.append(id)
	return cards + CURSE_MARKED + [Id.CURSE]
