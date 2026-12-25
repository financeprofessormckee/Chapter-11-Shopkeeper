extends RefCounted

# Builds and fills the full-window court report. The finale uses the same panel.
const Dashboard := preload("res://scripts/Dashboard.gd")


static func setup(game) -> void:
	game.badge.add_theme_color_override("font_color", Color("ffd187"))
	game.badge.add_theme_font_size_override("font_size", 20)
	game.get_node("VBoxContainer/Header").add_child(game.badge)
	game.get_node("VBoxContainer/Header").move_child(game.badge, 1)
	game.scorecard.name = "Chapter"
	game.tabs.add_child(game.scorecard)
	var hearing: VBoxContainer = game.hearing
	game.add_child(hearing)
	hearing.hide()
	hearing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hearing.offset_left = 80
	hearing.offset_right = -80
	hearing.offset_top = 60
	hearing.offset_bottom = -60
	hearing.add_child(game.review)
	hearing.add_child(game.decision)
	game.decision.custom_minimum_size.y = 60
	game.decision.pressed.connect(game._resolve_hearing)
	for panel in [game.scorecard, game.review]:
		panel.bbcode_enabled = true
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_theme_font_size_override("normal_font_size", 20)


static func open(game, score: Dictionary) -> void:
	game.get_node("VBoxContainer").hide()
	game.hearing.show()
	game.review.text = "[font_size=34]Week %d   /   Court hearing[/font_size]\n\n" % game.cycle.current_week + game._report(score)
	game.decision.text = "Open week %d" % (game.cycle.current_week + 1)
	if score.status == "liquidated":
		game.decision.text = "Restart shop"
	elif game.chapter.flags.finale_pending:
		game.decision.text = "Go to the final session"
	game.decision.disabled = false
	game.decision.grab_focus()
	game.talk.play(Dashboard.hearing_scene(game.dialogue, game.chapter.rules(), score))
