extends RefCounted

# Plays whole campaigns in the real game scene, so there is no second copy of the
# weekly loop to keep in step with main.gd. play_part.gd plays one archetype per
# process, and run_balance.gd reads the parts back. Start it all with run_balance.sh.
const Strategies := preload("res://tests/balance/strategies.gd")
const SEEDS := [1, 7, 42, 3, 11, 19, 23, 31, 47, 59, 61, 67, 71, 73, 79, 83, 89, 97, 101, 103]
const LAST_WEEK := 66 # On time, the exit review is week 42. Re-reviews add 6 weeks each.
const PART := "res://tests/results/balance_%s.json"
const LAST_CHAPTER := "ch4" # Stops at the verdict. The finale is scripted.

var strategies := Strategies.new()


# One campaign. Returns weekly snapshots and one row per hearing.
func play(name: String, rng_seed: int) -> Dictionary:
	var g = load("res://main.tscn").instantiate()
	g.save_path = "user://shopkeep_balance_unused.json"
	g.events.rng.seed = rng_seed
	Engine.get_main_loop().root.add_child(g)
	var run := {"weeks": [], "hearings": []}
	while g.cycle.current_week <= LAST_WEEK:
		while not g.cycle.in_planning:
			if name != "Negligent" and g.events.broken and g.ledger.cash >= g.events.REPAIR:
				g._repair()
			if g.cycle.is_week_complete() or not strategies.act(name, g):
				g.phase_button.pressed.emit()
		strategies.plan(name, g)
		var week: int = g.cycle.current_week
		var event: String = g.events.history.back().id
		g.phase_button.pressed.emit()
		var row: Dictionary = g.chapter.history.back().duplicate()
		row.merge({"week": week, "chapter": g.chapter.chapter_id, "event": event, "till": g.ledger.cash})
		run.weeks.append(row)
		if g.hearing.visible:
			var state: Dictionary = g.chapter.state
			run.hearings.append({"chapter": g.chapter.chapter_id, "week": week,
				"verdict": state.outcome.verdict, "end": state.status, "cash": roundi(row.cash),
				"confidence": roundi(state.outcome.confidence),
				"missed": state.primary.filter(func(i): return not i.met).map(func(i): return i.label)})
			if state.status == "liquidated" or (g.chapter.chapter_id == LAST_CHAPTER and state.status == "completed"):
				break
			g.decision.pressed.emit()
	g.free()
	return run


# Every archetype's saved runs, or an empty dictionary if one is missing.
static func load_parts() -> Dictionary:
	var matrix := {}
	for name in Strategies.NAMES:
		var runs = JSON.parse_string(FileAccess.get_file_as_string(PART % name))
		if not runs is Dictionary or runs.size() != SEEDS.size():
			push_error("No complete results for " + name)
			return {}
		matrix[name] = runs
	return matrix


# What the golden file records: each hearing's verdict, rounded cash and confidence.
static func outcomes(matrix: Dictionary) -> Dictionary:
	var out := {}
	for name in matrix:
		out[name] = {}
		for key in matrix[name]:
			out[name][key] = matrix[name][key].hearings.map(func(r):
				return "%s w%d %s $%d c%d" % [r.chapter, r.week, r.verdict, r.cash, r.confidence])
	return out


static func verdict(run: Dictionary, chapter: String) -> String:
	for row in run.hearings:
		if row.chapter == chapter:
			return row.verdict
	return "—"


static func liquidated(run: Dictionary) -> int:
	return run.hearings.back().week if run.hearings and run.hearings.back().end == "liquidated" else 0


static func _all_pass(run: Dictionary) -> bool:
	return run.hearings.all(func(row): return row.verdict.begins_with("Pass"))


# Income over sales for the whole stretch, so one empty week cannot swamp the average.
static func _margin(weeks: Array) -> float:
	return mean(weeks.map(func(w): return w.net)) / mean(weeks.map(func(w): return w.revenue))


# Weeks after the first chapter.
static func _later(run: Dictionary) -> Array:
	return run.weeks.filter(func(w): return w.chapter != "ch1")


static func mean(values: Array) -> float:
	return values.reduce(func(a, b): return a + b, 0.0) / maxi(1, values.size())


# Every DESIGN.md §5 gate: [name, met, evidence].
static func gates(matrix: Dictionary) -> Array:
	var count := SEEDS.size()
	var out := []
	var diligent: Array = matrix.Diligent.values()
	var extractive: Array = matrix.Extractive.values()
	var passes := diligent.filter(func(r): return r.hearings.size() == 4 and _all_pass(r)).size()
	out.append(["Diligent passes every hearing on every seed", passes == count, "%d/%d" % [passes, count]])
	var exits := diligent.filter(func(r): return verdict(r, "ch4").begins_with("Pass") and r.hearings.back().week <= 44).size()
	out.append(["Diligent meets the exit list by week 44", exits == count, "%d/%d" % [exits, count]])
	var floor_cash: float = diligent.map(func(r): return r.weeks.back().cash).min()
	out.append(["Diligent ends with at least $2,500", floor_cash >= 2500, "lowest $%d" % floor_cash])
	var margins := diligent.map(func(r): return _margin(_later(r)))
	out.append(["Diligent margin averages 4–18% after Chapter 1", margins.min() >= 0.04 and margins.max() <= 0.18,
		"%.1f–%.1f%%" % [margins.min() * 100, margins.max() * 100]])
	var hot := 0
	for run in diligent:
		var streak := 0
		for week in _later(run):
			streak = streak + 1 if week.operating_margin > 0.20 else 0
			hot = maxi(hot, streak)
	out.append(["Diligent never holds a margin over 20% for a month", hot < 4, "longest %d weeks" % hot])
	var broke := diligent.filter(func(r): return r.weeks.any(func(w): return w.cash < 0)).size()
	out.append(["Diligent never runs out of cash", broke == 0, "%d seeds" % broke])
	var lead := []
	for key in matrix.Diligent:
		lead.append(matrix.Extractive[key].weeks[3].cash / matrix.Diligent[key].weeks[3].cash - 1.0)
	out.append(["Extractive holds 10% more cash at the close of week 4", mean(lead) >= 0.10, "average %+.0f%%" % (mean(lead) * 100)])
	var survived := extractive.filter(func(r): return verdict(r, "ch1").begins_with("Pass")).size()
	out.append(["Extractive passes the first hearing on most seeds", survived * 2 > count, "%d/%d" % [survived, count]])
	var failed := extractive.filter(func(r): return verdict(r, "ch2") in ["Fail", "Insolvent"]).size()
	out.append(["Extractive fails Chapter 2 on 80% of seeds", failed >= 0.8 * count, "%d/%d" % [failed, count]])
	var closed := extractive.filter(func(r): return liquidated(r) > 0 and liquidated(r) <= 30).size()
	out.append(["Extractive is liquidated by week 30 on 80% of seeds", closed >= 0.8 * count, "%d/%d" % [closed, count]])
	var idle: int = matrix.Negligent.values().filter(func(r): return liquidated(r) == 8).size()
	out.append(["Negligent is liquidated at the first hearing", idle == count, "%d/%d" % [idle, count]])
	var clean: int = matrix.Borderline.values().filter(func(r): return verdict(r, "ch1") == "Pass").size()
	var partial: int = matrix.Borderline.values().filter(func(r): return verdict(r, "ch1") == "Partial").size()
	out.append(["Borderline splits between Pass and Partial", clean > 0 and partial > 0, "%d pass, %d partial" % [clean, partial]])
	# Week 1 is always quiet, so it must match the arithmetic in DESIGN.md §0.
	var opening: Dictionary = matrix.Negligent.values()[0].weeks[0]
	out.append(["Week 1 clears its costs and payment by about $20", absf(opening.net - opening.net / opening.dscr - 20) < 1,
		"$%d" % (opening.net - opening.net / opening.dscr)])
	var open := 0
	for name in matrix:
		for run in matrix[name].values():
			var last: Dictionary = run.hearings.back() if run.hearings else {}
			open += int(last.get("end") != "liquidated" and not (last.get("chapter") == LAST_CHAPTER and last.end == "completed"))
	out.append(["Every campaign ends in liquidation or at the exit", open == 0, "%d unfinished" % open])
	var sound := true
	for name in matrix:
		for run in matrix[name].values():
			sound = sound and run.weeks[0].cash >= 0
			for week in run.weeks:
				for value in week.values():
					sound = sound and not (value is float and not is_finite(value))
	out.append(["No NaN, and nobody is overdrawn in week 1", sound, ""])
	return out


static func print_gates(rows: Array) -> bool:
	var ok := true
	for row in rows:
		print("  %s  %-54s %s" % ["PASS" if row[1] else "FAIL", row[0], row[2]])
		ok = ok and row[1]
	return ok
