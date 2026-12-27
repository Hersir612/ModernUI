-- SPDX-License-Identifier: GPL-3.0-or-later

local NP = E.Nameplates

function NP:Bind()
	if NP.BindNameplates then NP.BindNameplates() end
end

function NP:Register()
	self:Listen( "EVENT_POS_CONVERTER_CHANGED", function() NP.view.nameScaleChanged() end )
	self:RegisterMessage( "MUI_RESOURCES_CHANGED", function() NP.NpUpdateResource() end )
	self:Listen( "EVENT_MOB_RELATED_QUESTS_CHANGED", function( owner, params ) owner.OnNpObjective( params ) end )
	self:Listen( "EVENT_QUEST_OBJECTIVE_UPDATED", function( owner, params ) owner.OnNpObjective( params ) end )
	self:Listen( "EVENT_CURRENT_QUEST_CHANGED", function( owner, params ) owner.OnNpObjective( params ) end )
	self:Listen( "EVENT_QUEST_BOOK_CHANGED", function( owner, params ) owner.OnNpObjective( params ) end )
	self:Listen( "EVENT_UNITS_CHANGED", function( owner, params ) owner.OnNpUnitsChanged( params ) end )
	self:Listen( "EVENT_OBJECTS_HEALTH_CHANGED", function( owner, params ) owner.OnNpObjectsHealth( params ) end )
	self:Listen( "EVENT_UNIT_RELATION_CHANGED", function( owner, params ) owner.OnNpRelationChanged( params ) end )
	self:Listen( "EVENT_UNIT_FACTION_CHANGED", function( owner, params ) owner.OnNpRelationChanged( params ) end )
	self:Listen( "EVENT_INGAME_UNDER_CURSOR_CHANGED", function( owner, params ) owner.OnNpUnderCursor( params ) end )
	self:Listen( "EVENT_UNIT_TAG_CHANGED", function( owner, params ) owner.OnNpTagChanged( params ) end )
	self:Listen( "EVENT_UNIT_LEVEL_CHANGED", function( owner, params ) owner.OnNpLevelChanged( params ) end )
	self:Listen( "EVENT_OBJECT_COMBAT_STATUS_CHANGED", function( owner, params ) owner.OnNpCombatStatus( params ) end )
	self:Listen( "EVENT_QUEST_MARK_UPDATED", function( owner, params ) owner.OnNpQuestMark( params ) end )
	self:Listen( "EVENT_OBJECT_NAME_CHANGED", function( owner, params ) owner.OnNpNameChanged( params ) end )
	self:Listen( "EVENT_UNIT_DEAD_CHANGED", function( owner, params ) owner.OnNpUnitDead( params ) end )
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", function( owner, params ) owner.OnNpZoneChanged( params ) end )
	self:Listen( "EVENT_INTERFACE_TOGGLE", function( owner, params ) owner.OnNpInterfaceToggle( params ) end )
	self:Listen( "EVENT_CANNOT_ATTACH_WIDGET_3D", function( owner, params ) owner.OnNpCannotAttach( params ) end )
end

function NP:Shutdown()
	NP.NpShutdown()
end

function NP:ApplySettings() NP.ApplyNameplatesSettings() end

function NP:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		NP.view.measureNames()
		if self.NpTimerTick then self.NpTimerTick( now ) end
	end )
end
