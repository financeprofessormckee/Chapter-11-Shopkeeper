extends SceneTree

# Checks that the offers are decisions. The careful player of the balance harness plays
# whole campaigns, each with a fixed plan for the offers, and the closing numbers are
# compared. Start it with run_offers.sh.
#   -- play <part> <parts>     plays a share of the campaigns
#   -- judge                   reads them all back
const Player := preload("res://tests/balance/offers_player.gd")
const Sim := preload("res://tests/balance/balance_sim.gd")
const PART := "res://tests/results/offers_%d.json"
const PARTS := 10
const SETBACK := 4000.0
# What the closing screen shows, and the worst week on the way there.
const MEASURES := ["money", "customers", "income", "standing", "lowest"]
# Smaller differences than these are noise.
const MARGINS := {"money": 100.0, "customers": 2.0, "income": 15.0, "standing": 2.0, "lowest": 100.0}
const PLANS := {
	"Neither": {},
	"Money first": {"truck": "a", "noon": "a", "schedule": "a", "shelf": "b", "book": "a", "backroom": "b", "savings": "a", "supper": "a"},
	"People first": {"truck": "b", "noon": "b", "schedule": "b", "shelf": "a", "book": "b", "backroom": "a", "savings": "b", "supper": "b"},
	"Mixed": {"truck": "b", "noon": "a", "schedule": "a", "shelf": "a", "book": "a", "backroom": "b", "savings": "a", "supper": "b"},
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "play":
		_play(args[1].to_int())
		quit(0)
		return
	quit(0 if _judge() else 1)


# Every campaign to play: its label, plan, seed and setback.
func _campaigns() -> Array:
	var out := []
	for name in PLANS:
		for rng_seed in Sim.SEEDS:
			out.append([name, PLANS[name], rng_seed, 0.0])
			if name in ["Neither", "People first"]:
				out.append([name + ", short of cash", PLANS[name], rng_seed, SETBACK])
	for id in Player.Offers.OFFERS:
		for choice in ["a", "b"]:
			for rng_seed in Sim.SEEDS.slice(0, 8):
				out.append(["%s %s" % [id, choice], {id: choice}, rng_seed, 0.0])
	return out


func _play(part: int) -> void:
	var player := Player.new()
	var campaigns := _campaigns()
	var rows := []
	for i in range(part, campaigns.size(), PARTS):
		var c: Array = campaigns[i]
		var run := player.play(c[1], c[2], c[3])
		var r: Dictionary = run.result
		rows.append({"plan": c[0], "seed": c[2], "money": r.cash - r.loan, "customers": r.customers, "income": r.income,
			"standing": (r.reputation + r.suppliers) / 2.0, "week": r.week,
			"lowest": run.weeks.slice(16).map(func(w): return w.till).min(),
			"passed": r.verdict.begins_with("Pass"), "open": run.open.has(35),
			"warnings": run.hearings.filter(func(x): return x.chapter != "ch1" and x.verdict != "Pass").size(),
			"refused": c[1].keys().filter(func(id): return run.taken.get(id, "left") == "left").size()})
	var file := FileAccess.open(PART % part, FileAccess.WRITE)
	file.store_string(JSON.stringify(rows))
	file.close()


func _judge() -> bool:
	var plans := {}
	for part in PARTS:
		var rows = JSON.parse_string(FileAccess.get_file_as_string(PART % part)) if FileAccess.file_exists(PART % part) else null
		if not rows is Array:
			print("OFFERS GATE: FAIL (part %d missing)" % part)
			return false
		for row in rows:
			plans.get_or_add(row.plan, []).append(row)
	var average := {}
	print("  %-30s%10s%10s%10s%10s%10s%10s%10s" % ["plan", "money", "customers", "income", "standing", "lowest", "warnings", "refused"])
	for name in plans:
		average[name] = {}
		for key in MEASURES + ["warnings", "refused"]:
			average[name][key] = Sim.mean(plans[name].map(func(r): return float(r[key])))
		print("  %-30s%10.0f%10.0f%10.0f%10.0f%10.0f%10.1f%10.1f" % ([name] + average[name].values()))
	print("  Money is cash less the loan. Income is the average of the last four weeks.")
	print("  Warnings count hearings from Chapter 2 on that were not a clean pass.\n")
	var gates := []
	var whole := PLANS.keys()
	var leaders := {}
	for key in ["money", "customers", "income", "standing"]:
		leaders[key] = whole.reduce(func(a, b): return b if average[b][key] > average[a][key] else a)
	gates.append(["No plan leads on every closing number", _distinct(leaders.values()) >= 3, str(leaders)])
	for id in Player.Offers.OFFERS:
		var a: Dictionary = average[id + " a"]
		var b: Dictionary = average[id + " b"]
		var ahead := MEASURES.filter(func(k): return a[k] > b[k] + MARGINS[k])
		var behind := MEASURES.filter(func(k): return b[k] > a[k] + MARGINS[k])
		gates.append(["Each side of %s wins something" % id, not ahead.is_empty() and not behind.is_empty(),
			"a: %s   b: %s" % [", ".join(ahead), ", ".join(behind)]])
	var every: Array = plans.values().reduce(func(a, b): return a + b, [])
	var waiting: int = plans.Neither.filter(func(r): return r.open).size()
	gates.append(["Whoever hasn't answered still can in week 35", waiting == plans.Neither.size(), "%d/%d" % [waiting, plans.Neither.size()]])
	var exits: int = every.filter(func(r): return r.passed and r.week <= 44).size()
	gates.append(["The careful player still gets out on time", exits == every.size(), "%d/%d" % [exits, every.size()]])
	gates.append(["Money first draws warnings from the court", average["Money first"].warnings >= 0.5 and average.Neither.warnings == 0,
		"%.1f a campaign, against %.1f" % [average["Money first"].warnings, average.Neither.warnings]])
	gates.append(["Nobody can afford every kindness", average["People first"].refused >= 0.5, "%.1f refused" % average["People first"].refused])
	var rich: Dictionary = average["People first"]
	var poor: Dictionary = average["People first, short of cash"]
	gates.append(["The same plan is riskier for a poorer shop", poor.refused >= rich.refused + 0.25 and poor.warnings >= rich.warnings + 0.25,
		"%.2f refused, was %.2f.  %.2f warnings, was %.2f" % [poor.refused, rich.refused, poor.warnings, rich.warnings]])
	var ok := Sim.print_gates(gates)
	print("OFFERS GATE: ", "PASS" if ok else "FAIL")
	return ok


func _distinct(values: Array) -> int:
	var seen := {}
	for value in values:
		seen[value] = true
	return seen.size()
