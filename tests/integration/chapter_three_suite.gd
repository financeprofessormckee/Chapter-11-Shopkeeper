extends RefCounted

const PATH := "user://shopkeep_chapter_three_test.json"
const Chapter := preload("res://scripts/ChapterModel.gd")
const C3 := preload("res://scripts/chapters/Ch3Expansion.gd")


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 308
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


func _days(g) -> void:
	g.paperwork.pressed.emit()
	while not g.cycle.in_planning:
		if g.cycle.current_slot_type() == "Evening" and not g.met_officer:
			g._meet_officer()
		else:
			g.phase_button.pressed.emit()


func _desk(g, maintenance := 60.0, marketing := 90.0, extra := 25.0) -> void:
	g.order.value = maxf(0, ceilf(g.demand.customer_base * 1.1) - g.inventory.stock) * g.order.step
	g.marketing.value = marketing
	g.maintenance.value = maintenance
	g.extra.value = extra


func _week(g) -> void:
	_days(g)
	_desk(g)
	g.phase_button.pressed.emit()


func _to_chapter_three():
	var g = _game()
	while g.chapter.chapter_id != "ch3":
		_week(g)
		if g.hearing.visible:
			g.decision.pressed.emit()
	return g


func run(h) -> Dictionary:
	h.begin("chapter three")
	_rules(h)
	_spine(h)
	var g = _to_chapter_three()
	h.assert_true("reach week 19", g.cycle.current_week == 19 and g.save_game())
	var opening: Dictionary = g.save_state()
	_opening(h, g)
	g.free()
	_desk_controls(h, opening)
	_play(h, opening)
	_over_expansion(h, opening)
	_migration(h, opening)
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return h.end()


# A fresh game holding the first morning of Chapter 3.
func _resume(opening: Dictionary):
	var g = _game()
	g.SaveFile.write(PATH, opening)
	g.load_game()
	return g


func _snap(edge: float) -> Dictionary:
	return {"operating_margin": edge * 0.0001, "missed_this_week": false, "dscr": 1.2 + edge * 0.001,
		"cash": 1500 + edge * 0.01, "capex_tier": 1 + int(edge), "specialty_launched": edge >= 0,
		"reputation": 70 + edge * 0.01, "equipment_durability": 60 + edge * 0.01, "confidence": 50.0}


func _rules(h) -> void:
	for edge in [-1.0, 0.0, 1.0]:
		var history := range(12).map(func(_i): return _snap(edge))
		var score: Dictionary = C3.evaluate(history, _snap(edge))
		for item in score.primary + score.commendations:
			h.assert_eq("%s at %d" % [item.label, edge], edge >= 0, item.met)
	var good := _snap(0)
	var poor := _snap(-1)
	h.assert_true("five good weeks of eight", C3.evaluate([poor, poor, poor, good, good, good, good, good], good).primary[1].met)
	h.assert_false("older weeks drop out", C3.evaluate([good, poor, poor, poor, poor, good, good, good, good], good).primary[1].met)
	var free := _snap(0)
	free.dscr = null
	free.equipment_durability = null
	var score: Dictionary = C3.evaluate([free, free], free)
	h.assert_true("no payments due counts as covered", score.primary[2].met and not score.commendations[2].met)
	var weak := _snap(0)
	weak.dscr = 1.0
	h.assert_false("weeks without a bill do not dilute the average", C3.evaluate([free, free, weak], weak).primary[2].met)
	h.assert_false("no history, no coverage", C3.evaluate([], good).primary[2].met)


func _spine(h) -> void:
	var c := Chapter.new()
	c.start_chapter("ch2", _full(0))
	c.started = 8
	for i in 10:
		c.on_week_end(_full(0))
	h.assert_eq("second hearing passed", "Pass", c.state.outcome.verdict)
	c.resume()
	h.assert_true("handoff to Chapter 3", c.chapter_id == "ch3" and c.started == 18 and c.deadline == 12 and c.history.is_empty())
	for i in 12:
		c.on_week_end(_full(-1))
	h.assert_true("failure extends", c.state.status == "extended" and c.flags.punitive)
	c.resume()
	for i in 6:
		c.on_week_end(_full(0))
	h.assert_true("a short review can be passed", c.state.outcome.verdict == "Pass" and c.state.status == "completed" and not c.flags.punitive)
	c.resume()
	h.assert_true("on to Chapter 4", c.chapter_id == "ch4" and c.state.status == "active" and c.started == 36)


func _full(edge: float) -> Dictionary:
	var row := _snap(edge)
	row.merge({"principal": 20000.0, "supplier_reliability_avg": 50.0, "condition": 50.0, "stockout_week": false,
		"turnover": 1.0, "suppliers_on_credit": 0, "reserve": 0.0})
	if edge >= 0:
		row.operating_margin = 0.1
	return row


func _opening(h, g) -> void:
	h.assert_true("opening scene", g.talk.visible and g.talk.current.line == g.dialogue.get_scene("ch3_opening")[0].line)
	h.assert_true("expansion tab", not g.tabs.is_tab_hidden(g.expansion_tab.get_index()) and g.expansion_tab.text.contains("Renovation"))
	h.assert_true("inspections can happen", g.events.eligible("inspection", {"chapter": g.chapter.chapter_id}))
	var early = _game()
	h.assert_true("hidden before Chapter 3", early.tabs.is_tab_hidden(early.expansion_tab.get_index())
		and not early.upgrade.visible and not early.specialty.get_parent().visible)
	early.free()


func _desk_controls(h, opening: Dictionary) -> void:
	var g = _resume(opening)
	g.ledger.cash = 6000.0
	g.brand.reputation = 50.0
	_days(g)
	h.assert_true("specialty locked below 60", not g.specialty.editable and g.plan_label.text.contains("need reputation 60"))
	h.assert_true("ladder starts at Renovation", g.upgrade.visible and not g.upgrade.disabled and g.upgrade.text.contains("Renovation"))
	_desk(g)
	var before: Dictionary = g.planner.preview(g.ledger.cash, g.debt.quote(g.court.confidence), g._requests(), g.order.step, g._invoices().paid)
	g.upgrade.button_pressed = true
	h.assert_true("plan shows the upgrade", g.plan_label.text.contains("Renovation $2,500.00"))
	var condition: float = g.premises.condition
	g.phase_button.pressed.emit()
	h.assert_close("upgrade paid once", before.reserve - 2500, g.ledger.cash)
	h.assert_true("built after the court's snapshot", g.premises.capex_tier == 1 and g.chapter.history[-1].capex_tier == 0)
	h.assert_close("fresh paint", minf(100, condition + 15), g.premises.condition)
	g.brand.reputation = 65.0
	_days(g)
	h.assert_true("not an operating expense", g.pending.upkeep == 1030.0 and g.pending.net > 0)
	h.assert_true("ledger agrees with the till", is_equal_approx(g.pending.opening_cash + g.pending.cash_change, g.pending.cash)
		and g.pending.adjustment < -1000)
	h.assert_false("upgrade is not repeated", g.upgrade.button_pressed)
	h.assert_true("next rung", g.upgrade.text.contains("Equipment"))
	_desk(g)
	h.assert_true("specialty unlocks at 60", g.specialty.editable)
	g.specialty.value = 20 * g.specialty.step
	var reliability: int = g.suppliers.roster.castellan.reliability
	g.phase_button.pressed.emit()
	h.assert_true("first delivery launches the line", g.inventory.specialty_launched and g.inventory.specialty_stock == 20
		and g.suppliers.roster.castellan.reliability == reliability + 1)
	g.brand.reputation = 40.0
	_days(g)
	var wanted: int = g.pending.specialty_units
	h.assert_true("customers buy it", wanted == roundi(g.pending.customers * g.Demand.SPECIALTY_SHARE) and g.pending.specialty_sold == mini(20, wanted))
	h.assert_true("a launched line survives a dip", g.specialty.editable)
	h.assert_true("market reports it", g.market.text.contains("Specialty stock"))
	g.ledger.cash = 2000.0
	g.Expansion.open_desk(g, g._discretionary())
	h.assert_true("cannot overspend", g.upgrade.disabled and g.upgrade.text.contains("short"))
	g.free()

	g = _resume(opening)
	g.brand.reputation = 80.0
	g.suppliers.roster.castellan.tier = 1
	_days(g)
	_desk(g)
	g.specialty.value = 10 * g.specialty.step
	var cost: float = g.specialty.value
	var staples: float = g.order.value if g.suppliers.roster.hartmann.tier == 0 else 0.0
	var cash: float = g.ledger.cash - g.debt.quote(g.court.confidence).required - 25 - 150 - staples - g._invoices().paid
	g.phase_button.pressed.emit()
	h.assert_true("imports use Castellan's terms", g.suppliers.invoices.any(func(i): return i.id == "castellan" and i.amount == cost and i.due == 22))
	h.assert_close("and leave the till alone", cash, g.ledger.cash)
	g.free()


# Careful growth: one upgrade once it is comfortable, upkeep funded, small imports.
func _play(h, opening: Dictionary) -> void:
	var g = _resume(opening)
	var twin = _resume(opening)
	for week in range(19, 31):
		_days(g)
		_desk(g, 100.0)
		if g.specialty.editable:
			g.specialty.value = maxf(0, 24 - g.inventory.specialty_stock) * g.specialty.step
		if g.premises.capex_tier == 0 and g._discretionary() > 4500: # The price and 2,000 to spare.
			g.upgrade.button_pressed = true
		g.phase_button.pressed.emit()
		if week < 30:
			if g.chapter.elapsed in C3.BEATS or g.chapter.elapsed % 4 == 0:
				h.assert_true("beat or conference after week %d" % g.chapter.elapsed, g.talk.visible)
			h.assert_true("save and load week %d" % (week + 1), g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
	print("Chapter 3 careful run balance: ", _report(g))
	h.assert_true("careful growth passes", g.hearing.visible and g.chapter.state.outcome.verdict == "Pass")
	g.decision.pressed.emit()
	h.assert_true("trading continues", g.cycle.current_week == 31 and g.save_game() and twin.load_game() and g.save_state() == twin.save_state())
	h.assert_true("ladder stays open", g.upgrade.text.contains("Equipment"))
	g.free()
	twin.free()


# Every upgrade as soon as the till allows, with nothing for maintenance or marketing.
func _over_expansion(h, opening: Dictionary) -> void:
	var g = _resume(opening)
	while not g.hearing.visible:
		_days(g)
		_desk(g, 0.0, 0.0)
		g.upgrade.button_pressed = not g.upgrade.disabled
		g.phase_button.pressed.emit()
	print("Chapter 3 over-expansion run balance: ", _report(g))
	h.assert_true("over-expansion fails the hearing", g.chapter.state.outcome.verdict != "Pass")
	g.free()


func _report(g) -> String:
	return "%s tier %d condition %.1f confidence %.1f\n    %s\n    net %s" % [g.chapter.state.outcome, g.premises.capex_tier,
		g.premises.condition, g.chapter.state.confidence, g.chapter.state.primary.map(func(i): return i.label),
		g.chapter.history.map(func(w): return roundi(w.net))]


# Rebuild what v3 wrote and load it.
func _as_v3(data: Dictionary) -> Dictionary:
	data = data.duplicate(true)
	data.version = 3
	data.chapter.flags.erase("finale_pending")
	data.erase("specialty_units")
	data.premises.erase("durability")
	for key in ["specialty_stock", "specialty_value", "specialty_launched"]:
		data.inventory.erase(key)
	for lot in data.inventory.deliveries:
		lot.erase("specialty")
	for key in ["specialty", "capex"]:
		data.prev_plan.erase(key)
	return data


func _migration(h, opening: Dictionary) -> void:
	var g = _game()
	var loaded = _game()
	for i in 3:
		_week(g)
	var early: Dictionary = g.save_state()
	h.assert_true("v3 in Chapter 1", g.SaveFile.write(PATH, _as_v3(early)) and loaded.load_game() and loaded.save_state() == early)
	while g.chapter.chapter_id != "ch2" or not g.hearing.visible:
		_week(g)
		if g.hearing.visible and g.chapter.chapter_id == "ch1":
			g.decision.pressed.emit()
	var finished: Dictionary = g.chapter.serialize()
	var flags: Dictionary = g.debt.serialize()
	g.decision.pressed.emit()
	_week(g)
	var old := _as_v3(g.save_state())
	old.chapter = finished
	h.assert_true("v3 after the second hearing", g.SaveFile.write(PATH, old) and loaded.load_game())
	h.assert_true("Chapter 3 starts from the saved week", loaded.chapter.chapter_id == "ch3" and loaded.chapter.elapsed == 0
		and loaded.chapter.started == 19 and loaded.cycle.current_week == 20 and loaded.debt.probation == flags.probation
		and loaded.ledger.serialize() == g.ledger.serialize())
	_week(loaded)
	h.assert_true("and plays on", loaded.chapter.elapsed == 1 and loaded.save_game() and g.load_game()
		and g.save_state() == loaded.save_state())
	for part in ["premises", "inventory", "prev_plan", "chapter"]:
		var bad: Dictionary = old.duplicate(true)
		bad[part] = {}
		h.assert_true("reject torn v3 " + part, g.SaveFile.write(PATH, bad) and not loaded.load_game())
	var before: Dictionary = loaded.save_state()
	for change in [["premises", "capex_tier", 4], ["premises", "durability", 101.0], ["inventory", "specialty_stock", -1],
			["chapter", "started", 17]]:
		var bad: Dictionary = opening.duplicate(true)
		bad[change[0]][change[1]] = change[2]
		h.assert_true("reject bad " + change[1], g.SaveFile.write(PATH, bad) and not loaded.load_game() and loaded.save_state() == before)
	var cheat: Dictionary = early.duplicate(true)
	cheat.premises.capex_tier = 1
	h.assert_true("no upgrades before Chapter 3", g.SaveFile.write(PATH, cheat) and not loaded.load_game())
	g.free()
	loaded.free()
