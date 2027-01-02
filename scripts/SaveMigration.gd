extends RefCounted

# Brings an older slot up to the current version, one version at a time.
const SaveFile := preload("res://scripts/SaveFile.gd")


static func migrate(data: Dictionary, version: int) -> bool:
	if not data.get("version") is float:
		return false
	if data.version == 1 and not data.has("events") and SaveFile._matches(data.get("week"), 1):
		# The old slot already received its deliveries. Start the stream next week.
		data.events = {"history": [{"week": data.week, "id": "calm", "adverse": false}],
			"broken": false, "paid": false, "rng_state": str(hash(JSON.stringify(data)))}
		data.version = 2.0
	if data.version == 2:
		SaveFile._numbers(data, false)
		if not _add_chapter_two(data):
			return false
		data.version = 3.0
	if data.version == 3:
		SaveFile._numbers(data, false)
		if not _add_chapter_three(data):
			return false
		data.version = 4.0
	if data.version == 4:
		SaveFile._numbers(data, false)
		if not _add_chapter_four(data):
			return false
		data.version = 5.0
	if data.version == 5:
		# v5 had no offers. Those whose week has passed are never made.
		data.offers = {"current": {}, "answers": {}, "running": [], "due": []}
		data.version = 6.0
	return data.version == version


# v2 had no review periods, credit or later suppliers, and left a shop that passed
# its first hearing trading with a frozen scorecard. Such a shop starts Chapter 2 now.
static func _add_chapter_two(data: Dictionary) -> bool:
	var chapter = data.get("chapter")
	var people = data.get("people")
	var accounts = data.get("suppliers")
	if not chapter is Dictionary or not people is Dictionary or not accounts is Dictionary \
			or not SaveFile._matches(data.get("week"), 1):
		return false
	if not people.get("npcs") is Dictionary or not accounts.get("roster") is Dictionary \
			or not accounts.get("invoices") is Array or not chapter.get("state") is Dictionary \
			or not chapter.get("flags") is Dictionary or not chapter.get("history") is Array \
			or not chapter.get("event_counts") is Dictionary:
		return false
	for invoice in accounts.invoices:
		if not invoice is Dictionary:
			return false
		invoice.late = false
	chapter.merge({"deadline": 8.0, "started": 0.0, "insolvent_weeks": 0.0})
	chapter.flags.merge({"probation": false, "punitive": false})
	var opened: bool = chapter.state.get("status") == "completed"
	var newcomers := preload("res://scripts/NPCModel.gd").new()
	var roster := preload("res://scripts/SupplierModel.gd").new()
	for id in preload("res://scripts/chapters/Ch2Credibility.gd").SUPPLIERS:
		if opened:
			newcomers.introduce(id)
			roster.unlock(id)
			accounts.roster[id] = _as_loaded(roster.roster[id])
		people.npcs[id] = _as_loaded(newcomers.npcs[id])
	return _next_chapter(data, "ch1") if opened else true


# v3 had no upgrades or specialty goods, and left a shop that passed its second
# hearing trading with a frozen scorecard. Such a shop starts Chapter 3 now.
static func _add_chapter_three(data: Dictionary) -> bool:
	for key in ["premises", "inventory", "prev_plan", "chapter"]:
		if not data.get(key) is Dictionary:
			return false
	if not data.inventory.get("deliveries") is Array or not data.chapter.get("state") is Dictionary:
		return false
	for lot in data.inventory.deliveries:
		if not lot is Dictionary:
			return false
		lot.specialty = false
	data.premises.merge({"durability": 0.0})
	data.inventory.merge({"specialty_stock": 0.0, "specialty_value": 0.0, "specialty_launched": false})
	if data.prev_plan.has("order"):
		data.prev_plan.merge({"specialty": 0.0, "capex": 0.0})
	data.specialty_units = 0.0
	if data.chapter.get("chapter_id") is String and data.chapter.chapter_id == "ch2" \
			and data.chapter.state.get("status") == "completed":
		return _next_chapter(data, "ch2")
	return true


# v4 left a shop that passed its third hearing trading with a frozen scorecard.
# Such a shop starts Chapter 4 now.
static func _add_chapter_four(data: Dictionary) -> bool:
	var chapter = data.get("chapter")
	if not chapter is Dictionary or not chapter.get("flags") is Dictionary or not chapter.get("state") is Dictionary:
		return false
	chapter.flags.merge({"finale_pending": false})
	if chapter.get("chapter_id") is String and chapter.chapter_id == "ch3" and chapter.state.get("status") == "completed":
		return _next_chapter(data, "ch3")
	return true


# Leave a hearing that an older version had already finished.
static func _next_chapter(data: Dictionary, finished: String) -> bool:
	var chapter: Dictionary = data.chapter
	var shape := {"elapsed": 0, "chapter_id": "", "deadline": 0, "started": 0, "insolvent_weeks": 0}
	for key in shape:
		if not SaveFile._matches(chapter.get(key), shape[key]):
			return false
	if not SaveFile._matches(data.get("week"), 1) or not chapter.get("flags") is Dictionary \
			or not chapter.get("history") is Array or not chapter.get("event_counts") is Dictionary:
		return false
	if chapter.history.is_empty() or not chapter.history.all(SaveFile._snapshot_valid) or chapter.chapter_id != finished \
			or not SaveFile._matches(chapter.state.get("outcome"), {"base": 0, "cost": 0, "bonus": 0, "confidence": 0.0, "verdict": ""}) \
			or not SaveFile._matches(chapter.state.get("remaining"), 0) or not SaveFile._matches(chapter.state.get("deadline"), 0):
		return false
	var model := preload("res://scripts/ChapterModel.gd").new()
	model.deserialize(chapter)
	model.resume()
	model.started = int(data.week) - 1
	data.chapter = _as_loaded(model.serialize())
	return true


# Give fresh model state the same number types as a parsed file.
static func _as_loaded(value):
	return SaveFile._numbers(JSON.parse_string(JSON.stringify(SaveFile._numbers(value.duplicate(true), true), "", false, true)), false)
