extends RefCounted

const Chapter := preload("res://scripts/ChapterModel.gd")


func run(h) -> Dictionary:
	h.begin("chapter")
	var expected := [["Pass", "Partial", "Fail", "Fail", "Fail"],
		["Pass", "Pass with warning", "Partial", "Fail", "Fail"]]
	for tier in [0, 1]:
		var confidence := 65.0 if tier else 64.99
		for misses in range(5):
			var result := Chapter.verdict(misses, confidence, 0)
			var tag := "%d misses at %.2f" % [misses, confidence]
			h.assert_eq(tag, expected[tier][misses], result.verdict)
			h.assert_close(tag + " adjustment", confidence + [
				[10,-5,-15,-15,-15], [10,-6,-15,-15,-15]][tier][misses], result.confidence)
	h.assert_close("cap", 100, Chapter.verdict(0, 99, 3).confidence)
	h.assert_close("floor", 0, Chapter.verdict(4, 1, 0).confidence)
	for offset in [-1, 0, 1]:
		var chapter := Chapter.new()
		var data := {"cash": 1500 + offset * 0.01, "operating_margin": offset * 0.001,
			"missed_this_week": false, "supplier_reliability_best": 40 + offset,
			"customer_base": 240 + offset * 0.01, "condition": 40 + offset * 0.01,
			"confidence": 65, "revenue": 100.0}
		chapter.start_chapter("ch1", data)
		chapter.record_event("test")
		var score := {}
		for week in range(1, 9):
			data.missed_this_week = week == 4 or (week == 5 and offset < 0)
			data.operating_margin = -0.01 if week == 5 else offset * 0.001
			data.revenue = 100.0 + (offset if week > 4 else 0)
			score = chapter.on_week_end(data)
			if week in [4, 5]:
				h.assert_eq("risk week %d" % week, week == 5, score.primary[2].at_risk)
			h.assert_eq("deadline %d" % week, week == 8, score.hearing_due)
		for item in score.primary:
			h.assert_eq(item.label, offset >= 0, item.met)
		h.assert_eq("strict revenue growth", offset > 0, score.commendations[0].met)
		for i in [1, 2]:
			h.assert_eq("praise %d" % i, offset >= 0, score.commendations[i].met)
		h.assert_eq("bonuses", [0, 4, 6][offset + 1], score.outcome.bonus)
		h.assert_true("no replay", chapter.on_week_end(data).is_empty())
		h.assert_eq("events", 1, chapter.event_counts.test)
		chapter.start_chapter("ch1", data)
		h.assert_true("fresh history", chapter.history.is_empty() and chapter.event_counts.is_empty())
		for i in range(12):
			chapter.history.append(data.duplicate())
		chapter.history[0].cash = -1
		chapter.on_week_end(data)
		h.assert_eq("bounded", 12, chapter.history.size())
		h.assert_close("oldest evicted", data.cash, chapter.history.front().cash)
	return h.end()
