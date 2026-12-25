extends RefCounted

const PATH := "user://shopkeep_week_loop_test.json"


func _game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = PATH
	g.events.rng.seed = 42
	Engine.get_main_loop().root.add_child(g)
	g.chapter.telemetry_path = ""
	return g


func _close(g) -> void:
	g.paperwork.pressed.emit()
	for i in 15:
		g.phase_button.pressed.emit()


func _settle(g) -> void:
	g.order.value = maxf(0, 312 - g.inventory.stock) * g.order.step
	g.marketing.value = 90
	g.maintenance.value = 60
	g.extra.value = 25
	g.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("week loop")
	var g = _game()
	var other = _game()
	var mayor := 0
	var active := 0
	for week in range(1, 9):
		var row: Dictionary = g.events.history.back()
		h.assert_eq("current result", week, row.week)
		if row.id == "mayor":
			mayor += 1
			h.assert_true("cameo window", week >= 3 and week <= 5)
		elif row.id != "calm":
			active += 1
		if week == 4:
			h.assert_true("mid-run restore", g.save_game() and other.load_game())
		for scene in ([g, other] if week >= 4 else [g]):
			_close(scene)
			h.assert_true("finite books", is_finite(scene.pending.operating_margin) and is_finite(scene.ledger.cash))
			_settle(scene)
			h.assert_eq("one snapshot", week, scene.chapter.history.size())
		if week >= 4:
			h.assert_true("replay week %d" % week, g.save_state() == other.save_state())
	h.assert_true("events and cameo", active > 0 and mayor == 1)
	h.assert_true("hearing pauses", g.hearing.visible and g.events.history.back().week == 8)
	for scene in [g, other]:
		if scene.chapter.state.status != "liquidated":
			scene.decision.pressed.emit()
	h.assert_true("one resume", g.cycle.current_week == 9 and g.events.history.back().week == 9
		and g.events.history.size() == 7 and g.save_state() == other.save_state())
	g.free()
	other.free()
	_transactions(h)
	_effects(h)
	DirAccess.remove_absolute(PATH)
	return h.end()


func _effects(h) -> void:
	for id in ["calm", "festival", "rain", "sale", "utility", "theft", "review", "breakdown"]:
		var g = _game()
		g.events.rng.seed = 308
		_close(g)
		_settle(g)
		var state: Dictionary = g.events.serialize()
		state.history.back().id = id
		state.broken = id == "breakdown"
		g.events.deserialize(state)
		var expected: int = roundi(g.demand.customer_base * {"festival": 1.2, "rain": 0.9, "sale": 0.85}.get(id, 1.0))
		var rep: float = g.brand.reputation
		_close(g)
		h.assert_eq(id + " demand", expected, g.pending.demand_units)
		h.assert_close(id + " expenses", g.prev_plan.other + g.pending.carrying + g.pending.waste
			+ {"utility": 120, "theft": 60}.get(id, 0), g.pending.other)
		if id == "review":
			h.assert_close("review after service", rep + 0.9 + 0.5 + 4, g.brand.reputation)
		if id == "breakdown":
			h.assert_true("unrepaired restricts service", g.pending.unserved > 0)
			_settle(g)
			h.assert_true("penalty persists", g.events.broken)
		g.free()


func _transactions(h) -> void:
	var g = _game()
	g.events.rng.seed = 308
	_close(g)
	_settle(g)
	var legacy: Dictionary = g.save_state()
	legacy.erase("events")
	legacy.version = 1
	h.assert_true("legacy migration", g.SaveFile.write(PATH, legacy) and g.load_game()
		and g.events.history.back().id == "calm" and g.inventory.serialize() == legacy.inventory)
	var before: Dictionary = g.save_state()
	for bad in [{"rng_state": "12x"}, {"history": []},
			{"history": [{"week": 2, "id": "unknown", "adverse": false}]}]:
		var data: Dictionary = before.duplicate(true)
		data.events.merge(bad, true)
		h.assert_true("reject corrupt event", g.SaveFile.write(PATH, data) and not g.load_game()
			and before == g.save_state())
	g.events.history.back().id = "bulk"
	g.events.broken = true
	h.assert_true("save offer and damage", g.save_game())
	h.assert_true("restore offer and damage", g.load_game() and g.events.effects.order == 0.75 and g.events.broken)
	var cash: float = g.ledger.cash
	g.repair.pressed.emit()
	g.repair.pressed.emit()
	h.assert_close("immediate single charge", cash - 200, g.ledger.cash)
	h.assert_true("repair without slot", g.cycle.slots_used == 0 and g.save_game() and g.load_game())
	var other = _game()
	other.SaveFile.write(PATH, before)
	other.load_game()
	_close(g)
	_close(other)
	h.assert_close("repair cash once", other.ledger.cash - 200, g.ledger.cash)
	h.assert_close("repair expense once", other.pending.net - 200, g.pending.net)
	var unit := snappedf(5.0 * g.suppliers.quote("hartmann").unit_cost_mult * 0.75, 0.01)
	h.assert_close("offer quote", unit, g.order.step)
	g.order.value = 40 * unit
	h.assert_close("funded lot", 40 * unit, g.order.value)
	var value: float = g.inventory.stock_value
	var reserve: float = g.ledger.cash - g.debt.quote(g.court.confidence).required - g.order.value - g.marketing.value - g.maintenance.value - g.extra.value
	g.phase_button.pressed.emit()
	h.assert_close("discounted payment", reserve, g.ledger.cash)
	h.assert_close("discounted valuation", value + unit * 40, g.inventory.stock_value)
	h.assert_close("offer expires", 1.0, g.events.effects.order)
	g.free()
	other.free()
