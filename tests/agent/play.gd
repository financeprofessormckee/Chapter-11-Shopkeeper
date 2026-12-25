extends SceneTree

# Lets an agent play the real game as text, one call at a time. It reads only controls
# that are visible on screen and works only by operating them, so it knows what a player
# would know. Each call replays the campaign's journal from its seed, runs the new
# commands, prints the screen and adds the commands to the journal. No save is used.
# ../scripts/play.sh is the way to run it.
#   -- --name=ada --new --seed=61      begin a campaign
#   -- --name=ada "press Continue"     play on, one argument per command
#   -- --name=ada --replay             play the journal again and compare with the last call

const HELP := """Commands: look | tab <name> | press <number or button text>
menu <M number or menu text> (lists it) | pick <M number or menu text> = <option text> | set <slider name> <number>"""

var game: Control
var numbered := {}
var menus := {}
var sliders := {}
var _lines: PackedStringArray
var _number := 0
var _menu_number := 0
var _slider_number := 0
var _note := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := {}
	var commands: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--"):
			options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
		else:
			commands.append(argument)
	var name: String = options.get("--name", "player")
	var base := "user://agent_%s" % name
	var journal_path := base + "_journal.ndjson"
	var exists := FileAccess.file_exists(journal_path)
	if options.has("--new"):
		if exists:
			print("@@There is already a campaign called %s." % name)
			quit(1)
			return
		var file := FileAccess.open(journal_path, FileAccess.WRITE)
		file.store_line(JSON.stringify({"seed": options.get("--seed", "1").to_int()}))
		file.close()
	elif not exists:
		print("@@There is no campaign called %s." % name)
		quit(1)
		return
	var journal := FileAccess.get_file_as_string(journal_path).strip_edges().split("\n")
	var game_seed := int(JSON.parse_string(journal[0]).seed)
	await _start(base, game_seed)
	for line in journal.slice(1):
		var batch: Array = JSON.parse_string(line).commands
		for i in batch.size():
			var refused := await _do(str(batch[i]), i == 0)
			if refused != "":
				print("@@The journal no longer replays: %s (%s)." % [batch[i], refused])
				quit(1)
				return
	if options.has("--replay"):
		var before := FileAccess.get_file_as_string(base + "_state.txt").strip_edges()
		var same := before == _state()
		print("@@REPLAY %s: %s" % ["PASS" if same else "FAIL", game.date_label.text])
		quit(int(not same))
		return
	_before_date = game.date_label.text
	_before_scene = _scene_open()
	_note = "" # A menu listed by an earlier call is not on this screen.
	_render()
	var done: Array[String] = []
	for i in commands.size():
		var result := await _do(commands[i], i == 0)
		if result != "":
			_note = "Refused: %s (%s). Later commands in this call did not run." % [commands[i], result]
			break
		done.append(commands[i])
		var stop := _stopped()
		if stop != "" and i < commands.size() - 1:
			_note = stop + " Later commands in this call did not run."
			break
	if not done.is_empty():
		var file := FileAccess.open(journal_path, FileAccess.READ_WRITE)
		file.seek_end()
		file.store_line(JSON.stringify({"date": game.date_label.text, "commands": done}))
		file.close()
	var state := FileAccess.open(base + "_state.txt", FileAccess.WRITE)
	state.store_string(_state())
	state.close()
	print("@@" + _render(true))
	quit(0)


func _start(base: String, game_seed: int) -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	game.events.rng.seed = game_seed
	game.save_path = base + "_ingame_save.json"
	game.chapter.telemetry_path = base + "_telemetry.ndjson"
	FileAccess.open(game.chapter.telemetry_path, FileAccess.WRITE).close()
	for control in [game.save_button, game.load_button, game.save_status]:
		control.hide()
	await process_frame
	await process_frame
	_before_date = game.date_label.text
	_before_scene = _scene_open()


var _before_date := ""
var _before_scene := false


func _state() -> String:
	return JSON.stringify(game.save_state()).sha256_text()


func _week(date: String) -> String:
	return date.get_slice("—", 0).strip_edges()


func _scene_open() -> bool:
	return game.talk.visible and game.talk.shade.visible


# Why a batch should stop: a new week or a scene that covers the dashboard.
func _stopped() -> String:
	var reason := ""
	if _week(game.date_label.text) != _week(_before_date):
		reason = "A new week began."
	elif _scene_open() and not _before_scene:
		reason = "A scene opened."
	_before_date = game.date_label.text
	_before_scene = _scene_open()
	return reason


# Runs one command. Returns "" when it ran, otherwise why it was refused.
func _do(command: String, numbers_ok: bool) -> String:
	_render()
	var verb := command.get_slice(" ", 0).to_lower()
	var rest := command.substr(verb.length()).strip_edges()
	match verb:
		"look":
			return ""
		"tab":
			if _scene_open():
				return "a scene covers the dashboard"
			var tabs: TabContainer = game.tabs
			for i in tabs.get_tab_count():
				if tabs.get_tab_title(i).to_lower().contains(rest.to_lower()):
					tabs.current_tab = i
					await _frames()
					return ""
			return "no such tab"
		"press":
			var button: BaseButton = null
			if rest.is_valid_int():
				if not numbers_ok:
					return "a number is good only as the first command of a call"
				button = numbered.get(rest.to_int())
			else:
				button = _find_button(rest)
			if button == null:
				return "no such button on screen"
			if button.disabled:
				return "that button is unavailable"
			await _click(button)
			return ""
		"menu":
			var menu: Button = _find_menu(rest)
			if menu == null:
				return "no such menu on screen"
			_note = _list(menu)
			return ""
		"pick":
			if not rest.contains("="):
				return "write pick <menu> = <option>"
			var menu: Button = _find_menu(rest.get_slice("=", 0).strip_edges())
			if menu == null:
				return "no such menu on screen"
			if menu.disabled:
				return "that menu is unavailable"
			var wanted := rest.get_slice("=", 1).strip_edges().to_lower()
			var popup: PopupMenu = menu.get_popup()
			for i in popup.item_count:
				if popup.get_item_text(i).to_lower().contains(wanted):
					if popup.is_item_disabled(i):
						return "that option is unavailable"
					if menu is OptionButton:
						menu.select(i)
						menu.item_selected.emit(i)
					else:
						popup.index_pressed.emit(i)
					await _frames()
					return ""
			return "no such option"
		"set":
			var cut := rest.rfind(" ")
			if cut < 0 or not rest.substr(cut + 1).is_valid_float():
				return "write set <slider name> <number>"
			var slider: HSlider = _find_slider(rest.substr(0, cut).strip_edges())
			if slider == null:
				return "no such slider on screen"
			if not slider.editable:
				return "that slider is unavailable"
			slider.value = rest.substr(cut + 1).to_float()
			await _frames()
			return ""
	return "unknown command. " + HELP


func _frames() -> void:
	await process_frame
	await process_frame


# A real click through hit testing, as tests/integration/click_through.gd does it.
func _click(control: Control) -> void:
	await _frames()
	var rect := control.get_global_rect()
	var point := rect.position + rect.size * 0.5
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
	await _frames()


func _find_button(text: String) -> BaseButton:
	var wanted := text.to_lower()
	var partial: BaseButton = null
	for n in numbered:
		var button: BaseButton = numbered[n]
		var label := _button_text(button).to_lower()
		if label == wanted:
			return button
		if partial == null and label.contains(wanted):
			partial = button
	return partial


func _find_menu(text: String) -> Button:
	var wanted := text.to_lower().trim_prefix("m")
	if wanted.is_valid_int() and menus.has(wanted.to_int()):
		return menus[wanted.to_int()]
	for n in menus:
		if _menu_title(menus[n]).to_lower().contains(text.to_lower()):
			return menus[n]
	return null


func _find_slider(text: String) -> HSlider:
	var wanted := text.to_lower().trim_prefix("s")
	if wanted.is_valid_int() and sliders.has(wanted.to_int()):
		return sliders[wanted.to_int()]
	for n in sliders:
		if _slider_title(sliders[n]).to_lower().contains(text.to_lower()):
			return sliders[n]
	return null


func _list(menu: Button) -> String:
	var popup: PopupMenu = menu.get_popup()
	var out := "Menu %s:" % _menu_title(menu)
	for i in popup.item_count:
		out += "\n  - %s%s" % [popup.get_item_text(i), " (unavailable)" if popup.is_item_disabled(i) else ""]
	return out


# The screen as text. Numbers refer to this screen only.
func _render(full := false) -> String:
	numbered.clear()
	menus.clear()
	sliders.clear()
	_number = 0
	_menu_number = 0
	_slider_number = 0
	_lines = PackedStringArray()
	if _scene_open():
		_lines.append("(A scene covers the dashboard.)")
		_walk(game.talk)
	else:
		_walk(game)
	if full:
		if _note != "":
			_lines.append("--- " + _note)
		_lines.append("--- " + HELP.replace("\n", " | "))
	return "\n".join(_lines)


func _walk(node: Node) -> void:
	if not node is Control:
		for child in node.get_children():
			_walk(child)
		return
	var control: Control = node
	if not control.visible:
		return
	var hover := ""
	if control.tooltip_text.strip_edges() != "":
		hover = "  {hover: %s}" % control.tooltip_text.strip_edges().replace("\n", " / ")
	if control is TabContainer:
		var titles := []
		for i in control.get_tab_count():
			var title: String = control.get_tab_title(i)
			titles.append("[%s]" % title if i == control.current_tab else title)
		_lines.append("--- Tabs: " + "  ".join(titles))
		var current: Control = (control as TabContainer).get_current_tab_control()
		if current != null:
			_walk(current)
		return
	if control is OptionButton or control is MenuButton:
		_menu_number += 1
		menus[_menu_number] = control
		var size: int = control.get_popup().item_count
		_lines.append("<menu M%d: %s%s> %d choices%s" % [_menu_number, _menu_title(control),
			", unavailable" if control.disabled else "", size, hover])
		return
	if control is BaseButton:
		_number += 1
		numbered[_number] = control
		var state := ""
		if control is CheckButton or control is CheckBox:
			state = " (on)" if control.button_pressed else " (off)"
		_lines.append("[%d%s] %s%s%s" % [_number, ", unavailable" if control.disabled else "",
			_button_text(control), state, hover])
		return
	if control is HSlider:
		_slider_number += 1
		sliders[_slider_number] = control
		_lines.append("<slider S%d: %s = %s (from %s to %s, step %s)%s>%s" % [_slider_number,
			_slider_title(control), _num(control.value), _num(control.min_value), _num(control.max_value),
			_num(control.step), "" if control.editable else ", unavailable", hover])
		return
	if control is ProgressBar:
		_lines.append("<meter: %s of %s>%s" % [_num(control.value), _num(control.max_value), hover])
		return
	if control is RichTextLabel:
		var text: String = control.get_parsed_text().strip_edges()
		if text != "":
			_lines.append(text + hover)
		return
	if control is Label:
		var text: String = control.text.strip_edges()
		var parent := control.get_parent()
		var slider_label := parent is HBoxContainer and parent.get_children().any(func(c): return c is HSlider)
		if text != "" and not slider_label:
			_lines.append(text + hover)
		return
	for child in control.get_children():
		_walk(child)


func _button_text(button: BaseButton) -> String:
	return (button as Button).text.strip_edges().replace("\n", " / ") if button is Button else button.name


func _menu_title(menu: Button) -> String:
	if menu is OptionButton:
		var label := _sibling_label(menu)
		var selected: String = menu.get_item_text(menu.selected) if menu.selected >= 0 else "none"
		return (label + ": " if label != "" else "") + selected
	return menu.text.strip_edges()


func _slider_title(slider: HSlider) -> String:
	var label := _sibling_label(slider)
	return label if label != "" else slider.name


func _sibling_label(control: Control) -> String:
	for child in control.get_parent().get_children():
		if child is Label and child != control:
			return child.text.strip_edges()
	return ""


func _num(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.2f" % value
