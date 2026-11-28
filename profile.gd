extends RefCounted

const PATH := "user://table_profile.cfg"
var data := ConfigFile.new()
var seen := {}
var seen_relics := {}
var hard_unlocked := false
var dirty := false

func _init():
	data.load(PATH)
	hard_unlocked = data.get_value("progress","hard_unlocked",false)
	for id in data.get_value("album","cards",[]):
		if typeof(id)==TYPE_INT: seen[id] = true

	for id in data.get_value("album","relics",[]):
		if typeof(id)==TYPE_INT: seen_relics[id] = true

func observe_relics(relics: Array):
	for id in relics:
		if not seen_relics.has(id):
			seen_relics[id] = true
			dirty = true

func observe(cards: Array):
	for id in cards:
		if not seen.has(id):
			seen[id] = true
			dirty = true

func flush():
	if dirty:
		data.set_value("album","cards",seen.keys())
		data.set_value("album","relics",seen_relics.keys())
		data.set_value("progress","hard_unlocked",hard_unlocked)
		if data.save(PATH)==OK: dirty = false

func unlock_hard():
	if hard_unlocked: return
	hard_unlocked = true
	dirty = true
	flush()

func reset_unlocks():
	seen.clear()
	seen_relics.clear()
	hard_unlocked = false
	dirty = true
	flush()

func setting(key: String, fallback: Variant) -> Variant:
	return data.get_value("settings",key,fallback)

func configure(key: String,value: Variant):
	data.set_value("settings",key,value)
	dirty = true
	flush()
