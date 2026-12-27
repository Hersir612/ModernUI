-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group

local function modifier( flags )
	flags = flags or 0
	if bit.band( flags, KBF_SHIFT ) ~= 0 then return "Shift" end
	if bit.band( flags, KBF_ALT ) ~= 0 then return "Alt" end
	if bit.band( flags, KBF_CTRL ) ~= 0 then return "Ctrl" end
	return ""
end

local function isPvpActivity()
	local info = matchMaking.GetCurrentBattleInfo()
	return info and info.isPvE == false
end

local function normalizeName( value )
	if not value then return "" end
	return userMods.FromWString( value ):gsub( "</?[^>]+>", "" ):gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower()
end

local function findSpell( name, lookupOnly )
	for _, spell in ipairs( avatar.GetSpellBook() or {} ) do
		local info = spellLib.GetDescription( spell )
		if info and normalizeName( info.name ) == name and (lookupOnly or spellLib.CanRunAvatar( spell )) then return spell end
	end
end

local function findItem( name, lookupOnly )
	local items = containerLib.GetItems( ITEM_CONT_INVENTORY )
	if type( items ) ~= "table" then return nil end
	local chosen, bestSlot
	for slot, id in pairs( items ) do
		if type( slot ) == "number" and (not bestSlot or slot < bestSlot) and itemLib.IsItem( id ) then
			if normalizeName( itemLib.GetName( id ) ) == name and (lookupOnly or avatar.CheckCanUseItem( id, false )) then
				chosen, bestSlot = id, slot
			end
		end
	end
	return chosen
end

-- Inspect names only. A preview must never select, use, or cast anything.
function Group.GroupResolveBinding( name )
	if not avatar.IsExist() or name == "" then return end
	local key = name:lower()
	if findSpell( key, true ) then return "spell" end
	if findItem( key, true ) then return "item" end
end

local function selectMember( id, verifySelected )
	if avatar.GetTarget() == id then return not verifySelected or unit.CanSelectTarget( id ) end
	if not unit.CanSelectTarget( id ) then return false end
	avatar.SelectTarget( id )
	return avatar.GetTarget() == id
end

local function hasResurrectionCharge( caster )
	if not object.HasBuffManager( caster ) then return false end
	local buffs = object.GetBuffsInfo( caster, true, false )
	if not buffs then return false end
	local debt, stacks = L.GROUP_SMART_RES_DEBT:lower(), 0
	for _, info in pairs( buffs ) do
		if normalizeName( info.name ) == debt then
			if not info.stackCount then return false end
			stacks = stacks + info.stackCount
			if stacks >= 2 then return false end
		end
	end
	return true
end

-- CanRunAvatar alone ignores cooldowns and target restrictions.
local function resurrectionReady( spell, id )
	local state = spellLib.GetState( spell )
	if not state or not state.enabled then return false end
	local cooldown = spellLib.GetCooldown( spell )
	if not cooldown or cooldown.remainingMs ~= 0 then return false end
	if not cooldown.ignoreGlobalCooldown then
		local gcd = avatar.GetGlobalCooldown()
		if not gcd or tonumber( gcd.remaining ) ~= 0 then return false end
	end
	local values = spellLib.GetCurrentValues( spell )
	if not values or not values.range or values.range <= 0 or not values.minRange then return false end
	local distance = object.GetDistance( id )
	return distance and distance >= values.minRange and distance <= values.range
end

local function deadAlly( id )
	return id and object.IsExist( id ) and object.IsDead( id ) and object.IsPlayer( id ) and object.IsFriend( id )
end

-- Own the entire unmodified click once the matching mode is on. A failed
-- resurrection leaves the ally selected and never runs a second binding.
local function smartResurrect( frame, id )
	if not Config.profile.groupSmartResCombat and not Config.profile.groupSmartResOutOfCombat then return false end
	if not deadAlly( id ) then return false end
	local caster = avatar.IsExist() and avatar.GetId()
	if not caster or not object.IsExist( caster ) then return true end
	local combat = object.IsInCombat( caster )
	if (combat and not Config.profile.groupSmartResCombat)
		or (not combat and not Config.profile.groupSmartResOutOfCombat) then return false end
	if not selectMember( id, true ) or isPvpActivity() or object.IsDead( caster ) then return true end
	if combat and not hasResurrectionCharge( caster ) then return true end
	local spell = findSpell( L.GROUP_SMART_RES_SPELL:lower() )
	if spell and object.IsExist( id ) and resurrectionReady( spell, id )
		and E.UnitEvents.roleUnit[ frame ] == id and avatar.GetTarget() == id and deadAlly( id ) then
		avatar.RunSpell( spell )
	end
	return true
end

local function missingAction()
	E.Formatting.ChatSay( "notice", L.GROUP_BIND_UNAVAILABLE )
end

local function useBinding( id, action, name )
	if isPvpActivity() then
		E.Formatting.ChatSay( "notice", L.GROUP_BIND_PVP )
		return
	end
	if action == "resurrect" and not object.IsDead( id ) then return end
	local spell, item
	if action == "item" then
		if name ~= "" then item = findItem( name ) end
	elseif name ~= "" then
		spell = findSpell( name )
	elseif action == "resurrect" then
		for _, default in ipairs( L.GROUP_RESURRECT_NAMES ) do
			spell = findSpell( default:lower() )
			if spell then break end
		end
	end
	if not (spell or item) or not selectMember( id ) then
		missingAction()
		return
	end
	if spell then avatar.RunSpell( spell )
	elseif item then avatar.UseItem( item ) end
end

function Group.GroupFrameClick( frame, right, params, openMenu )
	local kind = frame:match( "^(%l+)%d+$" )
	if kind ~= "party" and kind ~= "raid" then return false end
	if E.Visibility.uiHidden or (kind == "party" and (Config.profile.useStockParty or not Config.profile.showParty or raid.IsExist()))
		or (kind == "raid" and (Config.profile.useStockRaid or not raid.IsExist())) then return true end
	local slot = assert( tonumber( frame:match( "%d+$" ) ) )
	if kind == "raid" then
		if not Group.GroupToolsRaidSlotVisible( slot ) then return true end
		if Group.RaidMoveActive() then
			if right then Group.RaidMoveCancel( true ) else Group.RaidMoveDestination( slot ) end
			return true
		end
	end

	local id = E.UnitEvents.roleUnit[ frame ]
	local mod = modifier( params.kbFlags )
	if not right and mod == "" and smartResurrect( frame, id ) then return true end
	local key = "groupClick" .. (right and "Right" or "Left") .. mod
	local action = Config.profile[ key ]
	if action == "disabled" then return true end
	if not action or action == "default" then action = right and "menu" or "select" end
	if action == "menu" then
		openMenu( frame, params.x, params.y )
		return true
	end
	if not id or not object.IsExist( id ) then return true end
	if action == "target" then
		if avatar.GetTarget() == id then
			local target = unit.GetTarget( id )
			if target and object.IsExist( target ) then avatar.SelectTarget( target ) end
		else
			selectMember( id )
		end
	elseif action == "select" then
		avatar.SelectTarget( id )
	elseif action == "spell" or action == "item" or action == "resurrect" then
		local configured = Config.profile[ key .. "Name" ]
		local name = type( configured ) == "string" and configured:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower() or ""
		useBinding( id, action, name )
	end
	return true
end
