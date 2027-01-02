extends SceneTree

# Graphical check of the Offers tab. Shows every offer with the fullest list of terms in
# force, checks that nothing is clipped and saves screenshots to tests/results/.
const Model := preload("res://scripts/OffersModel.gd")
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
	for control in controls:
		_check(control.is_visible_in_tree() and root.get_visible_rect().encloses(control.get_global_rect()),
			label + " overflow: " + str(control))
		if control is RichTextLabel:
			_check(control.get_content_height() <= control.size.y, "%s clipped, %d of %d" % [
				label, control.get_content_height(), control.size.y])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tests/results/offers_" + label + ".png")


func _play() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.events.rng.seed = 308
	game.chapter.telemetry_path = ""
	var player := preload("res://tests/balance/offers_player.gd").new()
	var panel: Control = game.tabs.get_node("Offers")
	var tab: int = panel.get_index()
	_check(game.tabs.is_tab_hidden(tab), "no tab before the first offer")
	var plan := {"truck": "b", "noon": "a", "schedule": "a", "shelf": "b", "book": "a", "backroom": "a", "savings": "b"}
	while not game.in_finale and game.offers.current.get("id") != "supper":
		if game.offers.current.get("week") == game.cycle.current_week:
			var id: String = game.offers.current.id
			_check(game.talk.visible, id + " is announced")
			while game.talk.current.line != game.dialogue.get_scene("offer_" + id)[0].line:
				if game.talk.choices.get_child_count():
					game.talk.choices.get_children().back().pressed.emit()
				else:
					game.talk.advance.pressed.emit()
			await _shot(id + "_scene", [game.talk.line, game.talk.advance])
			game.talk.close()
			_check(game.tabs.current_tab == tab and not game.tabs.is_tab_hidden(tab), id + " opens its tab")
			await _shot(id, [panel.get_node("Text"), panel.get_node("Standing")] + panel.get_node("Answers").get_children())
			# This check is about the screens, so money never decides the answer.
			game.ledger.cash = maxf(game.ledger.cash, 6000.0)
			game._answer(plan[id])
			_check(game.offers.answers.get(id) == plan[id], id + " taken")
			await _shot(id + "_reply", [game.talk.line, game.talk.advance, game.phase_button])
		player.week(game, {})
		if game.hearing.visible:
			game.talk.close()
			game.decision.pressed.emit()
	game.talk.close()
	await _shot("supper", [panel.get_node("Text"), panel.get_node("Standing")] + panel.get_node("Answers").get_children())
	game._answer("a")
	for i in 2:
		player.week(game, {})
	game.talk.close()
	# The fullest desk of the week before the supper.
	while not game.cycle.in_planning:
		game.phase_button.pressed.emit()
	game.specialty.value = 24 * game.specialty.step
	_check(game.plan_label.text.contains("Promised next week"), "the supper is on the desk")
	await _shot("desk", [game.vendor, game.market, game.plan_label, game.specialty, game.extra, game.rows])
	while not game.hearing.visible:
		player.week(game, {})
	game.talk.close()
	game.review.text = preload("res://scripts/FinalePlayer.gd").summary(game)
	await _shot("closing", [game.decision])
	if not failed:
		print("VISUAL PASS")
	quit(1 if failed else 0)
