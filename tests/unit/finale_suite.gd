extends RefCounted

# The ending's order and gating, and the promises its script has to keep.
const Player := preload("res://scripts/FinalePlayer.gd")
const ORDER := ["session", "objection", "recess", "night", "morning", "return", "ruling", "exit"]
const DUTY := "what the law is"


func run(h) -> Dictionary:
	h.begin("finale")
	_sequence(h)
	_script(h)
	_box(h)
	return h.end()


func _sequence(h) -> void:
	var p := Player.new()
	h.assert_true("nothing plays before the start", p.current() == "" and not p.finished())
	p.advance()
	h.assert_true("cannot advance before the start", p.at == -1)
	for flags in [{}, {"finale_pending": false}]:
		h.assert_true("closed without the flag", not p.start(flags) and p.current() == "")
	h.assert_true("opens with the flag", p.start({"finale_pending": true}))
	var played := []
	while not p.finished():
		played.append(p.current())
		h.assert_false("cannot restart during " + p.current(), p.start({"finale_pending": true}))
		p.advance()
	h.assert_eq("each scene once, in order", ORDER, played)
	p.advance()
	h.assert_true("nothing follows the last scene", p.finished() and p.current() == "")
	h.assert_false("cannot replay", p.start({"finale_pending": true}))


func _said(scene: Dictionary, speaker: String) -> String:
	return "\n".join(scene.lines.filter(func(e): return e.speaker == speaker).map(func(e): return e.line))


func _script(h) -> void:
	var model := preload("res://scripts/DialogueModel.gd").new()
	var files := {}
	for id in Player.SCENES:
		files[id] = model.get_finale(id)
		h.assert_true(id + " has a heading and lines", files[id].get("heading", "") != "" and files[id].lines.size() >= 5)
		# Walter must not be named before he knocks.
		if ORDER.find(id) < ORDER.find("night"):
			h.assert_eq(id + " keeps Walter back", "", _said(files[id], "Walter Finch"))
	h.assert_true("the Mayor cites the judge's duty", _said(files.objection, "Aldous Crane").contains(DUTY))
	h.assert_true("the judge returns it", _said(files.ruling, "Judge Hartwell").contains(
		"I agree, Mayor Crane, it is quite an unusual situation. However, my job is to say what the law is, not what it should be."))
	h.assert_true("motion dismissed", _said(files.ruling, "Judge Hartwell").contains("motion is dismissed"))
	h.assert_true("a busy night", _said(files["return"], "Walter Finch").contains("It was a busy night!"))
	for witness in ["Otto Hartmann", "June Greenfield", "Rosa Castellan", "Cass Pennywhistle", "Mr. Okafor", "Sam", "Mrs. Abernathy"]:
		h.assert_true(witness + " testifies", _said(files["return"], witness) != "")
	# The win screen quotes the Mayor, so the player must have heard those words.
	var look_back := model.get_finale("retrospective")
	h.assert_eq("one quote per chapter", ["mayor_ch1", "mayor_ch2", "mayor_ch3", "mayor_ch4"], look_back.quotes.map(func(q): return q.scene))
	for quote in look_back.quotes:
		h.assert_true("really said in " + quote.scene, _said({"lines": model.get_scene(quote.scene)}, "Aldous Crane").contains(quote.said))
	h.assert_eq("missing finale file is empty", {}, model.get_finale("nothing"))


# The scene player calls back once per scene, whether it was read or skipped.
func _box(h) -> void:
	var stage := Control.new()
	Engine.get_main_loop().root.add_child(stage)
	var box = preload("res://scenes/DialogueBox.tscn").instantiate()
	stage.add_child(box)
	var calls := []
	var lines := [{"speaker": "Sam", "line": "One"}, {"speaker": "Sam", "line": "Two"}]
	box.play(lines, true, "Heading", func(): calls.append("read"))
	h.assert_true("heading shown", box.heading.text == "Heading")
	box.next()
	h.assert_eq("not before the end", [], calls)
	box.next()
	box.close()
	h.assert_eq("once at the end", ["read"], calls)
	box.play(lines, true, "", func(): calls.append("skipped"))
	box.skip.pressed.emit()
	h.assert_eq("once when skipped", ["read", "skipped"], calls)
	box.play(lines, true, "", func(): calls.append("interrupted"))
	box.play(lines)
	box.close()
	h.assert_true("not when another scene replaces it", calls.size() == 2 and box.heading.text == "")
	stage.free()
