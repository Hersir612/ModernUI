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
	self:Listen( "EVENT_TALENTS_CHANGED", function( owner ) owner.OnVariableValueChanged() end )
	local function watch( class, events )
		for _, event in ipairs( events ) do
			self:Listen( event, function( owner )
				if owner.AvatarClassName() == class then owner.OnVariableValueChanged() end
			end )
		end
	end
	watch( "PALADIN", { "EVENT_AVATAR_BARRIERS_CHANGED" } )
	watch( "NECROMANCER", { "EVENT_NECROMANCER_BLOOD_POOL_CHANGED" } )
	watch( "WARRIOR", { "EVENT_AVATAR_WARRIOR_DAMAGE_POOL_ADDED", "EVENT_AVATAR_WARRIOR_DAMAGE_POOL_CHANGED",
		"EVENT_AVATAR_WARRIOR_DAMAGE_POOL_REMOVED" } )
	self:Listen( "EVENT_AVATAR_STALKER_CARTRIDGE_BELT_CHANGED", function( owner )
		owner.OnVariableValueChanged( { sysName = "StalkerArrows" } )
	end )
	for _, event in ipairs( { "EVENT_AVATAR_STALKER_DAMAGE_POOL_ADDED", "EVENT_AVATAR_STALKER_DAMAGE_POOL_CHANGED",
			"EVENT_AVATAR_STALKER_DAMAGE_POOL_REMOVED" } ) do
		self:Listen( event, function( owner ) owner.OnWoundsChanged() end )
	end
	watch( "PSIONIC", { "EVENT_AVATAR_PSIONIC_CONTACT_ADDED", "EVENT_AVATAR_PSIONIC_CONTACT_REMOVED",
		"EVENT_AVATAR_PSIONIC_CONTACT_CHANGED" } )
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

function ClassBar:Shutdown()
	if self.ResetWoundTimeline then self.ResetWoundTimeline() end
	self.resources.StalkerWounds = nil
end
