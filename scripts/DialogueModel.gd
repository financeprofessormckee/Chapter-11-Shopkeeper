class_name DialogueModel
extends RefCounted

# Content lives in data/dialogue. Selection rotates on counters the save already
# holds (visits, week), so this model has no state and draws no random numbers.
const DATA := "res://data/dialogue/"
# Two of the affection floors Galt Valley uses for its visit lines.
const TIERS := {"close": 60, "familiar": 20, "distant": 0}
const FALLBACK := {"speaker": "", "line": "You talk for a while about the weather and the shop."}

var files := {}


static func tier_for(affection: int) -> String:
	for tier in TIERS:
		if affection >= TIERS[tier]:
			return tier
	return "distant"


func _load(id: String) -> Dictionary:
	if not files.has(id):
		var path := DATA + id + ".json"
		var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		files[id] = data if data is Dictionary else {}
	return files[id]


# Context: visits before this one, affection, chapter ("ch1", or "ch2_done" once
# the last built chapter is complete) and an optional situation ("crisis" or "hearing").
func get_visit_line(npc_id: String, context: Dictionary) -> Dictionary:
	var data := _load(npc_id)
	var pools := []
	for key in [context.get("situation", ""), context.get("chapter", ""), "generic"]:
		var pool = data.get(key, [])
		if pool is Dictionary:
			pool = pool.get(tier_for(context.get("affection", 0)), [])
		if pool:
			pools.append(pool)
	if pools.is_empty():
		return FALLBACK.duplicate()
	# Alternate between pools, then step through each one.
	var visits: int = context.get("visits", 0)
	var lines: Array = pools[visits % pools.size()]
	@warning_ignore("integer_division")
	return {"speaker": data.speaker, "line": lines[visits / pools.size() % lines.size()]}


func get_tip(topic: String, week: int) -> Dictionary:
	var data := _load("vasquez")
	var pool: Array = data.get("tips", {}).get(topic, [])
	if pool.is_empty():
		return FALLBACK.duplicate()
	return {"speaker": data.speaker, "line": pool[week % pool.size()]}


# The judge's remark between hearings, on the most urgent requirement.
func get_conference(topic: String, week: int) -> Array:
	var data := _load("hartwell")
	var pool: Array = data.get("conference", {}).get(topic, [])
	return [{"speaker": data.speaker, "line": pool[week % pool.size()]}] if pool else []


# Granted replies follow the tier just reached. Refusals rotate by week.
func get_credit_line(supplier_id: String, granted: bool, index: int) -> Dictionary:
	var data := _load(supplier_id)
	var pool: Array = data.get("credit", {}).get("granted" if granted else "refused", [])
	if pool.is_empty():
		return FALLBACK.duplicate()
	return {"speaker": data.speaker, "line": pool[index % pool.size()]}


# Ordered entries of speaker and line. An entry may carry choices, each with a
# label and the reply entries it leads to. Unknown scenes are empty.
func get_scene(scene_id: String) -> Array:
	return _load("scenes").get(scene_id, []).duplicate(true)


# A finale file holds a heading and its ordered lines. The retrospective has quotes instead.
func get_finale(id: String) -> Dictionary:
	return _load("finale_" + id).duplicate(true)


# The judge acknowledges each commendation met before giving the verdict.
func get_hearing(verdict_scene: String, praise_scene: String, commendations: Array) -> Array:
	var lines := get_scene(verdict_scene)
	var praise := get_scene(praise_scene)
	var at := 1
	for i in mini(praise.size(), commendations.size()):
		if commendations[i].met and not lines.is_empty():
			lines.insert(at, praise[i])
			at += 1
	return lines
