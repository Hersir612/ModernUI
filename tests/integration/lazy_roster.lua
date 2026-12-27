-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run with an empty frame pool, independently of the full-raid load test.
local world, addObj, addBuff, frame = ...
local groupUI, profile = E.Group, E.Config.profile
local function member(id)
	addObj(id, {player=true, class="PRIEST"})
	return {id=id, uniqueId=id, name={ws="Member"..id}, state=RAID_MEMBER_STATE_NEAR}
end
local a, b, c = member(8001), member(8002), member(8003)
local effect = addBuff(c.id, {positive=false})
world.raid = {{a,b}, {c}}
profile.groupFrameTarget, profile.groupFrameDetails = true, true
profile.groupRaidWidth, profile.uiFontScale = 160, 1.25
profile.groupAuraTimers = true
raid.GetReadyCheckInfo = function()
	return {isInProgress=true, members={[7]={uniqueId=c.uniqueId, state=READY_CHECK_READY_STATE_READY}}}
end
groupUI.OnReadyCheckStarted()
groupUI.OnRosterChanged()
local slots = groupUI.wtRaidSlot
local row = groupUI.panels.raid.rows[7]
assert(slots[7]._shown and not slots[3] and not slots[8] and not slots[13])
assert(row.slot._pl.sizeX == 160 and groupUI.wtRaidName[7]._format:find("fontsize='20'",1,true))
assert(row.check.outer._shown and groupUI.wtRaidName[7]._pl.highPosX == 20)
assert(row.auras[1].state.buffId == effect and #row.auras.allocated == 1)
E.UnitEvents.roleUnit.target = c.id
groupUI.GroupToolsTargetChanged()
assert(row.selected and row.panel.owner == row)
frame(1100)
assert(row.distance, "range sampling reaches the second sparse group")
groupUI.hiddenGroups[2] = true
groupUI.RefreshRaid()
assert(not slots[7]._shown and not row.auras[1].state.buffId)
groupUI.hiddenGroups[2] = nil
groupUI.RefreshRaid()
assert(row.auras[1].state.buffId == effect)
groupUI.OnReadyCheckEnded()
assert(not row.check.outer._shown and groupUI.wtRaidName[7]._pl.highPosX == 4)

E.Roster.AmRaidAdmin = function() return true end
raid.GetMaxGroupCount = function() return 4 end
groupUI.RaidMoveStart(a.uniqueId)
assert(slots[8]._dnd and slots[13]._dnd and not slots[3] and not slots[9])
groupUI.RaidMoveSync()
groupUI.RaidMoveCancel(true)
assert(not slots[8]._dnd and not slots[13]._dnd and not slots[8]._shown and not slots[13]._shown)
E.Auras.tooltipActiveRec = row.auras[1]
world.raid = {{a,c},{b}}
groupUI.OnRosterChanged()
assert(not E.Auras.tooltipActiveRec and not row.auras[1].state.buffId and groupUI.wtRaidBuffs[2][1].state.buffId == effect)
world.raid = nil
groupUI.OnRosterChanged()
assert(not row.id and not row.selected and not slots[7]._shown)
world.raid = {{a,b},{c}}
groupUI.OnRosterChanged()
assert(groupUI.panels.raid.rows[7] == row and row.auras[1].state.buffId == effect)

world.raid, world.group = nil, {{},c}
profile.groupFrameShowSelf, profile.showParty, profile.showPortraitsParty = false, true, true
profile.portraitSideParty = "RIGHT"
groupUI.OnRosterChanged()
local strip = groupUI.wtPartyBuffs[1]
assert(not groupUI.wtPartySlot[2] and E.Portraits.partyPortraitState[1].side == "RIGHT")
assert(not strip[1] and strip[7].state.buffId == effect and #strip.allocated == 1)
local negative = strip[7]
profile.groupAuraOpacity = 0.6
groupUI.GroupToolsApplyOpacity()
E.Auras.TickGroupBuffTimers(strip,common.GetAbsTimeMs()+2000)
assert(negative.state.opacity == 0.6 and negative.state.lastSecs == 28)
profile.groupAuraTimers = false
for _=1,8 do addBuff(c.id,{positive=true}); addBuff(c.id,{positive=false}) end
groupUI.RefreshParty()
assert(strip[7] == negative and strip.firstUsed == 6 and strip.secondUsed == 6 and #strip.allocated == 12)
world.group = nil
groupUI.OnRosterChanged()
assert(not negative.state.buffId and not negative.slot._shown and not strip[6].state.buffId)
world.group = {{},c}
groupUI.OnRosterChanged()
assert(groupUI.wtPartyBuffs[1][7] == negative and negative.state.buffId == effect)
print("sparse raid, move destinations, ready check, portraits and split aura reuse: passed")
