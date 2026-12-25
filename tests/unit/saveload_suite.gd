extends RefCounted

const PATH := "res://tests/results/unit_save.json"


func _game():
	var game = load("res://main.tscn").instantiate()
	game.save_path = PATH
	game.events.rng.seed = 308 # Quiet economic baseline through the first hearing.
	Engine.get_main_loop().root.add_child(game)
	return game


func _week(game) -> void:
	for i in range(16):
		game.phase_button.pressed.emit()
	game.order.value = (312 - game.inventory.stock) * game.order.step
	game.marketing.value = 90
	game.maintenance.value = 60
	game.extra.value = 25
	if game.cycle.current_week == 8:
		for supplier in game.suppliers.roster.values():
			supplier.reliability = 35
	game.phase_button.pressed.emit()


func run(h) -> Dictionary:
	h.begin("saveload")
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var game = _game()
	var other = _game()
	h.assert_true("no slot", game.load_button.disabled and not game.load_game())
	var opening: Dictionary = game.save_state()
	var legacy: Dictionary = opening.duplicate(true)
	legacy.erase("events")
	legacy.version = 1
	h.assert_true("v1 opening slot", game.SaveFile.write(PATH, legacy) and other.load_game()
		and other.events.effects == other.events.neutral_effects() and other.inventory.stock == game.inventory.stock)
	h.assert_true("first morning", game.save_game())
	var original := FileAccess.get_file_as_string(PATH)
	var blocked := PATH + ".tmp"
	if DirAccess.make_dir_absolute(blocked) == OK:
		game.rush_vendor.select(1)
		h.assert_false("blocked overwrite", game.save_game())
		h.assert_eq("slot intact", original, FileAccess.get_file_as_string(PATH))
		DirAccess.remove_absolute(blocked)
	else:
		h.assert_true("set up blocked overwrite", false)
	game.paperwork.pressed.emit()
	h.assert_false("after action", game.save_game())
	for i in range(15):
		game.phase_button.pressed.emit()
	h.assert_true("planning", game.cycle.in_planning and not game.save_game())
	h.assert_true("load from desk", game.load_game())
	h.assert_true("fresh state", game.save_state() == opening and not game.filed and game.pending.is_empty())
	game.rush_vendor.select(1)
	game.vendor.select(1)
	game.people.apply_visit("sam")
	game.chapter.record_event("paperwork")
	for i in range(3):
		_week(game)
	game.inventory.place_order(100, 1.0, false)
	game.suppliers.invoices.append({"id": "hartmann", "amount": 10.0, "due": 5, "late": false})
	var saved: Dictionary = game.save_state()
	h.assert_true("replace slot", game.save_game())
	h.assert_true("mid chapter", other.load_game())
	for id in game._models():
		h.assert_true("JSON round trip " + id, saved[id] == other._models()[id].serialize())
	h.assert_true("all state", saved == other.save_state())
	h.assert_true("integer records", other.inventory.deliveries[0].units is int
		and other.suppliers.invoices[0].due is int and other.chapter.event_counts.paperwork is int
		and other.chapter.history[0].payment_streak is int and other.people.npcs.sam.visits is int)
	h.assert_true("prior statement", game.summary_label.text == other.summary_label.text
		and game.rows.get_child(-1).text == other.rows.get_child(-1).text)
	var invalid = _game()
	h.assert_true("load before invalid files", invalid.load_game())
	_bad_files(h, invalid)
	invalid.free()
	for i in range(5):
		_week(game)
		_week(other)
		h.assert_true("deterministic week %d" % (4 + i), game.save_state() == other.save_state())
	h.assert_true("hearing locked", game.hearing.visible and not game.save_game() and not game.load_game())
	game.decision.pressed.emit()
	other.free()
	other = _game()
	h.assert_true("probation save", game.debt.probation and game.save_game())
	h.assert_true("probation restore", other.load_game() and game.save_state() == other.save_state())
	h.assert_true("resume once", other.cycle.current_week == 9 and not other.hearing.visible)
	for i in range(2):
		for j in range(17):
			for scene in [game, other]:
				scene.phase_button.pressed.emit()
		h.assert_true("post-hearing week %d" % (9 + i), game.save_state() == other.save_state())
		h.assert_close("probation service", 312.5, other.last_payment.required)
	game.debt.principal = 0.0
	for i in range(3):
		_week(game)
	h.assert_true("capped ledger save", game.ledger.cash_history.size() == 12 and game.save_game())
	h.assert_true("capped ledger load", other.load_game() and other.save_state() == game.save_state())
	game.free()
	other.free()
	return h.end()


func _bad_files(h, game) -> void:
	game.buy.pressed.emit()
	var before: Dictionary = game.save_state()
	var wrong: Dictionary = before.duplicate(true)
	wrong.version = 6
	var corrupt: Dictionary = before.duplicate(true)
	corrupt.suppliers.roster.hartmann.tier = 9
	var fractional: Dictionary = before.duplicate(true)
	fractional.inventory.deliveries[0].weeks = 1.5
	for text in ["{", "[]", "{\"version\":1}", JSON.stringify(wrong), JSON.stringify(corrupt),
			JSON.stringify(fractional)]:
		var file := FileAccess.open(PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		h.assert_false("reject invalid file", game.load_game())
		h.assert_true("no partial restore", before == game.save_state() and game.cycle.slots_used == 1)
	game.save_path = PATH + "/missing/slot.json"
	h.assert_false("write error", game.SaveFile.write(game.save_path, before))
	game.save_path = PATH
