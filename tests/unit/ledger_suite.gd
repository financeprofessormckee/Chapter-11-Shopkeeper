extends RefCounted

const Ledger := preload("res://scripts/LedgerModel.gd")


func run(h) -> Dictionary:
	h.begin("ledger")
	var ledger := Ledger.new(1500.0)
	ledger.record_sales(700, 350)
	var week := ledger.update_week(500, 250, 180, 150, 250)
	var expected := {
		"opening_cash": 1500, "revenue": 1200, "cogs": 600, "opex": 330,
		"net": 270, "operating_margin": 0.225, "debt_service": 250,
		"cash_change": 20, "cash": 1520, "revenue_trend": 0,
	}
	for key in expected:
		h.assert_close(key, expected[key], week[key], 1e-6)
	var empty := ledger.close_week(180, 0, 250)
	h.assert_eq("sales cleared", 0.0, empty.revenue)
	h.assert_eq("costs cleared", 0.0, empty.cogs)
	h.assert_eq("zero revenue", 0.0, empty.operating_margin)
	h.assert_eq("fixed costs still apply", 1090.0, empty.cash)
	h.assert_eq("declining trend", -1200.0, empty.revenue_trend)
	var loss := ledger.update_week(100, 150, 0, 0, 0)
	h.assert_eq("negative margin", -0.5, loss.operating_margin)
	h.assert_eq("odd window", -1100.0, loss.revenue_trend)
	ledger = Ledger.new(0)
	for i in range(1, 14):
		ledger.update_week(i, 1, 0, 0, 0)
		if i == 8:
			h.assert_eq("last four vs first four", 4.0, ledger.revenue_trend())
	h.assert_eq("bounded history", 12, ledger.revenue_history.size())
	h.assert_eq("rolling revenue", 2.0, ledger.revenue_history[0])
	h.assert_eq("rolling margin", 0.5, ledger.margin_history[0])
	h.assert_eq("rolling cash", 1.0, ledger.cash_history[0])
	h.assert_eq("six vs six", 6.0, ledger.revenue_trend())
	return h.end()
