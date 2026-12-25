extends SceneTree

# Judges the runs that play_part.gd saved: verdicts, average trajectories, the design
# gates, and an exact comparison with golden_outcomes.json. Start it with run_balance.sh.
const Sim := preload("res://tests/balance/balance_sim.gd")
const GOLDEN := "res://tests/balance/golden_outcomes.json"
const COLUMNS := ["cash", "till", "revenue", "net", "operating_margin", "customer_base", "reputation", "condition", "confidence", "principal", "reserve"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var matrix := Sim.load_parts()
	if matrix.is_empty():
		print("BALANCE GATE: FAIL (runs missing)")
		quit(1)
		return
	var outcomes := Sim.outcomes(matrix)
	for name in matrix:
		print("\n=== %s ===" % name)
		for key in matrix[name]:
			print("  seed %-3s %s" % [key, "   ".join(outcomes[name][key])])
		_averages(matrix[name].values())
		var misses := {}
		for run in matrix[name].values():
			for row in run.hearings:
				for label in row.missed:
					var short: String = row.chapter + " " + label.split("   ")[0]
					misses[short] = misses.get(short, 0) + 1
		print("  missed: ", misses)
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and matrix.has(args[0]) and matrix[args[0]].has(args[1]):
		print("\n=== %s, seed %s ===" % [args[0], args[1]])
		for week in matrix[args[0]][args[1]].weeks:
			print("  ", _line(week, week.week), "  ", week.event)
	print("\n=== Design gates ===")
	var met := Sim.print_gates(Sim.gates(matrix))
	if "--write-golden" in args:
		if met:
			var file := FileAccess.open(GOLDEN, FileAccess.WRITE)
			file.store_string(JSON.stringify(outcomes, "\t") + "\n")
			file.close()
		print("Golden file written" if met else "Golden file NOT written: a design gate fails")
	var same := _matches_golden(outcomes)
	print("BALANCE GATE: ", "PASS" if met and same else "FAIL")
	quit(0 if met and same else 1)


func _matches_golden(outcomes: Dictionary) -> bool:
	var golden = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN)) if FileAccess.file_exists(GOLDEN) else null
	if not golden is Dictionary:
		print("  FAIL  No golden file. Run with --write-golden.")
		return false
	var changed := 0
	for name in outcomes:
		for key in outcomes[name]:
			var before: Array = golden.get(name, {}).get(key, [])
			if before != outcomes[name][key]:
				changed += 1
				if changed <= 10:
					print("  CHANGED  %s seed %s\n    was %s\n    now %s" % [name, key, before, outcomes[name][key]])
	print("  %s  Outcomes match the golden file   %d changed" % ["PASS" if changed == 0 else "FAIL", changed])
	return changed == 0


func _averages(runs: Array) -> void:
	print("  week      " + "".join(COLUMNS.map(func(c): return "%11s" % c.left(10))))
	for week in [1, 4, 8, 13, 18, 24, 30, 36, 42]:
		var rows := runs.filter(func(r): return r.weeks.size() >= week).map(func(r): return r.weeks[week - 1])
		if rows.is_empty():
			break
		var average := {}
		for column in COLUMNS:
			average[column] = Sim.mean(rows.map(func(w): return w[column]))
		print("  ", _line(average, week), "  (%d runs)" % rows.size())


func _line(row: Dictionary, week: int) -> String:
	return "%-10d" % week + "".join(COLUMNS.map(func(c):
		return "%10.1f%%" % (row[c] * 100) if c == "operating_margin" else "%11.0f" % row[c]))
