extends RefCounted


func run(h) -> Dictionary:
	h.begin("town")
	var people := preload("res://scripts/NPCModel.gd").new()
	h.assert_eq("visible cast", 8, people.directory().size())
	h.assert_false("hidden", people.directory().has("finch"))
	h.assert_eq("blocked", 0, people.apply_visit("finch"))
	h.assert_eq("unknown", 0, people.apply_visit("unknown"))
	h.assert_eq("start", 0, people.npcs.sam.affection)
	h.assert_eq("visit", 5, people.apply_visit("sam"))
	for i in range(21):
		people.apply_visit("sam")
	h.assert_eq("cap", 100, people.npcs.sam.affection)
	h.assert_eq("visit count", 22, people.npcs.sam.visits)
	h.assert_eq("independent", 0, people.npcs.vasquez.affection)
	return h.end()
