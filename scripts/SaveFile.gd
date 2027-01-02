extends RefCounted

const STATEMENT := {"revenue": 0.0, "cogs": 0.0, "upkeep": 0.0, "other": 0.0,
	"net": 0.0, "operating_margin": 0.0, "adjustment": 0.0, "debt_service": 0.0,
	"cash_change": 0.0, "opening_cash": 0.0, "cash": 0.0}

# Weeks settled before each chapter can start, with every review passed on time.
const EARLIEST := {"ch1": 0, "ch2": 8, "ch3": 18, "ch4": 30}


static func write(path: String, data: Dictionary) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var content := JSON.stringify(_numbers(data.duplicate(true), true), "", false, true)
	var stored := file.store_string(content)
	file.flush()
	var ok := stored and file.get_error() == OK
	file.close()
	if not ok or FileAccess.get_file_as_string(temp) != content:
		return false
	# On Windows, replacing an existing destination can remove it before rename.
	var backup := path + ".bak"
	var existing := FileAccess.file_exists(path)
	if existing and DirAccess.copy_absolute(path, backup) != OK:
		return false
	if DirAccess.rename_absolute(temp, path) != OK:
		if existing and not FileAccess.file_exists(path):
			DirAccess.rename_absolute(backup, path)
		return false
	if existing:
		DirAccess.remove_absolute(backup)
	return true


# Godot's full-precision decimal writer and parser can still differ by one bit.
# Only encode exceptions as IEEE-754 hex, leaving ordinary numbers readable.
static func _numbers(value, writing: bool):
	if writing and value is float:
		if JSON.parse_string(JSON.stringify(value, "", false, true)) != value:
			var bytes := PackedByteArray()
			bytes.resize(8)
			bytes.encode_double(0, value)
			return {"$f64": bytes.hex_encode()}
	elif value is Dictionary:
		if not writing and value.size() == 1 and value.get("$f64") is String:
			var hex: String = value["$f64"]
			if hex.length() == 16 and not hex.begins_with("-") and not hex.begins_with("+") \
					and hex.is_valid_hex_number(false):
				return hex.hex_decode().decode_double(0)
			return null
		for key in value:
			value[key] = _numbers(value[key], writing)
	elif value is Array:
		var items := []
		for item in value:
			items.append(_numbers(item, writing))
		return items
	return value


# Validate the entire parsed tree before touching a live model. A numeric
# example specifies whether a field must be integral. Arrays repeat one shape.
static func _matches(value, example) -> bool:
	match typeof(example):
		TYPE_CALLABLE:
			return example.call(value)
		TYPE_INT:
			return value is float and absf(value) < 9007199254740992.0 and value == floorf(value)
		TYPE_FLOAT:
			return value is float and is_finite(value)
		TYPE_DICTIONARY:
			if not value is Dictionary or value.size() != example.size():
				return false
			for key in example:
				if not value.has(key) or not _matches(value[key], example[key]):
					return false
		TYPE_ARRAY:
			if not value is Array:
				return false
			for item in value:
				if example.is_empty() or not _matches(item, example[0]):
					return false
		_:
			return typeof(value) == typeof(example)
	return true


static func _events_valid(events: Dictionary, week: int) -> bool:
	const Events := preload("res://scripts/RandomEventsModel.gd")
	var state: String = events.rng_state
	if not state.is_valid_int() or state.length() > 20 or str(int(state)) != state:
		return false
	var rows: Array = events.history
	if rows.is_empty() or rows.size() > mini(week, 7) or (events.broken and events.paid):
		return false
	var mayor := false
	for i in rows.size():
		var row: Dictionary = rows[i]
		if row.week != week - rows.size() + i + 1 or (row.week == 1 and row.id != "calm"):
			return false
		if row.id != "calm" and not Events.EVENTS.has(row.id):
			return false
		if row.adverse and not Events.ADVERSE.has(row.id):
			return false
		if row.id == "mayor":
			if mayor or row.week < 3 or row.week > 5:
				return false
			mayor = true
	return rows.back().id != "breakdown" or events.broken or events.paid


static func valid(data: Dictionary, shape: Dictionary) -> bool:
	_numbers(data, false)
	if not _matches(data.get("week"), 1) or data.week < 1:
		return false
	var fresh: bool = data.week == 1
	shape.prev_plan = {"other": 0.0, "marketing": 0.0}
	shape.last_payment = {}
	shape.last_standing = {}
	shape.statement = {}
	if not fresh:
		shape.prev_plan.merge({"order": 0.0, "specialty": 0.0, "maintenance": 0.0, "extra": 0.0,
			"capex": 0.0, "reserve": 0.0, "prepaid": 0.0})
		shape.last_payment = {"payment_made": 0.0, "principal": 0.0, "interest": 0.0,
			"required": 0.0, "extra": 0.0, "streak": 0, "missed": false}
		shape.last_standing = {"confidence": 0.0, "credit_multiplier": 0.0, "delta": 0.0,
			"paperwork_streak": 0, "sources": {"payment": 0.0, "extra": 0.0, "paperwork": 0.0,
			"margin": 0.0, "cash": 0.0, "events": 0.0, "meeting": 0.0}}
		shape.statement = STATEMENT
	for key in ["cash_history", "revenue_history", "margin_history"]:
		shape.ledger[key] = [0.0]
	shape.inventory.deliveries = [{"units": 0, "cost": 0.0, "weeks": 0, "specialty": false}]
	shape.suppliers.invoices = [{"id": "", "amount": 0.0, "due": 0, "late": false}]
	var offers = data.get("offers")
	if not offers is Dictionary or not offers.get("current") is Dictionary or not offers.get("answers") is Dictionary:
		return false
	shape.offers = {"current": {"id": "", "week": 0, "until": 0} if offers.current else {}, "answers": {},
		"running": [{"id": "", "choice": "", "left": 0}], "due": [{"id": "", "choice": "", "week": 0}]}
	for id in offers.answers:
		shape.offers.answers[id] = ""
	var chapter = data.get("chapter")
	if not chapter is Dictionary or not chapter.get("event_counts") is Dictionary:
		return false
	const Chapters := preload("res://scripts/ChapterModel.gd")
	if not chapter.get("chapter_id") is String or not Chapters.REGISTRY.has(chapter.chapter_id) \
			or not _matches(chapter.get("elapsed"), 1) or not _matches(chapter.get("deadline"), 1) \
			or not _matches(chapter.get("started"), 1):
		return false
	var rules = Chapters.REGISTRY[chapter.chapter_id]
	var completed: bool = chapter.elapsed == chapter.deadline
	shape.suppliers.roster = {}
	for id in ["hartmann", "greenfield"] + rules.SUPPLIERS:
		shape.suppliers.roster[id] = {"reliability": 0, "tier": 0, "met": false}
	shape.chapter.state.outcome = {"base": 0, "cost": 0, "bonus": 0,
		"confidence": 0.0, "verdict": ""} if completed else {}
	shape.chapter.state.warnings = [""]
	shape.chapter.event_counts = {}
	for key in chapter.event_counts:
		shape.chapter.event_counts[key] = 0
	# Snapshots have a nullable debt coverage ratio and are checked individually.
	shape.chapter.history = [_snapshot_valid]
	shape.events.history = [{"week": 1, "id": "", "adverse": false}]
	if not _matches(data, shape) or not _events_valid(data.events, int(data.week)):
		return false
	if not preload("res://scripts/OffersModel.gd").valid(data.offers, int(data.week), data.suppliers.roster):
		return false
	for id in data.people.npcs:
		var npc: Dictionary = data.people.npcs[id]
		if npc.hidden != (id == "finch" or (npc.tags.has("supplier") and not data.suppliers.roster.has(id))) or npc.visits < 0 or npc.affection < 0 or npc.affection > 100:
			return false
	var roster: Dictionary = data.suppliers.roster
	for index in [data.vendor, data.rush_vendor]:
		if index < 0 or index >= roster.size():
			return false
	for supplier in roster.values():
		if supplier.tier < 0 or supplier.tier >= preload("res://scripts/SupplierModel.gd").TERMS.size() \
				or supplier.reliability < 0 or supplier.reliability > 100:
			return false
	for invoice in data.suppliers.invoices:
		if not roster.has(invoice.id) or invoice.due < 1 or invoice.amount < 0:
			return false
	for lot in data.inventory.deliveries:
		if lot.units <= 0 or lot.weeks <= 0 or lot.cost < 0:
			return false
	var count := mini(int(data.week) - 1, preload("res://scripts/LedgerModel.gd").RING_WEEKS)
	for key in ["cash_history", "revenue_history", "margin_history"]:
		if data.ledger[key].size() != count:
			return false
	var state: Dictionary = chapter.state
	if state.primary.size() != rules.TOPICS.size() or state.commendations.size() != rules.COMMENDATIONS:
		return false
	var first: bool = chapter.chapter_id == "ch1"
	var second_review: bool = chapter.deadline != rules.DEADLINE
	# A finished chapter stays on file only while no later chapter exists.
	if (completed and rules.NEXT) or (first and chapter.started != 0) or chapter.started < EARLIEST[chapter.chapter_id] \
			or (second_review and (not rules.RETRY or chapter.deadline != Chapters.REVIEW_WEEKS)) \
			or (not completed and not _review_valid(chapter.flags, rules, second_review)) \
			or chapter.flags.finale_pending != (completed and rules.EXIT) \
			or chapter.insolvent_weeks < 0 or chapter.insolvent_weeks >= Chapters.INSOLVENCY_WEEKS:
		return false
	if chapter.elapsed < 0 or state.deadline != chapter.deadline \
			or chapter.elapsed != mini(int(data.week - 1 - chapter.started), int(chapter.deadline)) \
			or chapter.history.size() != chapter.elapsed or state.remaining != state.deadline - chapter.elapsed \
			or state.hearing_due != completed or state.status != ("completed" if completed else "active"):
		return false
	if completed and (state.outcome.verdict not in ["Pass", "Pass with warning"] + ([] if rules.EXIT else ["Partial"]) \
			or chapter.flags.probation != (state.outcome.verdict == "Partial")):
		return false
	var shop: Dictionary = data.premises
	if shop.capex_tier < 0 or shop.capex_tier > preload("res://scripts/ShopModel.gd").UPGRADES.size() \
			or shop.durability < 0 or shop.durability > 100 or data.inventory.specialty_stock < 0 \
			or data.inventory.specialty_value < 0 or data.specialty_units < 0 \
			or (not rules.EXPANSION and (shop.capex_tier > 0 or data.inventory.specialty_launched)):
		return false
	return data.debt.probation == chapter.flags.probation and data.debt.punitive == chapter.flags.punitive and data.order_units >= 0 \
		and data.inventory.stock >= 0 and data.inventory.price > 0 and data.debt.principal >= 0 \
		and data.court.confidence >= 0 and data.court.confidence <= 100


# A second review follows a failure. At the exit it can also follow a partial.
static func _review_valid(flags: Dictionary, rules, second_review: bool) -> bool:
	if flags.punitive or not rules.EXIT:
		return flags.punitive == second_review and not (flags.punitive and flags.probation)
	return flags.probation or not second_review


static func _snapshot_valid(row) -> bool:
	if not row is Dictionary:
		return false
	return _matches(row, {"cash": 0.0, "reserve": 0.0, "revenue": 0.0, "operating_margin": 0.0,
		"net": 0.0, "principal": 0.0, "payment_streak": 0, "missed_this_week": false,
		"dscr": null if row.get("dscr") == null else 0.0, "turnover": 0.0, "customer_base": 0.0,
		"reputation": 0.0, "condition": 0.0, "equipment_durability": null if row.get("equipment_durability") == null else 0.0, "confidence": 0.0,
		"supplier_reliability_best": 0, "supplier_reliability_avg": 0.0, "suppliers_on_credit": 0,
		"capex_tier": 0, "specialty_launched": false, "stockout_week": false})
