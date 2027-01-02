extends RefCounted

# The Offers tab: what is on the table, exactly what each side does, and what is in force.
const Model := preload("res://scripts/OffersModel.gd")
const CHOICES := ["a", "b", "left"]


static func setup(game) -> void:
	var panel := VBoxContainer.new()
	panel.name = "Offers"
	panel.add_theme_constant_override("separation", 10)
	game.tabs.add_child(panel)
	var text := RichTextLabel.new()
	text.name = "Text"
	text.bbcode_enabled = true
	text.fit_content = true
	text.add_theme_font_size_override("normal_font_size", 20)
	text.add_theme_font_size_override("bold_font_size", 20)
	panel.add_child(text)
	var row := HBoxContainer.new()
	row.name = "Answers"
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	for choice in CHOICES:
		var button := Button.new()
		button.name = choice
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(game._answer.bind(choice))
		row.add_child(button)
	var standing := RichTextLabel.new()
	standing.name = "Standing"
	standing.bbcode_enabled = true
	standing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	standing.add_theme_font_size_override("normal_font_size", 18)
	standing.add_theme_font_size_override("bold_font_size", 18)
	panel.add_child(standing)


static func _panel(game) -> Control:
	return game.tabs.get_node("Offers")


static func tab_index(game) -> int:
	return _panel(game).get_index()


static func refresh(game) -> void:
	var panel := _panel(game)
	var offers = game.offers
	# The tab appears with the first offer.
	game.tabs.set_tab_hidden(panel.get_index(), offers.current.is_empty() and offers.answers.is_empty())
	panel.get_node("Text").text = offer_text(game)
	panel.get_node("Standing").text = standing_text(game)
	panel.get_node("Answers").visible = not offers.current.is_empty()
	for choice in CHOICES:
		var button: Button = panel.get_node("Answers/" + choice)
		if offers.current:
			button.text = "Turn both down" if choice == "left" else Model.terms(offers.current.id, choice).label
		button.disabled = not game.can_answer(choice)


static func offer_text(game) -> String:
	var offers = game.offers
	if offers.current.is_empty():
		return "[color=#ffd187]Nothing on the table this week.[/color]"
	var id: String = offers.current.id
	var text := "[color=#ffd187][font_size=28]%s[/font_size][/color]     Open until the end of week %d. An answer takes no action slot.\n" % [
		Model.OFFERS[id].title, offers.current.until]
	for choice in ["a", "b"]:
		var short: float = offers.price(choice) - game.ledger.cash
		text += "\n[b]%s[/b]%s\n    %s.\n" % [Model.terms(id, choice).label,
			"     [color=#ff9883]You are short %s[/color]" % game._money(short) if short > 0 else "",
			".  ".join(describe(game, id, choice, offers.current.week))]
	text += "\n[color=#acbbbc]You have %s in cash. %s[/color]" % [game._money(game.ledger.cash),
		"Answer when the week opens." if game.cycle.in_planning else "If you turn both down, nothing changes."]
	return text


static func standing_text(game) -> String:
	var offers = game.offers
	var text := ""
	for row in offers.running:
		text += "%s     %s     %s.\n" % [_name(row),
			"For good" if row.left == 0 else "%d more week%s" % [row.left, "" if row.left == 1 else "s"],
			".  ".join(weekly_lines(game, Model.terms(row.id, row.choice).weekly))]
	for row in offers.due:
		var option := Model.terms(row.id, row.choice)
		if option.has("later"):
			text += "%s     %s comes back as week %d opens.\n" % [_name(row), game._money(option.later.cash), row.week]
		else:
			text += "%s     %s.\n" % [_name(row), order_line(game, option.order, row.week)]
	return "[color=#92dec5]IN FORCE[/color]\n" + text if text else ""


static func _name(row: Dictionary) -> String:
	return "[b]%s[/b]   %s" % [Model.OFFERS[row.id].title, Model.terms(row.id, row.choice).label]


# Every line comes from the numbers the game applies, so the two cannot disagree.
static func describe(game, id: String, choice: String, made: int) -> Array:
	var option := Model.terms(id, choice)
	var once: Dictionary = option.get("once", {})
	var out := []
	if once.has("cash"):
		out.append("Pay %s now" % game._money(-once.cash))
	if once.has("loan"):
		out.append("%s %s the loan today" % [game._money(absf(once.loan)), "comes off" if once.loan < 0 else "is added to"])
	if once.has("customers"):
		out.append("%d new regulars join now" % once.customers)
	for supplier in once.get("reliability", {}):
		out.append("%s %+d reliability now" % [game.people.npcs[supplier].role, once.reliability[supplier]])
	if option.has("weekly"):
		var weeks: int = option.get("weeks", 0)
		var length := "for good" if weeks == 0 else ("until the next hearing" if weeks == Model.REVIEW else "for %d weeks" % weeks)
		var lines := weekly_lines(game, option.weekly)
		lines[-1] += ", " + length if lines.size() == 1 else ", all " + length
		out += lines
	if option.has("later"):
		out.append("%s comes back to you as week %d opens" % [game._money(option.later.cash), made + int(option.later.in)])
	if option.has("order"):
		out.append(order_line(game, option.order, made + int(option.order.in)))
	return out


static func order_line(game, order: Dictionary, week: int) -> String:
	return "%d extra units are wanted in week %d, at your shelf price. If the shelves run short that week, pay %s and lose %d reputation" % [
		order.units, week, game._money(order.expense), -order.reputation]


static func weekly_lines(game, weekly: Dictionary) -> Array:
	var out := []
	for id in weekly.get("cost", {}):
		out.append("Goods from %s cost %d%% less" % ["every supplier" if id == "all" else game.people.npcs[id].role,
			roundi((1 - weekly.cost[id]) * 100)])
	if weekly.has("others"):
		out.append("Every other supplier loses %d reliability a week" % -weekly.others.change)
	if weekly.has("only"):
		out.append("%s loses %d reliability a week" % [game.people.npcs[weekly.only.id].role, -weekly.only.change])
	if weekly.has("units"):
		out.append("%d more units are wanted every week" % weekly.units)
	if weekly.has("specialty"):
		out.append("%d more specialty items are wanted every week" % weekly.specialty)
	if weekly.has("traffic"):
		out.append("Everyday demand %s by %d%%" % ["rises" if weekly.traffic > 1 else "falls", roundi(absf(weekly.traffic - 1) * 100)])
	if weekly.has("room"):
		out.append("Room for %d %s customers" % [absi(weekly.room), "more" if weekly.room > 0 else "fewer"])
	if weekly.has("payment"):
		out.append("The required payment is %s a week" % game._money(weekly.payment))
	if weekly.has("expense"):
		out.append("%s %s a week" % ["Costs you" if weekly.expense > 0 else "Brings in", game._money(absf(weekly.expense))])
	if weekly.has("lent"):
		out.append("%s of each week's sales is owed to you, not paid" % game._money(weekly.lent))
	if weekly.has("customers"):
		out.append("%s %s regulars a week" % ["Gains" if weekly.customers > 0 else "Loses", ("%.1f" % absf(weekly.customers)).trim_suffix(".0")])
	if weekly.has("reputation"):
		out.append("%s %d reputation a week" % ["Gains" if weekly.reputation > 0 else "Loses", absi(weekly.reputation)])
	return out


# Beside the order, so a promise made on another tab isn't forgotten.
static func plan_text(game) -> String:
	var units: int = game.offers.units(game.cycle.current_week + 1)
	return "\nPromised next week   %d units beyond your regulars" % units if units else ""


static func decided_text(offers, lines: Dictionary) -> String:
	var text := ""
	for id in Model.OFFERS:
		if offers.answers.get(id, "left") != "left":
			text += "%s\n" % lines[id][offers.answers[id]]
	return "[color=#92dec5][font_size=26]What you decided[/font_size][/color]\n\n%s\n" % text if text else ""
