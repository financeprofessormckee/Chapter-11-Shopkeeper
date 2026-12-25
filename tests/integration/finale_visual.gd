extends SceneTree

# Graphical check of the ending. Plays a careful campaign quickly, reads every
# finale line in the real window, and saves screenshots to tests/results/.
var game
var failed := false
var player := preload("res://tests/balance/strategies.gd").new()


func _initialize() -> void:
	_play.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _fits(label: String, controls: Array) -> void:
	for i in 2:
		await process_frame
	for control in controls:
		_check(control.is_visible_in_tree() and root.get_visible_rect().encloses(control.get_global_rect()),
			label + " overflow: " + str(control))
		if control is RichTextLabel:
			_check(control.get_content_height() <= control.size.y, "%s clipped, %d of %d" % [
				label, control.get_content_height(), control.size.y])


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tests/results/finale_" + label + ".png")


func _week() -> void:
	while not game.cycle.in_planning:
		if game.cycle.is_week_complete() or not player.act("Diligent", game):
			game.phase_button.pressed.emit()
	player.plan("Diligent", game)
	if game.chapter.chapter_id == "ch4":
		game.extra.value = 300
	game.phase_button.pressed.emit()


func _play() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.save_path = "res://tests/results/finale_unused.json"
	game.events.rng.seed = 308
	game.chapter.telemetry_path = ""
	while not game.chapter.flags.finale_pending:
		_week()
		if game.hearing.visible and not game.chapter.flags.finale_pending:
			game.decision.pressed.emit()
	game.talk.close()
	await _fits("report", [game.review, game.decision])
	await _shot("report")
	game.decision.pressed.emit()
	var shown := ""
	while not game.finale.finished():
		var id: String = game.finale.current()
		var asking: bool = game.talk.choices.get_child_count() > 0
		await _fits(id, [game.talk.heading, game.talk.line] + (game.talk.choices.get_children() if asking else [game.talk.advance]))
		if id != shown or asking:
			await _shot(id + ("_choice" if asking else ""))
			shown = id
		if asking:
			game.talk.choices.get_child(2).pressed.emit()
		else:
			game.talk.advance.pressed.emit()
	await _fits("win", [game.review, game.decision])
	_check(root.gui_get_focus_owner() == game.decision, "win screen focus")
	await _shot("win")
	game.decision.pressed.emit()
	await scene_changed
	game = current_scene
	_check(game.cycle.current_week == 1 and not game.in_finale and game.finale.at == -1, "new shop")
	if not failed:
		print("VISUAL PASS")
	quit(1 if failed else 0)
