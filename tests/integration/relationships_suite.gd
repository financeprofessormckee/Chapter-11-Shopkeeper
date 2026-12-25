extends RefCounted


func _close(game) -> void:
	for i in range(16):
		if game.cycle.in_planning:
			break
		game.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("relationships")
	var g = load("res://main.tscn").instantiate()
	g.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(g)
	h.assert_eq("default", 0, g.vendor.selected)
	h.assert_false("no hidden directory entry", g.npc_tab.text.contains("Walter"))
	h.assert_eq("visible menu", 8, g.visit.get_popup().item_count)
	g.meet.get_popup().index_pressed.emit(1)
	h.assert_eq("meeting slot", "Afternoon", g.cycle.current_slot_type())
	g.phase_button.pressed.emit()
	g.visit.get_popup().index_pressed.emit(g.people.directory().keys().find("greenfield"))
	h.assert_eq("visit slot", 2, g.cycle.current_day)
	h.assert_eq("affection", 5, g.people.npcs.greenfield.affection)
	h.assert_eq("commercial only", 52, g.suppliers.quote("greenfield").reliability)
	g._meet_supplier(1)
	h.assert_eq("repeat rejected", "Morning", g.cycle.current_slot_type())
	g.rush_vendor.select(1)
	g.rush_vendor.item_selected.emit(1)
	g.buy.pressed.emit()
	h.assert_close("rush premium", 3000 - 40 * 4.98 * 1.4, g.ledger.cash)
	h.assert_eq("rush account", 49, g.suppliers.quote("greenfield").reliability)
	h.assert_eq("independent selection", 0, g.vendor.selected)
	g.phase_button.pressed.emit()
	g.officer.pressed.emit()
	h.assert_eq("evening spent", 3, g.cycle.current_day)
	g.phase_button.pressed.emit()
	g.phase_button.pressed.emit()
	g.officer.pressed.emit()
	h.assert_eq("second meeting blocked", "Evening", g.cycle.current_slot_type())
	g.suppliers.roster.greenfield.reliability = 29
	_close(g)
	g.vendor.select(1)
	g.vendor.item_selected.emit(1)
	g.order.value = 52.1
	h.assert_true("delay visible", g.plan_label.text.contains("Arrives week 3"))
	h.assert_true("quote", g.plan_label.text.contains("10 units × $5.21 = $52.10"))
	var before: float = g.ledger.cash
	var stock: int = g.inventory.stock
	g.phase_button.pressed.emit()
	h.assert_close("charged once", before - 250 - 52.1, g.ledger.cash)
	h.assert_close("meeting applied", 0.5, g.last_standing.sources.meeting)
	h.assert_false("meeting reset", g.met_officer)
	h.assert_eq("delay despite gain", stock, g.inventory.stock)
	h.assert_eq("gain", 30, g.suppliers.quote("greenfield").reliability)
	_close(g)
	h.assert_eq("remembered", 1, g.vendor.selected)
	g.vendor.select(0)
	g.vendor.item_selected.emit(0)
	g.order.value = 50
	var value: float = g.inventory.stock_value
	stock = g.inventory.stock
	g.phase_button.pressed.emit()
	h.assert_eq("two lots", stock + 20, g.inventory.stock)
	h.assert_close("combined value", value + 102.1, g.inventory.stock_value)
	h.assert_close("no carryover", 0, g.last_standing.sources.meeting)
	var payment := {"required": 250, "extra": 25, "missed": false}
	var standing: Dictionary = g.court.update_week(payment, true, 0.1, 100, 1, true)
	h.assert_close("weekly cap", 4, standing.delta)
	g.free()
	return h.end()
