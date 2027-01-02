-- SPDX-License-Identifier: GPL-3.0-or-later
-- Isolated clock: keep the original scenarios and their budgets independent.
local world, addObj, fire, frame, scenario, player, setTarget = ...
local np, cfg = E.Nameplates, E.Config.profile
cfg.nameplatesEnabled, cfg.npCombatOnly, cfg.npEnemyNpcCap = true, true, 10
local ids = world.units
for i = 1, 60 do
	ids[i] = 5000 + i
	addObj(ids[i], { name = "Mob" .. i, enemy = true, dist = 10 + i % 20 })
end
np.ApplyNameplatesSettings()
local function status(id, value)
	world.objs[id].combat = value
	fire("EVENT_OBJECT_COMBAT_STATUS_CHANGED", { objectId = id, inCombat = value })
end

local function measure(name, budget, body)
	local before = np.npStat.recons
	local r = scenario(name, function()
		body()
		assert(np.npStat.recons == before, "synchronous sweep during " .. name)
		frame(16) -- Includes the delayed flush and widget work in this window.
	end)
	print(string.format("%s\n    engine %d  widget %d  delivered %d  frameMax %d  windowMax %d  recoveries %d",
		name, r.engine, r.widget, r.delivered, r.frameMax, r.windowMax, r.recoveries))
	assert(np.npStat.recons == before + 1 and r.EC["avatar.GetUnitList"] == 1, name)
	assert(r.delivered == budget.delivered and r.windowMax == r.engine + r.widget, name)
	for metric, limit in pairs(budget) do
		assert(r[metric] <= limit, name .. " exceeds " .. metric .. " budget " .. limit)
	end
end

measure("S14 combat entry, 30 of 60 NPCs", {
	engine = 755, widget = 873, delivered = 31, frameMax = 0, windowMax = 1628, recoveries = 1,
}, function()
	status(player, true)
	for i = 1, 30 do status(ids[i], true) end
end)
assert(np.npRoster:Count() == 10)
-- Distance 10..14, then the first of two ties at distance 15.
for _, i in ipairs({ 20, 1, 21, 2, 22, 3, 23, 4, 24, 5 }) do
	assert(np.npRoster:Get(ids[i]), "wrong plate priority " .. i)
end
measure("S15 simultaneous relation changes", {
	engine = 483, widget = 31, delivered = 30, frameMax = 0, windowMax = 514, recoveries = 0,
}, function()
	for i = 1, 30 do fire("EVENT_UNIT_RELATION_CHANGED", { unitId = ids[i] }) end
end)
assert(np.npRoster:Count() == 10)
measure("S16 combat exit, 30 of 60 NPCs", {
	engine = 421, widget = 202, delivered = 31, frameMax = 26, windowMax = 623, recoveries = 1,
}, function()
	for i = 1, 30 do status(ids[i], false) end
	status(player, false)
end)
assert(np.npRoster:IsEmpty())

-- The latest state wins, including missed exits and a despawn before the flush.
local first, second = ids[1], ids[2]
status(first, true)
status(first, true)
world.objs[first].combat = false
status(second, true)
world.objs[second] = nil
frame(16)
assert(np.npRoster:IsEmpty())
status(first, true)
frame(16)
assert(np.npRoster:Get(first))
world.objs[first].combat = false
np.NpEnforceTick()
assert(np.npRoster:IsEmpty(), "periodic repair of a missed exit")

-- Spawns, changes of faction and combat events share the same ranking.
local mixed = np.npStat.recons
addObj(second, { name = "Replacement", enemy = true, dist = 3 })
fire("EVENT_UNITS_CHANGED", { spawned = { second }, despawned = { second } })
status(second, true)
fire("EVENT_UNIT_FACTION_CHANGED", { unitId = second })
fire("EVENT_UNIT_RELATION_CHANGED", { unitId = second })
assert(not np.npRoster:Get(second))
frame(16)
assert(np.npStat.recons == mixed + 1 and np.npRoster:Get(second).dist == 3)
world.objs[second].enemy = false
fire("EVENT_UNIT_RELATION_CHANGED", { unitId = second })
frame(16)
local changed = np.npRoster:Get(second)
assert(not changed or changed.utype ~= "ENEMY_NPC", "stale type on recycled id")

-- A target change can satisfy the pending request synchronously.
local before = np.npStat.recons
for i = 3, 30 do status(ids[i], true) end
setTarget(ids[59])
frame(16)
assert(np.npStat.recons == before + 1 and np.npRoster:Count() == 10 and np.npRoster:Get(ids[59]))
setTarget(nil)

-- A type change can precede a fresh START in the same frame. Even a repeated
-- relation notification must not discard that cast when rebuilding the plate.
local function checkCasts()
	local friend, progress = object.IsFriend, unit.GetMobActionProgress
	local id = ids[3]
	object.IsFriend = function(who)
		if who == id then return false end
		return friend(who)
	end
	local function start()
		fire("EVENT_MOB_ACTION_PROGRESS_START", { id = id, name = {ws="Shock"}, duration = 5000 })
	end
	local function change(enemy)
		world.objs[id].enemy = enemy
		fire("EVENT_UNIT_RELATION_CHANGED", { unitId = id })
	end
	setTarget(id)
	start()
	change(false)
	frame(16)
	assert(np.npRoster:Get(id).utype == "NEUTRAL_NPC" and not E.Cast.mobCasts[id], "discard pre-change cast")
	change(true)
	start()
	local fresh = E.Cast.mobCasts[id]
	fire("EVENT_UNIT_FACTION_CHANGED", { unitId = id })
	frame(16)
	local rec = assert(np.npRoster:Get(id))
	assert(rec.utype == "ENEMY_NPC" and rec.h.cast._shown and E.Cast.targetCast.active
		and fresh and E.Cast.mobCasts[id] == fresh, "new cast must survive deferred type change")
	setTarget(nil)

	-- Return eligibility depends on the spawn time, not the next frame.
	local probes = 0
	unit.GetMobActionProgress = function(who)
		assert(who == id)
		probes = probes + 1
		return { name = {ws="Shock"}, duration = 5000, progress = 1600 }
	end
	local function returnAfter(ms, leaveAgain)
		local mob = world.objs[id]
		start()
		assert(table.remove(ids, 3) == id)
		world.objs[id] = nil
		fire("EVENT_UNITS_CHANGED", { despawned = {id}, spawned = {} })
		frame(ms)
		table.insert(ids, 3, id)
		world.objs[id] = mob
		fire("EVENT_UNITS_CHANGED", { spawned = {id} })
		if leaveAgain then
			fire("EVENT_UNITS_CHANGED", { despawned = {id} })
			fire("EVENT_UNITS_CHANGED", { spawned = {id} })
		end
		assert(probes == 0, "return probe ran before ranking")
		frame(16)
		local resumed = ms <= np.NP_CAST_RETURN_MS and not leaveAgain
		local showing = not not np.npRoster:Get(id).castOn
		assert(probes == (resumed and 1 or 0) and showing == resumed,
			"wrong cast recovery at " .. ms)
		probes = 0
	end
	cfg.npCastRecover = false
	cfg.npEnemyNpcCap = 60
	returnAfter(1485, false)
	returnAfter(1500, false)
	returnAfter(1501, false)
	returnAfter(1490, true)
	cfg.npEnemyNpcCap = 10
	object.IsFriend, unit.GetMobActionProgress = friend, progress
end
checkCasts()

local function noLatePass(action)
	status(first, true)
	action()
	local after = np.npStat.recons
	frame(16)
	assert(np.npStat.recons == after, "late sweep after reset")
end
noLatePass(function() fire("EVENT_AVATAR_ZONE_CHANGED", {}) end)
assert(np.npRoster:IsEmpty())
noLatePass(function() E.Config.ApplyAllRefresh() end)
noLatePass(function()
	cfg.nameplatesEnabled = false
	np.ApplyNameplatesSettings()
	cfg.nameplatesEnabled = true
end)
assert(np.npRoster:IsEmpty())
cfg.npEnemyNpcCap = 0
status(first, true)
assert(np.npRoster:Get(first), "uncapped entry must be immediate")
status(first, false)
assert(not np.npRoster:Get(first), "uncapped exit must be immediate")
cfg.npEnemyNpcCap = 10
noLatePass(function() E:Shutdown() end)
assert(not next(np.delays))
print("combat quotas, target, lifecycle and missed exit: passed")
