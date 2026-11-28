extends Node

const EFFECTS_TRIM_DB := -2.5
const KEYS := ["paper","deal","hold","click","end"]
var players := {}

func _ready():
	for bus in ["Music","Effects"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
	for key in KEYS:
		var player := AudioStreamPlayer.new()
		player.bus = "Effects"
		player.stream = load("res://audio/ui/%s.wav" % key)
		player.max_polyphony = 16
		add_child(player)
		players[key] = player

func volume(bus: String,value: float):
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index,value<=0)
	var gain_db := linear_to_db(maxf(0.001,value/100))
	AudioServer.set_bus_volume_db(index,gain_db + (EFFECTS_TRIM_DB if bus=="Effects" else 0.0))

func cue(key: String):
	players[key].play()
