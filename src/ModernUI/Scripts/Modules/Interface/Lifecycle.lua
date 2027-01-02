-- SPDX-License-Identifier: GPL-3.0-or-later

local Interface = E.Interface
local UnitEvents = E.UnitEvents

function Interface.OnCombatStatusChanged( params )
	if not params then return end
	local id = params.objectId
	if not id then return end
	-- Only the player's entry is ever read (the combat icon, Player.lua); the
	-- stream carries every object around, and storing each one grew the
	-- table for the whole session.
	if id == UnitEvents.roleUnit.player then
		E.Units.combatStatus[ id ] = params.inCombat and true or false
		if params.inCombat then
			if E.Group.GroupToolsCombatStart then E.Group.GroupToolsCombatStart() end
			if E.TestMode.active then E.TestMode.MuiTestStop() end
		end
	end
	if id == UnitEvents.roleUnit.target then E.Target.RefreshTarget() end
	-- the player's combat icon: health events no longer repaint the whole
	-- player frame, so the icon follows its own event
	if id == UnitEvents.roleUnit.player and E.Player.RefreshPlayerCombat then E.Player.RefreshPlayerCombat() end
end
function Interface.OnLevelChanged(    params ) UnitEvents.DispatchUnit( params and params.unitId   ) end
function Interface.OnUnitDeadChanged( params ) UnitEvents.DispatchUnit( params and params.unitId   ) end
function Interface.OnUnitClassChanged( params )
	local id = params and params.unitId
	if id and id == UnitEvents.roleUnit.player and object.IsExist( id ) then
		local info = unit.GetClass( id )
		if info and info.className and info.className ~= E.ClassBar._classCache then
			E:AvatarSetup()
			return
		end
	end
	UnitEvents.DispatchUnit( id )
end
