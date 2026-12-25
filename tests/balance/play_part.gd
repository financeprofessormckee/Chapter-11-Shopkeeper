extends SceneTree

# Plays one archetype on every seed and saves the runs for run_balance.gd.
const Sim := preload("res://tests/balance/balance_sim.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var name: String = OS.get_cmdline_user_args()[0]
	var sim := Sim.new()
	var runs := {}
	for rng_seed in Sim.SEEDS:
		runs[str(rng_seed)] = sim.play(name, rng_seed)
	var file := FileAccess.open(Sim.PART % name, FileAccess.WRITE)
	file.store_string(JSON.stringify(runs))
	file.close()
	print("PLAYED ", name)
	quit(0)
