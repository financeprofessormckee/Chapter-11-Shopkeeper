class_name NPCModel
extends RefCounted

# Local adaptation of Galt Valley's per-character affection and visit model.
const AFFECTION_PER_VISIT := 5
var npcs := {}


func _init() -> void:
	_add("vasquez", "Ms. Vasquez", "Loan officer", ["mentor", "supportive"])
	_add("hartwell", "Judge Hartwell", "Judge", ["analytical"])
	_add("crane", "Aldous Crane", "Mayor", ["friendly"])
	_add("hartmann", "Otto Hartmann", "Hartmann & Sons", ["supplier", "staples"])
	_add("greenfield", "June Greenfield", "Greenfield Farms", ["supplier", "produce"])
	_add("abernathy", "Mrs. Abernathy", "Retiree", ["regular"])
	_add("sam", "Sam", "Teenager", ["regular"])
	_add("okafor", "Mr. Okafor", "Contractor", ["regular"])
	_add("castellan", "Rosa Castellan", "Castellan Imports", ["supplier", "specialty"], true)
	_add("pennywhistle", "Cass Pennywhistle", "Pennywhistle Supply", ["supplier", "discount"], true)
	_add("finch", "Walter Finch", "Dad", ["family"], true)


func _add(id: String, title: String, role: String, tags: Array, hidden := false) -> void:
	npcs[id] = {"name": title, "role": role, "tags": tags, "hidden": hidden,
		"affection": 0, "visits": 0}


func directory() -> Dictionary:
	var visible := {}
	for id in npcs:
		if not npcs[id].hidden:
			visible[id] = npcs[id]
	return visible


func introduce(id: String) -> void:
	npcs[id].hidden = false


func apply_visit(id: String) -> int:
	if not npcs.has(id) or npcs[id].hidden:
		return 0
	var npc: Dictionary = npcs[id]
	var before: int = npc.affection
	npc.affection = clampi(before + AFFECTION_PER_VISIT, 0, 100)
	npc.visits += 1
	return npc.affection - before


func serialize() -> Dictionary:
	return {"npcs": npcs}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	for id in npcs:
		npcs[id] = data.npcs[id].duplicate(true)
	for npc in npcs.values():
		npc.affection = int(npc.affection)
		npc.visits = int(npc.visits)
