local ok = ...

------------------------------------------------------- /mui perf probe (Perf.lua)
-- Last on purpose: the ring stays on (its default) through every section above,
-- so a counting site that names a missing bucket field fails there.
do
	local logs = {}
	local savedLog = common.LogInfo
	common.LogInfo = function(_, m) logs[#logs + 1] = m end
	local function tail() return logs[#logs] end
	E.Diagnostics.StartupReport("frames+modules", 100, 103, 107)
	ok(tail():find("firstMs=3 secondMs=4 totalMs=7", 1, true), "startup reports non-overlapping wall times")

	local before = #logs
	E.Diagnostics.RecordGroupInit("raid", E.Diagnostics.StartupTime(), 24)
	E.Diagnostics.RecordGroupInit("effects", E.Diagnostics.StartupTime(), 6)
	E.Diagnostics.RecordGroupInit("effects", E.Diagnostics.StartupTime(), 2)
	ok(#logs == before, "group initialization defers logging outside frame context")
	E.Diagnostics.PerfOnSecond()
	local phases = table.concat(logs, "\n", before+1)
	ok(phases:find("phase=raid created=24") and phases:find("phase=effects created=8"),
		"group initialization separates member and icon counts")
	-- frames: counted before OnFrame's hidden-UI return; frame context never logs
	local b0 = E.Diagnostics.muiPerfB
	local fr0 = b0.fr
	local savedHidden = E.Visibility.uiHidden
	E.Visibility.uiHidden = true
	E.Scheduler.OnFrame(16, 0)
	E.Visibility.uiHidden = savedHidden
	ok(E.Diagnostics.muiPerfB == b0 and b0.fr == fr0 + 1, "perf: OnFrame counts a frame with the UI hidden")
	local nlog = #logs
	E.Diagnostics.PerfOnFrame(250, 0)
	ok(E.Diagnostics.muiPerfB.elMax >= 250 and E.Diagnostics.muiPerfB.el100 >= 1, "perf: elapsed max and slow frames recorded")
	E.Diagnostics.PerfOnFrame(3000, 0) -- three whole seconds: the ring advances
	ok(E.Diagnostics.muiPerfB ~= b0 and E.Diagnostics.muiPerfB.fr == 1 and E.Diagnostics.muiPerfB.s >= b0.s + 3,
		"perf: seconds from summed elapsedMs advance the ring (s " .. tostring(b0.s) .. " -> "
			.. tostring(E.Diagnostics.muiPerfB.s) .. ")")
	ok(#logs == nlog, "perf: frame context writes no log line")

	-- dispatchUnit: one call, one refresh per watching role, per-frame max
	local savedW, savedP, savedT = E.UnitEvents.unitWatchers[77], E.UnitEvents.roleRefresh.player, E.UnitEvents.roleRefresh.tot
	local runs = 0
	E.UnitEvents.roleRefresh.player = function() runs = runs + 1 end
	E.UnitEvents.roleRefresh.tot    = function() runs = runs + 1 end
	E.UnitEvents.unitWatchers[77] = { player = true, tot = true }
	local b = E.Diagnostics.muiPerfB
	local du0, pl0, tt0 = b.du, b.rPl, b.rTt
	E.UnitEvents.DispatchUnit(77)
	E.UnitEvents.DispatchUnit(77)
	ok(runs == 4 and b.du == du0 + 2 and b.rPl == pl0 + 2 and b.rTt == tt0 + 2,
		"perf: dispatchUnit counts its calls and each role it refreshes")
	E.Diagnostics.PerfOnFrame(1, 0)
	ok(b.duMax >= 2 and b.duf == 0, "perf: calls between two frames become the per-frame max")
	E.UnitEvents.unitWatchers[77], E.UnitEvents.roleRefresh.player, E.UnitEvents.roleRefresh.tot = savedW, savedP, savedT

	-- a unit change refreshes its role once, and the ring counts it
	local savedR = E.UnitEvents.roleRefresh.raid1
	E.UnitEvents.roleRefresh.raid1 = function() end
	local ra0 = b.rRa
	E.UnitEvents.SetRoleUnit("raid1", 9001)
	ok(b.rRa == ra0 + 1, "perf: PostUnitChanged counts the role refresh (" .. tostring(b.rRa - ra0) .. ")")
	E.UnitEvents.SetRoleUnit("raid1", nil)
	E.UnitEvents.roleRefresh.raid1 = savedR

	-- the engine's verdict dumps the recent seconds, at most once per 10 s
	nlog = #logs
	E.Diagnostics.OnPerfReducePerformance({ sysName = "ModernUI", timeMs = 4.5, deltaFps = 7, maxDeltaFps = 9 })
	ok(logs[nlog + 1] and logs[nlog + 1]:find("^%[perf%] REDUCE sys=ModernUI timeMs=4.50 dFps=7.0 maxDFps=9.0"),
		"perf: REDUCE header (" .. tostring(logs[nlog + 1]) .. ")")
	ok(logs[nlog + 2] and logs[nlog + 2]:find("^%[perf%] legend:") and tail():find("^%[perf%] s=%d+ fr=%d+"),
		"perf: REDUCE dumps the legend and the recent buckets")
	nlog = #logs
	E.Diagnostics.OnPerfReducePerformance({ sysName = "Other", timeMs = 1, deltaFps = 1, maxDeltaFps = 1 })
	ok(#logs == nlog + 1, "perf: a second verdict within 10 s logs the header only")
	PUMP(10000)
	nlog = #logs
	E.Diagnostics.OnPerfReducePerformance({ sysName = "Other", timeMs = 2, deltaFps = 3, maxDeltaFps = 2 })
	ok(#logs > nlog + 2, "perf: after 10 s the next verdict dumps again")

	-- the frame handler going quiet is logged from the second timer
	E.Diagnostics.PerfOnSecond()
	for _ = 1, 4 do E.Diagnostics.PerfOnSecond() end
	E.Diagnostics.PerfOnFrame(1, 0)
	E.Diagnostics.PerfOnSecond()
	ok(tail() and tail():find("^%[perf%] no frames for 4 s"), "perf: frame silence logged (" .. tostring(tail()) .. ")")

	-- /mui perf: status; on registers the raw streams, off removes them
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf") })
	local m = CHAT_TAIL()
	ok(m and m.msg:find("ring=on raw=off", 1, true)
			and m.msg:find("ModernUI n=1 t=4.50 dfps=9.0; Other n=2 t=2.00 dfps=3.0", 1, true),
		"/mui perf status (" .. tostring(m and m.msg) .. ")")
	local mana0 = HANDLERS("EVENT_OBJECT_MANA_CHANGED")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf on") })
	ok(HANDLERS("EVENT_OBJECT_MANA_CHANGED") == mana0 + 1, "/mui perf on registers the raw counters")
	b = E.Diagnostics.muiPerfB
	local bf0, bi0, ev0 = b.eBf, b.eBi, b.ev
	FIRE("EVENT_OBJECT_BUFF_ADDED", { objectId = 5, isNeedVisualize = false })
	FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = 5, isNeedVisualize = true })
	ok(b.eBf == bf0 + 2 and b.eBi == bi0 + 1 and b.ev == ev0 + 2,
		"perf: raw buff deliveries counted, invisible ones apart")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf off") })
	ok(HANDLERS("EVENT_OBJECT_MANA_CHANGED") == mana0 and E.Diagnostics.muiPerfB == nil,
		"/mui perf off unregisters the raw counters and stops the ring")
	E.UnitEvents.DispatchUnit(nil)
	E.Scheduler.OnFrame(16, 0)
	ok(E.Diagnostics.muiPerfB == nil, "perf: counting sites are inert while off")

	-- /mui perf buffs compares GetBuffInfo against the batch GetBuffsInfo
	local savedB, savedBI, savedBsI = object.GetBuffs, object.GetBuffInfo, object.GetBuffsInfo
	object.GetBuffs = function() return { 11, 12 } end
	object.GetBuffInfo = function(id) return { id = id, name = "b", texture = "t" } end
	object.GetBuffsInfo = function()
		return { [11] = { id = 11, name = "b", texture = "t" }, [12] = { name = "b", texture = "t" } }
	end
	nlog = #logs
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf buffs") })
	ok(logs[nlog + 1] == "[perf] buffs n=2 batchHits=2 batchWithId=1 sameKeys=1"
			and logs[nlog + 2] == "[perf] buffs diff one{id,name,texture} batch{name,texture}",
		"/mui perf buffs reports the batch fields (" .. tostring(logs[nlog + 1]) .. ")")
	object.GetBuffs, object.GetBuffInfo, object.GetBuffsInfo = savedB, savedBI, savedBsI

	common.LogInfo = savedLog
end
