extends SceneTree

# Graphical check of the Chapter 2 screens. Plays to each one quickly, then checks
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
	root.get_texture().get_image().save_png("res://tests/results/ch2_" + label + ".png")


func _week(stop_at_desk := false) -> void:
	game.paperwork.pressed.emit()
	while not game.cycle.in_planning:
		game.phase_button.pressed.emit()
	game.order.value = maxf(0, 312 - game.inventory.stock) * game.order.step
	game.marketing.value = 90
	game.maintenance.value = 60
	if not stop_at_desk:
		game.phase_button.pressed.emit()


func _play() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.events.rng.seed = 308
	game.chapter.telemetry_path = ""
	for i in 8:
		_week()
	game.decision.pressed.emit()
	await _shot("opening", [game.talk.line, game.talk.advance])
	game.talk.close()
	_check(root.gui_get_focus_owner() == game.phase_button, "focus returns to the week")
	game.tabs.current_tab = 3
	await _shot("scorecard", [game.scorecard])
	for id in game.suppliers.roster:
		game.suppliers.roster[id].reliability = 60
	game.phase_button.pressed.emit()
	await _shot("afternoon", [game.negotiate, game.serve, game.sale])
	game._negotiate(0)
	_check(game.suppliers.roster.hartmann.tier == 1, "credit granted")
	await _shot("credit", [game.talk.line, game.talk.advance])
	for i in 3:
		_week()
	_check(game.suppliers.invoices.size() == 3, "three open invoices")
	game.talk.close()
	game.suppliers.invoices[0].amount = 90000.0
	_week()
	game.talk.close()
	_check(game.suppliers.overdue("hartmann"), "late invoice")
	game.tabs.current_tab = 1
	await _shot("suppliers", [game.supplier_tab])
	game.tabs.current_tab = 2
	await _shot("neighbors", [game.npc_tab])
	_week(true)
	await _shot("desk", [game.vendor, game.plan_label, game.extra, game.rows])
	game.phase_button.pressed.emit()
	while not game.hearing.visible:
		game.ledger.cash = -900.0
		_week()
	await _shot("insolvent", [game.talk.line, game.talk.skip])
	game.talk.close()
	await _shot("report", [game.review, game.decision])
	if not failed:
		print("VISUAL PASS")
	quit(1 if failed else 0)
