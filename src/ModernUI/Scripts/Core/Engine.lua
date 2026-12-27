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

---@class MuiModule
---@field engineEvents table<string, function>
---@field reactions table<string, function>
---@field delays table<number, boolean>
---@field Bind? fun(self: MuiModule): boolean?
---@field Register? fun(self: MuiModule)
---@field Setup? fun(self: MuiModule, id?: ObjectId)
---@field ApplySettings? fun(self: MuiModule, flags: table)
---@field Refresh? fun(self: MuiModule)
---@field Shutdown? fun(self: MuiModule)
---@field Schedule? fun(self: MuiModule, scheduler: table)

local module = {}

---@param event string
---@param handler fun(owner: MuiModule, params: table)
function module:Listen( event, handler )
	self:RegisterEvent( event, function( _, params ) handler( self, params ) end )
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
	self:UnregisterAllMessages()
	self:CancelAllTimers()
	for name, handler in pairs( self.engineEvents ) do common.UnRegisterEventHandler( handler, name ) end
	for name, handler in pairs( self.reactions ) do common.UnRegisterReactionHandler( handler, name ) end
	self.engineEvents, self.reactions = {}, {}
end

E.Visibility, E.Pvp = {}, {}
E.Formatting, E.Colors, E.Widgets, E.Bars = {}, {}, {}, {}
E.Auras, E.Roster, E.Units, E.Cast = {}, {}, {}, {}
E.Portraits, E.Fonts, E.Constants = {}, {}, {}

E.moduleOrder = {
	"UnitEvents", "UnitMenu", "TestMode",
	"Stock", "Player", "Target", "Group", "AuraBars", "Minimap", "ClassBar", "DataBars",
	"Nameplates", "Bags", "Inspect", "Interface", "Fixators", "Config", "Diagnostics", "Scheduler",
}
for _, name in ipairs( E.moduleOrder ) do
	local m = E:NewModule( name, module, "AceEvent-3.0", "AceTimer-3.0" )
	m.engineEvents, m.reactions, m.delays = {}, {}, {}
	E[ name ] = m
end

function E:BuildLabel()
	if self.revision == "" then return self.VERSION end
	return self.VERSION .. " (" .. self.revision .. ")"
end
