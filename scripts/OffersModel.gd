class_name OffersModel
extends RefCounted

# Dated offers from suppliers, customers, the court and the shop, from week 16 on. Each
# has two sides that pull against each other. An offer that is turned down or left to
# lapse changes nothing. No offer draws a random number.
#
# `week` counts weeks settled in the chapter's first review, as story beats do, and
# `open` is how many weeks the offer stays on the table. An option may hold:
#   once    cash, loan, customers and reliability, changed on the day it is taken
#   weekly  terms in force for `weeks` closes. Without `weeks` they last for good, and
#           REVIEW means until the chapter's hearing
#   later   cash that comes back in the week `in` weeks after the offer was made
#   order   units wanted all at once in that week, and what running short costs
const REVIEW := -1
const OFFERS := {
	"truck": {"chapter": "ch2", "week": 7, "open": 2, "title": "One truck or four",
		"a": {"label": "Buy from Otto first", "weeks": 14,
			"weekly": {"cost": {"hartmann": 0.82}, "others": {"except": "hartmann", "change": -5}}},
		"b": {"label": "Share a truck", "once": {"cash": -1500}, "weekly": {"cost": {"all": 0.93}}}},
	"noon": {"chapter": "ch2", "week": 9, "open": 2, "title": "The noon hour",
		"a": {"label": "Feed the crews", "weekly": {"units": 45, "expense": 90, "customers": -2.0}},
		"b": {"label": "Set out a table", "weekly": {"expense": 30, "customers": 1.5}}},
	"schedule": {"chapter": "ch3", "week": 1, "open": 2, "title": "Two letters from the bank",
		"a": {"label": "Pay faster", "once": {"loan": -600}, "weekly": {"payment": 450.0}, "weeks": REVIEW},
		"b": {"label": "Pay slower", "once": {"loan": 250}, "weekly": {"payment": 150.0}, "weeks": REVIEW}},
	"shelf": {"chapter": "ch3", "week": 3, "open": 3, "title": "The shelf by the door",
		"a": {"label": "Give it to Rosa", "once": {"cash": -2400}, "weekly": {"specialty": 18, "traffic": 0.97}},
		"b": {"label": "Give it to Cass", "weekly": {"expense": -170, "reputation": -3.0,
			"only": {"id": "castellan", "change": -3}}, "weeks": 14}},
	"book": {"chapter": "ch3", "week": 6, "open": 3, "title": "On the book",
		"a": {"label": "Let people owe you", "weekly": {"traffic": 1.08, "lent": 250}, "weeks": 15,
			"later": {"in": 16, "cash": 2900}},
		"b": {"label": "Cut prices for cash", "weekly": {"expense": 130, "customers": 3.0}, "weeks": 12}},
	"backroom": {"chapter": "ch3", "week": 9, "open": 2, "title": "The back room",
		"a": {"label": "Open it to customers", "once": {"cash": -3500}, "weekly": {"expense": 40, "room": 80}},
		"b": {"label": "Rent it to Cass", "weekly": {"expense": -150, "room": -30}}},
	"savings": {"chapter": "ch4", "week": 1, "open": 2, "title": "Four and a half thousand dollars",
		"a": {"label": "Pay the bank early", "once": {"cash": -4500, "loan": -5150}},
		"b": {"label": "Lend it to June", "once": {"cash": -4500, "reliability": {"greenfield": 20}},
			"weekly": {"cost": {"greenfield": 0.92}}, "later": {"in": 9, "cash": 4500}}},
	"supper": {"chapter": "ch4", "week": 3, "open": 2, "title": "Three hundred plates",
		"a": {"label": "Sell them the supper", "once": {"cash": -400},
			"order": {"in": 3, "units": 300, "expense": 400, "reputation": -10}},
		"b": {"label": "Give them the supper", "once": {"cash": -1400, "customers": 30}}},
}

var current := {} # The offer on the table: id, the week it was made and its last week.
var answers := {} # Offer id to "a", "b" or "left".
var running: Array[Dictionary] = [] # Terms in force. `left` counts closes, and 0 means for good.
var due: Array[Dictionary] = [] # Money coming back and orders promised, by week.


static func terms(id: String, choice: String) -> Dictionary:
	return OFFERS[id][choice]


# Called as a week opens. Returns the id of an offer made this week, or "".
func open_week(week: int, chapter_id: String, settled: int, first_review: bool) -> String:
	if current and week > current.until:
		answers[current.id] = "left"
		current = {}
	for id in OFFERS:
		var offer: Dictionary = OFFERS[id]
		if first_review and offer.chapter == chapter_id and offer.week == settled and not answers.has(id):
			current = {"id": id, "week": week, "until": week + offer.open - 1}
			return id
	return ""


func price(choice: String) -> float:
	return maxf(0, -terms(current.id, choice).get("once", {}).get("cash", 0)) if current else 0.0


# Takes one side, or neither with "left". The caller applies what this returns.
func answer(choice: String, closes_left: int) -> Dictionary:
	if current.is_empty():
		return {}
	var id: String = current.id
	var made: int = current.week
	current = {}
	answers[id] = choice
	if choice == "left":
		return {}
	var option := terms(id, choice)
	if option.has("weekly"):
		var weeks: int = option.get("weeks", 0)
		running.append({"id": id, "choice": choice, "left": closes_left if weeks == REVIEW else weeks})
	for key in ["later", "order"]:
		if option.has(key):
			due.append({"id": id, "choice": choice, "week": made + int(option[key].in)})
	return option.get("once", {})


func _sum(key: String) -> float:
	return running.reduce(func(total, row): return total + terms(row.id, row.choice).weekly.get(key, 0), 0.0)


func expense() -> float:
	return _sum("expense")


func lent() -> float:
	return _sum("lent")


func room() -> float:
	return _sum("room")


func units(week: int) -> int:
	return int(_sum("units")) + int(promised(week).get("units", 0))


func specialty() -> int:
	return int(_sum("specialty"))


func traffic() -> float:
	return running.reduce(func(total, row): return total * terms(row.id, row.choice).weekly.get("traffic", 1.0), 1.0)


# What a supplier's price is multiplied by.
func cost(supplier: String) -> float:
	return running.reduce(func(total, row):
		var cut: Dictionary = terms(row.id, row.choice).weekly.get("cost", {})
		return total * cut.get(supplier, 1.0) * cut.get("all", 1.0), 1.0)


func payment(usual: float) -> float:
	for row in running:
		if terms(row.id, row.choice).weekly.has("payment"):
			return terms(row.id, row.choice).weekly.payment
	return usual


# The large order promised for a week, if there is one.
func promised(week: int) -> Dictionary:
	for row in due:
		if row.week == week and terms(row.id, row.choice).has("order"):
			return terms(row.id, row.choice).order
	return {}


# Money that comes back as this week opens.
func collect(week: int) -> float:
	var total := 0.0
	for row in due:
		if row.week == week:
			total += terms(row.id, row.choice).get("later", {}).get("cash", 0)
	due.assign(due.filter(func(row): return row.week > week or (row.week == week and terms(row.id, row.choice).has("order"))))
	return total


# What a week under these terms does to customers, reputation and each supplier.
# Called once at each close, and counts the week off.
func settle(suppliers: Array) -> Dictionary:
	var out := {"customers": _sum("customers"), "reputation": _sum("reputation"), "reliability": {}}
	for row in running:
		var weekly: Dictionary = terms(row.id, row.choice).weekly
		for id in suppliers:
			var change := 0
			if weekly.has("others") and weekly.others.except != id:
				change += int(weekly.others.change)
			if weekly.has("only") and weekly.only.id == id:
				change += int(weekly.only.change)
			if change:
				out.reliability[id] = out.reliability.get(id, 0) + change
	var kept: Array[Dictionary] = []
	for row in running:
		if row.left == 1:
			continue
		if row.left > 1:
			row.left -= 1
		kept.append(row)
	running = kept
	return out


func serialize() -> Dictionary:
	return {"current": current, "answers": answers, "running": running, "due": due}.duplicate(true)


func deserialize(data: Dictionary) -> void:
	current = data.current.duplicate(true)
	answers = data.answers.duplicate(true)
	running.assign(data.running.duplicate(true))
	due.assign(data.due.duplicate(true))
	for key in ["week", "until"]:
		if current:
			current[key] = int(current[key])
	for row in running:
		row.left = int(row.left)
	for row in due:
		row.week = int(row.week)


# A parsed slot, before it is loaded.
static func valid(data: Dictionary, week: int, roster: Dictionary) -> bool:
	for id in data.answers:
		if not OFFERS.has(id) or data.answers[id] not in ["a", "b", "left"]:
			return false
	if data.current:
		if not OFFERS.has(data.current.id) or data.answers.has(data.current.id) \
				or data.current.week > week or data.current.until < week \
				or data.current.until != data.current.week + OFFERS[data.current.id].open - 1:
			return false
	for row in data.running + data.due:
		if row.choice not in ["a", "b"] or data.answers.get(row.id) != row.choice:
			return false
	for row in data.running:
		if not terms(row.id, row.choice).has("weekly") or row.left < 0:
			return false
	for row in data.due:
		if row.week < week or not (terms(row.id, row.choice).has("later") or terms(row.id, row.choice).has("order")):
			return false
	return roster.size() > 2 or (data.answers.is_empty() and data.current.is_empty())
