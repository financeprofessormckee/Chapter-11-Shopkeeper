extends RefCounted


static func setup_save(game) -> void:
	game.save_button.text = "Save"
	game.load_button.text = "Load"
	for button in [game.save_button, game.load_button]:
		button.custom_minimum_size.x = 80
		button.add_theme_font_size_override("font_size", 19)
	game.save_status.add_theme_color_override("font_color", Color("92dec5"))
	game.get_node("VBoxContainer/Header").add_theme_constant_override("separation", 10)
	game.save_button.tooltip_text = "Save before the first action of a week."
	game.load_button.tooltip_text = "Return to your saved week. Unsaved progress will be lost."
	for control in [game.save_status, game.save_button, game.load_button]:
		game.get_node("VBoxContainer/Header").add_child(control)
		game.get_node("VBoxContainer/Header").move_child(control, game.phase_button.get_index())
	game.save_button.pressed.connect(game.save_game)
	game.load_button.pressed.connect(game.load_game)


static func report(score: Dictionary, chapter, payment: String) -> String:
	var text := "[color=#ffd187][font_size=28]Chapter %d   /   %s[/font_size][/color]\n" % [chapter.rules().NUMBER, score.title]
	text += "%d of %d weeks settled   •   Confidence %.1f   •   Cash is measured after debt service, before new orders.\n" % [
		chapter.elapsed, score.deadline, score.confidence]
	text += chapter.rules().RULES + "\n"
	if chapter.insolvent_weeks:
		text += "[color=#ff9883]Negative cash   %d of %d weeks before liquidation[/color]\n" % [
			chapter.insolvent_weeks, chapter.INSOLVENCY_WEEKS]
	text += "\n"
	for item in score.primary:
		var mark := "[color=#92dec5]✓ Met" if item.met else (
			"[color=#ff9883]At risk" if item.at_risk and score.remaining else "[color=#ffd187]✗ Unmet")
		text += "%s[/color]     %s\n" % [mark, item.label]
	text += "[color=#acbbbc]The ledger counts weeks without sales as 0% margin.[/color]\n"
	text += "\n[color=#ffd187]Commendations   /   +2 confidence each at the hearing[/color]\n"
	for item in score.commendations:
		text += ("[color=#92dec5]✓[/color]   " if item.met else "–   ") + item.label + "\n"
	if score.outcome:
		var outcome: Dictionary = score.outcome
		text += "\n[color=#ffd187]Judge Hartwell   /   %s[/color]\n" % outcome.verdict
		text += "Confidence %.1f → %.1f   •   Verdict %+d   •   Leniency %d   •   Commendations +%d\n" % [
			score.confidence, outcome.confidence, outcome.base, -outcome.cost, outcome.bonus]
		if score.status == "liquidated":
			text += "The court orders liquidation. Finch & Son must close."
		elif score.status == "extended":
			text += "You may keep trading. Required payments are now %s, %s the original plan. The next review is in %d weeks." % [
				payment, "half again" if chapter.flags.punitive else "25% above", chapter.REVIEW_WEEKS]
		elif chapter.flags.finale_pending:
			text += "The plan has been carried out. The case goes to its final session."
		elif chapter.flags.probation:
			text += "Probation. You may keep trading. Required payments are now %s, 25%% above the original plan." % payment
		else:
			text += "The court authorizes continued trading. Required payments are %s." % payment
	return text


static func setup_events(game) -> void:
	var panel := VBoxContainer.new()
	panel.name = "Events"
	game.tabs.add_child(panel)
	game.event_log.bbcode_enabled = true
	game.event_log.fit_content = true
	game.event_log.add_theme_font_size_override("normal_font_size", 21)
	panel.add_child(game.event_log)
	game.repair.text = "Repair equipment   /   Pay $200 now"
	game.repair.pressed.connect(game._repair)
	game.repair.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	game.repair.add_theme_font_size_override("font_size", 20)
	panel.add_child(game.repair)
	game.recent.bbcode_enabled = true
	game.recent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	game.recent.add_theme_font_size_override("normal_font_size", 21)
	panel.add_child(game.recent)


static func events_text(events, planning: bool, cash: float) -> String:
	var row: Dictionary = events.history.back()
	var info: Array = events.describe(row)
	var text := "[color=#ffd187][font_size=28]Week %d   /   %s[/font_size][/color]\n%s\n" % [row.week, info[0], info[1]]
	if events.broken:
		text += "\n[color=#ff9883]Equipment damaged   •   Efficiency −0.10[/color]   "
		text += "Repair when the week opens." if planning else "Repairs take no action slot."
		if cash < events.REPAIR:
			text += " You need $200 in cash."
	elif events.paid:
		text += "\n[color=#92dec5]Equipment repaired   •   $200 paid[/color]"
	return text


static func recent_text(events) -> String:
	if events.history.size() < 2:
		return ""
	var text := "\n[color=#92dec5]RECENT WEEKS[/color]\n"
	for i in range(events.history.size() - 2, -1, -1):
		var row: Dictionary = events.history[i]
		var info: Array = events.describe(row)
		text += "\n[color=#acbbbc]Week %d[/color]    [b]%s[/b]    %s\n" % [row.week, info[0], info[1]]
	return text


static func suppliers_text(game) -> String:
	var text := "    [color=#ffd187]WHOLESALE ACCOUNTS[/color]\n"
	for id in game.suppliers.roster:
		var contact: Dictionary = game.people.npcs[id]
		var q: Dictionary = game.suppliers.quote(id)
		text += "\n    [b]%s[/b]    /    %s\n" % [contact.role, contact.name]
		text += "    Reliability %d/100     •     %s per unit     •     %s     •     %s" % [
			q.reliability, game._money(game.Inventory.BASE_UNIT_COST * q.unit_cost_mult), q.credit_terms,
			"Next week" if q.delivery_ok else "Delayed one extra week"]
		if game.chapter.rules().CREDIT:
			text += "     •     " + _credit_status(game, id)
		text += "\n"
	text += "\n    A planned order earns +1 reliability. Meet each supplier once a week for +2."
	text += "\n    Rush purchases cost 40% more and reduce reliability by 3. Below 30, planned deliveries take two weeks."
	if game.chapter.rules().CREDIT:
		text += "\n    Net-15 invoices fall due in 3 weeks and net-30 in 6. Late ones cost 2 reliability and 1 confidence a week."
	else:
		text += "\n    COD orders are prepaid when you open the week. Credit negotiations unlock in Chapter 2."
	for id in game.suppliers.roster:
		var owed: Array = game.suppliers.invoices.filter(func(invoice): return invoice.id == id)
		if owed:
			text += "\n    Owed to %s     •     " % game.people.npcs[id].role + ",  ".join(owed.map(func(invoice):
				return "%s %s week %d" % [game._money(invoice.amount), "late, retried" if invoice.late else "due", invoice.due]))
	for lot in game.inventory.deliveries:
		text += "\n    In transit     •     %d %sunits due week %d" % [lot.units, "specialty " if lot.specialty else "", game.cycle.current_week + lot.weeks]
	return text


static func directory_text(people) -> String:
	var text := "    [color=#ffd187]TOWN DIRECTORY[/color]     •     Evening visits earn +5 affection. Supplier reliability is separate.\n"
	for contact in people.directory().values():
		text += "\n    [b]%s[/b]     /     %s     •     Affection %d/100     •     Visits %d\n" % [
			contact.name, contact.role, contact.affection, contact.visits]
	return text


# Called after the visit is recorded, so the line matches the affection now shown.
static func visit_context(game, id: String) -> Dictionary:
	var npc: Dictionary = game.people.npcs[id]
	var score: Dictionary = game.chapter.state
	var active: bool = score.status == "active"
	var situation := ""
	if game.last_payment.get("missed", false) or game.ledger.cash < game.debt.quote(game.court.confidence).required:
		situation = "crisis"
	elif active and score.remaining == 1:
		situation = "hearing"
	return {"visits": npc.visits - 1, "affection": npc.affection, "situation": situation,
		"chapter": game.chapter.chapter_id + ("" if active else "_done")}


# Requirements already at risk outrank those that are merely unmet.
static func tip_topic(chapter) -> String:
	var topics: Dictionary = chapter.rules().TOPICS
	if chapter.state.status == "active":
		for urgent in [true, false]:
			for topic in topics:
				var item: Dictionary = chapter.state.primary[topics[topic]]
				if not item.met and (item.at_risk or not urgent):
					return topic
	return "steady"


static func _credit_status(game, id: String) -> String:
	var supplier: Dictionary = game.suppliers.roster[id]
	if game.suppliers.overdue(id):
		return "[color=#ff9883]Cash only until the late invoice is paid[/color]"
	if supplier.tier >= game.suppliers.GATES.size():
		return "Best credit terms reached"
	var gate: Array = game.suppliers.GATES[supplier.tier]
	return "%s needs reliability %d and confidence %d (now %d and %.1f)" % [
		game.suppliers.TERMS[supplier.tier + 1].capitalize().replace(" ", "-"), gate[0], gate[1],
		supplier.reliability, game.court.confidence]


static func credit_text(game, q: Dictionary, order: float, invoices: Dictionary) -> String:
	var text := ""
	if q.on_credit and order:
		text += "\nOrder on %s, no cash this week" % q.credit_terms
	if invoices.due:
		text += "\nInvoices due %s" % game._money(invoices.due)
		if invoices.due - invoices.paid > 0.001:
			text += "   •   %s will be late" % game._money(invoices.due - invoices.paid)
	return text


static func fill_menus(game) -> void:
	var picked := [maxi(0, game.vendor.selected), maxi(0, game.rush_vendor.selected)]
	for menu in [game.vendor, game.rush_vendor, game.meet.get_popup(), game.negotiate.get_popup(), game.visit.get_popup()]:
		menu.clear()
	for id in game.suppliers.roster:
		var contact: Dictionary = game.people.npcs[id]
		game.vendor.add_item("Order from " + contact.role)
		game.rush_vendor.add_item("Rush from " + contact.role)
		game.meet.get_popup().add_item(contact.name)
		game.negotiate.get_popup().add_item(contact.name)
	for contact in game.people.directory().values():
		game.visit.get_popup().add_item(contact.name)
	game.vendor.select(mini(picked[0], game.vendor.item_count - 1))
	game.rush_vendor.select(mini(picked[1], game.rush_vendor.item_count - 1))


# Everything that happens as a week opens, in one sitting: the week's event, then
# the chapter opening or beat, the judge's status conference, then any new offer.
static func week_scene(game) -> Array:
	var chapter = game.chapter
	var lines: Array = game.dialogue.get_scene("%s_%s" % [game.events.history.back().id, chapter.chapter_id])
	if chapter.state.status != "active":
		return lines
	var rules = chapter.rules()
	var weeks: int = chapter.elapsed
	# A second review repeats the clock, not the story.
	if chapter.deadline == rules.DEADLINE:
		lines += game.dialogue.get_scene(rules.OPENING if weeks == 0 else rules.BEATS.get(weeks, ""))
	if rules.CONFERENCES and weeks > 0 and weeks % 4 == 0:
		lines += game.dialogue.get_conference(tip_topic(chapter), game.cycle.current_week)
	if game.offers.current.get("week") == game.cycle.current_week:
		lines += game.dialogue.get_scene("offer_" + game.offers.current.id)
	return lines


static func hearing_scene(dialogue, rules, score: Dictionary) -> Array:
	var verdict: String = score.outcome.verdict
	if verdict == "Insolvent":
		return dialogue.get_scene(rules.HEARINGS.Insolvent)
	if score.status == "liquidated":
		verdict = "Liquidation" if rules.HEARINGS.has("Liquidation") else verdict
	return dialogue.get_hearing(rules.HEARINGS[verdict], rules.PRAISE, score.commendations)


# Applies a slot that SaveFile has already validated.
static func restore(game, data: Dictionary) -> void:
	game.talk.close()
	var models: Dictionary = game._models()
	for id in models:
		models[id].deserialize(data[id])
	game._apply_terms()
	game.cycle = preload("res://scripts/DayCycleModel.gd").new()
	game.cycle.current_week = int(data.week)
	game.opening_bill = data.opening_bill
	game.prev_plan = data.prev_plan
	game.risk = data.risk
	game.last_payment = data.last_payment
	game.last_standing = data.last_standing
	game.last_statement = data.statement
	game.pending = {}
	game.filed = false
	game.met_officer = false
	game.discounted = false
	game.service_units = 0
	fill_menus(game)
	game.vendor.select(int(data.vendor))
	game.rush_vendor.select(int(data.rush_vendor))
	game.price.set_value_no_signal(game.inventory.price)
	# Next close reprices the remembered quantity at the new supplier quote.
	for line in [[game.order, game.Inventory.BASE_UNIT_COST, data.order_units],
			[game.specialty, game.Inventory.SPECIALTY_COST, data.specialty_units]]:
		line[0].step = line[1]
		line[0].max_value = maxi(1, int(line[2])) * line[1]
		line[0].set_value_no_signal(line[2] * line[1])
	var budgets := {"marketing": game.marketing, "maintenance": game.maintenance, "extra": game.extra}
	for key in budgets:
		var slider: HSlider = budgets[key]
		var amount: float = game.prev_plan.get(key, 0.0)
		slider.max_value = maxf(1, amount)
		slider.set_value_no_signal(amount)
	if game.last_statement:
		game.last_payment.streak = int(game.last_payment.streak)
		game.last_standing.paperwork_streak = int(game.last_standing.paperwork_streak)
		game._show_statement(game.last_statement, game.cycle.current_week - 1)
	else:
		game._opening_statement()
	game.tabs.current_tab = 0
	game._refresh()
