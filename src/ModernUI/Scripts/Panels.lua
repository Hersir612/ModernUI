-- SPDX-License-Identifier: GPL-3.0-or-later

function E.Minimap:Bind()
	wtMinimap = mainForm:GetChildChecked( "Minimap", false )
	if wtMinimap then
		wtMinimapClip     = wtMinimap:GetChildChecked( "MinimapClip",     false )
		wtMinimapHeader     = wtMinimap:GetChildChecked( "MinimapHeader",     false )
		wtMinimapFooter     = wtMinimap:GetChildChecked( "MinimapFooter",     false )
		wtMinimapFooterTime = wtMinimap:GetChildChecked( "MinimapFooterTime", false )
		wtMinimapZoomIn   = wtMinimap:GetChildChecked( "MinimapZoomIn",   false )
		wtMinimapZoomOut  = wtMinimap:GetChildChecked( "MinimapZoomOut",  false )
		if wtMinimapZoomIn  then wtMinimapZoomIn:SetVal("button_label", userMods.ToWString( "+" )) end
		if wtMinimapZoomOut then wtMinimapZoomOut:SetVal("button_label", userMods.ToWString( "-" )) end
		if wtMinimapClip then
			wtMinimapMapLayer = wtMinimapClip:GetChildChecked( "MinimapMapLayer", false )
			wtMinimapArrow    = wtMinimapClip:GetChildChecked( "MinimapAvatarArrow", false )
			if wtMinimapArrow then
				wtMinimapArrow:SetBackgroundColor(AVATAR_ARROW)
			end
			if wtMinimapMapLayer then
				bindMinimapDots()
			end
		end
	end
end

function E.DataBars:Bind()
	wtExpBar = mainForm:GetChildChecked( "ExperienceBar", false )
	if wtExpBar and bindDataBar then bindDataBar( wtExpBar, "exp" ) end
	wtRepBar = mainForm:GetChildChecked( "ReputationBar", false )
	if wtRepBar and bindDataBar then bindDataBar( wtRepBar, "rep" ) end
	wtSparkBar = mainForm:GetChildChecked( "SparkBar", false )
	if wtSparkBar and bindDataBar then bindDataBar( wtSparkBar, "spark" ) end
	wtDataTexts = mainForm:GetChildChecked( "DataTextsPanel", false )
	if wtDataTexts then
		wtDataTextsText = wtDataTexts:GetChildChecked( "BarText", false )
		wtDataTexts:SetBackgroundColor((settings and settings.colors and settings.colors.dataBarBg) or { r = 0.1, g = 0.1, b = 0.1, a = 0.8 })
	end
end

function E.ClassBar:Bind()
	wtClassBar = mainForm:GetChildChecked( "ClassBar", false )
	if wtClassBar and bindClassBar then bindClassBar() end
	if bindClassBarTooltip then bindClassBarTooltip() end
end

function E.Nameplates:Bind()
	if bindNameplates then bindNameplates() end
end

function E.Inspect:Bind()
	wtInspectForm = mainForm:GetChildChecked( "InspectForm", false )
	if wtInspectForm then
		bindInspectStats()
	end
end

function E.Minimap:Register()
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", OnAvatarZoneChanged )
	self:Listen( "EVENT_AVATAR_DIR_CHANGED", OnAvatarDirChanged )
	self:Listen( "EVENT_AVATAR_CLIENT_ZONE_CHANGED", OnAvatarClientZoneChanged )
	self:Listen( "EVENT_SOS_STARTED", OnSosChanged )
	self:Listen( "EVENT_SOS_FINISHED", OnSosChanged )
	self:Listen( "EVENT_QUEST_BOOK_CHANGED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_OBJECTIVE_UPDATED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_READY_TO_RETURN_CHANGED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_COMPLETED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_DISCARDED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_ABANDONED", OnQuestChanged )
	self:Listen( "EVENT_QUEST_FAILED", OnQuestChanged )
	self:Reaction( "mui_minimap_zoom_zoomin", OnReactionMuiMinimapZoomIn )
	self:Reaction( "mui_minimap_zoom_zoomout", OnReactionMuiMinimapZoomOut )
end

function E.DataBars:Register()
	self:Listen( "EVENT_AVATAR_EXPERIENCE_CHANGED", OnAvatarExperienceChanged )
	self:Listen( "EVENT_REPUTATION_VALUE_CHANGED", OnReputationChanged )
	self:Listen( "EVENT_REPUTATION_LEVEL_CHANGED", OnReputationChanged )
	self:Listen( "EVENT_NEW_REPUTATION_APPEARED", OnReputationChanged )
	self:Listen( "EVENT_SOUL_PROGRESS_EXPERIENCE_CHANGED", OnSoulProgressChanged )
	self:Reaction( "mui_exp_hover", OnReactionMuiExpHover )
	self:Reaction( "mui_rep_hover", OnReactionMuiRepHover )
	self:Reaction( "mui_spark_hover", OnReactionMuiSparkHover )
	self:Reaction( "mui_spark_lmb", OnReactionMuiSparkLmb )
end

function E.ClassBar:Register()
	self:Listen( "EVENT_VARIABLE_VALUE_CHANGED", OnVariableValueChanged )
	self:Listen( "EVENT_AVATAR_BARRIERS_CHANGED", OnAvatarBarriersChanged )
	self:Listen( "EVENT_TALENTS_CHANGED", OnTalentsChanged )
	self:Listen( "EVENT_AVATAR_STALKER_CARTRIDGE_BELT_CHANGED", OnVariableValueChanged )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_ADDED", OnVariableValueChanged )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_REMOVED", OnVariableValueChanged )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_CHANGED", OnVariableValueChanged )
	self:Reaction( "mui_classbar_hover", OnReactionMuiClassBarHover )
	self:Reaction( "mui_classbar_pip_hover", OnReactionMuiClassBarPipHover )
end

function E.Nameplates:Register()
	self:Listen( "EVENT_MOB_RELATED_QUESTS_CHANGED", OnNpObjective )
	self:Listen( "EVENT_QUEST_OBJECTIVE_UPDATED", OnNpObjective )
	self:Listen( "EVENT_CURRENT_QUEST_CHANGED", OnNpObjective )
	self:Listen( "EVENT_QUEST_BOOK_CHANGED", OnNpObjective )
	self:Listen( "EVENT_UNITS_CHANGED", OnNpUnitsChanged )
	self:Listen( "EVENT_OBJECTS_HEALTH_CHANGED", OnNpObjectsHealth )
	self:Listen( "EVENT_UNIT_RELATION_CHANGED", OnNpRelationChanged )
	self:Listen( "EVENT_UNIT_FACTION_CHANGED", OnNpRelationChanged )
	self:Listen( "EVENT_INGAME_UNDER_CURSOR_CHANGED", OnNpUnderCursor )
	self:Listen( "EVENT_UNIT_TAG_CHANGED", OnNpTagChanged )
	self:Listen( "EVENT_UNIT_LEVEL_CHANGED", OnNpLevelChanged )
	self:Listen( "EVENT_OBJECT_COMBAT_STATUS_CHANGED", OnNpCombatStatus )
	self:Listen( "EVENT_QUEST_MARK_UPDATED", OnNpQuestMark )
	self:Listen( "EVENT_OBJECT_NAME_CHANGED", OnNpNameChanged )
	self:Listen( "EVENT_UNIT_DEAD_CHANGED", OnNpUnitDead )
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", OnNpZoneChanged )
	self:Listen( "EVENT_INTERFACE_TOGGLE", OnNpInterfaceToggle )
	self:Listen( "EVENT_CANNOT_ATTACH_WIDGET_3D", OnNpCannotAttach )
end

function E.Inspect:Register()
	self:Listen( "EVENT_INSPECT_STARTED", OnInspectStarted )
	self:Listen( "EVENT_INSPECT_FINISHED", OnInspectFinished )
	self:EngineEvent( "LIBGS_GEARSCORE_AVAILABLE", OnGearScoreAvailable )
	if GS and GS.Init then
		GS.OnInspectData = inspectOnLibGSData
		GS.Init(true, true)
	end
end

function E.Minimap:Setup()
	recomputeMinimapZone()
	self:ApplySettings()
end

function E.Minimap:Shutdown()
	minimapStockShutdown()
end

function E.ClassBar:Setup()
	-- avatar class is known now; clears the cached className on relog
	if refreshClassBarOnAvatarCreated then refreshClassBarOnAvatarCreated() end
end

function E.DataBars:Setup()
	if initDataBars then initDataBars() end
	if enforceHideStockProgress then enforceHideStockProgress() end
end

function E.DataBars:ApplySettings( flags )
	if flags.barLayout then rebindDataBars(); return end
	initDataBars()
end

function E.Bags:Setup()
	if applyBagsSettings then applyBagsSettings() end
end

function E.Bags:Shutdown()
	bagsShutdown()
	bagsProbeShutdown()
end

function E.Nameplates:Shutdown()
	npShutdown()
end

function E.Inspect:Shutdown()
	if inspectState.active then hideInspect() end
	if GS then
		GS.OnInspectData = nil
		if GS.EnableTargetInspection then GS.EnableTargetInspection( false ) end
	end
end

function E.ClassBar:ApplySettings() refreshClassBar() end
function E.Minimap:ApplySettings()
	refreshMinimap()
	applyMinimapStockSettings()
end
function E.Nameplates:ApplySettings() applyNameplatesSettings() end
function E.Bags:ApplySettings() applyBagsSettings() end
