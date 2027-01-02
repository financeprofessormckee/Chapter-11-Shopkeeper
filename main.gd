extends Control

const START_CASH := 3000.0
const SAVE_VERSION := 6
const Dashboard := preload("res://scripts/Dashboard.gd")
var events := preload("res://scripts/RandomEventsModel.gd").new()
@onready var event_log := RichTextLabel.new()
@onready var repair := Button.new()
@onready var recent := RichTextLabel.new()
const SaveFile := preload("res://scripts/SaveFile.gd")
const Expansion := preload("res://scripts/ExpansionPanel.gd")
const Hearing := preload("res://scripts/HearingPanel.gd")
const Offers := preload("res://scripts/OffersPanel.gd")
var offers := preload("res://scripts/OffersModel.gd").new()
var save_path := "user://shopkeep_save.json"
var last_statement := {}
@onready var save_button := Button.new()
@onready var load_button := Button.new()
@onready var save_status := Label.new()
const Demand := preload("res://scripts/DemandModel.gd")
const Inventory := preload("res://scripts/InventoryModel.gd")

var demand := Demand.new()
var suppliers := preload("res://scripts/SupplierModel.gd").new()
var people := preload("res://scripts/NPCModel.gd").new()
var met_officer := false
var dialogue := preload("res://scripts/DialogueModel.gd").new()
@onready var talk := preload("res://scenes/DialogueBox.tscn").instantiate()
@onready var tabs: TabContainer = $VBoxContainer/Tabs
@onready var vendor := OptionButton.new()
@onready var rush_vendor := OptionButton.new()
@onready var meet := MenuButton.new()
@onready var visit := MenuButton.new()
@onready var negotiate := MenuButton.new()
@onready var officer := Button.new()
@onready var supplier_tab := RichTextLabel.new()
@onready var npc_tab := RichTextLabel.new()
var inventory := Inventory.new(int(Demand.START_CUSTOMERS), Demand.REFERENCE_PRICE)
# The inherited lot is payable at the first close. Later lots are prepaid.
var opening_bill := inventory.stock_value
var service_units := 0
@onready var buy := Button.new()
@onready var serve := Button.new()
@onready var price := HSlider.new()
@onready var order := HSlider.new()
@onready var specialty := HSlider.new()
@onready var upgrade := CheckButton.new()
@onready var expansion_tab := RichTextLabel.new()
@onready var plan_label := Label.new()
@onready var market := Label.new()
@onready var controls := VBoxContainer.new()
var cycle := preload("res://scripts/DayCycleModel.gd").new()
var ledger := preload("res://scripts/LedgerModel.gd").new(START_CASH)
var prev_plan := {"other": 150.0, "marketing": 0.0}
var pending := {}
var chapter := preload("res://scripts/ChapterModel.gd").new()
var finale := preload("res://scripts/FinalePlayer.gd").new()
var in_finale := false # The ending is playing or has played. The day loop is over.
@onready var badge := Label.new()
@onready var scorecard := RichTextLabel.new()
@onready var hearing := VBoxContainer.new()
@onready var review := RichTextLabel.new()
@onready var decision := Button.new()
var debt := preload("res://scripts/DebtModel.gd").new()
var court := preload("res://scripts/ConfidenceModel.gd").new()
var planner := preload("res://scripts/CashPlanModel.gd").new()
var premises := preload("res://scripts/ShopModel.gd").new()
var brand := preload("res://scripts/BrandModel.gd").new()
var risk := 0.0
var discounted := false
@onready var sale := Button.new()
var filed := false
var last_payment := {}
var last_standing := {}
@onready var paperwork := Button.new()
@onready var marketing := HSlider.new()
@onready var maintenance := HSlider.new()
@onready var extra := HSlider.new()
@onready var standing := Label.new()
@onready var meter := ProgressBar.new()

@onready var phase_button: Button = $VBoxContainer/Header/PhaseButton
@onready var date_label: Label = $VBoxContainer/Header/DateLabel
@onready var slot_label: Label = $VBoxContainer/ActionPanel/SlotLabel
@onready var calendar: HBoxContainer = $VBoxContainer/Calendar
@onready var summary_label: Label = $VBoxContainer/Tabs/Summary/Columns/Statement/SummaryLabel
@onready var rows: GridContainer = $VBoxContainer/Tabs/Summary/Columns/Statement/Rows
@onready var desk: VBoxContainer = $VBoxContainer/Tabs/Summary/Columns/Desk
@onready var actions: HBoxContainer = $VBoxContainer/ActionPanel/Actions


func _ready() -> void:
	_setup_people()
	_setup_chapter()
	Dashboard.setup_save(self)
	Dashboard.setup_events(self)
	Offers.setup(self)
	serve.text = "Open Shop  /  +1 demand"
	actions.add_child(buy)
	actions.add_child(serve)
	sale.text = "Aggressive Discount Sale  /  $8 this week"
	actions.add_child(sale)
	sale.pressed.connect(_discount)
	buy.pressed.connect(_buy_stock)
	serve.pressed.connect(_open_shop)
	desk.add_child(market)
	paperwork.text = "Court Paperwork"
	actions.add_child(paperwork)
	paperwork.pressed.connect(_file)
	desk.add_child(standing)
	meter.show_percentage = false
	meter.custom_minimum_size.y = 10
	desk.add_child(meter)
	desk.add_child(controls)
	rows.get_parent().add_child(plan_label) # Under the statement, where there is room.
	_slider(price, "Next price", Demand.REFERENCE_PRICE * 0.5, Demand.REFERENCE_PRICE * 2, 0.1)
	controls.add_child(vendor)
	_slider(order, "Stock order", 0, START_CASH, Inventory.BASE_UNIT_COST)
	_slider(specialty, "Specialty order", 0, START_CASH, Inventory.SPECIALTY_COST)
	_slider(marketing, "Marketing", 0, START_CASH, 1)
	_slider(maintenance, "Maintenance", 0, START_CASH, 1)
	_slider(extra, "Extra principal", 0, START_CASH, 1)
	Expansion.setup(self)
	price.value = inventory.price
	order.value = opening_bill
	for day in range(cycle.DAYS_PER_WEEK):
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		calendar.add_child(label)
	phase_button.pressed.connect(_on_button_pressed)
	phase_button.grab_focus()
	_opening_statement()
	_refresh()
	add_child(talk)
	talk.play(dialogue.get_scene(chapter.rules().OPENING))


func _opening_statement() -> void:
	for child in rows.get_children():
		child.free()
	summary_label.text = "Opening balance"
	_row("Cash on hand", _money(ledger.cash), true)
	_row("Close the books on Day 5 to see results.", "")


func _slider(slider: HSlider, title: String, low: float, high: float, step: float) -> void:
	var line := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 180
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(180, 32)
	controls.add_child(line)
	line.add_child(label)
	line.add_child(slider)
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value_changed.connect(_preview)


func _setup_people() -> void:
	supplier_tab.name = "Suppliers"
	npc_tab.name = "NPCs"
	for tab in [supplier_tab, npc_tab]:
		tab.bbcode_enabled = true
		tab.add_theme_font_size_override("normal_font_size", 20)
		tabs.add_child(tab)
	meet.text = "Meet Supplier  +2"
	visit.text = "Relationship Building  +5"
	officer.text = "Loan Officer Meeting  +0.5 confidence"
	negotiate.text = "Negotiate Credit"
	for button in [meet, visit, officer, rush_vendor, negotiate]:
		actions.add_child(button)
	Dashboard.fill_menus(self)
	negotiate.get_popup().index_pressed.connect(_negotiate)
	meet.get_popup().index_pressed.connect(_meet_supplier)
	visit.get_popup().index_pressed.connect(_visit)
	officer.pressed.connect(_meet_officer)
	vendor.item_selected.connect(_select_supplier)
	rush_vendor.item_selected.connect(func(_index): _refresh())


func _meet_supplier(index: int) -> void:
	if cycle.current_slot_type() == "Morning" and suppliers.meet(suppliers.roster.keys()[index]):
		_on_button_pressed()


func _negotiate(index: int) -> void:
	if cycle.current_slot_type() == "Afternoon" and chapter.rules().CREDIT:
		var id: String = suppliers.roster.keys()[index]
		var granted := suppliers.negotiate(id, court.confidence)
		chapter.record_event("negotiation", {"supplier": id, "granted": granted})
		_on_button_pressed()
		talk.play([dialogue.get_credit_line(id, granted,
			suppliers.roster[id].tier - 1 if granted else cycle.current_week)], false)


func _visit(index: int) -> void:
	if cycle.current_slot_type() == "Evening":
		var id: String = people.directory().keys()[index]
		people.apply_visit(id)
		_on_button_pressed()
		talk.play([dialogue.get_visit_line(id, Dashboard.visit_context(self, id))], false)


func _meet_officer() -> void:
	if cycle.current_slot_type() == "Evening" and not met_officer:
		met_officer = true
		_on_button_pressed()
		talk.play([dialogue.get_tip(Dashboard.tip_topic(chapter), cycle.current_week)], false)


func _refresh_people() -> void:
	meet.visible = buy.visible
	rush_vendor.visible = buy.visible
	visit.visible = cycle.current_slot_type() == "Evening"
	officer.visible = visit.visible
	officer.disabled = met_officer
	var rush := suppliers.quote(suppliers.roster.keys()[rush_vendor.selected])
	var lot := inventory.rush_quote(ledger.cash, rush.unit_cost_mult)
	buy.disabled = lot.units == 0
	buy.text = "Buy Stock now  •  %d × $%.3f = %s  •  −3 reliability" % [
		lot.units, lot.each, _money(lot.cost)]
	negotiate.visible = cycle.current_slot_type() == "Afternoon" and chapter.rules().CREDIT
	for i in suppliers.roster.size():
		var supplier: Dictionary = suppliers.roster.values()[i]
		meet.get_popup().set_item_disabled(i, supplier.met)
		negotiate.get_popup().set_item_disabled(i, supplier.tier >= suppliers.GATES.size())
	supplier_tab.text = Dashboard.suppliers_text(self)
	npc_tab.text = Dashboard.directory_text(people)


func _select_supplier(index: int) -> void:
	var q := suppliers.quote(suppliers.roster.keys()[index])
	_reprice(order, Inventory.BASE_UNIT_COST * q.unit_cost_mult * events.effects.order,
		suppliers.CREDIT_LIMIT if q.on_credit else _discretionary())
	_preview(0)


# Keep the units asked for when the price or the budget moves.
func _reprice(slider: HSlider, unit_cost: float, cash: float) -> void:
	var units := roundi(slider.value / slider.step)
	slider.set_block_signals(true)
	slider.step = snappedf(unit_cost, 0.01)
	_set_budget_limit(slider, cash)
	slider.value = units * slider.step
	slider.set_block_signals(false)


func _invoices() -> Dictionary:
	var required: float = debt.quote(court.confidence).required
	return suppliers.payable(cycle.current_week, ledger.cash - (required if ledger.cash >= required else 0.0))


func _discretionary() -> float:
	return maxf(0, ledger.cash - debt.quote(court.confidence).required - _invoices().paid)


func _plan(method: Callable) -> Dictionary:
	var on_credit: bool = suppliers.quote(suppliers.roster.keys()[vendor.selected]).on_credit
	return method.call(ledger.cash, debt.quote(court.confidence), _requests(), order.step,
		_invoices().paid, suppliers.CREDIT_LIMIT if on_credit else 0.0, Expansion.request(self))


func _set_budget_limit(slider: HSlider, available: float) -> void:
	var steps := floori((available + 0.000001) / slider.step)
	slider.editable = steps > 0
	slider.max_value = maxi(1, steps) * slider.step
	if not slider.editable:
		slider.set_value_no_signal(0)


func _file() -> void:
	if not filed and cycle.current_slot_type() == "Morning":
		filed = true
		chapter.record_event("paperwork")
		_on_button_pressed()


func _requests() -> Dictionary:
	return {"order": order.value, "specialty": specialty.value, "marketing": marketing.value,
		"maintenance": maintenance.value, "extra": extra.value}


func _preview(_value: float) -> void:
	if not cycle.in_planning:
		return
	var bill := debt.quote(court.confidence)
	var plan := _plan(planner.preview)
	order.set_value_no_signal(plan.order)
	specialty.set_value_no_signal(plan.specialty)
	upgrade.set_pressed_no_signal(plan.capex > 0)
	marketing.set_value_no_signal(plan.marketing)
	maintenance.set_value_no_signal(plan.maintenance)
	extra.set_value_no_signal(plan.extra)
	var q := suppliers.quote(suppliers.roster.keys()[vendor.selected])
	plan_label.text = "Price %s   •   %d units × %s = %s   •   %s" % [
		_money(price.value), roundi(plan.order / order.step), _money(order.step), _money(plan.order),
		"Arrives week %d" % (cycle.current_week + (1 if q.delivery_ok else 2)) if plan.order else "No order"]
	plan_label.text += "\nMarketing %s   •   Maintenance %s   •   Extra %s" % [
		_money(plan.marketing), _money(plan.maintenance), _money(plan.extra)]
	plan_label.text += "\nReserve %s   •   Required %s%s" % [
		_money(plan.reserve), _money(bill.required), " (will miss)" if ledger.cash < bill.required else ""]
	plan_label.text += Offers.plan_text(self) + Expansion.plan_text(self, plan) + Dashboard.credit_text(self, q, plan.order, _invoices())
	var projected := pending.duplicate()
	projected.debt_service = bill.required + plan.extra if ledger.cash >= bill.required else 0.0
	projected.cash_change -= projected.debt_service
	projected.cash -= projected.debt_service
	_show_statement(projected)


func _buy_stock() -> void:
	if cycle.current_slot_type() != "Morning":
		return
	var id: String = suppliers.roster.keys()[rush_vendor.selected]
	var cost := inventory.buy_stock(ledger.cash, suppliers.quote(id).unit_cost_mult)
	if cost > 0:
		ledger.prepay(cost)
		suppliers.rush(id)
		_on_button_pressed()


func _discount() -> void:
	if cycle.current_slot_type() == "Afternoon" and inventory.price > Demand.REFERENCE_PRICE * 0.8:
		discounted = true
		inventory.price = Demand.REFERENCE_PRICE * 0.8
		_on_button_pressed()


func _open_shop() -> void:
	if cycle.current_slot_type() == "Afternoon":
		service_units += 1
		_on_button_pressed()


func _on_button_pressed() -> void:
	if hearing.visible or in_finale:
		return
	save_status.text = ""
	talk.close()
	if cycle.in_planning:
		apply_consequences()
	elif cycle.is_week_complete():
		realize_week()
	else:
		cycle.advance()
		cycle.advance_day()
	_refresh()


func realize_week() -> void:
	if not cycle.is_week_complete() or cycle.in_planning:
		return
	var fx := events.effects
	var shop := premises.update_week(prev_plan.get("maintenance", 0.0))
	if events.broken:
		shop.efficiency_mult -= 0.1
	var promised := offers.promised(cycle.current_week)
	demand.volatility = fx.traffic * offers.traffic() - 1.0
	risk = shop.breakdown_risk
	var traffic := demand.update_week(inventory.price, prev_plan.marketing, shop.condition,
		brand.reputation, brand.tolerance(), service_units + offers.units(cycle.current_week),
		shop.expansion_bonus + offers.room())
	demand.volatility = 0.0
	if inventory.specialty_launched:
		traffic.specialty_units += offers.specialty()
	var requested: int = traffic.demand_units
	# Capacity can restrict service but cannot create extra customers.
	var servable := mini(requested, roundi(requested * shop.efficiency_mult))
	var special: int = traffic.specialty_units
	var sales := inventory.update_week(servable, mini(special, roundi(special * shop.efficiency_mult)))
	var served := float(sales.units_sold) / requested if requested else 0.0
	var standing_result := brand.update_week(prev_plan.marketing, served, sales.stockout_week,
		inventory.price / Demand.REFERENCE_PRICE, shop.condition, traffic.new_collapse)
	var short: bool = not promised.is_empty() and sales.stockout_week
	brand.reputation = clampf(brand.reputation + fx.reputation + (promised.reputation if short else 0), 0, 100)
	standing_result.reputation = brand.reputation
	standing_result.price_tolerance_mult = brand.tolerance()
	sales.unserved = requested - servable
	sales.merge(shop)
	sales.merge(standing_result)
	var costs: float = prev_plan.other + sales.carrying + sales.waste
	var prepaid: float = sales.cogs + sales.waste - opening_bill + prev_plan.get("prepaid", 0.0)
	costs += fx.expense + offers.expense() + (promised.expense if short else 0)
	if events.paid:
		costs += events.REPAIR
		prepaid += events.REPAIR
	ledger.prepay(offers.lent())
	pending = ledger.update_week(sales.revenue, sales.cogs, shop.upkeep_cost, costs, 0.0, prepaid)
	pending.merge(sales)
	pending.merge(traffic)
	opening_bill = 0.0
	var available := _discretionary()
	for slider in [marketing, maintenance, extra]:
		_set_budget_limit(slider, available)
	Expansion.open_desk(self, available)
	cycle.enter_planning()
	tabs.current_tab = 0
	_select_supplier(vendor.selected)


func apply_consequences() -> void:
	if cycle.in_planning and not hearing.visible:
		var id: String = suppliers.roster.keys()[vendor.selected]
		var q := suppliers.quote(id)
		var plan := _plan(planner.update_week)
		last_payment = debt.update_week(ledger.cash, plan.extra, court.confidence)
		ledger.settle_debt(pending, last_payment.payment_made)
		var cost := inventory.place_order(plan.order, q.unit_cost_mult * events.effects.order, q.delivery_ok)
		var importer := suppliers.quote(suppliers.IMPORTER) if plan.specialty else q
		var imports := inventory.place_order(plan.specialty, importer.unit_cost_mult, importer.delivery_ok, true)
		var terms := suppliers.update_week(cycle.current_week, id, cost, ledger.cash, imports)
		last_standing = court.update_week(last_payment, filed, pending.operating_margin,
			ledger.cash, terms.confidence_delta, met_officer)
		_settle_offers()
		var result := chapter.on_week_end(_snapshot())
		if result.get("outcome"):
			court.confidence = result.outcome.confidence
			debt.probation = chapter.flags.probation
			debt.punitive = chapter.flags.punitive
			Hearing.open(self, result)
			if result.status == "liquidated":
				return
		met_officer = false
		last_statement = {}
		for key in SaveFile.STATEMENT:
			last_statement[key] = pending[key]
		_show_statement(pending)
		filed = false
		plan.other = plan.marketing + plan.maintenance
		plan.prepaid = plan.other
		prev_plan = plan
		ledger.prepay(terms.upfront + terms.paid + plan.other + plan.capex)
		if plan.capex:
			chapter.record_event("upgrade", {"name": premises.next_upgrade().name})
			premises.upgrade()
		inventory.price = price.value
		discounted = false
		service_units = 0
		pending = {}
		if not hearing.visible:
			_start_week()


func _start_week() -> void:
	cycle.update_week()
	var fx := events.update_week({"week": cycle.current_week, "risk": risk,
		"chapter": chapter.chapter_id, "condition": premises.condition, "reputation": brand.reputation,
		"due": inventory.deliveries.any(func(lot): return lot.weeks == 1)})
	inventory.receive_order(fx.delay)
	demand.customer_base += fx.customers
	ledger.prepay(-offers.collect(cycle.current_week))
	var offer := offers.open_week(cycle.current_week, chapter.chapter_id, chapter.elapsed, chapter.deadline == chapter.rules().DEADLINE)
	if events.history.back().id != "calm":
		chapter.record_event(events.history.back().id)
		tabs.current_tab = event_log.get_parent().get_index()
	if offer:
		tabs.current_tab = Offers.tab_index(self)
	talk.play(Dashboard.week_scene(self))


# The week's effect of the terms in force, before the court looks at the books.
func _settle_offers() -> void:
	var change := offers.settle(suppliers.roster.keys())
	demand.customer_base = maxf(0, demand.customer_base + change.customers)
	brand.reputation = clampf(brand.reputation + change.reputation, 0, 100)
	for id in change.reliability:
		suppliers._adjust(id, change.reliability[id])
	_apply_terms()


# Prices and the loan payment follow from the offers, so the save doesn't repeat them.
func _apply_terms() -> void:
	debt.weekly = offers.payment(debt.REQUIRED_WEEKLY_PAYMENT)
	for id in suppliers.roster:
		suppliers.deals[id] = offers.cost(id)


func can_answer(choice: String) -> bool:
	return not offers.current.is_empty() and not hearing.visible and not in_finale and not cycle.in_planning \
		and (choice == "left" or ledger.cash >= offers.price(choice))


func _answer(choice: String) -> void:
	if not can_answer(choice):
		return
	var id: String = offers.current.id
	var change := offers.answer(choice, chapter.state.remaining)
	ledger.prepay(-change.get("cash", 0))
	debt.principal = maxf(0, debt.principal + change.get("loan", 0))
	demand.customer_base += change.get("customers", 0)
	for supplier in change.get("reliability", {}):
		suppliers._adjust(supplier, change.reliability[supplier])
	_apply_terms()
	chapter.record_event("offer", {"id": id, "choice": choice})
	_refresh()
	phase_button.grab_focus()
	talk.play(dialogue.get_scene("offer_%s_%s" % [id, choice]), false)


func _repair() -> void:
	if not hearing.visible and not cycle.in_planning and events.repair(ledger.cash):
		ledger.prepay(events.REPAIR)
		_refresh()


func _refresh() -> void:
	save_button.disabled = not _can_save()
	load_button.disabled = hearing.visible or not FileAccess.file_exists(save_path)
	if hearing.visible:
		return
	var score := chapter.get_ui_state()
	badge.text = "Chapter %d   •   %s   " % [chapter.rules().NUMBER, "Hearing in %d week%s" % [
		score.remaining, "" if score.remaining == 1 else "s"] if score.remaining else score.outcome.verdict]
	scorecard.text = _report(score)
	event_log.text = Dashboard.events_text(events, cycle.in_planning, ledger.cash)
	recent.text = Dashboard.recent_text(events)
	repair.visible = events.broken and not cycle.in_planning
	repair.disabled = ledger.cash < events.REPAIR
	var week := "Week %d" % cycle.current_week
	controls.visible = cycle.in_planning
	plan_label.visible = cycle.in_planning
	buy.visible = cycle.current_slot_type() == "Morning"
	paperwork.visible = buy.visible and not filed
	meter.value = court.confidence
	standing.text = "Court Standing %.1f / 100   •   Weekly rate %.3f%%   •   Principal %s" % [
		court.confidence, debt.rate(court.confidence) * 100, _money(debt.principal)]
	if last_payment:
		var d: Dictionary = last_standing.sources
		standing.text += "\n%s   •   Interest %s   •   Streak %d   •   Change %.1f" % [
			"Missed payment" if last_payment.missed else "Paid " + _money(last_payment.payment_made),
			_money(last_payment.interest), last_payment.streak, last_standing.delta]
		standing.text += "\nDebt %.1f   Extra %.1f   Filing %.1f   Margin %.1f   Cash %.1f" % [
			d.payment, d.extra, d.paperwork, d.margin, d.cash]
		standing.text += "   Meeting %.1f" % d.meeting
	_refresh_people()
	Expansion.refresh(self)
	Offers.refresh(self)
	serve.visible = cycle.current_slot_type() == "Afternoon"
	sale.visible = serve.visible and not discounted and inventory.price > Demand.REFERENCE_PRICE * 0.8
	market.text = "Stock %d     /     Price %s     /     Service +%d" % [
		inventory.stock, _money(inventory.price), service_units]
	market.text += "\nCondition %.1f   •   Breakdown risk %.1f%%   •   Reputation %.1f" % [
		premises.condition, risk * 100, brand.reputation]
	market.text += Expansion.market_text(self)
	if events.broken:
		market.text += "\nEquipment damaged   /   Repair in Events"
	if events.effects.order < 1:
		market.text += "\nBulk deal   /   25% off planned stock"
	if cycle.in_planning:
		market.text += "\nDemand %d   •   Sold %d   •   Unfilled %d   •   Spoiled %d" % [
			pending.demand_units, pending.units_sold, pending.stockouts + pending.unserved, pending.spoiled]
		if pending.stockout_week:
			market.text += "\nStockout this week"
		if pending.collapsed:
			market.text += "\nCourt warning — customer base has collapsed"
		date_label.text = week + " — Planning Desk"
		phase_button.text = "Open Next Week"
		if score.remaining == 1:
			phase_button.text = "Attend Hearing"
		slot_label.text = "Projected statement. Opening next week pays debt and any invoices first, then funds orders, marketing and maintenance."
	elif cycle.is_week_complete():
		date_label.text = week + " — Day 5 complete"
		phase_button.text = "Close the Books"
		slot_label.text = "All five days are complete. Close the books to review your results."
	else:
		date_label.text = "%s — Day %d, %s" % [week, cycle.current_day, cycle.current_slot_type()]
		phase_button.text = "Finish " + cycle.current_slot_type()
		slot_label.text = "Slot %d of 3     /     Cash on hand   %s" % [cycle.slots_used + 1, _money(ledger.cash)]
	for day in range(1, cycle.DAYS_PER_WEEK + 1):
		var label: Label = calendar.get_child(day - 1)
		var done := day < cycle.current_day or cycle.is_week_complete()
		var active := day == cycle.current_day and not done
		var dot := "●" if done else ("◆" if active else "○")
		label.text = "%s   Day %d" % [dot, day]
		label.modulate = Color("ffd187") if active else (Color("92dec5") if done else Color("acbbbc"))


func _show_statement(report: Dictionary, week: int = cycle.current_week) -> void:
	summary_label.text = "Week %d   /   Income and cash flow" % week
	for child in rows.get_children():
		child.free()
	_row("Revenue", _money(report.revenue))
	_row("Cost of goods sold", _money(-report.cogs))
	_row("Upkeep", _money(-report.upkeep))
	_row("Other operating expenses", _money(-report.other))
	_row("Operating income", _money(report.net), true)
	_row("Operating margin", "%.1f%%" % (100 * report.operating_margin) if report.revenue else "—")
	_row("Prepayments, inventory and upgrades", _money(report.adjustment))
	_row("Debt payment", _money(-report.debt_service))
	_row("Weekly cash change", _money(report.cash_change), true)
	_row("Starting cash", _money(report.opening_cash))
	_row("Ending cash", _money(report.cash), true)


func _row(title: String, value: String, highlight := false) -> void:
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var amount := Label.new()
	amount.text = value
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label in [name_label, amount]:
		label.add_theme_font_size_override("font_size", 24 if highlight else 21)
		if highlight:
			label.modulate = Color("92dec5")
		rows.add_child(label)


func _money(value: float) -> String:
	var parts := ("%.2f" % absf(value)).split(".")
	var whole := parts[0]
	for i in range(whole.length() - 3, 0, -3):
		whole = whole.insert(i, ",")
	return ("−$" if value < 0 else "$") + whole + "." + parts[1]


func _snapshot() -> Dictionary:
	var ratings := []
	var credit := 0
	for supplier in suppliers.roster.values():
		ratings.append(supplier.reliability)
		credit += int(supplier.tier > 0)
	var required: float = last_payment.get("required", 0)
	return {"cash": ledger.cash, "reserve": planner.reserve, "revenue": pending.get("revenue", 0),
		"operating_margin": pending.get("operating_margin", 0), "net": pending.get("net", 0),
		"principal": debt.principal, "payment_streak": debt.payment_streak,
		"missed_this_week": last_payment.get("missed", false),
		"dscr": pending.net / required if required else null, "turnover": pending.get("turnover", 0),
		"customer_base": demand.customer_base, "reputation": brand.reputation,
		"condition": premises.condition, "equipment_durability": premises.durability if premises.capex_tier >= 2 else null, "confidence": court.confidence,
		"supplier_reliability_best": ratings.max(),
		"supplier_reliability_avg": float(ratings.reduce(func(a, b): return a + b)) / ratings.size(),
		"suppliers_on_credit": credit, "capex_tier": premises.capex_tier,
		"specialty_launched": inventory.specialty_launched, "stockout_week": pending.get("stockout_week", false)}


func _setup_chapter() -> void:
	if get_tree().current_scene == self:
		chapter.telemetry_path = chapter.TELEMETRY_PATH
	chapter.start_chapter("ch1", _snapshot())
	Hearing.setup(self)


func _report(score: Dictionary) -> String:
	return Dashboard.report(score, chapter, _money(debt.quote(court.confidence).required))


func _resolve_hearing() -> void:
	if not hearing.visible or decision.disabled:
		return
	decision.disabled = true
	talk.close()
	if in_finale or chapter.state.status == "liquidated":
		get_tree().reload_current_scene()
		return
	if chapter.flags.finale_pending:
		finale.open(self)
		return
	hearing.hide()
	$VBoxContainer.show()
	phase_button.grab_focus()
	chapter.resume()
	for id in chapter.rules().SUPPLIERS:
		suppliers.unlock(id)
		people.introduce(id)
	Dashboard.fill_menus(self)
	_start_week()
	_refresh()


func _can_save() -> bool:
	return not hearing.visible and not in_finale and not cycle.in_planning and cycle.current_day == 1 and cycle.slots_used == 0


func _models() -> Dictionary:
	return {"ledger": ledger, "inventory": inventory, "demand": demand, "debt": debt,
		"court": court, "planner": planner, "premises": premises, "brand": brand,
		"suppliers": suppliers, "people": people, "chapter": chapter, "events": events, "offers": offers}


func save_state() -> Dictionary:
	var data := {"version": SAVE_VERSION, "week": cycle.current_week, "opening_bill": opening_bill,
		"prev_plan": prev_plan, "risk": risk, "last_payment": last_payment,
		"last_standing": last_standing, "statement": last_statement,
		"vendor": vendor.selected, "rush_vendor": rush_vendor.selected,
		"order_units": roundi(order.value / order.step),
		"specialty_units": roundi(specialty.value / specialty.step)}
	var models := _models()
	for id in models:
		data[id] = models[id].serialize()
	return data.duplicate(true)


func save_game() -> bool:
	if not _can_save():
		save_status.text = "Save at week start"
		return false
	var ok := SaveFile.write(save_path, save_state())
	save_status.text = "Saved week %d" % cycle.current_week if ok else "Save failed"
	_refresh()
	return ok


func load_game() -> bool:
	if hearing.visible or in_finale:
		return false
	if not FileAccess.file_exists(save_path):
		save_status.text = "No save found"
		_refresh()
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK or not json.data is Dictionary:
		save_status.text = "Unreadable save"
		return false
	var data: Dictionary = json.data
	if not preload("res://scripts/SaveMigration.gd").migrate(data, SAVE_VERSION):
		save_status.text = "Incompatible save"
		return false
	if not SaveFile.valid(data, save_state()):
		save_status.text = "Invalid save"
		return false
	Dashboard.restore(self, data)
	save_status.text = "Loaded week %d" % cycle.current_week
	phase_button.grab_focus()
	finale.open(self) # Only a slot from before the finale existed still has one pending.
	return true
