-- SPDX-License-Identifier: GPL-3.0-or-later

Global( "E", LibStub( "AceAddon-3.0" ):NewAddon( "ModernUI",
	"AceConsole-3.0", "AceEvent-3.0", "AceTimer-3.0" ) )

E.Libs = {}
local function addlib( key, major ) E.Libs[ key ] = LibStub( major, true ) end
addlib( "AceDB",        "AceDB-3.0" )
addlib( "AceDBOptions", "AceDBOptions-3.0" )
addlib( "AceConfig",    "AceConfig-3.0" )
addlib( "ACD",          "AceConfigDialog-Allods" )
addlib( "ACH",          "LibAceConfigHelper" )
addlib( "LSM",          "LibSharedMedia-3.0" )

local module = {}

-- AceEvent supplies the event name before the engine payload. Keep the
-- existing global handlers callable with just the payload.
function module:Listen( event, handler )
	self:RegisterEvent( event, function( _, params ) handler( params ) end )
end

function module:EngineEvent( event, handler )
	common.RegisterEventHandler( handler, event )
	self.engineEvents[ event ] = handler
end

function module:Reaction( name, handler )
	common.RegisterReactionHandler( handler, name )
	self.reactions[ name ] = handler
end

-- Keep short engine delays in milliseconds. References may be reused
-- immediately after firing, so remove them before invoking the callback.
function module:Delay( ms, callback, ... )
	local ref
	ref = common.DelayedCall( ms, function( ... )
		self.delays[ ref ] = nil
		callback( ... )
	end, ... )
	self.delays[ ref ] = true
end

function module:Release()
	for ref in pairs( self.delays ) do common.CancelDelayedCall( ref ) end
	self.delays = {}
	self:UnregisterAllEvents()
	self:CancelAllTimers()
	for name, handler in pairs( self.engineEvents ) do common.UnRegisterEventHandler( handler, name ) end
	for name, handler in pairs( self.reactions ) do common.UnRegisterReactionHandler( handler, name ) end
end

local order = {
	"Stock", "Player", "Target", "Group", "AuraBars", "Minimap", "ClassBar", "DataBars",
	"Nameplates", "Bags", "Inspect", "Interface", "Fixators", "Config", "Diagnostics", "Scheduler",
}
for _, name in ipairs( order ) do
	local m = E:NewModule( name, module, "AceEvent-3.0", "AceTimer-3.0" )
	m.engineEvents, m.reactions, m.delays = {}, {}, {}
	E[ name ] = m
end

function E:Bind()
	if self.bound then return true end
	for _, name in ipairs( order ) do
		local m = self[ name ]
		if m.Bind and m:Bind() == false then return false end
	end
	self.bound = true
	return true
end

function E:Register()
	if self.registered then return end
	self.registered = true
	for _, name in ipairs( order ) do
		local m = self[ name ]
		if m.Register then m:Register() end
	end
	self:RegisterEvent( "EVENT_AVATAR_CREATED", function() E:AvatarSetup() end )
end

function E:AvatarSetup()
	if self.stopped then return end
	self.entered = true
	if muiTest then muiTestStop( true ) end
	self.AuraBars:Setup()
	self.Player:Setup( avatar.GetId() )
	self.Target:Setup()
	self.Group:Setup()
	self.Minimap:Setup()
	enforceStockPlates()
	self.ClassBar:Setup()
	if initBardBuffs then initBardBuffs() end
	self.DataBars:Setup()
	self.Interface:Setup()
	self.Fixators:Setup()
	self.Bags:Setup()
	self.Config:Setup()
end

-- A mid-session enable can happen without AVATAR_CREATED. The second
-- timer handles this case for a bound form, once the avatar exists.
function E:OnEnable()
	if not self.bound then
		self:AvatarSetup()
		self:RegisterEvent( "EVENT_AVATAR_CREATED", function() E:AvatarSetup() end )
	end
end

function E:Shutdown()
	if self.stopped then return end
	self.stopped = true
	self:UnregisterAllEvents()
	self:CancelAllTimers()
	for i = #order, 1, -1 do
		local m = self[ order[ i ] ]
		m:Release()
		if m.Shutdown then m:Shutdown() end
	end
end
