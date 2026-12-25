extends RefCounted

# Phase 0 smoke suite: proves the copied harness runs and main.tscn instantiates headless.


func run(h) -> Dictionary:
	h.begin("smoke")
	h.assert_eq("int equality", 3, 1 + 2)
	h.assert_close("float tolerance", 0.3, 0.1 + 0.2, 1e-6)
	h.assert_true("assert_true works", true)
	h.assert_in_range("assert_in_range works", 0.5, 0.0, 1.0)
	h.assert_has("assert_has works", {"cash": 100.0}, "cash")
	var scene = load("res://main.tscn")
	h.assert_true("main.tscn loads", scene != null)
	if scene != null:
		var inst = scene.instantiate()
		h.assert_true("main.tscn instantiates", inst != null)
		if inst != null:
			inst.free()
	return h.end()
