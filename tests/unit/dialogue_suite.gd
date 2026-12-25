extends RefCounted

const Chapters := preload("res://scripts/ChapterModel.gd")
const Debt := preload("res://scripts/DebtModel.gd")
const MAX_LINE := 280 # Longest line that fits the box without scrolling.


func run(h) -> Dictionary:
	h.begin("dialogue")
	var model := preload("res://scripts/DialogueModel.gd").new()
	var people := preload("res://scripts/NPCModel.gd").new()
	h.assert_eq("tier floors", ["distant", "distant", "familiar", "familiar", "close", "close"],
		[0, 19, 20, 59, 60, 100].map(model.tier_for))
	var names := [""]
	var seen := {}
	for id in people.npcs.keys().filter(func(key): return key != "finch"):
		names.append(people.npcs[id].name)
		var data: Dictionary = model._load(id)
		h.assert_eq(id + " speaker", people.npcs[id].name, data.get("speaker"))
		# People who arrive later have no lines for the chapters before.
		var chapters := Chapters.REGISTRY.keys().filter(func(c): return c != "ch1" or not people.npcs[id].hidden)
		for context in ["generic"] + chapters:
			for tier in model.TIERS:
				var pool: Array = data[context][tier]
				h.assert_true("%s %s %s" % [id, context, tier], pool.size() >= 2)
				_lines(h, id, pool, seen)
		h.assert_true(id + " situations", not data.crisis.is_empty() and not data.hearing.is_empty())
		for context in ["crisis", "hearing"]:
			_lines(h, id, data[context], seen)
		# Four visits in one tier reach all four of its lines.
		var heard := {}
		for visit in 4:
			heard[model.get_visit_line(id, {"visits": visit, "affection": 5, "chapter": "ch2"}).line] = true
		h.assert_eq(id + " rotation", 4, heard.size())
	var context := {"visits": 0, "affection": 25, "chapter": "ch1", "situation": "crisis"}
	var crisis: Dictionary = model.get_visit_line("sam", context)
	h.assert_true("situation first", crisis.line == model._load("sam").crisis[0])
	h.assert_true("repeatable", crisis == model.get_visit_line("sam", context))
	context.visits = 1
	h.assert_true("then the chapter", model.get_visit_line("sam", context).line == model._load("sam").ch1.familiar[0])
	h.assert_eq("unknown NPC falls back", model.FALLBACK, model.get_visit_line("nobody", {}))
	h.assert_true("unwritten chapter uses generic lines",
		model.get_visit_line("sam", {"chapter": "ch9"}).line == model._load("sam").generic.distant[0])
	h.assert_eq("missing scene is empty", [], model.get_scene("nothing"))
	h.assert_eq("missing tip falls back", model.FALLBACK, model.get_tip("nothing", 1))
	h.assert_true("Dad stays hidden", model._load("finch").is_empty())

	var tips: Dictionary = model._load("vasquez").tips
	var total := 0
	for topic in tips:
		total += tips[topic].size()
		_lines(h, "tip " + topic, tips[topic], seen)
	h.assert_true("tip pool", total >= 8 and tips.has("steady"))
	h.assert_true("tips rotate by week", model.get_tip("margin", 1) != model.get_tip("margin", 2))

	for id in Chapters.REGISTRY:
		var chapter = Chapters.REGISTRY[id]
		var score: Dictionary = chapter.evaluate([], {"cash": 0.0, "supplier_reliability_best": 0,
			"customer_base": 0.0, "condition": 0.0, "confidence": 0.0, "suppliers_on_credit": 0,
			"reputation": 0.0, "reserve": 0.0, "capex_tier": 0,
			"specialty_launched": false, "equipment_durability": null, "principal": 0.0,
			"supplier_reliability_avg": 0.0})
		for scene in chapter.BEATS.values() + chapter.HEARINGS.values():
			h.assert_false("%s scene %s" % [id, scene], model.get_scene(scene).is_empty())
		h.assert_false(id + " opening", model.get_scene(chapter.OPENING).is_empty())
		h.assert_eq(id + " praise per commendation", score.commendations.size(), model.get_scene(chapter.PRAISE).size())
		h.assert_eq(id + " commendation count", chapter.COMMENDATIONS, score.commendations.size())
		h.assert_eq(id + " topic per requirement", range(score.primary.size()), _sorted(chapter.TOPICS.values()))
		for topic in chapter.TOPICS:
			h.assert_true(id + " tips for " + topic, tips.has(topic))
			h.assert_true(id + " conference on " + topic, not chapter.CONFERENCES or not model.get_conference(topic, 1).is_empty())
		for verdict in Chapters.DELTAS:
			var scene: Array = model.get_scene(chapter.HEARINGS.get(verdict, ""))
			var judge := scene.filter(func(entry): return entry.speaker == "Judge Hartwell")
			h.assert_true("%s judge lines, %s" % [id, verdict], judge.size() >= 3)
	var praised := [{"met": true}, {"met": false}, {"met": true}]
	var hearing: Array = model.get_hearing("ch1_hearing_pass", "ch1_praise", praised)
	var praise: Array = model.get_scene("ch1_praise")
	h.assert_true("praise for met commendations only", hearing.size() == model.get_scene("ch1_hearing_pass").size() + 2
		and hearing[1] == praise[0] and hearing[2] == praise[2])
	h.assert_true("quoted bill", JSON.stringify(model.get_scene("ch1_hearing_partial")).contains(
		"$%.2f" % (Debt.REQUIRED_WEEKLY_PAYMENT * 1.25)))
	var judge: Dictionary = model._load("hartwell").conference
	h.assert_true("conference with no concerns", judge.has("steady"))
	for topic in judge:
		_lines(h, "conference", judge[topic], seen)
	for id in ["hartmann", "greenfield", "castellan", "pennywhistle"]:
		var credit: Dictionary = model._load(id).credit
		h.assert_true(id + " credit replies", credit.granted.size() == 2 and credit.refused.size() >= 2)
		_lines(h, id, credit.granted + credit.refused, seen)
	for amount in [["ch2_hearing_pass", 1.0], ["ch2_hearing_partial", 1.25], ["ch2_hearing_fail", 1.5],
			["ch3_hearing_pass", 1.0], ["ch3_hearing_partial", 1.25], ["ch3_hearing_fail", 1.5],
			["ch4_hearing_partial", 1.25], ["ch4_hearing_fail", 1.5]]:
		h.assert_true("bill quoted in " + amount[0], JSON.stringify(model.get_scene(amount[0])).contains(
			("$%.2f" % (Debt.REQUIRED_WEEKLY_PAYMENT * amount[1])).trim_suffix(".00")))
	for id in ["mayor_ch1", "mayor_ch2", "mayor_ch3", "mayor_ch4"]:
		h.assert_false(id, model.get_scene(id).is_empty())
	for id in model._load("scenes"):
		_scene(h, id, model.get_scene(id), names, seen)
	names.append(people.npcs.finch.name)
	for id in preload("res://scripts/FinalePlayer.gd").SCENES:
		_scene(h, "finale " + id, model.get_finale(id).lines, names, seen)
	return h.end()


func _sorted(values: Array) -> Array:
	values = values.duplicate()
	values.sort()
	return values


func _lines(h, label: String, pool: Array, seen: Dictionary) -> void:
	for text in pool:
		if text.is_empty() or text.length() > MAX_LINE or seen.has(text):
			h.assert_true("%s, empty, long or repeated: %s" % [label, text], false)
		seen[text] = true


func _scene(h, id: String, entries: Array, names: Array, seen: Dictionary) -> void:
	for entry in entries:
		h.assert_true(id + " speaker", entry.speaker in names)
		_lines(h, id, [entry.line], seen)
		for choice in entry.get("choices", []):
			h.assert_false(id + " choice label", choice.label.is_empty())
			_scene(h, id, choice.reply, names, seen)
