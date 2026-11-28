extends RefCounted

const PATH := "user://round_start.save"
const FIELDS := [
	"round_number", "hard_mode", "remaining", "elapsed", "deal_in", "pending", "balance", "progress",
	"hand", "deck", "discard", "kept", "single_slot", "undrawn_curses", "visitor_order", "visitor",
	"survived_visits", "owned_relics", "claimed_advance", "components", "definitions", "inscription_relic",
	"pre_removal_deck", "mercy_stacks", "queued_salary", "queued_tony_draws", "cache_added_this_round",
	"bullet_multiplier", "plays_this_round", "offers", "shop_price_step", "relic_offers", "entrance_left"
]

static func write(table: Node, screen: String):
	var data := {"version":1, "screen":screen, "rng":table.card_rng.state}
	for field in FIELDS:
		data[field] = table.get(field)
	if table.recorder: data["recording"]=table.recorder.snapshot()
	var file := FileAccess.open(PATH+".tmp",FileAccess.WRITE)
	if file == null:
		push_error("Could not open round checkpoint for writing")
		return
	file.store_var(data)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(PATH+".tmp",PATH) != OK:
		push_error("Could not commit round checkpoint")

static func read() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var file := FileAccess.open(PATH,FileAccess.READ)
	if file == null: return {}
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != 1 or not data.has_all(FIELDS): return {}
	if data.get("screen") not in ["play","shop","relic"] or typeof(data.get("rng")) != TYPE_INT: return {}
	return data

static func restore(table: Node, data: Dictionary):
	if table.recorder: table.recorder.resume(data.get("recording",{}))
	for field in FIELDS:
		table.set(field,data[field])
	table.definitions.merge(table.Catalog.CARDS,true)
	table.card_rng.state = data.rng
	table.round_started_in_shop = data.screen == "shop"
	if table.round_started_in_shop and not table.hard_mode:
		table.shop_price_step = table.shop_price_increase(table.remaining)
		for slot in table.offers.size():
			if table.card_type(table.offers[slot]) in table.Shop.HARD_ONLY:
				var id: int = table.Shop.draw_offer(table.shop_visit,table.LAST_SHOP_VISIT,table.offers.map(table.card_type),table.card_rng,false,table.definitions)
				table.offers[slot] = table.roll_shop_seconds(id)
	table.state = data.screen
	table.reserve_green = table.green_level()
	table.apply_checkpoint_timing()
	if table.recorder:
		if table.recorder.initial.is_empty(): table.recorder.begin(table,data.screen)
		else: table.recorder.action("resume_checkpoint",[table.charge_jump_deposit,table.final_drain_target,table.partial_checkout,table.split_withdraw_seconds,table.definitions[table.Card.SPLIT_WITHDRAW],table.definitions[table.Card.LOAN]])

static func clear():
	if FileAccess.file_exists(PATH) and DirAccess.remove_absolute(PATH) != OK:
		push_error("Could not clear round checkpoint")
