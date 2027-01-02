-- SPDX-License-Identifier: GPL-3.0-or-later
local ok, BASE = ...

-- Exercise the scheduler without changing the shared harness clock.
local scheduler, profile, order = {}, { tickMs = 100 }, {}
local env = {
	Scheduler = scheduler, Config = { profile = profile }, Visibility = {},
	Units = {}, UnitEvents = { roleUnit = { player = 1 } }, Diagnostics = {}, Fixators = {},
	Minimap = {}, Player = {}, Target = {}, DataBars = {}, ClassBar = {}, Bars = {},
	AuraBars = {}, Nameplates = {}, Group = {}, TestMode = {}, Cast = {},
}
setfenv(assert(loadfile(BASE .. "Core/Scheduler.lua")), setmetatable({ E = env }, { __index = _G }))()
local function add(key, period, due)
	scheduler:Periodic({ period = period, fallback = 500, due = due, run = function(now)
		order[#order + 1] = key .. now
	end })
end
function env.Minimap:Schedule() add("M", "mapMs", 0) end
function env.Player:Schedule() add("P", "tickMs", 0) end
function scheduler:RegisterFrameCallback(fn) self.driver = fn end
function scheduler:UnregisterFrameCallback(fn) assert(self.driver == fn); self.driver = nil end

scheduler.StartFrameTicker()
scheduler.PeriodicAlign(0)
scheduler.driver(99, 99)
ok(#order == 0, "alignment moves the initial deadline into the future")
scheduler.driver(1, 100)
add("T", "tickMs", 110)
scheduler.driver(10, 110)
ok(table.concat(order) == "P100T110", "a late registration can become the earliest task")
profile.mapMs = 100
scheduler.PeriodicAlign(110)
env.Visibility.uiHidden = true
scheduler.driver(200, 310)
env.Visibility.uiHidden = false
scheduler.driver(1, 311)
scheduler.driver(1, 312)
scheduler.driver(1, 313)
ok(table.concat(order) == "P100T110M311P312T313", "overdue ties follow registration order one per frame")
scheduler:Shutdown()
scheduler.StartFrameTicker()
scheduler.driver(1, 314)
scheduler.driver(1, 315)
scheduler.driver(1, 316)
ok(table.concat(order) == "P100T110M311P312T313M314P315", "restart registers each owner once and drops old deadlines")
