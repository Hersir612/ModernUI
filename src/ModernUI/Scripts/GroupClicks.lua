-- SPDX-License-Identifier: GPL-3.0-or-later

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
function groupResolveBinding( name )
	if not avatar.IsExist() or name == "" then return end
	local key = name:lower()
	if findSpell( key, true ) then return "spell" end
	if findItem( key, true ) then return "item" end
end

local function selectMember( id )
	if avatar.GetTarget() == id then return true end
	if not unit.CanSelectTarget( id ) then return false end
	avatar.SelectTarget( id )
	return avatar.GetTarget() == id
end

local function missingAction()
	chatSay( "notice", L.GROUP_BIND_UNAVAILABLE )
end

local function useBinding( id, action, name )
	if isPvpActivity() then
		chatSay( "notice", L.GROUP_BIND_PVP )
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

function groupFrameClick( frame, right, params, openMenu )
	local kind = frame:match( "^(%l+)%d+$" )
	if kind ~= "party" and kind ~= "raid" then return false end
	if uiHidden or (kind == "party" and (settings.useStockParty or not settings.showParty or raid.IsExist()))
		or (kind == "raid" and (settings.useStockRaid or not raid.IsExist())) then return true end
	local slot = assert( tonumber( frame:match( "%d+$" ) ) )
	if kind == "raid" then
		if not groupToolsRaidSlotVisible( slot ) then return true end
		if raidMoveActive() then
			if right then raidMoveCancel( true ) else raidMoveDestination( slot ) end
			return true
		end
	end

	local key = "groupClick" .. (right and "Right" or "Left") .. modifier( params.kbFlags )
	local action = settings[ key ]
	if action == "disabled" then return true end
	if not action or action == "default" then action = right and "menu" or "select" end
	if action == "menu" then
		openMenu( frame, params.x, params.y )
		return true
	end
	local id = roleUnit[ frame ]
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
		local configured = settings[ key .. "Name" ]
		local name = type( configured ) == "string" and configured:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower() or ""
		useBinding( id, action, name )
	end
	return true
end
