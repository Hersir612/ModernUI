-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run with the real oUF dispatcher, bound frames and a separate world clock.
local world, setTarget, fire, frame, removeBuff, mob = ...
local id = avatar.GetId()
local unitData = world.objs[id]
local profile = E.Config.profile
profile.textFormat, profile.smoothbars = "percent", false
profile.showPlayerBuffs, profile.showTargetBuffs, profile.showToT = true, true, true
profile.useStockTarget, profile.useStockBuffs, profile.useStockToT = false, false, false
unitData.target = id
setTarget(id)
fire("EVENT_AVATAR_TARGET_TARGET_CHANGED", {})
assert(E.UnitEvents.roleUnit.tot == id and E.UnitEvents.roleUnit.target == id)
local bars = { E.Player.wtPlayerHPText, E.Target.wtTargetHPText, E.Target.wtToTHPText }
local strips = { E.Player.wtPlayerBuffs, E.Target.wtTargetBuffs, E.Target.wtToTBuffs }
for _, bar in ipairs(bars) do
	bar.SetVal = function(w, _, value) w._text = userMods.FromWString(value) end
end
E.Player.RefreshPlayer()
E.Scheduler.PeriodicAlign(common.GetAbsTimeMs())
local bid = unitData.buffs[2]
local function stacks(count)
	world.buffs[bid].stackCount = count
	fire("EVENT_OBJECT_BUFF_CHANGED", { objectId = id, buffId = bid, isNeedVisualize = true })
end
local function health(pct)
	unitData.hp = unitData.hpMax * pct / 100
	fire("EVENT_OBJECT_HEALTH_CHANGED", { id = id })
end
local function check(count, pct)
	for i, strip in ipairs(strips) do
		assert(strip[2].slot._shown and strip[2].state.buffId == bid and strip[2].state.stackCount == count,
			"wrong aura on frame " .. i)
		if pct then assert(bars[i]._text == pct .. "%", "wrong health on frame " .. i) end
	end
end

-- No periodic paint is due during this burst.
local getHP, getMP, getName = object.GetHealthInfo, object.GetManaInfo, object.GetName
local function unexpected() error("aura-only event read unrelated unit data") end
object.GetHealthInfo, object.GetManaInfo, object.GetName = unexpected, unexpected, unexpected
stacks(2)
check(2)
object.GetHealthInfo, object.GetManaInfo, object.GetName = getHP, getMP, getName
health(81)
frame(2)
check(2, 81)

frame(2)
health(70)
health(61)
stacks(3)
check(3, 61)
frame(2)
stacks(4)
stacks(5)
health(48)
frame(2)
check(5, 48)

-- The old target is still the player. A pending removal must follow the
-- remaining roles without repainting the new target with the player's data.
frame(2)
stacks(6)
removeBuff(id, bid)
fire("EVENT_OBJECT_BUFF_REMOVED", { objectId = id, buffId = bid, isNeedVisualize = true })
setTarget(mob)
local targetStrip = E.Target.wtTargetBuffs
local firstDebuff = targetStrip[#targetStrip / 2 + 1]
local previous = firstDebuff.state.buffId
assert(previous and firstDebuff.slot._shown)
frame(2)
assert(strips[1][2].state.buffId == unitData.buffs[2] and strips[3][2].state.buffId == unitData.buffs[2])
assert(firstDebuff.state.buffId == previous and firstDebuff.slot._shown)

-- A morph changes the name without changing the oUF role. The same id
-- can also disappear and reappear before a frame observes an empty role.
profile.showLevel = false
local target = E.Target
for _, label in ipairs({target.wtTargetName, target.wtToTName}) do
	label.SetVal = function(w, _, value) w._text = userMods.FromWString(value) end
end
world.objs[mob].target = mob
fire("EVENT_AVATAR_TARGET_TARGET_CHANGED", {})
assert(E.UnitEvents.roleUnit.tot == mob)
world.objs[mob].name = "Morphed"
fire("EVENT_OBJECT_NAME_CHANGED", { id = mob })
assert(target.wtTargetName._text == "Morphed" and target.wtToTName._text == "Morphed")
world.objs[mob].name, world.objs[mob].hp = "Replacement", 4200
fire("EVENT_UNITS_CHANGED", { despawned = {mob}, spawned = {mob} })
fire("EVENT_OBJECT_BUFF_CHANGED", { objectId = mob, buffId = previous, isNeedVisualize = true })
frame(2)
assert(target.wtTargetName._text == "Replacement" and target.wtToTName._text == "Replacement")
assert(bars[2]._text == "42%" and bars[3]._text == "42%")
print("shared player, target and ToT aura events, health queue and rebind: passed")
