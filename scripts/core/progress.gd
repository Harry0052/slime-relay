class_name Progress
extends RefCounted
## SaveV1: per course the best run (its time and its inputs, so it can be
## replayed as a ghost) and the best medal; the chosen slime look; the last
## course played. Nothing personal is stored.

const SAVE_VERSION := 1

const DEFAULTS := {
	"settings": {"checkpoints": false},
	# empty on purpose: the save store keeps an empty-default dictionary whole, and RelayBook.repair()
	# checks every field of it (a listed key here would make the store drop every unlisted one)
	"relay": {},
}


static func sanitize(d: Dictionary) -> void:
	if typeof(d.get("relay")) != TYPE_DICTIONARY:
		d["relay"] = {}
	var b := RelayBook.new(GameData.db(), d["relay"])
	if typeof(d.get("completed_level_ids")) == TYPE_ARRAY:
		for lid in b.s["medals"]:
			if int(b.s["medals"][lid]) > 0 and not (d["completed_level_ids"] as Array).has(str(lid)):
				(d["completed_level_ids"] as Array).append(str(lid))


static func book(d: Dictionary) -> RelayBook:
	return RelayBook.new(GameData.db(), d["relay"])
