--------------------------------------------------------------------------------
-- oUF-Allods :: Auras element (port of oUF elements/auras.lua)
--
-- Widget: self.Auras — a table describing one aura strip. Because widget
-- creation on Allods needs XDB descs, button creation/rendering is supplied by
-- the layout; the element owns the DATA machinery: incremental updates, the
-- filter/sort pipeline and the changed-gate that upstream oUF uses so that a
-- health tick never rebuilds the strip.
--
-- Required on the element:
--   :CreateButton(index) -> button   - create the index-th button widget (any table)
--   :UpdateButton(button, info, position) - render one aura into a button
--
-- Optional:
--   .num                 - max buttons to show (default 8)
--   :FilterAura(id, info) -> boolean - show this aura? (default: all)
--   .SortAuras(a, b)     - comparator over aura infos (default: stable by buffId)
--   :HideButton(button)  - hide one button (default: button:Show(false) / .Show(button,false))
--   :PreUpdate(id, isFullUpdate), :PostUpdate(id, visible, full)
--   .Override(self, event, params)  - replace the whole internal update
--   .skipChangedEvents   - don't subscribe EVENT_OBJECT_BUFF_CHANGED (boolean).
--                          CHANGED also fires on "unnatural" remaining-time
--                          updates; per ModernBossMod's notes, subscribing it
--                          for every raid member floods — raid layouts that
--                          don't render stacks/durations should opt out.
--
-- Data flow (upstream pattern, Allods events):
-- * full update (unit change / ForceUpdate): object.GetBuffs(id, true), then
--   ONE batch object.GetBuffsInfo(ids) -> element.all map { buffId = info }
--   (per-id GetBuffInfo fallback when the batch API is absent).
-- * EVENT_OBJECT_BUFF_ADDED/REMOVED: re-fetch the id list (cheap) and DIFF it
--   against element.all — only NEW ids hit GetBuffInfo. A removed buffId is
--   already invalid for GetBuff* queries (ObjectBuffRemoved.md), which the
--   diff never does.
-- * EVENT_OBJECT_BUFF_CHANGED: params.buffId (always present per the official
--   event docs) merges the light object.GetBuffDynamicInfo triple
--   { durationMs, remainingMs, stackCount } into the held info — CHANGED can
--   only alter those; a missing buffId degrades to batch-refreshing held ids.
-- * Buttons are touched ONLY when the visible set actually changed
--   (`changed` gate); the sorted array is wiped+rebuilt, never table.remove'd.
--
-- Buff info fields (object.GetBuffInfo, instance): id, name (WString with
-- markup), texture, isPositive, stackCount, durationMs, remainingMs, casterId.
-- Client 18.0 dropped the producer table; object.GetBuffProducer(id) has it.
--------------------------------------------------------------------------------

local oUF = LibStub('oUF-Allods')
local AceCore = LibStub('AceCore-3.0')

local next, type, ipairs = next, type, ipairs
local tinsert, tsort, twipe = table.insert, table.sort, AceCore.twipe

local function defaultSort(a, b)
	local ai, bi = a.id or 0, b.id or 0
	if(type(ai) == 'number' and type(bi) == 'number') then return ai < bi end
	return tostring(ai) < tostring(bi)
end

local function hideButton(element, button)
	if(element.HideButton) then return element:HideButton(button) end
	if(button.Show) then button:Show(false) end
end

local function fetchIds(id)
	local buffs = object.GetBuffs(id, true)
	return type(buffs) == 'table' and buffs or nil
end

local function readInfo(buffId)
	local info = object.GetBuffInfo(buffId)
	if(type(info) == 'table') then
		if(info.id == nil) then info.id = buffId end
		return info
	end
	return nil
end

-- Batch fetch: ONE C-call for the whole strip via object.GetBuffsInfo(ids)
-- (Universe PlayerBuffs.lua pattern, returns { buffId = info }); falls back to
-- per-id GetBuffInfo when the batch API is unavailable (feature-detect, not
-- pcall — the no-pcall rule stands).
local function readInfos(ids)
	local map = type(object.GetBuffsInfo) == 'function' and object.GetBuffsInfo(ids) or nil
	if(type(map) == 'table') then
		for buffId, info in next, map do
			if(type(info) == 'table' and info.id == nil) then info.id = buffId end
		end
		return map
	end
	map = {}
	for _, buffId in ipairs(ids) do
		map[buffId] = readInfo(buffId)
	end
	return map
end

-- CHANGED refresh: object.GetBuffDynamicInfo(buffId) returns just
-- { durationMs, remainingMs, stackCount } — the only fields BUFF_CHANGED can
-- alter — far cheaper than a full GetBuffInfo. Merged into the held info;
-- falls back to a full re-read when the API is unavailable (and to nil when
-- the buff died between the event and the read — the strip then drops it).
local function readDynamic(info)
	local dyn = type(object.GetBuffDynamicInfo) == 'function'
		and object.GetBuffDynamicInfo(info.id) or nil
	if(type(dyn) == 'table') then
		info.stackCount = dyn.stackCount
		info.remainingMs = dyn.remainingMs
		info.durationMs = dyn.durationMs
		return info
	end
	return readInfo(info.id)
end

local function Update(self, event, params)
	local element = self.Auras
	local id = self.id

	local isFullUpdate = event ~= 'EVENT_OBJECT_BUFF_ADDED'
		and event ~= 'EVENT_OBJECT_BUFF_REMOVED'
		and event ~= 'EVENT_OBJECT_BUFF_CHANGED'
	if(element.needFullUpdate) then
		isFullUpdate = true
		element.needFullUpdate = nil
	end

	--[[ Callback: Auras:PreUpdate(id, isFullUpdate) ]]
	if(element.PreUpdate) then element:PreUpdate(id, isFullUpdate) end

	element.all = element.all or {}
	local all = element.all
	local changed = false

	if(id == nil) then
		if(next(all)) then twipe(all); changed = true end
	elseif(isFullUpdate) then
		twipe(all)
		local ids = fetchIds(id)
		if(ids and ids[1] ~= nil) then
			local infos = readInfos(ids)
			for _, buffId in ipairs(ids) do
				all[buffId] = infos[buffId]
			end
		end
		changed = true
	else
		local ids = fetchIds(id)
		local present = element.__present or {}
		element.__present = present
		twipe(present)

		if(ids) then
			for _, buffId in ipairs(ids) do
				present[buffId] = true
				if(all[buffId] == nil) then -- added
					all[buffId] = readInfo(buffId)
					changed = true
				end
			end
		end
		for buffId in next, all do -- removed
			if(not present[buffId]) then
				all[buffId] = nil
				changed = true
			end
		end

		if(event == 'EVENT_OBJECT_BUFF_CHANGED') then
			local changedBuffId = params and params.buffId
			if(changedBuffId ~= nil) then
				local held = all[changedBuffId]
				if(held ~= nil) then
					all[changedBuffId] = readDynamic(held)
					changed = true
				end
			else
				-- engine didn't say which buff: batch-refresh what we hold
				local heldIds, n = {}, 0
				for buffId in next, all do
					n = n + 1; heldIds[n] = buffId
				end
				if(n > 0) then
					local infos = readInfos(heldIds)
					for i = 1, n do
						all[heldIds[i]] = infos[heldIds[i]]
					end
				end
				changed = true
			end
		end
	end

	if(not changed) then return end

	-- rebuild the sorted visible list (wipe + repopulate: upstream learned
	-- that repeated table.remove is far slower)
	local sorted = element.__sorted or {}
	element.__sorted = sorted
	twipe(sorted)

	for _, info in next, all do
		if(info ~= nil) then
			--[[ Override: Auras:FilterAura(id, info) -> boolean ]]
			if(not element.FilterAura or element:FilterAura(id, info)) then
				tinsert(sorted, info)
			end
		end
	end

	--[[ Override: Auras.SortAuras(a, b) ]]
	tsort(sorted, element.SortAuras or defaultSort)

	local num = element.num or 8
	local visible = #sorted
	if(visible > num) then visible = num end

	element.__buttons = element.__buttons or {}
	local buttons = element.__buttons

	for i = 1, visible do
		local button = buttons[i]
		if(not button) then
			--[[ Override: Auras:CreateButton(index) -> button (REQUIRED) ]]
			button = element:CreateButton(i)
			buttons[i] = button
		end
		button.buffId = sorted[i].id
		--[[ Override: Auras:UpdateButton(button, info, position) (REQUIRED) ]]
		element:UpdateButton(button, sorted[i], i)
	end
	for i = visible + 1, #buttons do
		local button = buttons[i]
		if(button.buffId ~= nil) then
			button.buffId = nil
			hideButton(element, button)
		end
	end

	element.visibleAuras = visible

	--[[ Callback: Auras:PostUpdate(id, visible, isFullUpdate) ]]
	if(element.PostUpdate) then element:PostUpdate(id, visible, isFullUpdate) end
end

local function Path(self, ...)
	--[[ Override: Auras.Override(self, event, params) ]]
	return (self.Auras.Override or Update)(self, ...)
end

local function ForceUpdate(element)
	element.needFullUpdate = true
	return Path(element.__owner, 'ForceUpdate')
end

local function Enable(self)
	local element = self.Auras
	if(element) then
		if(type(element.CreateButton) ~= 'function' or type(element.UpdateButton) ~= 'function') then
			return -- widget hooks are mandatory on Allods (no default widget creation)
		end
		element.__owner = self
		element.ForceUpdate = ForceUpdate

		self:RegisterEvent('EVENT_OBJECT_BUFF_ADDED', Path)
		self:RegisterEvent('EVENT_OBJECT_BUFF_REMOVED', Path)
		if(not element.skipChangedEvents) then
			self:RegisterEvent('EVENT_OBJECT_BUFF_CHANGED', Path)
		end

		return true
	end
end

local function Disable(self)
	local element = self.Auras
	if(element) then
		self:UnregisterEvent('EVENT_OBJECT_BUFF_ADDED', Path)
		self:UnregisterEvent('EVENT_OBJECT_BUFF_REMOVED', Path)
		if(not element.skipChangedEvents) then
			self:UnregisterEvent('EVENT_OBJECT_BUFF_CHANGED', Path)
		end
	end
end

oUF:AddElement('Auras', Path, Enable, Disable)
