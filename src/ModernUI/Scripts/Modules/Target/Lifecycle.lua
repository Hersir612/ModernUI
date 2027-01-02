-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Cast = E.Cast
local Inspect = E.Inspect
local Target = E.Target
local UnitEvents = E.UnitEvents
local Widgets = E.Widgets

function Target:Bind()
	Target.wtTargetGroup       = mainForm:GetChildChecked( "TargetGroup",       false )
	Target.wtTargetBuffsFrame  = mainForm:GetChildChecked( "TargetBuffsFrame",  false )
	if not Target.wtTargetGroup then return false end
	Target.wtTargetName = Target.wtTargetGroup:GetChildChecked( "TargetName", false )
	if Target.BindTargetInfoLine then Target.BindTargetInfoLine() end

	Target.wtTargetHPBar,   Target.wtTargetHPFill,   Target.wtTargetHPText,   Target.wtTargetHPAbsorb   = Bars.BindBar( Target.wtTargetGroup, "TargetHPBar"   )
	Target.wtTargetMPBar,   Target.wtTargetMPFill,   Target.wtTargetMPText                      = Bars.BindBar( Target.wtTargetGroup, "TargetMPBar"   )
	Target.wtTargetCastBar, Target.wtTargetCastFill, Target.wtTargetCastText, Target.wtTargetCastIcon  = Bars.BindBar( mainForm, "TargetCastBar" )
	Target.wtTargetThreatEdges = {
		Target.wtTargetGroup:GetChildChecked( "TargetThreatEdgeTop",    false ),
		Target.wtTargetGroup:GetChildChecked( "TargetThreatEdgeBottom", false ),
		Target.wtTargetGroup:GetChildChecked( "TargetThreatEdgeLeft",   false ),
		Target.wtTargetGroup:GetChildChecked( "TargetThreatEdgeRight",  false ),
	}
	if Target.wtTargetBuffsFrame then
		E.Auras.BindBuffSlots( Target.wtTargetBuffsFrame, "TargetBuffSlot", Target.wtTargetBuffs, E.Config.profile.maxBuffs, true, 0 )
	end
	if E.Pvp.BindPvpFlag then E.Pvp.BindPvpFlag() end
	Target.wtPetGroup = mainForm:GetChildChecked( "PetGroup", false )
	Target.wtToTGroup = mainForm:GetChildChecked( "ToTGroup", false )
	if Target.wtPetGroup then
		Target.wtPetName = Target.wtPetGroup:GetChildChecked( "PetName", false )
		Target.wtPetHPBar, Target.wtPetHPFill, Target.wtPetHPText, Target.wtPetHPAbsorb = Bars.BindBar( Target.wtPetGroup, "PetHPBar" )
		Target.wtPetGroup:Show(false)
	end
	if Target.wtToTGroup then
		Target.wtToTName = Target.wtToTGroup:GetChildChecked( "ToTName", false )
		Target.wtToTHPBar, Target.wtToTHPFill, Target.wtToTHPText, Target.wtToTHPAbsorb = Bars.BindBar( Target.wtToTGroup, "ToTHPBar" )
		-- ToT buffs/debuffs: split into two rows like player/target. Top row
		-- (positive) at Y=40..64, bottom row (negative) at Y=68..92. Cap each
		-- row to 6 slots — ToTGroup is 200px wide; 6 * (24+4) - 4 = 164 fits
		-- comfortably.
		E.Auras.BindBuffSlots( Target.wtToTGroup, "ToTBuffSlot", Target.wtToTBuffs, 6, true, 40 )
		Target.wtToTGroup:Show(false)
	end
	UnitEvents.Monitor( "target", Target.RefreshTarget )
	UnitEvents.Monitor( "pet",    Target.RefreshPet    )
	UnitEvents.Monitor( "tot",    Target.RefreshToT    )
	UnitEvents.MonitorHealth( "target", Target.RefreshTargetHealth )
	UnitEvents.MonitorHealth( "pet",    Target.RefreshPetHealth    )
	UnitEvents.MonitorHealth( "tot",    Target.RefreshToTHealth    )
	UnitEvents.MonitorAura( "target", function() Target.RefreshTarget( nil, true ) end )
	UnitEvents.MonitorAura( "tot", function() Target.RefreshToT( nil, true ) end )
end

-- A morph or replacement can keep the same resolved id. In that case
-- oUF has no role change to report before the next aura-only repaint.
local function refreshIdentity( id )
	if not id or E.Visibility.uiHidden then return end
	if id == UnitEvents.roleUnit.target then Target.RefreshTarget() end
	if id == UnitEvents.roleUnit.tot then Target.RefreshToT() end
end

function Target:Register()
	self:RegisterMessage( "MUI_GEAR_UPDATED", "GearUpdated" )
	self:Listen( "EVENT_OBJECT_NAME_CHANGED", function( _, params )
		if params then refreshIdentity( params.id ) end
	end )
	self:Listen( "EVENT_UNITS_CHANGED", function( _, params )
		local spawned = params and params.spawned
		local target, tot = UnitEvents.roleUnit.target, UnitEvents.roleUnit.tot
		if not spawned or not (target or tot) then return end
		for i = 1, #spawned do
			local id = spawned[ i ]
			if id == target or id == tot then refreshIdentity( id ) end
		end
	end )
	self:Listen( "EVENT_AVATAR_TARGET_TARGET_CHANGED", function()
		-- Re-resolve immediately through oUF, retaining its poll as a fallback.
		local frame = UnitEvents.RoleFrame( "tot" )
		if frame then frame:ForceUpdate() end
	end )
	self:Listen( "EVENT_AVATAR_TARGET_CHANGED", function( owner, params ) owner.OnTargetChanged( params ) end )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_START", function( _, params ) Cast.OnMobActionStart( params ) end )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_FREEZE", function( _, params ) Cast.OnMobActionFreeze( params ) end )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_FINISH", function( _, params ) Cast.OnMobActionFinish( params ) end )
	self:Reaction( "mui_target_hp_hover", Target.OnReactionMuiTargetHpHover )
	self:Reaction( "mui_targetinfo_hover", Target.OnReactionMuiTargetInfoHover )
end

function Target:Setup()
	local targetId = avatar.GetTarget()
	Target.RefreshTarget()
	if targetId and object.IsExist( targetId ) and Widgets.EscTargetEnable then
		Widgets.EscTargetEnable()
	end
end

function Target:OnDisable()
	local f = UnitEvents.RoleFrame and UnitEvents.RoleFrame( "target" )
	if f then f:Hide() end
end

function Target.OnTargetChanged( _params )
	local newTarget = avatar.GetTarget()
	Cast.SwapTargetCast( newTarget )
	if E.Nameplates.NpOnTargetChanged then E.Nameplates.NpOnTargetChanged() end
	if newTarget and object.IsExist( newTarget ) then
		if Widgets.EscTargetEnable then Widgets.EscTargetEnable() end
	else
		if Widgets.EscTargetDisable then Widgets.EscTargetDisable() end
	end
	-- Stock watches the actual Target and TargetsTarget visibility changes.
	-- Live re-inspect: if inspect popup is open, switch to the new target.
	if Inspect.inspectState and Inspect.inspectState.active and Inspect.OpenInspect then
		if newTarget and object.IsExist( newTarget ) and object.IsPlayer( newTarget ) then
			Inspect.OpenInspect( newTarget )
		else
			Inspect.HideInspect()
		end
	end
end

-- Health and buff events are personal events: UnitEvents.lua routes them per role
-- frame. The handlers below serve the global (non-PE) streams.

-- Mana arrives through the target frame's personal claim (UnitEvents.lua, client
-- 18.0). The personal table is shared by the whole interface, so the stream
-- may still carry ids that other consumers enrolled; only the target's is drawn.
function Target.OnManaChanged( params )
	local id = params and params.id
	if id ~= nil and id == UnitEvents.roleUnit.target and Target.RefreshTargetMana then Target.RefreshTargetMana() end
end

function Target:Shutdown()
	Widgets.EscTargetDisable()
	Widgets.EscCastDisable()
end

function Target:ApplySettings( flags )
	if flags.target or flags.units then Target.RefreshTarget() end
	if flags.pet or flags.units then Target.RefreshPet() end
	if flags.tot or flags.units then Target.RefreshToT() end
end

function Target:Schedule( scheduler )
	scheduler:Periodic( { period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = E.Diagnostics.muiPerfB
		if b then b.tk = b.tk + 1 end
		Target.RefreshTarget( nowMs )
		if E.AuraBars.RefreshTargetAuraBars then E.AuraBars.RefreshTargetAuraBars( nowMs ) end
	end } )
end
