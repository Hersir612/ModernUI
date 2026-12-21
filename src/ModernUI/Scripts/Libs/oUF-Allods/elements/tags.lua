--------------------------------------------------------------------------------
-- oUF-Allods :: Tags element (port of oUF elements/tags.lua)
--
-- Event-driven text: frame:Tag(textAdapter, '[name] [perhp]%') renders tags
-- into the adapter and re-renders ONLY when an event tied to a used tag fires
-- for the frame's unit. Event storms are coalesced exactly like upstream: the
-- handler marks the string dirty, a single 0.1s flush updates each dirty
-- string once.
--
-- Tag events ride frame:RegisterEvent (not a side registry): on Allods,
-- personal events do not fire at all until the engine filter is enabled for
-- the unit id, and frame:RegisterEvent is what owns those claims — including
-- moving them when the frame's unit changes.
--
-- Tag syntax (upstream-compatible): [prefix$>name<$suffix(a,r,g,s)] — prefix /
-- suffix render only when the tag yields a value; (args) are passed to the tag
-- method after the unit id.
--
-- Divergences from upstream: tag methods are plain FUNCTIONS (no loadstring
-- sandbox / _TAGS env); color-escape tags are omitted (Allods TextViews color
-- via CSS classes, not inline escapes); no .extraUnits.
--
-- API:
--   frame:Tag(text, tagString)  - text = oUF:CreateText(...) or {SetText=fn}
--   frame:Untag(text)
--   text.frequentUpdates = seconds|true - re-render on a timer instead of events
--   oUF.Tags.Methods[name] = function(id, ...) -> value|nil
--   oUF.Tags.Events[name]  = 'EVENT_A EVENT_B'  (space-separated)
--   oUF.Tags.SharedEvents[event] = true        (event has no unit id)
--------------------------------------------------------------------------------

local oUF = LibStub('oUF-Allods')
local AceCore = LibStub('AceCore-3.0')
local FromWS = AceCore.FromWS
local Private = oUF.Private
local Dispatcher = oUF.dispatcher

local next, type, tostring, tonumber, unpack = next, type, tostring, tonumber, unpack
local format, gmatch, floor = string.format, string.gmatch, math.floor
local tinsert, tconcat = table.insert, table.concat

oUF.Tags = oUF.Tags or { Methods = {}, Events = {}, SharedEvents = {}, Vars = {} }
local Tags = oUF.Tags

------------------------------------------------------------------ built-in tags
local function hpinfo(id) return id ~= nil and object.GetHealthInfo(id) or nil end
local function mpinfo(id) return id ~= nil and object.GetManaInfo(id) or nil end

local function stripMarkup(s)
	if(type(s) ~= 'string') then return s end
	return (s:gsub('<[^>]+>', ''))
end

if(not next(Tags.Methods)) then
	Tags.Methods.name = function(id)
		local ws = object.GetName(id)
		local s = ws and FromWS(ws)
		return s and stripMarkup(s) or nil
	end
	Tags.Methods.level = function(id)
		local lvl = unit.GetLevel(id)
		return lvl and lvl > 0 and lvl or nil
	end
	Tags.Methods.class = function(id)
		local c = unit.GetClass(id)
		return c and c.className or nil
	end
	Tags.Methods.curhp = function(id)
		local i = hpinfo(id); return i and i.value
	end
	Tags.Methods.maxhp = function(id)
		local i = hpinfo(id); return i and i.limit
	end
	Tags.Methods.perhp = function(id)
		local i = hpinfo(id)
		if(not i) then return nil end
		if(i.value and i.limit and i.limit > 0) then return floor(i.value / i.limit * 100 + 0.5) end
		return i.valuePercents and floor(i.valuePercents + 0.5) or nil
	end
	Tags.Methods.missinghp = function(id)
		local i = hpinfo(id)
		if(i and i.value and i.limit and i.limit > i.value) then return i.limit - i.value end
		return nil
	end
	Tags.Methods.curmp = function(id)
		local i = mpinfo(id); return i and i.value
	end
	Tags.Methods.maxmp = function(id)
		local i = mpinfo(id); return i and i.limit
	end
	Tags.Methods.permp = function(id)
		local i = mpinfo(id)
		if(not i) then return nil end
		if(i.value and i.limit and i.limit > 0) then return floor(i.value / i.limit * 100 + 0.5) end
		return i.valuePercents and floor(i.valuePercents + 0.5) or nil
	end
	Tags.Methods.dead = function(id)
		return object.IsDead(id) == true and 'Dead' or nil
	end
	Tags.Methods.shorthp = function(id)
		local i = hpinfo(id)
		local v = i and i.value
		if(not v) then return nil end
		if(v >= 1000000) then return format('%.1fM', v / 1000000) end
		if(v >= 1000) then return format('%.1fk', v / 1000) end
		return v
	end

	Tags.Events.name = 'EVENT_OBJECT_NAME_CHANGED'
	Tags.Events.level = 'EVENT_UNIT_LEVEL_CHANGED'
	Tags.Events.curhp = 'EVENT_OBJECT_HEALTH_CHANGED'
	Tags.Events.maxhp = 'EVENT_OBJECT_HEALTH_CHANGED'
	Tags.Events.perhp = 'EVENT_OBJECT_HEALTH_CHANGED'
	Tags.Events.missinghp = 'EVENT_OBJECT_HEALTH_CHANGED'
	Tags.Events.shorthp = 'EVENT_OBJECT_HEALTH_CHANGED'
	Tags.Events.curmp = 'EVENT_OBJECT_MANA_CHANGED'
	Tags.Events.maxmp = 'EVENT_OBJECT_MANA_CHANGED'
	Tags.Events.permp = 'EVENT_OBJECT_MANA_CHANGED'
	Tags.Events.dead = 'EVENT_UNIT_DEAD_CHANGED EVENT_OBJECT_HEALTH_CHANGED'
end

------------------------------------------------------------------------- parser
-- full tag syntax: '[prefix$>tag-name<$suffix(a,r,g,s)]'
local bracketData = {} -- bracket -> {name=, prefix=, suffix=, args={}}

local function getBracketData(bracket)
	local data = bracketData[bracket]
	if(data) then return data end

	local inner = bracket:sub(2, -2) -- strip [ ]

	local args
	local argStr = inner:match('%((.-)%)$')
	if(argStr) then
		inner = inner:gsub('%(.-%)$', '')
		args = {}
		for a in gmatch(argStr, '[^,]+') do
			tinsert(args, tonumber(a) or a)
		end
	end

	local prefix, rest = inner:match('^(.-)%$>(.+)$')
	if(prefix) then inner = rest else prefix = nil end

	local suffix
	local namePart, suf = inner:match('^(.-)<%$(.+)$')
	if(namePart) then inner = namePart; suffix = suf end

	data = { name = inner, prefix = prefix, suffix = suffix, args = args }
	bracketData[bracket] = data
	return data
end
Private.getBracketData = getBracketData

------------------------------------------------------------------------ engine
local timerStrings = {}   -- period -> { textObj = true }
local timerHandles = {}   -- period -> AceTimer handle
local dirtyStrings = {}
local flushHandle = nil

local function UpdateTag(text)
	local parent = text.parent
	local id = parent and parent.id

	local parts = text.__parts or {}
	text.__parts = parts
	local n = 0

	for _, chunk in next, text.__chunks do
		if(type(chunk) == 'string') then
			n = n + 1; parts[n] = chunk
		else
			local value
			if(id ~= nil) then
				local fn = Tags.Methods[chunk.name]
				if(fn) then
					if(chunk.args) then
						value = fn(id, unpack(chunk.args))
					else
						value = fn(id)
					end
				end
			end
			if(value ~= nil and value ~= '') then
				n = n + 1
				parts[n] = (chunk.prefix or '') .. tostring(value) .. (chunk.suffix or '')
			end
		end
	end
	for i = n + 1, #parts do parts[i] = nil end

	text:SetText(tconcat(parts))
end

local function flushDirty()
	flushHandle = nil
	for text in next, dirtyStrings do
		if(text.parent) then -- still tagged (visibility was checked at dispatch)
			UpdateTag(text)
		end
	end
	AceCore.twipe(dirtyStrings)
end

local function markDirty(text)
	dirtyStrings[text] = true
	if(not flushHandle) then
		flushHandle = Dispatcher:ScheduleTimer(flushDirty, 0.1)
	end
end

-- ONE handler per frame for every tag event: routeEvent already filtered by
-- visibility and unit id; here we just mark the strings using this event.
local function tagsFrameHandler(frame, event, _params)
	local tags = frame.__tags
	if(not tags) then return end
	for text in next, tags do
		if(text.__events and text.__events[event]) then
			markDirty(text)
		end
	end
end

local function timerTick(period)
	local strings = timerStrings[period]
	if(not strings) then return end
	for text in next, strings do
		if(text.parent and text.parent.id ~= nil and text.parent:IsShown()) then
			UpdateTag(text)
		end
	end
end

local function compile(text, tagString)
	local chunks = {}
	local pos = 1
	while(true) do
		local s, e = tagString:find('%[..-%]', pos)
		if(not s) then
			if(pos <= #tagString) then tinsert(chunks, tagString:sub(pos)) end
			break
		end
		if(s > pos) then tinsert(chunks, tagString:sub(pos, s - 1)) end
		tinsert(chunks, getBracketData(tagString:sub(s, e)))
		pos = e + 1
	end
	text.__chunks = chunks
end

------------------------------------------------------------------ frame methods
local function Tag(self, text, tagString)
	if(type(text) ~= 'table' or type(text.SetText) ~= 'function') then
		return AceCore.errorf('Tag: a text adapter with :SetText is required.')
	end
	if(type(tagString) ~= 'string') then
		return AceCore.errorf('Tag: tagString must be a string.')
	end

	if(text.parent) then text.parent:Untag(text) end

	text.parent = self
	text.UpdateTag = UpdateTag
	compile(text, tagString)
	text.__tagString = tagString
	text.__events = {}

	self.__tags = self.__tags or {}
	self.__tags[text] = true
	self.__tagEvents = self.__tagEvents or {} -- event -> refcount across this frame's tags

	local freq = text.frequentUpdates
	if(freq) then
		local period = type(freq) == 'number' and freq or 0.5
		local strings = timerStrings[period]
		if(not strings) then
			strings = {}
			timerStrings[period] = strings
			timerHandles[period] = Dispatcher:ScheduleRepeatingTimer(function() timerTick(period) end, period)
		end
		strings[text] = true
		text.__timerPeriod = period
	else
		for bracket in gmatch(tagString, '%[..-%]') do
			local data = getBracketData(bracket)
			local events = Tags.Events[data.name]
			if(events) then
				for event in gmatch(events, '%S+') do
					if(not text.__events[event]) then
						text.__events[event] = true
						local count = self.__tagEvents[event] or 0
						self.__tagEvents[event] = count + 1
						if(count == 0) then
							self:RegisterEvent(event, tagsFrameHandler, Tags.SharedEvents[event] and true or nil)
						end
					end
				end
			end
		end
	end

	UpdateTag(text)
end

local function Untag(self, text)
	if(type(text) ~= 'table') then return end
	if(not self.__tags or not self.__tags[text]) then return end

	if(text.__events) then
		for event in next, text.__events do
			local count = (self.__tagEvents and self.__tagEvents[event] or 1) - 1
			self.__tagEvents[event] = count > 0 and count or nil
			if(count <= 0) then
				self:UnregisterEvent(event, tagsFrameHandler)
			end
		end
	end
	if(text.__timerPeriod and timerStrings[text.__timerPeriod]) then
		local period = text.__timerPeriod
		timerStrings[period][text] = nil
		if(not next(timerStrings[period])) then -- last frequent string: stop the timer
			Dispatcher:CancelTimer(timerHandles[period])
			timerHandles[period] = nil
			timerStrings[period] = nil
		end
	end

	dirtyStrings[text] = nil
	self.__tags[text] = nil
	text.parent = nil
	text.__chunks = nil
	text.__events = nil
	text.__timerPeriod = nil
end

local function Update(self, _event, _params)
	-- full-frame updates (unit change etc.) re-render every tag immediately
	if(self.__tags) then
		for text in next, self.__tags do
			UpdateTag(text)
		end
	end
end

local function Enable(self)
	-- the element is "always available": frame:Tag does the real wiring
	return true
end

local function Disable(self)
	if(self.__tags) then
		for text in next, self.__tags do
			Untag(self, text)
		end
	end
end

oUF:RegisterMetaFunction('Tag', Tag)
oUF:RegisterMetaFunction('Untag', Untag)
oUF:RegisterMetaFunction('UpdateTags', Update)
oUF:AddElement('Tags', Update, Enable, Disable)
