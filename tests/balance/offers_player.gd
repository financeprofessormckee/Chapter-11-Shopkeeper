extends RefCounted

# The careful player of the balance harness, who also answers offers by a fixed plan, buys
# staples from the cheapest supplier and stocks up for what it has promised.
const Strategies := preload("res://tests/balance/strategies.gd")
const Offers := preload("res://scripts/OffersModel.gd")
const LAST_WEEK := 66
const SUPPER := 300

var careful := Strategies.new()


# One campaign. The plan maps offer ids to "a", "b" or "left". Missing ones lapse. A
# setback takes cash from the till in week 16, for a shop that had a worse year.
func play(plan: Dictionary, rng_seed: int, setback := 0.0) -> Dictionary:
	var g = load("res://main.tscn").instantiate()
	g.save_path = "user://shopkeep_offers_unused.json"
	g.events.rng.seed = rng_seed
	Engine.get_main_loop().root.add_child(g)
	var run := {"weeks": [], "hearings": [], "open": {}, "taken": {}}
	while g.cycle.current_week <= LAST_WEEK:
		if setback and g.cycle.current_week == 16:
			g.ledger.cash -= setback
		if g.offers.current:
			run.open[g.cycle.current_week] = g.offers.current.id
		_trade(g, plan)
		var week: int = g.cycle.current_week
		var short: int = g.pending.demand_units - g.pending.units_sold
		g.phase_button.pressed.emit()
		var row: Dictionary = g.chapter.history.back().duplicate()
		row.merge({"week": week, "till": g.ledger.cash, "short": short})
		run.weeks.append(row)
		if g.hearing.visible:
			var state: Dictionary = g.chapter.state
			run.hearings.append({"chapter": g.chapter.chapter_id, "week": week, "verdict": state.outcome.verdict,
				"missed": state.primary.filter(func(i): return not i.met).map(func(i): return i.label.split("   ")[0])})
			if state.status == "liquidated" or (g.chapter.chapter_id == "ch4" and state.status == "completed"):
				break
			g.decision.pressed.emit()
	run.taken = g.offers.answers.duplicate()
	run.result = _result(g, run)
	g.free()
	return run


# One week, as far as the hearing if there is one.
func week(g, plan: Dictionary) -> void:
	_trade(g, plan)
	g.phase_button.pressed.emit()


func _trade(g, plan: Dictionary) -> void:
	if g.offers.current and plan.has(g.offers.current.id):
		g.talk.close()
		g._answer(plan[g.offers.current.id])
	while not g.cycle.in_planning:
		if g.events.broken and g.ledger.cash >= g.events.REPAIR:
			g._repair()
		if g.cycle.is_week_complete() or not careful.act("Diligent", g):
			g.phase_button.pressed.emit()
	_desk(g)


func _desk(g) -> void:
	var best := 0
	for i in g.suppliers.roster.size():
		var ids: Array = g.suppliers.roster.keys()
		if g.suppliers.quote(ids[i]).unit_cost_mult < g.suppliers.quote(ids[best]).unit_cost_mult - 0.0001:
			best = i
	g.vendor.select(best)
	g._select_supplier(best)
	careful.plan("Diligent", g)
	var wanted: int = g.offers.units(g.cycle.current_week + 1)
	var traffic: float = g.offers.traffic()
	# One delivery can't carry the supper, so it builds up over the two before.
	for ahead in [2, 3]:
		if g.offers.promised(g.cycle.current_week + ahead):
			wanted += SUPPER - g.inventory.stock if ahead == 2 else 100
	wanted += roundi(g.demand.customer_base * (traffic - 1.0) * 1.3)
	var cost: float = g.order.value + wanted * g.order.step
	g.order.value = cost
	if g.specialty.editable and g.offers.specialty():
		g.specialty.value += g.offers.specialty() * g.specialty.step


# What the closing screen shows, and what the shop is worth to its owner.
func _result(g, run: Dictionary) -> Dictionary:
	var recent: Array = run.weeks.slice(-4)
	var income := 0.0
	for row in recent:
		income += row.net / recent.size()
	return {"cash": g.ledger.cash, "loan": g.debt.principal, "customers": g.demand.customer_base,
		"reputation": g.brand.reputation, "income": income, "suppliers": run.weeks.back().supplier_reliability_avg,
		"week": run.weeks.back().week, "verdict": run.hearings.back().verdict if run.hearings else ""}
