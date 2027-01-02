-- SPDX-License-Identifier: GPL-3.0-or-later
-- ModernUI :: tests/perf/test_hot_paths.lua
--
-- WHAT THIS MEASURES: the engine-facing cost of ModernUI per scenario — how many
-- engine API calls it makes, how many widget methods it calls, how many events
-- the engine has to deliver into its Lua, and the most of that work landing in
-- ONE frame (the client cuts a frame handler at 5 ms; 100 overruns and it is
-- gone). Deliberately not wall clock: LuaJIT on a dev box says nothing about the
-- client, but "how often do we cross into the engine" transfers directly.
--
-- Unlike tests/harness.lua this loads the WHOLE addon in AddonDesc order over an
-- auto-stubbed engine: only functions in the Allods Lua API snapshot exist
-- (so code that probes for an API takes the client's branch), every widget is
-- an auto-widget with real Show / placement / child semantics, and the real
-- Init() binds everything. A small world model answers the getters the frames
-- actually read.
--
-- The budgets are ASSERTED so a regression fails CI. Each carries the phase
-- that set it; lowering one is how an optimisation proves itself.
-- Run: tests/perf/run.sh (part of scripts/test.sh)

local ROOT = "src/ModernUI/"

--------------------------------------------------------------------------------
-- counters
--------------------------------------------------------------------------------
local counting = false
local EC, WC = {}, {}        -- engine calls by "lib.Fn", widget calls by method
local byMod = {}             -- module file -> calls (engine + widget)
local recoveries = 0
local auraReads, auraBatches = 0, 0
local frameCalls, frameMax = 0, 0      -- inside one frame-handler invocation
local windowCalls, windowMax = 0, 0    -- one frame handler + the events before it
local winMods, winMaxMods = {}, {}     -- modules in the current window; in the heaviest one
local inFrame = false
local ev = { fired = 0, delivered = 0 }

-- Scheduling is not probing: DelayedCall books one future call. Logging is free
-- in the client's eyes. Neither is summed into "engine calls".
local NOT_COUNTED = {
	["common.DelayedCall"] = true, ["common.CancelDelayedCall"] = true,
	["common.LogInfo"] = true, ["common.LogWarning"] = true, ["common.LogError"] = true,
}

-- Keep identically named files in different modules distinct. LuaJIT uses
-- @path for chunks loaded from disk. Cache normalized paths for hot counters.
local moduleNames = {}
local function modulePath(src)
	local name = moduleNames[src]
	if not name then
		local path = src:gsub("\\", "/")
		name = path:match("Scripts/(.+)%.lua$") or path
		moduleNames[src] = name
	end
	return name
end

local function tally(tbl, key)
	if not counting then return end
	tbl[key] = (tbl[key] or 0) + 1
	-- 1 tally, 2 the stub wrapper, 3 the addon code that called it
	local info = debug.getinfo(3, "S")
	local m = modulePath(info and info.source or "?")
	if key == "object.GetBuffs" and m == "Modules/AuraBars/AuraBars" then
		auraReads = auraReads + 1
	elseif key == "object.GetBuffsInfo" and m == "Shared/Auras"
		and modulePath(debug.getinfo(4, "S").source) == "Modules/AuraBars/AuraBars" then
		auraBatches = auraBatches + 1
	end
	byMod[m] = (byMod[m] or 0) + 1
	windowCalls = windowCalls + 1
	winMods[m] = (winMods[m] or 0) + 1
	if inFrame then frameCalls = frameCalls + 1 end
end

--------------------------------------------------------------------------------
-- documented API names from the Allods Lua API snapshot
--------------------------------------------------------------------------------
local DOC = {}
do
	local f = assert(io.open("tests/perf/api-functions.txt", "r"))
	for line in f:lines() do
		local lib, fn = line:match("^([a-z][A-Za-z0-9]*)%.([A-Z][A-Za-z0-9]*)$")
		if lib then DOC[lib] = DOC[lib] or {}; DOC[lib][fn] = true end
	end
	f:close()
end

-- A library table: documented functions exist (counted, answered by `impl` or
-- nil), anything else is nil exactly as in the client.
local function engineLib(name, impl)
	local doc = DOC[name] or {}
	return setmetatable({}, { __index = function(t, k)
		local f = impl[k]
		if not f and not doc[k] then return nil end
		local key = name .. "." .. k
		local w
		if NOT_COUNTED[key] then
			w = function(...) if f then return f(...) end end
		else
			w = function(...)
				tally(EC, key)
				if f then return f(...) end
				return nil
			end
		end
		rawset(t, k, w)
		return w
	end })
end

--------------------------------------------------------------------------------
-- auto-widgets
--------------------------------------------------------------------------------
local widgetSeq = 0
local WM = {}            -- method semantics; everything else is a counted no-op
local widgetMeta
local projected = {}    -- object id -> widget attached in the scene
local rejectWidget3D, retainWidget3D

local function newWidget(name, parent)
	widgetSeq = widgetSeq + 1
	return setmetatable({
		_name = name or ("w" .. widgetSeq), _parent = parent, _kids = {},
		_shown = true, _valid = true,
		_pl = { posX = 0, posY = 0, highPosX = 0, highPosY = 0, sizeX = 100, sizeY = 20,
			alignX = 0, alignY = 0 },
	}, widgetMeta)
end

local function copyPl(p)
	local c = {}
	for k, v in pairs(p) do c[k] = v end
	return c
end

function WM.IsEqual(w, other) return w == other end
function WM.SetOnShowNotification(w, on)
	w._notifications = (w._notifications or 0) + (on and 1 or -1)
	assert(w._notifications == 0 or w._notifications == 1, "unbalanced visibility subscription")
end
function WM.Show(w, v) w._shown = v and true or false end
function WM.IsVisible(w) return w._shown end
function WM.IsVisibleEx(w) return w._shown and (not w._parent or WM.IsVisibleEx(w._parent)) end
function WM.IsEnabledEx(w) return not w._disabled and (not w._parent or WM.IsEnabledEx(w._parent)) end
function WM.IsValid(w) return w._valid end
function WM.GetName(w) return w._name end
function WM.SetFormat(w, fmt) w._format = fmt.ws end
function WM.DNDRegisterGeneric(w)
	assert(not w._dnd, "duplicate drag registration")
	w._dnd = tonumber(w._name:match("^RaidSlot(%d+)$")) or 1
	return w._dnd
end
function WM.DNDUnregister(w) w._dnd = nil end
function WM.SetClassVal(w, _, color) w._css = color end
function WM.SetName(w, n) w._name = n end
function WM.GetParent(w) return w._parent end
function WM.GetPlacementPlain(w) return copyPl(w._pl) end
-- Partial placements leave all other axes intact (Allods 18.0).
function WM.SetPlacementPlain(w, p)
	for k, v in pairs(p) do w._pl[k] = v end
end
function WM.GetRealRect(w)
	return { x1 = w._pl.posX, y1 = w._pl.posY, x2 = w._pl.posX + w._pl.sizeX,
		y2 = w._pl.posY + w._pl.sizeY }
end
local function child(w, name)
	local c = w._kids[name]
	if not c then c = newWidget(name, w); w._kids[name] = c end
	return c
end
function WM.GetChildChecked(w, name) return child(w, name) end
function WM.GetChildUnchecked(w, name) return child(w, name) end
function WM.GetNamedChildren(w)
	local t = {}
	for _, c in pairs(w._kids) do t[#t + 1] = c end
	return t
end
function WM.GetFactoryCache(w) return child(w, "FactoryCache") end
function WM.AddChild(w, c) c._parent = w end
function WM.GetWidgetDesc(w) return { _desc = true, _from = w._name } end
function WM.CreateChildByDesc(w, desc)
	widgetSeq = widgetSeq + 1
	local c = newWidget((desc and desc._from or "clone") .. "#" .. widgetSeq, w)
	return c
end
function WM.DestroyWidget(w)
	if w._worldObject then projected[w._worldObject] = nil end
	w._valid = false
end
function WM.AddWidget3D(scene, w)
	assert(not w._worldScene and not w._shown, "register a hidden widget outside the scene")
	if w ~= rejectWidget3D then w._worldScene = scene end
end
function WM.IsAddedAsWidget3D(scene, w) return w._worldScene == scene end
function WM.RemoveWidget3D(scene, w)
	assert(w._worldScene == scene and not w._shown, "hide before removing from the owning scene")
	if w == retainWidget3D then return end
	if w._worldObject then projected[w._worldObject] = nil end
	w._worldScene, w._worldObject = nil, nil
end
function WM.GetVal() return nil end
function WM.IsEnabled() return true end
function WM.DNDGetState() return 0 end
function WM.GetFormat() return nil end
function WM.GetTransparency() return 1 end
function WM.GetFade(w) return w._fade or 1 end
function WM.SetFade(w, value) w._fade = value end
function WM.GetTransparentInput(w) return w._transparent or false end
function WM.SetTransparentInput(w, value) w._transparent = value end
function WM.GetBackgroundColor() return { r = 1, g = 1, b = 1, a = 1 } end
function WM.GetForegroundColor() return { r = 1, g = 1, b = 1, a = 1 } end

widgetMeta = { __index = function(w, k)
	if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
	local f = WM[k]
	return function(self, ...)
		tally(WC, k)
		if f then return f(self, ...) end
		return nil
	end
end }

--------------------------------------------------------------------------------
-- the world
--------------------------------------------------------------------------------
local clockMs = 100000
local AVATAR = 1000
local world = {
	target = nil, units = {},
	objs = {}, buffs = {},
	group = nil, raid = nil,
}
local nextBuffId = 1

local function addObj(id, o)
	o.id = id
	o.hp, o.hpMax = o.hp or 10000, o.hpMax or 10000
	o.level = o.level or 60
	o.class = o.class or "WARRIOR"
	o.buffs = o.buffs or {}
	o.dist = o.dist or 10
	world.objs[id] = o
	return o
end

local function addBuff(id, spec)
	local o = world.objs[id]
	local bid = nextBuffId; nextBuffId = nextBuffId + 1
	world.buffs[bid] = {
		id = bid, buffId = { res = spec.res or bid }, name = { ws = spec.name or ("buff" .. bid) },
		texture = { tex = spec.res or bid }, isPositive = spec.positive ~= false,
		remainingMs = spec.remainingMs or 30000, durationMs = spec.durationMs or 30000,
		stackCount = spec.stacks or 1, isNeedVisualize = true,
		casterId = spec.caster, keep = spec.keep,
		expiresAt = spec.expiresAt, producer = spec.producer,
	}
	o.buffs[#o.buffs + 1] = bid
	return bid
end

local function removeBuff(id, bid)
	local o = world.objs[id]
	for i = 1, #o.buffs do
		if o.buffs[i] == bid then table.remove(o.buffs, i); break end
	end
	world.buffs[bid] = nil
end

local function obj(id) return id and world.objs[id] end

local function buffInfo(bid)
	local b = world.buffs[bid]
	if not b then return nil end
	local info = {}
	for k, v in pairs(b) do info[k] = v end
	if b.expiresAt then info.remainingMs = math.max(0, b.expiresAt - clockMs) end
	return info
end

--------------------------------------------------------------------------------
-- engine
--------------------------------------------------------------------------------
local regs = {}           -- { e, h, f }
local frameHandler = nil
local dcSeq, dcQueue = 0, {}
local peOn = {}           -- "EVENT|id" -> count (interface-wide personal-event enables)
local store = {}

local PERSONAL = {
	EVENT_OBJECT_HEALTH_CHANGED = "id",
	EVENT_OBJECT_BUFF_ADDED = "objectId", EVENT_OBJECT_BUFF_REMOVED = "objectId",
	EVENT_OBJECT_BUFF_CHANGED = "objectId",
}

-- Delivery as the client does it: a personal event reaches Lua only for an
-- object someone enabled it for; a filtered registration only sees params that
-- carry every filter field.
function FIRE(event, params)
	ev.fired = ev.fired + 1
	params = params or {}
	local pk = PERSONAL[event]
	if pk and not peOn[event .. "|" .. tostring(params[pk])] then return end
	local list = {}
	for i = 1, #regs do if regs[i].e == event then list[#list + 1] = regs[i] end end
	for _, r in ipairs(list) do
		local okf = true
		if r.f then for k, v in pairs(r.f) do if params[k] ~= v then okf = false; break end end end
		if okf then
			ev.delivered = ev.delivered + 1
			r.h(params)
		end
	end
end

local reactions = {}
local platesForm = newWidget("Plates")
local stockStates = {Raid = false, Minimap = true, ContextOvertip = true, Castbar = true, Plates = true}
local function switchStock(name, enabled)
	assert(stockStates[name] ~= enabled and stockStates[name] ~= nil, "redundant stock switch " .. name)
	assert(name ~= "Raid", "Raid was disabled by another addon")
	stockStates[name] = enabled
end
common = engineLib("common", {
	RegisterReactionHandler = function(h, e)
		assert(not reactions[e], "duplicate reaction " .. e)
		reactions[e] = h
	end,
	UnRegisterReactionHandler = function(h, e)
		assert(reactions[e] == h, "wrong reaction owner " .. e)
		reactions[e] = nil
	end,
	GetAbsTimeMs = function() return clockMs end,
	GetLocalization = function() return "rus" end,
	GetAddonName = function() return "ModernUI" end,
	GetStateManagedAddons = function()
		local addons = {}
		for name, loaded in pairs(stockStates) do
			addons[#addons+1] = {name=name, state=loaded and ADDON_STATE_LOADED or ADDON_STATE_NOT_LOADED}
		end
		return addons
	end,
	StateLoadManagedAddon = function(name) switchStock(name, true) end,
	StateUnloadManagedAddon = function(name) switchStock(name, false) end,
	GetAddonSysName = function() return "ModernUI" end,
	GetAddonMainForm = function(name) return name == "Plates" and platesForm or newWidget(name) end,
	RegisterEventHandler = function(h, e, f) regs[#regs + 1] = { e = e, h = h, f = f } end,
	UnRegisterEventHandler = function(h, e)
		for i = #regs, 1, -1 do if regs[i].h == h and regs[i].e == e then table.remove(regs, i); return end end
	end,
	RegisterFrameHandler = function(h) assert(not frameHandler); frameHandler = h end,
	UnRegisterFrameHandler = function() frameHandler = nil end,
	EnablePersonalEvent = function(e, id) local k = e .. "|" .. tostring(id); peOn[k] = (peOn[k] or 0) + 1 end,
	DisablePersonalEvent = function(e, id)
		local k = e .. "|" .. tostring(id)
		peOn[k] = (peOn[k] or 0) - 1
		if peOn[k] <= 0 then peOn[k] = nil end
	end,
	DelayedCall = function(ms, fn, ...)
		-- Identify CallbackHandler's recovery by the scheduled function.
		-- Timers and dialog navigation can also schedule 1 ms calls.
		if counting and debug.getinfo(fn, "S").source:match("/CallbackHandler%-1%.0%.lua$") then
			recoveries = recoveries + 1
		end
		dcSeq = dcSeq + 1
		dcQueue[dcSeq] = { at = clockMs + (tonumber(ms) or 0), fn = fn, args = { ... }, n = select("#", ...) }
		return dcSeq
	end,
	CancelDelayedCall = function(ref)
		if ref and dcQueue[ref] then dcQueue[ref] = nil; return true end
		return false
	end,
	GetFPSData = function() return { avg = 60, min = 55, max = 62, instant = 60 } end,
	IsWString = function(v) return type(v) == "table" and v.ws ~= nil end,
	GetApiType = function(v) return type(v) end,
})

userMods = engineLib("userMods", {
	ToWString = function(s) return { ws = s } end,
	FromWString = function(w) if type(w) == "table" then return w.ws end return w end,
	GetGlobalConfigSection = function(n) return store[n] end,
	SetGlobalConfigSection = function(n, t) store[n] = t end,
	GetAvatarConfigSection = function(n) return store["avatar:" .. n] end,
	SetAvatarConfigSection = function(n, t) store["avatar:" .. n] = t end,
})

function apitype(v) return type(v) == "table" and v.ws ~= nil and "WString" or type(v) end

local function hpOf(id)
	local o = obj(id)
	if not o then return nil end
	return { value = o.hp, limit = o.hpMax, valuePercents = math.floor(o.hp * 100 / o.hpMax),
		additionalValue = 0 }
end

avatar = engineLib("avatar", {
	GetId = function() return AVATAR end,
	IsExist = function() return true end,
	GetTarget = function() return world.target end,
	GetUnitList = function()
		local t = {}
		for i = 1, #world.units do t[i] = world.units[i] end
		return t
	end,
	GetPos = function() return { posX = 0, posY = 0, posZ = 0 } end,
	GetDir = function() return 0 end,
	GetExperience = function() return { current = 10, total = 100 } end,
	GetReputationsList = function() return {} end,
	-- the bag of S10: a base bag and three pockets of 84, as seen in game
	InventoryGetBaseBagSlotCount = function() return 84 end,
	InventoryGetPocketsCount = function() return 3 end,
	InventoryGetPocketInfo = function(i) return { firstIndex = 84 * (i + 1), size = 84, name = { ws = "Pocket" .. i } } end,
	GetMoney = function() return 1230045 end,
})

object = engineLib("object", {
	IsExist = function(id) return obj(id) ~= nil end,
	AttachWidget3D = function(id, scene, w)
		assert(obj(id) and w._worldScene == scene and not w._worldObject and not w._shown,
			"attach a hidden, newly registered widget to a live object")
		w._worldObject, projected[id] = id, w
	end,
	DetachWidget3D = function(id, w)
		assert(obj(id) and w._worldObject == id and not w._shown,
			"hide the plate before detaching from its live object")
		w._worldObject, projected[id] = nil, nil
	end,
	GetName = function(id) local o = obj(id); return o and { ws = o.name or ("u" .. id) } end,
	IsDead = function(id) local o = obj(id); return o and o.dead or false end,
	GetHealthInfo = hpOf,
	IsPlayer = function(id) local o = obj(id); return o and o.player or false end,
	IsUnit = function(id) return obj(id) ~= nil end,
	IsPet = function() return false end,
	IsEnemy = function(id) local o = obj(id); return o and o.enemy or false end,
	IsFriend = function(id) local o = obj(id); return o and not o.enemy or false end,
	IsInCombat = function(id) local o = obj(id); return o and o.combat or false end,
	GetDistance = function(id) local o = obj(id); return o and o.dist or nil end,
	GetPos = function() return { posX = 0, posY = 0, posZ = 0 } end,
	HasBuffManager = function(id) return obj(id) ~= nil and not obj(id).noBuffManager end,
	GetBuffs = function(id)
		local o = obj(id)
		assert(o and not o.noBuffManager, "GetBuffs requires a live object with a buff manager")
		local t = {}
		for i = 1, #o.buffs do t[i] = o.buffs[i] end
		return t
	end,
	GetBuffInfo = buffInfo,
	GetBuffsInfo = function(data)
		local ids = data
		if type(data) ~= "table" then local o = obj(data); ids = o and o.buffs or {} end
		local out = {}
		for i = 1, #ids do out[ids[i]] = buffInfo(ids[i]) end
		return out
	end,
	IsValidBuff = function(bid) return world.buffs[bid] ~= nil end,
	GetBuffProducer = function(bid)
		local b = world.buffs[bid]
		if b and b.producer then return { casterId = b.producer } end
	end,
	CanSelectTarget = function(id) return obj(id) ~= nil end,
})

unit = engineLib("unit", {
	GetPlayerShardName = function() return { ws = "Realm" } end,
	GetClass = function(id)
		local o = obj(id)
		if o and not o.classUnavailable then return { className = o.class, manaType = 1 } end
	end,
	GetLevel = function(id) local o = obj(id); return o and o.level end,
	GetActivePet = function() return nil end,
	GetTarget = function(id) local o = obj(id); return o and o.target end,
	GetManaInfo = function() return { value = 50, limit = 100 } end,
	IsPlayer = function(id) local o = obj(id); return o and o.player or false end,
	GetPvPFlagInfo = function() return nil end,
	GetRelation = function() return nil end,
	CanSelectTarget = function(id) return obj(id) ~= nil end,
})

group = engineLib("group", {
	IsExist = function() return world.group ~= nil end,
	GetMembers = function() return world.group end,
})
raid = engineLib("raid", {
	IsExist = function() return world.raid ~= nil end,
	GetMembers = function() return world.raid end,
})

for _, name in ipairs({ "mission", "cartographer", "soulProgressLib", "options", "loot",
		"matchMaking", "spellLib", "social", "mount", "interaction", "family",
		"protectedCommon", "guild", "rules" }) do
	_G[name] = engineLib(name, {})
end

-- The inventory of S10: 294 items in 336 slots (the fill seen in game), one in
-- seven with a spell, every getter the bag window asks answered.
local bagItems = {}
for slot = 0, 335 do
	if slot % 8 ~= 7 then bagItems[slot] = { slot = slot, spell = slot % 7 == 0 and { id = slot } or nil } end
end
itemLib = engineLib("itemLib", {
	GetSlotFullInfo = function(id)
		local quality
		if id.slot % 2 == 0 then quality = { quality = id.slot % 6, isNeedVisualize = true } end
		return { id = id, texture = "tex" .. id.slot, quality = quality,
			stackCount = id.slot % 4 == 0 and 20 or nil }
	end,
	GetItemInfo = function(id)
		return { icon = "tex" .. id.slot, name = { ws = "item" .. id.slot }, level = id.slot % 60 + 1,
			isDressable = id.slot % 5 == 0, isUsable = id.slot % 3 == 0 }
	end,
	GetQuality = function(id) return { quality = id.slot % 6, isNeedVisualize = id.slot % 2 == 0 } end,
	GetStackInfo = function(id) return { count = id.slot % 4 == 0 and 20 or 1, limit = 99 } end,
	GetSpell = function(id) return id.spell end,
	GetCountInfo = function() return nil end,
	GetTemporaryInfo = function() return nil end,
	IsCursed = function() return false end,
	GetStateCooldownMs = function() end,
})
containerLib = engineLib("containerLib", {
	GetItems = function(cont)
		local out = {}
		if cont == ITEM_CONT_INVENTORY then
			for k, v in pairs(bagItems) do out[k] = v end
		end
		return out
	end,
	GetItem = function(cont, slot) return cont == ITEM_CONT_INVENTORY and bagItems[slot] or nil end,
	GetSize = function(cont) return cont == ITEM_CONT_INVENTORY and 336 or 0 end,
	IsOpen = function() return true end,
	IsItemSlotEnabled = function() return true end,
})

-- Engine enum constants. The lint gate's typed stubs name all of them (value
-- 0, types only); give each a distinct number so comparisons behave.
do
	local f = assert(io.open("tools/allods-lua/luals/allods_api.lua", "r"))
	local n = 0
	for line in f:lines() do
		local name = line:match("^([A-Z][A-Za-z0-9_]*) = ")
		if name and rawget(_G, name) == nil then n = n + 1; rawset(_G, name, n) end
	end
	f:close()
end

function Global(name, value) rawset(_G, name, value) end

mainForm = newWidget("MainForm")
stateMainForm = newWidget("StateMainForm")

--------------------------------------------------------------------------------
-- load the addon in AddonDesc order; Init.lua calls Init() at its end
--------------------------------------------------------------------------------
local order = {}
do
	local f = assert(io.open(ROOT .. "AddonDesc.(UIAddon).xdb", "r"))
	local xdb = f:read("*a")
	f:close()
	for href in xdb:gmatch('<Item href="(Scripts/[^"]+%.lua)"') do order[#order + 1] = href end
end
assert(modulePath("@src\\ModernUI\\Scripts\\Modules\\Group\\Auras.lua") == "Modules/Group/Auras")
for _, href in ipairs(order) do
	assert(modulePath("@" .. ROOT .. href) == href:sub(9, -5), "ambiguous profiler label: " .. href)
	-- a configured player, not a first run: the install wizard would build
	-- its own pages and blur every count
	if href == "Scripts/Init.lua" then E.Config.InstallWizardFirstRun = function() end end
	assert(loadfile(ROOT .. href))()
end
assert(frameHandler, "Init() did not reach startFrameTicker")
-- the minimap defaults to stock; the budgets measure ours
E.Config.profile.useStockMinimap = false
E.Stock.ApplyStockAddons()

--------------------------------------------------------------------------------
-- driving the client: events land before the frame that covers them
--------------------------------------------------------------------------------
local secondAcc = 0

local function runDue()
	while true do
		local ref, at = nil, nil
		for r, d in pairs(dcQueue) do
			if d.at <= clockMs and (at == nil or d.at < at or (d.at == at and r < ref)) then ref, at = r, d.at end
		end
		if not ref then return end
		local d = dcQueue[ref]
		dcQueue[ref] = nil
		d.fn(unpack(d.args, 1, d.n))
	end
end

-- One client frame of `ms`: the frame handler, then the delayed calls that came
-- due (their context is undocumented; they count to the window, not the frame
-- handler), then the second timer on each second boundary.
local function frame(ms)
	clockMs = clockMs + ms
	if frameHandler then
		inFrame, frameCalls = true, 0
		frameHandler(ms, clockMs)
		inFrame = false
		if frameCalls > frameMax then frameMax = frameCalls end
	end
	runDue()
	secondAcc = secondAcc + ms
	while secondAcc >= 1000 do
		secondAcc = secondAcc - 1000
		FIRE("EVENT_SECOND_TIMER", {})
	end
	if windowCalls > windowMax then windowMax, winMaxMods = windowCalls, winMods end
	winMods = {}
	windowCalls = 0
end

-- `durMs` of client time in frames of `frameMs`. Each generator fires `rate`
-- events per second of CLIENT time, whatever the frame rate — at low FPS more
-- of them land before each frame, exactly as in the client.
-- Generators start at spread phases (golden-ratio steps, deterministic), or 23
-- raid members would all change HP in the very same frame.
local genSeq = 0
local function run(durMs, frameMs, gens)
	local t = 0
	while t < durMs do
		local step = math.min(frameMs, durMs - t)
		for _, g in ipairs(gens or {}) do
			if g.acc == nil then genSeq = genSeq + 1; g.acc = (genSeq * 0.6180339887) % 1 end
			g.acc = g.acc + step * g.rate / 1000
			while g.acc >= 1 do g.acc = g.acc - 1; g.fire() end
		end
		frame(step)
		t = t + step
	end
end

--------------------------------------------------------------------------------
-- world builders and event generators
--------------------------------------------------------------------------------
local function setTarget(id)
	world.target = id
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
end

-- HP moves by at least one percent so every health event is a real change
-- (for other objects the engine only sends one when the percent changes).
local function hpGen(id, rate)
	local down = true
	return { rate = rate, fire = function()
		local o = world.objs[id]
		local step = math.floor(o.hpMax / 100) + 1
		if down then o.hp = o.hp - step else o.hp = o.hp + step end
		if o.hp < o.hpMax * 0.3 then down = false elseif o.hp >= o.hpMax then o.hp = o.hpMax; down = true end
		FIRE("EVENT_OBJECT_HEALTH_CHANGED", { id = id })
	end }
end

local function manaGen(id, rate)
	return { rate = rate, fire = function() FIRE("EVENT_OBJECT_MANA_CHANGED", { id = id }) end }
end

-- remaining time ticks down, stacks change: BUFF_CHANGED on one buff
local function buffChangeGen(id, rate)
	local i = 0
	return { rate = rate, fire = function()
		local o = world.objs[id]
		if #o.buffs == 0 then return end
		i = i % #o.buffs + 1
		local b = world.buffs[o.buffs[i]]
		b.stackCount = b.stackCount % 5 + 1
		FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = id, buffId = b.id, isNeedVisualize = true })
	end }
end

-- a buff falls off and another lands: REMOVED + ADDED (the oldest one that is
-- not kept — an aspect stays)
local function buffSwapGen(id, rate, spec)
	return { rate = rate, fire = function()
		local o = world.objs[id]
		local old
		for i = 1, #o.buffs do
			if not world.buffs[o.buffs[i]].keep then old = o.buffs[i]; break end
		end
		if old then
			removeBuff(id, old)
			FIRE("EVENT_OBJECT_BUFF_REMOVED", { objectId = id, buffId = old, isNeedVisualize = true })
		end
		local bid = addBuff(id, spec or {})
		FIRE("EVENT_OBJECT_BUFF_ADDED", { objectId = id, buffId = bid, isNeedVisualize = true })
	end }
end

local function withBuffs(id, n, spec)
	for _ = 1, n do addBuff(id, spec or {}) end
end

-- Every Allods character carries exactly one aspect buff (GroupSlot.lua),
-- and the group slots key their fast path on it.
local ASPECT = { name = "Aspect of Healing", positive = true, remainingMs = 0, keep = true }

addObj(AVATAR, { name = "Me", player = true, class = "MAGE" })
addBuff(AVATAR, ASPECT)
withBuffs(AVATAR, 19, { positive = true })

local MOB = 2001
addObj(MOB, { name = "Mob", enemy = true, class = "WARRIOR", target = AVATAR, combat = true })
withBuffs(MOB, 5, { positive = false })
withBuffs(MOB, 3, { positive = false, caster = AVATAR })

-- 24 raid members in four groups of six; the avatar is raid1
local RAID = {}
local function buildRaid()
	local groups = {}
	for g = 1, 4 do
		groups[g] = {}
		for m = 1, 6 do
			local n = (g - 1) * 6 + m
			local id = (n == 1) and AVATAR or (3000 + n)
			if n > 1 then
				addObj(id, { name = "R" .. n, player = true, class = "PRIEST", dist = 20 })
				addBuff(id, ASPECT)
				withBuffs(id, 7, { positive = true })
			end
			RAID[n] = id
			groups[g][m] = { id = id, name = { ws = "R" .. n }, state = RAID_MEMBER_STATE_NEAR,
				className = "PRIEST", level = 60, uniqueId = 7000000 + n }   -- an int64 since client 18.0
		end
	end
	return groups
end

--------------------------------------------------------------------------------
-- scenarios
--------------------------------------------------------------------------------
local results = {}

local function resetCounters()
	recoveries = 0
	EC, WC, byMod = {}, {}, {}
	auraReads, auraBatches = 0, 0
	frameMax, windowMax, windowCalls = 0, 0, 0
	winMods, winMaxMods = {}, {}
	ev.fired, ev.delivered = 0, 0
end

local function sum(t) local n = 0; for _, v in pairs(t) do n = n + v end; return n end

local function scenario(name, body)
	resetCounters()
	collectgarbage("collect")
	collectgarbage("stop")
	local kb0 = collectgarbage("count")
	counting = true
	body()
	counting = false
	local kb = collectgarbage("count") - kb0
	collectgarbage("restart")
	local r = {
		name = name, recoveries = recoveries, engine = sum(EC), widget = sum(WC), delivered = ev.delivered,
		frameMax = frameMax, windowMax = windowMax, winMaxMods = winMaxMods, kb = math.floor(kb + 0.5),
		byMod = byMod, EC = EC, WC = WC,
		auraReads = auraReads, auraBatches = auraBatches,
	}
	results[#results + 1] = r
	return r
end

-- login: the avatar stage runs on the first second timer and the post-login sweeps
FIRE("EVENT_AVATAR_CREATED", {})
run(5000, 16)

if arg[1] == "--combat" then
	assert(loadfile("tests/perf/combat.lua"))(world, addObj, FIRE, frame, scenario, AVATAR, setTarget)
	return
end

if arg[1] == "--unit-auras" then
	assert(loadfile("tests/integration/unit_auras.lua"))(world, setTarget, FIRE, frame, removeBuff, MOB)
	return
end

if arg[1] == "--roster" then
	assert(loadfile("tests/integration/lazy_roster.lua"))(world, addObj, addBuff, frame)
	assert(loadfile("tests/integration/group_aura_filter.lua"))(world, addObj, addBuff, frame)
	return
end

scenario("S1 idle 10 s, nothing around", function()
	run(10000, 16)
end)

scenario("S2 solo 30 s, mob target, ToT = me", function()
	setTarget(MOB)
	run(500, 16) -- the oUF ToT poller binds the mob's target
	run(30000, 16, {
		hpGen(AVATAR, 5), hpGen(MOB, 5), manaGen(AVATAR, 5),
		buffChangeGen(AVATAR, 3), buffChangeGen(MOB, 2), buffSwapGen(MOB, 0.5, { positive = false, caster = AVATAR }),
	})
	setTarget(nil)
	run(500, 16)
end)

assert(not next(E.Group.wtPartySlot) and not next(E.Group.wtRaidSlot), "solo bind creates no member frames")
assert(not next(E.Group.wtPartyBuffs) and not next(E.Group.wtRaidBuffs), "solo bind creates no member effects")

local groups = buildRaid()
world.raid = groups
resetCounters()
counting = true
FIRE("EVENT_RAID_APPEARED", {})
FIRE("EVENT_RAID_CHANGED", {})
run(2000, 16)
counting = false
assert(E.Group.wtRaidSlot[24]._shown and not next(E.Group.wtPartySlot))
local icons = 0
for n=1,24 do
	local strip = E.Group.wtRaidBuffs[n]
	assert(#strip.allocated == strip.firstUsed and strip.firstUsed <= 10)
	icons = icons + #strip.allocated
end
print(("first raid, 24 members and %d icons: %d engine, %d widget, peak window %d calls")
	:format(icons, sum(EC), sum(WC), windowMax))

local function raidLoad()
	local gens = { hpGen(AVATAR, 3), manaGen(AVATAR, 5), buffChangeGen(AVATAR, 2),
		hpGen(MOB, 5), buffChangeGen(MOB, 2) }
	for n = 2, 24 do
		gens[#gens + 1] = hpGen(RAID[n], 3)
		gens[#gens + 1] = manaGen(RAID[n], 3)
		gens[#gens + 1] = buffChangeGen(RAID[n], 2)
		gens[#gens + 1] = buffSwapGen(RAID[n], 0.5, { positive = true })
	end
	return gens
end

scenario("S3 raid 24, 60 s combat, boss target", function()
	setTarget(MOB)
	run(60000, 16, raidLoad())
end)

-- One unit behind two roles: every event for raid5 reaches the target frame
-- and the raid slot.
scenario("S3h healer, target = raid member, 20 s", function()
	setTarget(RAID[5])
	run(20000, 16, raidLoad())
	setTarget(MOB)
	run(500, 16)
end)

scenario("S5 tab-target, 10 changes", function()
	for i = 1, 10 do
		setTarget((i % 2 == 0) and MOB or RAID[2 + i])
		run(1000, 16)
	end
	setTarget(MOB)
end)

scenario("S6 roster storm, 5 s", function()
	run(5000, 16, { { rate = 20, fire = function()
		FIRE("EVENT_RAID_MEMBER_CHANGED", { id = RAID[5] })
	end } })
end)

scenario("S7 alt-tab under raid load", function()
	local gens = raidLoad()
	run(10000, 16, gens)
	run(20000, 200, gens)
	run(5000, 1000, gens)
	run(3000, 3000, gens)
	run(5000, 16, gens)
end)

scenario("S8 backlog: 5 s of raid events, then one frame", function()
	run(5000, 5000, raidLoad())
	run(1000, 16)
end)

-- New scenarios go at the END: they run in sequence, and one inserted earlier
-- shifts the clock phase every later scenario is measured at.

-- Auras the client does not visualize (hidden procs, internal stacks): how
-- often they occur in a raid is what `/mui perf on` (bf=N/invisible) will tell;
-- one per member per second here.
scenario("S9 hidden auras, raid 24, 20 s", function()
	local gens = {}
	for n = 2, 24 do
		local id = RAID[n]
		gens[#gens + 1] = { rate = 1, fire = function()
			FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = id, buffId = -1, isNeedVisualize = false })
		end }
	end
	run(20000, 16, gens)
end)

-- Nameplates in a crowd: 30 hostile NPCs, 20 friendly players and 10 neutral
-- NPCs around (the raid is still up), an AoE wearing the hostiles down in
-- batches of EVENT_OBJECTS_HEALTH_CHANGED, the 1 Hz reconcile, and a target
-- change every 2 s.
local CROWD, HOSTILES = {}, {}
do
	local spawned = {}
	for i = 1, 60 do
		local id = 5000 + i
		local spec = (i <= 30) and { name = "Mob" .. i, enemy = true, combat = true, dist = 15 + i % 20 }
			or (i <= 50) and { name = "P" .. i, player = true, dist = 20 + i % 25 }
			or { name = "N" .. i, dist = 25 + i % 15 }
		addObj(id, spec)
		if i <= 30 then
			withBuffs(id, 3, { positive = false, caster = AVATAR })
			HOSTILES[#HOSTILES + 1] = id
		end
		CROWD[#CROWD + 1] = id
		spawned[#spawned + 1] = id
	end
	for _, id in ipairs(CROWD) do world.units[#world.units + 1] = id end
	FIRE("EVENT_UNITS_CHANGED", { spawned = spawned, despawned = {} })
	run(2000, 16)
end

scenario("S4 nameplates, 60 units around, 20 s", function()
	local k = 0
	local gens = {
		{ rate = 5, fire = function()
			local batch = {}
			for j = 1, 10 do
				k = k % #HOSTILES + 1
				local o = world.objs[HOSTILES[k]]
				o.hp = (o.hp > o.hpMax * 0.2) and (o.hp - math.floor(o.hpMax / 100) - 1) or o.hpMax
				batch[j] = HOSTILES[k]
			end
			FIRE("EVENT_OBJECTS_HEALTH_CHANGED", batch)
		end },
		{ rate = 0.5, fire = function()
			k = k % #HOSTILES + 1
			setTarget(HOSTILES[k])
		end },
	}
	run(20000, 16, gens)
end)

-- The bag window: switched on with the stock bag "open" (the auto-widget of
-- ContextBag is visible), so the first poll opens ours - 336 cells cloned in
-- chunks and painted under the flush budget; then the storm one sort makes,
-- three events per item in the same instant; then five quiet seconds of the
-- mirror poll; and the switch off again.
scenario("S10 bag: open 336 slots, a sort storm, 5 s open", function()
	E.Config.profile.bagsEnabled, E.Config.profile.bankEnabled = true, false
	E.Bags.ApplyBagsSettings()
	run(1000, 16)
	for _ = 1, 3 do
		for slot, id in pairs(bagItems) do
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = id })
		end
	end
	run(5000, 16)
	E.Config.profile.bagsEnabled = false
	E.Bags.ApplyBagsSettings()
end)

-- A foreign Show after our target handler must not last until the 1 Hz sweep.
do
	local tot, party = child(platesForm, "TargetsTarget"), child(platesForm, "Party")
	local function stockShow(w)
		w:Show(true)
		FIRE("EVENT_WIDGET_SHOW_CHANGED", { widget = w, addonName = "Plates" })
	end
	addObj(6901, { player = true })
	setTarget(6901)
	local player = child(platesForm, "Avatar")
	player:Show(true)
	E.Stock.OnAddonLoadStateChanged({name="Plates", state=ADDON_STATE_LOADED})
	assert(not player._shown, "loading Mount immediately hides the stock player")
	stockShow(player)
	assert(player._notifications == 1 and not player._shown, "stock player stays hidden during a stock panel refresh")
	stockShow(tot)
	assert(tot._notifications == 1 and not tot._shown)
	world.objs[6901].target = AVATAR
	FIRE("EVENT_AVATAR_TARGET_TARGET_CHANGED", {})
	assert(E.UnitEvents.roleUnit.tot == AVATAR and E.Target.wtToTGroup._shown, "target of target updates before the poll")
	world.objs[6901].target = nil
	FIRE("EVENT_AVATAR_TARGET_TARGET_CHANGED", {})
	assert(not E.UnitEvents.roleUnit.tot and not E.Target.wtToTGroup._shown)
	stockShow(party)
	assert(not party._shown)
	E.Config.profile.useStockToT, E.Config.profile.useStockParty = true, true
	E.Stock.ApplyStockPlates()
	stockShow(tot)
	stockShow(party)
	assert(tot._shown and party._shown and tot._notifications == 0 and party._notifications == 0)
	tot:Show(false)
	E.Stock.EnforceStockPlates()
	assert(not tot._shown, "stock controls its own visibility")
	E.Config.profile.useStockToT, E.Config.profile.useStockParty = false, false
	E.Stock.ApplyStockPlates()
	setTarget(nil)
	local original = common.GetAddonMainForm
	local stock = newWidget("ContextActionbar")
	common.GetAddonMainForm = function(name)
		if name == "ContextActionbar" then return stock end
		return original(name)
	end
	local rep, xp = child(stock, "Reputation"), child(stock, "Experience")
	rep:Show(true)
	xp:Show(false)
	E.Stock.ApplyHideStockProgress()
	assert(not xp._shown, "applying a profile must not force stock gauges visible")
	E.Stock.ReputationVisible(true)
	assert(not rep._shown)
	rep:Show(true)
	FIRE("EVENT_WIDGET_SHOW_CHANGED", { widget = rep, addonName = "ContextActionbar" })
	assert(not rep._shown and rep._notifications == 1, "suppress stock reputation on a client-driven refresh")
	E.Stock.ReputationVisible(false)
	assert(rep._shown and rep._notifications == 0, "return reputation when the replacement hides")
	common.GetAddonMainForm = original
	print("stock visibility and immediate target of target: passed")
end

-- The roster can arrive before a member's world object or class data.
-- Exercise the engine event handlers, oUF claims and real row painters together.
do
	E.Config.profile.rangeFadeEnabled = false
	E.Config.profile.classColorName, E.Config.profile.showParty, E.Config.profile.useStockParty = true, true, false
	local raidId, partyId = 7001, 7002
	world.raid = { { { id = raidId, name = { ws = "Late raid member" }, state = RAID_MEMBER_STATE_NEAR } } }
	FIRE("EVENT_RAID_CHANGED", {})
	frame(300)
	assert(E.Group.wtRaidSlot[1]._shown and not E.UnitEvents.roleUnit.raid1 and E.Group.wtRaidName[1]._css == "ColorWhite",
		"show a placeholder while the member's object is absent")

	addObj(raidId, { player = true, class = "PRIEST" })
	local raidAspect = addBuff(raidId, ASPECT)
	local raidBuff = addBuff(raidId, {})
	setTarget(raidId)
	FIRE("EVENT_RAID_MEMBER_POSITION_UPDATED", { id = raidId })
	assert(E.UnitEvents.roleUnit.raid1 == raidId and peOn["EVENT_OBJECT_BUFF_ADDED|" .. raidId],
		"the raid row binds on first position even if the target already watches the id")
	assert(E.Group.wtRaidBuffs[1][0].state.buffId == raidAspect and E.Group.wtRaidBuffs[1][1].state.buffId == raidBuff
		and E.Group.wtRaidName[1]._css == E.Units.CLASS_CSS.PRIEST, "the raid reads its initial auras and gets the live class")

	local function change(key, value)
		E.Config.profile[key] = value
		E.Config:ApplyChanges({ key })
		local ref = E.Config.pendingRef
		local callback = assert(dcQueue[ref])
		dcQueue[ref] = nil
		callback.fn()
	end
	change("useStockRaid", true)
	E.Group.RefreshRaidSlot(1)
	assert(not E.Group.wtRaidGroup._shown and not E.Group.wtRaidSlot[1]._shown)
	change("useStockRaid", false)
	assert(E.Group.wtRaidGroup._shown and E.Group.wtRaidSlot[1]._shown and E.Group.wtRaidBuffs[1][0].state.buffId == raidAspect)
	local saved = world.objs[raidId]
	world.objs[raidId] = nil
	E.Group.RefreshRaidSlot(1)
	world.objs[raidId] = saved
	E.Group.RecoverRaidSlots()
	assert(E.Group.wtRaidBuffs[1][0].state.buffId == raidAspect, "recover without a position or spawn event")
	setTarget(nil)
	world.raid = nil
	world.group = {
		{ id = AVATAR, name = { ws = "Me" } },
		{ id = partyId, name = { ws = "Late party member" }, state = GROUP_MEMBER_STATE_NEAR },
	}
	FIRE("EVENT_RAID_DISAPPEARED", {})
	FIRE("EVENT_GROUP_APPEARED", {})
	frame(300)
	assert(E.Group.wtPartySlot[1]._shown and not E.UnitEvents.roleUnit.party1 and E.Group.wtPartyName[1]._css == "ColorWhite",
		"the party row likewise starts as a placeholder")

	local member = addObj(partyId, { player = true, class = "MAGE", classUnavailable = true })
	local partyAspect = addBuff(partyId, ASPECT)
	local partyBuff = addBuff(partyId, { name = "Beacon" })
	local dispel = addBuff(partyId, { name = "Magic", positive = false })
	world.buffs[dispel].groups = { magics = true }
	local oldList, oldWatch, oldDispel = E.Config.profile.auraWatchList, E.Config.profile.auraWatchEnabled, E.Config.profile.dispelHighlight
	E.Config.profile.auraWatchList, E.Config.profile.auraWatchEnabled, E.Config.profile.dispelHighlight = { "Beacon" }, true, true
	E.Group.InvalidateAuraWatch()
	FIRE("EVENT_UNITS_CHANGED", { spawned = { partyId }, despawned = {} })
	frame(350)
	assert(E.UnitEvents.roleUnit.party1 == partyId and peOn["EVENT_OBJECT_BUFF_ADDED|" .. partyId],
		"the spawn catch-up binds the previously rejected id")
	assert(E.Group.wtPartyBuffs[1][0].state.buffId == partyAspect and E.Group.wtPartyBuffs[1][1].state.buffId == partyBuff
		and E.Group.wtPartyName[1]._css == "ColorWhite", "auras can be drawn while the class data is still unavailable")

	-- Deliver just the pending apply. Advancing the shared frame clock
	-- here would change the phase of the subsequent timed scenarios.
	local function applyPending()
		local ref = E.Config.pendingRef
		local callback = assert(dcQueue[ref])
		dcQueue[ref] = nil
		callback.fn()
	end
	local watch, wash = E.Group.wtPartyWatch[1], E.Group.wtPartyDispel[1]
	assert(watch.lit and watch.outer._shown and wash.lit and wash.wash._shown)
	local parses, original = 0, E.Auras.ParseList
	E.Auras.ParseList = function(raw)
		if raw == E.Config.profile.auraWatchList then parses = parses + 1 end
		return original(raw)
	end
	E.Config.profile.auraWatchList[1] = "Nobody"
	E.Config:ApplyChanges({ "auraWatchList" })
	applyPending()
	assert(not watch.lit and parses == 1, "same-table edit clears the beacon in one apply")
	E.Config.profile.auraWatchList[1] = "Beacon"
	E.Config.ApplyAllRefresh()
	assert(watch.lit and parses == 2, "a full profile apply invalidates the watch map")
	local oldOpacity = E.Config.profile.groupAuraOpacity
	local icon = E.Group.wtPartyBuffs[1][1]
	E.Config.profile.groupAuraOpacity = 0.41
	resetCounters()
	counting = true
	E.Config:ApplyChanges({ groupAuraOpacity = true })
	applyPending()
	counting = false
	assert(icon.state.opacity == 0.41 and WC.SetFade and not WC.SetPlacementPlain
		and not EC["object.GetBuffs"] and not EC["object.GetBuffsInfo"], "opacity only touches existing icons")
	E.Config.profile.groupAuraOpacity = oldOpacity
	E.Group.GroupToolsApplyOpacity()
	resetCounters()
	counting = true
	E.Group.RefreshPartySlot(1)
	counting = false
	assert(EC["object.GetBuffs"] == 1 and EC["object.GetBuffsInfo"] == 1 and parses == 2,
		"one member uses one batch for all aura consumers")
	E.Auras.ParseList = original
	member.classUnavailable = false
	FIRE("EVENT_UNIT_CLASS_CHANGED", { unitId = partyId })
	assert(E.Group.wtPartyName[1]._css == E.Units.CLASS_CSS.MAGE, "the late class event updates the party row")

	world.objs[partyId] = nil
	FIRE("EVENT_UNITS_CHANGED", { despawned = { partyId }, spawned = {} })
	frame(350)
	assert(E.UnitEvents.roleUnit.party1 == partyId and not E.Group.wtPartyBuffs[1][0].state.buffId,
		"the unavailable object leaves a placeholder even if its roster id stays bound")
	assert(not watch.lit and not watch.outer._shown and not wash.lit and not wash.wash._shown
		and not icon.state.buffId and not icon.state.shown and icon.state.expiresAt == 0,
		"despawn clears watched, dispellable and ordinary auras")
	world.objs[partyId] = member
	FIRE("EVENT_UNITS_CHANGED", { spawned = { partyId }, despawned = {} })
	frame(350)
	assert(watch.lit and wash.lit and icon.state.buffId == partyBuff and icon.state.shown)
	E.Config.profile.auraWatchList, E.Config.profile.auraWatchEnabled, E.Config.profile.dispelHighlight = oldList, oldWatch, oldDispel
	E.Group.InvalidateAuraWatch()
	assert(E.Group.wtPartyBuffs[1][0].state.buffId == partyAspect,
		"the spawn catch-up repaints a placeholder for an already-bound id")

	change("useStockParty", true)
	E.Group.RefreshPartySlot(1)
	assert(not E.Group.wtPartyGroup._shown and not E.Group.wtPartySlot[1]._shown and child(platesForm, "Party")._shown)
	change("useStockParty", false)
	assert(E.Group.wtPartyGroup._shown and E.Group.wtPartySlot[1]._shown and not child(platesForm, "Party")._shown)
	change("showParty", false)
	assert(not E.Group.wtPartyGroup._shown and not child(platesForm, "Party")._shown)
	change("showParty", true)
	world.group[2] = { name = { ws = "Waiting" }, state = GROUP_MEMBER_STATE_NEAR }
	E.Group.RecomputePartyRoles()
	E.Group.RefreshParty()
	assert(not E.UnitEvents.roleUnit.party1 and not E.Group.wtPartyBuffs[1][0].state.buffId)
	world.group[2] = { id = partyId, name = { ws = "Returned" }, state = GROUP_MEMBER_STATE_NEAR }
	E.Group.RecoverPartySlots()
	assert(E.UnitEvents.roleUnit.party1 == partyId and E.Group.wtPartyBuffs[1][0].state.buffId == partyAspect,
		"retry a visible party placeholder when the roster gains an id without an event")
	world.group = nil
	FIRE("EVENT_GROUP_DISAPPEARED", {})
	frame(300)
	print("group and raid world-object recovery: passed")
end

-- Use the real MUI backend to replace a plate at the widget cap in one event.
-- The simulated scene retains an attachment after despawn until RemoveWidget3D.
do
	E.Nameplates.NpDestroyPlates()
	setTarget(nil)
	E.Config.profile.nameplatesEnabled, E.Config.profile.npMaxCount = true, 100
	world.units = {}
	for id = 6001, 6100 do
		addObj(id, { enemy = true })
		world.units[#world.units + 1] = id
	end
	FIRE("EVENT_UNITS_CHANGED", { spawned = world.units })
	for _, id in ipairs(world.units) do
		assert(projected[id] and projected[id]._shown, "show all plates up to the cap")
	end

	-- Exercise the registered level event on the whole visible roster.
	do
		local h = E.Nameplates.npRoster:Get(6001).h
		local neighbor = E.Nameplates.npRoster:Get(6002).h
		local writes, meter = {}, h.nameW
		meter.SetVal = function(_, key, value) writes[#writes+1] = key..value.ws end
		meter.SetClassVal = function(_, key, value) writes[#writes+1] = key..value end
		assert(meter._format:find("<rs class='color'><r name='mark'/></rs>", 1, true))
		world.objs[6001].level = 63
		FIRE("EVENT_UNIT_LEVEL_CHANGED", {unitId=6001})
		assert(h.nameCss == "ColorRed" and h.levelCss == "ColorWarmRed" and neighbor.levelCss == "ColorYellow")
		assert(table.concat(writes, "/") == "level 63/levelColorColorWarmRed")
		writes = {}
		world.objs[AVATAR].level = 61
		FIRE("EVENT_UNIT_LEVEL_CHANGED", {unitId=AVATAR})
		assert(h.levelCss == "ColorWarmYellow" and neighbor.levelCss == "ColorGreen")
		FIRE("EVENT_UNIT_LEVEL_CHANGED", {unitId=6001})
		assert(#writes == 1 and writes[1] == "levelColorColorWarmYellow", "no redundant text or class writes")
		world.objs[6001].level, world.objs[AVATAR].level = 60, 60
		FIRE("EVENT_UNIT_LEVEL_CHANGED", {unitId=6001})
		FIRE("EVENT_UNIT_LEVEL_CHANGED", {unitId=AVATAR})
		meter.SetVal, meter.SetClassVal = nil, nil
	end

	-- The world reuses an id for a friendly player without reporting the old despawn.
	local attaches = 0
	local attach = object.AttachWidget3D
	object.AttachWidget3D = function(...) attaches = attaches + 1; return attach(...) end
	addObj(6002, { player = true, name = "Ally" })
	E.Nameplates.NpReconcile()
	assert(attaches == 1 and projected[6002], "rebuild enemy plate as a friendly player on missed despawn")
	FIRE("EVENT_UNITS_CHANGED", { spawned = { 6002 } })
	assert(attaches == 2 and projected[6002], "spawn renews the binding even at the plate cap")
	object.AttachWidget3D = attach

	local plate = projected[6001]
	world.objs[6001] = nil
	addObj(6101, { enemy = true })
	world.units[1] = 6101
	FIRE("EVENT_UNITS_CHANGED", { despawned = { 6001 }, spawned = { 6101 } })
	assert(projected[6001] == nil and projected[6101] == plate and plate._shown,
		"reuse after despawn clears the old scene attachment before showing the new plate")

	rejectWidget3D = plate
	world.objs[6101].dead = true
	addObj(6102, { enemy = true })
	world.units[1] = 6102
	FIRE("EVENT_UNIT_DEAD_CHANGED", { unitId = 6101 })
	FIRE("EVENT_UNITS_CHANGED", { spawned = { 6102 } })
	assert(projected[6101] == nil and projected[6102] == nil and not plate._shown and not plate._valid,
		"a rejected registration stays hidden and frees its slot")
	rejectWidget3D = nil
	E.Nameplates.NpReconcile()
	assert(projected[6102] and projected[6102] ~= plate and projected[6102]._shown,
		"reconcile retries with a new widget even at the cap")

	retainWidget3D = projected[6102]
	world.objs[6102] = nil
	addObj(6103, { enemy = true })
	world.units[1] = 6103
	FIRE("EVENT_UNITS_CHANGED", { despawned = { 6102 }, spawned = { 6103 } })
	assert(projected[6102] == nil and not retainWidget3D._shown and not retainWidget3D._valid
		and projected[6103] and projected[6103]._shown,
		"a widget still registered after removal is destroyed instead of pooled")
	retainWidget3D = nil

	-- Drive the projected widgets through the same event bus as the client.
	-- Exercise opt-in paths separately so baseline budgets remain comparable.
	local old, oldSync = E.Config.profile, E.Nameplates.ops.castSync
	E.Config.profile = E.Formatting.DeepCopy(old)
	E.Config.profile.npShowCast, E.Config.profile.npCastTimer, E.Config.profile.npCastSpark = true, true, true
	E.Config.profile.npCastReplace, E.Config.profile.npCastScale, E.Config.profile.npCastIcon = true, 1.15, "left"
	E.Config.profile.npCastList, E.Config.profile.npCastChannel = "Frost=#f08040", true
	E.Config.profile.npAuraEvents, E.Config.profile.npAuraTimers, E.Config.profile.npAuraControl = true, true, true
	E.Config.profile.npAuraExpire, E.Config.profile.npAuraAlign, E.Config.profile.npAuraBuffs = 5, "center", true
	E.Config.profile.npMaxDebuffs, E.Config.profile.npAuraPerRow = 12, 4
	E.Config.profile.npNameAlign, E.Config.profile.npSmoothTarget, E.Config.profile.npTargetScale = "center", true, 1.25
	E.Config.profile.npArrows, E.Config.profile.npTexture, E.Config.profile.npThresholds = "both", "shine", "20,35"
	E.Config.profile.npAbsorb, E.Config.profile.npHpInside, E.Config.profile.npCriticalGlow = true, true, true
	local h
	E.Nameplates.ops.castSync = function(handle, ...)
		if handle.w == projected[6103] then h=handle end
		return oldSync(handle, ...)
	end
	E.Nameplates.ApplyNameplatesSettings()
	assert(peOn["EVENT_OBJECT_BUFF_CHANGED|6103"], "plate claims personal aura events")
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=6103, name={ws="Frost"}, duration=3200, isChannel=true })
	assert(h and h.castData and h.extras.CastTime.on and h.extras.CastSpark.on and not h.nameW._shown,
		"cast timer and spark appear, replacement text hides the unit name")
	FIRE("EVENT_MOB_ACTION_PROGRESS_FREEZE", { id=6103, progress=900 })
	assert(h.castData.frozen == 2300 and h.extras.CastTime.text == "2.3", "duration-less freeze retains the total")
	-- Unlike the four initial XDB slots, slots 5+ can be created after
	-- setLayout. They need their first placement even on a plain left row.
	local ids = {}
	E.Config.profile.npArrows, E.Config.profile.npAuraAlign, E.Config.profile.npAuraPerRow = "off", "left", 12
	E.Config.profile.npDebuffsOnlyMine, E.Config.profile.npDebuffSize = false, 16
	E.Config.profile.npEnemyNpcWidth = 100
	E.Nameplates.ApplyNameplatesSettings()
	for i=1,12 do
		ids[i] = addBuff(6103, {positive=false, remainingMs=4000})
		FIRE("EVENT_OBJECT_BUFF_ADDED", {objectId=6103, buffId=ids[i], isNeedVisualize=true})
	end
	E.Nameplates.NpDrainAuras(common.GetAbsTimeMs())
	local pl = h.debuffs[5].w._pl
	assert(pl.posX == h.pad+4*E.Nameplates.NpDebuffRowH() and pl.posY == 0 and pl.sizeX == E.Nameplates.NpDebuffIcon(),
		"first render places the fifth and subsequent slots on a single left-aligned row")
	for _, id in ipairs(ids) do removeBuff(6103,id) end
	ids = {}
	E.Config.profile.npArrows, E.Config.profile.npAuraAlign, E.Config.profile.npAuraPerRow = "both", "center", 4
	E.Nameplates.ApplyNameplatesSettings()
	for i=1,7 do
		ids[i] = addBuff(6103, {positive=true, remainingMs=4000})
		FIRE("EVENT_OBJECT_BUFF_ADDED", { objectId=6103, buffId=ids[i], isNeedVisualize=true })
	end
	local start = common.GetAbsTimeMs()
	E.Nameplates.NpDrainAuras(start)
	assert(h.debuffEntries and #h.debuffEntries == 7 and h.debuffs[7].w._shown
		and h.extras.Aura7Time.on, "events create additional slots with timers")
	local base = h.sceneW
	setTarget(6103)
	assert(h.wantSceneW > base and h.sceneW == base, "target resize starts at the last applied width")
	E.Nameplates.NpTimerTick(start+70)
	assert(h.sceneW > base and h.sceneW < h.wantSceneW, "only the active transition interpolates")
	E.Nameplates.NpTimerTick(start+150)
	assert(h.sceneW == h.wantSceneW and h.debuffs[7].w._pl.posX == h.debuffEntries[7].x
		and h.debuffs[7].w._pl.posY == h.debuffEntries[7].y, "custom placement survives target scaling")
	setTarget(nil)
	FIRE("EVENT_MOB_ACTION_PROGRESS_FINISH", { id=6103 })
	assert(not h.castData and not h.extras.CastTime.on and h.nameW._shown, "FINISH restores all name widgets")
	for _, bid in ipairs(ids) do removeBuff(6103,bid) end
	FIRE("EVENT_OBJECT_BUFF_REMOVED", {objectId=6103, buffId=ids[1]})
	E.Nameplates.NpDrainAuras(start+250)
	assert(not h.debuffs[7].w._shown and not h.timedAuras and not h.extras.Aura7Time.on, "remove event clears timed row")
	E.Config.profile, E.Nameplates.ops.castSync = old, oldSync
	E.Nameplates.ApplyNameplatesSettings()
	assert(not peOn["EVENT_OBJECT_BUFF_CHANGED|6103"], "plate releases personal events on disable")
	print("nameplate optional casts, scaling, aura events and wrapping: passed")

	E.Nameplates.NpDestroyPlates()
	assert(next(projected) == nil, "teardown leaves no projected widgets")
	print("nameplate scene lifecycle: passed")
end

dofile("tests/integration/name_backdrop.lua")
dofile("tests/integration/nameplate_health.lua")
dofile("tests/integration/plate_preview.lua")

do
	E.Config.profile.nameplatesEnabled = false
	E.Nameplates.ApplyNameplatesSettings()
	E.AuraBars.ResetAuraBars()
	E.Config.profile.showPlayerAuraBars, E.Config.profile.showTargetAuraBars = true, true
	E.Config.profile.auraBarPlayerWhitelist = { "Measured player" }
	E.Config.profile.auraBarTargetWhitelist = { "Measured target" }
	local id, other = 6201, 6202
	addObj(id, { enemy = true })
	addObj(other, { enemy = true })
	local expiresAt = clockMs + 30000
	local playerBuff = addBuff(AVATAR, { name = "Measured player", expiresAt = expiresAt })
	local targetBuff = addBuff(id, { name = "Measured target", expiresAt = expiresAt, producer = AVATAR })
	setTarget(id)
	run(600, 16)
	local playerBar, targetBar = E.AuraBars.wtPlayerAuraBarList[1], E.AuraBars.wtTargetAuraBarList[1]
	assert(playerBar.state.buffId == playerBuff and targetBar.state.buffId == targetBuff,
		"both aura stacks populate from their initial snapshot")
	local firstLabel = targetBar.state.timeText
	local resize, restarts = targetBar.fill.PlayResizeEffect, 0
	targetBar.fill.PlayResizeEffect = function(self, ...)
		restarts = restarts + 1
		return resize(self, ...)
	end
	local idle = scenario("S11 aura bars: 10 s of steady timed buffs", function() run(10000, 16) end)
	targetBar.fill.PlayResizeEffect = nil
	assert(idle.auraReads > 0 and idle.auraReads <= 10 and idle.auraBatches == idle.auraReads,
		("expected up to 10 aura reads and batches, got %d/%d"):format(idle.auraReads, idle.auraBatches))
	assert(targetBar.state.timeText ~= firstLabel and targetBar.state.expiresAt == expiresAt
		and restarts == 0, "count down without restarting the fill")
	print(("AuraBars idle list reads and batches: %d / %d"):format(idle.auraReads, idle.auraBatches))

	run(2400, 16) -- start the burst just after a safety read
	world.buffs[targetBuff].stackCount = 3
	for _ = 1, 20 do
		FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = id, buffId = targetBuff, isNeedVisualize = true })
	end
	resetCounters()
	counting = true
	run(560, 16)
	counting = false
	assert(auraReads == 1 and auraBatches == 1 and targetBar.state.stackCount == 3,
		"coalesce the burst and paint the new stack count")

	E.Config.profile.auraBarTargetWhitelist[1] = "Unmatched aura"
	E.AuraBars.BumpAuraListVersion()
	run(560, 16)
	assert(not targetBar.state.buffId, "an in-place whitelist edit repaints without a buff event")
	E.Config.profile.auraBarTargetWhitelist[1] = { name = "Measured target", mineOnly = true }
	E.AuraBars.BumpAuraListVersion()
	run(560, 16)
	assert(targetBar.state.buffId == targetBuff, "a Mine filter can use the fallback caster of a cached buff")

	E.Config.profile.auraBarTargetWhitelist[2] = "Transient aura"
	E.Config.profile.auraBarTargetSortMethod = "INDEX"
	E.AuraBars.BumpAuraListVersion()
	local added = { targetBuff }
	for i = 2, 5 do
		added[i] = addBuff(id, { name = "Transient aura", remainingMs = 0, durationMs = 0 })
		FIRE("EVENT_OBJECT_BUFF_ADDED", { objectId = id, buffId = added[i], isNeedVisualize = true })
	end
	E.Config.profile.auraBarTargetPriority = { "Measured target" }
	E.Config.ApplyAllRefresh()
	run(560, 16)
	for i = 1, #added do
		assert(E.AuraBars.wtTargetAuraBarList[i].state.buffId == added[i], "INDEX keeps engine order within each priority")
	end
	removeBuff(id, added[5])
	FIRE("EVENT_OBJECT_BUFF_REMOVED", { objectId = id, buffId = added[5], isNeedVisualize = true })
	run(560, 16)
	assert(not E.AuraBars.wtTargetAuraBarList[5].state.buffId, "a removal event clears the removed aura at the next slice")
	removeBuff(id, added[4])
	run(2600, 16)
	assert(not E.AuraBars.wtTargetAuraBarList[4].state.buffId, "the periodic read repairs an isolated missing removal event")

	E.Auras.tooltipActiveRec = targetBar
	E.Auras.wtBuffTooltip:Show(true)
	setTarget(other)
	assert(not E.AuraBars.wtTargetAuraBars._shown and not E.Auras.wtBuffTooltip._shown and not E.Auras.tooltipActiveRec,
		"changing the target immediately clears the old bars and their tooltip")
	setTarget(id)
	setTarget(AVATAR)
	E.Config.profile.auraBarTargetWhitelist = { "Measured player" }
	E.AuraBars.BumpAuraListVersion()
	run(600, 16)
	assert(playerBar.state.buffId == playerBuff and targetBar.state.buffId == playerBuff,
		"rapid retargeting leaves both stacks displaying the current self target")
	resetCounters()
	counting = true
	world.buffs[playerBuff].stackCount = 4
	FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = AVATAR, buffId = playerBuff, isNeedVisualize = true })
	run(1100, 16)
	counting = false
	assert(auraReads == 1 and auraBatches == 1 and playerBar.state.stackCount == 4 and targetBar.state.stackCount == 4,
		"self targeting shares the read through both subscribers")

	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = true })
	assert(not E.AuraBars.wtPlayerAuraBars._shown and not E.AuraBars.wtTargetAuraBars._shown, "hiding the UI hides both stacks")
	world.buffs[playerBuff].stackCount = 5
	resetCounters()
	counting = true
	run(1000, 16)
	counting = false
	assert(auraReads == 0 and auraBatches == 0, "a hidden interface performs no aura reads")
	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = false })
	run(600, 16)
	assert(playerBar.state.stackCount == 5 and targetBar.state.stackCount == 5,
		"showing again captures changes that occurred while hidden")
	world.buffs[playerBuff].stackCount = 6
	FIRE("EVENT_AVATAR_CREATED", {})
	assert(not E.AuraBars.wtPlayerAuraBars._shown, "avatar recreation drops old snapshots even for the same object id")
	run(600, 16)
	assert(playerBar.state.stackCount == 6, "avatar recreation reloads the visible buffs")
	print("aura bars lifecycle: passed")
end

--------------------------------------------------------------------------------
-- report + budgets
--------------------------------------------------------------------------------
do
	world.raid = buildRaid()
	E.Config.profile.groupRaidWidth, E.Config.profile.groupRaidHeight = 160, 50
	E.Config.profile.groupFrameDetails = true
	FIRE("EVENT_RAID_APPEARED", {})
	run(600, 16)
	assert(E.Group.wtRaidSlot[24]._shown and E.Group.wtRaidSlot[24]._pl.sizeX == E.Config.profile.groupRaidWidth,
		"Custom dimensions render a full raid in the shared frame pool")
	local result = scenario("S12 raid 24, resized frames and distance indicators, 10 s combat", function()
		run(10000, 16, raidLoad())
	end)
	local distanceReads = result.EC["object.GetDistance"] or 0
	assert(distanceReads > 0 and distanceReads <= 51 * 23,
		("expected one distance read per other member and sweep, got %d"):format(distanceReads))
end

-- Exercise the real chat handler and all renderers in manifest order. No
-- preview can depend on the presence of a target, a party or an active buff.
do
	local function test(key)
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui test " .. key) })
	end
	world.raid = nil
	setTarget(nil)
	FIRE("EVENT_RAID_DISAPPEARED", {})
	run(600, 16)
	E.Cast.castIconByName.sample = { tex = "sample" }
	E.Config.profile.groupFrameShowSelf, E.Config.profile.useStockParty = false, true
	E.Config.profile.groupFrameHorizontal, E.Config.profile.groupAuraTimers = false, true
	E.Config.profile.groupFrameMana, E.Config.profile.groupFrameHP = true, true
	E.Config.profile.classPanels.BARD.tracker.showBardBuffs, E.Config.profile.showPlayer, E.Config.profile.showTargetAuraBars = false, false, false
	test("party")
	assert(E.TestMode.active.party and E.Group.wtPartyGroup._shown and not E.UnitEvents.roleUnit.party1 and not next(E.Roster.partyMembers))
	local height = select(2, E.Group.GroupFrameSize("party")) + 2
	assert(E.Group.wtPartyGroup._pl.sizeY == 24 + 5 * height)
	E.Config.profile.groupFrameShowSelf = true
	E.Config.ApplyAllRefresh()
	assert(E.Group.wtPartyGroup._pl.sizeY == 24 + 6 * height)
	test("raid")
	assert(not E.TestMode.active.party and E.TestMode.active.raid and not E.Group.wtPartyGroup._shown and E.Group.wtRaidGroup._shown)
	assert(not E.UnitEvents.roleUnit.raid1 and not next(E.Roster.raidMembers) and E.Config.profile.useStockParty)
	assert(E.Group.wtRaidGroup._pl.sizeX == 4 * (E.Config.profile.groupRaidWidth + 2))
	E.Config.profile.groupFrameHorizontal = true
	E.Config.ApplyAllRefresh()
	assert(E.Group.wtRaidGroup._pl.sizeX == 6 * (E.Config.profile.groupRaidWidth + 2))
	local result = scenario("S13 animated test raid, 24 members, 10 s", function() run(10000, 16) end)
	assert(not result.EC["raid.GetMembers"] and not result.EC["common.EnablePersonalEvent"])
	assert(not result.WC.CreateChildByDesc, "steady preview must reuse the existing sample slots")
	local widgets = widgetSeq
	test("raid")
	assert(not E.TestMode.active and not E.Group.wtRaidGroup._shown)
	test("raid")
	assert(widgetSeq == widgets, "second activation reuses all raid clones")
	for _, key in ipairs({ "player", "target", "pet", "tot", "cast", "buffs", "auras",
			"class", "bard", "exp", "rep", "spark", "nameplates" }) do
		test(key)
		assert(E.TestMode.active[key], key)
	end
	run(6000, 16)
	assert(E.Target.wtTargetGroup._shown and E.Target.wtPetGroup._shown and E.Target.wtToTGroup._shown and E.Player.wtPlayerGroup._shown)
	assert(E.Player.wtPlayerCastBar._shown and E.Target.wtTargetCastBar._shown and not E.Cast.playerCast.active)
	assert(E.AuraBars.wtTargetAuraBars._shown and E.AuraBars.wtTargetAuraBarList[1].state.shown and E.Player.wtPlayerBuffs[1].state.shown)
	assert(E.ClassBar.wtClassBar._shown and E.ClassBar.wtBardBuffsFrame._shown and E.ClassBar.wtBardBuffSlot.attackOwn.state.buffId)
	assert(E.DataBars.wtExpBar._shown and E.DataBars.wtRepBar._shown and E.DataBars.wtSparkBar._shown)
	assert(not E.UnitEvents.roleUnit.target and not E.Config.profile.classPanels.BARD.tracker.showBardBuffs and not E.Config.profile.showPlayer)
	resetCounters()
	counting = true
	E.UnitMenu.OnReactionMuiUnitLmb({ active = true, sender = "PlayerGroup" })
	E.UnitMenu.OnReactionMuiUnitRmb({ active = true, sender = "PlayerGroup" })
	E.UnitMenu.OnReactionMuiUnitLmb({ active = true, sender = "SampleRaid1" })
	E.Auras.OnReactionMuiBuffRmb({ active = true, sender = "PlayerBuffSlot1" })
	E.Auras.OnReactionMuiBuffRmb({ active = true, sender = "PlayerAuraBar1" })
	E.DataBars.OnReactionMuiSparkLmb({ active = true })
	counting = false
	assert(not E.UnitMenu.unitMenuActiveFrame and not EC["avatar.TargetSelf"] and not EC["avatar.SelectTarget"])
	assert(not EC["object.RemoveBuff"] and not EC["common.GetStateManagedAddons"])
	local slot = E.ClassBar.wtBardBuffSlot.attackOwn.slot
	E.Config.profile.classPanels.BARD.tracker.bardBuffsIconSize = 48
	E.Config.profile.auraBarTargetMax, E.Config.profile.auraBarTargetHeight, E.Config.profile.auraBarTargetWidth = 3, 26, 277
	E.Config.ApplyAllRefresh()
	assert(slot == E.ClassBar.wtBardBuffSlot.attackOwn.slot and slot._pl.sizeY == 48)
	assert(#E.AuraBars.wtTargetAuraBarList == 3 and E.AuraBars.wtTargetAuraBarList[3].bar._pl.sizeX == 277)
	assert(E.AuraBars.wtTargetAuraBarList[3].bar._pl.sizeY == 26)
	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = true })
	run(800, 16)
	assert(not E.Player.wtPlayerGroup._shown and not E.Group.wtRaidGroup._shown and not E.AuraBars.wtTargetAuraBars._shown)
	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = false })
	assert(E.Player.wtPlayerGroup._shown and E.Group.wtRaidGroup._shown and E.AuraBars.wtTargetAuraBars._shown and E.DataBars.wtExpBar._shown)
	world.raid = buildRaid()
	FIRE("EVENT_RAID_APPEARED", {})
	run(500, 16)
	assert(not E.TestMode.active.raid and E.TestMode.active.target and E.Group.wtRaidSlot[24]._shown and E.UnitEvents.roleUnit.raid1 == AVATAR)
	test("party")
	assert(not E.TestMode.active.party and E.Group.wtRaidSlot[24]._shown)
	setTarget(MOB)
	obj(AVATAR).combat = true
	FIRE("EVENT_OBJECT_COMBAT_STATUS_CHANGED", { objectId = AVATAR, inCombat = true })
	assert(not E.TestMode.active and E.Target.wtTargetGroup._shown and E.UnitEvents.roleUnit.target == MOB)
	assert(not E.Player.wtPlayerGroup._shown and not E.AuraBars.wtTargetAuraBars._shown and not E.ClassBar.wtBardBuffsFrame._shown)
	assert(not E.Player.wtPlayerCastBar._shown and not E.Player.wtPlayerBuffs.preview and not E.Target.wtToTBuffs.preview)
	test("target")
	assert(not E.TestMode.active, "combat blocks tests")
	obj(AVATAR).combat = false
	test("target")
	test("off")
	assert(not E.TestMode.active and E.Target.wtTargetGroup._shown, "restore live target even after a missed combat exit")
	world.raid = nil
	FIRE("EVENT_RAID_DISAPPEARED", {})
	run(600, 16)
	test("raid")
	E.Group.GroupToolsEditMode(true)
	assert(E.TestMode.active.raid and E.Group.wtRaidGroup._pl.sizeX == 6 * (E.Config.profile.groupRaidWidth + 2))
	E.Group.GroupToolsEditMode(false)
	assert(E.TestMode.active.raid and E.Group.wtRaidGroup._shown)
	E.TestMode.OnReactionMuiTestExit({ active = true })
	assert(not E.TestMode.active and not E.Group.wtRaidGroup._shown, "badge ends the entire preview")
	test("raid")
	E.Config.profile.useStockRaid = true
	E.Config:ApplySettings({ groupVisible = true, raidSwitch = true, stock = true })
	assert(not E.TestMode.active and not E.Group.wtRaidGroup._shown, "switching to stock ends a running raid test")
	E.Config.profile.useStockRaid = false
	E.Config:ApplySettings({ groupVisible = true, raidSwitch = true, stock = true })
	E.Group.GroupToolsEditMode(true)
	assert(E.Group.wtRaidGroup._shown, "automatic mover samples still work")
	test("party")
	obj(AVATAR).combat = true
	FIRE("EVENT_OBJECT_COMBAT_STATUS_CHANGED", { objectId = AVATAR, inCombat = true })
	assert(not E.TestMode.active and not E.Group.wtPartyGroup._shown and not E.Group.wtRaidGroup._shown,
		"combat also hides automatic samples in movers")
	E.Group.GroupToolsEditMode(false)
	obj(AVATAR).combat = false
	test("party")
	test("buffs")
	test("auras")
	FIRE("EVENT_AVATAR_CREATED", {})
	assert(not E.TestMode.active and not E.Group.wtPartyGroup._shown and not E.Player.wtPlayerBuffs.preview
		and not E.AuraBars.wtTargetAuraBarList.preview, "world re-entry clears the test session")
	-- Direct time probes do not advance the global simulation or shift
	-- other scenarios. Cover both countdown resolutions and the expiry.
	E.Config.profile.showPlayerAuraBars = true
	E.Config.profile.auraBarPlayerWhitelist = { "Timer probe" }
	local expiry = clockMs + 1500
	local probe = addBuff(AVATAR, { name = "Timer probe", expiresAt = expiry })
	E.AuraBars.ResetAuraBars()
	E.AuraBars.RefreshPlayerAuraBars(clockMs)
	local state = E.AuraBars.wtPlayerAuraBarList[1].state
	assert(state.buffId == probe and state.lastTimeTick == 11)
	E.AuraBars.AurasOnFrameTick(expiry - 1000)
	assert(state.lastTimeTick == 11, "exact second boundary")
	E.AuraBars.AurasOnFrameTick(expiry - 999)
	assert(state.lastTimeTick == 9, "first tenth of the final second")
	E.AuraBars.AurasOnFrameTick(expiry - 95)
	assert(state.lastTimeTick == 0, "jump over overdue timer ticks")
	E.AuraBars.AurasOnFrameTick(expiry)
	assert(state.lastTimeTick == -1 and state.timeText == "", "expired timer is cleared")
	print("animated test mode: passed")
end

-- Profile transitions and targeted text updates on the bound form.
do
	local original, count = avatar.GetExperience, E.Config.profile.maxBuffs
	E.Config.profile.maxBuffs = count == 5 and 6 or 5
	E.Config.ApplyAllRefresh()
	assert(#E.Player.wtPlayerBuffs == 2 * E.Config.profile.maxBuffs and #E.Target.wtTargetBuffs == #E.Player.wtPlayerBuffs)
	E.Config.profile.maxBuffs = count
	E.Config.ApplyAllRefresh()
	assert(#E.Player.wtPlayerBuffs == 2 * count and #E.Target.wtToTBuffs == 12)
	avatar.GetExperience = function() return { currentExp = 25, currentLevelExp = 0, nextLevelExp = 100 } end
	local label = E.DataBars.wtExpBar:GetChildChecked("BarText", false)
	local text
	label.SetVal = function(_, _, value) text = userMods.FromWString(value) end
	E.Config.profile.showExpBar, E.Config.profile.expBarTextFmt = true, "cur_next"
	E.DataBars.InitDataBars()
	assert(text and text:find("/", 1, true))
	E.Config.profile.expBarTextFmt = "pct"
	E.Config:ApplyChanges({ "expBarTextFmt" })
	frame(16)
	assert(text == "25%", "unchanged XP must still render the new text format")
	label.SetVal, avatar.GetExperience = nil, original
end

-- Exercise the real event bus with AceGUI and LibMovers installed together.
do
	local handles, drops = {}, 0
	WM.DNDRegisterGeneric = function(w)
		handles[#handles + 1] = w
		return #handles
	end
	WM.DNDConfirmDropAttempt = function() drops = drops + 1 end
	local function drag(name)
		for id, w in ipairs(handles) do
			if w:GetName():match(name) then
				local p = { srcWidget = w, srcId = id, posX = 12, posY = 18 }
				FIRE("EVENT_DND_PICK_ATTEMPT", p)
				p.posX = 42
				FIRE("EVENT_DND_DRAG_TO", p)
				FIRE("EVENT_DND_DROP_ATTEMPT", p)
				return
			end
		end
		error("missing handle " .. name)
	end
	E.Fixators.EnterFixators()
	drag("^LibMoverHandle")
	assert(drops == 1, "only LibMovers confirms its drop")
	drag("^DragBar$")
	assert(drops == 2, "only AceGUI confirms its drop")
	E.Fixators.ExitFixators()
	print("AceGUI and LibMovers drop ownership: passed")
end

-- Exercise real placements and projection reuse, outside the measured scenarios.
do
	local old, units, target = E.Config.profile, world.units, world.target
	E.Nameplates.NpDestroyPlates()
	setTarget(nil)
	local attach, fade = E.Nameplates.ops.attach, E.Nameplates.ops.fadeIn
	local interact, title = object.GetInteractorInfo, unit.GetTitle
	local selectTarget, progress = unit.CanSelectTarget, unit.GetMobActionProgress
	local mob, npc = 6110, 6111
	local handles, fades, probes = {}, 0, 0
	local vendor, npcTitle = true, ""
	E.Config.profile = E.Formatting.DeepCopy(old)
	E.Config.profile.nameplatesEnabled, E.Config.profile.npShowCast, E.Config.profile.npFadeIn = true, true, true
	E.Config.profile.npFriendlyNpcEnabled, E.Config.profile.npFriendlyNpcNameOnly = true, true
	E.Config.profile.npTargetFullPlate, E.Config.profile.npCastRecover = true, false
	E.Config.profile.npArrows = "both"
	world.units = { mob, npc }
	addObj(mob, { enemy=true, combat=true, dist=3 })
	addObj(npc, { name="Merchant", dist=6 })
	object.GetInteractorInfo = function(id) if id == npc then return { isVendor=vendor } end end
	unit.GetTitle = function(id) return { ws=id == npc and npcTitle or "" } end
	E.Nameplates.ops.attach = function(h,id) handles[id]=h; return attach(h,id) end
	E.Nameplates.ops.fadeIn = function(...) fades=fades+1; return fade(...) end
	E.Nameplates.ApplyNameplatesSettings()
	setTarget(mob)
	local m, n = handles[mob], handles[npc]
	local function geometry(h)
		return table.concat({ h.w._pl.sizeX, h.w._pl.sizeY, h.nameW._pl.posY, h.barY, h.bh,
			h.barFillW, h.castY, h.extras and h.extras.ArrowL0 and h.extras.ArrowL0.on and h.extras.ArrowL0.y or 0 }, "/")
	end
	local full, named = geometry(m), geometry(n)
	local markBottom = n.mark._pl.posY + n.mark._pl.sizeY
	assert(n.mark._shown and n.mark._pl.posY > 0 and markBottom <= n.nameW._pl.posY)
	for _, key in ipairs({"npClassBadge","npRoleBadge","npGuild","npTitle","npWarFlag","npObjective"}) do
		E.Config.profile[key] = true
		E.Nameplates.ApplyNameplatesSettings()
		assert(geometry(m) == full and geometry(n) == named, key.." reserved space without content")
		E.Config.profile[key] = false
	end
	E.Config.profile.npTitle, npcTitle = true, "Vendor"
	E.Nameplates.ApplyNameplatesSettings()
	assert(geometry(m) == full and n.extras.Detail.text == npcTitle and n.extras.Detail.y >= markBottom)
	npcTitle = ""
	E.Nameplates.NpReconcile()
	assert(geometry(n) == named and not n.extras.Detail.on, "empty title releases the detail row")
	local height = n.w._pl.sizeY
	vendor = false
	FIRE("EVENT_QUEST_MARK_UPDATED", { objectId=npc })
	assert(not n.mark._shown and n.w._pl.sizeY == height-24, "remove the marker row with the mark")
	vendor = true
	FIRE("EVENT_QUEST_MARK_UPDATED", { objectId=npc })
	assert(n.mark._shown and geometry(n) == named)
	setTarget(npc)
	assert(not n.nameOnlyOn and n.mark._pl.posY == 0)
	setTarget(nil)
	assert(n.nameOnlyOn and geometry(n) == named and n.mark._pl.posY+n.mark._pl.sizeY <= n.nameW._pl.posY)

	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	local before = fades
	unit.CanSelectTarget = function(id) return id ~= mob end
	E.Nameplates.NpReconcile()
	assert(projected[mob] == m.w and m.cast._shown, "a transient selection miss keeps the cast")
	unit.CanSelectTarget = selectTarget
	E.Nameplates.NpReconcile()
	unit.GetMobActionProgress = function(id)
		assert(id == mob and not object.IsPlayer(id))
		probes = probes+1
		return { name={ws="Frost"}, duration=5000, progress=1200 }
	end
	setTarget(mob)
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == 1 and fades == before and handles[mob].cast._shown and E.Cast.targetCast.active
		and E.Cast.targetCast.startMs == clockMs-1200, "rebind resumes the live cast on both surfaces without fading")
	probes = 0
	FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	assert(not projected[mob] and not E.Cast.mobCasts[mob] and not E.Cast.targetCast.active)
	local gone = world.objs[mob]
	world.objs[mob] = nil
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Late"}, duration=5000 })
	world.objs[mob] = gone
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == 1 and fades == before and handles[mob].cast._shown and E.Cast.mobCasts[mob].progress == 1200
		and E.Cast.targetCast.active)
	setTarget(nil)
	unit.CanSelectTarget = function(id) return id ~= mob end
	E.Nameplates.NpReconcile()
	clockMs = clockMs + 350
	E.Nameplates.NpReconcile()
	assert(not projected[mob], "persistent selection loss still removes the plate")
	unit.CanSelectTarget = selectTarget
	E.Nameplates.NpReconcile()
	assert(handles[mob].cast._shown)
	FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	unit.GetMobActionProgress = function() probes = probes+1 end
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == 2 and not handles[mob].cast._shown and not E.Cast.mobCasts[mob],
		"the client has no remaining cast to resume")
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	clockMs = clockMs + 1600
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == 2 and not handles[mob].cast._shown, "no automatic probe after the return window")
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	addObj(mob, { player=true, name="Ally" })
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(projected[mob] and not handles[mob].cast._shown and probes == 2 and not E.Cast.mobCasts[mob],
		"an ally reusing the caster id never inherits its cast")

	-- A START can precede the first attachment. A second spawn of an
	-- already attached id must establish the live action independently.
	FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	addObj(mob, { enemy=true, name="First" })
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	setTarget(mob)
	assert(probes == 2 and handles[mob].cast._shown and E.Cast.targetCast.active,
		"first spawn retains the new mob's early START without a probe")
	addObj(mob, { enemy=true, name="Second" })
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == 3 and not handles[mob].cast._shown and not E.Cast.mobCasts[mob] and not E.Cast.targetCast.active,
		"same-type id reuse after a lost despawn clears the selected target as well as the plate")
	setTarget(nil)
	setTarget(mob)
	assert(not E.Cast.targetCast.active, "retargeting cannot revive a previous mob's action")
	E.Config.profile.npShowCast = false
	FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	unit.GetMobActionProgress = function(id)
		assert(id == mob)
		return { name={ws="Fire"}, duration=2500, progress=100 }
	end
	addObj(mob, { enemy=true, name="Third" })
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(not handles[mob].cast._shown and E.Cast.targetCast.active and E.Cast.targetCast.name == "Fire",
		"the target frame follows the replacement's live action even when plate casts are hidden")
	setTarget(nil)
	FIRE("EVENT_MOB_ACTION_PROGRESS_FINISH", { id=mob })
	E.Nameplates.NpDestroyPlates()
	E.Config.profile, world.units = old, units
	setTarget(target)
	world.objs[mob], world.objs[npc] = nil, nil
	E.Nameplates.ops.attach, E.Nameplates.ops.fadeIn = attach, fade
	object.GetInteractorInfo, unit.GetTitle = interact, title
	unit.CanSelectTarget, unit.GetMobActionProgress = selectTarget, progress
	print("nameplate per-unit layout, interaction marks and cast continuity: passed")
end

-- Cast ownership survives plate filtering, but never transfers to a reused id.
do
	local old, units, target = E.Config.profile, world.units, world.target
	local progress, mob = unit.GetMobActionProgress, 6114
	E.Nameplates.NpDestroyPlates()
	setTarget(nil)
	E.Config.profile, world.units = E.Formatting.DeepCopy(old), { mob }
	local cfg, probes, action = E.Config.profile, 0, nil
	cfg.npShowCast, cfg.npCastRecover, cfg.npTargetFullPlate = true, false, false
	unit.GetMobActionProgress = function(id)
		assert(id == mob)
		probes = probes+1
		return action
	end
	local function start()
		FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Old"}, duration=5000 })
		assert(E.Cast.targetCast.active and E.Cast.targetCast.name == "Old")
	end
	for _, filter in ipairs({"type", "distance", "disabled"}) do
		cfg.nameplatesEnabled, cfg.npEnemyNpcEnabled = filter ~= "disabled", filter ~= "type"
		addObj(mob, { enemy=true, dist=filter == "distance" and 2000 or 3 })
		E.Nameplates.ApplyNameplatesSettings()
		setTarget(mob)
		-- The world list alone can introduce a distant unit on initial load.
		if filter ~= "distance" then FIRE("EVENT_UNITS_CHANGED", { spawned={mob} }) end
		assert(not E.Nameplates.npRoster:Get(mob))
		start()
		local before = probes
		addObj(mob, { enemy=true, dist=3 })
		FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
		assert(probes == before+1 and not E.Cast.targetCast.active and not E.Cast.mobCasts[mob],
			"repeated spawn clears an unseen caster on the target frame: "..filter)
		cfg.nameplatesEnabled, cfg.npEnemyNpcEnabled = true, true
		E.Nameplates.ApplyNameplatesSettings()
		assert(not E.Nameplates.npRoster:Get(mob).h.cast._shown and probes == before+1,
			"restoring the plate cannot revive the old cast: "..filter)
		setTarget(nil)
		FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
	end
	cfg.nameplatesEnabled = false
	E.Nameplates.ApplyNameplatesSettings()
	setTarget(mob)
	local before = probes
	start()
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == before and E.Cast.targetCast.active, "a first hidden spawn retains its early START")
	action = { name={ws="New"}, duration=4000, progress=500 }
	FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
	assert(probes == before+1 and E.Cast.targetCast.active and E.Cast.targetCast.name == "New",
		"a returning hidden target resumes the live action without a plate")
	FIRE("EVENT_AVATAR_ZONE_CHANGED", {})
	assert(not next(E.Nameplates.seenUnits) and not next(E.Nameplates.returningCasters)
		and not E.Cast.mobCasts[mob] and not E.Cast.targetCast.active, "zone change drops cast ownership")
	action = nil
	for _, early in ipairs({false, true}) do
		FIRE("EVENT_AVATAR_ZONE_CHANGED", {})
		if early then start() end
		E.Nameplates.NpReconcile()
		if not early then start() end
		addObj(mob, { enemy=true, dist=3 })
		FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
		assert(not E.Cast.targetCast.active and not E.Cast.mobCasts[mob],
			"disabled from login: periodic sync observes a target even if already casting")
	end
	setTarget(nil)
	E.Config.profile, world.units, unit.GetMobActionProgress = old, units, progress
	world.objs[mob] = nil
	setTarget(target)
	print("hidden caster id reuse, early START and zone cleanup: passed")
end

-- #13: cast and aura events can precede the despawn notification.
do
	local old, units, target = E.Config.profile, world.units, world.target
	E.Nameplates.NpDestroyPlates()
	setTarget(nil)
	local mob, handle, attach = 6112, nil, E.Nameplates.ops.attach
	E.Nameplates.ops.attach = function(h,id) handle=h; return attach(h,id) end
	E.Config.profile, world.units = E.Formatting.DeepCopy(old), { mob }
	E.Config.profile.nameplatesEnabled, E.Config.profile.npShowCast, E.Config.profile.npShowDebuffs = true, true, true
	E.Config.profile.npCastTimer = true
	local function start()
		FIRE("EVENT_MOB_ACTION_PROGRESS_START", { id=mob, name={ws="Frost"}, duration=5000 })
	end
	for _, events in ipairs({false, true}) do
		for _, scale in ipairs({1.2, 1}) do
			E.Config.profile.npAuraEvents, E.Config.profile.npCastScale = events, scale
			addObj(mob, { enemy=true, dist=3 })
			local buff = addBuff(mob, { positive=false, caster=AVATAR })
			E.Nameplates.ApplyNameplatesSettings()
			assert(handle.debuffs[1].w._shown)
			setTarget(mob)
			local width = handle.fullW
			FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId=mob, buffId=buff })
			world.objs[mob] = nil
			start()
			E.Nameplates.NpDrainAuras(common.GetAbsTimeMs())
			assert(not E.Cast.mobCasts[mob] and not E.Cast.targetCast.active and not handle.cast._shown and handle.fullW == width,
				"late START neither paints the missing unit nor seeds the next cast")
			FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
			setTarget(nil)
			start()
			addObj(mob, { enemy=true, noBuffManager=true })
			FIRE("EVENT_UNITS_CHANGED", { spawned={mob} })
			E.Nameplates.NpReconcile()
			assert(not E.Cast.mobCasts[mob] and not handle.cast._shown and not handle.debuffs[1].w._shown,
				"an enemy reusing the id has no stale cast or debuffs")
			width = handle.fullW
			start()
			assert(handle.cast._shown and E.Cast.mobCasts[mob] and (handle.fullW > width) == (scale > 1),
				"a live mob without a buff manager can still cast")
			local snapshot, scaled = E.Cast.mobCasts[mob], handle.fullW
			world.objs[mob] = nil
			FIRE("EVENT_MOB_ACTION_PROGRESS_FREEZE", { id=mob, progress=1200 })
			assert(not E.Cast.mobCasts[mob] and not snapshot.frozen and not handle.castData.frozen,
				"late FREEZE never rewrites the snapshot or the visible cast")
			FIRE("EVENT_MOB_ACTION_PROGRESS_FINISH", { id=mob })
			assert(not handle.cast._shown and handle.fullW == scaled, "late FINISH hides without rescaling")
			FIRE("EVENT_UNITS_CHANGED", { despawned={mob} })
			world.buffs[buff] = nil
		end
	end
	E.Nameplates.NpDestroyPlates()
	E.Config.profile, world.units, E.Nameplates.ops.attach = old, units, attach
	setTarget(target)
	print("nameplate late casts, missing buff manager and reused ids: passed")
end

do
	local old, units, target = E.Config.profile, world.units, world.target
	local class, getVar = world.objs[AVATAR].class, avatar.GetVariableInfo
	local mob, vars, reads = 6113, {}, 0
	E.Nameplates.NpDestroyPlates()
	setTarget(nil)
	E.Config.profile, world.units = E.Formatting.DeepCopy(old), { mob }
	E.Config.profile.nameplatesEnabled, E.Config.profile.npClassResources = true, true
	world.objs[AVATAR].class = "BARD"
	avatar.GetVariableInfo = function(alias) reads=reads+1; return vars[alias] end
	E.ClassBar.RefreshClassBarOnAvatarCreated()
	addObj(mob, { enemy=true, dist=4 })
	E.Nameplates.ApplyNameplatesSettings()
	setTarget(mob)
	local h = E.Nameplates.npRoster:Get(mob).h
	reads = 0
	vars.Drive = { id=3001, value=3, maxValue=5 }
	FIRE("EVENT_VARIABLE_ADDED", { sysName="Drive", id=3001 })
	assert(reads == 1 and E.ClassBar.NpClassResource() == "3/5" and E.ClassBar.wtClassBar._shown
		and h.extras.ClassResource.w._shown and h.extras.ClassResource.text == "3/5", "Drive appears on ADDED")
	FIRE("EVENT_VARIABLE_VALUE_CHANGED", { sysName="Drive", id=3001, delta=1 })
	assert(reads == 2 and E.ClassBar.NpClassResource() == "3/5" and h.extras.ClassResource.text == "3/5")
	FIRE("EVENT_VARIABLE_ADDED", { sysName="QuestCounter", id=3002 })
	FIRE("EVENT_VARIABLE_ADDED", { sysName="PriestFaith", id=3003 })
	FIRE("EVENT_VARIABLE_REMOVED", { id=3002 })
	assert(reads == 2, "unrelated variables never re-read class resources")
	vars.Drive = nil
	FIRE("EVENT_VARIABLE_REMOVED", { id=3001 })
	assert(reads == 3 and not E.ClassBar.NpClassResource() and not E.ClassBar.wtClassBar._shown
		and not h.extras.ClassResource.w._shown, "id-only REMOVED clears both Drive displays")
	world.objs[AVATAR].class = "PRIEST"
	vars.PriestFaith, vars.PriestZeal = { id=3003, value=1, maxValue=3 }, { id=3004, value=2, maxValue=5 }
	E.ClassBar.RefreshClassBarOnAvatarCreated()
	assert(E.ClassBar.NpClassResource() == "7/15")
	vars.PriestFaith = nil
	FIRE("EVENT_VARIABLE_REMOVED", { id=3003 })
	assert(E.ClassBar.NpClassResource() == "6/15", "removing a priest source refreshes the synthetic counter")
	E.Nameplates.NpDestroyPlates()
	E.Config.profile, world.units, world.objs[mob] = old, units, nil
	world.objs[AVATAR].class, avatar.GetVariableInfo = class, getVar
	E.ClassBar.RefreshClassBarOnAvatarCreated()
	setTarget(target)
	print("class resource variable lifecycle and filtering: passed")
end

assert(loadfile("tests/perf/class_panels.lua"))(world.objs[AVATAR], newWidget, child, platesForm, function(runCheck)
	resetCounters()
	counting = true
	runCheck()
	counting = false
	return WC
end)

do
	-- Keep the druid active through the unload test below.
	local event = "EVENT_OBJECT_MANA_CHANGED"
	local kind, pool, reads = 0, nil, 0
	MANA_TYPE_MANA = 0
	object.GetManaType = function() return kind end
	object.GetManaInfo = function(id)
		assert(id == AVATAR)
		reads = reads + 1
		return pool
	end
	setTarget(nil)
	world.objs[AVATAR].class = "DRUID"
	E.ClassBar.RefreshClassBarOnAvatarCreated()
	assert(not E.ClassBar.wtClassBar._shown and peOn[event .. "|" .. AVATAR] == 1)
	local function update(value, limit, expected)
		pool = { value = value, limit = limit }
		FIRE(event, { id = AVATAR })
		assert(E.ClassBar.wtClassBar._shown == (expected ~= nil) and E.ClassBar.NpClassResource() == expected)
	end
	update(nil, 100)
	update(50, 0)
	kind = 2
	update(0, 100)
	kind = 0
	update(0, 100, "0/100")
	local start, created = reads, widgetSeq
	update(50, 100, "50/100")
	update(50, 200, "50/200")
	update(200, 200, "200/200")
	FIRE(event, { id = 8888 })
	FIRE("EVENT_VARIABLE_VALUE_CHANGED", { sysName = "Drive" })
	assert(reads == start + 3 and widgetSeq == created, "one read per mana update, no rebuild")
	E.TestMode.MuiTestCommand("class", "MAGE")
	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = true })
	pool = {value=150, limit=200}
	FIRE(event, { id = AVATAR })
	FIRE("EVENT_INTERFACE_TOGGLE", { toggleTarget = ENUM_InterfaceToggle_Target_All, hide = false })
	assert(E.ClassBar.displayClass == "MAGE" and E.ClassBar.NpClassResource() == "150/200",
		"showing the interface updates real mana during another class preview")
	E.TestMode.MuiTestStop()
	print("druid mana, missing data, zero, limit changes and stable widgets: passed")
end

do
	local setups, setup = 0, E.Group.Setup
	E.Group.Setup = function(self) setups = setups + 1; setup(self) end
	local listeners = #regs
	E:Init()
	E:Register()
	FIRE("EVENT_AVATAR_CREATED", {})
	FIRE("EVENT_AVATAR_CREATED", {})
	assert(setups == 2 and #regs == listeners, "exactly one setup per entry, no duplicate registrations")
	assert(next(peOn) and frameHandler and reactions.mui_menu_btn)
	local late = 0
	E.Group:ScheduleTimer(function() late = late + 1 end, 0.1)
	E.Bags:Delay(5, function() late = late + 1 end)
	E.Config:ApplyChanges({ "bagsSlotSize" })
	FIRE("EVENT_GROUP_CHANGED", {})
	local shutdown = { name = "ModernUI", state = ADDON_STATE_UNLOADING }
	FIRE("EVENT_ADDON_LOAD_STATE_CHANGED", { name = "Other", state = shutdown.state })
	assert(not E.stopped)
	E.Config.profile.useStockPlayer = true
	local mount = child(platesForm, "Mount")
	mount:Show(false)
	E.Config.profile.useStockMount = false
	local mana = E.Stock:Child(platesForm, "Avatar/Bars/Mana")
	mana:Show(true)
	E.Stock.ApplyStockPlates()
	assert(not mana._shown and mana._notifications == 1)
	FIRE("EVENT_ADDON_LOAD_STATE_CHANGED", shutdown)
	assert(mana._shown and mana._notifications == 0, "return class resources on unload")
	assert(not mount._shown and not stockStates.Raid and stockStates.Castbar and stockStates.Minimap,
		"unload restores only widgets and addons switched off by ModernUI")
	for _, name in ipairs({ "Party", "Target", "TargetsTarget" }) do
		assert(child(platesForm, name)._notifications == 0, "release the stock " .. name .. " visibility subscription")
	end
	assert(not E.Config.BuildProfiles.Ready() and E.Config.BuildProfiles.active == nil)
	assert(E.stopped and not E.Config.pendingRef and not frameHandler and not next(peOn))
	assert(not next(E.Nameplates.seenUnits) and not next(E.Nameplates.returningCasters) and not next(E.Cast.mobCasts))
	for name in pairs(reactions) do assert(not name:match("^mui_"), name) end
	for _, r in ipairs(regs) do
		assert(r.e ~= "EVENT_TALENTS_CHANGED" and r.e ~= "EVENT_AVATAR_UNLOCKS_CHANGED")
		assert(r.e ~= "EVENT_GROUP_CHANGED" and r.e ~= "EVENT_UNIT_LEVEL_CHANGED" and r.e ~= "EVENT_UNITS_CHANGED"
			and r.h ~= E.Group.OnGroupRaidDndPick and r.h ~= E.Stock.OnAddonLoadStateChanged, r.e)
	end
	E.Group.RefreshParty = function() late = late + 1 end
	E.Config.ApplyAllRefresh = function() late = late + 1 end
	E.Config.muiData.callbacks:Fire("OnProfileChanged", E.Config.muiData, "Default")
	E:Shutdown()
	run(5000, 16)
	assert(late == 0 and not next(peOn) and not frameHandler)
	print("re-entry, unload, timer and personal event cleanup: passed")
end

local function top(t, n)
	local list = {}
	for k, v in pairs(t) do list[#list + 1] = { k, v } end
	table.sort(list, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
	local out = {}
	for i = 1, math.min(n, #list) do out[i] = list[i][1] .. "=" .. list[i][2] end
	return table.concat(out, " ")
end

-- Upper bounds, exact at the phase that set them: any increase fails, and an
-- optimisation lowers the number in the same commit. Allocation (KB) is
-- reported, not budgeted — it drifts a few KB between runs.
--   engine / widget   engine API calls / widget method calls
--   delivered         events the engine had to hand to our Lua
--   frameMax          calls inside the heaviest single frame-handler run
--   windowMax         calls in the heaviest frame window (its events + handler)
--   recoveries        CallbackHandler recovery calls scheduled via DelayedCall
-- History, engine + widget calls (and the heaviest window):
--   Ф0  baseline (8c3d067)   S2 144806 (696)  S3 896915 (1875)  S3h 273931  S7 629507  S8 70484
--   Ф1a own role per frame   S2 110486 (553)  S3 769115 (1023)  S3h 244681  S7 537917  S8 59834
--   Ф1b mana: target only    S2  88891        S3 531074 (981)   S3h 167064  S7 367443  S8 40019
--       hidden auras skipped S9 41796 -> 22476 (added with Ф1b)
--   Ф2a buff slot placement  S2  60274 (393)  S3 350110 (653)   S3h 110488  S7 238931  S8 25672
--       and text-show caches S1 7279 -> 6479, frameMax S3 393 -> 297
--   model: everyone carries an aspect (GroupSlot's fast path now hits, as in the
--       client) — a test change, not a code one:
--                            S2  60270 (393)  S3 268596 (575)   S3h  83284  S7 180276  S8 18868
--   Ф1c health events repaint S2  45270 (359)  S3 192036 (460)   S3h  60904  S7 125408  S8 12488
--       the HP part only
--   Ф1d coalescing (a delayed S7 110491 (window 7179 -> 1413)  S8 2510 (11825 -> 1537)
--       flush a frame later) frameMax S7 351 -> 361, S8 343 -> 389: the 500 ms block finds
--                            more to redo when repaints wait; both stay under Ф0 (447, 441)
--   Ф1e one existence check  S1   5189 (7279 at Ф0)  S2 39605  S3 164628  S3h 51854  S7 96555
--       per HP paint, one clock read per frame
--   Ф3a target change repaints S5 9678 -> 9136 (window 379 -> 333), S2 39147, S3 163878
--       once; PvP squares once per tick
--   Ф3b one periodic slice   frameMax S3 285 -> 129, S2 332 -> 190, S7 349 -> 171, S8 377 -> 136
--       per frame            totals ~flat; S2 +81 and S5 +144 calls (player and target now
--                            paint on different frames, so the per-frame class memo is not
--                            shared), S6 window 446 -> 472
--   Ф3c group slot Show only widget S3 42964 -> 38704, S3h 13274 -> 11864, S7 25437 -> 22911
--       on a change
--   Ф4a reconcile reuses type S4 engine 38889 -> 23813, window 1049 -> 657
--       and distance, target change on a plated unit: no reconcile
--   Ф4b plate HP text and    S4 widget 14099 -> 11140
--       cutaway: Show / colour only on a change
--   Ф5a panel hides through   S6 widget 1771 -> 1498, window 448 -> 434 (524b049 + one
--       the slot memory; one  roster sweep; the party panel is hidden in a raid, so the
--       refreshParty per sweep second refreshParty was cheap here)
--   Ф2b buff lists decoded   engine S3 120729 -> 76497 (-37%), S2 27517 -> 19229,
--       in one batch call     S1 3634 -> 2874, S7 66250 -> 40868; frameMax S3 129 -> 108
--       (GetBuffsInfo, checked in game with /mui perf buffs)
--   Ф3d buff icon tint set    widget S3 38704 -> 33868 (-12.5%), S7 22898 -> 19510,
--       only when it differs  S3h 11864 -> 10162
--   Ф5b minimap: zone label   S1 4429 -> 4083 (engine 2874 -> 2706, widget 1555 -> 1377),
--       on zone events + 1 Hz, S3 110365 -> 108280
--       footer on a change
--   client 18.0: the target  S5 engine 4418 -> 4438 (+2 per target change: 10 changes),
--       frame claims mana    S4 21759 -> 21779, S2 +2, S3 +1, S3h +4; windowMax S2/S3h/S5
--       per unit (Enable/     +1..+2 (the claim moves inside the target-change window)
--       DisablePersonalEvent)
--   client 18.0: buffCasterId S2 engine 18708 -> 18825, frameMax 176 -> 181, windowMax
--       asks GetBuffProducer  252 -> 257: the mob's debuffs here carry no casterId (the
--       when casterId is nil  mock leaves it unset), so the Mine filters ask the fallback;
--                             live debuffs normally name their caster
--   Target type fixture: IsUnit now returns true for simulated units. The
--   target-change scenarios exercise the full LibGS eligibility checks.
-- AOUIEditor profile, 2026-12-12: reuse frame time and unchanged labels,
-- write only changed geometry. S3 widgets 32103 -> 26413, S13 calls 7185 -> 4561.
-- LibAce 2.2.0, shared frame time and stationary range samples.
-- See docs/REVIEW-LIBACE-2.2.0.md for all three measurement runs.
-- LibAce 2.2.2 removes idle avatar probes and single-listener recovery.
-- Count recovery separately to preserve all five original metrics.
-- Aura-only unit updates, bounded row selection and shared timer/HP labels.
-- Compared with 3.23.0: S2 calls 23997 -> 17729, S3 80544 -> 70753,
-- S4 26823 -> 24447. The event delivery count stays unchanged.
local BUDGET = {
	S1  = { engine =    971, widget =    957, delivered =    20, frameMax =  64, windowMax =    64, recoveries =  0 },
	S2  = { engine =   9629, widget =   8100, delivered =   696, frameMax = 151, windowMax =   217, recoveries =  2 },
	S3  = { engine =  46393, widget =  24360, delivered = 13562, frameMax =  88, windowMax =   129, recoveries =  1 },
	-- Hiding the old aura holder immediately costs one call in the target-change window.
	S3h = { engine =  14816, widget =   7044, delivered =  4384, frameMax = 108, windowMax =   181, recoveries =  2 },
	S5  = { engine =   2352, widget =   2383, delivered =    42, frameMax = 116, windowMax =   187, recoveries = 11 },
	S6  = { engine =   3645, widget =    970, delivered =   110, frameMax =  81, windowMax =   167, recoveries =  0 },
	-- The queue now delivers the tail of each backlog. S7's heaviest window
	-- drops from 742 to 715 calls even with the additional repaints.
	S7  = { engine =  26997, widget =  14120, delivered =  9719, frameMax = 119, windowMax =   606, recoveries =  0 },
	S8  = { engine =    664, widget =    542, delivered =  1133, frameMax =  97, windowMax =   611, recoveries =  0 },
	S9  = { engine =   3396, widget =   2816, delivered =   500, frameMax =  89, windowMax =   110, recoveries =  0 },
	-- S4 added at 2d55c5c (its baseline: nameplate work untouched so far).
	-- widget 10722 -> 10760: the layout of a plate now places the HP text too
	-- (to the right of the bar, the name line is the name's) - two calls per
	-- layout pass, none per tick.
	S4  = { engine =  15924, widget =   8523, delivered =   160, frameMax =  84, windowMax =   557, recoveries = 10 },
	-- The 18.0 slot snapshot reduces engine calls from 11602 to 10678.
	-- The heaviest window still creates and paints the opening's first cells.
	S10 = { engine =   9140, widget =   9517, delivered =   894, frameMax =  67, windowMax =  4303, recoveries =  0 },
	S11 = { engine =   1347, widget =    733, delivered =    20, frameMax =  31, windowMax =    31, recoveries =  0 },
	S13 = { engine =   1163, widget =   2723, delivered =    20, frameMax =  27, windowMax =    41, recoveries =  0 },
	S12 = { engine =   9950, widget =   2692, delivered =  2190, frameMax =  86, windowMax =   176, recoveries =  0 },
}
local METRICS = { "engine", "widget", "delivered", "frameMax", "windowMax", "recoveries" }

-- PERF_VERBOSE groups engine and widget calls by the path under Scripts.
-- The 60-plate scene exercises both Auras.lua files in one sample.
for _, r in ipairs(results) do
	if r.name:match("^S4 ") then
		assert(r.byMod["Shared/Auras"] and r.byMod["Modules/Nameplates/Auras"] and not r.byMod.Auras,
			"PERF_VERBOSE must distinguish same-named modules")
	end
end

local verbose = os.getenv("PERF_VERBOSE") == "1"
local fails, checks = 0, 0
for _, r in ipairs(results) do
	local perEvent = r.delivered > 0 and (r.engine + r.widget) / r.delivered or 0
	print(string.format("%s\n    engine %d  widget %d  delivered %d  (%.1f calls/event)  frameMax %d  windowMax %d  recoveries %d  %d KB",
		r.name, r.engine, r.widget, r.delivered, perEvent, r.frameMax, r.windowMax, r.recoveries, r.kb))
	local b = BUDGET[r.name:match("^(S%w+)")]
	if not b then
		fails = fails + 1
		print("    FAIL no budget for this scenario")
	else
		for _, m in ipairs(METRICS) do
			checks = checks + 1
			if r[m] > b[m] then
				fails = fails + 1
				print(string.format("    FAIL %s %d > budget %d", m, r[m], b[m]))
			elseif r[m] < b[m] then
				print(string.format("    note %s %d < budget %d (lower the budget)", m, r[m], b[m]))
			end
		end
	end
	if verbose then
		print("    modules: " .. top(r.byMod, 10))
		print("    heaviest window: " .. top(r.winMaxMods, 8))
		print("    engine:  " .. top(r.EC, 10))
		print("    widget:  " .. top(r.WC, 10))
	end
end

print(string.format("\nperf: %d checks, %d over budget", checks, fails))
os.exit(fails == 0 and 0 or 1)

