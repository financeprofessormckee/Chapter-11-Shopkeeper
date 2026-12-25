extends SceneTree

# Independent runtime gate. Exercise the configured scene through GUI hit testing.
var game
var failed := false
var cameos := 0


func _initialize() -> void:
	_play.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
		quit(1) # Later steps depend on this one.


func _click(control: Control, fraction := 0.5, dismiss := true) -> void:
	# The Mayor's scene opens over the dashboard, so finish it first as a player would.
	if dismiss and game.talk.visible and game.talk.shade.visible and not game.talk.is_ancestor_of(control):
		cameos += 1
		await _layout("mayor", [game.talk.line, game.talk.advance])
		await _click(game.talk.skip)
	await process_frame
	await process_frame
	var rect := control.get_global_rect()
	var point := rect.position + rect.size * Vector2(fraction, 0.5)
	_check(control.is_visible_in_tree() and root.get_visible_rect().has_point(point), "hidden " + control.name)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _close(slots := 15) -> void:
	for i in range(slots):
		await _click(game.phase_button)
	_check(game.phase_button.text == "Close the Books", "close button")
	await _click(game.phase_button)
	_check(game.cycle.in_planning, "planning")
	print("W", game.cycle.current_week, " ", game.market.text, " revenue=", game.pending.revenue,
		" cash=", game.rows.get_child(-1).text)


func _layout(label: String, controls: Array) -> void:
	await process_frame
	await process_frame
	for control in controls:
		_check(control.is_visible_in_tree() and root.get_visible_rect().encloses(
			control.get_global_rect()), label + " overflow: " + control.name)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tests/results/" + label + ".png")


func _fits(label: String) -> void:
	_check(game.talk.line.get_content_height() <= game.talk.line.size.y, label + " line clipped")


# Try to finish the morning from behind an open scene.
func _reaches_dashboard() -> bool:
	var before: Dictionary = {"slots": game.cycle.slots_used, "entry": game.talk.current}
	await _click(game.phase_button, 0.5, false)
	for i in range(12):
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_TAB
			event.pressed = down
			root.push_input(event, true)
		await process_frame
		var owner := root.gui_get_focus_owner()
		if owner != null and not game.talk.is_ancestor_of(owner):
			return true
	return before != {"slots": game.cycle.slots_used, "entry": game.talk.current}


# Every written line must fit the box, whichever visit or verdict shows it.
func _all_lines_fit() -> void:
	var pending := []
	for file in DirAccess.get_files_at(game.dialogue.DATA):
		pending.append(game.dialogue._load(file.get_basename()))
	while not pending.is_empty():
		var value = pending.pop_back()
		if value is Dictionary:
			pending.append_array(value.values())
		elif value is Array:
			pending.append_array(value)
		elif value is String and value.length() > 180:
			game.talk.play([{"speaker": "Ms. Vasquez", "line": value}])
			await process_frame
			await process_frame
			_fits(value.left(40))
	game.talk.close()


func _play() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.save_path = "res://tests/results/click_save.json"
	game.events.rng.seed = 308 # Only the Mayor calls before the hearing.
	DirAccess.make_dir_recursive_absolute(game.save_path.get_base_dir())
	game.chapter.telemetry_path = "res://tests/results/hearing.ndjson"
	FileAccess.open(game.chapter.telemetry_path, FileAccess.WRITE).close()
	await _layout("opening", [game.talk.speaker, game.talk.line, game.talk.advance, game.talk.skip])
	_check(not await _reaches_dashboard(), "scene lets clicks or keys through")
	for i in range(3):
		await _click(game.talk.advance)
	await _layout("choices", [game.talk.line] + game.talk.choices.get_children())
	await _click(game.talk.choices.get_child(0))
	for i in range(3):
		_fits("reply")
		await _click(game.talk.advance)
	_check(not game.talk.visible and game.cycle.slots_used == 0, "opening finished")
	await _layout("morning", [game.meet, game.buy, game.rush_vendor, game.paperwork])
	await _close()
	await _layout("quote", [game.vendor, game.plan_label, game.extra])
	_check(game.pending.cash == 3270.0 and game.rows.get_child(-1).text == "$3,020.00", "baseline")
	await _click(game.price, 0.39)
	_check(game.price.value > 10, "price changed")
	await _click(game.phase_button)
	_check(game.inventory.stock == 240, "arrival")
	await _click(game.save_button)
	_check(game.save_status.text == "Saved week 2", "week 2 saved")
	await _layout("saved", [game.save_status, game.save_button, game.load_button, game.phase_button])
	var saved: Dictionary = game.save_state()
	await _click(game.buy)
	_check(game.save_button.disabled, "save disabled after purchase")
	await _click(game.load_button)
	_check(game.save_status.text == "Loaded week 2" and game.save_state() == saved, "week 2 restored")
	_check(game.summary_label.text.begins_with("Week 1 "), "settled statement restored")
	await _close()
	_check(game.pending.cash < 3440, "a higher price loses sales")
	var previous_revenue: float = game.pending.revenue
	var carried: int = game.pending.ending_stock
	await _click(game.order, 0.001)
	_check(game.order.value == 0, "empty order")
	await _click(game.phase_button)
	await _close()
	_check(game.pending.stockout_week and game.pending.revenue < previous_revenue, "starved")
	_check(game.pending.units_sold == carried and game.inventory.stock == 0, "sold carryover")
	_check(is_equal_approx(game.pending.revenue, carried * game.inventory.price), "carryover revenue")
	await _click(game.phase_button)
	await _click(game.buy)
	await _click(game.serve)
	_check(game.inventory.stock == 40 and game.service_units == 1, "slot actions")
	await _close(13)
	var condition: float = game.premises.condition
	await _click(game.maintenance, 0.999)
	_check(game.premises.condition == condition, "no early repairs")
	await _click(game.phase_button)
	_check(game.ledger.cash < 1, "allocated available cash")
	await _click(game.paperwork)
	_check(game.filed, "filed")
	await _click(game.sale)
	_check(game.inventory.price == 8.0, "sale active")
	await _close(13)
	_check(game.premises.condition == condition + 2.5, "maintenance applied next week")
	await _layout("planning", [game.vendor, game.plan_label, game.extra, game.rows])
	_check(not game.order.editable and game.order.value == 0, "unfunded order disabled")
	_check(game.pending.price_tolerance_mult == game.brand.tolerance(), "brand updated")
	var before: float = game.court.confidence
	var rate: float = game.debt.rate(before)
	await _click(game.phase_button)
	print(game.standing.text)
	_check(game.last_payment.missed and game.standing.text.contains("Missed payment"), "visible miss")
	_check(game.court.confidence < before and game.debt.rate(game.court.confidence) > rate, "repriced")
	var bar: TabBar = game.tabs.get_tab_bar()
	for index in [1, 2, 3]:
		await _click(bar, bar.get_tab_rect(index).get_center().x / bar.size.x)
		_check(game.tabs.current_tab == index, "directory navigation")
		var panel: RichTextLabel = game.tabs.get_tab_control(index)
		await _layout(panel.name, [panel])
		_check(panel.get_content_height() <= panel.size.y, panel.name + " clipped")
	await _click(game.meet)
	_check(game.meet.get_popup().visible, "supplier menu")
	game.meet.get_popup().hide()
	await _click(game.phase_button)
	await _click(game.phase_button)
	await _click(game.officer)
	_check(game.met_officer and game.cycle.current_day == 2, "officer action")
	await _layout("tip", [game.talk.line, game.talk.advance, game.phase_button])
	_check(not game.talk.shade.visible, "tip leaves dashboard live")
	_fits("tip")
	await _click(game.talk.advance)
	_check(not game.talk.visible, "tip closed")
	await _close(12)
	_check(game.tabs.current_tab == 0, "return to planning")
	await _click(game.vendor)
	_check(game.vendor.get_popup().visible, "order choices")
	game.vendor.get_popup().hide()
	_check(game.scorecard.text.contains("At risk"), "chapter warning")
	await _click(game.phase_button)
	for week in [7, 8]:
		await _close()
		await _click(game.phase_button)
	await _layout("verdict", [game.talk.speaker, game.talk.line, game.talk.advance])
	_fits("verdict")
	await _click(game.talk.skip)
	_check(root.gui_get_focus_owner() == game.decision, "focus returns to the hearing")
	await _layout("hearing", [game.review, game.decision])
	_check(game.review.get_content_height() <= game.review.size.y, "hearing clipped")
	_check(game.review.text.contains("liquidation"), "liquidation verdict")
	var weeks := 0
	for line in FileAccess.get_file_as_string(game.chapter.telemetry_path).split("\n", false):
		var entry = JSON.parse_string(line)
		_check(entry is Dictionary, "invalid telemetry")
		if entry.has("snapshot"):
			weeks += 1
			_check(entry.week == weeks and entry.snapshot.size() == 21, "weekly telemetry")
	_check(weeks == 8, "one entry per week")
	await _click(game.decision)
	await process_frame
	game = current_scene
	_check(game.cycle.current_week == 1 and game.ledger.cash == game.START_CASH
		and game.chapter.history.is_empty() and not game.hearing.visible
		and not game.debt.probation and game.court.confidence == 40, "fresh restart")
	_check(cameos == 1, "one Mayor scene")
	await _all_lines_fit()
	if not failed:
		print("CLICK PASS")
	quit(1 if failed else 0)
