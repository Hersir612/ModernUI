-- SPDX-License-Identifier: GPL-3.0-or-later

function E.Interface:ApplySettings()
	if not settings then return end
	-- Group containers + cast bars use EmptyScalingLayer back layer which
	-- defaults to WHITE without an explicit SetBackgroundColor. Paint them
	-- groupBg so empty space matches the unit-frame style.
	for _, w in ipairs( {
		wtPlayerGroup, wtPlayerCastBar,
		wtTargetGroup, wtTargetCastBar,
		wtPetGroup, wtToTGroup,
	} ) do
		if w then w:SetBackgroundColor(settings.colors.groupBg) end
	end
	-- Buff frames intentionally render with no background — buff icons should
	-- float on whatever's behind. Explicit alpha=0 override (the default white
	-- would otherwise show through).
	local transparent = { r = 0, g = 0, b = 0, a = 0 }
	if wtPlayerBuffsFrame  then wtPlayerBuffsFrame:SetBackgroundColor(transparent) end
	if wtTargetBuffsFrame  then wtTargetBuffsFrame:SetBackgroundColor(transparent) end
	-- HP/MP/Cast bar fills get the bar-background color (slightly different
	-- shade than the surrounding group bg).
	for _, bar in ipairs( {
		wtPlayerHPBar, wtPlayerCastBar,
		wtTargetHPBar, wtTargetMPBar, wtTargetCastBar,
		wtPetHPBar,    wtToTHPBar,
	} ) do
		if bar then bar:SetBackgroundColor(settings.colors.barBg) end
	end
	for _, bar in pairs( wtPartyHPBar ) do bar:SetBackgroundColor( settings.colors.barBg ) end
	for n, slot in pairs( wtRaidSlot ) do
		if raidMembers[ n ] or not raidMoveShowingSlot( n ) then slot:SetBackgroundColor( settings.colors.barBg ) end
	end
end

function OnInterfaceToggle( params )
	if not params then return end
	if params.toggleTarget ~= ENUM_InterfaceToggle_Target_All then return end
	uiHidden = params.hide and true or false
	if uiHidden and muiTest then muiTestHide() end
	if uiHidden then
		if dataBarsHidden then dataBarsHidden() end
		if raidMoveCancel then raidMoveCancel( false ) end
		if resetAuraBars then resetAuraBars() end
		for _, w in ipairs( {
			wtPlayerGroup, wtPlayerBuffsFrame, wtPlayerCastBar,
			wtTargetGroup, wtTargetBuffsFrame, wtTargetCastBar,
			wtPetGroup, wtToTGroup,
			wtPartyGroup, wtRaidGroup,
			wtBardBuffsFrame,
			wtClassBar,
			wtExpBar, wtRepBar, wtSparkBar, wtDataTexts,
			wtMinimap,
		} ) do
			if w then w:Show(false) end
		end
		hidePartyMenu()
	else
		refreshPlayer()
		refreshTarget()
		refreshPet()
		refreshToT()
		refreshParty()
		refreshRaid()
		if wtMinimap then wtMinimap:Show( true ); refreshMinimap() end
		if refreshBardBuffs then refreshBardBuffs() end
		if refreshClassBar then refreshClassBar() end
		if muiTest then muiTestRefresh( true ) end
	end
end

function E.Interface:Bind()
	wtBuffTooltip = mainForm:GetChildChecked( "BuffTooltip", false )
	if wtBuffTooltip then
		wtBuffTooltipName    = wtBuffTooltip:GetChildChecked( "BuffTooltipName",    false )
		wtBuffTooltipDesc    = wtBuffTooltip:GetChildChecked( "BuffTooltipDesc",    false )
		wtBuffTooltipSpellId = wtBuffTooltip:GetChildChecked( "BuffTooltipSpellId", false )
		wtBuffTooltipCaster  = wtBuffTooltip:GetChildChecked( "BuffTooltipCaster",  false )
		wtBuffTooltip:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.85 })
		wtBuffTooltip:Show(false)
	end
	if bindPortraits then bindPortraits() end
	if bindPortraits3D then bindPortraits3D() end
	if bindPartyPortraits then bindPartyPortraits() end
	-- applyPortraitLayout itself also drives applyPartyPortraitLayout
	-- (see Portrait.lua) so ConfigForm's applyAllRefresh covers both.
	if applyPortraitLayout then applyPortraitLayout() end
	self:ApplySettings()

	-- Register all static TextView widgets for global font settings.
	-- baseSize matches the fontsize='' attr in each widget's FormatFileRef .txt.
	-- Per-widget alignx + color are passed so SetFormat preserves the original
	-- styling (only fontname + fontsize get scaled by uiFont* settings).
	-- Lazy getters because party/raid array slots may not be bound yet.
	if registerFontTarget then
		-- Unit names (NameLine.txt: alignx=left fontsize=16)
		registerFontTarget( function() return wtPlayerName end, 16, "text", "left" )
		registerFontTarget( function() return wtTargetName end, 16, "text", "left" )
		registerFontTarget( function() return wtPetName    end, 16, "text", "left" )
		registerFontTarget( function() return wtToTName    end, 16, "text", "left" )
		for n = 1, PARTY_SLOTS do
			registerFontTarget( function() return wtPartyName[ n ] end, 16, "text", "left" )
		end
		for n = 1, RAID_SLOTS do
			registerFontTarget( function() return wtRaidName[ n ] end, 16, "text", "left" )
		end
		-- HP/MP/Cast bar text (BarLine.txt: alignx=center fontsize=12)
		registerFontTarget( function() return wtPlayerHPText   end, 12, "text", "center" )
		registerFontTarget( function() return wtPlayerCastText end, 12, "text", "center" )
		registerFontTarget( function() return wtTargetHPText   end, 12, "text", "center" )
		registerFontTarget( function() return wtTargetMPText   end, 12, "text", "center" )
		registerFontTarget( function() return wtTargetCastText end, 12, "text", "center" )
		registerFontTarget( function() return wtPetHPText      end, 12, "text", "center" )
		registerFontTarget( function() return wtToTHPText      end, 12, "text", "center" )
		for n = 1, PARTY_SLOTS do
			registerFontTarget( function() return wtPartyHPText[ n ] end, 12, "text", "center" )
		end
		-- Minimap header (center) + footer split: FPS left, time right.
		registerFontTarget( function() return wtMinimapHeader     end, 12, "text", "center", "0xff90ff90" )
		registerFontTarget( function() return wtMinimapFooter     end, 11, "text", "left",   "0xffcccccc" )
		registerFontTarget( function() return wtMinimapFooterTime end, 11, "text", "right",  "0xffcccccc" )
		-- Inspect popup (Title:center fontsize=16, GS:center fontsize=11 with color)
	end
	if applyFontSettings then applyFontSettings() end
end

function E.Interface:Register()
	self:Listen( "EVENT_PICK_OBJECT", OnMuiPickObjectCloseMenu )
	self:Listen( "EVENT_UNIT_LEVEL_CHANGED", OnLevelChanged )
	self:Listen( "EVENT_UNIT_CLASS_CHANGED", OnUnitClassChanged )
	self:Listen( "EVENT_UNIT_DEAD_CHANGED", OnUnitDeadChanged )
	self:Listen( "EVENT_OBJECT_COMBAT_STATUS_CHANGED", OnCombatStatusChanged )
	self:Listen( "EVENT_INTERFACE_TOGGLE", OnInterfaceToggle )
	self:Listen( "EVENT_UNIT_PVP_FLAG_CHANGED", OnUnitPvpFlagChanged )
	self:Listen( "EVENT_EFFECT_FINISHED", OnBuffTooltipEffectFinished )
	self:Listen( "EVENT_MISSION_FREE_PORTRAIT_SLOT", OnMissionFreePortraitSlot )
	self:Reaction( "mui_buff_hover", OnReactionMuiBuffHover )
	self:Reaction( "mui_buff_rmb", OnReactionMuiBuffRmb )
	self:Reaction( "mui_test_exit", OnReactionMuiTestExit )
	self:Reaction( "mui_unit_lmb", OnReactionMuiUnitLmb )
	self:Reaction( "mui_unit_rmb", OnReactionMuiUnitRmb )
	self:Reaction( "mui_menu_btn", OnReactionMuiMenuBtn )
	self:Reaction( "mui_pvpflag_hover", OnReactionMuiPvpFlagHover )
	self:Reaction( "mui_ui_button_lmb", OnReactionMuiUiButtonLmb )
	self:Reaction( "mui_ui_checkbox_lmb", OnReactionMuiUiCheckboxLmb )
	self:Reaction( "mui_ui_radio_lmb", OnReactionMuiUiRadioLmb )
	self:Reaction( "mui_ui_dropdown_lmb", OnReactionMuiUiDropdownLmb )
	self:Reaction( "mui_ui_dropdown_pick_lmb", OnReactionMuiUiDropdownPickLmb )
	self:Reaction( "mui_ui_input_changed", OnReactionMuiUiInputChanged )
	self:Reaction( "mui_ui_input_enter", OnReactionMuiUiInputEnter )
	self:Reaction( "mui_ui_input_esc", OnReactionMuiUiInputEsc )
	self:Reaction( "mui_ui_input_focus", OnReactionMuiUiInputFocus )
	self:Reaction( "mui_ui_slider_changed", OnReactionMuiUiSliderChanged )
	self:Reaction( "mui_ui_scrollbar_changed", OnReactionMuiUiScrollBarChanged )
end

function E.Interface:Setup()
	if applyCustomTexts then applyCustomTexts() end
	if initDataTexts then initDataTexts() end
end

function E.Interface:Shutdown()
	if muiTest then muiTestStop( true ) end
	clearAllPortraits()
	shutdownRoleEvents()
end
