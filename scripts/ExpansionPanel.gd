extends RefCounted

# Chapter 3 controls: the upgrade ladder and the specialty line.
const EFFECTS := [
	"Condition +15 and service efficiency +0.10",
	"New equipment at 100 durability, which serves 10% more units. It takes 30% of the maintenance budget",
	"Room for 100 more customers"]


static func setup(game) -> void:
	game.upgrade.add_theme_font_size_override("font_size", 18)
	game.controls.add_child(game.upgrade)
	game.upgrade.toggled.connect(func(_on): game._preview(0))
	game.expansion_tab.name = "Expansion"
	game.expansion_tab.bbcode_enabled = true
	game.expansion_tab.add_theme_font_size_override("normal_font_size", 20)
	game.tabs.add_child(game.expansion_tab)


static func _open(game) -> bool:
	return game.chapter.rules().EXPANSION


# The line starts on reputation. Once customers know it, it stays.
static func can_order(game) -> bool:
	return _open(game) and (game.inventory.specialty_launched
		or game.brand.reputation >= game.Inventory.SPECIALTY_REPUTATION)


static func open_desk(game, available: float) -> void:
	game.upgrade.set_pressed_no_signal(false)
	if not _open(game):
		return
	var q: Dictionary = game.suppliers.quote(game.suppliers.IMPORTER)
	var limit: float = game.suppliers.CREDIT_LIMIT if q.on_credit else available
	game._reprice(game.specialty, game.Inventory.SPECIALTY_COST * q.unit_cost_mult, limit if can_order(game) else 0.0)
	var next: Dictionary = game.premises.next_upgrade()
	game.upgrade.disabled = next.is_empty() or available < next.cost
	if next:
		game.upgrade.text = "Buy %s   %s, upkeep +%s a week%s" % [next.name, game._money(next.cost), game._money(next.upkeep),
			"   (short %s)" % game._money(next.cost - available) if game.upgrade.disabled else ""]


# What the cash planner needs beyond the staple order.
static func request(game) -> Dictionary:
	if not _open(game):
		return {}
	var q: Dictionary = game.suppliers.quote(game.suppliers.IMPORTER)
	return {"unit_cost": game.specialty.step, "credit": game.suppliers.CREDIT_LIMIT if q.on_credit else 0.0,
		"capex": game.premises.next_upgrade().cost if game.upgrade.button_pressed else 0.0}


static func plan_text(game, plan: Dictionary) -> String:
	if not _open(game):
		return ""
	var text := ""
	if plan.specialty:
		var q: Dictionary = game.suppliers.quote(game.suppliers.IMPORTER)
		text += "\nSpecialty %d units × %s = %s   •   %s   •   Arrives week %d" % [
			roundi(plan.specialty / game.specialty.step), game._money(game.specialty.step), game._money(plan.specialty),
			q.credit_terms, game.cycle.current_week + (1 if q.delivery_ok else 2)]
	elif not can_order(game):
		text += "\nSpecialty goods need reputation %d (now %.1f)" % [
			game.Inventory.SPECIALTY_REPUTATION, game.brand.reputation]
	if plan.capex:
		text += "\n%s %s   •   Ready next week" % [game.premises.next_upgrade().name, game._money(plan.capex)]
	return text


static func market_text(game) -> String:
	if not game.inventory.specialty_launched:
		return ""
	var text := "\nSpecialty stock %d   /   Price %s" % [
		game.inventory.specialty_stock, game._money(game.Inventory.SPECIALTY_PRICE)]
	if game.cycle.in_planning:
		text += "   •   Sold %d of %d wanted   •   Spoiled %d" % [
			game.pending.specialty_sold, game.pending.specialty_units, game.pending.specialty_spoiled]
	return text


static func refresh(game) -> void:
	var visible := _open(game)
	game.upgrade.visible = visible and not game.premises.next_upgrade().is_empty()
	game.specialty.get_parent().visible = visible
	game.tabs.set_tab_hidden(game.expansion_tab.get_index(), not visible)
	if visible:
		game.expansion_tab.text = tab_text(game)


static func tab_text(game) -> String:
	var shop = game.premises
	var text := "    [color=#ffd187]UPGRADES[/color]     •     One at a time, in order, at the Planning Desk\n"
	for i in shop.UPGRADES.size():
		var row: Dictionary = shop.UPGRADES[i]
		var mark := "[color=#92dec5]✓ Built[/color]" if i < shop.capex_tier else (
			"[color=#ffd187]Next[/color]" if i == shop.capex_tier else "[color=#acbbbc]Later[/color]")
		text += "\n    [b]%s[/b]     /     %s     •     %s\n" % [row.name, game._money(row.cost), mark]
		text += "    %s.\n    Upkeep rises by %s a week for good, and condition falls %.1f faster.\n" % [
			EFFECTS[i], game._money(row.upkeep), shop.DECAY_PER_TIER]
	text += "\n    An upgrade is paid from cash before any orders are funded. It is not a weekly expense, so it lowers your cash but not your margin."
	if shop.capex_tier >= 2:
		text += "\n    Equipment durability %.1f/100. It falls by 1 a week before maintenance." % shop.durability
	text += "\n\n    [color=#ffd187]SPECIALTY LINE[/color]     •     Castellan Imports\n"
	text += "\n    Imported goods cost about %s and sell for %s. About %d%% of your customers want one each week," % [
		game._money(game.Inventory.SPECIALTY_COST), game._money(game.Inventory.SPECIALTY_PRICE), roundi(game.Demand.SPECIALTY_SHARE * 100)]
	text += "\n    and 8% of what is left on the shelf spoils. "
	if game.inventory.specialty_launched:
		text += "You have %d in stock." % game.inventory.specialty_stock
	elif can_order(game):
		text += "Order some at the Planning Desk to launch the line."
	else:
		text += "Rosa Castellan will supply a shop with reputation %d (now %.1f)." % [
			game.Inventory.SPECIALTY_REPUTATION, game.brand.reputation]
	return text
