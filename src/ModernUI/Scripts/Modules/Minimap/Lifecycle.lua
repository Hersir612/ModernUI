-- SPDX-License-Identifier: GPL-3.0-or-later

local Minimap = E.Minimap

function Minimap:Bind()
	Minimap.wtMinimap = mainForm:GetChildChecked( "Minimap", false )
	if Minimap.wtMinimap then
		Minimap.wtMinimapClip     = Minimap.wtMinimap:GetChildChecked( "MinimapClip",     false )
		Minimap.wtMinimapHeader     = Minimap.wtMinimap:GetChildChecked( "MinimapHeader",     false )
		Minimap.wtMinimapFooter     = Minimap.wtMinimap:GetChildChecked( "MinimapFooter",     false )
		Minimap.wtMinimapFooterTime = Minimap.wtMinimap:GetChildChecked( "MinimapFooterTime", false )
		Minimap.wtMinimapZoomIn   = Minimap.wtMinimap:GetChildChecked( "MinimapZoomIn",   false )
		Minimap.wtMinimapZoomOut  = Minimap.wtMinimap:GetChildChecked( "MinimapZoomOut",  false )
		if Minimap.wtMinimapZoomIn  then Minimap.wtMinimapZoomIn:SetVal("button_label", userMods.ToWString( "+" )) end
		if Minimap.wtMinimapZoomOut then Minimap.wtMinimapZoomOut:SetVal("button_label", userMods.ToWString( "-" )) end
		if Minimap.wtMinimapClip then
			Minimap.wtMinimapMapLayer = Minimap.wtMinimapClip:GetChildChecked( "MinimapMapLayer", false )
			Minimap.wtMinimapArrow    = Minimap.wtMinimapClip:GetChildChecked( "MinimapAvatarArrow", false )
			if Minimap.wtMinimapArrow then
				Minimap.wtMinimapArrow:SetBackgroundColor(Minimap.AVATAR_ARROW)
			end
			if Minimap.wtMinimapMapLayer then
				Minimap.BindMinimapDots()
			end
		end
	end
end

function Minimap:Register()
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", function( owner, params ) owner.OnAvatarZoneChanged( params ) end )
	self:Listen( "EVENT_AVATAR_DIR_CHANGED", function( owner, params ) owner.OnAvatarDirChanged( params ) end )
	self:Listen( "EVENT_AVATAR_CLIENT_ZONE_CHANGED", function( owner, params ) owner.OnAvatarClientZoneChanged( params ) end )
	self:Listen( "EVENT_SOS_STARTED", function( owner, params ) owner.OnSosChanged( params ) end )
	self:Listen( "EVENT_SOS_FINISHED", function( owner, params ) owner.OnSosChanged( params ) end )
	self:Listen( "EVENT_QUEST_BOOK_CHANGED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_OBJECTIVE_UPDATED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_READY_TO_RETURN_CHANGED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_COMPLETED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_DISCARDED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_ABANDONED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Listen( "EVENT_QUEST_FAILED", function( owner, params ) owner.OnQuestChanged( params ) end )
	self:Reaction( "mui_minimap_zoom_zoomin", Minimap.OnReactionMuiMinimapZoomIn )
	self:Reaction( "mui_minimap_zoom_zoomout", Minimap.OnReactionMuiMinimapZoomOut )
end

function Minimap:Setup()
	Minimap.RecomputeMinimapZone()
	self:ApplySettings()
end

function Minimap:Shutdown()
	Minimap.MinimapStockShutdown()
end

function Minimap:ApplySettings()
	Minimap.RefreshMinimap()
	Minimap.ApplyMinimapStockSettings()
end

function Minimap:Schedule( scheduler )
	scheduler:Periodic( { period = "minimapTickMs", fallback = 100, due = 0, run = function( nowMs )
		local b = E.Diagnostics.muiPerfB
		if b then b.mm = b.mm + 1 end
		self.RefreshMinimap( nowMs )
	end } )
end
