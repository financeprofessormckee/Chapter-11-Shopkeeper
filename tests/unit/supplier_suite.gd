extends RefCounted

const Suppliers := preload("res://scripts/SupplierModel.gd")
const H := "hartmann"
const G := "greenfield"


func run(h) -> Dictionary:
	h.begin("suppliers")
	var s := Suppliers.new()
	h.assert_eq("two accounts", 2, s.roster.size())
	h.assert_eq("cash terms", "COD", s.quote(H).credit_terms)
	h.assert_close("base cost", 1, s.quote(G).unit_cost_mult)
	var inventory := preload("res://scripts/InventoryModel.gd").new(0, 10)
	h.assert_close("partial rush rounds once", 6.99, inventory.buy_stock(6.99, 0.998))
	h.assert_eq("one affordable unit", 1, inventory.stock)
	h.assert_close("insufficient cash", 0, inventory.buy_stock(6.98, 0.998))
	h.assert_true("first meeting", s.meet(H))
	h.assert_false("once", s.meet(H))
	h.assert_true("independent", s.meet(G))
	h.assert_eq("met", 52, s.quote(H).reliability)
	s.rush(H)
	h.assert_eq("rush", 49, s.quote(H).reliability)
	s.update_week(1, H, 0, 100)
	h.assert_eq("no order", 49, s.quote(H).reliability)
	h.assert_true("reset", s.meet(H))
	s.roster[H].reliability = 30
	h.assert_true("on time", s.quote(H).delivery_ok)
	s.rush(H)
	h.assert_false("delay", s.quote(H).delivery_ok)
	for i in range(11):
		s.rush(H)
	h.assert_eq("floor", 0, s.quote(H).reliability)
	h.assert_close("highest cost", 1.1, s.quote(H).unit_cost_mult)
	s.roster[G].reliability = 100
	s.update_week(2, G, 5, 100)
	h.assert_eq("ceiling", 100, s.quote(G).reliability)
	h.assert_close("lowest cost", 0.9, s.quote(G).unit_cost_mult)
	s = Suppliers.new()
	s.roster[G].reliability = 55
	h.assert_true("exact first gate", s.negotiate(G, 50))
	s.roster[G].reliability = 70
	h.assert_true("exact second gate", s.negotiate(G, 65))
	var court := preload("res://scripts/ConfidenceModel.gd").new()
	var payment := {"required": 250, "extra": 0, "missed": false}
	for week in range(1, 21):
		court.update_week(payment, true, 0.1, 500)
		var result := s.update_week(week, H, 50, 500)
		if week == 4 or week == 19:
			h.assert_false("below reliability gate %d" % week, s.negotiate(H, 100))
		if week == 5:
			h.assert_close("COD", 50, result.upfront)
			h.assert_false("below 50", s.negotiate(H, 49.9))
			h.assert_true("first upgrade", s.negotiate(H, court.confidence))
			h.assert_eq("net-15", "net-15", s.quote(H).credit_terms)
		if week == 6:
			h.assert_close("on credit", 0, result.upfront)
			h.assert_eq("three weeks", 9, s.invoices[0].due)
		if week >= 9:
			h.assert_close("one due %d" % week, 50, result.paid)
	h.assert_false("below 65", s.negotiate(H, 64.9))
	h.assert_true("second upgrade", s.negotiate(H, court.confidence))
	h.assert_eq("net-30", "net-30", s.quote(H).credit_terms)
	h.assert_false("top tier", s.negotiate(H, 100))
	var late := s.update_week(21, H, 60, 49)
	h.assert_eq("six weeks", 27, s.invoices[-1].due)
	h.assert_eq("retry", 22, s.invoices[0].due)
	h.assert_eq("late confidence", -1, late.confidence_delta)
	h.assert_eq("no consistency gain on miss", 68, s.quote(H).reliability)
	h.assert_close("retry and next bill", 100, s.update_week(22, H, 0, 100).paid)
	h.assert_close("last short term", 50, s.update_week(23, H, 0, 50).paid)
	h.assert_close("nothing early", 0, s.update_week(26, H, 0, 100).paid)
	h.assert_close("long term due", 60, s.update_week(27, H, 0, 60).paid)
	h.assert_true("cleared", s.invoices.is_empty())
	var both := preload("res://scripts/SupplierModel.gd").new()
	both.unlock("castellan")
	both.roster.castellan.tier = 1
	var split := both.update_week(4, "hartmann", 100, 1000, 45)
	h.assert_true("imports on their own terms", split.upfront == 100.0 and both.invoices.size() == 1
		and both.invoices[0].id == "castellan" and both.invoices[0].due == 7)
	h.assert_true("each earns trust", both.roster.hartmann.reliability == 51 and both.roster.castellan.reliability == 51)
	both.update_week(5, "castellan", 100, 1000, 45)
	h.assert_true("one bonus a week", both.roster.castellan.reliability == 52 and both.invoices.size() == 3)
	return h.end()
