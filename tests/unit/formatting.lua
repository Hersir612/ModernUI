local ok = ...

------------------------------------------- colour/number helpers (reused buffers)
-- hpFillColor and dimColorAlpha hand back a REUSED table instead of a fresh one
-- (they run per unit frame and per party/raid slot on every tick). These pin the
-- contract that makes that safe: the values are correct, the source colours are
-- never mutated, and a second call re-fills the buffer instead of freezing it.
do
	local savedSettings = E.Config.profile
	E.Config.profile = {
		hpGradient = true,
		colors = { deadFill = { r = 1, g = 1, b = 1, a = 1 },
			invulnerable = { r = 0.9, g = 0.8, b = 0.4, a = 1 } },
	}
	local CLASS = { r = 0.1, g = 0.2, b = 0.9, a = 1 }
	local function info(pct) return { valuePercents = pct } end
	local function near(a, b) return math.abs(a - b) < 0.0001 end

	local c0 = E.Bars.HpFillColor(info(0), false, CLASS)
	ok(near(c0.r, 0.85) and near(c0.g, 0.15), "gradient at 0% is the low colour")
	local c50 = E.Bars.HpFillColor(info(50), false, CLASS)
	ok(near(c50.r, 0.95) and near(c50.g, 0.80), "gradient at 50% is the mid colour")
	local c100 = E.Bars.HpFillColor(info(100), false, CLASS)
	ok(near(c100.r, CLASS.r) and near(c100.b, CLASS.b), "gradient at 100% is the class colour")
	local c25 = E.Bars.HpFillColor(info(25), false, CLASS)
	ok(c25.r > 0.85 and c25.r < 0.95, "gradient midway blends low->mid")
	-- the buffer must not have frozen on an earlier value
	ok(near(E.Bars.HpFillColor(info(0), false, CLASS).r, 0.85), "gradient buffer re-fills per call")
	ok(near(CLASS.r, 0.1) and near(CLASS.a, 1), "gradient never mutates the class colour")

	local dim = E.Bars.DimColorAlpha(CLASS, 0.5)
	ok(near(dim.a, 0.5) and near(dim.r, CLASS.r), "dimColorAlpha scales alpha only")
	ok(near(CLASS.a, 1), "dimColorAlpha leaves the source colour untouched")
	local other = E.Bars.DimColorAlpha({ r = 0.3, g = 0.4, b = 0.5, a = 0.8 }, 0.5)
	ok(near(other.r, 0.3) and near(other.a, 0.4), "dim buffer re-fills per call")
	ok(E.Bars.DimColorAlpha(CLASS, 1) == CLASS, "mul >= 1 passes the colour through unchanged")

	E.Config.profile.hpGradient = false
	ok(E.Bars.HpFillColor(info(10), false, CLASS) == CLASS, "gradient off returns the class colour itself")
	ok(E.Bars.HpFillColor(info(10), true, CLASS) == E.Config.profile.colors.deadFill, "dead wins over gradient")

	-- formatNumber: constant suffix tables + pre-built formats, same output as the
	-- per-call concatenation it replaced.
	ok(E.Units.FormatNumber(999, "METRIC", 0) == "999", "sub-1000 prints as an integer")
	ok(E.Units.FormatNumber(1500, "METRIC", 1) == "1.5k", "metric suffix at 1k")
	ok(E.Units.FormatNumber(2500000, "METRIC", 2) == "2.50M", "metric suffix at 1M with decimals")
	ok(E.Units.FormatNumber(2500000, "ENGLISH", 1) == "2.5M", "english suffix table")
	ok(E.Units.FormatNumber(1500, "NONE", 0) == "1500", "NONE style never scales")
	ok(E.Units.FormatNumber(-1500, "METRIC", 1) == "-1.5k", "negatives keep their sign")
	ok(E.Units.FormatNumber(12, "METRIC", 2) == "12.00", "decimals below the scale threshold")
	ok(E.Units.FormatNumber(1500, "METRIC", 5) == "1.50000k", "decimals outside 0..3 still work")

	E.Config.profile = savedSettings
end

------------------------------------------- setFillPercent: skip identical snaps
-- The non-smooth branch used to Get+SetPlacementPlain on every call, i.e. for
-- every bar on every unit tick even when the width never moved. It now keeps its
-- own memo (separate from the smooth one, which doubles as the cleanup set).
do
	local savedSettings = E.Config.profile
	E.Config.profile = { smoothbars = false, barWidth = 100 }
	local sets, plays = 0, 0
	local fill = {
		width = 0,
		GetPlacementPlain = function(self) return { sizeX = self.width } end,
		SetPlacementPlain = function(self, p) sets = sets + 1; self.width = p.sizeX end,
		FinishResizeEffect = function() end,
		PlayResizeEffect = function() plays = plays + 1 end,
	}

	E.Bars.SetFillPercent(fill, 50, 100)
	ok(sets == 1 and fill.width == 50, "first snap writes the width")
	E.Bars.SetFillPercent(fill, 50, 100)
	ok(sets == 1, "unchanged width skips the placement round-trip")
	E.Bars.SetFillPercent(fill, 75, 100)
	ok(sets == 2 and fill.width == 75, "a changed width writes again")

	E.Config.profile.smoothbars = true
	E.Bars.SetFillPercent(fill, 20, 100)
	ok(plays == 1 and sets == 2, "smooth path animates in the engine, no snap")
	E.Bars.SetFillPercent(fill, 20, 100)
	ok(plays == 1, "smooth path skips an unchanged target")

	E.Config.profile.smoothbars = false
	E.Bars.SmoothBarsOnFrameTick(16)
	ok(fill.width == 20, "toggling smoothbars off snaps the tracked fill to its target")
	local before = sets
	E.Bars.SetFillPercent(fill, 20, 100)
	ok(sets == before, "the snap guard is primed from the cleanup, not from a stale width")
	E.Bars.SetFillPercent(fill, 40, 100)
	ok(fill.width == 40, "and a real change still lands after the toggle")

	E.Config.profile = savedSettings
end
