-- SPDX-License-Identifier: GPL-3.0-or-later

local function bindBar( group, barName )
	local bar = group and group:GetChildChecked( barName, false )
	if not bar then return nil, nil, nil, nil end
	-- Absorb (HP bars) and CastIcon (cast bars) are OPTIONAL children, so they go
	-- through GetChildUnchecked: the checked variant logs a C-side error + stack
	-- on every miss (the second arg is `recursive`, not `mustExist`, and pcall
	-- doesn't suppress an engine-side log). Fill/BarText stay checked — a bar
	-- without them is a broken XDB and should shout.
	local extra = bar:GetChildUnchecked( "Absorb", false )
		or bar:GetChildUnchecked( "CastIcon", false )
	return bar,
		bar:GetChildChecked( "Fill",    false ),
		bar:GetChildChecked( "BarText", false ),
		extra
end

function E.Player:Bind()
	wtPlayerGroup       = mainForm:GetChildChecked( "PlayerGroup",       false )
	wtPlayerBuffsFrame  = mainForm:GetChildChecked( "PlayerBuffsFrame",  false )
	wtBardBuffsFrame    = mainForm:GetChildChecked( "BardBuffsFrame",    false )
	if not wtPlayerGroup then return false end
	wtPlayerName = wtPlayerGroup:GetChildChecked( "PlayerName", false )
	wtPlayerCombat = wtPlayerGroup:GetChildChecked( "CombatIcon", false )
	if wtPlayerCombat then
		-- "!" is a guaranteed-renderable ASCII glyph; ⚔ U+2694 may not be in the
		-- Allods font. Hidden by default; refreshPlayer toggles Show().
		wtPlayerCombat:SetVal("text", userMods.ToWString( "!" ))
		wtPlayerCombat:Show(false)
	end
	wtPlayerHPBar,   wtPlayerHPFill,   wtPlayerHPText,   wtPlayerHPAbsorb   = bindBar( wtPlayerGroup, "PlayerHPBar"   )
	-- Allods has no generic mana pool; the player MP bar widget was removed.
	wtPlayerResolveBar = wtPlayerGroup:GetChildChecked( "PlayerResolveBar", false )
	if bindPlayerResolveBar then bindPlayerResolveBar() end
	-- Cast bars are now top-level widgets (siblings of the unit frames in
	-- MainForm), each draggable on its own — see DnD.Init below.
	wtPlayerCastBar, wtPlayerCastFill, wtPlayerCastText, wtPlayerCastIcon  = bindBar( mainForm, "PlayerCastBar" )
	wtPlayerCastLatency = wtPlayerCastBar and wtPlayerCastBar:GetChildChecked( "CastLatency", false )
	if wtPlayerBuffsFrame then
		bindBuffSlots( wtPlayerBuffsFrame, "PlayerBuffSlot", wtPlayerBuffs, settings.maxBuffs, true, 0 )
	end
	monitor( "player", refreshPlayer )
	monitorHealth( "player", refreshPlayerHealth )
end

function E.Target:Bind()
	wtTargetGroup       = mainForm:GetChildChecked( "TargetGroup",       false )
	wtTargetBuffsFrame  = mainForm:GetChildChecked( "TargetBuffsFrame",  false )
	if not wtTargetGroup then return false end
	wtTargetName = wtTargetGroup:GetChildChecked( "TargetName", false )
	if bindTargetInfoLine then bindTargetInfoLine() end

	wtTargetHPBar,   wtTargetHPFill,   wtTargetHPText,   wtTargetHPAbsorb   = bindBar( wtTargetGroup, "TargetHPBar"   )
	wtTargetMPBar,   wtTargetMPFill,   wtTargetMPText                      = bindBar( wtTargetGroup, "TargetMPBar"   )
	wtTargetCastBar, wtTargetCastFill, wtTargetCastText, wtTargetCastIcon  = bindBar( mainForm, "TargetCastBar" )
	wtTargetThreatEdges = {
		wtTargetGroup:GetChildChecked( "TargetThreatEdgeTop",    false ),
		wtTargetGroup:GetChildChecked( "TargetThreatEdgeBottom", false ),
		wtTargetGroup:GetChildChecked( "TargetThreatEdgeLeft",   false ),
		wtTargetGroup:GetChildChecked( "TargetThreatEdgeRight",  false ),
	}
	if wtTargetBuffsFrame then
		bindBuffSlots( wtTargetBuffsFrame, "TargetBuffSlot", wtTargetBuffs, settings.maxBuffs, true, 0 )
	end
	if bindPvpFlag then bindPvpFlag() end
	wtPetGroup = mainForm:GetChildChecked( "PetGroup", false )
	wtToTGroup = mainForm:GetChildChecked( "ToTGroup", false )
	if wtPetGroup then
		wtPetName = wtPetGroup:GetChildChecked( "PetName", false )
		wtPetHPBar, wtPetHPFill, wtPetHPText, wtPetHPAbsorb = bindBar( wtPetGroup, "PetHPBar" )
		wtPetGroup:Show(false)
	end
	if wtToTGroup then
		wtToTName = wtToTGroup:GetChildChecked( "ToTName", false )
		wtToTHPBar, wtToTHPFill, wtToTHPText, wtToTHPAbsorb = bindBar( wtToTGroup, "ToTHPBar" )
		-- ToT buffs/debuffs: split into two rows like player/target. Top row
		-- (positive) at Y=40..64, bottom row (negative) at Y=68..92. Cap each
		-- row to 6 slots — ToTGroup is 200px wide; 6 * (24+4) - 4 = 164 fits
		-- comfortably.
		bindBuffSlots( wtToTGroup, "ToTBuffSlot", wtToTBuffs, 6, true, 40 )
		wtToTGroup:Show(false)
	end
	monitor( "target", refreshTarget )
	monitor( "pet",    refreshPet    )
	monitor( "tot",    refreshToT    )
	monitorHealth( "target", refreshTargetHealth )
	monitorHealth( "pet",    refreshPetHealth    )
	monitorHealth( "tot",    refreshToTHealth    )
end

function E.AuraBars:Bind()
	local AURA_HOLDER_BG = { r = 0, g = 0, b = 0, a = 0 }
	wtPlayerAuraBars = mainForm:GetChildChecked( "PlayerAuraBars", false )
	if wtPlayerAuraBars and bindAuraBars then
		bindAuraBars( wtPlayerAuraBars, "PlayerAuraBar", wtPlayerAuraBarList, "Player" )
		wtPlayerAuraBars:SetBackgroundColor(AURA_HOLDER_BG)
		wtPlayerAuraBars:Show(false)
	end
	wtTargetAuraBars = mainForm:GetChildChecked( "TargetAuraBars", false )
	if wtTargetAuraBars and bindAuraBars then
		bindAuraBars( wtTargetAuraBars, "TargetAuraBar", wtTargetAuraBarList, "Target" )
		wtTargetAuraBars:SetBackgroundColor(AURA_HOLDER_BG)
		wtTargetAuraBars:Show(false)
	end
end

function E.Player:Register()
	self:Listen( "EVENT_AVATAR_ALIVE_CHANGED", OnAvatarAliveChanged )
	self:Listen( "EVENT_ACTION_PROGRESS_START", OnPlayerActionStart )
	self:Listen( "EVENT_ACTION_PROGRESS_UPDATE", OnPlayerActionUpdate )
	self:Listen( "EVENT_ACTION_PROGRESS_FREEZE", OnPlayerActionFreeze )
	self:Listen( "EVENT_ACTION_PROGRESS_FINISH", OnPlayerActionFinish )
	self:Listen( "EVENT_SPELLBOOK_ELEMENT_ADDED", OnSpellbookElementAdded )
	self:Listen( "EVENT_CONTEXT_ACTION_POINT_STARTED", OnContextActionPointStarted )
	self:Reaction( "mui_resolve_hover", OnReactionMuiResolveHover )
	self:Reaction( "mui_player_hp_hover", OnReactionMuiPlayerHpHover )
	self:Listen( "EVENT_UNIT_RAGE_CHANGED", OnUnitRageChanged )
end

function E.Target:Register()
	self:Listen( "EVENT_AVATAR_TARGET_TARGET_CHANGED", function()
		-- Re-resolve immediately through oUF, retaining its poll as a fallback.
		local frame = roleFrame( "tot" )
		if frame then frame:ForceUpdate() end
	end )
	self:Listen( "EVENT_AVATAR_TARGET_CHANGED", OnTargetChanged )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_START", OnMobActionStart )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_FREEZE", OnMobActionFreeze )
	self:Listen( "EVENT_MOB_ACTION_PROGRESS_FINISH", OnMobActionFinish )
	self:Reaction( "mui_target_hp_hover", OnReactionMuiTargetHpHover )
	self:Reaction( "mui_targetinfo_hover", OnReactionMuiTargetInfoHover )
end

function E.Player:Setup( _avatarId )
	refreshPlayer()
	-- cast-icon name fallback map from spellbook + inventory + mounts
	if castIconRebuild then castIconRebuild() end
end

function E.Target:Setup()
	local targetId = avatar.GetTarget()
	refreshTarget()
	if targetId and object.IsExist( targetId ) and escTargetEnable then
		escTargetEnable()
	end
end

function E.Target:OnDisable()
	local f = roleFrame and roleFrame( "target" )
	if f then f:Hide() end
end

function E.AuraBars:Setup()
	if resetAuraBars then resetAuraBars() end
end

function E.AuraBars:ApplySettings( flags )
	if flags.auraLayout then resizeAuraBars() end
	auraBarsSettingsChanged()
	local now = common.GetAbsTimeMs()
	refreshPlayerAuraBars( now )
	refreshTargetAuraBars( now )
end

function OnAvatarAliveChanged( _params ) refreshPlayer(); enforceStockPlates() end

function OnTargetChanged( _params )
	local newTarget = avatar.GetTarget()
	-- Phase F: the target ROLE binding is oUF's (its resolver re-resolves on
	-- this same event, moves the claims, mirrors roleUnit.target and repaints
	-- the frame through PostUnitChanged); this handler keeps the side-effects
	-- only. It used to call refreshTarget() too: a second repaint, and when it
	-- ran before the resolver, one of the target just left.
	swapTargetCast( newTarget )
	if npOnTargetChanged then npOnTargetChanged() end
	if newTarget and object.IsExist( newTarget ) then
		if escTargetEnable then escTargetEnable() end
	else
		if escTargetDisable then escTargetDisable() end
	end
	-- Stock watches the actual Target and TargetsTarget visibility changes.
	-- Live re-inspect: if inspect popup is open, switch to the new target.
	if inspectState and inspectState.active and openInspect then
		if newTarget and object.IsExist( newTarget ) and object.IsPlayer( newTarget ) then
			openInspect( newTarget )
		else
			hideInspect()
		end
	end
end

-- Health and buff events are personal events: PE.lua routes them per role
-- frame. The handlers below serve the global (non-PE) streams.

-- Mana arrives through the target frame's personal claim (PE.lua, client
-- 18.0). The personal table is shared by the whole interface, so the stream
-- may still carry ids that other consumers enrolled; only the target's is drawn.
function OnManaChanged( params )
	local id = params and params.id
	if id ~= nil and id == roleUnit.target and refreshTargetMana then refreshTargetMana() end
end

function OnCombatStatusChanged( params )
	if not params then return end
	local id = params.objectId
	if not id then return end
	-- Only the player's entry is ever read (the combat icon, Player.lua); the
	-- stream carries every object around, and storing each one grew the
	-- table for the whole session.
	if id == roleUnit.player then
		combatStatus[ id ] = params.inCombat and true or false
		if params.inCombat then
			if groupToolsCombatStart then groupToolsCombatStart() end
			if muiTest then muiTestStop() end
		end
	end
	if id == roleUnit.target then refreshTarget() end
	-- the player's combat icon: health events no longer repaint the whole
	-- player frame, so the icon follows its own event
	if id == roleUnit.player and refreshPlayerCombat then refreshPlayerCombat() end
end
function OnLevelChanged(    params ) dispatchUnit( params and params.unitId   ) end
function OnUnitDeadChanged( params ) dispatchUnit( params and params.unitId   ) end
function OnUnitClassChanged( params ) dispatchUnit( params and params.unitId ) end


function E.Target:Shutdown()
	escTargetDisable()
	escCastDisable()
end

function E.Player:ApplySettings( flags )
	if flags.player or flags.units then refreshPlayer() end
	if flags.bard then refreshBardBuffs() end
end

function E.Target:ApplySettings( flags )
	if flags.target or flags.units then refreshTarget() end
	if flags.pet or flags.units then refreshPet() end
	if flags.tot or flags.units then refreshToT() end
end
