extends RefCounted

const DIR := "user://records/"
const FIELDS := preload("res://run_checkpoint.gd").FIELDS
const FORMAT := 2
const STEP := 1.0 / 120.0
var initial := {}
var actions := []
var tick := 0
var picks := {}
var plays := {}
var card_seconds := {}
var has_full_seconds := true
var id := ""
var finished := false
var partial := false

func start():
	id = "%d-%d" % [int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	initial = {}
	actions = []
	picks = {}
	plays = {}
	card_seconds = {}
	has_full_seconds = true
	tick = 0
	finished = false
	partial = false

func begin(t, screen: String):
	initial = {"rng":t.card_rng.state,"state":screen}
	for field in FIELDS+["focus_draw_locked","encore_limit","opening_left","settle_left","round_started_in_shop","charge_jump_deposit","final_drain_target","partial_checkout","split_withdraw_seconds"]:
		var value = t.get(field)
		initial[field] = value.duplicate(true) if value is Array or value is Dictionary else value

func action(kind: String, args := []):
	actions.append([tick,kind]+args)

func snapshot():
	return {"format":FORMAT,"id":id,"initial":initial,"actions":actions,"tick":tick,"picks":picks,"plays":plays,"card_seconds":card_seconds,"has_full_seconds":has_full_seconds,"partial":partial}

func resume(data: Dictionary):
	if data.has("id"): id=data.id
	picks=data.get("picks",{})
	plays=data.get("plays",{})
	card_seconds=data.get("card_seconds",{})
	has_full_seconds=data.get("has_full_seconds",false)
	partial=data.get("partial",false)
	if data.get("format",0)!=FORMAT:
		partial=true
		return
	initial=data.initial
	actions=data.actions
	tick=data.tick

static func store(path: String, value: Variant) -> bool:
	var file := FileAccess.open_compressed(path+".tmp",FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if file==null: return false
	file.store_var(value)
	file.close()
	return DirAccess.rename_absolute(path+".tmp",path)==OK

static func read(path: String):
	var file := FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	return file.get_var(false) if file else null

func top_gain(definitions: Dictionary) -> Dictionary:
	var best := -1
	for card_id in card_seconds:
		if best<0 or card_seconds[card_id]>card_seconds[best] or (card_seconds[card_id]==card_seconds[best] and card_id<best):
			best = card_id
	if best<0: return {}
	var definition: Dictionary = definitions[best]
	return {"title":definition.title,"icon":definition.icon,"color":definition.color,"seconds":card_seconds[best]}

func finish(t,result: String):
	if finished: return
	if initial.is_empty(): begin(t,t.state)
	var counts = t.pre_removal_deck if result=="victory" and not t.pre_removal_deck.is_empty() else t.current_deck_counts()
	var english: bool = t.L.english
	t.L.english=false
	var entries = t.deck_entries(counts)
	t.L.english=true
	var english_entries = t.deck_entries(counts)
	t.L.english=english
	var info := {"id":id,"date":Time.get_datetime_string_from_system(false,true),"hard":t.hard_mode,"stage":t.stage,"round":t.round_number,"result":result,"elapsed":t.elapsed,"duration":tick*STEP,"plays":plays,"picks":picks,"partial":partial}
	if result=="victory": info["remaining"] = t.remaining
	if has_full_seconds: info["top_gain"] = top_gain(t.definitions)
	DirAccess.make_dir_recursive_absolute(DIR)
	if store(DIR+id+".run",{"format":FORMAT,"initial":initial,"actions":actions,"ticks":tick,"entries":entries,"entries_en":english_entries,"relics":t.owned_relics,"advance":t.claimed_advance}) and store(DIR+id+".info",info):
		finished = true
	else: push_error("Could not save game record")

static func delete_run(run_id: String) -> Error:
	if run_id.is_empty() or run_id.get_file()!=run_id: return ERR_INVALID_PARAMETER
	var replay_path := DIR+run_id+".run"
	if FileAccess.file_exists(replay_path):
		var error := DirAccess.remove_absolute(replay_path)
		if error!=OK: return error
	return DirAccess.remove_absolute(DIR+run_id+".info")

static func list_runs() -> Array:
	var rows := []
	var folder := DirAccess.open(DIR)
	if folder:
		var files := folder.get_files()
		files.sort()
		files.reverse()
		for f in files:
			if f.ends_with(".info"):
				var info = read(DIR+f)
				if info is Dictionary: rows.append(info)
	return rows
