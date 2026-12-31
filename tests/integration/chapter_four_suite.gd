extends RefCounted

const PATH := "user://shopkeep_chapter_four_test.json"
const Chapter := preload("res://scripts/ChapterModel.gd")
const C4 := preload("res://scripts/chapters/Ch4Exit.gd")
var player := preload("res://tests/balance/strategies.gd").new()


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 308
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


# The balance harness's careful player, with its own plan for the loan in Chapter 4.
func _week(g, extra := 0.0) -> void:
	while not g.cycle.in_planning:
		if g.cycle.is_week_complete() or not player.act("Diligent", g):
			g.phase_button.pressed.emit()
	player.plan("Diligent", g)
	if g.chapter.chapter_id == "ch4":
		g.extra.value = extra
	g.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("chapter four")
	_rules(h)
	_spine(h)
	var g = _game()
	var finished := {}
	while g.chapter.chapter_id != "ch4":
		_week(g)
		if g.hearing.visible:
			finished = g.chapter.serialize()
			g.decision.pressed.emit()
	h.assert_true("reach week 31", g.cycle.current_week == 31 and g.save_game())
	h.assert_true("opening scene", g.talk.visible and g.talk.current.line == g.dialogue.get_scene("ch4_opening")[0].line)
	h.assert_true("inspections continue", g.events.eligible("inspection", {"chapter": g.chapter.chapter_id}))
	h.assert_true("specialty share quoted", g.expansion_tab.text.contains("About 10% of your customers"))
	var opening: Dictionary = g.save_state()
	g.free()
	_play(h, opening)
	_retry(h, opening)
	_migration(h, opening, finished)
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return h.end()


func _resume(opening: Dictionary):
	var g = _game()
	g.SaveFile.write(PATH, opening)
	g.load_game()
	return g


func _snap(edge: float) -> Dictionary:
	return {"operating_margin": 0.0001 * (edge + 1), "principal": 12000 - edge * 0.01, "confidence": 70 + edge * 0.01,
		"reserve": 2500 + edge * 0.01, "supplier_reliability_avg": 60 + edge * 0.25, "reputation": 60 + edge * 0.01,
		"stockout_week": edge < 0, "condition": 70 + edge * 0.01, "cash": 3000.0}


func _rules(h) -> void:
	for edge in [-1.0, 0.0, 1.0]:
		var history := range(12).map(func(_i): return _snap(edge))
		var score: Dictionary = C4.evaluate(history, _snap(edge))
		for item in score.primary + score.commendations:
			h.assert_eq("%s at %d" % [item.label, edge], edge >= 0, item.met)
	var good := _snap(0)
	var poor := _snap(-1)
	h.assert_true("six good weeks of eight", C4.evaluate([poor, poor, good, good, good, good, good, good], good).primary[0].met)
	h.assert_false("older weeks drop out", C4.evaluate([good, poor, poor, poor, good, good, good, good, good], good).primary[0].met)
	for key in ["supplier_reliability_avg", "reputation"]:
		var lopsided := _snap(1)
		lopsided[key] = 59.9
		h.assert_false("both halves needed: " + key, C4.evaluate([lopsided], lopsided).primary[4].met)
	h.assert_false("too early to praise the shelves", C4.evaluate([good], good).commendations[0].met)


func _review(c, row: Dictionary) -> void:
	for i in c.deadline:
		c.on_week_end(row)


# One requirement short, and three.
func _spine(h) -> void:
	var good := _snap(0)
	var near := _snap(0)
	near.reserve = 0.0
	var poor := _snap(-1)
	poor.confidence = 60.0
	near.confidence = 70.0
	var c := Chapter.new()
	c.start_chapter("ch4", good)
	h.assert_false("nothing pending at the start", c.flags.finale_pending)
	_review(c, good)
	h.assert_true("the first review counts eight weeks", c.state.primary[0].label.contains("of the last 8")
		and c.state.commendations[0].label.contains("none in the last 8"))
	h.assert_true("passing leads to the finale", c.state.status == "completed" and c.flags.finale_pending)
	c.resume()
	h.assert_true("and does not end the game", c.chapter_id == "ch4" and c.state.status == "completed" and c.flags.finale_pending)

	c = Chapter.new()
	c.start_chapter("ch4", good)
	_review(c, near)
	h.assert_true("forgiven once", c.state.outcome.verdict == "Pass with warning" and c.flags.finale_pending)

	var two := near.duplicate()
	two.principal = 20000.0
	c = Chapter.new()
	c.start_chapter("ch4", good)
	_review(c, two)
	h.assert_true("a partial is not an exit", c.state.outcome.verdict == "Partial" and c.state.status == "extended"
		and c.flags.probation and not c.flags.punitive and not c.flags.finale_pending)
	c.resume()
	h.assert_true("six fresh weeks", c.deadline == 6 and c.elapsed == 0 and c.started == 12 and c.flags.probation)
	h.assert_true("the retry counts six weeks", c.state.primary[0].label.contains("need 6 of the last 6"))
	h.assert_true("and cannot praise the shelves", c.state.commendations[0].label.contains("cannot earn it") and not c.state.commendations[0].met)
	_review(c, poor)
	h.assert_true("a first failure after a partial extends", c.state.outcome.verdict == "Fail" and c.state.status == "extended"
		and c.flags.punitive and not c.flags.probation)
	c.resume()
	_review(c, two)
	h.assert_true("a partial breaks the run of failures", c.state.status == "extended" and not c.flags.punitive)
	c.resume()
	_review(c, poor)
	c.resume()
	_review(c, poor)
	h.assert_true("two failures in a row liquidate", c.state.status == "liquidated" and not c.flags.finale_pending)

	c = Chapter.new()
	c.start_chapter("ch4", good)
	_review(c, poor)
	c.resume()
	_review(c, good)
	h.assert_true("a later review can be passed", c.flags.finale_pending and not c.flags.punitive)


func _play(h, opening: Dictionary) -> void:
	var g = _resume(opening)
	var twin = _resume(opening)
	h.assert_true("opening restores", g.save_state() == opening)
	for week in range(31, 43):
		_week(g, 300.0)
		if week < 42:
			if g.chapter.elapsed in C4.BEATS or g.chapter.elapsed % 4 == 0:
				h.assert_true("beat or conference after week %d" % g.chapter.elapsed, g.talk.visible)
			h.assert_true("save and load week %d" % (week + 1), g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
	print("Chapter 4 careful run balance: ", g.chapter.state.outcome, g.chapter.state.primary.map(func(i): return i.label))
	h.assert_true("careful play reaches the exit", g.hearing.visible and g.chapter.state.outcome.verdict == "Pass"
		and g.chapter.flags.finale_pending)
	h.assert_true("report names the final session", g.review.text.contains("final session") and g.decision.text == "Go to the final session")
	h.assert_eq("judge explains", g.dialogue.get_scene("ch4_hearing_pass")[0].line, g.talk.current.line)
	# Slots written before the finale existed could trade on from here.
	g.hearing.hide()
	g._start_week()
	h.assert_true("a pending slot is still valid", g.save_game())
	var before: Dictionary = g.save_state()
	for change in [["finale_pending", false], ["punitive", true], ["probation", true]]:
		var bad: Dictionary = before.duplicate(true)
		bad.chapter.flags[change[0]] = change[1]
		h.assert_true("reject bad " + change[0], g.SaveFile.write(PATH, bad) and not twin.load_game())
	h.assert_true("and leads into the finale", g.SaveFile.write(PATH, before) and twin.load_game() and twin.in_finale)
	g.free()
	twin.free()


# Falls two short on an otherwise sound shop, then meets the list at the second review.
func _retry(h, opening: Dictionary) -> void:
	var g = _resume(opening)
	var twin = _resume(opening)
	while not g.hearing.visible:
		if g.chapter.elapsed == 11:
			g.debt.principal = 15000.0
			g.brand.reputation = 40.0
		_week(g)
	h.assert_true("partial extends", g.chapter.state.outcome.verdict == "Partial" and g.debt.probation and not g.debt.punitive)
	h.assert_true("report explains", g.review.text.contains("$312.50, 25% above") and g.review.text.contains("in 6 weeks"))
	g.decision.pressed.emit()
	h.assert_true("story does not repeat", not g.talk.visible or g.talk.current.line != g.dialogue.get_scene("ch4_opening")[0].line)
	h.assert_true("second review saves", g.chapter.deadline == 6 and g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
	var bad: Dictionary = g.save_state()
	bad.chapter.flags.probation = false
	bad.debt.probation = false
	h.assert_true("reject an unexplained second review", g.SaveFile.write(PATH, bad) and not twin.load_game())
	g.debt.principal = 11000.0
	g.brand.reputation = 80.0
	while not g.hearing.visible:
		_week(g)
	h.assert_close("probation payment", 312.5, g.last_payment.required)
	h.assert_true("second try exits", g.chapter.flags.finale_pending and not g.debt.probation)
	g.free()
	twin.free()


# Rebuild what v4 wrote and load it.
func _as_v4(data: Dictionary) -> Dictionary:
	data = data.duplicate(true)
	data.version = 4
	data.chapter.flags.erase("finale_pending")
	return data


func _migration(h, opening: Dictionary, finished: Dictionary) -> void:
	var g = _game()
	var loaded = _game()
	for i in 3:
		_week(g)
	var early: Dictionary = g.save_state()
	h.assert_true("v4 in Chapter 1", g.SaveFile.write(PATH, _as_v4(early)) and loaded.load_game() and loaded.save_state() == early)
	# v4 left a passed third scorecard on file and kept trading.
	var old: Dictionary = opening.duplicate(true)
	old.chapter = finished
	old = _as_v4(old)
	h.assert_true("v4 after the third hearing", g.SaveFile.write(PATH, old) and loaded.load_game())
	h.assert_true("Chapter 4 starts from the saved week", loaded.chapter.chapter_id == "ch4" and loaded.chapter.elapsed == 0
		and loaded.chapter.started == 30 and loaded.cycle.current_week == 31 and not loaded.chapter.flags.finale_pending)
	_week(loaded)
	h.assert_true("and plays on", loaded.chapter.elapsed == 1 and loaded.save_game() and g.load_game()
		and g.save_state() == loaded.save_state())
	var torn: Dictionary = old.duplicate(true)
	torn.chapter = {}
	h.assert_true("reject torn v4", g.SaveFile.write(PATH, torn) and not loaded.load_game())
	g.free()
	loaded.free()
