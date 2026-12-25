extends Control

# Shows one entry at a time. A scene covers the dashboard until it is finished or
# skipped. A single visit line leaves the dashboard usable underneath.
var queue := []
var current := {}
var previous_focus: Control
var finished := Callable() # Called once when a scene ends or is skipped.
@onready var shade: ColorRect = $Shade
@onready var heading: Label = $Heading
@onready var portrait: TextureRect = $Panel/Row/Portrait # Hidden until art exists.
@onready var speaker: Label = $Panel/Row/Text/Speaker
@onready var line: RichTextLabel = $Panel/Row/Text/Line
@onready var choices: HBoxContainer = $Panel/Row/Text/Buttons/Choices
@onready var skip: Button = $Panel/Row/Text/Buttons/Skip
@onready var advance: Button = $Panel/Row/Text/Buttons/Continue


func _ready() -> void:
	hide()
	advance.pressed.connect(next)
	skip.pressed.connect(close)


func play(entries: Array, covers := true, title := "", then := Callable()) -> void:
	if entries.is_empty():
		return
	finished = Callable() # An interrupted scene does not count as finished.
	close()
	finished = then
	heading.text = title
	queue = entries.duplicate(true)
	previous_focus = get_viewport().gui_get_focus_owner()
	shade.visible = covers
	_lock(covers)
	show()
	next()


func next() -> void:
	if queue.is_empty():
		close()
		return
	current = queue.pop_front()
	speaker.text = current.speaker
	speaker.visible = current.speaker != ""
	line.text = current.line
	for button in choices.get_children():
		choices.remove_child(button)
		button.queue_free()
	for choice in current.get("choices", []):
		var button := Button.new()
		button.text = choice.label
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(_choose.bind(choice))
		choices.add_child(button)
	var asking := choices.get_child_count() > 0
	advance.visible = not asking
	advance.text = "Close" if queue.is_empty() else "Continue"
	skip.visible = shade.visible and (asking or not queue.is_empty())
	if shade.visible:
		(choices.get_child(0) if asking else advance).grab_focus()


func _choose(choice: Dictionary) -> void:
	queue = choice.reply + queue
	next()


func close() -> void:
	if not visible:
		return
	hide()
	queue = []
	_lock(false)
	if shade.visible and is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree() \
			and get_parent().is_ancestor_of(previous_focus):
		previous_focus.grab_focus()
	var then := finished
	finished = Callable()
	if then.is_valid():
		then.call()


# The shade stops the mouse. This stops Tab and Space reaching the dashboard.
func _lock(locked: bool) -> void:
	for sibling in get_parent().get_children():
		if sibling is Control and sibling != self:
			sibling.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if locked else FOCUS_BEHAVIOR_INHERITED
