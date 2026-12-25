extends RefCounted

# One careful campaign from week 1 to the win screen, then the same ending reached
# from a slot saved before the finale existed.
const PATH := "user://shopkeep_finale_test.json"
const LOG := "user://shopkeep_finale_test.ndjson"
const Player := preload("res://scripts/FinalePlayer.gd")
var player := preload("res://tests/balance/strategies.gd").new()


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 308
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


func _week(g) -> void:
	while not g.cycle.in_planning:
		if g.cycle.is_week_complete() or not player.act("Diligent", g):
			g.phase_button.pressed.emit()
	player.plan("Diligent", g)
	if g.chapter.chapter_id == "ch4":
		g.extra.value = 300
	g.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("finale flow")
	var g = _game()
	FileAccess.open(LOG, FileAccess.WRITE).close()
	g.chapter.telemetry_path = LOG
	var verdicts := []
	var heard := {}
	while not g.chapter.flags.finale_pending and g.cycle.current_week < 60:
		_week(g)
		if g.talk.visible:
			for entry in [g.talk.current] + g.talk.queue:
				heard[entry.line] = true
		if g.hearing.visible:
			verdicts.append(g.chapter.chapter_id)
			if not g.chapter.flags.finale_pending:
				g.decision.pressed.emit()
	h.assert_eq("four hearings", ["ch1", "ch2", "ch3", "ch4"], verdicts)
	for quote in g.dialogue.get_finale("retrospective").quotes:
		h.assert_true("the player heard " + quote.scene, heard.keys().any(func(line): return line.contains(quote.said)))
	h.assert_true("not in the finale during the review", not g.in_finale and g.decision.text == "Go to the final session")
	_telemetry(h)
	g.decision.pressed.emit()
	_ending(h, g, false)
	# Before the finale existed the shop opened week 43 here and could save.
	g._start_week()
	var pending: Dictionary = g.save_state()
	g.free()

	g = _game()
	h.assert_true("old slot loads", g.SaveFile.write(PATH, pending) and g.load_game())
	h.assert_true("and keeps its figures", g.cycle.current_week == 43 and g.ledger.cash == pending.ledger.cash)
	_ending(h, g, true)
	g.free()
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return h.end()


# The playtest export has one full row per week, a verdict per hearing and named events.
func _telemetry(h) -> void:
	var weeks := []
	var verdicts := []
	var events := {}
	var sound := true
	for line in FileAccess.get_file_as_string(LOG).split("\n", false):
		var entry = JSON.parse_string(line)
		sound = sound and entry is Dictionary
		if entry.has("snapshot"):
			weeks.append(int(entry.week))
			sound = sound and entry.snapshot.size() == 21
			if entry.outcome:
				verdicts.append([entry.chapter, int(entry.week)])
		else:
			events[entry.event] = true
	DirAccess.remove_absolute(LOG)
	h.assert_true("telemetry rows are whole", sound)
	h.assert_eq("one row per week across chapters", range(1, 43), weeks)
	h.assert_eq("a verdict per hearing", [["ch1", 8], ["ch2", 18], ["ch3", 30], ["ch4", 42]], verdicts)
	h.assert_true("events named", ["paperwork", "negotiation", "upgrade", "mayor"].all(func(id): return events.has(id)))


# Reads or skips every scene and checks that nothing else can run meanwhile.
func _ending(h, g, skipping: bool) -> void:
	h.assert_true("finale opens", g.in_finale and g.finale.current() == "session" and g.talk.visible)
	var week: int = g.cycle.current_week
	var cash: float = g.ledger.cash
	var seen := []
	for step in 200:
		if g.finale.finished():
			break
		var id: String = g.finale.current()
		if seen.is_empty() or seen.back() != id:
			seen.append(id)
			var scene: Dictionary = g.dialogue.get_finale(id)
			h.assert_true(id + " starts at its first line", g.talk.current.line == scene.lines[0].line and g.talk.heading.text == scene.heading)
			g._on_button_pressed()
			g.apply_consequences()
			g._resolve_hearing()
			g.finale.open(g)
			h.assert_true(id + " cannot be left or restarted", g.finale.current() == id and g.talk.current.line == scene.lines[0].line
				and not g.save_game() and not g.load_game() and not g.decision.visible)
		if skipping:
			g.talk.skip.pressed.emit()
		elif g.talk.choices.get_child_count():
			g.talk.choices.get_child(0).pressed.emit()
		else:
			g.talk.advance.pressed.emit()
	h.assert_eq("every scene in order", Player.SCENES, seen)
	h.assert_true("win screen", g.finale.finished() and g.hearing.visible and not g.talk.visible
		and g.decision.visible and not g.decision.disabled and g.decision.text == "Start a new shop")
	h.assert_true("retrospective", g.review.text.contains("out of Chapter 11") and g.review.text.contains("Weeks under the court   42")
		and g.review.text.contains(g._money(g.debt.principal)) and g.review.text.contains("parking garage"))
	h.assert_true("no trading happened", g.cycle.current_week == week and g.ledger.cash == cash and g.in_finale)
	g._on_button_pressed()
	h.assert_true("the shop is not reopened", g.cycle.current_week == week and not g.get_node("VBoxContainer").visible and not g.save_game())
