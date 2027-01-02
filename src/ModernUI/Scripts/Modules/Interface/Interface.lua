-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local ClassBar = E.ClassBar
local Config = E.Config
local DataBars = E.DataBars
local Fonts = E.Fonts
local Group = E.Group
local Interface = E.Interface
local Minimap = E.Minimap
local Player = E.Player
local Portraits = E.Portraits
local Roster = E.Roster
local Target = E.Target
local TestMode = E.TestMode
local Visibility = E.Visibility
local Widgets = E.Widgets

function Interface:ApplySettings()
	if not Config.profile then return end
	-- Group containers + cast bars use EmptyScalingLayer back layer which
	-- defaults to WHITE without an explicit SetBackgroundColor. Paint them
	-- groupBg so empty space matches the unit-frame style.
	for _, w in ipairs( {
		Player.wtPlayerGroup, Player.wtPlayerCastBar,
		Target.wtTargetGroup, Target.wtTargetCastBar,
		Target.wtPetGroup, Target.wtToTGroup,
	} ) do
		if w then w:SetBackgroundColor(Config.profile.colors.groupBg) end
	end
	-- Buff frames intentionally render with no background — buff icons should
	-- float on whatever's behind. Explicit alpha=0 override (the default white
	-- would otherwise show through).
	local transparent = { r = 0, g = 0, b = 0, a = 0 }
	if Player.wtPlayerBuffsFrame  then Player.wtPlayerBuffsFrame:SetBackgroundColor(transparent) end
	if Target.wtTargetBuffsFrame  then Target.wtTargetBuffsFrame:SetBackgroundColor(transparent) end
	-- HP/MP/Cast bar fills get the bar-background color (slightly different
	-- shade than the surrounding group bg).
	for _, bar in ipairs( {
		Player.wtPlayerHPBar, Player.wtPlayerCastBar,
		Target.wtTargetHPBar, Target.wtTargetMPBar, Target.wtTargetCastBar,
		Target.wtPetHPBar,    Target.wtToTHPBar,
	} ) do
		if bar then bar:SetBackgroundColor(Config.profile.colors.barBg) end
	end
	for _, bar in pairs( Group.wtPartyHPBar ) do bar:SetBackgroundColor( Config.profile.colors.barBg ) end
	for n, slot in pairs( Group.wtRaidSlot ) do
		if Roster.raidMembers[ n ] or not Group.RaidMoveShowingSlot( n ) then slot:SetBackgroundColor( Config.profile.colors.barBg ) end
	end
end

function Interface.OnInterfaceToggle( params )
	if not params then return end
	if params.toggleTarget ~= ENUM_InterfaceToggle_Target_All then return end
	Visibility.uiHidden = params.hide and true or false
	if Visibility.uiHidden and TestMode.active then TestMode.MuiTestHide() end
	if Visibility.uiHidden then
		ClassBar.HideClassBarTooltip()
		if DataBars.DataBarsHidden then DataBars.DataBarsHidden() end
		if Group.RaidMoveCancel then Group.RaidMoveCancel( false ) end
		if E.AuraBars.ResetAuraBars then E.AuraBars.ResetAuraBars() end
		if ClassBar.ResetWoundTimeline then ClassBar.ResetWoundTimeline() end
		for _, w in ipairs( {
			Player.wtPlayerGroup, Player.wtPlayerBuffsFrame, Player.wtPlayerCastBar,
			Target.wtTargetGroup, Target.wtTargetBuffsFrame, Target.wtTargetCastBar,
			Target.wtPetGroup, Target.wtToTGroup,
			Group.wtPartyGroup, Group.wtRaidGroup,
			ClassBar.wtBardBuffsFrame,
			ClassBar.wtClassBar,
			DataBars.wtExpBar, DataBars.wtRepBar, DataBars.wtSparkBar, DataBars.wtDataTexts,
			Minimap.wtMinimap,
		} ) do
			if w then w:Show(false) end
		end
		E.UnitMenu.HidePartyMenu()
	else
		Player.RefreshPlayer()
		Target.RefreshTarget()
		Target.RefreshPet()
		Target.RefreshToT()
		Group.RefreshParty()
		Group.RefreshRaid()
		if Minimap.wtMinimap then Minimap.wtMinimap:Show( true ); Minimap.RefreshMinimap() end
		if ClassBar.RefreshBardBuffs then ClassBar.RefreshBardBuffs() end
		if ClassBar.RefreshClassBar then ClassBar.RefreshClassBar( true ) end
		DataBars.InitDataBars()
		DataBars.InitDataTexts()
		if TestMode.active then TestMode.MuiTestRefresh( true ) end
	end
end

function Interface:Bind()
	Auras.wtBuffTooltip = mainForm:GetChildChecked( "BuffTooltip", false )
	if Auras.wtBuffTooltip then
		Auras.wtBuffTooltipName    = Auras.wtBuffTooltip:GetChildChecked( "BuffTooltipName",    false )
		Auras.wtBuffTooltipDesc    = Auras.wtBuffTooltip:GetChildChecked( "BuffTooltipDesc",    false )
		Auras.wtBuffTooltipSpellId = Auras.wtBuffTooltip:GetChildChecked( "BuffTooltipSpellId", false )
		Auras.wtBuffTooltipCaster  = Auras.wtBuffTooltip:GetChildChecked( "BuffTooltipCaster",  false )
		Auras.wtBuffTooltip:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.85 })
		Auras.wtBuffTooltip:Show(false)
	end
	if Portraits.BindPortraits then Portraits.BindPortraits() end
	if Portraits.BindPortraits3D then Portraits.BindPortraits3D() end
	-- applyPortraitLayout itself also drives applyPartyPortraitLayout
	-- (see Portrait.lua) so ConfigForm's applyAllRefresh covers both.
	if Portraits.ApplyPortraitLayout then Portraits.ApplyPortraitLayout() end
	self:ApplySettings()

	-- Register all static TextView widgets for global font settings.
	-- baseSize matches the fontsize='' attr in each widget's FormatFileRef .txt.
	-- Per-widget alignx + color are passed so SetFormat preserves the original
	-- styling (only fontname + fontsize get scaled by uiFont* settings).
	-- Group fonts are applied when each member first appears.
	if Fonts.RegisterFontTarget then
		-- Unit names (NameLine.txt: alignx=left fontsize=16)
		Fonts.RegisterFontTarget( function() return Player.wtPlayerName end, 16, "text", "left", nil, true )
		Fonts.RegisterFontTarget( function() return Target.wtTargetName end, 16, "text", "left", nil, true )
		Fonts.RegisterFontTarget( function() return Target.wtPetName    end, 16, "text", "left", nil, true )
		Fonts.RegisterFontTarget( function() return Target.wtToTName    end, 16, "text", "left", nil, true )
		-- HP/MP/Cast bar text (BarLine.txt: alignx=center fontsize=12)
		Fonts.RegisterFontTarget( function() return Player.wtPlayerHPText   end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Player.wtPlayerCastText end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Target.wtTargetHPText   end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Target.wtTargetMPText   end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Target.wtTargetCastText end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Target.wtPetHPText      end, 12, "text", "center" )
		Fonts.RegisterFontTarget( function() return Target.wtToTHPText      end, 12, "text", "center" )
		-- Minimap header (center) + footer split: FPS left, time right.
		Fonts.RegisterFontTarget( function() return Minimap.wtMinimapHeader     end, 12, "text", "center", "0xff90ff90" )
		Fonts.RegisterFontTarget( function() return Minimap.wtMinimapFooter     end, 11, "text", "left",   "0xffcccccc" )
		Fonts.RegisterFontTarget( function() return Minimap.wtMinimapFooterTime end, 11, "text", "right",  "0xffcccccc" )
		-- Inspect popup (Title:center fontsize=16, GS:center fontsize=11 with color)
	end
	if Fonts.ApplyFontSettings then Fonts.ApplyFontSettings() end
end

function Interface:Register()
	self:Listen( "EVENT_UNIT_LEVEL_CHANGED", function( owner, params ) owner.OnLevelChanged( params ) end )
	self:Listen( "EVENT_UNIT_CLASS_CHANGED", function( owner, params ) owner.OnUnitClassChanged( params ) end )
	self:Listen( "EVENT_UNIT_DEAD_CHANGED", function( owner, params ) owner.OnUnitDeadChanged( params ) end )
	self:Listen( "EVENT_OBJECT_COMBAT_STATUS_CHANGED", function( owner, params ) owner.OnCombatStatusChanged( params ) end )
	self:Listen( "EVENT_INTERFACE_TOGGLE", function( owner, params ) owner.OnInterfaceToggle( params ) end )
	self:Listen( "EVENT_UNIT_PVP_FLAG_CHANGED", function( _, params ) E.Pvp.OnUnitPvpFlagChanged( params ) end )
	self:Listen( "EVENT_EFFECT_FINISHED", function( _, params ) Auras.OnBuffTooltipEffectFinished( params ) end )
	self:Listen( "EVENT_MISSION_FREE_PORTRAIT_SLOT", function( _, params ) Portraits.OnMissionFreePortraitSlot( params ) end )
	self:Reaction( "mui_buff_hover", Auras.OnReactionMuiBuffHover )
	self:Reaction( "mui_buff_rmb", Auras.OnReactionMuiBuffRmb )
	self:Reaction( "mui_test_exit", TestMode.OnReactionMuiTestExit )
	self:Reaction( "mui_pvpflag_hover", E.Pvp.OnReactionMuiPvpFlagHover )
	self:Reaction( "mui_ui_button_lmb", Widgets.OnReactionMuiUiButtonLmb )
	self:Reaction( "mui_ui_checkbox_lmb", Widgets.OnReactionMuiUiCheckboxLmb )
	self:Reaction( "mui_ui_radio_lmb", Widgets.OnReactionMuiUiRadioLmb )
	self:Reaction( "mui_ui_dropdown_lmb", Widgets.OnReactionMuiUiDropdownLmb )
	self:Reaction( "mui_ui_dropdown_pick_lmb", Widgets.OnReactionMuiUiDropdownPickLmb )
	self:Reaction( "mui_ui_input_changed", Widgets.OnReactionMuiUiInputChanged )
	self:Reaction( "mui_ui_input_enter", Widgets.OnReactionMuiUiInputEnter )
	self:Reaction( "mui_ui_input_esc", Widgets.OnReactionMuiUiInputEsc )
	self:Reaction( "mui_ui_input_focus", Widgets.OnReactionMuiUiInputFocus )
	self:Reaction( "mui_ui_slider_changed", Widgets.OnReactionMuiUiSliderChanged )
	self:Reaction( "mui_ui_scrollbar_changed", Widgets.OnReactionMuiUiScrollBarChanged )
end

function Interface:Setup()
	if DataBars.ApplyCustomTexts then DataBars.ApplyCustomTexts() end
	if DataBars.InitDataTexts then DataBars.InitDataTexts() end
end

function Interface:Shutdown()
	if TestMode.active then TestMode.MuiTestStop( true ) end
	Portraits.ClearAllPortraits()
end
