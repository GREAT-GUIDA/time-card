extends RefCounted

const Catalog := preload("res://card_catalog.gd")
const FIRST_VISIT_WEIGHTS := {Catalog.Tier.A: 100.0, Catalog.Tier.B: 7.0, Catalog.Tier.C: 0.2}
# At the last shop, each A or B card has equal weight. Each C card has 90% of that weight.
const LAST_VISIT_WEIGHTS := {Catalog.Tier.A: 100.0, Catalog.Tier.B: 100.0, Catalog.Tier.C: 90.0}
const DOUBLE_FROM_STAGE := {Catalog.Tier.A: 2, Catalog.Tier.B: 3, Catalog.Tier.C: 4}
const HARD_ONLY := [Catalog.Id.ENTHRALLED,Catalog.Id.STAND_IN,Catalog.Id.MADNESS,Catalog.Id.FERVOR,Catalog.Id.DEATH_KNELL]

static func double_chance(tier: int, stage: int, shops_since_stage_start: int) -> float:
	var stages_open := stage-int(DOUBLE_FROM_STAGE[tier])
	if stages_open<0: return 0.0
	var base_chance := minf(0.46,0.15+0.125*stages_open+0.04*shops_since_stage_start)
	return base_chance * (2.0 if tier==Catalog.Tier.A else 1.5)

static func roll_doublings(tier: int, stage: int, shops_since_stage_start: int, rng: RandomNumberGenerator) -> int:
	if rng.randf() >= double_chance(tier,stage,shops_since_stage_start): return 0
	if tier==Catalog.Tier.A and stage>=3:
		var second_chance := 0.09 if stage==3 else 0.14
		if rng.randf()<second_chance: return 2
	return 1

static func draw_offer(visit: int, last_visit: int, excluded: Array, rng: RandomNumberGenerator, hard_mode: bool, definitions: Dictionary = Catalog.CARDS) -> int:
	var maturity := clampf(float(visit - 1) / maxi(1,last_visit - 1), 0, 1)
	var pool: Array[int] = []
	var weights := PackedFloat32Array()
	var total := 0.0
	for card_id in Catalog.CARDS:
		if not hard_mode and card_id in HARD_ONLY: continue
		if not definitions.has(card_id): continue
		var tier: int = definitions[card_id].tier

		if tier in [Catalog.Tier.BASIC,Catalog.Tier.RELIC] or excluded.has(card_id):
			continue
		var growth := maturity * maturity if tier == Catalog.Tier.C else maturity
		var weight := lerpf(FIRST_VISIT_WEIGHTS[tier], LAST_VISIT_WEIGHTS[tier], growth)
		pool.append(card_id)
		weights.append(weight)
		total += weight
	var roll := rng.randf() * total
	for i in pool.size():
		roll -= weights[i]
		if roll < 0: return pool[i]
	return pool.back()
