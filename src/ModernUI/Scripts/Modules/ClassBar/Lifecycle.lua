-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

function ClassBar:Bind()
	ClassBar.wtClassBar = mainForm:GetChildChecked( "ClassBar", false )
	if ClassBar.wtClassBar and ClassBar.BindClassBar then ClassBar.BindClassBar() end
	if ClassBar.BindClassBarTooltip then ClassBar.BindClassBarTooltip() end
end

function ClassBar:Register()
	self:Listen( "EVENT_VARIABLE_ADDED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Listen( "EVENT_VARIABLE_REMOVED", function( owner, params ) owner.OnVariableRemoved( params ) end )
	self:Listen( "EVENT_VARIABLE_VALUE_CHANGED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Listen( "EVENT_AVATAR_BARRIERS_CHANGED", function( owner, params ) owner.OnAvatarBarriersChanged( params ) end )
	self:Listen( "EVENT_TALENTS_CHANGED", function( owner, params ) owner.OnTalentsChanged( params ) end )
	self:Listen( "EVENT_AVATAR_STALKER_CARTRIDGE_BELT_CHANGED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_ADDED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_REMOVED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Listen( "EVENT_AVATAR_PSIONIC_CONTACT_CHANGED", function( owner, params ) owner.OnVariableValueChanged( params ) end )
	self:Reaction( "mui_classbar_hover", ClassBar.OnReactionMuiClassBarHover )
	self:Reaction( "mui_classbar_pip_hover", ClassBar.OnReactionMuiClassBarPipHover )
end

function ClassBar:Setup()
	-- avatar class is known now; clears the cached className on relog
	if ClassBar.RefreshClassBarOnAvatarCreated then ClassBar.RefreshClassBarOnAvatarCreated() end
end

function ClassBar:ApplySettings() ClassBar.RefreshClassBar() end

function ClassBar:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		if self.ClassBarOnFrameTick then self.ClassBarOnFrameTick( now ) end
	end )
end
