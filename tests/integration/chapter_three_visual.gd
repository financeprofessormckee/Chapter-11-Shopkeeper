extends SceneTree

# Graphical check of the Chapter 3 screens. Plays to each one quickly, then checks
# that nothing is clipped and saves a screenshot to tests/results/.
var game
var failed := false


func _initialize() -> void:
	_play.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _shot(label: String, controls: Array) -> void:
	for i in 3:
		await process_frame
	if game.get_node("VBoxContainer").visible:
		controls = controls + [game.get_node("VBoxContainer/Title"), game.tabs]
	for control in controls:
		_check(control.is_visible_in_tree() and root.get_visible_rect().encloses(control.get_global_rect()),
			label + " overflow: " + str(control))
		if control is RichTextLabel:
			_check(control.get_content_height() <= control.size.y, "%s clipped, %d of %d" % [
				label, control.get_content_height(), control.size.y])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tests/results/ch3_" + label + ".png")


func _week(stop_at_desk := false) -> void:
	game.paperwork.pressed.emit()
	while not game.cycle.in_planning:
		game.phase_button.pressed.emit()
	game.order.value = maxf(0, ceilf(game.demand.customer_base * 1.1) - game.inventory.stock) * game.order.step
	game.marketing.value = 90
	game.maintenance.value = 100
	if not stop_at_desk:
		game.phase_button.pressed.emit()


func _play() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.events.rng.seed = 308
	game.chapter.telemetry_path = ""
	while game.chapter.chapter_id != "ch3":
		_week()
		if game.hearing.visible:
			game.decision.pressed.emit()
	await _shot("opening", [game.talk.line, game.talk.advance])
	for i in 2:
		game.talk.advance.pressed.emit()
	await _shot("choices", [game.talk.line] + game.talk.choices.get_children())
	game.talk.close()
	var expansion: int = game.expansion_tab.get_index()
	game.tabs.current_tab = expansion
	await _shot("ladder", [game.expansion_tab])
	game.tabs.current_tab = 3
	await _shot("scorecard", [game.scorecard])
	# The fullest desk: damage, credit, a late invoice, a specialty order and an upgrade.
	game.ledger.cash = 14000.0
	game.brand.reputation = 80.0
	for id in game.suppliers.roster:
		game.suppliers.roster[id].tier = 1
	_week(true)
	game.specialty.value = 24 * game.specialty.step
	game.phase_button.pressed.emit()
	game.talk.close()
	game.events.broken = true
	game.suppliers.invoices.append({"id": "greenfield", "amount": 90000.0, "due": 20, "late": true})
	_week(true)
	game.specialty.value = 24 * game.specialty.step
	game.upgrade.button_pressed = true
	_check(game.upgrade.button_pressed and game.specialty.value > 0, "desk accepts both")
	await _shot("desk", [game.vendor, game.market, game.plan_label, game.specialty, game.extra, game.upgrade, game.rows])
	game.phase_button.pressed.emit()
	game.suppliers.invoices.pop_front()
	game.suppliers.invoices = game.suppliers.invoices.filter(func(i): return i.amount < 5000)
	while game.premises.capex_tier < 3:
		game.ledger.cash = 14000.0
		_week(true)
		game.upgrade.button_pressed = true
		game.phase_button.pressed.emit()
	game.talk.close()
	game.tabs.current_tab = expansion
	await _shot("complete", [game.expansion_tab])
	game.tabs.current_tab = 1
	await _shot("suppliers", [game.supplier_tab])
	while not game.hearing.visible:
		_week()
	await _shot("verdict", [game.talk.line, game.talk.skip])
	game.talk.close()
	await _shot("report", [game.review, game.decision])
	if not failed:
		print("VISUAL PASS")
	quit(1 if failed else 0)
