extends RefCounted

# The scripted ending. It steps through data/dialogue/finale_*.json in order, once,
# and only when the exit review has left finale_pending set. The hearing panel stays
# open behind it, which is what stops the day loop, saving and loading.
const SCENES := ["session", "objection", "recess", "night", "morning", "return", "ruling", "exit"]

var at := -1 # Before the first scene. SCENES.size() once the last has played.


func current() -> String:
	return SCENES[at] if at >= 0 and at < SCENES.size() else ""


func finished() -> bool:
	return at == SCENES.size()


func start(flags: Dictionary) -> bool:
	if at >= 0 or not flags.get("finale_pending", false):
		return false
	at = 0
	return true


func advance() -> void:
	if at >= 0 and not finished():
		at += 1


func open(game) -> void:
	if not start(game.chapter.flags):
		return
	game.in_finale = true
	game.get_node("VBoxContainer").hide()
	game.hearing.show()
	game.review.text = ""
	game.decision.disabled = true
	game.decision.hide()
	_play(game)


func _play(game) -> void:
	if finished():
		_win(game)
		return
	var scene: Dictionary = game.dialogue.get_finale(current())
	game.talk.play(scene.lines, true, scene.heading, _next.bind(game))


func _next(game) -> void:
	advance()
	_play(game)


func _win(game) -> void:
	game.review.text = summary(game)
	game.decision.text = "Start a new shop"
	game.decision.show()
	game.decision.disabled = false
	game.decision.grab_focus()


static func summary(game) -> String:
	var data: Dictionary = game.dialogue.get_finale("retrospective")
	var text := "[color=#ffd187][font_size=34]%s[/font_size][/color]\n\n" % data.heading
	text += "Weeks under the court   %d     •     Loan   %s, down from %s\n" % [
		game.chapter.started + game.chapter.elapsed, game._money(game.debt.principal), game._money(game.debt.START_PRINCIPAL)]
	text += "Cash in the till   %s     •     Regular customers   %d     •     Reputation   %d / 100\n\n" % [
		game._money(game.ledger.cash), roundi(game.demand.customer_base), roundi(game.brand.reputation)]
	text += preload("res://scripts/OffersPanel.gd").decided_text(game.offers, data.decisions)
	text += "[color=#92dec5][font_size=26]What the Mayor was telling you[/font_size][/color]\n%s\n" % data.intro
	for quote in data.quotes:
		text += "\n[color=#ffd187]\"%s\"[/color]\n%s\n" % [quote.said, quote.meant]
	return text + "\n" + data.closing
