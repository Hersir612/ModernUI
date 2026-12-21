--------------------------------------------------------------------------------
-- oUF-Allods — a port of the oUF unit-frame framework to Allods Online.
--
-- Derived from oUF (https://github.com/oUF-wow/oUF):
--   Copyright (c) 2006-2026 Trond A Ekseth <troeks@gmail.com>
--   Copyright (c) 2016-2026 Val Voronov <i.lightspark@gmail.com>
--   Copyright (c) 2016-2026 Adrian L Lange <contact@p3lim.net>
--   Copyright (c) 2016-2026 Rainrider <rainrider.wow@gmail.com>
-- Used under the MIT-style oUF license; see LICENSE-oUF.txt in this directory.
--
-- WHAT SURVIVES FROM UPSTREAM: the style registry + Spawn factory, the element
-- contract (AddElement(name, update, enable, disable) with Enable/Disable per
-- frame, __elements walk in UpdateAllElements, Override/Pre/Post hooks), the
-- per-frame multi-handler event API (frame:RegisterEvent(event, func,
-- unitless)), eventless units on shared pollers, the login factory queue and
-- the shared colors table.
--
-- WHAT IS ALLODS-SPECIFIC:
-- * Units are runtime ObjectIds, not WoW unit tokens. A frame is spawned with
--   a TOKEN ('player', 'target', 'targettarget'/'tot', 'pet', 'partyN',
--   'raidN'); a resolver registry maps token -> current id and re-resolves on
--   the appropriate engine events (or a poll for tokens without events).
-- * WoW's per-frame RegisterUnitEvent does not exist; the engine filter
--   (common.EnablePersonalEvent) is addon-global per (event, unitId). All
--   engine wiring goes through ONE dispatcher built on AceEvent-3.0 v2
--   refcounted claims, token = the frame object, so any number of frames can
--   watch the same unit and claims release correctly on unit change.
-- * There are no protected/secure frames on Allods, so the entire secure
--   header/attribute machinery of upstream is dropped. A "frame" here is a
--   plain Lua object; the layout attaches real XDB widgets to it (optionally
--   a root widget for visibility) and wraps fills/labels in the Bar/Text
--   adapters below (StatusBar/FontString do not exist on Allods).
--
-- Layout sketch:
--   local oUF = LibStub('oUF-Allods')
--   oUF:RegisterStyle('MyStyle', function(self, unit)
--       self:SetRootWidget(myGroupWidget)
--       self.Health = oUF:CreateBar(myFillWidget)
--       self:Tag(oUF:CreateText(myNameWidget), '[name] [level]')
--   end)
--   oUF:Factory(function(self) self:Spawn('player'); self:Spawn('target') end)
--------------------------------------------------------------------------------

local MAJOR, MINOR = "oUF-Allods", 1
local oUF = LibStub:NewLibrary(MAJOR, MINOR)
if not oUF then return end

local AceCore = LibStub("AceCore-3.0")
local AceEvent = LibStub("AceEvent-3.0")
local AceTimer = LibStub("AceTimer-3.0")

local errorf = AceCore.errorf

local type, next, pairs, ipairs, select = type, next, pairs, ipairs, select
local setmetatable, tostring, tonumber = setmetatable, tostring, tonumber
local tinsert, tremove = table.insert, table.remove
local floor = math.floor

oUF.Private = oUF.Private or {}
local Private = oUF.Private

------------------------------------------------------------------------ utils
function Private.argcheck(value, num, ...)
	for i = 1, select('#', ...) do
		if(type(value) == select(i, ...)) then return end
	end
	errorf("Bad argument #%d (%s expected, got %s)", num, table.concat({...}, '/'), type(value))
end
local argcheck = Private.argcheck

-- ObjectId equality: ids are primitives in practice, but engine handles may be
-- tables/userdata carrying :IsEqual — try both (same rule as ModernUI).
function Private.idEq(a, b)
	if(a == b) then return true end
	if(a == nil or b == nil) then return false end
	local t = type(a)
	if((t == 'table' or t == 'userdata') and a.IsEqual) then
		return a:IsEqual(b) == true
	end
	return false
end
local idEq = Private.idEq

function Private.unitExists(id)
	return id ~= nil and object.IsExist(id) == true
end
local unitExists = Private.unitExists

--------------------------------------------------------------------- registry
local styles, style = {}, nil
local callback = {}
local elements = {}
local activeElements = {}

oUF.objects = oUF.objects or {}
local objects = oUF.objects

-------------------------------------------------------------------- dispatcher
-- One AceEvent consumer routes every engine event into per-frame handlers.
-- Unit events ride AceEvent v2 personal-event CLAIMS with token = frame, so
-- the engine filter is refcounted across frames sharing a unit.
oUF.dispatcher = oUF.dispatcher or {}
local Dispatcher = oUF.dispatcher
AceEvent:Embed(Dispatcher)
AceTimer:Embed(Dispatcher)

oUF.eventRegistry = oUF.eventRegistry or {} -- event -> {unit={frame=true}, unitless={frame=true}, wired=bool}
local eventRegistry = oUF.eventRegistry

-- The engine supports per-unit filters (EnablePersonalEvent) ONLY for this
-- closed set (CommonEnablePersonalEvent.md). Everything else streams globally
-- for nearby units and is narrowed by the dispatcher's id-matching alone —
-- claiming a non-personal event would C-error into the log on every unit
-- change. NOTE the filter table is global to the whole interface: events also
-- arrive for ids OTHER addons enabled, which is why routeEvent always matches
-- the params id against the frame id and never trusts the stream.
-- Client 18.0: EVENT_HEALING_RECEIVED split into EVENT_UNIT_HEAL_RECEIVED and
-- EVENT_DEVICE_HEAL_RECEIVED; EVENT_UNIT_MANA_* are gone, and
-- EVENT_OBJECT_MANA_CHANGED / EVENT_MANA_RECEIVED now need an object filter
-- (the engine forms them only for enrolled pairs), so they join the set.
oUF.personalEvents = oUF.personalEvents or {
	EVENT_UNIT_HEAL_RECEIVED = true,
	EVENT_DEVICE_HEAL_RECEIVED = true,
	EVENT_OBJECT_MANA_CHANGED = true,
	EVENT_MANA_RECEIVED = true,
	EVENT_UNIT_DAMAGE_RECEIVED = true,
	EVENT_DEVICE_DAMAGE_RECEIVED = true,
	EVENT_OBJECT_BUFFS_CHANGED = true,
	EVENT_OBJECT_BUFF_ADDED = true,
	EVENT_OBJECT_BUFF_REMOVED = true,
	EVENT_OBJECT_BUFF_CHANGED = true,
	EVENT_OBJECT_HEALTH_CHANGED = true,
}
local personalEvents = oUF.personalEvents

--[[ oUF:SetEventPersonal(event, isPersonal)
Marks an event as engine-filterable (or not) if the engine's closed set ever
changes. Affects which unit events get EnablePersonalEvent claims.
--]]
function oUF:SetEventPersonal(event, isPersonal)
	argcheck(event, 2, 'string')
	personalEvents[event] = isPersonal and true or nil
end

-- params id field varies per event (id / unitId / objectId / targetId);
-- override per event via oUF:SetEventIdKey when the default probe misfires.
oUF.eventIdKeys = oUF.eventIdKeys or {}
local eventIdKeys = oUF.eventIdKeys

function oUF:SetEventIdKey(event, key)
	argcheck(event, 2, 'string')
	eventIdKeys[event] = key
end

local function extractId(event, params)
	if(type(params) ~= 'table') then return nil end
	local key = eventIdKeys[event]
	if(key) then return params[key] end
	local id = params.id
	if(id == nil) then id = params.unitId end
	if(id == nil) then id = params.objectId end
	if(id == nil) then id = params.targetId end
	return id
end
Private.extractId = extractId

-- CallbackHandler keeps ONE callback per (self, event), and Dispatcher is one
-- self for the whole library — so every engine event funnels through a single
-- masterRoute (assigned at the end of this file) that fans out to unit
-- re-resolution, per-frame dispatch and the factory gate. Registering it is
-- overwrite-idempotent.
local masterRoute

local event_metatable = {
	__call = function(funcs, self, ...)
		for _, func in next, funcs do
			func(self, ...)
		end
	end,
}

local function dispatchFrame(frame, event, params)
	local handler = frame[event]
	if(handler) then return handler(frame, event, params) end
end

local function routeEvent(event, params)
	local reg = eventRegistry[event]
	if(not reg) then return end

	if(next(reg.unit)) then
		local pid = extractId(event, params)
		for frame in next, reg.unit do
			-- a unit event without an id in params is delivered to every
			-- claimed frame (the engine filter already narrowed the stream)
			if(frame:IsShown() and frame.id ~= nil and (pid == nil or idEq(pid, frame.id))) then
				dispatchFrame(frame, event, params)
			end
		end
	end

	for frame in next, reg.unitless do
		if(frame:IsShown()) then
			dispatchFrame(frame, event, params)
		end
	end
end
Private.routeEvent = routeEvent

-- Swap a frame's resolved id: move its personal-event claims and report change.
local function updateUnitId(frame, newId)
	if(idEq(frame.id, newId)) then return false end

	if(frame.unitEvents) then
		for event in next, frame.unitEvents do
			if(personalEvents[event]) then
				if(frame.id ~= nil) then
					Dispatcher:UnregisterPersonalEvent(event, frame.id, frame)
				end
				if(newId ~= nil) then
					Dispatcher:RegisterPersonalEvent(event, newId, masterRoute, frame)
				end
			end
		end
	end

	frame.id = newId
	return true
end
Private.updateUnitId = updateUnitId

---------------------------------------------------------------- unit resolvers
-- token -> current ObjectId. `events` re-resolve the token; `poll` (seconds)
-- drives tokens with no announcing event (targettarget, pet).
local GROUP_EVENTS = {
	'EVENT_GROUP_APPEARED', 'EVENT_GROUP_DISAPPEARED', 'EVENT_GROUP_CHANGED',
	'EVENT_GROUP_CONVERTED', 'EVENT_GROUP_LEADER_CHANGED',
	'EVENT_GROUP_MEMBER_ADDED', 'EVENT_GROUP_MEMBER_REMOVED', 'EVENT_GROUP_MEMBER_CHANGED',
}
local RAID_EVENTS = {
	'EVENT_RAID_APPEARED', 'EVENT_RAID_DISAPPEARED', 'EVENT_RAID_CHANGED',
	'EVENT_RAID_LEADER_CHANGED',
	'EVENT_RAID_MEMBER_ADDED', 'EVENT_RAID_MEMBER_REMOVED', 'EVENT_RAID_MEMBER_CHANGED',
}

local function resolvePlayer()
	-- IsExist gates GetId: pre-avatar GetId throws + C-logs (resolvers run early)
	return avatar.IsExist() and avatar.GetId() or nil
end

local function resolveTarget()
	return avatar.IsExist() and avatar.GetTarget() or nil
end

local function resolveToT()
	local tid = avatar.IsExist() and avatar.GetTarget() or nil
	if(tid == nil or object.IsExist(tid) ~= true) then return nil end
	return unit.GetTarget(tid)
end

local function resolvePet()
	local pid = avatar.IsExist() and avatar.GetId() or nil
	if(pid == nil) then return nil end
	return unit.GetActivePet(pid)
end

-- group.GetMembers(): the avatar itself is index 1; partyN = the N-th OTHER
-- member (WoW party1..4 semantics, extended to 5 for Allods six-man groups).
local function resolveParty(_, n)
	-- GetMembers outside a group is an official API error — gate on IsExist
	if(group.IsExist() ~= true) then return nil end
	local members = group.GetMembers()
	if(type(members) ~= 'table') then return nil end
	local m = members[n + 1]
	return type(m) == 'table' and m.id or nil
end

-- raid.GetMembers(): nested groups; raidN walks groups in order. Calling it
-- outside a raid is an official API error (C-side log spam) — gate on IsExist.
local function resolveRaid(_, n)
	if(raid.IsExist() ~= true) then return nil end
	local groups = raid.GetMembers()
	if(type(groups) ~= 'table') then return nil end
	local i = 0
	for _, grp in ipairs(groups) do
		if(type(grp) == 'table') then
			for _, m in ipairs(grp) do
				i = i + 1
				if(i == n) then return type(m) == 'table' and m.id or nil end
			end
		end
	end
	return nil
end

oUF.resolvers = oUF.resolvers or {}
local resolvers = oUF.resolvers

--[[ oUF:RegisterUnitResolver(spec)
Registers (prepends, so layouts can override built-ins) a unit-token resolver.

* spec.match   - function(token) -> truthy (optionally a capture, e.g. slot N) when this resolver owns the token
* spec.resolve - function(token, n) -> ObjectId or nil
* spec.events  - array of engine events that re-resolve the token (table?)
* spec.poll    - poll period in seconds for tokens without events (number?)
--]]
function oUF:RegisterUnitResolver(spec)
	argcheck(spec, 2, 'table')
	argcheck(spec.match, 2, 'function')
	argcheck(spec.resolve, 2, 'function')
	tinsert(resolvers, 1, spec)
end

if(#resolvers == 0) then
	resolvers[#resolvers + 1] = { match = function(u) return u == 'player' end,
		resolve = resolvePlayer, events = {'EVENT_AVATAR_CREATED'} }
	resolvers[#resolvers + 1] = { match = function(u) return u == 'target' end,
		resolve = resolveTarget, events = {'EVENT_AVATAR_TARGET_CHANGED', 'EVENT_AVATAR_CREATED'} }
	resolvers[#resolvers + 1] = { match = function(u) return u == 'targettarget' or u == 'tot' end,
		resolve = resolveToT, events = {'EVENT_AVATAR_TARGET_CHANGED'}, poll = 0.5 }
	resolvers[#resolvers + 1] = { match = function(u) return u == 'pet' end,
		resolve = resolvePet, events = {'EVENT_AVATAR_CREATED'}, poll = 0.5 }
	resolvers[#resolvers + 1] = { match = function(u) return tonumber(u:match('^party(%d+)$')) end,
		resolve = resolveParty, events = GROUP_EVENTS }
	resolvers[#resolvers + 1] = { match = function(u) return tonumber(u:match('^raid(%d+)$')) end,
		resolve = resolveRaid, events = RAID_EVENTS }
end

local function findResolver(token)
	for _, spec in ipairs(resolvers) do
		local n = spec.match(token)
		if(n) then return spec, tonumber(n) or nil end
	end
end

----------------------------------------------------------- resolver event flow
oUF.resolverEvents = oUF.resolverEvents or {} -- event -> {frame=true}
local resolverEvents = oUF.resolverEvents

local function evalUnit(frame, event)
	local spec = frame.__resolver
	if(not spec) then return end

	local newId = spec.resolve(frame.unit, frame.__resolverArg)
	if(newId ~= nil and object.IsExist(newId) ~= true) then
		newId = nil
	end

	if(updateUnitId(frame, newId)) then
		if(frame.autoVisibility ~= false) then
			if(newId ~= nil) then frame:Show() else frame:Hide() end
		end

		if(newId ~= nil) then
			frame:UpdateAllElements(event or 'UnitChanged')
		end

		--[[ Callback: frame:PostUnitChanged(id)
		Fired after the frame's resolved unit id has changed (id may be nil).
		--]]
		if(frame.PostUnitChanged) then frame:PostUnitChanged(newId) end
		return true
	end
end
Private.evalUnit = evalUnit

local function routeResolverEvent(event, _params)
	local watchers = resolverEvents[event]
	if(not watchers) then return end
	for frame in next, watchers do
		evalUnit(frame, event)
	end
end

local function wireResolver(frame, spec)
	if(spec.events) then
		for _, event in ipairs(spec.events) do
			local watchers = resolverEvents[event]
			if(not watchers) then
				watchers = {}
				resolverEvents[event] = watchers
				Dispatcher:RegisterEvent(event, masterRoute)
			end
			watchers[frame] = true
		end
	end
end

----------------------------------------------------------------- eventless poll
oUF.pollers = oUF.pollers or {} -- period -> {frames={frame=true}, handle=timer}
local pollers = oUF.pollers

local function pollTick(period)
	local bucket = pollers[period]
	if(not bucket) then return end
	for frame in next, bucket.frames do
		local changed = evalUnit(frame, 'OnUpdate')
		-- upstream parity: eventless frames run a periodic full update. Opt
		-- out with frame.fullUpdateOnPoll = false (personal events still
		-- arrive for the resolved id — better than WoW can do).
		if(not changed and frame.fullUpdateOnPoll ~= false
				and frame.id ~= nil and frame:IsShown()) then
			frame:UpdateAllElements('OnUpdate')
		end
	end
end

--[[ oUF:HandleEventlessUnit(frame[, period])
Puts the frame on a shared poll bucket (default 0.5s) that re-resolves its
unit and runs periodic updates — for tokens with no announcing event.
--]]
function oUF:HandleEventlessUnit(frame, period)
	period = tonumber(period) or frame.onUpdateFrequency or 0.5

	for _, bucket in pairs(pollers) do
		bucket.frames[frame] = nil
	end

	local bucket = pollers[period]
	if(not bucket) then
		bucket = { frames = {} }
		bucket.handle = Dispatcher:ScheduleRepeatingTimer(function() pollTick(period) end, period)
		pollers[period] = bucket
	end
	bucket.frames[frame] = true
end

------------------------------------------------------------------ frame mixin
local frame_metatable = { __index = {} }
Private.frame_metatable = frame_metatable
local frame_index = frame_metatable.__index

--[[ frame:SetRootWidget(widget)
Binds the frame's root Allods widget: drives IsShown() and auto-visibility.
--]]
function frame_index:SetRootWidget(widget)
	self.__root = widget
end

function frame_index:GetRootWidget()
	return self.__root
end

function frame_index:IsShown()
	if(self.__root) then
		return self.__root:IsVisible() ~= false
	end
	return self.__shown ~= false
end
frame_index.IsVisible = frame_index.IsShown

function frame_index:Show()
	self.__shown = true
	if(self.__root) then self.__root:Show(true) end
end

function frame_index:Hide()
	self.__shown = false
	if(self.__root) then self.__root:Show(false) end
end

--[[ frame:RegisterEvent(event, func[, unitless])
Adds an event handler. Multiple handlers per (frame, event) are supported and
deduplicated. Non-unitless events are unit events: delivery is matched against
the frame's resolved id, and the engine personal-event filter is claimed for it
(AceEvent v2 claim, token = this frame).
--]]
function frame_index:RegisterEvent(event, func, unitless)
	argcheck(event, 2, 'string')
	argcheck(func, 3, 'function')

	local curev = self[event]
	if(curev) then
		local kind = type(curev)
		if(kind == 'function' and curev ~= func) then
			self[event] = setmetatable({curev, func}, event_metatable)
		elseif(kind == 'table') then
			for _, infunc in next, curev do
				if(infunc == func) then return end
			end
			tinsert(curev, func)
		end
		return
	end

	self[event] = func

	local reg = eventRegistry[event]
	if(not reg) then
		reg = { unit = {}, unitless = {} }
		eventRegistry[event] = reg
	end

	if(unitless) then
		reg.unitless[self] = true
	else
		reg.unit[self] = true
		self.unitEvents = self.unitEvents or {}
		self.unitEvents[event] = true
		if(self.id ~= nil and personalEvents[event]) then
			Dispatcher:RegisterPersonalEvent(event, self.id, masterRoute, self)
		end
	end

	if(not reg.wired) then
		reg.wired = true
		Dispatcher:RegisterEvent(event, masterRoute)
	end
end

--[[ frame:UnregisterEvent(event, func)
Removes one handler; when the last handler goes, releases the frame's claim.
--]]
function frame_index:UnregisterEvent(event, func)
	argcheck(event, 2, 'string')

	local cleanUp = false
	local curev = self[event]
	if(type(curev) == 'table' and func) then
		for k, infunc in next, curev do
			if(infunc == func) then
				curev[k] = nil
				break
			end
		end
		if(not next(curev)) then cleanUp = true end
	end

	if(cleanUp or curev == func) then
		self[event] = nil

		local reg = eventRegistry[event]
		if(reg) then
			reg.unit[self] = nil
			reg.unitless[self] = nil
		end

		if(self.unitEvents and self.unitEvents[event]) then
			self.unitEvents[event] = nil
			if(self.id ~= nil and personalEvents[event]) then
				Dispatcher:UnregisterPersonalEvent(event, self.id, self)
			end
		end
	end
end

--[[ frame:EnableElement(name[, unit]) ]]
function frame_index:EnableElement(name, unit)
	argcheck(name, 2, 'string')

	local element = elements[name]
	if(not element or self:IsElementEnabled(name)) then return end

	if(element.enable(self, unit or self.unit)) then
		activeElements[self][name] = true
		if(element.update) then
			tinsert(self.__elements, element.update)
		end
	end
end

--[[ frame:DisableElement(name) ]]
function frame_index:DisableElement(name)
	argcheck(name, 2, 'string')

	local enabled = self:IsElementEnabled(name)
	if(not enabled) then return end

	local update = elements[name].update
	if(update) then
		for k, func in next, self.__elements do
			if(func == update) then
				tremove(self.__elements, k)
				break
			end
		end
	end

	activeElements[self][name] = nil
	return elements[name].disable(self)
end

--[[ frame:IsElementEnabled(name) ]]
function frame_index:IsElementEnabled(name)
	argcheck(name, 2, 'string')
	local element = elements[name]
	if(not element) then return end
	local active = activeElements[self]
	return active and active[name]
end

--[[ frame:UpdateAllElements(event) ]]
function frame_index:UpdateAllElements(event)
	if(not unitExists(self.id)) then return end

	--[[ Callback: frame:PreUpdate(event) ]]
	if(self.PreUpdate) then self:PreUpdate(event) end

	for _, func in next, self.__elements do
		func(self, event, self.id)
	end

	--[[ Callback: frame:PostUpdate(event) ]]
	if(self.PostUpdate) then self:PostUpdate(event) end
end

--[[ frame:ForceUpdate() — re-resolve the unit, then update everything. ]]
function frame_index:ForceUpdate()
	if(not evalUnit(self, 'ForceUpdate')) then
		self:UpdateAllElements('ForceUpdate')
	end
end

------------------------------------------------------------------- public API
--[[ oUF:RegisterInitCallback(func) ]]
function oUF:RegisterInitCallback(func)
	argcheck(func, 2, 'function')
	tinsert(callback, func)
end

--[[ oUF:RegisterMetaFunction(name, func) ]]
function oUF:RegisterMetaFunction(name, func)
	argcheck(name, 2, 'string')
	argcheck(func, 3, 'function', 'table')
	if(frame_index[name]) then return end
	frame_index[name] = func
end

--[[ oUF:RegisterStyle(name, func) ]]
function oUF:RegisterStyle(name, func)
	argcheck(name, 2, 'string')
	argcheck(func, 3, 'function', 'table')
	if(styles[name]) then return errorf('Style [%s] already registered.', name) end
	if(not style) then style = name end
	styles[name] = func
end

--[[ oUF:SetActiveStyle(name) ]]
function oUF:SetActiveStyle(name)
	argcheck(name, 2, 'string')
	if(not styles[name]) then return errorf('Style [%s] does not exist.', name) end
	style = name
end

function oUF:GetActiveStyle()
	return style
end

do
	local function iter(_, n)
		return (next(styles, n))
	end
	function oUF.IterateStyles()
		return iter, nil, nil
	end
end

--[[ oUF:AddElement(name, update, enable, disable) ]]
function oUF:AddElement(name, update, enable, disable)
	argcheck(name, 2, 'string')
	argcheck(update, 3, 'function', 'nil')
	argcheck(enable, 4, 'function')
	argcheck(disable, 5, 'function')

	if(elements[name]) then return errorf('Element [%s] is already registered.', name) end
	elements[name] = { update = update, enable = enable, disable = disable }
end

--[[ oUF:Spawn(unit[, name])
Creates a logical unit frame for the given token, applies the active style,
enables every registered element, resolves the unit and wires re-resolution.
--]]
function oUF:Spawn(unit, name)
	argcheck(unit, 2, 'string')
	if(not style) then return errorf('Unable to create frame. No styles have been registered.') end

	unit = unit:lower()

	local spec, n = findResolver(unit)
	if(not spec) then return errorf('No unit resolver matches token [%s].', unit) end

	local object = setmetatable({}, frame_metatable)
	object.__elements = {}
	object.style = style
	object.unit = unit
	object.name = name
	object.__resolver = spec
	object.__resolverArg = n

	tinsert(objects, object)

	local styleFunc = styles[style]
	styleFunc(object, unit)

	activeElements[object] = {}
	for element in next, elements do
		object:EnableElement(element, unit)
	end

	for _, func in next, callback do
		func(object)
	end

	wireResolver(object, spec)
	if(spec.poll) then
		self:HandleEventlessUnit(object, spec.poll)
	end

	evalUnit(object, 'Spawn')

	return object
end

------------------------------------------------------------------------ colors
-- Shared colors. Allods class names; values are layout-overridable.
oUF.colors = oUF.colors or {
	class = {
		BARD        = { r = 0.20, g = 0.90, b = 0.90, a = 1 },
		DRUID       = { r = 1.00, g = 0.46, b = 0.24, a = 1 },
		ENGINEER    = { r = 0.50, g = 0.50, b = 0.70, a = 1 },
		MAGE        = { r = 0.49, g = 0.62, b = 1.00, a = 1 },
		NECROMANCER = { r = 0.82, g = 0.27, b = 0.29, a = 1 },
		PALADIN     = { r = 0.81, g = 0.86, b = 0.61, a = 1 },
		PRIEST      = { r = 1.00, g = 0.81, b = 0.48, a = 1 },
		PSIONIC     = { r = 0.87, g = 0.48, b = 0.96, a = 1 },
		STALKER     = { r = 0.59, g = 0.80, b = 0.34, a = 1 },
		WARRIOR     = { r = 0.56, g = 0.47, b = 0.29, a = 1 },
		WARLOCK     = { r = 0.87, g = 0.48, b = 0.96, a = 1 },
	},
	health       = { r = 0.19, g = 0.75, b = 0.27, a = 1 },
	mana         = { r = 0.25, g = 0.45, b = 0.93, a = 1 },
	energy       = { r = 0.95, g = 0.85, b = 0.25, a = 1 },
	dead         = { r = 0.35, g = 0.35, b = 0.35, a = 1 },
	invulnerable = { r = 0.70, g = 0.70, b = 0.95, a = 1 },
	frozen       = { r = 0.55, g = 0.55, b = 0.60, a = 1 },
	cast         = { r = 0.90, g = 0.70, b = 0.25, a = 1 },
	smooth = {
		low  = { r = 0.85, g = 0.20, b = 0.15, a = 1 },
		high = { r = 0.19, g = 0.75, b = 0.27, a = 1 },
	},
}
frame_index.colors = oUF.colors

-- lerp helper for colorSmooth (reuses one table per bar — pass straight to
-- SetStatusBarColor, which copies the values into its cache key).
function Private.smoothColor(out, frac, low, high)
	if(frac < 0) then frac = 0 elseif(frac > 1) then frac = 1 end
	out.r = low.r + (high.r - low.r) * frac
	out.g = low.g + (high.g - low.g) * frac
	out.b = low.b + (high.b - low.b) * frac
	out.a = (low.a or 1) + ((high.a or 1) - (low.a or 1)) * frac
	return out
end

---------------------------------------------------------------------- adapters
-- StatusBar emulation over an Allods fill widget. Every Set* is change-cached:
-- no engine call when nothing moved (widget C-calls are the expensive part).
local barProto = {}
barProto.__index = barProto

function barProto:SetBaseWidth(px)
	self.baseW = px
	self.__lastPx = nil
end

function barProto:SetMinMaxValues(minVal, maxVal)
	self.min = minVal or 0
	self.max = (maxVal and maxVal > self.min) and maxVal or (self.min + 1)
end

function barProto:GetMinMaxValues()
	return self.min, self.max
end

local function barPx(bar, value)
	if(value < bar.min) then value = bar.min elseif(value > bar.max) then value = bar.max end
	return floor((value - bar.min) / (bar.max - bar.min) * bar.baseW + 0.5), value
end

function barProto:SetValue(value)
	if(value == nil) then return end
	local px
	px, value = barPx(self, value)
	self.value = value

	if(px == self.__lastPx) then return end
	self.__lastPx = px

	local fill = self.fill
	local p = fill:GetPlacementPlain()
	if(not p) then return end
	p.sizeX = px
	fill:SetPlacementPlain(p)
end

function barProto:GetValue()
	return self.value
end

function barProto:SetStatusBarColor(color)
	if(type(color) ~= 'table') then return end
	local key = color.r .. ':' .. color.g .. ':' .. color.b .. ':' .. (color.a or 1)
	if(key == self.__lastColor) then return end
	self.__lastColor = key
	self.fill:SetBackgroundColor(color)
end

-- Engine-side fill animation (PlayResizeEffect): one C-call animates the fill
-- for the whole duration — zero per-frame Lua (the Universe castbar pattern).
-- Caveat from WidgetPlayResizeEffect.md: the effect does NOT work on widgets
-- with WIDGET_ALIGN_BOTH or WIDGET_SIZING_CHILDREN/INTERNAL — layouts with
-- such fills must set bar.noEffects = true to force the per-frame path.
local EA_LINEAR = rawget(_G, 'EA_MONOTONOUS_INCREASE')

function barProto:CanAnimate()
	if(self.noEffects) then return false end
	local can = self.__canAnimate
	if(can == nil) then
		can = type(self.fill.PlayResizeEffect) == 'function'
		self.__canAnimate = can
	end
	return can
end

--[[ bar:AnimateValue(fromValue, toValue, durationMs)
Animates the fill engine-side between two values. Returns true when the effect
started (caller falls back to per-frame SetValue otherwise).
--]]
function barProto:AnimateValue(fromValue, toValue, durationMs)
	if(not self:CanAnimate() or not durationMs or durationMs <= 0) then return false end
	local fromPx = barPx(self, fromValue or self.value or self.min)
	local toPx
	toPx, toValue = barPx(self, toValue)
	self.fill:PlayResizeEffect(
		{ sizeX = fromPx }, { sizeX = toPx }, durationMs, EA_LINEAR)
	self.value = toValue        -- logical end state
	self.__lastPx = nil         -- placement no longer matches the cache
	return true
end

--[[ bar:StopAnimation()
Interrupts a running resize effect (the fill stays where the engine left it).
--]]
function barProto:StopAnimation()
	if(self.__canAnimate) then
		self.fill:FinishResizeEffect()
		self.__lastPx = nil
	end
end

function barProto:Show(state)
	if(state == nil) then state = true end
	if(state == self.__lastShown) then return end
	self.__lastShown = state
	self.fill:Show(state)
	if(self.bg) then self.bg:Show(state) end
end

function barProto:Hide()
	self:Show(false)
end

--[[ oUF:CreateBar(fillWidget[, baseWidth][, bgWidget])
Wraps an Allods fill widget into a StatusBar-like adapter. baseWidth defaults
to the widget's current sizeX (= the bar's 100% extent).
--]]
function oUF:CreateBar(fill, baseWidth, bg)
	argcheck(fill, 2, 'table', 'userdata')
	local p = fill:GetPlacementPlain()
	local bar = setmetatable({
		fill = fill,
		bg = bg,
		baseW = tonumber(baseWidth) or (p and p.sizeX) or 100,
		min = 0, max = 100, value = 0,
	}, barProto)
	return bar
end

-- TextView adapter: SetText with a last-string cache (a fresh WString never
-- compares equal, so the cache must be on the Lua string). The SetVal slot
-- name comes from the widget template's FormatFileRef (<r name="..."/>) —
-- 'text' is only a convention (ModernUI/MBM templates); stock templates use
-- 'value'/'name'/etc., so the tag is a CreateText parameter.
local textProto = {}
textProto.__index = textProto

function textProto:SetText(s)
	s = s == nil and '' or tostring(s)
	if(s == self.__last) then return end
	self.__last = s
	self.widget:SetVal(self.tag, AceCore.ToWS(s))
end

function textProto:GetText()
	return self.__last
end

function textProto:Show(state)
	if(state == nil) then state = true end
	if(state == self.__lastShown) then return end
	self.__lastShown = state
	self.widget:Show(state)
end

--[[ oUF:CreateText(textViewWidget[, tag])
`tag` is the placeholder name from the widget's format file; defaults to 'text'.
--]]
function oUF:CreateText(widget, tag)
	argcheck(widget, 2, 'table', 'userdata')
	return setmetatable({ widget = widget, tag = tag or 'text' }, textProto)
end

------------------------------------------------------------------------ factory
-- Defer layout spawning until the avatar exists (Allods analog of
-- PLAYER_LOGIN; widget/unit APIs are unsafe before EVENT_AVATAR_CREATED).
oUF.factoryQueue = oUF.factoryQueue or {}
local factoryQueue = oUF.factoryQueue
oUF.factoryActive = oUF.factoryActive ~= false

local function avatarReady()
	-- IsExist is the non-throwing probe: avatar.GetId before the avatar exists C-logs
	-- "GMUIHelper::IMainPlayer not found" past pcall (once per Factory call at load)
	if(not avatar.IsExist()) then return false end
	return avatar.GetId() ~= nil
end

local function runFactoryQueue()
	if(not oUF.factoryActive or not avatarReady()) then return end
	while(factoryQueue[1]) do
		local func = tremove(factoryQueue, 1)
		func(oUF)
	end
end

--[[ oUF:Factory(func) ]]
function oUF:Factory(func)
	argcheck(func, 2, 'function')
	if(self.factoryActive and avatarReady()) then
		return func(self)
	end
	tinsert(factoryQueue, func)
end

function oUF:EnableFactory()
	self.factoryActive = true
	runFactoryQueue()
end

function oUF:DisableFactory()
	self.factoryActive = false
end

function oUF:RunFactoryQueue()
	runFactoryQueue()
end

--------------------------------------------------------------------- wiring up
masterRoute = function(event, params)
	routeResolverEvent(event, params)
	routeEvent(event, params)
	if(event == 'EVENT_AVATAR_CREATED') then runFactoryQueue() end
end
Private.masterRoute = masterRoute

Dispatcher:RegisterEvent('EVENT_AVATAR_CREATED', masterRoute)

oUF.version = MINOR

return oUF
