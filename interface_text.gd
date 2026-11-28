extends RefCounted

const EN := preload("res://interface_en.json")
static var english := false

static func t(text: String) -> String:
	return EN.data.get(text,text) if english else text
