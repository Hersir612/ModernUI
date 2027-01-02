-- SPDX-License-Identifier: GPL-3.0-or-later

local Cast = E.Cast
local Player = E.Player

function Player:Bind()
	Player.wtPlayerGroup       = mainForm:GetChildChecked( "PlayerGroup",       false )
	Player.wtPlayerBuffsFrame  = mainForm:GetChildChecked( "PlayerBuffsFrame",  false )
	E.ClassBar.wtBardBuffsFrame    = mainForm:GetChildChecked( "BardBuffsFrame",    false )
	if not Player.wtPlayerGroup then return false end
	Player.wtPlayerName = Player.wtPlayerGroup:GetChildChecked( "PlayerName", false )
	Player.wtPlayerCombat = Player.wtPlayerGroup:GetChildChecked( "CombatIcon", false )
	if Player.wtPlayerCombat then
		-- "!" is a guaranteed-renderable ASCII glyph; ⚔ U+2694 may not be in the
		-- Allods font. Hidden by default; refreshPlayer toggles Show().
		Player.wtPlayerCombat:SetVal("text", userMods.ToWString( "!" ))
		Player.wtPlayerCombat:Show(false)
	end
	Player.wtPlayerHPBar,   Player.wtPlayerHPFill,   Player.wtPlayerHPText,   Player.wtPlayerHPAbsorb   = E.Bars.BindBar( Player.wtPlayerGroup, "PlayerHPBar"   )
	-- Allods has no generic mana pool; the player MP bar widget was removed.
	Player.wtPlayerResolveBar = Player.wtPlayerGroup:GetChildChecked( "PlayerResolveBar", false )
	if Player.BindPlayerResolveBar then Player.BindPlayerResolveBar() end
	-- Cast bars are now top-level widgets (siblings of the unit frames in
	-- MainForm), each draggable on its own — see DnD.Init below.
	Player.wtPlayerCastBar, Player.wtPlayerCastFill, Player.wtPlayerCastText, Player.wtPlayerCastIcon  = E.Bars.BindBar( mainForm, "PlayerCastBar" )
	---@type WidgetSafe?
	Player.wtPlayerCastLatency = Player.wtPlayerCastBar and Player.wtPlayerCastBar:GetChildChecked( "CastLatency", false )
	if Player.wtPlayerBuffsFrame then
		E.Auras.BindBuffSlots( Player.wtPlayerBuffsFrame, "PlayerBuffSlot", Player.wtPlayerBuffs, E.Config.profile.maxBuffs, true, 0 )
	end
	E.UnitEvents.Monitor( "player", Player.RefreshPlayer )
	E.UnitEvents.MonitorHealth( "player", Player.RefreshPlayerHealth )
	E.UnitEvents.MonitorAura( "player", function() Player.RefreshPlayer( nil, true ) end )
end

function Player:Register()
	self:Listen( "EVENT_AVATAR_ALIVE_CHANGED", function( owner, params ) owner.OnAvatarAliveChanged( params ) end )
	self:Listen( "EVENT_ACTION_PROGRESS_START", function( _, params ) Cast.OnPlayerActionStart( params ) end )
	self:Listen( "EVENT_ACTION_PROGRESS_UPDATE", function( _, params ) Cast.OnPlayerActionUpdate( params ) end )
	self:Listen( "EVENT_ACTION_PROGRESS_FREEZE", function( _, params ) Cast.OnPlayerActionFreeze( params ) end )
	self:Listen( "EVENT_ACTION_PROGRESS_FINISH", function( _, params ) Cast.OnPlayerActionFinish( params ) end )
	self:Listen( "EVENT_SPELLBOOK_ELEMENT_ADDED", function( _, params ) Cast.OnSpellbookElementAdded( params ) end )
	self:Listen( "EVENT_CONTEXT_ACTION_POINT_STARTED", function( _, params ) Cast.OnContextActionPointStarted( params ) end )
	self:Reaction( "mui_resolve_hover", Player.OnReactionMuiResolveHover )
	self:Reaction( "mui_player_hp_hover", Player.OnReactionMuiPlayerHpHover )
	self:Listen( "EVENT_UNIT_RAGE_CHANGED", function( owner, params ) owner.OnUnitRageChanged( params ) end )
end

function Player:Setup( _avatarId )
	Player.RefreshPlayer()
	-- cast-icon name fallback map from spellbook + inventory + mounts
	if Cast.CastIconRebuild then Cast.CastIconRebuild() end
end

function Player.OnAvatarAliveChanged( _params ) Player.RefreshPlayer(); E.Stock.EnforceStockPlates() end

function Player:ApplySettings( flags )
	if flags.player or flags.units then Player.RefreshPlayer() end
	if flags.bard then E.ClassBar.RefreshBardBuffs() end
end

function Player:Schedule( scheduler )
	scheduler:Periodic( { period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = E.Diagnostics.muiPerfB
		if b then b.tk = b.tk + 1 end
		E.Player.RefreshPlayer( nowMs )
		if E.AuraBars.RefreshPlayerAuraBars then E.AuraBars.RefreshPlayerAuraBars( nowMs ) end
	end } )
end
