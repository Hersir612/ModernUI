-- SPDX-License-Identifier: GPL-3.0-or-later
-- Exercise the live raid strip, including transitions between name and group filters.
local world, addObj, addBuff = ...
local groupUI, profile = E.Group, E.Config.profile
local id = 8101
addObj( id, { player = true, class = "PRIEST" } )
world.group = nil
world.raid = { { { id = id, uniqueId = id, name = { ws = "Filter" }, state = RAID_MEMBER_STATE_NEAR } } }
local function effect( name, positive, groups )
	local bid = addBuff( id, { name = name, positive = positive } )
	world.buffs[ bid ].groups = groups
	return bid
end
local important = effect( "Priority", true, { buffsofinterest = true } )
local food = effect( "Meal", true, { Food = true } )
local magic = effect( "Magic", false, { magics = true } )
local control = effect( "Stun", false, { stuns = true } )
local other = effect( "Other", false )
profile.groupCustomizeAuras, profile.groupAuraList = true, {}
profile.groupAuraImportant, profile.groupAuraDispel, profile.groupAuraControl = true, true, true
profile.groupAuraAllDebuffs, profile.groupAuraSystem, profile.groupAuraSlows = false, false, false
profile.groupRaidWidth, profile.groupAuraSize, profile.groupAuraTimers = 160, 16, false
profile.auraWatchEnabled, groupUI.consumables = false, false
groupUI.GroupToolsAuraSettingsChanged()
local key, reads = E.AuraBars.AuraBuffNameKey, 0
E.AuraBars.AuraBuffNameKey = function( info )
	reads = reads + 1
	return key( info )
end
groupUI.OnRosterChanged()
local strip = groupUI.wtRaidBuffs[ 1 ]
local function check( expected )
	assert( strip.firstUsed == #expected )
	for i, rec in ipairs( strip ) do
		assert( rec.state.buffId == expected[ i ] and rec.slot._shown == (i <= #expected) )
	end
end
check( { important, magic, control } )
assert( reads == 0, "group-only filters should not resolve buff names" )

local tint = { r = 0.2, g = 0.3, b = 0.4, a = 1 }
profile.groupAuraList[ 1 ] = { name = "Magic", color = tint }
profile.groupAuraImportant, profile.groupAuraControl = false, false
groupUI:ApplySettings( { groupAuras = true } )
check( { magic } )
assert( strip[ 1 ].state.tintR == tint.r )
profile.groupAuraList[ 1 ], profile.groupAuraAllDebuffs = nil, true
reads = 0
groupUI:ApplySettings( { groupAuras = true } )
check( { magic, control, other } )
assert( reads == 0 and strip[ 1 ].state.tintR == profile.colors.buffPositive.r )

groupUI.consumables = true
groupUI.RefreshRaid()
check( { food, magic, control, other } )
groupUI.consumables, profile.groupAuraDispel, profile.groupAuraAllDebuffs = false, false, false
groupUI.RefreshRaid()
check( {} )
E.AuraBars.AuraBuffNameKey = key
print( "group aura filters, order, tint and consumables: passed" )
