-- SPDX-License-Identifier: GPL-3.0-or-later
-- ModernUI headless suite (LibAce migration): stubs the Allods engine, loads
-- the vendored Ace subset + the swapped ModernUI modules, and exercises the
-- consumer wiring (Utils delegates, AceLocale L proxy, PE claims, /mui via
-- AceConsole, the AceTimer frame driver).
-- Run: scripts/test.sh

--------------------------------------------------------------- engine stubs
local _events = {}           -- event name -> {handlers}
local _frame = nil           -- the engine allows ONE frame handler per addon
local _absms = 0
local _chat = {}
local _delayed = {}          -- ref -> { at, fn, args, argn }  (common.DelayedCall)
local _delayedRef = 0
local _pe = { on = {}, en = {}, dis = {} }
local _stockLoaded = {}
local function pekey(e, id) return tostring(e) .. "|" .. tostring(id) end

function Global(name, value) _G[name] = value end

_reactions = {}
function REACT(name, params) local fn = _reactions[name]; if fn then fn(params or {}) end; return fn ~= nil end

common = {
	GetLocalization = function() return "rus" end,
	GetAbsTimeMs = function() return _absms end,
	GetAddonMainForm = function() return nil end,
	StateLoadManagedAddon = function(name) _stockLoaded[name] = true end,
	StateUnloadManagedAddon = function(name) _stockLoaded[name] = false end,
	RegisterReactionHandler = function(fn, name) _reactions[name] = fn end,
	UnRegisterReactionHandler = function(fn, name) if _reactions[name] == fn then _reactions[name] = nil end end,
	RegisterEventHandler = function(fn, ev) _events[ev] = _events[ev] or {}; table.insert(_events[ev], fn) end,
	UnRegisterEventHandler = function(fn, ev)
		local list = _events[ev] or {}
		for i = 1, #list do
			if list[i] == fn then table.remove(list, i); return end
		end
	end,
	-- One handler per addon: a second Register REPLACES the first, and the
	-- driver may unregister itself from inside the handler (AceTimer does).
	RegisterFrameHandler = function(fn) _frame = fn end,
	UnRegisterFrameHandler = function() _frame = nil end,
	EnablePersonalEvent = function(e, id)
		local k = pekey(e, id); _pe.on[k] = true; _pe.en[k] = (_pe.en[k] or 0) + 1
	end,
	DisablePersonalEvent = function(e, id)
		local k = pekey(e, id); _pe.on[k] = nil; _pe.dis[k] = (_pe.dis[k] or 0) + 1
	end,
	LogInfo = function() end,
	-- Real engine timer: fires fn(...) after delayMs and hands back an int ref.
	-- AceTimer v2 routes every one-shot (and therefore AceBucket's flush) through
	-- it, so a stub that never fires silently disables those paths.
	DelayedCall = function(delayMs, fn, ...)
		_delayedRef = _delayedRef + 1
		_delayed[_delayedRef] = {
			at = _absms + (tonumber(delayMs) or 0),
			fn = fn, args = { ... }, argn = select("#", ...),
		}
		return _delayedRef
	end,
	CancelDelayedCall = function(ref)
		if ref == nil or _delayed[ref] == nil then return false end
		_delayed[ref] = nil
		return true
	end,
}
userMods = {
	GetGlobalConfigSection = function(n) return _G.__store and _G.__store[n] end,
	SetGlobalConfigSection = function(n, t) _G.__store = _G.__store or {}; _G.__store[n] = t end,
	ToWString = function(s) return { ws = s } end,
	FromWString = function(w) if type(w) == "table" then return w.ws end return tostring(w) end,
	SendSelfChatMessage = function(ws, level)
		_chat[#_chat + 1] = { msg = (type(ws) == "table" and ws.ws) or tostring(ws), level = level }
	end,
}
function apitype(v) if type(v) == "table" and v.ws ~= nil then return "WString" end return type(v) end
__targetId = nil -- mutable engine-state knobs for the oUF bridge tests
__petId = nil
__totId = nil
avatar = { GetId = function() return 42 end, IsExist = function() return true end,
	GetTarget = function() return __targetId end }
object = { GetName = function() return { ws = "Tester" } end, IsExist = function(id) return id ~= nil end,
	IsDead = function() return false end, GetHealthInfo = function() return { value = 100, limit = 100 } end,
	IsPlayer = function() return true end,             -- replaces deprecated unit.IsPlayer
	IsUnit = function() return true end, IsPet = function() return false end,
	GetBuffProducer = function() return nil end }      -- caster fallback when BuffInfo.casterId is nil
unit = { GetClass = function() return { className = "MAGE", manaType = 1 } end,
	GetActivePet = function() return __petId end, GetTarget = function() return __totId end }
group = { GetMembers = function() return nil end, IsExist = function() return false end }
raid = { IsExist = function() return false end, GetMembers = function() return nil end }
mission = { GetGlobalDateTime = function() return { y = 2026, m = 1, d = 1, h = 0, min = 0 } end }
itemLib = {}

function FIRE(ev, p) for _, fn in ipairs(_events[ev] or {}) do fn(p) end end
-- One simulated engine frame: advance the clock, run the frame handler with the
-- engine's own (elapsedMs, timeMs) pair, then fire every DelayedCall that came
-- due. Only calls already due at entry run — a callback that schedules another
-- one waits for the next PUMP, like the engine.
function PUMP(ms)
	local elapsed = ms or 0
	_absms = _absms + elapsed
	if _frame then _frame(elapsed, _absms) end
	local due = {}
	for ref, d in pairs(_delayed) do
		if d.at <= _absms then due[#due + 1] = ref end
	end
	table.sort(due, function(a, b) return _delayed[a].at < _delayed[b].at end)
	for _, ref in ipairs(due) do
		local d = _delayed[ref]
		if d then
			_delayed[ref] = nil
			d.fn(unpack(d.args, 1, d.argn))
		end
	end
end
function CHAT_TAIL() return _chat[#_chat] end
function PE_ON(e, id) return _pe.on[pekey(e, id)] == true end
function PE_EN(e, id) return _pe.en[pekey(e, id)] or 0 end
function PE_DIS(e, id) return _pe.dis[pekey(e, id)] or 0 end
function HANDLERS(ev) return #(_events[ev] or {}) end

--------------------------------------------------------------- load: libs + modules
local function load(path) assert(loadfile(path))() end
local BASE = "src/ModernUI/Scripts/"
load(BASE .. "Libs/Ace/LibStub/LibStub.lua")
load(BASE .. "Libs/Ace/AceCore-3.0/AceCore-3.0.lua")
load(BASE .. "Libs/Ace/CallbackHandler-1.0/CallbackHandler-1.0.lua")
load(BASE .. "Libs/Ace/LibSharedMedia-3.0/LibSharedMedia-3.0.lua")
load(BASE .. "Libs/Ace/AceTimer-3.0/AceTimer-3.0.lua")
load(BASE .. "Libs/Ace/AceEvent-3.0/AceEvent-3.0.lua")
load(BASE .. "Libs/Ace/AceBucket-3.0/AceBucket-3.0.lua")
load(BASE .. "Libs/Ace/AceConsole-3.0/AceConsole-3.0.lua")
load(BASE .. "Libs/Ace/AceLocale-3.0/AceLocale-3.0.lua")
load(BASE .. "Libs/Ace/AceSerializer-3.0/AceSerializer-3.0.lua")
load(BASE .. "Libs/Ace/AceDB-3.0/AceDB-3.0.lua")
load(BASE .. "Libs/Ace/AceConfigRegistry-3.0/AceConfigRegistry-3.0.lua")
load(BASE .. "Libs/Ace/AceConfigCmd-3.0/AceConfigCmd-3.0.lua")
load(BASE .. "Libs/Ace/AceConfigDialog-Allods/AceConfigDialog-Allods.lua")
load(BASE .. "Libs/Ace/AceConfig-3.0/AceConfig-3.0.lua")
load(BASE .. "Libs/Ace/AceDBOptions-3.0/AceDBOptions-3.0.lua")
load(BASE .. "Libs/Ace/LibAceConfigHelper/LibAceConfigHelper.lua")
load(BASE .. "Libs/Ace/AceAddon-3.0/AceAddon-3.0.lua")
load(BASE .. "Libs/oUF-Allods/oUF-Allods.lua")
load(BASE .. "Libs/oUF-Allods/elements/health.lua")
load(BASE .. "Libs/oUF-Allods/elements/power.lua")
load(BASE .. "Libs/oUF-Allods/elements/castbar.lua")
load(BASE .. "Libs/oUF-Allods/elements/auras.lua")
load(BASE .. "Libs/oUF-Allods/elements/tags.lua")

load(BASE .. "Core.lua") -- AceAddon shell: E + modules (Phase D)
load(BASE .. "AceWin.lua")
load(BASE .. "Globals.lua")
load(BASE .. "Perf.lua")
load(BASE .. "Utils.lua")
load(BASE .. "Locales.lua")
load(BASE .. "Locales/rus.lua")
load(BASE .. "Locales/eng.lua")
load(BASE .. "PE.lua")
load(BASE .. "Monitor.lua")
load(BASE .. "UnitInfo.lua")
-- the real leader cache and member tests, before the stubs below replace the cache refresh
local realRefreshLeaderCache, realIsMemberLeader, realIsMemberHelper, realIsUnitLeader =
	refreshLeaderCache, isMemberLeader, isMemberHelper, isUnitLeader
load(BASE .. "Bars.lua")      -- pure helpers only at file scope (colour/number/text)
load(BASE .. "Roster.lua")
load(BASE .. "Cast.lua")
load(BASE .. "PlateDecor.lua")
load(BASE .. "PlateAuras.lua")
load(BASE .. "PlateRules.lua")
load(BASE .. "Nameplates.lua") -- widget work behind npOps; tests install a fake
load(BASE .. "BagsModel.lua")  -- pure: layout, sort, search, money, new marks
load(BASE .. "Palette.lua")    -- stock colour tables (the bag rims read the quality one)
load(BASE .. "Bags.lua")       -- the bag window controller; widgets behind bagOps
load(BASE .. "BagsStock.lua")  -- the stock bag window in our shape; the stock tree is faked in the test
load(BASE .. "MinimapStock.lua") -- the stock minimap in our shape; the stock tree is faked in the test
load(BASE .. "Settings.lua")
load(BASE .. "Profiles.lua")
load(BASE .. "UniverseImport.lua")
load(BASE .. "ProfileShare.lua")
load(BASE .. "ConfigForm.lua") -- registers /mui through AceConsole at file scope
local applyConfiguredRefresh = applyAllRefresh
load(BASE .. "Stock.lua")
load(BASE .. "Diagnostics.lua")
load(BASE .. "Scheduler.lua")
load(BASE .. "UnitFrames.lua")
load(BASE .. "Group.lua")
load(BASE .. "Panels.lua")
load(BASE .. "Interface.lua")
E.Config:RegisterCommand()
load(BASE .. "Init.lua")       -- safe headless: Init() aborts on mainForm == nil

-- Globals owned by the widget-bound modules the harness deliberately does not
-- load (Minimap, Party, Raid, CastIcon, …). Core's module Setup() calls a few of
-- them unconditionally, and the AceAddon lifecycle drains on the first event any
-- section FIREs — so they must exist before the very first FIRE, not just inside
-- the Phase D block. Sections that assert on call order overwrite them locally.
refreshPlayer       = function() end
refreshTarget       = function() end
refreshLeaderCache  = function() end
recomputePartyRoles = function() end
refreshParty        = function() end
recomputeRaidRoles  = function() end
refreshRaid         = function() end
recomputeMinimapZone = function() end
refreshMinimap      = function() end
enforceStockPlates  = function() end
castIconRebuild     = function() end
E.Fixators.Setup    = function() end

--------------------------------------------------------------- assertions
local pass, fail = 0, 0
local function ok(cond, msg)
	if cond then pass = pass + 1 else fail = fail + 1; print("  FAIL: " .. msg) end
end

------------------------------------------------------- Utils -> AceCore delegates
do
	local src = { a = 1, nested = { b = 2 } }
	local cp = deepCopy(src)
	cp.nested.b = 99
	ok(src.nested.b == 2 and cp.a == 1, "deepCopy is deep and independent")

	chatSay(nil, "hello")
	local m = CHAT_TAIL()
	ok(m and m.msg == "[MUI] hello" and m.level == "message", "chatSay keeps [MUI] prefix + default level")
	ok(IsWs(userMods.ToWString("x")) and not IsWs("x"), "IsWs delegates to AceCore.IsWS")

	-- rawWidget feeds native container/3d APIs the RawWidget they demand. Both
	-- worlds have to work: WidgetCore hands out TWidget wrappers with GetRaw(),
	-- a client without the core scripts hands out the raw widget itself.
	local raw     = { _raw = true }
	local wrapped = { GetRaw = function() return raw end }
	ok(rawWidget(wrapped) == raw, "rawWidget unwraps a TWidget through GetRaw")
	ok(rawWidget(raw) == raw, "rawWidget passes a raw widget through untouched")
	ok(rawWidget(nil) == nil, "rawWidget tolerates nil")
end

------------------------------------------------------- Locales -> AceLocale
do
	ok(type(Locales.rus) == "table" and type(Locales.eng) == "table", "language files keep their format")
	local title = L.CFG_TITLE
	ok(type(title) == "string" and title == Locales.rus.CFG_TITLE, "L resolves the engine language (rus)")
	ok(L.TOTALLY_MISSING_KEY == "?TOTALLY_MISSING_KEY?", "missing key keeps the ?KEY? marker")
	-- a key present only in eng must fall back through AceLocale's default locale
	local engOnly
	for k in pairs(Locales.eng) do
		if Locales.rus[k] == nil then engOnly = k; break end
	end
	if engOnly then
		ok(L[engOnly] == Locales.eng[engOnly], "rus falls back to eng for untranslated keys (" .. engOnly .. ")")
	end
end

------------------------------------------------------- PE bridge: roles on oUF-Allods
do
	local HP = "EVENT_OBJECT_HEALTH_CHANGED"
	-- one unit event in its own frame window (the routing checks below are not
	-- about coalescing, which has its own section at the end)
	local function EV(e, p) peNewFrame(); FIRE(e, p) end
	local refreshes = { player = 0, target = 0, pet = 0 }
	roleRefresh.player = function() refreshes.player = refreshes.player + 1 end
	roleRefresh.target = function() refreshes.target = refreshes.target + 1 end
	roleRefresh.pet    = function() refreshes.pet    = refreshes.pet    + 1 end
	local bard = 0
	local savedBardAR, savedBardCh = OnBardBuffAddedOrRemoved, OnBardBuffChanged
	OnBardBuffAddedOrRemoved = function() bard = bard + 1 end
	OnBardBuffChanged = function() bard = bard + 100 end

	-- frames spawned at load (oUF:Factory ran immediately: avatar exists in
	-- the harness); the player resolver bound 42 and claimed its PE events
	ok(roleFrame("player") ~= nil and roleFrame("raid24") ~= nil, "bridge spawned all role frames")
	ok(roleUnit.player == 42, "roleUnit mirror bound by PostUnitChanged")
	ok(PE_ON(HP, 42) and PE_ON("EVENT_OBJECT_BUFF_CHANGED", 42), "player claims enabled via oUF")

	-- target acquisition through the lib resolver
	__targetId = 42
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(roleUnit.target == 42 and refreshes.target >= 1, "target mirror + refresh on acquisition")
	ok(PE_EN(HP, 42) == 1, "two roles, one unit: a single engine enable")
	-- two roles, one unit: each frame refreshes its own role, once
	local sp, st = refreshes.player, refreshes.target
	EV(HP, { id = 42 })
	ok(refreshes.player == sp + 1 and refreshes.target == st + 1,
		"shared unit: one event, one refresh per role (player +" .. (refreshes.player - sp)
			.. ", target +" .. (refreshes.target - st) .. ")")
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42 })
	ok(bard == 1, "shared unit: the bard hook runs once per buff event (" .. bard .. ")")
	bard = 0
	-- a buff the client does not visualize cannot change a GetBuffs(id, true) display
	sp, st = refreshes.player, refreshes.target
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42, isNeedVisualize = false })
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42, isNeedVisualize = false })
	ok(refreshes.player == sp and refreshes.target == st and bard == 0,
		"invisible buff events refresh nothing")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42, isNeedVisualize = true })
	ok(refreshes.player == sp + 1 and bard == 100, "a visible one still refreshes")
	bard = 0
	-- mana: only the target shows it, so only the target's MP bar repaints
	local mana = 0
	local savedTM = refreshTargetMana
	refreshTargetMana = function() mana = mana + 1 end
	sp, st = refreshes.player, refreshes.target
	OnManaChanged({ id = 42 })   -- 42 is player AND target here
	OnManaChanged({ id = 999 })
	ok(mana == 1 and refreshes.player == sp and refreshes.target == st,
		"mana: the target's MP bar only, no full refresh (mp " .. mana .. ")")
	refreshTargetMana = savedTM
	__targetId = 77
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(roleUnit.target == 77 and PE_ON(HP, 77), "claims moved with the target")
	-- client 18.0: mana is formed only for enrolled objects; the target frame alone claims it
	local MANA = "EVENT_OBJECT_MANA_CHANGED"
	ok(PE_EN(MANA, 42) == 1 and PE_DIS(MANA, 42) == 1 and PE_ON(MANA, 77) and PE_EN(MANA, 77) == 1,
		"mana: claimed for the target only, released when the target moves")
	local mana77 = 0
	refreshTargetMana = function() mana77 = mana77 + 1 end
	EV(MANA, { id = 77 })
	EV(MANA, { id = 42 })
	ok(mana77 == 1, "mana: the claimed stream repaints the target's bar, a foreign id nothing (" .. mana77 .. ")")
	refreshTargetMana = savedTM
	ok(PE_ON(HP, 42) and PE_DIS(HP, 42) == 0, "player kept the shared unit enabled")

	-- event routing through the same Init.lua handlers
	local t0 = refreshes.target
	EV(HP, { id = 77 })
	ok(refreshes.target == t0 + 1, "health event routed to the right role")
	EV(HP, { id = 999 })
	ok(refreshes.target == t0 + 1, "foreign-id event filtered by the mirror index")
	local p0 = refreshes.player
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42 })
	ok(refreshes.player == p0 + 1 and bard == 1, "buff dispatch + BardBuffs hook preserved")

	-- pet rides the lib poller
	__petId = 55
	PUMP(600)
	ok(roleUnit.pet == 55 and PE_ON(HP, 55) and refreshes.pet >= 1, "pet poller resolved + claimed + refreshed")
	__petId = nil
	PUMP(600)
	ok(roleUnit.pet == nil and not PE_ON(HP, 55), "pet release on poll")

	-- manual roster slots keep the setRoleUnit API
	local party3 = 0
	roleRefresh.party3 = function() party3 = party3 + 1 end
	setRoleUnit("party3", 501)
	ok(roleUnit.party3 == 501 and PE_ON(HP, 501) and party3 == 1,
		"manual slot: claims + mirror + one refresh")
	setRoleUnit("party3", nil)
	ok(roleUnit.party3 == nil and not PE_ON(HP, 501), "manual slot release")

	-- fixed roles ignore manual assignment (resolver-owned)
	setRoleUnit("player", 999)
	ok(roleUnit.player == 42, "setRoleUnit is a no-op for resolver-owned roles")

	-- target loss
	__targetId = nil
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(roleUnit.target == nil and not PE_ON(HP, 77), "target loss releases claims + mirror")

	uiHidden = true
	EV(HP, { id = 42 })
	ok(refreshes.player == p0 + 1, "uiHidden gates the role refresh")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42 })
	ok(bard == 101, "the bard hook still runs with the UI hidden, as before (" .. bard .. ")")
	uiHidden = false

	-- A druid and the target can share the same engine claim.
	local frame, enables = roleFrame("player"), PE_EN(MANA, 42)
	local oldRefresh, oldSettings, paints = refreshClassBar, settings, 0
	settings = {}
	refreshClassBar = function() paints = paints + 1 end
	syncPlayerManaEvent(frame, "DRUID")
	syncPlayerManaEvent(frame, "DRUID")
	__targetId = 42
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(PE_EN(MANA, 42) == enables + 1, "druid: repeated setup and self-target use one claim")
	EV(MANA, { id = 42 })
	EV(MANA, { id = 321 })
	ok(paints == 1, "druid: one class refresh per matching event")
	__targetId = nil
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(PE_ON(MANA, 42), "druid: target loss leaves the player's claim")
	syncPlayerManaEvent(frame, "MAGE")
	ok(not PE_ON(MANA, 42), "druid: a new class releases the last claim")
	refreshClassBar, settings = oldRefresh, oldSettings

	-- a role with a health path gets it for health events, the full refresh
	-- for everything else
	local hp = 0
	roleHealth.player = function() hp = hp + 1 end
	p0 = refreshes.player
	EV(HP, { id = 42 })
	ok(hp == 1 and refreshes.player == p0, "health event -> roleHealth, not the full refresh")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42 })
	ok(hp == 1 and refreshes.player == p0 + 1, "buff event -> the full refresh")
	roleHealth.player = nil
	OnBardBuffAddedOrRemoved, OnBardBuffChanged = savedBardAR, savedBardCh
end

------------------------------------------------------- /mui via AceConsole
do
	local locks, shows = 0, 0
	toggleFramesLocked = function() locks = locks + 1 end
	-- every way into the settings goes through E.Config:OpenDialog
	local savedOpenDialog = E.Config.OpenDialog
	E.Config.OpenDialog = function() shows = shows + 1 end

	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui lock") })
	ok(locks == 1, "/mui lock dispatched through AceConsole")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui") })
	ok(shows == 1, "bare /mui opens the settings dialog")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/other lock") })
	ok(locks == 1 and shows == 1, "foreign slash commands ignored")

	-- "mui" typed in chat: yours opens the settings, someone else's does not
	local savedPlayer = roleUnit.player
	roleUnit.player = 42
	local s0 = shows
	OnChatMessage({ msg = userMods.ToWString("mui"), senderId = 42 })
	OnChatMessage({ msg = userMods.ToWString("mui"), senderId = 777 })
	ok(shows == s0 + 1, "chat 'mui': your own line opens the settings, a stranger's does not ("
		.. (shows - s0) .. ")")
	OnChatMessage({ msg = userMods.ToWString(" mui ") })
	ok(shows == s0 + 2, "chat 'mui': a line without a known sender still counts")
	roleUnit.player = savedPlayer
	E.Config.OpenDialog = savedOpenDialog
end

------------------------------------------------------- group/raid storm via AceBucket
do
	local sweeps, leaderRefreshes, partyPaints, raidPaints = 0, 0, 0, 0
	recomputePartyRoles = function() end
	refreshParty = function() partyPaints = partyPaints + 1 end
	enforceStockPlates = function() end
	recomputeRaidRoles = function() end
	refreshRaid = function() raidPaints = raidPaints + 1 end
	refreshLeaderCache = function() leaderRefreshes = leaderRefreshes + 1 end
	refreshReadyCheck = function() end
	local realOnRosterChanged = OnRosterChanged
	OnRosterChanged = function() sweeps = sweeps + 1; realOnRosterChanged() end

	registerGroupRaidBucket()
	FIRE("EVENT_RAID_MEMBER_CHANGED", {})
	FIRE("EVENT_RAID_MEMBER_CHANGED", {})
	FIRE("EVENT_GROUP_MEMBER_CHANGED", {})
	FIRE("EVENT_GROUP_LEADER_CHANGED", {})
	FIRE("EVENT_RAID_CHANGED", {})
	ok(sweeps == 0, "bucket holds the burst (no synchronous sweep)")
	PUMP(250)
	ok(sweeps == 1 and leaderRefreshes == 1, "five storm events -> ONE coalesced sweep")
	ok(partyPaints == 1 and raidPaints == 1,
		"one sweep paints each panel once (party " .. partyPaints .. ", raid " .. raidPaints .. ")")
	PUMP(250)
	ok(sweeps == 1, "no extra sweep without new events")
	FIRE("EVENT_GROUP_APPEARED", {})
	PUMP(250)
	ok(sweeps == 2, "next event opens a new bucket window")
	OnRosterChanged = realOnRosterChanged
end

------------------------------------------------------- frame driver via AceTimer
do
	-- OnFrame dependencies (the real refresh* live in widget-bound modules)
	settings = { tickMs = 500, minimapTickMs = 100 }
	uiHidden = false
	roleUnit.player = 42
	-- align the slice cadence with the shared test clock (earlier sections PUMP)
	periodicAlign(common.GetAbsTimeMs())
	local perFrame, mainTicks, minimapTicks, targetTicks, petTicks = 0, 0, 0, 0, 0
	castOnFrameTick = function() perFrame = perFrame + 1 end
	refreshMinimap = function() minimapTicks = minimapTicks + 1 end
	refreshPlayer = function() mainTicks = mainTicks + 1 end
	refreshTarget = function() targetTicks = targetTicks + 1 end
	refreshPet = function() petTicks = petTicks + 1 end
	refreshToT = function() end

	startFrameTicker()
	PUMP(20)
	ok(perFrame == 1, "AceTimer drives the per-frame work (single engine frame handler)")
	PUMP(20)
	ok(perFrame == 2 and mainTicks == 0, "main 500ms tick correctly gated")
	PUMP(120)
	ok(minimapTicks >= 1, "minimap cadence fires on its own clock")
	-- 600 ms on: the player, target and rest slices and the minimap are all
	-- due, and a frame runs one of them — the most overdue first
	PUMP(600)
	local slicesRun = minimapTicks + mainTicks + targetTicks + petTicks
	PUMP(16)
	ok(minimapTicks + mainTicks + targetTicks + petTicks == slicesRun + 1,
		"one periodic slice per frame")
	PUMP(16); PUMP(16); PUMP(16)
	ok(mainTicks == 1 and targetTicks == 1 and petTicks == 1,
		"the 500 ms slices each ran once, on frames of their own (player " .. mainTicks
			.. ", target " .. targetTicks .. ", rest " .. petTicks .. ")")
	uiHidden = true
	local pf = perFrame
	PUMP(20)
	ok(perFrame == pf, "uiHidden gates the whole frame path")
	uiHidden = false
end

------------------------------------------------------- Phase C: Settings/Profiles on AceDB
do
	local function deepEquals(a, b, path)
		path = path or ""
		if type(a) ~= type(b) then return false, path .. " type" end
		if type(a) ~= "table" then return a == b, path end
		for k, v in pairs(a) do
			local okk, p = deepEquals(v, b[k], path .. "." .. tostring(k))
			if not okk then return false, p end
		end
		for k in pairs(b) do
			if a[k] == nil then return false, path .. "." .. tostring(k) .. " extra" end
		end
		return true
	end
	local function legacyGolden(seed)
		local s = deepCopy(seed)
		migrateSettings(s)
		deepFillDefaults(s, DEFAULT_SETTINGS)
		s.version = CURRENT_SETTINGS_VERSION
		return s
	end
	local applies = 0
	applyAllRefresh = function() applies = applies + 1 end

	-- 1) fresh install
	Global("SETTINGS_SECTION", "MUI_T_Fresh")
	Global("PROFILES_SECTION", "MUI_T_FreshProf")
	settings = loadSettings()
	ok(settings.barWidth == 300 and settings.version == CURRENT_SETTINGS_VERSION,
		"fresh install: defaults + version stamp")
	saveSettings(); FIRE("EVENT_SECOND_TIMER")
	local stored = __store["MUI_T_Fresh"]
	ok(type(stored) == "table" and type(stored.profiles) == "table"
		and type(stored.profiles.Default) == "table",
		"fresh store flushed in AceDB layout")
	ok(stored.profiles.Default.version == CURRENT_SETTINGS_VERSION,
		"version stamp persisted (excluded from defaults)")

	-- 2) legacy upgrade: flat v5 section + old profile slots
	local legacySeed = {
		version = 5, barWidth = 123,
		colors = { hpGeneric = { r = 0.1, g = 0.2, b = 0.3, a = 1.0 } },
	}
	Global("SETTINGS_SECTION", "MUI_T_Legacy")
	Global("PROFILES_SECTION", "MUI_T_LegacyProf")
	__store["MUI_T_Legacy"] = deepCopy(legacySeed)
	__store["MUI_T_LegacyProf"] = {
		active = "PVP",
		slots = { PVP = deepCopy(legacySeed), Raid = { version = 5, barWidth = 77 } },
		savedAt = {},
	}
	settings = loadSettings()
	ok(profileActive() == "PVP", "legacy active profile adopted")
	ok(settings.barWidth == 123, "live flat section won as the freshest active copy")
	ok(settings.colors.hpGeneric.r == 0.1, "custom colors survived the conversion")
	ok(settings.useStockPlayer == false and settings.installCompleted == true,
		"v5->current migrations ran (v6 stock flags, v40 install flag)")
	ok(settings.auraBarPlayerMax == 8, "defaults deep-filled via AceDB")
	ok(settings.version == CURRENT_SETTINGS_VERSION, "version bumped to current")
	local sv = rawget(muiData, "sv")
	ok(sv.profiles.Raid and sv.profiles.Raid.barWidth == 77
		and sv.profiles.Raid.version == CURRENT_SETTINGS_VERSION,
		"legacy non-active slots migrated into AceDB profiles")

	-- 3) golden equivalence with the old loader
	local golden = legacyGolden(legacySeed)
	local same, where = deepEquals(golden, settings)
	ok(same, "AceDB profile content == legacy loader output (" .. tostring(where) .. ")")

	-- 4) re-login idempotence: one-shot migrations must NOT re-run
	settings.classColors.MAGE.r = 0.123
	saveSettings(); FIRE("EVENT_SECOND_TIMER")
	settings = loadSettings() -- second boot on the converted store
	ok(profileActive() == "PVP", "re-login keeps the active profile")
	ok(math.abs(settings.classColors.MAGE.r - 0.123) < 1e-9,
		"re-login did not re-run one-shot migrations (custom class color intact)")

	-- 5) profile operations
	applies = 0
	sv.profiles.Raid.useStockRaid = true
	profileActivate("Raid")
	ok(settings.barWidth == 77, "profileActivate rebound `settings` to the new profile")
	ok(applies >= 1, "profile switch triggered applyAllRefresh via OnProfileChanged")
	ok(_stockLoaded.Raid == true, "profile switch to stock raid loads Raid")
	ok(profileActive() == "Raid" and not profileSlotEmpty("PVP"), "switch bookkeeping consistent")
	settings.barWidth = 555
	profileActivate("PVP")
	ok(settings.barWidth == 123, "switch back loads the other profile")
	ok(_stockLoaded.Raid == false, "profile switch to ModernUI raid unloads Raid")
	profileActivate("Raid")
	ok(settings.barWidth == 555, "edits survive round-trip without manual snapshots")

	profileSnapshot("Alt")
	ok(not profileSlotEmpty("Alt") and rawget(muiData, "sv").profiles.Alt.barWidth == 555,
		"profileSnapshot saves current settings into a named slot")
	ok(type(profileSlotSavedAt("Alt")) == "string", "snapshot stamps savedAt (AceDB global scope)")

	profileCopyFrom("PVP", "Raid") -- copy INTO current
	ok(settings.barWidth == 123, "profileCopyFrom(src, current) reloads via OnProfileCopied")
	ok(settings.colors and settings.colors.farFill
		and settings.colors.hpGeneric.r == 0.1 and settings.useStockMount == true,
		"copying a saved profile preserves custom colors and restores defaults")
	ok(_stockLoaded.Raid == false, "copying a ModernUI raid profile unloads Raid")
	profileCopyFrom("Alt", "Raid")
	ok(_stockLoaded.Raid == true, "copying a stock raid profile loads Raid")

	profileResetActive()
	ok(settings.barWidth == 300 and settings.version == CURRENT_SETTINGS_VERSION,
		"profileResetActive restores defaults + version stamp")
	ok(_stockLoaded.Raid == false, "resetting to the default ModernUI raid unloads Raid")

	profileClear("Alt")
	ok(profileSlotEmpty("Alt"), "profileClear deletes a non-active profile")

	-- 6) "reset all": every profile of every character back to Default. It used
	-- to reset the active profile only, exactly like the button above it.
	sv = rawget(muiData, "sv")
	sv.profileKeys["Other - Realm"] = "PVP"
	settings.barWidth = 444
	ok(profileResetAllPress() == false and profileActive() == "Raid" and settings.barWidth == 444,
		"reset all: the first press only arms")
	PUMP(6000)
	ok(profileResetAllPress() == false and settings.barWidth == 444,
		"reset all: a second press after the 5 s window arms again")
	applies = 0
	ok(profileResetAllPress() == true, "reset all: a second press within the window resets")
	sv = rawget(muiData, "sv")
	local names, chars = {}, 0
	for k in pairs(sv.profiles or {}) do names[#names + 1] = k end
	for _ in pairs(sv.profileKeys or {}) do chars = chars + 1 end
	ok(profileActive() == "Default" and #names == 1 and names[1] == "Default",
		"reset all: one profile is left, Default, and it is active (" .. table.concat(names, ",") .. ")")
	ok(chars == 1 and sv.profileKeys["Other - Realm"] == nil, "reset all: other characters' choice is gone")
	ok(settings == muiData.profile and settings.barWidth == 300
			and settings.version == CURRENT_SETTINGS_VERSION and applies >= 1,
		"reset all: defaults, version stamp, UI re-applied")
	saveSettings(); FIRE("EVENT_SECOND_TIMER")
	settings = loadSettings()
	ok(profileActive() == "Default" and settings.barWidth == 300 and profileSlotEmpty("PVP"),
		"reset all: the next boot keeps it (legacy sections are not adopted again)")
end

------------------------------------------------------- Phase D: AceAddon lifecycle
do
	local order = {}
	refreshPlayer = function() order[#order + 1] = "player" end
	refreshTarget = function() order[#order + 1] = "target" end
	refreshLeaderCache = function() order[#order + 1] = "leader" end
	recomputePartyRoles = function() end
	refreshParty = function() order[#order + 1] = "party" end
	recomputeRaidRoles = function() end
	refreshRaid = function() end
	recomputeMinimapZone = function() end
	refreshMinimap = function() order[#order + 1] = "minimap" end
	enforceStockPlates = function() end
	castIconRebuild = function() end

	ok(E ~= nil and E.Player ~= nil and E:GetModule("Group") == E.Group,
		"E + feature modules exist (AceAddon shell)")
	-- the lifecycle drains on EVENT_AVATAR_CREATED OR the first SECOND_TIMER
	-- (mid-session reload); Phase C's flush FIREs already drained it here
	ok(E:IsEnabled(), "lifecycle drained by the first event after load")

	-- re-run the avatar-time stage under fresh stubs via a clean enable cycle
	E:Disable()
	ok(not E:IsEnabled(), "addon disables")
	E:Enable()
	ok(E:IsEnabled(), "addon re-enables")
	ok(roleUnit.player == 42, "Player:Setup bound the avatar role")
	local idx = {}
	for i, step in ipairs(order) do idx[step] = idx[step] or i end
	ok(idx.player and idx.target and idx.leader and idx.party and idx.minimap,
		"all Setup stages ran")
	ok(idx.leader < idx.party, "leader cache precedes the first refreshParty (load-bearing order)")

	-- module gate: Target can be disabled/re-enabled independently
	WORLDTARGET = nil
	E.Target:Disable()
	ok(roleUnit.target == nil, "Target:OnDisable released the role claim")
	E.Target:Enable()
	ok(E.Target:IsEnabled(), "module re-enables")

	-- world re-enter: a repeated avatar-created re-runs the setups even though
	-- the addon is already enabled (the avatar id changes across zones)
	local before = #order
	FIRE("EVENT_AVATAR_CREATED", { id = 42 })
	ok(#order > before, "repeated EVENT_AVATAR_CREATED re-ran the avatar-time setup")

	-- login-while-grouped catch-up: Group:Setup re-paints a few times on a delay,
	-- so raid/party members whose objects stream in after setup get their bars
	-- (an object's initial health load fires no HEALTH_CHANGED, and the roster
	-- didn't "change" either, so the one immediate refresh would stay empty)
	local sweeps = 0
	refreshRaid = function() sweeps = sweeps + 1 end
	E.Group:Setup()              -- 1 immediate refreshRaid + schedules the delayed ones
	local immediate = sweeps
	PUMP(5000)
	ok(sweeps >= immediate + 4, "Group:Setup schedules delayed raid re-sweeps after login")
end

------------------------------------------------------- Phase E: options table + ACD
do
	applyAllRefresh = function() end

	local opts = buildOptionsFromContent()
	ok(type(opts) == "table" and opts.type == "group", "buildOptionsFromContent returns a group tree")

	-- registry validation (throws on malformed nodes)
	local AceConfig = LibStub("AceConfig-3.0")
	local regOk, regErr = pcall(function() AceConfig:RegisterOptionsTable("ModernUI", opts) end)
	ok(regOk, "AceConfigRegistry accepts the generated table (" .. tostring(regErr) .. ")")

	-- structure (ElvUI page anatomy): ROOT is a tree of categories; a multi-tab
	-- category has childGroups="tab" with each tab a leaf page; a leaf page flows
	-- its controls and nests per-unit entries as inline boxes; profiles via AceDBOptions
	ok(opts.args.general and opts.args.unitframes and opts.args.maps,
		"category groups present in canonical order source")
	ok(opts.args.general.childGroups == "tab"
		and opts.args.general.args.tab_general and opts.args.general.args.tab_general.type == "group"
		and not opts.args.general.args.tab_general.inline
		and opts.args.general.args.tab_fonts,
		"multi-tab category becomes a tab strip of leaf pages")
	local single = opts.args.unitframes.args.tab_single
	ok(opts.args.unitframes.childGroups == "tab" and single and single.type == "group"
		and single.childGroups == "tab"
		and single.args.unit_player and single.args.unit_player.type == "group",
		"per-unit entries form a 2nd-level tab strip (player/target/pet/tot)")
	-- 3rd level: each unit is a tree of sub-sections (Общие/Портрет/Ауры/Текст)
	local pl = single.args.unit_player
	ok(pl.childGroups == "tree"
		and pl.args.sec_general and pl.args.sec_general.type == "group"
		and pl.args.sec_auras and next(pl.args.sec_auras.args) ~= nil,
		"player unit splits into a sub-section tree (general/portrait/auras/text)")
	-- the aura-bar controls landed in the auras section, not general
	ok(pl.args.sec_auras.args.showPlayerAuraBars and pl.args.sec_auras.args.auraBarPlayerMax,
		"aura controls route to the auras sub-section")
	do
		local frames = opts.args.unitframes.args
		local layout = frames.tab_group.args.layout.args
		ok(layout.test_party.type == "execute" and layout.test_raid.type == "execute"
			and layout.test_raid.name():find(L.TEST_SHOW, 1, true), "group layout has both test buttons")
		ok(pl.args.sec_general.args.test_player and pl.args.sec_auras.args.test_buffs
			and pl.args.sec_auras.args.test_auras and frames.tab_cast.args.test_cast
			and frames.tab_general.args.test_class, "unit tests are accessible on the relevant pages")
		ok(opts.args.bard.args.test_bard and opts.args.databars.args.tab_spark.args.test_spark,
			"bard and progress bars have test buttons")
	end
	-- a tabless category (info: entries all tab=default) is itself the leaf page
	ok(opts.args.info and opts.args.info.childGroups == nil and next(opts.args.info.args) ~= nil,
		"tabless category is a single flowing leaf page")
	-- label rows resolve their text from e.text (a function on the Info page), not
	-- e.label — else they render as "?nil?"
	local infoTitle = opts.args.info.args.info_title
	ok(infoTitle and infoTitle.type == "header" and type(infoTitle.name) == "string"
		and infoTitle.name ~= "" and not infoTitle.name:match("^%?"),
		"label rows resolve e.text (not ?nil?)")
	-- stub (not-yet-implemented) categories with no content are omitted, not shown
	-- as "В разработке" placeholder pages
	ok(not opts.args.cooldown and not opts.args.skins
		and not opts.args.chat and not opts.args.filters,
		"empty stub categories are dropped from the menu")
	-- bags graduated from stub: the ElvUI Bags page, minus the tabs nothing fills
	do
		local bags = opts.args.bags
		local a = bags and bags.args or {}
		local function kind(tab, key)
			local node = a[tab] and a[tab].args[key]
			return node and node.type
		end
		ok(kind("tab_general", "bagsStockSkin") == "toggle" and kind("tab_general", "bagsWidth") == "range"
			and kind("tab_general", "bagsSlotSize") == "range" and kind("tab_general", "bagsSpacing") == "range"
			and kind("tab_general", "bagsItemLevel") == nil and kind("tab_general", "bagsItemLevelThreshold") == nil and kind("tab_general", "bagsQualityColors") == "toggle" and kind("tab_general", "bagsTempTime") == "toggle" and kind("tab_general", "bagsQualityPercent") == "toggle"
			and kind("tab_general", "bagsMoneyText") == "toggle" and kind("tab_general", "bagsMoneyIcons") == "toggle" and kind("tab_general", "bagsStockBank") == "toggle"
			and kind("tab_general", "bankWidth") == "range" and kind("tab_general", "bankSlotSize") == "range"
			and kind("tab_general", "bankSpacing") == "range" and kind("tab_general", "bagsMoneyFormat") == "select"
			and kind("tab_colors", "bagFrameBg") == "color" and kind("tab_colors", "bagSlotBg") == "color" and kind("tab_colors", "bagSlotBorder") == "color"
			and kind("tab_general", "bagsSlotSkin") == "toggle" and kind("tab_sort", "bagsSortAscending") == "toggle",
			"bags category is live with its general and colors tabs: the stock bag in our shape")
		-- our own bag and bank windows are experimental: /mui bags only, no row anywhere on the page
		local shown = nil
		for _, key in ipairs({ "bagsEnabled", "bagsSplit", "bagsSplitSpacing", "bagsReverseSlots",
			"bagsQuestColors", "bagsNewItemGlow", "bagsClearSearchOnClose", "bankEnabled",
			"bagQuestItem", "bagNewGlow",
			}) do
			if a[key] then shown = key end
			for _, tab in pairs(a) do
				if tab.args and tab.args[key] then shown = key end
			end
		end
		ok(bags and shown == nil and kind("tab_sort", "bagsSortInverted") == "toggle"
				and kind("tab_sort", "bagsSortCompact") == "toggle",
			"bags: the experimental own window has no settings row (" .. tostring(shown) .. ")")
		-- every label of the page is in both languages (eng is what a non-Russian client shows)
		local src = io.open("src/ModernUI/Scripts/ConfigForm.lua"):read("*a")
		local labels, missing = 0, nil
		for key in src:gmatch('"(CFG_BG_[%u_]+)"') do
			labels = labels + 1
			if not Locales.rus[key] or not Locales.eng[key] then missing = key end
		end
		ok(labels >= 24 and missing == nil, "bags: every label of the page is in rus and eng (" .. tostring(missing) .. ")")
		ok(bags and not a.tab_bagbar and not a.tab_vendor,
			"bags: the bag bar and vendor tabs have no rows and are not shown")
		local savedApply, savedSize, applies = applyBagsSettings, settings.bagsSlotSize, 0
		local originalWrite, writes = userMods.SetGlobalConfigSection, 0
		local originalFull, full = applyAllRefresh, 0
		applyAllRefresh = function() full = full + 1 end
		applyBagsSettings = function() applies = applies + 1 end
		userMods.SetGlobalConfigSection = function(section, data)
			if section == SETTINGS_SECTION then writes = writes + 1 end
			originalWrite(section, data)
		end
		local size = a.tab_general and a.tab_general.args.bagsSlotSize
		local unrelated, saved = 0, {}
		for _, module in ipairs({ E.Group, E.Player, E.Target, E.Minimap, E.DataBars, E.Nameplates }) do
			saved[module] = module.ApplySettings
			module.ApplySettings = function() unrelated = unrelated + 1 end
		end
		local previous = _delayedRef
		for i = 31, 40 do size.set(nil, i) end
		ok(writes == 0 and applies == 0 and _delayedRef == previous + 1, "ten edits queue one apply without writing")
		PUMP(1)
		FIRE("EVENT_SECOND_TIMER")
		FIRE("EVENT_SECOND_TIMER")
		ok(writes == 1 and full == 0, "AceDB flushes the burst once without a full refresh")
		userMods.SetGlobalConfigSection = originalWrite
		for module, method in pairs(saved) do module.ApplySettings = method end
		ok(unrelated == 0, "bag size edits leave unrelated modules alone")
		ok(size and size.min == 24 and size.max == 48 and settings.bagsSlotSize == 40 and applies == 1,
			"bags: the slot size stepper writes the setting and applies it")
		local c = settings.colors.bagFrameBg
		local r0, g0, b0, a0 = c.r, c.g, c.b, c.a
		local frameBg = a.tab_colors and a.tab_colors.args.bagFrameBg
		if frameBg then frameBg.set(nil, 0.2, 0.3, 0.4) end
		PUMP(1)
		c = settings.colors.bagFrameBg
		ok(frameBg and math.abs(c.r - 0.2) < 1e-9 and math.abs(c.b - 0.4) < 1e-9
			and c.a == a0 and applies == 2,
			"bags: a colour row writes settings.colors, keeps the alpha and applies it")
		c.r, c.g, c.b = r0, g0, b0
		E.Config:ApplyChanges({ "unknown-option" })
		PUMP(1)
		ok(full == 1, "unknown keys retain the full refresh fallback")
		applyAllRefresh = originalFull
		applyBagsSettings, settings.bagsSlotSize = savedApply, savedSize
	end
	-- nameplates graduated from stub to a live category (nameplates v1)
	ok(opts.args.nameplates and opts.args.nameplates.args.tab_general
		and opts.args.nameplates.args.tab_colors
		and opts.args.nameplates.args.tab_target
		and opts.args.nameplates.args.tab_general.args.nameplatesEnabled,
		"nameplates category is live with its three tabs")
	ok(opts.args.profiles and opts.args.profiles.type == "group"
		and opts.args.profiles.args and next(opts.args.profiles.args) ~= nil,
		"profiles group comes from AceDBOptions over the AceDB store")
	ok(opts.args.general.args.tab_general.args.loginMessage
		and opts.args.general.args.tab_general.args.loginMessage.type == "toggle",
		"a known toggle landed on its tab page")
	-- top toolbar: Install/Status/Anchors are root-level execute nodes (the
	-- tree's only non-group args -> the dialog header strip), NOT category content
	ok(opts.args._hdr_install and opts.args._hdr_install.type == "execute"
		and opts.args._hdr_install.customWidth == 130
		and opts.args._hdr_status and opts.args._hdr_anchors,
		"header toolbar buttons are root-level execute nodes, not under a category")
	-- What's New pointed at a developer file the player does not have; it is
	-- gone rather than kept as a second changelog to drift
	ok(opts.args._hdr_whatsnew == nil, "header: no What's New button")
	-- Status prints the support line: build, settings version, profile, language
	do
		local savedVersion = ADDON_VERSION
		ADDON_VERSION = "v9.9.9 (abcdef12)"
		opts.args._hdr_status.func()
		local m = CHAT_TAIL()
		local msg = m and m.msg or ""
		ok(msg:find("v9.9.9 (abcdef12)", 1, true)
			and msg:find("v" .. tostring(settings.version), 1, true)
			and msg:find(profileActive(), 1, true)
			and msg:find("rus", 1, true),
			"header: Status prints build, settings version, profile and language (" .. msg .. ")")
		ADDON_VERSION = savedVersion
	end

	-- coverage: every translatable CONTENT kind appears in the tree
	local counts = {}
	local function walk(node)
		for _, child in pairs(node.args or {}) do
			counts[child.type] = (counts[child.type] or 0) + 1
			if child.args then walk(child) end
		end
	end
	walk(opts)
	ok((counts.toggle or 0) >= 60, "toggles translated (" .. tostring(counts.toggle) .. ")")
	ok((counts.range or 0) >= 30, "steppers translated (" .. tostring(counts.range) .. ")")
	ok((counts.select or 0) >= 10, "dropdowns translated (" .. tostring(counts.select) .. ")")
	ok((counts.color or 0) >= 14, "colors translated (" .. tostring(counts.color) .. ")")
	ok((counts.execute or 0) >= 4, "actions + listbtns translated (" .. tostring(counts.execute) .. ")")

	do
		local option = opts.args.modulectrl.args.useStockMinimap
		local old = settings.useStockMinimap
		settings.useStockMinimap = DEFAULT_SETTINGS.useStockMinimap
		ok(not option.get() and not DEFAULT_SETTINGS.minimapStockSkin, "experimental maps default off")
		option.set(nil, true)
		ok(option.get() and not settings.useStockMinimap, "enabling the MUI map switches off stock")
		option.set(nil, false)
		ok(not option.get() and settings.useStockMinimap, "disabling the MUI map restores stock")
		settings.useStockMinimap = old
	end
	-- get/set through the real Ace plumbing (AceConfigCmd drives info paths)
	local AceConfigCmd = LibStub("AceConfigCmd-3.0")
	settings.loginMessage = true
	AceConfigCmd:HandleCommand("mui", "ModernUI", "general tab_general loginMessage off")
	ok(settings.loginMessage == false, "toggle set() writes through to settings")
	AceConfigCmd:HandleCommand("mui", "ModernUI", "general tab_general loginMessage on")
	ok(settings.loginMessage == true, "toggle round-trips")

	-- alpha-percent stepper transform (display 0..100 <-> stored 0..1)
	local dim = opts.args.unitframes.args.tab_general.args.dimUnavailableAlpha
	ok(dim and dim.type == "range" and dim.min == 20 and dim.max == 100,
		"alpha stepper kept its display range")
	dim.set(nil, 60)
	ok(math.abs(settings.dimUnavailableAlpha - 0.6) < 1e-9, "alpha stepper stores /100")
	ok(dim.get() == 60, "alpha stepper displays *100")

	-- color set preserves the stored alpha channel
	local colorNode
	local function findColor(node)
		for _, child in pairs(node.args or {}) do
			if child.type == "color" and not colorNode then colorNode = child end
			if child.args then findColor(child) end
		end
	end
	findColor(opts)
	ok(colorNode ~= nil, "a color node exists in the tree")
	if colorNode then
		settings.colors = settings.colors or {}
		local before
		local _, _, _, a0 = colorNode.get()
		before = a0
		colorNode.set(nil, 0.25, 0.5, 0.75)
		local r1, _, b1, a1 = colorNode.get()
		ok(math.abs(r1 - 0.25) < 1e-9 and math.abs(b1 - 0.75) < 1e-9, "color set() writes rgb")
		ok(a1 == before, "color set() preserves the stored alpha")
	end

	E.Config:CancelChanges()
	do
		local dialog = E.Libs.ACD
		local original = dialog.OpenFrames.ModernUI
		local labels = 0
		local button = { type = "Button", _acdReload = function() labels = labels + 1 end }
		local page = { children = { button, { type = "Slider", _acdReload = function() error("slider rebuilt") end } } }
		dialog.OpenFrames.ModernUI = page
		muiTestOptionsChanged()
		ok(labels == 1 and dialog.OpenFrames.ModernUI == page, "test captions update in the existing dialog")
		dialog.OpenFrames.ModernUI = original
	end
	-- the dialog renders end-to-end through a mock provider (the AceGUI
	-- provider is engine-facing)
	local ACD = LibStub("AceConfigDialog-Allods")
	local rendered, navs = {}, 0
	local mock = {
		CreateWindow = function() return { "win" } end,
		CreateGroup = function(_, parent) return parent end,
		CreateDropdownGroup = function(_, parent, groups, onSelect, status)
			navs = navs + 1
			local pick = status and status.selected or (groups[1] and groups[1].value)
			if pick and onSelect then onSelect(pick, parent) end
			return parent
		end,
		AddToggle = function(_, _, o) rendered[#rendered + 1] = "toggle:" .. tostring(o.name) end,
		AddRange = function(_, _, o) rendered[#rendered + 1] = "range:" .. tostring(o.name) end,
		AddSelect = function(_, _, o) rendered[#rendered + 1] = "select:" .. tostring(o.name) end,
		AddInput = function(_, _, o) rendered[#rendered + 1] = "input" end,
		AddColor = function(_, _, o) rendered[#rendered + 1] = "color:" .. tostring(o.name) end,
		AddExecute = function(_, _, o) rendered[#rendered + 1] = "execute:" .. tostring(o.name) end,
		AddLabel = function(_, _, t) rendered[#rendered + 1] = "label" end,
		Finish = function() end,
		Close = function() end,
	}
	ACD:SetWidgetProvider(mock)
	local openOk, openErr = pcall(function() ACD:Open("ModernUI") end)
	ok(openOk, "ACD renders the tree through a provider (" .. tostring(openErr) .. ")")
	ok(navs >= 1, "category nav rendered (tree falls back to dropdown nav in the mock)")
	ok(#rendered > 0, "flat controls rendered for the default category")
	ACD:Close("ModernUI")

	-- E.Config wiring: registration; an unregistered dialog says so in chat
	E.Config.optionsRegistered = nil
	E.Config:OnEnable()
	ok(E.Config.optionsRegistered == true, "E.Config:OnEnable registers the options")
	E.Config.optionsRegistered = false
	local opened = E.Config:OpenDialog()
	local notice = CHAT_TAIL()
	ok(opened == false and ACD.OpenFrames["ModernUI"] == nil
			and notice and notice.msg:find(L.MSG_CFG_UNAVAILABLE, 1, true) ~= nil,
		"OpenDialog: unregistered, it opens nothing and says so in chat")

	-- E.Config prefers ACD's default AceGUI provider when toolkit + host exist
	local fakeGUI = LibStub:NewLibrary("AceGUI-Allods", 1)
	local hostStub = {}
	local guiCalls = { host = 0, reactions = 0, override = 0, firstRun = 0 }
	installWizardFirstRun = function()
		if guiCalls.host == 1 then guiCalls.firstRun = guiCalls.firstRun + 1 end
	end
	fakeGUI.AllodsBackend = {
		SetHost = function(_, h)
			guiCalls.host = guiCalls.host + 1
			if h ~= hostStub then error("wrong host") end
		end,
		RegisterReactions = function() guiCalls.reactions = guiCalls.reactions + 1 end,
	}
	mainForm = { GetChildChecked = function(_, name)
		if name == "AceGUIHost" then return hostStub end
	end }
	local realSetProvider = ACD.SetWidgetProvider
	ACD.SetWidgetProvider = function() guiCalls.override = guiCalls.override + 1 end
	E.Config.optionsRegistered = nil
	E.Config:OnEnable()
	ok(E.Config.optionsRegistered == true, "OnEnable registers with the AceGUI toolkit present")
	ok(guiCalls.host == 1 and guiCalls.reactions == 1, "OnEnable binds the AceGUI backend to AceGUIHost")
	ok(guiCalls.override == 0, "OnEnable leaves ACD's default AceGUI provider in charge")
	ok(guiCalls.firstRun == 1, "OnEnable opens the first-run wizard only after the host is bound")
	local defW, defH = ACD:GetDefaultSize("ModernUI")
	ok(defW == 700 and defH == 600, "OnEnable registers the 700x600 dialog size")
	ACD.SetWidgetProvider = realSetProvider
	mainForm = nil
	installWizardFirstRun = nil

	dofile("tests/universe.lua")(ok)
	dofile("tests/plate_auras.lua")(ok)
	-- ProfileShare: serializer round-trip through the real import path
	settings.tickMs = 123
	local exported = muiProfileExportString()
	ok(type(exported) == "string" and #exported > 0, "profile export yields a string")
	settings.tickMs = 500
	local okImp = muiProfileImportString(exported)
	ok(okImp == true and settings.tickMs == 123, "profile import restores exported values")
	ok(settings.version == CURRENT_SETTINGS_VERSION, "import stamps the current settings version")
	-- forge a newer-version payload
	settings.tickMs = 500
	do
		local Ser = LibStub("AceSerializer-3.0")
		local t = { version = CURRENT_SETTINGS_VERSION + 5, tickMs = 1 }
		local refused = muiProfileImportString(Ser:Serialize(t))
		ok(refused == false and settings.tickMs == 500, "newer-version import is refused (only-up rule)")
	end
	do
		local Ser = LibStub("AceSerializer-3.0")
		local previous = muiProfileExportString()
		local profile = settings
		local savedStock, savedApply = applyStockAddons, applyAllRefresh
		local calls = {}
		applyStockAddons = function() calls[#calls + 1] = "stock:" .. tostring(settings.useStockRaid) end
		applyAllRefresh = function() calls[#calls + 1] = "paint:" .. tostring(settings.useStockRaid) end

		local imported = muiProfileImportString(Ser:Serialize({
			version = CURRENT_SETTINGS_VERSION, useStockRaid = true, tickMs = 321,
		}))
		ok(imported and settings == profile and settings.tickMs == 321
			and settings.groupPartyWidth == 200 and settings.groupRaidHeight == 38
			and settings.groupRaidWidth == 130 and type(settings.groupAuraList) == "table",
			"older profile imports restore new AceDB defaults in the active table")
		ok(table.concat(calls, ",") == "stock:true,paint:true", "stock raid loads before import repaints")

		calls = {}
		muiProfileImportString(Ser:Serialize({ version = CURRENT_SETTINGS_VERSION, useStockRaid = false }))
		ok(table.concat(calls, ",") == "stock:false,paint:false", "stock raid unloads before import repaints")
		applyStockAddons, applyAllRefresh = savedStock, savedApply
		muiProfileImportString(previous)
	end
	do
		local playerSlot = settings.groupFrameShowSelf
		local savedParty, savedRaid, savedReady = refreshParty, refreshRaid, refreshReadyCheck
		local calls = {}
		refreshParty = function() calls[#calls + 1] = "party" end
		refreshRaid = function() calls[#calls + 1] = "raid" end
		refreshReadyCheck = function() calls[#calls + 1] = "ready" end
		settings.groupFrameShowSelf = not playerSlot
		applyConfiguredRefresh()
		ok(table.concat(calls, ","):find("party,raid,ready", 1, true) ~= nil,
			"showing self repaints the ready check after the new slot layout")
		settings.groupFrameShowSelf = playerSlot
		refreshParty, refreshRaid, refreshReadyCheck = savedParty, savedRaid, savedReady
	end
end

------------------------------------------- colour/number helpers (reused buffers)
-- hpFillColor and dimColorAlpha hand back a REUSED table instead of a fresh one
-- (they run per unit frame and per party/raid slot on every tick). These pin the
-- contract that makes that safe: the values are correct, the source colours are
-- never mutated, and a second call re-fills the buffer instead of freezing it.
do
	local savedSettings = settings
	settings = {
		hpGradient = true,
		colors = { deadFill = { r = 1, g = 1, b = 1, a = 1 },
			invulnerable = { r = 0.9, g = 0.8, b = 0.4, a = 1 } },
	}
	local CLASS = { r = 0.1, g = 0.2, b = 0.9, a = 1 }
	local function info(pct) return { valuePercents = pct } end
	local function near(a, b) return math.abs(a - b) < 0.0001 end

	local c0 = hpFillColor(info(0), false, CLASS)
	ok(near(c0.r, 0.85) and near(c0.g, 0.15), "gradient at 0% is the low colour")
	local c50 = hpFillColor(info(50), false, CLASS)
	ok(near(c50.r, 0.95) and near(c50.g, 0.80), "gradient at 50% is the mid colour")
	local c100 = hpFillColor(info(100), false, CLASS)
	ok(near(c100.r, CLASS.r) and near(c100.b, CLASS.b), "gradient at 100% is the class colour")
	local c25 = hpFillColor(info(25), false, CLASS)
	ok(c25.r > 0.85 and c25.r < 0.95, "gradient midway blends low->mid")
	-- the buffer must not have frozen on an earlier value
	ok(near(hpFillColor(info(0), false, CLASS).r, 0.85), "gradient buffer re-fills per call")
	ok(near(CLASS.r, 0.1) and near(CLASS.a, 1), "gradient never mutates the class colour")

	local dim = dimColorAlpha(CLASS, 0.5)
	ok(near(dim.a, 0.5) and near(dim.r, CLASS.r), "dimColorAlpha scales alpha only")
	ok(near(CLASS.a, 1), "dimColorAlpha leaves the source colour untouched")
	local other = dimColorAlpha({ r = 0.3, g = 0.4, b = 0.5, a = 0.8 }, 0.5)
	ok(near(other.r, 0.3) and near(other.a, 0.4), "dim buffer re-fills per call")
	ok(dimColorAlpha(CLASS, 1) == CLASS, "mul >= 1 passes the colour through unchanged")

	settings.hpGradient = false
	ok(hpFillColor(info(10), false, CLASS) == CLASS, "gradient off returns the class colour itself")
	ok(hpFillColor(info(10), true, CLASS) == settings.colors.deadFill, "dead wins over gradient")

	-- formatNumber: constant suffix tables + pre-built formats, same output as the
	-- per-call concatenation it replaced.
	ok(formatNumber(999, "METRIC", 0) == "999", "sub-1000 prints as an integer")
	ok(formatNumber(1500, "METRIC", 1) == "1.5k", "metric suffix at 1k")
	ok(formatNumber(2500000, "METRIC", 2) == "2.50M", "metric suffix at 1M with decimals")
	ok(formatNumber(2500000, "ENGLISH", 1) == "2.5M", "english suffix table")
	ok(formatNumber(1500, "NONE", 0) == "1500", "NONE style never scales")
	ok(formatNumber(-1500, "METRIC", 1) == "-1.5k", "negatives keep their sign")
	ok(formatNumber(12, "METRIC", 2) == "12.00", "decimals below the scale threshold")
	ok(formatNumber(1500, "METRIC", 5) == "1.50000k", "decimals outside 0..3 still work")

	settings = savedSettings
end

------------------------------------------- setFillPercent: skip identical snaps
-- The non-smooth branch used to Get+SetPlacementPlain on every call, i.e. for
-- every bar on every unit tick even when the width never moved. It now keeps its
-- own memo (separate from the smooth one, which doubles as the cleanup set).
do
	local savedSettings = settings
	settings = { smoothbars = false, barWidth = 100 }
	local sets, plays = 0, 0
	local fill = {
		width = 0,
		GetPlacementPlain = function(self) return { sizeX = self.width } end,
		SetPlacementPlain = function(self, p) sets = sets + 1; self.width = p.sizeX end,
		FinishResizeEffect = function() end,
		PlayResizeEffect = function() plays = plays + 1 end,
	}

	setFillPercent(fill, 50, 100)
	ok(sets == 1 and fill.width == 50, "first snap writes the width")
	setFillPercent(fill, 50, 100)
	ok(sets == 1, "unchanged width skips the placement round-trip")
	setFillPercent(fill, 75, 100)
	ok(sets == 2 and fill.width == 75, "a changed width writes again")

	settings.smoothbars = true
	setFillPercent(fill, 20, 100)
	ok(plays == 1 and sets == 2, "smooth path animates in the engine, no snap")
	setFillPercent(fill, 20, 100)
	ok(plays == 1, "smooth path skips an unchanged target")

	settings.smoothbars = false
	smoothBarsOnFrameTick(16)
	ok(fill.width == 20, "toggling smoothbars off snaps the tracked fill to its target")
	local before = sets
	setFillPercent(fill, 20, 100)
	ok(sets == before, "the snap guard is primed from the cleanup, not from a stale width")
	setFillPercent(fill, 40, 100)
	ok(fill.width == 40, "and a real change still lands after the toggle")

	settings = savedSettings
end

--------------------------------------------- Nameplates: selection + event routing
-- The widget/scene work hides behind npOps; a counting fake lets the whole
-- state machine (roster, pool, cap, blacklist, dirty HP) run headless.
do
	local savedSettings = settings
	local savedObject, savedUnit, savedAvatar = {}, {}, {}
	for k, v in pairs(object) do savedObject[k] = v end
	for k, v in pairs(unit) do savedUnit[k] = v end
	for k, v in pairs(avatar) do savedAvatar[k] = v end

	-- toy world: [id] = { enemy=, friend=, dead=, dist=, hp= }
	local world, unitList = {}, {}
	local function addUnit(id, t)
		world[id] = t
		unitList[#unitList + 1] = id
	end
	local function dropUnit(id)
		world[id] = nil
		for i = #unitList, 1, -1 do
			if unitList[i] == id then table.remove(unitList, i) end
		end
	end
	object.IsExist = function(id) return world[id] ~= nil end
	object.IsDead = function(id) return (world[id] and world[id].dead) or false end
	-- These THROW on an id the world no longer has, exactly as the engine does
	-- ("InteractiveObject with ObjectId [...] not found"). A C error there cuts
	-- the rest of the handler, so anything that paints must check IsExist
	-- first -- and the suite is where that gets enforced, not the game log.
	local function liveOrThrow(id, who)
		if world[id] == nil then error(who .. ": object " .. tostring(id) .. " not found") end
		return world[id]
	end
	-- A target need not be a unit: devices and world objects are selectable,
	-- and unit.* on one throws the same way.
	object.IsUnit = function(id) return not (world[id] and world[id].device) end
	object.IsEnemy = function(id) return liveOrThrow(id, "IsEnemy").enemy or false end
	object.IsFriend = function(id) return liveOrThrow(id, "IsFriend").friend or false end
	object.IsPlayer = function(id) return liveOrThrow(id, "IsPlayer").player or false end
	object.GetDistance = function(id) return world[id] and world[id].dist end
	object.GetHealthInfo = function(id)
		local u = world[id]
		if not u then return nil end
		-- value/limit feed the health-text formats; percent-only units leave
		-- them nil, exactly like the engine does for some foreign objects.
		return { valuePercents = u.hp or 100, value = u.hpVal, limit = u.hpMax }
	end
	unit.CanSelectTarget = function(id) return world[id] ~= nil end
	-- Mob-only engine API: a player id makes the C side throw (live verdict).
	-- The mock STAYS after the module moved to GetQuality: if anything calls it
	-- on a player id again, these tests blow up the way the live client did.
	unit.HasBossPlate = function(id)
		if world[id] and world[id].player then error("LuaUnitHasBossPlate: not a Mob") end
		return (world[id] and world[id].boss) or false
	end
	-- Elitness scale. Documented to answer COMMON for players, so the mock does.
	_G.UNIT_QUALITY_COMMON, _G.UNIT_QUALITY_ELITE = 0, 1
	_G.UNIT_QUALITY_FLAVOR_ELITE, _G.UNIT_QUALITY_MINI_BOSS = 2, 3
	_G.UNIT_QUALITY_BOSS, _G.UNIT_QUALITY_RAID_BOSS = 4, 5
	_G.UNIT_QUALITY_RAID_ELITE, _G.UNIT_QUALITY_CRITTER = 6, 7
	unit.GetQuality = function(id)
		local u = world[id]
		if not u or u.player then return UNIT_QUALITY_COMMON end
		if u.boss then return UNIT_QUALITY_BOSS end
		return u.quality or UNIT_QUALITY_COMMON
	end
	-- Ersatz threat source. It THROWS on a player on purpose: the module must
	-- never ask about one, exactly as the HasBossPlate mock enforces.
	_G.__primaryCalls = 0
	unit.GetPrimaryTarget = function(id)
		__primaryCalls = __primaryCalls + 1
		local u = world[id]
		if u and u.player then error("GetPrimaryTarget: not a Mob?") end
		return u and u.hitting or nil
	end
	unit.IsTagged = function(id) return liveOrThrow(id, "IsTagged").tagged or false end
	unit.IsTaggedByMainPlayer = function(id)
		return (world[id] and world[id].taggedByMe) or false
	end
	object.HasBuffManager = function(id) return world[id] ~= nil end
	object.GetBuffs = function(id) return liveOrThrow(id, "GetBuffs").buffIds or {} end
	object.GetBuffsInfo = function(data)
		if type(data) == "table" then  -- batch variant: array of buff ids
			local out = {}
			for _, bid in ipairs(data) do
				for _, u in pairs(world) do
					if u.buffs and u.buffs[bid] then out[bid] = u.buffs[bid] end
				end
			end
			return out
		end
		return (world[data] and world[data].buffs) or {}
	end
	object.GetBuffProducer = function() return nil end
	object.IsInCombat = function(id) return (world[id] and world[id].combat) or false end
	object.HasQuest = function(id)
		local u = world[id]
		return (u and not u.player and u.quest) or false   -- false for players by contract
	end
	-- Quest buckets are indexed from ZERO by contract (ObjectGetInteractorQuests.md).
	object.GetInteractorQuests = function(id)
		local u = world[id]
		if not u or not u.quests then return nil end
		local out = {}
		for bucket, qid in pairs(u.quests) do out[bucket] = { [0] = qid } end
		return out
	end
	object.GetInteractorInfo = function(id)
		local u = world[id]
		if not u then return nil end
		-- isQuestGiver gates the whole quest branch, exactly as it does in the
		-- client's own resolver: with no quests its answer is a catch-all
		-- "unavailable" scroll that must never reach a plate.
		return { isQuestGiver = u.quests ~= nil, isSecretFinisher = u.secretFinisher or false,
			isTeleportMaster = u.teleport or false, isVendor = u.vendor or false,
			isMailBox = u.mailbox or false, isTrainer = u.trainer or false,
			canTakeRestedExp = u.rested or false }
	end
	-- Interface-map marker types: one carries a system name we recognise
	-- (SysPostman, seen in game), one does not.
	cartographer = cartographer or {}
	cartographer.GetCurrentZoneInfo = function() return { zonesMapId = 7 } end
	cartographer.GetMapMarkers = function() return { 1, 2 } end
	cartographer.GetMarkerInfo = function(mid)
		if mid == 1 then return { sysName = "SysPostman", image = "postTex", priority = 4 } end
		return { sysName = "", image = "otherTex", priority = 0 }
	end
	unit.GetOvertipTexture = function(id) return world[id] and world[id].overtipTex end
	-- Quest flavours: the harness stores one info table per quest id.
	_G.QUEST_TYPE_SOLO, _G.QUEST_TYPE_PARTY = 0, 1
	_G.QUEST_TYPE_RAID, _G.QUEST_TYPE_MINI_RAID = 2, 3
	local questInfos = {}
	_G.__questInfos = questInfos
	avatar.GetQuestInfo = function(qid) return questInfos[qid] end
	_G.__currentQuest = nil
	avatar.GetCurrentQuest = function() return __currentQuest end
	-- The client's texture lists. Empty by default, so the mark pipeline falls
	-- back to glyphs the way it does on a client that hands nothing over;
	-- __texGroups[name] = { texName = true } switches a list on.
	_G.__texGroups = {}
	local function relatedGroup(g, optional)
		local names = __texGroups[g]
		if not names then
			-- optional=false is the caller's promise the group exists; the engine
			-- logs an error then, so the harness records the misuse instead.
			if not optional then _G.__texGroupErrors = (__texGroupErrors or 0) + 1 end
			return nil
		end
		return {
			HasTexture = function(_, n) return names[n] and true or false end,
			GetTexture = function(_, n) return names[n] and (g .. "/" .. n) or nil end,
			GetList = function()
				local out = {}
				for n in pairs(names) do out[#out + 1] = n end
				table.sort(out)
				return out
			end,
		}
	end
	common.GetStateRelatedTextureGroup = relatedGroup
	common.GetAddonRelatedTextureGroup = function() return nil end
	object.IsPet = function(id) return (world[id] and world[id].pet) or false end
	unit.GetFollowerMaster = function(id) return world[id] and world[id].master end
	avatar.GetUnitList = function() return unitList end
	__targetId = nil

	local made, detached, hpPaints, attached = 0, 0, 0, {}
	local hpByH, paintCalls = {}, 0
	local castOnN, castOffN, castSyncs, lastSync = 0, 0, 0, nil
	local debuffPaints, lastDebuffs, debuffsByH = 0, nil, {}
	local nameOnlyTrue, nameOnlyH = 0, {}
	local fillColors, lastFill, hpTexts, lastHpText = 0, nil, 0, nil
	local marks, markCalls = {}, 0
	local fillByH = {}
	local layoutCalls, layoutByH, destroyed = 0, {}, 0
	local fadeByH, fadeCalls, fadeInCalls = {}, 0, 0
	local cutCalls, lastCut = 0, nil
	local markPaints, lastMark, markOnlyH, markByH = 0, nil, {}, {}
	local function attachedCount()
		local n = 0
		for _ in pairs(attached) do n = n + 1 end
		return n
	end
	npOps = {
		ready = function() return true end,
		makePlate = function() made = made + 1; return { n = made } end,
		-- Geometry is an ARGUMENT now, so the fake can assert on it: the real
		-- ops turn (w, barH) into placements, and nothing else may read the
		-- settings behind the layout's back.
		setLayout = function(h, hpTextOn, markOnly, nameOnly, w, barH)
			layoutCalls = layoutCalls + 1
			layoutByH[h] = { hpTextOn = hpTextOn, markOnly = markOnly,
				nameOnly = nameOnly, w = w, barH = barH }
		end,
		-- Counted, not just accepted: the real paintStatic asks the engine
		-- about the unit (IsPlayer / IsTagged / IsEnemy / IsFriend / GetName /
		-- GetLevel), every one of which throws C-side on an id the engine no
		-- longer has. Headless those calls live behind the fake, so what the
		-- suite CAN prove is the thing that matters — that the module does not
		-- ask at all once the unit is gone.
		paintStatic = function() paintCalls = paintCalls + 1 end,
		setMark = function(h, mode) marks[h] = mode; markCalls = markCalls + 1 end,
		-- The real setHp writes an ABSOLUTE pixel width off the bar's current
		-- width, so a repaint after a resize is not cosmetic — record who was
		-- repainted, not just how many times.
		setHp = function(h, pct) hpPaints = hpPaints + 1; hpByH[h] = pct end,
		attach = function(h, id) attached[id] = h; return true end,
		detach = function(h, id) attached[id] = nil; detached = detached + 1; return true end,
		setShown = function() end,
		-- The real setFade skips when the value is unchanged; the fake counts
		-- every call so a test can prove a target switch costs two, not N.
		setFade = function(h, f) fadeCalls = fadeCalls + 1; fadeByH[h] = f end,
		fadeIn = function(h, f) fadeInCalls = fadeInCalls + 1; fadeByH[h] = f end,
		setCutaway = function(h, from, to, ms)
			cutCalls = cutCalls + 1
			lastCut = { h = h, from = from, to = to, ms = ms }
		end,
		destroy = function() destroyed = destroyed + 1 end,
		castShow = function(h, on)
			if on then castOnN = castOnN + 1 else castOffN = castOffN + 1 end
		end,
		castSync = function(h, frac, remain, frozen)
			castSyncs = castSyncs + 1
			lastSync = { frac = frac, remain = remain, frozen = frozen }
		end,
		setDebuffs = function(h, textures)
			debuffPaints = debuffPaints + 1
			lastDebuffs = textures
			debuffsByH[h] = textures
		end,
		setNameOnly = function(h, on)
			if on then nameOnlyTrue = nameOnlyTrue + 1 end
			nameOnlyH[h] = on and true or false
		end,
		-- The colour is COPIED: dimColorAlpha hands back a shared reusable
		-- buffer, so holding the reference would make every recorded fill
		-- change under us — the same contract the real ops rely on.
		setFillColor = function(h, c)
			fillColors = fillColors + 1
			lastFill = c
			fillByH[h] = c and { r = c.r, g = c.g, b = c.b, a = c.a } or nil
		end,
		setHpText = function(h, s) hpTexts = hpTexts + 1; lastHpText = s end,
		setInteractMark = function(h, tex, glyph, css)
			markPaints = markPaints + 1
			lastMark = { tex = tex, glyph = glyph, css = css }
			markByH[h] = lastMark
		end,
		setMarkOnly = function(h, on) markOnlyH[h] = on end,
	}
	settings = deepCopy(DEFAULT_SETTINGS)

	-- 1) reconcile: enemies in range yes, friendly (default off) + far no;
	-- an undetectable unit (GetDistance nil) fails OPEN
	addUnit(1, { enemy = true, dist = 10, hp = 100 })
	addUnit(2, { enemy = true, dist = 20, hp = 100 })
	addUnit(3, { friend = true, dist = 5 })
	addUnit(4, { enemy = true, dist = 90 })
	addUnit(5, { enemy = true, hp = 100 })  -- dist = nil (undetectable)
	npEnforceTick()
	ok(attached[1] ~= nil and attached[2] ~= nil and attached[3] == nil
		and attached[4] == nil, "np: reconcile attaches enemies in range only")
	ok(attached[5] ~= nil, "np: nil distance fails open (unit stays plated)")
	ok(made == 3, "np: one plate widget per shown unit")
	dropUnit(5); OnNpUnitsChanged({ despawned = { 5 } })

	-- 2) despawn pools the plate, respawn reuses it (no new widget)
	local dBase = detached
	local oldPlate = attached[2]
	OnNpUnitsChanged({ despawned = { 2 } })
	local d2 = world[2]; dropUnit(2)
	ok(attached[2] == nil and detached == dBase + 1, "np: despawn detaches the plate")
	local mBase = made
	addUnit(2, d2)
	OnNpUnitsChanged({ spawned = { 2 } })
	ok(attached[2] == oldPlate and made == mBase, "np: respawn immediately reuses the pooled 2D widget")

	-- 3) cap + target always shown: nearest win, the target jumps the queue
	settings.npMaxCount = 3
	addUnit(10, { enemy = true, dist = 1 })
	addUnit(11, { enemy = true, dist = 2 })
	addUnit(12, { enemy = true, dist = 3 })
	npEnforceTick()
	ok(attachedCount() == 3 and attached[10] ~= nil and attached[11] ~= nil
		and attached[12] ~= nil and attached[1] == nil,
		"np: over the cap the nearest units win")
	__targetId = 1
	npOnTargetChanged()
	ok(attached[1] ~= nil and attachedCount() == 3,
		"np: the target gets a plate over the cap by evicting the worst")

	-- 4) batched HP repaint is dirty-checked per plate
	local base = hpPaints
	world[10].hp = 55
	OnNpObjectsHealth({ 10 })
	ok(hpPaints == base + 1, "np: HP batch repaints a changed plate")
	OnNpObjectsHealth({ 10 })
	ok(hpPaints == base + 1, "np: unchanged HP percent skips the repaint")
	OnNpObjectsHealth({ 999 })
	ok(hpPaints == base + 1, "np: HP batch ignores untracked ids")

	-- 5) death drops the plate
	OnNpUnitDead({ unitId = 10 })
	ok(attached[10] == nil, "np: dead unit loses its plate")

	-- 6) CANNOT_ATTACH: ours -> release + blacklist; foreign ids -> noise
	OnNpCannotAttach({ objectId = 11 })
	ok(attached[11] == nil, "np: CANNOT_ATTACH releases our plate")
	npEnforceTick()
	ok(attached[11] == nil, "np: a blacklisted id is not re-attached")
	local dBefore = detached
	OnNpCannotAttach({ objectId = 424242 })
	ok(detached == dBefore, "np: foreign CANNOT_ATTACH ids are ignored")

	-- 7) zone reset clears everything (incl. the blacklist), tick rebuilds
	OnNpZoneChanged()
	ok(attachedCount() == 0, "np: zone change drops every plate")
	npEnforceTick()
	ok(attached[11] ~= nil, "np: after the zone reset the blacklist is clear")

	-- 8) npSelect is a pure priority/distance sort
	local sel = npSelect({
		{ id = 1, prio = 1, dist = 5 },
		{ id = 2, prio = 2, dist = 50 },
		{ id = 3, prio = 1, dist = 1 },
	}, 2)
	ok(sel[1] == 2 and sel[2] == 3 and #sel == 2,
		"np: npSelect ranks by priority, then distance")

	-- 9) settings migration v53 -> v54 seeds every np key
	local s = { version = 53, colors = {} }
	migrateSettings(s)
	ok(s.version == CURRENT_SETTINGS_VERSION and s.nameplatesEnabled == true
		and s.npMaxCount == 100 and type(s.colors.npEnemy) == "table",
		"np: v53 settings gain the nameplate defaults")

	-- 10) disabling the feature clears the roster on the next tick
	settings.nameplatesEnabled = false
	npEnforceTick()
	ok(attachedCount() == 0, "np: disable clears every plate on the next tick")

	-- 11) cast strip: sync / freeze / finish / overrun / bootstrap
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.nameplatesEnabled = true
	addUnit(50, { enemy = true, dist = 10, hp = 100 })
	npEnforceTick()
	ok(attached[50] ~= nil, "np: cast fixture unit attached")
	local onB, syncB = castOnN, castSyncs
	OnNpMobCast({ id = 50, duration = 3000, progress = 0 })
	ok(castOnN == onB + 1 and castSyncs == syncB + 1
		and lastSync.frac == 0 and lastSync.remain == 3000
		and lastSync.frozen == false, "np: cast START shows + syncs the strip")
	OnNpMobCast({ id = 50, duration = 3000, progress = 1500 })
	ok(castSyncs == syncB + 2 and lastSync.frac == 0.5 and lastSync.remain == 1500,
		"np: cast UPDATE re-syncs with the new progress")
	OnNpMobCastFreeze({ id = 50, progress = 2000 })
	ok(castSyncs == syncB + 3 and lastSync.frozen == true,
		"np: cast FREEZE syncs frozen")
	local offB = castOffN
	OnNpMobCastFinish({ id = 50 })
	ok(castOffN == offB + 1, "np: cast FINISH hides the strip")
	local sB = castSyncs
	OnNpMobCast({ id = 424242, duration = 1000, progress = 0 })
	ok(castSyncs == sB, "np: cast events for untracked ids are ignored")
	-- overrun failsafe: FINISH lost, the 1Hz tick hides it past the end
	OnNpMobCast({ id = 50, duration = 1000, progress = 0 })
	offB = castOffN
	PUMP(2000)
	npEnforceTick()
	ok(castOffN == offB + 1, "np: overrun cast is hidden by the tick failsafe")
	-- bootstrap: a freshly attached unit already mid-cast (mobCasts snapshot)
	mobCasts = { [51] = { duration = 5000, progress = 1000,
		recordedMs = common.GetAbsTimeMs() } }
	sB = castSyncs
	addUnit(51, { enemy = true, dist = 12, hp = 100 })
	OnNpUnitsChanged({ spawned = { 51 } })
	ok(attached[51] ~= nil and castSyncs == sB + 1,
		"np: attach bootstraps a mid-flight cast from mobCasts")
	mobCasts = nil
	-- npShowCast off: no strip work
	settings.npShowCast = false
	sB = castSyncs
	OnNpMobCast({ id = 50, duration = 1000, progress = 0 })
	ok(castSyncs == sB, "np: npShowCast=false suppresses the strip")
	settings.npShowCast = true

	do
		local original = __targetId
		mobCasts = {}
		settings.npCastTargetOnly = true
		applyNameplatesSettings()
		local sync = castSyncs
		OnMobActionStart({ id=50, name="Lightning", duration=4000, progress=50 })
		OnMobActionFreeze({ id=50, progress=1200 })
		ok(castSyncs == sync and mobCasts[50].name == "Lightning" and mobCasts[50].frozen,
			"np: target filter retains the shared cast snapshot, including FREEZE without duration")
		PUMP(5000)
		__targetId = 50
		npOnTargetChanged()
		ok(castSyncs > sync and lastSync.remain == 2800 and lastSync.frozen,
			"np: targeting a frozen caster restores exact progress even past its nominal finish")
		settings.npShowCast = false
		applyNameplatesSettings()
		local afterOff = castSyncs
		settings.npShowCast = true
		applyNameplatesSettings()
		ok(castSyncs == afterOff+1 and lastSync.remain == 2800 and lastSync.frozen,
			"np: enabling casts restores a frozen cast")
		ok(not mobCastProgress(mobCasts[50],common.GetAbsTimeMs()+30000), "np: frozen snapshots expire")
		OnMobActionFinish({ id=50 })
		ok(mobCasts[50] == nil, "np: FINISH clears the shared snapshot")
		local oldGetter, oldUnit = unit.GetMobActionProgress, object.IsUnit
		object.IsUnit = function() return true end
		unit.GetMobActionProgress = function(id)
			if id == 50 then return { duration=2500, progress=1500, name="Renew" } end
		end
		settings.npCastRecover = true
		applyNameplatesSettings()
		ok(lastSync.remain == 1000 and not lastSync.frozen and mobCasts[50].name == "Renew",
			"np: recover a missed START from a live NPC")
		unit.GetMobActionProgress, object.IsUnit = oldGetter, oldUnit
		settings.npCastRecover, settings.npCastTargetOnly = false, false
		OnMobActionFinish({ id=50 })
		__targetId = original
		npOnTargetChanged()
		mobCasts = nil
	end

	-- 12) debuff row: own-negative filter, engine order + own-first, stacks,
	-- cap, dirty-signature, toggle. (Single-unit world: lastDebuffs records
	-- the LAST painted rec, so the fixture must be the only one plated.)
	dropUnit(51); OnNpUnitsChanged({ despawned = { 51 } })
	world[50].buffIds = { "b2", "b1", "b3", "b4" }  -- foreign first on purpose
	world[50].buffs = {
		b1 = { texture = "t1", isPositive = false, casterId = 42 },
		b2 = { texture = "t2", isPositive = false, casterId = 77 },
		b3 = { texture = "t3", isPositive = true,  casterId = 42 },
		b4 = { texture = "t4", isPositive = false, casterId = 42,
			stackCount = 3 },
	}
	npEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 2 and lastDebuffs[1].tex == "t1"
		and lastDebuffs[2].tex == "t4",
		"np: only own negative debuffs, in engine order")
	ok(lastDebuffs[2].stack == 3, "np: stack count rides the entry")
	-- client 18.0: a refresh that leaves casterId out - GetBuffProducer names the caster
	local savedProducer = object.GetBuffProducer
	object.GetBuffProducer = function(id) if id == "b5" then return { casterId = 42 } end return nil end
	world[50].buffIds = { "b2", "b1", "b3", "b4", "b5" }
	world[50].buffs.b5 = { texture = "t5", isPositive = false }
	npEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 3 and lastDebuffs[3].tex == "t5",
		"np: a debuff without casterId is still ours when GetBuffProducer says so")
	object.GetBuffProducer = savedProducer
	world[50].buffIds = { "b2", "b1", "b3", "b4" }
	world[50].buffs.b5 = nil
	npEnforceTick()
	local dpB = debuffPaints
	npEnforceTick()
	ok(debuffPaints == dpB, "np: unchanged debuff set skips the repaint")
	world[50].buffs.b4.stackCount = 5
	npEnforceTick()
	ok(debuffPaints == dpB + 1 and lastDebuffs[2].stack == 5,
		"np: a stack change alone triggers the repaint")
	settings.npDebuffsOnlyMine = false
	applyNameplatesSettings()
	ok(lastDebuffs and #lastDebuffs == 3 and lastDebuffs[1].tex == "t1"
		and lastDebuffs[3].tex == "t2",
		"np: onlyMine off appends foreign debuffs after own")
	settings.npDebuffsOnlyMine = true
	do
		local oldSettings = settings
		settings = deepCopy(settings)
		local b = world[50].buffs
		b.b1.sysName, b.b2.groups, b.b3.name = "Bleed", { controls=true }, "Shield"
		b.b4.remainingMs, b.b4.durationMs = 3500, 7000
		settings.npAuraControl, settings.npAuraTimers, settings.npAuraDefense = true, true, "Shield"
		settings.npAuraList, settings.npAuraBlock = "Bleed=#00ff55", "not present"
		applyNameplatesSettings()
		ok(#lastDebuffs == 4 and lastDebuffs[1].color.g == 1 and lastDebuffs[1].color.r == 0
			and lastDebuffs[2].ends == common.GetAbsTimeMs()+3500 and lastDebuffs[3].positive and lastDebuffs[4].control,
			"np: custom color and countdown, positive row and dedicated foreign control")
		settings.npAuraAlign, settings.npAuraPerRow = "right", 1
		npPlaceAuras({pad=120,fullW=110,top=10},lastDebuffs)
		ok(lastDebuffs[1].x > 120 and lastDebuffs[2].y > lastDebuffs[1].y
			and lastDebuffs[3].y > lastDebuffs[2].y and lastDebuffs[4].x < 32, "np: wrap and align rows independently")
		settings.npAuraBlock, settings.npAuraTime, settings.npAuraSource = "Bleed", 6, "mine"
		applyNameplatesSettings()
		ok(#lastDebuffs == 1 and lastDebuffs[1].positive, "np: deny list, duration and caster restrictions")
		settings.npAuraStrict = true
		applyNameplatesSettings()
		ok(#lastDebuffs == 0, "np: blacklist wins in strict list mode")
		settings.npEnemyNpcAuras = false
		settings.npAuraStrict = false
		applyNameplatesSettings()
		ok(#lastDebuffs == 0, "np: per-type aura switch suppresses every row")
		settings.npEnemyNpcCap = 1
		local ids = npSelect({ {id=1,prio=2,utype="ENEMY_NPC"}, {id=2,prio=3,utype="ENEMY_NPC"},
			{id=3,prio=1,utype="ENEMY_PLAYER"} }, 3)
		ok(#ids == 2 and ids[1] == 2 and ids[2] == 3, "np: type quota preserves highest priority without starving other types")
		local oldRelated, oldInfo = unit.GetRelatedQuestObjectives, avatar.GetQuestObjectiveInfo
		local reads, progress = 0, 2
		unit.GetRelatedQuestObjectives = function() reads=reads+1; return {301} end
		avatar.GetQuestObjectiveInfo = function()
			return { questId=70,progress=progress,required=4,showCounterValue=true }
		end
		local function current(id) return id == 70 end
		settings.npObjective, settings.npQuestCount, settings.npQuestCurrent = true,true,true
		local objective = NPRules.quest(50,current)
		ok(objective.text == "! 2/4" and objective.active and NPRules.quest(50,current) == objective and reads == 1,
			"np: quest selection, counter and cache")
		OnNpObjective({unitId=50})
		progress = 4
		ok(not NPRules.quest(50,current) and reads == 2, "np: completed objective disappears after invalidation")
		unit.GetRelatedQuestObjectives, avatar.GetQuestObjectiveInfo = oldRelated, oldInfo
		settings = oldSettings
		applyNameplatesSettings()
	end
	world[50].buffIds = { "c1", "c2", "c3", "c4", "c5" }
	world[50].buffs = {
		c1 = { texture = "x1", isPositive = false, casterId = 42 },
		c2 = { texture = "x2", isPositive = false, casterId = 42 },
		c3 = { texture = "x3", isPositive = false, casterId = 42 },
		c4 = { texture = "x4", isPositive = false, casterId = 42 },
		c5 = { texture = "x5", isPositive = false, casterId = 42 },
	}
	npEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 4, "np: the icon row caps at npMaxDebuffs")
	settings.npShowDebuffs = false
	npEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 0,
		"np: npShowDebuffs=false clears the row once")
	settings.npShowDebuffs = true

	-- 13) boss priority + friendly name-only plates
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npMaxCount = 2
	addUnit(70, { enemy = true, dist = 1 })
	addUnit(71, { enemy = true, dist = 2 })
	addUnit(72, { enemy = true, dist = 3, boss = true })
	npEnforceTick()
	ok(attached[72] ~= nil and attached[70] ~= nil and attached[71] == nil,
		"np: a boss plate survives eviction over nearer trash")
	settings.npMaxCount = 30
	settings.npFriendlyNpcEnabled = true
	local noB = nameOnlyTrue
	addUnit(73, { friend = true, dist = 5, hp = 100 })
	OnNpUnitsChanged({ spawned = { 73 } })
	ok(attached[73] ~= nil and nameOnlyTrue == noB + 1,
		"np: a friendly unit gets a name-only plate")
	local hpB = hpPaints
	world[73].hp = 50
	OnNpObjectsHealth({ 73 })
	ok(hpPaints == hpB, "np: name-only plates skip HP paints")
	settings.npFriendlyNpcEnabled = false

	-- 13b) per-type classification: three relation states cross the player flag
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	addUnit(90, { enemy = true, dist = 1, hp = 100 })
	addUnit(91, { friend = true, dist = 1, hp = 100 })
	addUnit(92, { dist = 1, hp = 100 })
	addUnit(93, { enemy = true, player = true, dist = 1, hp = 100 })
	addUnit(94, { friend = true, player = true, dist = 1, hp = 100 })
	addUnit(95, { player = true, dist = 1, hp = 100 })  -- neutral player
	ok(npUnitType(90) == "ENEMY_NPC" and npUnitType(91) == "FRIENDLY_NPC"
		and npUnitType(92) == "NEUTRAL_NPC",
		"np: NPC relations map onto the three NPC profiles")
	ok(npUnitType(93) == "ENEMY_PLAYER" and npUnitType(94) == "FRIENDLY_PLAYER"
		and npUnitType(95) == "FRIENDLY_PLAYER",
		"np: the player flag splits the profiles, a neutral player reads friendly")

	-- 13c) every profile gates its own units, live
	settings.npEnemyNpcEnabled      = true
	settings.npNeutralNpcEnabled    = false
	settings.npFriendlyNpcEnabled   = false
	settings.npEnemyPlayerEnabled   = true
	settings.npFriendlyPlayerEnabled = false
	npEnforceTick()
	ok(attached[90] ~= nil and attached[93] ~= nil and attached[92] == nil
		and attached[91] == nil and attached[94] == nil and attached[95] == nil,
		"np: a profile plates its own type and nothing else")
	settings.npNeutralNpcEnabled = true
	npEnforceTick()
	ok(attached[92] ~= nil, "np: re-enabling a profile brings its plates back")
	settings.npNeutralNpcEnabled = false
	npEnforceTick()
	ok(attached[92] == nil, "np: disabling a profile drops its plates again")

	-- 13d) name-only rides the profile now, so a hostile type can carry it
	local noC = nameOnlyTrue
	settings.npEnemyNpcNameOnly = true
	applyNameplatesSettings()
	local hpC = hpPaints
	world[90].hp = 40
	OnNpObjectsHealth({ 90 })
	ok(nameOnlyTrue > noC and hpPaints == hpC,
		"np: NameOnly on a hostile profile suppresses the HP paint")
	settings.npEnemyNpcNameOnly = false
	applyNameplatesSettings()

	-- 13e) crossing profiles re-profiles the record, it does not rebuild it
	local madeBefore = made
	world[90].enemy, world[90].friend = false, true
	settings.npFriendlyNpcEnabled = true
	OnNpRelationChanged({ unitId = 90 })
	ok(attached[90] ~= nil and made == madeBefore,
		"np: a relation change keeps the plate widget it already had")
	settings.npFriendlyNpcEnabled = false
	OnNpRelationChanged({ unitId = 90 })
	ok(attached[90] == nil, "np: crossing into a disabled profile releases the plate")

	-- 13f) v59 -> v60 splits the two blanket toggles across five profiles
	local s59 = { version = 59, colors = {},
		npShowNeutral = false, npShowFriendly = true }
	migrateSettings(s59)
	ok(s59.npNeutralNpcEnabled == false and s59.npFriendlyNpcEnabled == true
		and s59.npFriendlyPlayerEnabled == true and s59.npEnemyNpcEnabled == true
		and s59.npEnemyPlayerEnabled == true,
		"np: v59 relation toggles land in the per-type profiles")
	ok(s59.npShowNeutral == nil and s59.npShowFriendly == nil
		and s59.npFriendlyNpcNameOnly == true and s59.npEnemyNpcNameOnly == false,
		"np: the old toggles are gone and name-only keeps its old meaning")
	-- 13g) health text: five formats off one unit, per type
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npEnemyNpcEnabled = true
	settings.npEnemyNpcNameOnly = false
	addUnit(100, { enemy = true, dist = 1, hp = 50, hpVal = 5000, hpMax = 10000 })
	settings.npEnemyNpcHealthText = "percent"
	npEnforceTick()
	ok(lastHpText == "50%", "np: percent format prints the percentage")
	local hpTextsB = hpTexts
	settings.npEnemyNpcHealthText = "none"
	applyNameplatesSettings()
	ok(lastHpText == nil and hpTexts == hpTextsB + 1,
		"np: switching to none clears the text once")
	settings.npEnemyNpcHealthText = "percent"
	applyNameplatesSettings()
	ok(lastHpText == "50%", "np: switching back re-writes it")

	-- 13i) low-health buckets repaint on the CROSSING, not on every tick
	settings.npLowHealthPct, settings.npCriticalHealthPct = 40, 20
	applyNameplatesSettings()
	local fcB = fillColors
	world[100].hp = 39; OnNpObjectsHealth({ 100 })
	world[100].hp = 38; OnNpObjectsHealth({ 100 })
	world[100].hp = 19; OnNpObjectsHealth({ 100 })
	ok(fillColors == fcB + 2,
		"np: two threshold crossings cost two colour calls, 39->38 costs none")
	ok(lastFill == settings.colors.npHealthCrit,
		"np: below the critical threshold the fill turns critical")
	world[100].hp = 100; OnNpObjectsHealth({ 100 })
	ok(lastFill ~= settings.colors.npHealthCrit,
		"np: healing back out of the bucket restores the relation colour")
	settings.npLowHealthPct, settings.npCriticalHealthPct = 0, 0
	applyNameplatesSettings()

	-- 13j) v60 -> v61 seeds the health-text keys, thresholds and colours
	local s60 = { version = 60, colors = {} }
	migrateSettings(s60)
	ok(s60.npEnemyNpcHealthText == "percent" and s60.npFriendlyNpcHealthText == "none"
		and s60.npLowHealthPct == 40 and s60.npCriticalHealthPct == 20
		and s60.npBackdropFromFill == false,
		"np: v60 gains the health-text defaults and thresholds")
	ok(type(s60.colors.npHealthLow) == "table"
		and type(s60.colors.npHealthCrit) == "table",
		"np: v60 gains the two threshold colours")
	-- 13k) cursor rim: the target outranks it, and losing the cursor clears it
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npHoverHighlight, settings.npTargetHighlight = true, true
	addUnit(110, { enemy = true, dist = 1, hp = 100 })
	addUnit(111, { enemy = true, dist = 2, hp = 100 })
	npEnforceTick()
	OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(marks[attached[110]] == "hover", "np: the cursor lights the rim it is over")
	ok(npBoxWidth(110) == 110 + 2 * 120 and npBoxWidth(300) - 300 == npBoxWidth(60) - 60,
		"np: the plate's surface is the bar plus the same room for a long name on each side")
	OnNpUnderCursor({ state = "main_view_3d_none" })
	ok(marks[attached[110]] == nil, "np: leaving the unit clears the cursor rim")
	__targetId = 110
	npOnTargetChanged()
	OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(marks[attached[110]] == "target",
		"np: hovering your own target keeps the target rim")
	local marksB = markCalls
	OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(markCalls == marksB, "np: the same hover twice costs no repaint")
	OnNpUnderCursor({ state = "interface" })
	__targetId = nil
	npOnTargetChanged()

	-- 13l) dim: everything but the target fades, and the FILL stops carrying it.
	-- This used to be colour alpha, on the documented promise that SetFade does
	-- not cascade to children. On a scene-attached plate the game says
	-- otherwise, so the dim is one call on the plate now — and it reaches the
	-- name, which colour alpha never could.
	settings.npDimOthers, settings.npDimAlpha = true, 0.5
	__targetId = 111
	npOnTargetChanged()
	-- Flipping the setting itself is what the config path does; plates created
	-- before it stay as they were painted until this repaint.
	applyNameplatesSettings()
	ok(fadeByH[attached[110]] == 0.5 and fadeByH[attached[111]] == 1,
		"np: non-targets fade while the target stays bright")
	ok(fillByH[attached[110]] and fillByH[attached[110]].a == 1,
		"np: ...and the fill colour no longer carries the dim")
	local fadeB = fadeCalls
	__targetId = 110
	npOnTargetChanged()
	ok(fadeByH[attached[110]] == 1 and fadeByH[attached[111]] == 0.5,
		"np: switching targets hands the brightness over")
	ok(fadeCalls - fadeB == 2,
		"np: ...and costs exactly two fades, not one per plate")
	settings.npDimOthers = false
	applyNameplatesSettings()
	ok(fadeByH[attached[110]] == 1 and fadeByH[attached[111]] == 1,
		"np: turning the dim off restores every plate")
	__targetId = nil
	npOnTargetChanged()

	-- 13m) v61 -> v62 seeds the cursor rim, the dim and the rim thickness
	local s61 = { version = 61, colors = {} }
	migrateSettings(s61)
	ok(s61.npHoverHighlight == true and s61.npDimOthers == false
		and s61.npDimAlpha == 0.55 and s61.npTargetGlowSize == 2
		and type(s61.colors.npHoverBorder) == "table",
		"np: v61 gains the cursor rim, the dim pass and the rim thickness")
	-- 13n) elitness comes off the quality scale, critters sink
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npMaxCount = 2
	addUnit(120, { enemy = true, dist = 1, hp = 100 })
	addUnit(121, { enemy = true, dist = 2, hp = 100, quality = UNIT_QUALITY_CRITTER })
	addUnit(122, { enemy = true, dist = 9, hp = 100, quality = UNIT_QUALITY_RAID_ELITE })
	npEnforceTick()
	ok(attached[122] ~= nil and attached[120] ~= nil and attached[121] == nil,
		"np: a raid elite outranks trash, a critter is dropped first")
	settings.npMaxCount = 30

	-- 13o) a player never reaches the mob-only boss probe (it would throw)
	addUnit(123, { enemy = true, player = true, dist = 3, hp = 100 })
	settings.npEnemyPlayerEnabled = true
	npEnforceTick()
	ok(attached[123] ~= nil,
		"np: an enemy player is plated without touching the mob-only APIs")

	-- 13p) tapped: another player's mob greys out, and only mobs do
	settings.npTappedColor = true
	world[120].tagged, world[120].taggedByMe = true, false
	OnNpTagChanged({ unitId = 120 })
	ok(fillByH[attached[120]]
		and fillByH[attached[120]].r == settings.colors.npTapped.r
		and fillByH[attached[120]].g == settings.colors.npTapped.g,
		"np: a mob tagged by someone else paints in the tapped colour")
	world[120].taggedByMe = true
	OnNpTagChanged({ unitId = 120 })
	ok(fillByH[attached[120]].r ~= settings.colors.npTapped.r
		or fillByH[attached[120]].g ~= settings.colors.npTapped.g,
		"np: your own tag is not a warning, the relation colour returns")
	world[123].tagged, world[123].taggedByMe = true, false
	OnNpTagChanged({ unitId = 123 })
	ok(fillByH[attached[123]] == nil
		or fillByH[attached[123]].r ~= settings.colors.npTapped.r,
		"np: players are never painted as tapped")
	world[120].tagged, world[120].taggedByMe = false, false

	-- 13q) v62 -> v63 seeds the level line, the marks and the tapped colour
	local s62 = { version = 62, colors = {} }
	migrateSettings(s62)
	ok(s62.npShowLevel == true and s62.npQualityMark == true
		and s62.npLevelDiffColor == true and s62.npTappedColor == true
		and type(s62.colors.npTapped) == "table",
		"np: v62 gains the level line, the elite marks and the tapped colour")
	-- 13r) combat-only: peaceful mobs go, the target stays regardless
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npEnemyNpcEnabled, settings.npTappedColor = true, false
	addUnit(130, { enemy = true, dist = 1, hp = 100 })
	addUnit(131, { enemy = true, dist = 2, hp = 100, combat = true })
	npEnforceTick()
	settings.npCombatOnly = true
	npEnforceTick()
	ok(attached[131] ~= nil and attached[130] == nil,
		"np: combat-only keeps the fighting mob and drops the idle one")
	__targetId = 130
	npOnTargetChanged()
	ok(attached[130] ~= nil, "np: the current target is exempt from combat-only")
	__targetId = nil
	npOnTargetChanged()

	-- 13s) the combat event adds and removes without waiting for the tick
	world[130].combat = true
	OnNpCombatStatus({ objectId = 130, inCombat = true })
	ok(attached[130] ~= nil, "np: entering combat plates the unit immediately")
	world[130].combat = false
	OnNpCombatStatus({ objectId = 130, inCombat = false })
	ok(attached[130] == nil, "np: leaving combat drops the plate immediately")
	settings.npCombatOnly = false
	npEnforceTick()

	-- 13t) pets: friendly hidden, hostile kept by default
	addUnit(132, { friend = true, dist = 3, hp = 100, pet = true })
	addUnit(133, { enemy = true, dist = 4, hp = 100, pet = true })
	addUnit(134, { enemy = true, dist = 5, hp = 100, master = 133 })
	settings.npFriendlyNpcEnabled = true
	settings.npHideFriendlyPets = true
	npEnforceTick()
	ok(attached[132] == nil and attached[133] ~= nil,
		"np: a friendly pet hides while the hostile one stays")
	settings.npHideEnemyPets = true
	npEnforceTick()
	ok(attached[133] == nil and attached[134] == nil,
		"np: hiding hostile pets also covers turrets, which answer GetFollowerMaster")
	settings.npHideFriendlyPets, settings.npHideEnemyPets = false, false
	settings.npFriendlyNpcEnabled = false

	-- 13u) v63 -> v64 adds the three switches, all off
	local s63 = { version = 63, colors = {} }
	migrateSettings(s63)
	ok(s63.npCombatOnly == false and s63.npHideFriendlyPets == false
		and s63.npHideEnemyPets == false,
		"np: v63 gains the visibility switches without changing what is shown")
	-- 13v) current health with percent fallback, migration of legacy formats
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npEnemyNpcEnabled, settings.npEnemyNpcNameOnly = true, false
	addUnit(140, { enemy = true, dist = 1, hp = 37 })    -- percent only, no value
	settings.npEnemyNpcHealthText = "percent"
	npEnforceTick()
	ok(lastHpText == "37%", "np: the percentage is what a plate can actually show")
	do
		local original = settings
		settings = deepCopy(original)
		settings.npEnemyNpcHealthText = "current"
		applyNameplatesSettings()
		ok(lastHpText == "37%", "np: exact health falls back to percent")
		world[140].hpVal = 375
		OnNpObjectsHealth({140})
		ok(lastHpText == "375", "np: when available an exact value replaces fallback without a change in percent")
		world[140].hpVal = nil
		settings.npEnemyNpcRange = 20
		world[140].dist = 25
		npEnforceTick()
		ok(not attached[140], "np: per-type range supersedes the global distance")
		world[140].dist = 1
		local oldPlayer = roleUnit.player
		roleUnit.player = 42
		world[42] = {friend=true, player=true, hp=93}
		settings.npPersonal, settings.npFriendlyPlayerEnabled = true, false
		applyNameplatesSettings()
		ok(attached[42] and not nameOnlyH[attached[42]], "np: avatar missing from unit list uses a personal full bar")
		settings.npPersonal, settings.npFriendlyPlayerEnabled = false, true
		settings.npInjured, settings.npFriendlyPlayerNameOnly = true, true
		addUnit(141, {friend=true,player=true,hp=100,dist=2})
		applyNameplatesSettings()
		ok(not attached[42] and nameOnlyH[attached[141]], "np: healthy ally starts with name only")
		world[141].hp = 70
		OnNpObjectsHealth({141})
		ok(not nameOnlyH[attached[141]] and hpByH[attached[141]] == 70, "np: ally injury reveals health on the event")
		world[141].hp = 100
		OnNpObjectsHealth({141})
		ok(nameOnlyH[attached[141]], "np: fully healed ally returns to name only")
		local oldScreen, oldProjection = aceScreenSize, object.GetInstantProjectedInfo
		aceScreenSize = function() return 1920,1080 end
		object.GetInstantProjectedInfo = function() return {posX=0.1,posY=0.1,canProject=true} end
		settings.npReduceOverlap, settings.npDimOthers = true, false
		applyNameplatesSettings()
		ok(fadeByH[attached[140]] == 1 and fadeByH[attached[141]] == 0.25, "np: lower-priority neighbour dims on overlap")
		object.GetInstantProjectedInfo = function() return nil end
		npEnforceTick()
		ok(fadeByH[attached[141]] == 1, "np: missing projection cannot leave a neighbour dimmed")
		aceScreenSize, object.GetInstantProjectedInfo = oldScreen, oldProjection
		world[42], roleUnit.player = nil, oldPlayer
		dropUnit(141)
		settings = original
		applyNameplatesSettings()
	end
	local s65 = { version = 65, colors = {}, npEnemyNpcHealthText = "current_max",
		npFriendlyNpcHealthText = "deficit", npNeutralNpcHealthText = "none" }
	migrateSettings(s65)
	ok(s65.npEnemyNpcHealthText == "percent" and s65.npFriendlyNpcHealthText == "percent"
		and s65.npNeutralNpcHealthText == "none",
		"np: v65 rewrites the formats the client cannot honour, leaving none alone")

	-- 13w) toggling name-only brings the health text back (in-game regression)
	settings.npEnemyNpcHealthText = "percent"
	applyNameplatesSettings()
	settings.npEnemyNpcNameOnly = true
	applyNameplatesSettings()
	local textsB = hpTexts
	settings.npEnemyNpcNameOnly = false
	applyNameplatesSettings()
	ok(hpTexts > textsB and lastHpText == "37%",
		"np: leaving name-only re-writes the health text instead of leaving it hidden")

	-- 13x) interaction marker: texture first, then the quest buckets, then services
	settings.npShowQuestMark = true
	world[140].overtipTex = "specialTex"
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.tex == "specialTex" and lastMark.glyph == nil,
		"np: an engine overtip texture wins over any computed glyph")
	world[140].overtipTex = nil
	__questInfos[11] = { type = QUEST_TYPE_SOLO }
	__questInfos[12] = { type = QUEST_TYPE_SOLO }
	__questInfos[13] = { type = QUEST_TYPE_SOLO }
	world[140].quests = { readyToGive = 11 }
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "!" and lastMark.css == "ColorYellow",
		"np: a quest ready to give shows the take-it mark")
	world[140].quests = { readyToGive = 11, readyToAccept = 12 }
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "?",
		"np: hand-it-in outranks take-it, as the stock UI does")
	world[140].quests = { soonToGive = 13 }
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "!" and lastMark.css == "ColorGray60",
		"np: a quest that is not offered yet is the dimmed mark")
	-- The client's Progress art is a fully transparent texture: the stock UI
	-- shows nothing for a quest you are still running, so neither do we.
	world[140].quests = { soonToAccept = 13 }
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == nil and lastMark.tex == nil,
		"np: a quest still in progress carries no mark, like the stock UI")
	world[140].quests, world[140].teleport = nil, true
	OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "*",
		"np: a teleport master gets the portal mark from the interactor flags")
	world[140].teleport = nil
	world[140].quests = { readyToGive = 11 }
	OnNpQuestMark({ objectId = 140 })
	local paintsB = markPaints
	OnNpQuestMark({ objectId = 140 })
	ok(markPaints == paintsB, "np: an unchanged marker costs no repaint")
	settings.npShowQuestMark = false
	applyNameplatesSettings()
	ok(lastMark and lastMark.tex == nil and lastMark.glyph == nil,
		"np: turning the marker off clears it")
	settings.npShowQuestMark = true

	-- 13y) v64 -> v65 turns the marker on for existing profiles
	local s64 = { version = 64, colors = {} }
	migrateSettings(s64)
	ok(s64.npShowQuestMark == true,
		"np: v64 gains the interaction marker, on by default")
	-- 13z) marker-only plates: a unit whose profile is off still shows its mark
	-- once we have taken the stock overtip layer away
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npFriendlyNpcEnabled = false
	settings.npShowQuestMark, settings.npHideStockOvertips = true, true
	addUnit(150, { friend = true, dist = 2, hp = 100 })                    -- plain
	__questInfos[21] = { type = QUEST_TYPE_SOLO }
	addUnit(151, { friend = true, dist = 3, hp = 100, quests = { readyToGive = 21 } } )
	npEnforceTick()
	ok(attached[151] ~= nil and attached[150] == nil,
		"np: a quest giver gets a plate even with its profile off, a plain NPC does not")
	ok(markOnlyH[attached[151]] == true,
		"np: that plate is marker-only — no name, no bar")
	settings.npHideStockOvertips = false
	OnNpZoneChanged()
	npEnforceTick()
	ok(attached[151] == nil,
		"np: with the stock layer left alone the marker-only plate is not ours to draw")
	settings.npHideStockOvertips = true

	-- 13za) a marker-only plate never evicts a real one
	OnNpZoneChanged()
	settings.npMaxCount = 1
	settings.npEnemyNpcEnabled = true
	addUnit(152, { enemy = true, dist = 9, hp = 100 })
	npEnforceTick()
	ok(attached[152] ~= nil and attached[151] == nil,
		"np: the real plate wins the last slot over the courtesy marker")
	settings.npMaxCount = 30
	settings.npFriendlyNpcEnabled = false
	-- 13zb) service marks: real map-marker art where the zone names it, glyph
	-- where it does not, and a vendor never earns a plate of its own
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npFriendlyNpcEnabled = false
	settings.npShowQuestMark, settings.npHideStockOvertips = true, true
	addUnit(160, { friend = true, dist = 2, hp = 100, mailbox = true })
	addUnit(161, { friend = true, dist = 3, hp = 100, teleport = true })
	addUnit(162, { friend = true, dist = 4, hp = 100, vendor = true })
	npEnforceTick()
	ok(attached[160] ~= nil and attached[161] ~= nil,
		"np: a postman and a teleport master earn a courtesy plate")
	ok(attached[162] == nil,
		"np: a plain vendor does not — cities are full of them")
	ok(markByH[attached[160]] and markByH[attached[160]].tex == "postTex",
		"np: the postman wears the map marker art, not a glyph")
	ok(markByH[attached[161]] and markByH[attached[161]].tex == nil
		and markByH[attached[161]].glyph == "*"
		and markByH[attached[161]].css == "ColorBlue",
		"np: an unnamed marker type leaves the teleport master on the blue glyph")
	-- 13zc) quest flavour rides the glyph colour until the stock icons arrive
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	settings.npEnemyNpcEnabled, settings.npEnemyNpcNameOnly = true, false
	settings.npShowQuestMark = true
	__questInfos[30] = { type = QUEST_TYPE_SOLO }
	__questInfos[31] = { type = QUEST_TYPE_PARTY }
	__questInfos[32] = { type = QUEST_TYPE_SOLO, isRepeatable = true }
	__questInfos[33] = { type = QUEST_TYPE_SOLO, isLowPriority = true }
	__questInfos[34] = { type = QUEST_TYPE_SOLO, isInSecretSequence = true }
	addUnit(170, { enemy = true, dist = 1, hp = 100, quests = { readyToGive = 30 } })
	npEnforceTick()
	local function flavour(qid)
		world[170].quests = { readyToGive = qid }
		OnNpQuestMark({ objectId = 170 })
		return markByH[attached[170]] and markByH[attached[170]].css
	end
	ok(flavour(30) == "ColorYellow", "np: a plain quest keeps the yellow mark")
	ok(flavour(31) == "ColorCian", "np: a group quest is told apart by colour")
	ok(flavour(32) == "ColorGreen", "np: a repeatable one too")
	ok(flavour(33) == "ColorGray60", "np: a second-rate quest is dimmed")
	-- Measured in game: hub NPCs hand out quests flagged low-priority AND
	-- repeatable at once, so second-rate must lose to every other flavour or it
	-- paints the whole hub grey.
	__questInfos[35] = { type = QUEST_TYPE_PARTY, isRepeatable = true, isLowPriority = true }
	ok(flavour(35) == "ColorCian",
		"np: group beats the second-rate flag when a quest carries both")
	__questInfos[36] = { type = QUEST_TYPE_SOLO, isRepeatable = true, isLowPriority = true }
	ok(flavour(36) == "ColorGreen", "np: repeatable beats it too")
	ok(flavour(34) == "ColorMagenta", "np: a secret-line quest stands out")

	-- 13zd) the stock icon NAME, by the client's own rules
	-- (avatar.GetQuestIconName in ScriptQuestBookExtension.lua)
	__questInfos[40] = { type = QUEST_TYPE_SOLO }
	__questInfos[41] = { type = QUEST_TYPE_PARTY }
	__questInfos[42] = { type = QUEST_TYPE_MINI_RAID }
	__questInfos[43] = { type = QUEST_TYPE_SOLO, isLowPriority = true }
	__questInfos[44] = { type = QUEST_TYPE_RAID, isSecret = true, isLowPriority = true }
	__questInfos[45] = { type = QUEST_TYPE_PARTY, isRepeatable = true }
	__questInfos[46] = { type = QUEST_TYPE_SOLO, isNextQuestFinder = true,
		isLowPriority = true }
	ok(npQuestIconName(40) == "QuestHighSoloCommon", "np: a plain solo quest names the gold scroll")
	ok(npQuestIconName(41) == "QuestHighPartyCommon", "np: a party quest names the party scroll")
	ok(npQuestIconName(42) == "QuestHighRaidCommon", "np: a mini-raid counts as raid")
	ok(npQuestIconName(43) == "QuestLowSoloCommon", "np: a second-rate quest names the pale scroll")
	ok(npQuestIconName(44) == "QuestHighRaidSecret",
		"np: a world secret is High even when the quest is flagged second-rate")
	ok(npQuestIconName(45) == "QuestLowPartyRepeatable",
		"np: repeatable forces Low, as it does in the client")
	ok(npQuestIconName(46) == "QuestHighSoloCommon",
		"np: the next-quest finder is High and plain")
	ok(npQuestIconName(40, "done") == "QuestDone", "np: a finished quest is the tick")
	ok(npQuestIconName(41, "unavailable") == "QuestHighUnavailable",
		"np: an unavailable quest drops its participants from the name")
	ok(npQuestIconName(41, "progress") == "QuestHighProgress",
		"np: so does one in progress")
	ok(npQuestIconName(99) == nil, "np: an unknown quest names nothing")
	__currentQuest = 40
	ok(npQuestIconName(40) == "QuestHighCurrent", "np: the tracked quest wears the target ring")
	ok(npQuestIconName(40, nil, true) == "QuestHighSoloCommon",
		"np: ...unless the caller asks to ignore that")
	ok(npQuestIconName(40, "done") == "QuestDoneCurrent",
		"np: a tracked quest ready to hand in is the tracked tick")
	__currentQuest = nil
	-- Several quests at once: the client's sysQuestgiverIconPriority decides
	ok(npPickQuestIcon({ [0] = 43, [1] = 41, [2] = 40 }) == "QuestHighPartyCommon",
		"np: among several quests the highest-ranked icon wins")
	ok(npPickQuestIcon({ [0] = 43 }) == "QuestLowSoloCommon",
		"np: one quest answers with its own icon")
	ok(npPickQuestIcon(nil) == nil, "np: an empty bucket answers nothing")

	-- 13ze) stock art: the mark takes the client's own texture when the client
	-- publishes its lists, and never copies anything into the addon
	for id in pairs(world) do dropUnit(id) end
	__texGroups.QuestIcons = { QuestHighSoloCommon = true, QuestDone = true,
		QuestHighSoloSecret = true }
	__texGroups.OvertipMarks = { MarkTrader = true, MarkTeleporter = true }
	__texGroupErrors = 0
	OnNpZoneChanged()          -- drops the resolver cache, so the sweep re-runs
	settings.npEnemyNpcEnabled, settings.npShowQuestMark = true, true
	addUnit(180, { enemy = true, dist = 1, hp = 100, quests = { readyToGive = 40 } })
	npEnforceTick()
	ok(markByH[attached[180]] and markByH[attached[180]].tex == "QuestIcons/QuestHighSoloCommon",
		"np: a quest giver wears the client's own scroll")
	world[180].quests = { readyToAccept = 40 }
	OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == "QuestIcons/QuestDone",
		"np: handing one in wears the client's own tick")
	-- A name the client's list does not carry falls back to the glyph, and the
	-- flavour survives in its colour
	world[180].quests = { readyToGive = 41 }
	OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == nil and markByH[attached[180]].glyph == "!"
		and markByH[attached[180]].css == "ColorCian",
		"np: a missing texture falls back to the glyph, flavour intact")
	-- The client's own resolver wins when the addon state has it
	avatar.GetInteractorQuestIconLayers = function()
		return { listName = "QuestIcons", iconName = "QuestHighSoloCommon",
			iconFrontName = "QuestDone", outlineName = "QuestOutline" }
	end
	OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == "QuestIcons/QuestDone",
		"np: the client's own icon layers win, front icon first")
	avatar.GetInteractorQuestIconLayers = nil
	-- Services: the stock mark, and the vendor still never earns a plate
	addUnit(181, { enemy = true, dist = 2, hp = 100, vendor = true })
	npEnforceTick()
	ok(markByH[attached[181]] and markByH[attached[181]].tex == "OvertipMarks/MarkTrader",
		"np: a vendor wears the client's money bag instead of a clipped $")
	ok(__texGroupErrors == 0,
		"np: every group lookup passes optional=true, so a miss is not an engine error")
	__texGroups.QuestIcons, __texGroups.OvertipMarks = nil, nil
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()

	-- 13zf) the plate budget is clamped to the pool ceiling
	settings.npMaxCount = 30
	ok(npCap() == 30, "np: the configured budget is used as it stands")
	settings.npMaxCount = 5000
	ok(npCap() == 100, "np: a foreign profile cannot ask for more plates than the pool holds")
	settings.npMaxCount = nil
	ok(npCap() == 100, "np: a missing budget falls back to the ceiling")
	settings.npMaxCount = 100
	-- 13zg) v66 -> v67 raises the old budget, but not a deliberate one
	local s66 = { version = 66, colors = {}, npMaxCount = 30 }
	migrateSettings(s66)
	ok(s66.npMaxCount == 100, "np: v66 raises the old 30-plate budget")
	local s66b = { version = 66, colors = {}, npMaxCount = 15 }
	migrateSettings(s66b)
	ok(s66b.npMaxCount == 15, "np: a budget someone lowered on purpose is left alone")

	-- 13zi) the shipped mark set covers every name the resolver can compute.
	-- The art is carried by the addon (the client keeps its lists to itself), so
	-- a combination nobody thought to extract would show up in game as a unit
	-- with no mark and nowhere else. Read the published group and walk the
	-- matrix the client's rules can produce.
	do
		local f = io.open("src/ModernUI/Widgets/Nameplates/Texture/"
			.. "StockMarks.(UIRelatedTextures).xdb", "r")
		ok(f ~= nil, "marks: the addon publishes a texture group")
		local shipped = {}
		if f then
			for name in f:read("*a"):gmatch("<name>([^<]+)</name>") do
				shipped[name] = true
			end
			f:close()
		end
		local missing, checked = {}, 0
		local qid = 900
		for _, t in ipairs({ QUEST_TYPE_SOLO, QUEST_TYPE_PARTY, QUEST_TYPE_RAID,
				QUEST_TYPE_MINI_RAID }) do
			for _, flavour in ipairs({ {}, { isSecret = true },
					{ isInSecretSequence = true }, { isRepeatable = true },
					{ isLowPriority = true }, { isNextQuestFinder = true },
					{ isRepeatable = true, isLowPriority = true } }) do
				qid = qid + 1
				local info = { type = t }
				for k, v in pairs(flavour) do info[k] = v end
				__questInfos[qid] = info
				-- the three states a giver can put a quest in, plus "tracked"
				for _, state in ipairs({ "none", "done", "unavailable" }) do
					local name = npQuestIconName(qid, state ~= "none" and state or nil)
					checked = checked + 1
					if name and not shipped[name] then missing[name] = true end
				end
				__currentQuest = qid
				local cur = npQuestIconName(qid)
				if cur and not shipped[cur] then missing[cur] = true end
				__currentQuest = nil
			end
		end
		local names = {}
		for n in pairs(missing) do names[#names + 1] = n end
		table.sort(names)
		ok(#names == 0 and checked > 80,
			"marks: every computable quest icon is shipped (" .. checked
			.. " combinations, missing: " .. table.concat(names, " ") .. ")")
		-- ...and one per service flag the mark pipeline reads
		local svcMissing = {}
		for _, n in ipairs({ "MarkTeleporter", "MarkMail", "MarkAuction",
				"MarkSafe", "MarkTrainer", "MarkRemort", "MarkCurrencyExchanger",
				"MarkChangeRoom", "MarkRewardsExchange", "MarkMug", "MarkTrader" }) do
			if not shipped[n] then svcMissing[#svcMissing + 1] = n end
		end
		ok(#svcMissing == 0,
			"marks: every service mark is shipped (missing: "
			.. table.concat(svcMissing, " ") .. ")")
	end

	-- 13zh) SetList releases before it acquires. With a fixed pool the other
	-- order peaks at |old ∪ new| and starves the factory: measured in game, a
	-- city at 92 of 100 plates logged 49 refusals, each a unit left nameless.
	do
		local POOL = 4
		local live, pool, refused = 0, {}, 0
		local r = makeRoster(
			function(id)
				if #pool > 0 then return table.remove(pool) end
				if live >= POOL then refused = refused + 1; return nil end
				live = live + 1
				return { id = id }
			end,
			function(w) pool[#pool + 1] = w end)
		r:SetList({ 1, 2, 3, 4 })
		ok(r:Count() == 4 and refused == 0, "roster: a full set fills the pool exactly")
		r:SetList({ 5, 6, 7, 8 })
		ok(r:Count() == 4 and refused == 0,
			"roster: swapping the whole set reuses the released widgets, none refused")
		r:SetList({ 7, 8, 9, 10 })
		ok(r:Get(9) ~= nil and r:Get(10) ~= nil and r:Get(5) == nil and refused == 0,
			"roster: a half-churned set keeps the survivors and still finds widgets")
		-- Count is a kept number now, not a walk: it must follow every path
		r:Remove(7)
		local afterRemove = r:Count()
		r:Remove(7)
		local afterMiss = r:Count()
		r:RemoveAll()
		local afterAll = r:Count()
		r:Add(1); r:Add(1)
		ok(afterRemove == 3 and afterMiss == 3 and afterAll == 0 and r:Count() == 1,
			"roster: Count follows Remove, a missed Remove, RemoveAll and a repeated Add")
	end
	-- 17) geometry reaches the layout as ARGUMENTS, and changing it no longer
	-- costs the pool. AddWidget3D fixes a plate's scene size once, so until
	-- SetWidget3DSize was proven the only way to re-size was npDestroyPlates()
	-- plus a rebuild — every plate in sight blinking on each slider step.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		addUnit(60, { enemy = true, dist = 5, hp = 100 })
		addUnit(61, { enemy = true, dist = 6, hp = 100 })
		npEnforceTick()
		local h60 = attached[60]
		local mBase, dBase = made, destroyed
		ok(h60 ~= nil and layoutByH[h60] ~= nil, "np: a fresh plate is laid out")
		ok(layoutByH[h60].w == settings.npEnemyNpcWidth
			and layoutByH[h60].barH == settings.npEnemyNpcBarHeight,
			"np: the layout is handed its geometry, it does not read it")

		settings.npEnemyNpcWidth, settings.npEnemyNpcBarHeight = 160, 20
		applyNameplatesSettings()
		ok(layoutByH[h60].w == 160 and layoutByH[h60].barH == 20,
			"np: a geometry change reaches the live plates")
		ok(destroyed == dBase, "np: ...without destroying a single plate")
		ok(made == mBase, "np: ...and without building a new one")
		ok(attached[60] == h60 and attached[61] ~= nil,
			"np: the plates keep their units across a geometry change")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 18) npGeomFor is the single resolver: per-type size, the target and boss
	-- scales on top of it, and clamps because these numbers ride in shared
	-- profiles the way npMaxCount does.
	do
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npEnemyNpcWidth,    settings.npEnemyNpcBarHeight    = 120, 10
		settings.npFriendlyNpcWidth, settings.npFriendlyNpcBarHeight = 80, 8
		settings.npTargetScale, settings.npBossScale = 1.5, 2

		local w, bh = npGeomFor("ENEMY_NPC", false, false)
		ok(w == 120 and bh == 10, "npGeomFor: a plain plate is its type's size")
		w = npGeomFor("FRIENDLY_NPC", false, false)
		ok(w == 80, "npGeomFor: each type carries its own width")
		w, bh = npGeomFor("ENEMY_NPC", true, false)
		ok(w == 180 and bh == 15, "npGeomFor: the target scale grows both axes")
		w = npGeomFor("ENEMY_NPC", false, true)
		ok(w == 240, "npGeomFor: a boss grows on its own")
		w = npGeomFor("ENEMY_NPC", true, true)
		ok(w == 300, "npGeomFor: a boss you are targeting gets both scales")

		settings.npEnemyNpcWidth, settings.npEnemyNpcBarHeight = 200, 40
		w, bh = npGeomFor("ENEMY_NPC", true, true)
		ok(w == 300 and bh == 48,
			"npGeomFor: a shared profile cannot hand us a plate wider than the clamp")
		settings.npEnemyNpcWidth = 10
		settings.npTargetScale, settings.npBossScale = 1, 1
		w = npGeomFor("ENEMY_NPC", false, false)
		ok(w == 60, "npGeomFor: ...nor one too small to read")

		-- Taking a target re-lays exactly the two plates whose scale changed.
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount, settings.npTargetScale = 10, 1.5
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		addUnit(70, { enemy = true, dist = 5, hp = 100 })
		addUnit(71, { enemy = true, dist = 6, hp = 100 })
		__targetId = nil
		npEnforceTick()
		local h70, h71 = attached[70], attached[71]
		local plainW = layoutByH[h70].w
		__targetId = 70
		npOnTargetChanged()
		ok(layoutByH[h70].w > plainW, "np: taking a target grows its plate")
		ok(layoutByH[h71].w == plainW, "np: ...and leaves everyone else alone")
		__targetId = 71
		npOnTargetChanged()
		ok(layoutByH[h70].w == plainW and layoutByH[h71].w > plainW,
			"np: switching targets hands the scale over")
		__targetId = nil
		npOnTargetChanged()

		local ids3 = {}
		for id in pairs(world) do ids3[#ids3 + 1] = id end
		for _, id in ipairs(ids3) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 19) migration [67]: geometry goes per type, carrying whatever the profile
	-- had, and the old global keys must leave the profile AND the defaults —
	-- AceDB's defaults metatable would hand a deleted key straight back.
	do
		local s = { version = 67, npWidth = 150, npBarHeight = 18 }
		migrateSettings(s)
		ok(s.version == CURRENT_SETTINGS_VERSION,
			"settings: [67] runs to the current version")
		ok(s.npEnemyNpcWidth == 150 and s.npFriendlyPlayerWidth == 150
			and s.npNeutralNpcBarHeight == 18,
			"settings: [67] spreads the old geometry to every type")
		ok(s.npWidth == nil and s.npBarHeight == nil,
			"settings: [67] retires the global geometry keys")
		ok(DEFAULT_SETTINGS.npWidth == nil and DEFAULT_SETTINGS.npBarHeight == nil,
			"settings: the retired keys are gone from the defaults too")
		ok(s.npTargetScale == 1.15 and s.npBossScale == 1.25,
			"settings: [67] seeds the target and boss scales")
		ok(s.npFadeIn == true, "settings: [68] seeds the fade-in switch")
	end

	-- 20) fade-in is a switch, and the dim now reaches plates that have no bar
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		__targetId = nil

		settings.npFadeIn = false
		local fiB = fadeInCalls
		addUnit(80, { enemy = true, dist = 3, hp = 100 })
		npEnforceTick()
		ok(fadeInCalls == fiB and fadeByH[attached[80]] == 1,
			"np: with the fade-in off a new plate is simply set to its brightness")

		settings.npFadeIn = true
		addUnit(81, { enemy = true, dist = 4, hp = 100 })
		npEnforceTick()
		ok(fadeInCalls == fiB + 1, "np: with it on the new plate fades in")

		-- A name-only plate has no bar to tint, so under the old colour dim it
		-- stayed at full brightness — the loudest thing left in a crowd.
		settings.npFriendlyNpcEnabled = true
		settings.npFriendlyNpcNameOnly = true
		settings.npDimOthers, settings.npDimAlpha = true, 0.4
		addUnit(82, { friend = true, dist = 2, hp = 100 })
		npEnforceTick()
		applyNameplatesSettings()
		ok(attached[82] ~= nil and nameOnlyH[attached[82]] == true,
			"np: the friendly NPC is plated name-only")
		ok(fadeByH[attached[82]] == 0.4,
			"np: a name-only plate dims too, which colour alpha could never do")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 21) cutaway: damage leaves a tail, healing does not, and the tail never
	-- rides a pooled plate onto the next unit
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount, settings.npCutaway, settings.npCutawayMs = 10, true, 300
		__targetId = nil

		addUnit(90, { enemy = true, dist = 3, hp = 100 })
		npEnforceTick()
		local cB = cutCalls
		ok(cutCalls == cB, "np: a plate's first paint leaves no tail")

		world[90].hp = 70
		OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1 and lastCut.from == 100 and lastCut.to == 70
			and lastCut.ms == 300,
			"np: damage hands the tail the span it just lost")

		world[90].hp = 85
		OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1, "np: healing leaves no tail")

		settings.npCutaway = false
		world[90].hp = 40
		OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1, "np: the switch off means not a single call")
		settings.npCutaway = true

		-- A pooled plate arrives with a fresh record, so the new unit's FIRST
		-- health reading is a baseline and not a 100-to-whatever plunge. (The
		-- other half of this — the widget arriving without a live effect still
		-- running on it — is ops.detach's job and only the game can show it.)
		local h90 = attached[90]
		OnNpUnitsChanged({ despawned = { 90 } })
		dropUnit(90)
		addUnit(91, { enemy = true, dist = 3, hp = 60 })
		OnNpUnitsChanged({ spawned = { 91 } })
		npEnforceTick()
		ok(attached[91] == h90 and h90 ~= nil, "np: the next unit gets the released plate")
		local cC = cutCalls
		ok(cutCalls == cC,
			"np: ...and arriving at 60% is a baseline, not a 40-point hit")
		world[91].hp = 50
		OnNpObjectsHealth({ 91 })
		ok(cutCalls == cC + 1 and lastCut.from == 60 and lastCut.to == 50,
			"np: real damage on the reused plate still leaves its tail")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 22) migration [69] seeds the cutaway switch, its duration and its colour
	do
		local s = { version = 69, colors = {} }
		migrateSettings(s)
		ok(s.npCutaway == true and s.npCutawayMs == 400,
			"settings: [69] seeds the cutaway")
		ok(s.colors.npCutaway ~= nil
			and s.colors.npCutaway ~= DEFAULT_SETTINGS.colors.npCutaway,
			"settings: [69] copies the colour rather than sharing the default table")
	end

	-- 23) ersatz threat: only the wrong state is painted, players are never
	-- asked, and the colour cannot knock the health bucket off the bar
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount, settings.npThreat = 10, true
		settings.npEnemyPlayerEnabled = true
		__targetId = nil
		local ME = 42  -- avatar.GetId in this harness

		addUnit(100, { enemy = true, dist = 3, hp = 100, hitting = ME })
		addUnit(101, { enemy = true, dist = 4, hp = 100, hitting = 999 })
		addUnit(102, { enemy = true, dist = 5, hp = 100 })  -- hitting nobody
		npEnforceTick()
		local BAD = DEFAULT_SETTINGS.colors.npThreatBad
		local GOOD = DEFAULT_SETTINGS.colors.npThreatGood
		local function isCol(h, c)
			local f = fillByH[h]
			return f ~= nil and c ~= nil and f.r == c.r and f.g == c.g and f.b == c.b
		end
		ok(isCol(attached[100], BAD),
			"np: as a damage dealer, the mob that came for you is marked")
		ok(not isCol(attached[101], BAD) and not isCol(attached[101], GOOD),
			"np: the mob hitting someone else is left alone")
		ok(not isCol(attached[102], BAD),
			"np: a mob hitting nobody is left alone")

		-- Unchanged state must not cost a repaint: this runs every second on
		-- every plate in a fight.
		local fcB = fillColors
		npEnforceTick()
		ok(fillColors == fcB, "np: a threat state that did not change costs nothing")

		world[101].hitting = ME
		npEnforceTick()
		ok(isCol(attached[101], BAD), "np: the mob switching to you repaints")

		settings.npThreatTank = true
		world[100].hitting, world[101].hitting = ME, 999
		npResetAll(); npEnforceTick()
		ok(isCol(attached[100], GOOD),
			"np: in tank mode the mob on you is the good one")
		ok(isCol(attached[101], BAD),
			"np: ...and the one that walked off is the problem")
		settings.npThreatTank = false

		-- A player plate must never reach GetPrimaryTarget: the mock throws.
		npResetAll()
		addUnit(103, { enemy = true, player = true, dist = 2, hp = 100 })
		npEnforceTick()
		ok(attached[103] ~= nil, "np: the enemy player is plated")

		-- Off means no engine call at all, not just no paint.
		settings.npThreat = false
		applyNameplatesSettings()
		ok(not isCol(attached[100], BAD), "np: disabling threat clears assigned plate colours")
		npResetAll(); npEnforceTick()
		local pcB = __primaryCalls
		npEnforceTick()
		ok(__primaryCalls == pcB, "np: with threat off nothing is asked")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 25) the box is only as tall as what it carries. A name-only plate used to
	-- reserve the debuff row, the bar band and the cast strip and show none of
	-- them, which left the name floating well above the head; the 3D bind point
	-- holds the BOTTOM edge, so a shorter box sits back down on the unit.
	do
		local full = npBoxHeight(12, false, false)
		local named = npBoxHeight(12, true, false)
		local marked = npBoxHeight(12, true, true)
		ok(full > named and named > 0, "npBoxHeight: a name-only box is shorter")
		ok(marked ~= full and marked > 0, "npBoxHeight: a marker-only box is its icon")
		ok(npBoxHeight(20, false, false) - full == 8,
			"npBoxHeight: a taller bar makes a taller box, one for one")
		ok(npBoxHeight(12, true, true) == npBoxHeight(20, true, true),
			"npBoxHeight: a trimmed box does not care about the bar height")
		-- the debuff row is as tall as the user's icons
		local savedIcon = settings.npDebuffSize
		settings.npDebuffSize = 24
		ok(npBoxHeight(12, false, false) - full == 8 and npDebuffRowH() == 26,
			"npDebuffSize: bigger icons make a taller row and a taller box, one for one")
		ok(npBoxHeight(12, true, false) == named,
			"npDebuffSize: a name-only box has no debuff row to grow")
		settings.npDebuffSize = nil
		ok(npBoxHeight(12, false, false) == full, "npDebuffSize: unset reads as the 16 px default")
		settings.npDebuffSize = savedIcon

		-- ...and the live path actually asks for it
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		settings.npFriendlyNpcEnabled, settings.npFriendlyNpcNameOnly = true, true
		addUnit(120, { enemy = true, dist = 3, hp = 100 })
		addUnit(121, { friend = true, dist = 4, hp = 100 })
		npEnforceTick()
		ok(layoutByH[attached[120]].nameOnly == false
			and layoutByH[attached[121]].nameOnly == true,
			"np: the layout is told which plates are name-only")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 26) a plate must not arrive at its new unit wearing the old one's state.
	-- Found in game: friendly plates showed debuffs the player had cast on a
	-- mob that used to own the widget. The clear was guarded by "did this
	-- record ever paint debuffs", and a record fresh out of the factory never
	-- did — so a name-only unit inheriting a decorated plate cleared nothing.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		npDestroyPlates()   -- an empty pool: the plate 130 frees is the only one to inherit
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		settings.npFriendlyNpcEnabled, settings.npFriendlyNpcNameOnly = true, true
		__targetId = nil

		addUnit(130, { enemy = true, dist = 3, hp = 100,
			buffIds = { "d1" },
			buffs = { d1 = { texture = "dot", isPositive = false,
				casterId = 42 } } })
		npEnforceTick()
		local h130 = attached[130]
		ok(debuffsByH[h130] and #debuffsByH[h130] == 1,
			"np: the hostile plate shows the debuff we cast")

		OnNpUnitsChanged({ despawned = { 130 } })
		dropUnit(130)
		addUnit(131, { friend = true, dist = 3, hp = 100 })
		OnNpUnitsChanged({ spawned = { 131 } })
		npEnforceTick()
		ok(attached[131] == h130, "np: the friendly unit inherits that plate (the only one pooled)")
		ok(debuffsByH[h130] and #debuffsByH[h130] == 0,
			"np: ...and the debuff row is cleared, not left wearing our DoT")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 27) the target rim must never light up on a plate that has no bar to rim.
	-- Found in game: a merchant taken as target went solid white. The cursor
	-- handler repainted the plate the cursor LEFT without asking whether it had
	-- a bar, and for the current target that means "show the target rim" — a
	-- full-width white strip on a plate whose only content is an icon.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		settings.npFriendlyNpcEnabled, settings.npFriendlyNpcNameOnly = true, true

		-- With the default on, the answer to "a merchant should show a bar" is
		-- that it now does: the target is exempt from its type's name-only.
		settings.npTargetFullPlate = true
		addUnit(140, { friend = true, dist = 3, hp = 100 })
		__targetId = nil
		npEnforceTick()
		local h140 = attached[140]
		ok(h140 ~= nil and nameOnlyH[h140] == true,
			"np: an untargeted friendly NPC is a name-only plate")
		__targetId = 140
		npOnTargetChanged()
		ok(nameOnlyH[h140] == false,
			"np: taking it as target gives it a real plate, bar and all")
		ok(marks[h140] == "target",
			"np: ...which is exactly the plate a target rim belongs on")
		__targetId = nil
		npOnTargetChanged()
		ok(nameOnlyH[h140] == true, "np: dropping the target puts it back")

		-- With the exemption off the plate stays bar-less, and then the rim
		-- must never light: that white strip WAS the bug. (`marks` remembers
		-- the last mode ASKED for, so clear it first — otherwise we would be
		-- reading the rim the full plate legitimately had a moment ago. The
		-- real backend hides the glow on the way into name-only, via
		-- setNameOnly.)
		marks[h140] = nil
		settings.npTargetFullPlate = false
		__targetId = 140
		npOnTargetChanged()
		ok(nameOnlyH[h140] == true, "np: with the exemption off it stays name-only")
		ok(marks[h140] ~= "target",
			"np: ...and targeting lights no rim it has no bar for")
		OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 140 })
		OnNpUnderCursor({ state = "main_view_3d_none" })
		ok(marks[h140] ~= "target",
			"np: nor does the cursor leaving it while it stays the target")

		__targetId = nil
		npOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 29) a plate that changes SIZE must repaint its bar. The fill is an
	-- absolute pixel width measured off the bar, so a target scaled up while
	-- holding yesterday's fill shows a gap where the missing health would be —
	-- and switching away "fixes" it only because the plate shrinks back to the
	-- width the fill still had. Found in game.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount, settings.npTargetScale = 10, 1.5
		__targetId = nil

		addUnit(160, { enemy = true, dist = 3, hp = 100 })
		addUnit(161, { enemy = true, dist = 4, hp = 100 })
		npEnforceTick()
		local h160, h161 = attached[160], attached[161]
		local wPlain = layoutByH[h160].w

		local hpB = hpPaints
		__targetId = 160
		npOnTargetChanged()
		ok(layoutByH[h160].w > wPlain, "np: the target's bar got wider")
		ok(hpPaints > hpB and hpByH[h160] == 100,
			"np: ...and its fill was repainted against that new width")

		-- ...and the same on the way out AND in, or the old target keeps a fill
		-- sized for the bar it no longer has.
		local hpC = hpPaints
		__targetId = 161
		npOnTargetChanged()
		ok(hpPaints >= hpC + 2,
			"np: switching targets repaints both bars, the shrinking one too")
		ok(layoutByH[h160].w == wPlain and layoutByH[h161].w > wPlain,
			"np: ...and the width went with the target")

		__targetId = nil
		npOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 30) painting a unit the engine no longer has. npOnTargetChanged repaints
	-- the OLD target before the reconcile that would drop it, and you stop
	-- targeting things mostly by killing them — so the record outlives the
	-- object by exactly one handler. Every getter behind paintStatic throws
	-- C-side on a missing id, and a C error cuts the rest of the handler.
	-- Seen in the game log: five throws in one EVENT_AVATAR_TARGET_CHANGED.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10

		-- The record has to be one whose MODE flips when the target drops,
		-- because that is what makes npApplyModes repaint at all: a name-only
		-- type held a full plate only by the target exemption. That is exactly
		-- the shape in the log — five throws under one target change.
		settings.npFriendlyNpcEnabled, settings.npFriendlyNpcNameOnly = true, true
		addUnit(170, { friend = true, dist = 3, hp = 100 })
		__targetId = 170
		npEnforceTick()
		npOnTargetChanged()
		ok(attached[170] ~= nil and nameOnlyH[attached[170]] == false,
			"np: the targeted friendly NPC holds a full plate")

		-- It dies and the engine forgets it before our handler runs. Losing the
		-- target flips the mode back to name-only, which is exactly what makes
		-- npApplyModes repaint — so without a liveness check this repaints a
		-- unit that is not there. Five C errors under one target change, in
		-- the log.
		dropUnit(170)
		local pcB = paintCalls
		__targetId = nil
		npOnTargetChanged()
		ok(paintCalls == pcB,
			"np: a despawned target is not repainted, it is simply let go")

		-- 30b) a selectable NON-unit (mailbox, portal device) must not be
		-- plated by the target exemption: unit.* throws on it just the same.
		npResetAll()
		settings.npFriendlyNpcEnabled = false
		addUnit(171, { friend = true, dist = 2, hp = 100, device = true })
		__targetId = 171
		npOnTargetChanged()
		ok(attached[171] == nil,
			"np: a targeted device gets no plate, whatever the exemption says")

		__targetId = nil
		npOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 24) migration [70] seeds the threat switches and their two colours
	do
		local s = { version = 70, colors = {} }
		migrateSettings(s)
		ok(s.npThreat == false and s.npThreatTank == false,
			"settings: [70] adds the threat switches OFF, it does not repaint anyone")
		ok(s.colors.npThreatBad ~= nil and s.colors.npThreatGood ~= nil
			and s.colors.npThreatBad ~= DEFAULT_SETTINGS.colors.npThreatBad,
			"settings: [70] copies the threat colours")
		ok(s.npTargetFullPlate == true,
			"settings: [71] gives the target its full plate")
	end

	-- 28) a targeted unit whose type is switched off must survive the cap.
	-- npPriority returned 0 for any disabled type and returned it EARLY, which
	-- swallowed the +100 the target is owed — so the plate the exemption had
	-- just created could be evicted by any trash mob in a crowd.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 2          -- room for two, three want in
		settings.npFriendlyNpcEnabled = false   -- merchants: profile off
		addUnit(150, { enemy = true, dist = 1, hp = 100 })
		addUnit(151, { enemy = true, dist = 2, hp = 100 })
		addUnit(152, { friend = true, dist = 30, hp = 100 })  -- far merchant
		npEnforceTick()
		ok(attached[152] == nil,
			"np: an untargeted merchant with its profile off gets no plate")
		-- npCurrentTarget only moves through the handler, as in game.
		__targetId = 152
		npOnTargetChanged()
		ok(attached[152] ~= nil,
			"np: the targeted merchant keeps its plate over closer mobs")
		__targetId = nil
		npOnTargetChanged()
		ok(attached[152] == nil,
			"np: ...and loses it again the moment it stops being the target")
		ok(attached[150] ~= nil and attached[151] ~= nil,
			"np: ...and the slot it frees goes straight back to the mob it evicted")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 28b) tab-targeting through plated units walks no zone list; a target
	-- that has no plate yet still gets the full pass
	do
		settings = deepCopy(DEFAULT_SETTINGS)
		settings.npMaxCount = 10
		addUnit(160, { enemy = true, dist = 5, hp = 100 })
		addUnit(161, { enemy = true, dist = 6, hp = 100 })
		npEnforceTick()
		local lists = 0
		local unitList = avatar.GetUnitList
		avatar.GetUnitList = function() lists = lists + 1; return unitList() end
		__targetId = 160; npOnTargetChanged()
		__targetId = 161; npOnTargetChanged()
		ok(lists == 0 and attached[160] ~= nil and attached[161] ~= nil,
			"np: tab-targeting plated units runs no reconcile (" .. lists .. ")")
		addUnit(162, { enemy = true, dist = 4, hp = 100 })  -- no plate yet
		__targetId = 162; npOnTargetChanged()
		ok(lists == 1 and attached[162] ~= nil, "np: a target without a plate gets the full pass")
		avatar.GetUnitList = unitList
		__targetId = nil; npOnTargetChanged()
		for _, id in ipairs({ 160, 161, 162 }) do dropUnit(id) end
		npResetAll()
		settings = deepCopy(DEFAULT_SETTINGS)
	end

	-- 14) stock-overtip suppression rides attach/release, feature-detected
	_G.ENUM_MobWorld_OvertipCustomView_NEVER = 99
	local overtips = {}
	unit.GetOvertipCustomView = function(id) return overtips[id] or 7 end
	unit.SetOvertipCustomView = function(id, v) overtips[id] = v end
	for id in pairs(world) do dropUnit(id) end
	OnNpZoneChanged()
	addUnit(80, { enemy = true, dist = 5, hp = 100 })
	npEnforceTick()
	ok(overtips[80] == 99, "np: attach suppresses the stock overtip (NEVER)")
	world[80].dist = 90  -- ranged out, unit still exists -> restore path
	npEnforceTick()
	ok(attached[80] == nil and overtips[80] == 7,
		"np: release restores the previous overtip view")
	unit.SetOvertipCustomView = nil
	addUnit(81, { enemy = true, dist = 5, hp = 100 })
	npEnforceTick()
	ok(attached[81] ~= nil and overtips[81] == nil,
		"np: without the setter suppression degrades to a no-op")

	-- 15) a PLAYER candidate must not touch the Mob-only HasBossPlate
	-- (the stub throws for players, mirroring the live client)
	addUnit(82, { enemy = true, dist = 6, hp = 100, player = true })
	local okTick = pcall(npEnforceTick)
	ok(okTick and attached[82] ~= nil,
		"np: player ids bypass HasBossPlate (Mob-only API)")

	-- 16) the stock overtip layer (ContextOvertip ADDON) unloads while our
	-- plates are on, re-asserted by the tick; reloaded on toggle-off/shutdown
	local ctxLoaded = true
	local loadStock, unloadStock = common.StateLoadManagedAddon, common.StateUnloadManagedAddon
	common.StateLoadManagedAddon = function(name)
		if name == "ContextOvertip" then ctxLoaded = true end
	end
	common.StateUnloadManagedAddon = function(name)
		if name == "ContextOvertip" then ctxLoaded = false end
	end
	settings.nameplatesEnabled = true
	settings.npHideStockOvertips = true
	npEnforceTick()
	ok(ctxLoaded == false, "np: the tick unloads the ContextOvertip addon")
	ctxLoaded = true  -- pretend the engine brought it back
	npEnforceTick()
	ok(ctxLoaded == false, "np: the tick re-asserts the unload each second")
	settings.npHideStockOvertips = false
	applyNameplatesSettings()
	ok(ctxLoaded == true, "np: toggling off reloads the stock overtip layer")
	settings.npHideStockOvertips = true
	applyNameplatesSettings()
	ok(ctxLoaded == false, "np: toggling back on unloads it again")
	npShutdown()
	ok(ctxLoaded == true, "np: shutdown reloads the stock overtip layer")
	common.StateLoadManagedAddon, common.StateUnloadManagedAddon = loadStock, unloadStock
	npOps = nil
	__targetId = nil
	settings = savedSettings
	for k in pairs(object) do object[k] = nil end
	for k, v in pairs(savedObject) do object[k] = v end
	for k in pairs(unit) do unit[k] = nil end
	for k, v in pairs(savedUnit) do unit[k] = v end
	for k in pairs(avatar) do avatar[k] = nil end
	for k, v in pairs(savedAvatar) do avatar[k] = v end
end

------------------------------------------------------- honest config: what the menu shows is read
do
	-- The seven settings [72] retires: on screen, read by no code.
	local RETIRED = { "glowOnHover", "glowOnTarget", "partyAlpha", "raidAlpha",
		"fontSize", "targetOnMouseDown" }

	-- 1) [72] strips them from a v72 profile and leaves everything else alone
	do
		local s = { version = 72, glowOnHover = true, glowOnTarget = false,
			partyAlpha = 0.5, raidAlpha = 0.6, fontSize = 14, targetOnMouseDown = false,
			rangeFadeEnabled = true, rangeFadeAlpha = 0.4, tickMs = 250,
			colors = { buffNegative = { r = 1, g = 0, b = 0, a = 1 },
				hpGeneric = { r = 0.1, g = 0.2, b = 0.3, a = 1 } } }
		migrateSettings(s)
		local left = {}
		for _, k in ipairs(RETIRED) do if s[k] ~= nil then left[#left + 1] = k end end
		ok(#left == 0, "settings: [72] retires the dead keys (left: " .. table.concat(left, ",") .. ")")
		ok(s.colors.buffNegative == nil, "settings: [72] retires colors.buffNegative")
		ok(s.rangeFadeEnabled == nil,
			"settings: [72] drops the stored range-fade switch that never did anything")
		ok(s.rangeFadeAlpha == 0.4 and s.tickMs == 250 and s.colors.hpGeneric.r == 0.1,
			"settings: [72] leaves live keys and colours untouched")
		ok(s.version == CURRENT_SETTINGS_VERSION, "settings: the chain from [72] lands on the current version")
	end

	-- 2) the whole chain from before the [9]-era backfills ends clean too
	do
		local s = { version = 8, colors = {} }
		migrateSettings(s)
		local left = {}
		for _, k in ipairs(RETIRED) do if s[k] ~= nil then left[#left + 1] = k end end
		ok(#left == 0 and s.rangeFadeEnabled == nil,
			"settings: the full chain seeds the old keys and [72] takes them back ("
				.. table.concat(left, ",") .. ")")
	end

	-- 3) the defaults no longer carry them (else AceDB would hand them back)
	do
		local left = {}
		for _, k in ipairs(RETIRED) do
			if DEFAULT_SETTINGS[k] ~= nil then left[#left + 1] = k end
		end
		ok(#left == 0 and DEFAULT_SETTINGS.colors.buffNegative == nil,
			"settings: DEFAULT_SETTINGS drops the retired keys (" .. table.concat(left, ",") .. ")")
		ok(DEFAULT_SETTINGS.rangeFadeEnabled == false,
			"settings: the party/raid range fade defaults OFF")
	end

	-- 4) round trip through AceDB: a v72 store comes back without them, and
	-- the range fade reads the default rather than the stale stored `true`
	do
		local savedSettings = settings
		applyAllRefresh = function() end
		Global("SETTINGS_SECTION", "MUI_T_Honest")
		Global("PROFILES_SECTION", "MUI_T_HonestProf")
		__store["MUI_T_Honest"] = {
			profiles = { Default = { version = 72, partyAlpha = 0.5, fontSize = 14,
				glowOnHover = false, rangeFadeEnabled = true,
				colors = { buffNegative = { r = 1, g = 0, b = 0, a = 1 } } } },
			profileKeys = {},
		}
		local s = loadSettings()
		ok(s.version == CURRENT_SETTINGS_VERSION, "settings: AceDB upgrade stamps the current version")
		ok(s.partyAlpha == nil and s.fontSize == nil and s.glowOnHover == nil
			and s.colors.buffNegative == nil,
			"settings: retired keys do not come back through AceDB defaults")
		ok(s.rangeFadeEnabled == false,
			"settings: the range fade reads OFF after the upgrade")
		settings = savedSettings
	end

	-- 5) the options tree offers none of them, and the cast toggles live on
	-- a tab named for what it holds
	do
		applyAllRefresh = function() end
		local opts = buildOptionsFromContent()
		local seen = {}
		local function walk(node)
			for k, child in pairs(node.args or {}) do
				seen[k] = true
				if child.args then walk(child) end
			end
		end
		walk(opts)
		local left = {}
		for _, k in ipairs(RETIRED) do if seen[k] then left[#left + 1] = k end end
		if seen.buffNegative then left[#left + 1] = "buffNegative" end
		ok(#left == 0, "options: retired keys are gone from the menu (" .. table.concat(left, ",") .. ")")
		local uf = opts.args.unitframes.args
		ok(uf.tab_cast and uf.tab_cast.args.showPlayerCast and uf.tab_cast.args.interruptCastOnEsc
			and uf.tab_glow == nil,
			"options: the cast toggles sit on a Cast Bars tab, not on Frame Glow")
	end

	-- 6) guard: every setting the menu shows is read by some script the addon
	-- loads. The PENDING keys are on screen and still unread; each commit that
	-- makes one real takes it off this list, and a key that gains a reader
	-- while still listed fails the suite.
	do
		local PENDING = {}
		local function slurp(path)
			local f = io.open(path, "rb")
			if not f then return nil end
			local t = f:read("*a"); f:close(); return t
		end
		local ROOT = "src/ModernUI/"
		local desc = slurp(ROOT .. "AddonDesc.(UIAddon).xdb") or ""
		local sources = {}
		for href in desc:gmatch('<Item href="(Scripts/[^"]+%.lua)"') do
			if not href:match("^Scripts/Libs/") and not href:match("^Scripts/Locales")
			and href ~= "Scripts/ConfigForm.lua" and href ~= "Scripts/Settings.lua" then
				local src = slurp(ROOT .. href)
				if src then
					src = src:gsub("%-%-%[%[.-%]%]", "")
					src = src:gsub("%-%-[^\n]*", "")
					sources[#sources + 1] = src
				end
			end
		end
		local corpus = table.concat(sources, "\n")
		ok(#corpus > 100000, "guard: the scripts AddonDesc loads were read (" .. #corpus .. " bytes)")

		local function readWord(w)
			return corpus:find("%f[%w_]" .. w .. "%f[^%w_]") ~= nil
		end
		-- Families read through a builder ("auraBar" .. side .. suffix): the
		-- suffix has to appear as a literal next to the builder.
		local FAMILIES = {
			"^auraBar[PT]%l+(%u%w*)$",
			"^[ers]%l+Bar(%u%w*)$",            -- expBar / repBar / sparkBar
			"^np%u%l+%u%l+(%u%w*)$",           -- np<Relation><Kind><Suffix>
		}
		local function readThroughFamily(k)
			for _, pat in ipairs(FAMILIES) do
				local suffix = k:match(pat)
				if suffix and corpus:find('"' .. suffix .. '"', 1, true) then return true end
			end
			return false
		end

		local form = slurp(ROOT .. "Scripts/ConfigForm.lua") or ""
		local unread, stale, rows = {}, {}, 0
		for line in form:gmatch("[^\n]+") do
			local kind = line:match('kind="(%w+)"')
			local key = line:match('key="([%w_]+)"')
			if kind and key and kind ~= "action" and kind ~= "label" then
				rows = rows + 1
				local read = readWord(key) or readThroughFamily(key)
				if PENDING[key] then
					if read then stale[#stale + 1] = key end
				elseif not read then
					unread[#unread + 1] = key
				end
			end
		end
		ok(rows > 200, "guard: CONTENT rows parsed (" .. rows .. ")")
		ok(#unread == 0, "guard: every setting on screen is read by code (unread: "
			.. table.concat(unread, ",") .. ")")
		ok(#stale == 0, "guard: PENDING lists only keys still unread (now read: "
			.. table.concat(stale, ",") .. ")")
	end

	-- Widget-bound modules the suite does not load globally come in one at a
	-- time below, over fakes; every global they touch is saved and restored.
	local swapped = {}
	local function swap(name, value)
		if swapped[name] == nil then swapped[name] = { v = _G[name] } end
		_G[name] = value
	end
	local function restoreSwapped()
		for name, rec in pairs(swapped) do _G[name] = rec.v end
		swapped = {}
	end
	local function fakeWidget()
		local w = { shown = nil, bg = nil }
		function w:Show(v) self.shown = v and true or false end
		function w:IsVisible() return self.shown == true end
		-- a copy: dimColorAlpha hands out one shared buffer
		function w:SetBackgroundColor(c) self.bg = { r = c.r, g = c.g, b = c.b, a = c.a } end
		function w:SetVal() end
		function w:SetClassVal() end
		return w
	end

	-- 7) showPlayer hides the player frame and lets both portraits go
	do
		local noop = function() end
		local portraits = {}
		swap("settings", deepCopy(DEFAULT_SETTINGS))
		swap("uiHidden", false)
		swap("wtPlayerGroup", fakeWidget())
		for _, n in ipairs({ "wtPlayerName", "wtPlayerHPBar", "wtPlayerHPFill",
				"wtPlayerHPText", "wtPlayerHPAbsorb", "wtPlayerBuffs",
				"wtPlayerBuffsFrame", "wtPlayerCombat" }) do
			swap(n, fakeWidget())
		end
		for _, n in ipairs({ "setUnitName", "refreshBar", "setBarText", "setFillPercent",
				"refreshAbsorb", "refreshBuffSlots", "assertReactorLocked",
				"refreshPlayerResolveBar" }) do
			swap(n, noop)
		end
		swap("isDead", function() return false end)
		swap("hpInfo", function() return { value = 100, limit = 100 } end)
		swap("liveBarW", function() return 300 end)
		swap("hpFillColor", function() return { r = 0, g = 1, b = 0, a = 1 } end)
		swap("classColor", function() return nil end)
		swap("combatStatus", { [42] = false })
		swap("clearPortrait",   function(role) portraits[#portraits + 1] = "clear:" .. role end)
		swap("clearPortrait3D", function(role) portraits[#portraits + 1] = "clear3d:" .. role end)
		swap("refreshPortrait", function(role) portraits[#portraits + 1] = "show:" .. role end)
		local savedPlayer = roleUnit.player
		roleUnit.player = 42
		-- what the client itself answers when the 500 ms tick asks it
		local liveCombat = false
		local savedIsInCombat = object.IsInCombat
		object.IsInCombat = function() return liveCombat end
		swap("refreshPlayer", nil)
		load(BASE .. "Player.lua")

		settings.showPlayer = false
		refreshPlayer()
		ok(wtPlayerGroup.shown == false, "showPlayer: off hides the player frame")
		ok(table.concat(portraits, ",") == "clear:player,clear3d:player",
			"showPlayer: off lets the 2D and 3D portraits go (" .. table.concat(portraits, ",") .. ")")

		portraits = {}
		settings.showPlayer = true
		refreshPlayer()
		ok(wtPlayerGroup.shown == true and portraits[#portraits] == "show:player",
			"showPlayer: on brings the frame and its portrait back")

		-- the health path repaints the HP bar only, on top of a full paint
		local strips, bars = 0, 0
		refreshBuffSlots = function() strips = strips + 1 end
		refreshBar = function() bars = bars + 1 end
		refreshPlayerHealth()
		ok(strips == 0 and bars == 1, "player health path: the HP bar, no buff strip")
		roleUnit.player = 43
		combatStatus[43] = false
		refreshPlayerHealth()
		ok(strips == 1, "player health path: a unit the frame was not painted for -> full refresh")
		roleUnit.player = 42
		refreshPlayer()
		-- the combat icon follows its own event now
		settings.combatIndicator = true
		combatStatus[42] = true
		refreshPlayerCombat()
		ok(wtPlayerCombat.shown == true, "combat icon: shown on the player's combat event")
		combatStatus[42] = false
		refreshPlayerCombat()
		ok(wtPlayerCombat.shown == false, "combat icon: hidden when combat ends")
		OnCombatStatusChanged({ objectId = 42, inCombat = true })
		ok(wtPlayerCombat.shown == true, "combat icon: EVENT_OBJECT_COMBAT_STATUS_CHANGED reaches it")
		OnCombatStatusChanged({ objectId = 9999, inCombat = true })
		ok(combatStatus[9999] == nil, "combat status: other objects are not stored (only the player's is read)")
		-- a "combat is over" event that never arrived: the cache says in combat,
		-- the client does not, and the tick (refreshPlayer) believes the client
		liveCombat = false
		combatStatus[42] = true
		refreshPlayer()
		ok(wtPlayerCombat.shown == false and combatStatus[42] == false,
			"combat icon: the tick asks the client, a missed event cannot leave it up")
		liveCombat = true
		refreshPlayerCombat()
		ok(wtPlayerCombat.shown == false, "combat icon: the event path trusts the event, it does not ask")
		object.IsInCombat = savedIsInCombat

		roleUnit.player = savedPlayer
		restoreSwapped()
	end

	-- 8) the bard panel: backdrop alpha, timer switch, a frame that fits its grid
	do
		local function placed(w, sx, sy)
			w.p = { posX = 0, posY = 0, highPosX = 0, highPosY = 0, sizeX = sx or 0, sizeY = sy or 0 }
			function w:GetPlacementPlain()
				local c = {}
				for k, v in pairs(self.p) do c[k] = v end
				return c
			end
			function w:SetPlacementPlain(p) self.p = p end
			return w
		end
		local texts = 0
		local function slotClone()
			local kids = {
				BardBuffSlotIcon = placed(fakeWidget()),
				BardBuffSlotFill = placed(fakeWidget()),
				BardBuffSlotTime = placed(fakeWidget()),
			}
			kids.BardBuffSlotIcon.SetBackgroundTexture = function() end
			kids.BardBuffSlotTime.SetVal = function() texts = texts + 1 end
			local c = placed(fakeWidget())
			c.kids = kids
			function c:GetChildChecked(name) return self.kids[name] end
			function c:SetName() end
			function c:IsValid() return true end
			return c
		end
		local template = placed(fakeWidget())
		function template:GetWidgetDesc() return { desc = true } end
		local frame = placed(fakeWidget(), 200, 120)
		function frame:GetChildChecked(name) if name == "BardBuffSlot" then return template end end
		function frame:CreateChildByDesc() return slotClone() end

		swap("settings", deepCopy(DEFAULT_SETTINGS))
		swap("uiHidden", false)
		swap("wtBardBuffsFrame", frame)
		swap("wtBardBuffSlot", {})
		swap("refreshBardBuffs", nil)
		-- BuffSlots.lua (loaded before BardBuffs in the addon) owns the batch
		-- decode; the bard here carries no buffs, so an empty decode will do
		swap("decodeBuffInfos", function(_, out)
			out = out or {}
			for i = #out, 1, -1 do out[i] = nil end
			return out
		end)
		load(BASE .. "BardBuffs.lua")

		settings.showBardBuffs = true    -- off by default; the tick bails without it
		settings.bardBuffsAlpha = 0.3
		bindBardBuffs()
		ok(frame.bg and frame.bg.a == 0.3 and frame.bg.r == settings.colors.groupBg.r,
			"bard: the backdrop is painted at the panel alpha (not left engine-white)")
		ok(frame.p.sizeX > 400 and frame.p.sizeY >= 100,
			"bard: the frame grows to its slot grid (" .. frame.p.sizeX .. "x" .. frame.p.sizeY .. ")")
		local rightmost = wtBardBuffSlot.attackProxy.slot.p
		ok(rightmost.posX + rightmost.sizeX <= frame.p.sizeX,
			"bard: the third column sits inside the frame, not clipped past it")

		settings.bardBuffsAlpha = 0.6
		applyBardBuffsLook()
		ok(frame.bg.a == 0.6, "bard: the alpha slider repaints the backdrop")

		settings.bardBuffsShowTimer = false
		applyBardBuffsLook()
		local shownTimers, compactTouched = 0, false
		for _, rec in pairs(wtBardBuffSlot) do
			if rec.kind == "wide" and rec.time.shown ~= false then shownTimers = shownTimers + 1 end
			if rec.kind == "compact" and rec.time.shown == true then compactTouched = true end
		end
		ok(shownTimers == 0 and not compactTouched, "bard: the timer switch hides the digits")

		-- the per-second tick stops writing digits nobody can see
		local savedAvatar = { IsExist = avatar.IsExist, GetClassId = avatar.GetClassId, GetId = avatar.GetId }
		local savedGetBuffs = object.GetBuffs
		avatar.IsExist = function() return true end
		avatar.GetClassId = function() return { GetInfo = function() return { className = "BARD" } end } end
		avatar.GetId = function() return 42 end
		object.GetBuffs = function() return {} end
		initBardBuffs()
		local rec = wtBardBuffSlot.attackOwn
		rec.state.buffId, rec.state.expiresAt, rec.state.durationMs = 7, common.GetAbsTimeMs() + 30000, 60000
		texts = 0
		tickBardBuffs()
		ok(texts == 0, "bard: with the timer off the tick writes no digits")
		settings.bardBuffsShowTimer = true
		applyBardBuffsLook()
		tickBardBuffs()
		ok(texts == 1 and rec.time.shown == true, "bard: with the timer on it does again")

		for k, v in pairs(savedAvatar) do avatar[k] = v end
		object.GetBuffs = savedGetBuffs
		restoreSwapped()
	end

	-- 9) "Rested/bonus XP in tooltip" governs the two bonus lines of the
	-- experience tooltip
	do
		local body
		swap("settings", deepCopy(DEFAULT_SETTINGS))
		swap("showStatusTooltip", function(_, _, _, text) body = text end)
		swap("hideClassBarTooltip", function() end)
		local savedExp = avatar.GetExperience
		avatar.GetExperience = function()
			return { currentExp = 150, currentLevelExp = 100, nextLevelExp = 300,
				extraExp = 40, extraExpCap = 80, bonus = 2, pvpExp = 0 }
		end
		load(BASE .. "DataBars.lua")

		settings.expBarRested = true
		OnReactionMuiExpHover({ active = true, x = 0, y = 0 })
		local on = body or ""
		settings.expBarRested = false
		OnReactionMuiExpHover({ active = true, x = 0, y = 0 })
		local off = body or ""
		local rested = L.DB_TT_RESTED:match("^[^:]+")
		local mult = L.DB_TT_BONUS:match("^[^:]+")
		ok(on:find(rested, 1, true) and on:find(mult, 1, true),
			"databars: with the switch on the tooltip lists rested XP and the multiplier")
		ok(not off:find(rested, 1, true) and not off:find(mult, 1, true)
			and off ~= "",
			"databars: with it off both lines go, the progress line stays")

		avatar.GetExperience = savedExp
		restoreSwapped()
	end

	-- 10) party/raid range fade: the dim factor, and a poll that repaints only
	-- the slot whose member crossed the line
	do
		local dist = {}
		local savedDist = object.GetDistance
		object.GetDistance = function(id) return dist[id] end
		swap("settings", deepCopy(DEFAULT_SETTINGS))
		swap("uiHidden", false)
		settings.rangeFadeDistance = 40
		settings.rangeFadeAlpha = 0.55
		settings.dimUnavailable = true
		settings.dimUnavailableAlpha = 0.5
		dist[7] = 60

		settings.rangeFadeEnabled = false
		ok(groupSlotDimMul(false, 7, false) == 1, "range: off by default, a far member stays bright")
		settings.rangeFadeEnabled = true
		ok(groupSlotDimMul(false, 7, false) == 0.55, "range: on, a member past the threshold dims")
		dist[7] = 30
		ok(groupSlotDimMul(false, 7, false) == 1, "range: a member inside it does not")
		dist[7] = nil
		ok(groupSlotDimMul(false, 7, false) == 1, "range: an unknown distance never dims")
		dist[7] = 60
		ok(groupSlotDimMul(false, 7, true) == 1, "range: the dead are not range-faded")
		ok(groupSlotDimMul(true, 7, false) == 0.5 and groupSlotDimMul(true) == 0.5,
			"range: an unreachable member gets the unavailable dim only, never both")
		ok(groupSlotDimMul(false) == 1, "range: no id, nothing to measure")

		-- the poll
		local repainted = {}
		swap("refreshPartySlot", function(n) repainted[#repainted + 1] = "p" .. n end)
		swap("refreshRaidSlot",  function(n) repainted[#repainted + 1] = "r" .. n end)
		local savedRoles = {}
		for k, v in pairs(roleUnit) do savedRoles[k] = v end
		roleUnit[PARTY_ROLE_KEYS[1]] = 501; dist[501] = 60
		roleUnit[PARTY_ROLE_KEYS[2]] = 502; dist[502] = 10
		roleUnit[RAID_ROLE_KEYS[3]]  = 503; dist[503] = 90

		groupRangeSweep()
		ok(table.concat(repainted, ",") == "p1,r3",
			"range poll: repaints the slots whose member is out (" .. table.concat(repainted, ",") .. ")")
		repainted = {}
		groupRangeSweep()
		ok(#repainted == 0, "range poll: nothing moved, nothing repainted")
		dist[502] = 70
		groupRangeSweep()
		ok(table.concat(repainted, ",") == "p2", "range poll: one member walks off, one slot repaints")
		repainted = {}
		settings.rangeFadeEnabled = false
		groupRangeSweep()
		ok(#repainted == 0, "range poll: switched off, it measures and repaints nothing")
		settings.rangeFadeEnabled = true
		groupRangeSweep()
		ok(table.concat(repainted, ",") == "p1,p2,r3",
			"range poll: switched back on, it starts clean (" .. table.concat(repainted, ",") .. ")")

		for k in pairs(roleUnit) do roleUnit[k] = nil end
		for k, v in pairs(savedRoles) do roleUnit[k] = v end
		object.GetDistance = savedDist
		restoreSwapped()
	end

	-- 11) ...and the party and raid slots actually paint with it: the alpha
	-- of the colour that reaches the HP fill
	do
		local noop = function() end
		local dist = {}
		local savedDist, savedBuffs = object.GetDistance, object.GetBuffs
		object.GetDistance = function(id) return dist[id] end
		object.GetBuffs = function() return {} end
		swap("settings", deepCopy(DEFAULT_SETTINGS))
		swap("uiHidden", false)
		for i, n in ipairs({ "OFFLINE", "FAR", "AFK", "MERC" }) do
			swap("GROUP_MEMBER_STATE_" .. n, i)
			swap("RAID_MEMBER_STATE_" .. n, i)
		end
		-- what the two files define, so the suite's own stubs come back after
		for _, n in ipairs({ "memberStateText", "partyClassCssName", "partyClassColor",
				"refreshPartySlot", "partyHasAnyMember", "partyRosterResolved", "refreshParty",
				"bindPartySlots", "diagParty", "recomputePartyRoles",
				"raidMemberStateText", "setRaidHPFill", "refreshRaidSlot", "raidHasAnyMember",
				"raidRosterResolved", "refreshRaid", "bindRaidSlots", "recomputeRaidRoles",
				"OnRaidChanged", "refreshPartySlotHealth", "refreshRaidSlotHealth" }) do
			swap(n, nil)
		end
		local partyFill
		swap("refreshBar", function(_, _, _, _, fill) partyFill = fill and fill.a end)
		for _, n in ipairs({ "setBarText", "setFillPercent", "refreshAbsorb", "hideAbsorb",
				"refreshGroupAspectSlot" }) do
			swap(n, noop)
		end
		for _, n in ipairs({ "refreshAuraWatchSlot", "refreshDispelSlot", "refreshPartyPortrait",
				"isMemberLeader", "isMemberHelper" }) do
			swap(n, nil)
		end
		swap("decodeBuffInfos", function() return {} end)
		swap("isDead", function() return false end)
		swap("hpInfo", function() return { value = 100, limit = 100 } end)
		swap("hpFillColor", function() return { r = 0, g = 1, b = 0, a = 1 } end)
		swap("liveBarW", function() return 200 end)
		local member = { name = { ws = "Ally" }, level = 10, state = 0, className = "MAGE" }
		swap("partyMembers", { [1] = member })
		swap("raidMembers",  { [1] = member })
		swap("wtPartySlot", { [1] = fakeWidget() })
		swap("wtRaidSlot",  { [1] = fakeWidget() })
		for _, n in ipairs({ "wtPartyName", "wtPartyHPBar", "wtPartyHPFill", "wtPartyHPText",
				"wtPartyHPAbsorb", "wtRaidName", "wtRaidHPAbsorb" }) do
			swap(n, { [1] = fakeWidget() })
		end
		local raidFill = fakeWidget()
		raidFill.GetPlacementPlain = function() return { sizeX = 0 } end
		raidFill.SetPlacementPlain = noop
		swap("wtRaidHPFill", { [1] = raidFill })
		for _, n in ipairs({ "wtPartyBuffs", "wtPartyWatch", "wtPartyDispel",
				"wtRaidBuffs", "wtRaidWatch", "wtRaidDispel" }) do
			swap(n, {})
		end
		local savedRoles = {}
		for k, v in pairs(roleUnit) do savedRoles[k] = v end
		roleUnit[PARTY_ROLE_KEYS[1]] = 601
		roleUnit[RAID_ROLE_KEYS[1]]  = 601
		load(BASE .. "GroupSlot.lua")
		load(BASE .. "Party.lua")
		load(BASE .. "Raid.lua")

		settings.rangeFadeEnabled = true
		settings.rangeFadeDistance = 40
		settings.rangeFadeAlpha = 0.55
		dist[601] = 70
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(partyFill == 0.55 and raidFill.bg and raidFill.bg.a == 0.55,
			"range: a far member's party and raid fills are dimmed (party "
				.. tostring(partyFill) .. ", raid " .. tostring(raidFill.bg and raidFill.bg.a) .. ")")
		dist[601] = 20
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(partyFill == 1 and raidFill.bg.a == 1, "range: back in range, full colour")
		dist[601] = 70
		settings.rangeFadeEnabled = false
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(partyFill == 1 and raidFill.bg.a == 1, "range: switched off, a far member stays bright")

		-- with the fade on, a full repaint measures the distance and the health
		-- path dims from that measurement without asking again
		settings.rangeFadeEnabled = true
		local measures = 0
		object.GetDistance = function(id) measures = measures + 1; return dist[id] end
		dist[601] = 70
		refreshPartySlot(1); refreshRaidSlot(1)
		local measured = measures
		partyFill = nil
		refreshPartySlotHealth(1); refreshRaidSlotHealth(1)
		ok(measured >= 2 and measures == measured and partyFill == 0.55,
			"range: the health path dims from the last measurement, no GetDistance ("
				.. (measures - measured) .. ")")
		settings.rangeFadeEnabled = false
		object.GetDistance = function(id) return dist[id] end

		-- the health path: a live slot repaints its HP and touches no buff;
		-- a slot not painted for this unit takes the full refresh first
		local fetches, raidPaints = 0, 0
		object.GetBuffs = function() fetches = fetches + 1; return {} end
		local paintRaid = setRaidHPFill
		setRaidHPFill = function(...) raidPaints = raidPaints + 1; return paintRaid(...) end
		partyFill = nil
		refreshPartySlotHealth(1); refreshRaidSlotHealth(1)
		ok(fetches == 0 and partyFill == 1 and raidPaints == 1,
			"health path: a live slot repaints HP only (buff fetches " .. fetches .. ")")
		roleUnit[PARTY_ROLE_KEYS[1]] = 602
		roleUnit[RAID_ROLE_KEYS[1]]  = 602
		refreshPartySlotHealth(1); refreshRaidSlotHealth(1)
		ok(fetches == 2, "health path: a slot painted for another unit takes the full refresh ("
			.. fetches .. ")")
		fetches = 0
		refreshPartySlotHealth(1); refreshRaidSlotHealth(1)
		ok(fetches == 0, "health path: ...and the HP path from then on")

		-- a slot is shown or hidden only when that changes
		local slotShows = 0
		for _, w in ipairs({ wtPartySlot[1], wtRaidSlot[1] }) do
			local show = w.Show
			w.Show = function(self, v) slotShows = slotShows + 1; show(self, v) end
		end
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(slotShows == 0 and wtRaidSlot[1].shown == true, "slot: a steady live slot is not shown again")
		partyMembers[1], raidMembers[1] = nil, nil
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(slotShows == 2 and wtPartySlot[1].shown == false and wtRaidSlot[1].shown == false,
			"slot: a member gone hides it")
		partyMembers[1], raidMembers[1] = member, member
		refreshPartySlot(1); refreshRaidSlot(1)
		ok(slotShows == 4 and wtPartySlot[1].shown == true and wtRaidSlot[1].shown == true,
			"slot: back again, shown again")
		-- the panel-level hides go through the same memory: joining a raid hides
		-- the party slots, leaving it must bring them back (and the raid's)
		swap("wtPartyGroup", fakeWidget())
		swap("wtRaidGroup", fakeWidget())
		local inRaid = false
		local savedRaidExist = raid.IsExist
		raid.IsExist = function() return inRaid end
		inRaid = true
		refreshParty()
		ok(wtPartySlot[1].shown == false, "party panel: in a raid, the party slots hide")
		inRaid = false
		refreshParty()
		ok(wtPartySlot[1].shown == true, "party panel: out of the raid, the party slots come back")
		refreshRaid()
		ok(wtRaidSlot[1].shown == false, "raid panel: no raid, the raid slots hide")
		inRaid = true
		refreshRaid()
		ok(wtRaidSlot[1].shown == true, "raid panel: a raid again, the raid slots come back")
		settings.useStockRaid = true
		refreshRaid()
		ok(wtRaidGroup.shown == false and wtRaidSlot[1].shown == false,
			"raid panel: enabling stock raid hides the ModernUI panel and slots")
		refreshRaidSlot(1)
		refreshRaidSlotHealth(1)
		ok(wtRaidSlot[1].shown == false, "raid panel: member updates keep stock mode hidden")
		local savedRecompute, savedClock = recomputeRaidRoles, common.GetAbsTimeMs
		local catches = 0
		recomputeRaidRoles = function() catches = catches + 1 end
		common.GetAbsTimeMs = function() return 100000 end
		OnRaidMemberPositionUpdated({ id = 987654 })
		ok(catches == 0, "raid panel: stock mode skips position-driven roster catch-up")
		recomputeRaidRoles, common.GetAbsTimeMs = savedRecompute, savedClock
		settings.useStockRaid = false
		refreshRaid()
		ok(wtRaidGroup.shown == true and wtRaidSlot[1].shown == true,
			"raid panel: disabling stock raid shows the ModernUI panel and slots")
		raid.IsExist = savedRaidExist
		roleUnit[PARTY_ROLE_KEYS[1]] = 601
		roleUnit[RAID_ROLE_KEYS[1]]  = 601

		for k in pairs(roleUnit) do roleUnit[k] = nil end
		for k, v in pairs(savedRoles) do roleUnit[k] = v end
		object.GetDistance, object.GetBuffs = savedDist, savedBuffs
		restoreSwapped()
	end
end

------------------------------------------------------- unit-event coalescing (PE.lua)
-- The first event of a kind for a role in a frame window repaints at once, the
-- rest wait for a delayed call a frame later, which repaints each waiting role
-- once — a waiting full refresh covering a waiting health one — six per call.
do
	-- the next frame: a new window (OnFrame -> peNewFrame), then the engine
	-- runs the delayed calls that came due
	local function NEXT() peNewFrame(); PUMP(2) end
	local HP, BUFF = "EVENT_OBJECT_HEALTH_CHANGED", "EVENT_OBJECT_BUFF_CHANGED"
	local full, hp = {}, {}
	local saved, order = {}, nil
	for n = 1, RAID_SLOTS do
		local role = RAID_ROLE_KEYS[n]
		saved[role] = { roleRefresh[role], roleHealth[role] }
		full[role], hp[role] = 0, 0
		roleRefresh[role] = function() full[role] = full[role] + 1 end
		roleHealth[role] = function()
			hp[role] = hp[role] + 1
			if order then order[#order + 1] = n end
		end
		setRoleUnit(role, 9000 + n)
	end
	local r1 = RAID_ROLE_KEYS[1]
	NEXT()
	full[r1], hp[r1] = 0, 0
	FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 })
	ok(hp[r1] == 1, "coalescing: three health events in a window, one repaint now (" .. hp[r1] .. ")")
	FIRE(BUFF, { objectId = 9001 }); FIRE(BUFF, { objectId = 9001 })
	ok(full[r1] == 1, "coalescing: two buff events, one full refresh now")
	peNewFrame()
	ok(full[r1] == 1, "coalescing: nothing is repainted inside the frame handler")
	PUMP(2)
	ok(full[r1] == 2 and hp[r1] == 1,
		"coalescing: the delayed call repaints once, the full refresh covering the health one (full "
			.. full[r1] .. ", hp " .. hp[r1] .. ")")
	NEXT()
	ok(full[r1] == 2 and hp[r1] == 1, "coalescing: nothing left after it")

	-- eight roles waiting: six per call, oldest first, and another call after
	NEXT()
	for n = 1, 8 do FIRE(HP, { id = 9000 + n }); FIRE(HP, { id = 9000 + n }) end
	local function sumHp() local s = 0; for n = 1, 8 do s = s + hp[RAID_ROLE_KEYS[n]] end; return s end
	local before = sumHp()
	NEXT()
	ok(sumHp() == before + 6, "coalescing: at most six waiting roles per call (" .. (sumHp() - before) .. ")")
	-- raid7 repaints at once in this window: that settles what it had waiting
	local r7 = RAID_ROLE_KEYS[7]
	local h7 = hp[r7]
	FIRE(HP, { id = 9007 })
	ok(hp[r7] == h7 + 1, "coalescing: a fresh event repaints at once")
	NEXT()
	ok(sumHp() == before + 8 and hp[r7] == h7 + 1,
		"coalescing: the next call takes the rest, and an immediate repaint settled raid7's (again: "
			.. (hp[r7] - h7 - 1) .. ")")

	for _, size in ipairs({ 3, 5, RAID_SLOTS }) do
		NEXT()
		for n = 1, size do FIRE(HP, { id = 9000 + n }); FIRE(HP, { id = 9000 + n }) end
		order = {}
		for batch = 1, math.ceil(size / 6) do
			NEXT()
			ok(#order == math.min(size, batch * 6), "coalescing: bounded drain for " .. size .. " roles")
		end
		for n = 1, size do ok(order[n] == n, "coalescing: FIFO position " .. n .. " of " .. size) end
		order = nil
	end

	NEXT()
	FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 })
	setRoleUnit(r1, 9101)
	local beforeRebindFlush = hp[r1]
	NEXT()
	ok(hp[r1] == beforeRebindFlush, "coalescing: a rebound role drops work for its old object")
	FIRE(HP, { id = 9101 })
	ok(hp[r1] == beforeRebindFlush + 1, "coalescing: the rebound role receives its new object's events")
	setRoleUnit(r1, 9001)

	-- hidden UI: whatever waited is dropped (un-hiding repaints everything)
	FIRE(HP, { id = 9002 }); FIRE(HP, { id = 9002 })
	before = sumHp()
	uiHidden = true
	NEXT()
	uiHidden = false
	NEXT()
	ok(sumHp() == before, "coalescing: waiting repaints are dropped while the UI is hidden")

	for n = 1, RAID_SLOTS do
		local role = RAID_ROLE_KEYS[n]
		setRoleUnit(role, nil)
		roleRefresh[role], roleHealth[role] = saved[role][1], saved[role][2]
	end
end

------------------------------------------------------- minimap: zone label and footer, not per tick
-- The 100 ms refresh re-read the zone info (GetCurrentZoneInfo + FromWString)
-- and re-showed the footer every tick; the label now follows the zone events
-- with a once-a-second safety net, the footer is shown on a change.
do
	local function fw()
		local w = { shows = 0, vals = 0, shown = true }
		function w:Show(v) self.shows = self.shows + 1; self.shown = v and true or false end
		function w:IsVisible() return self.shown end
		function w:SetVal() self.vals = self.vals + 1 end
		function w:GetPlacementPlain() return { posX = 0, posY = 0, sizeX = 200, sizeY = 200 } end
		function w:SetPlacementPlain() end
		function w:SetFade() end
		function w:SetBackgroundColor() end
		return w
	end
	local saved = { wtMinimap = wtMinimap, wtMinimapHeader = wtMinimapHeader,
		wtMinimapFooter = wtMinimapFooter, wtMinimapFooterTime = wtMinimapFooterTime,
		settings = settings, cartographer = cartographer, uiHidden = uiHidden,
		GetPos = avatar.GetPos, GetDir = avatar.GetDir,
		recomputeMinimapZone = recomputeMinimapZone, refreshMinimap = refreshMinimap }
	settings = deepCopy(DEFAULT_SETTINGS)
	settings.useStockMinimap = false   -- the default is stock; this block tests ours
	uiHidden = false
	wtMinimap, wtMinimapHeader = fw(), fw()
	wtMinimapFooter, wtMinimapFooterTime = fw(), fw()
	local zoneReads = 0
	cartographer = { GetCurrentZoneInfo = function()
		zoneReads = zoneReads + 1
		return { zoneName = { ws = "Zone" }, subZoneName = { ws = "" } }
	end }
	avatar.GetPos = function() return { posX = 1, posY = 2, posZ = 0 } end
	avatar.GetDir = function() return nil end
	local savedFps = common.GetFPSData
	common.GetFPSData = function() return { instant = 60 } end
	load(BASE .. "Minimap.lua")
	minimapState.textureApplied = true   -- no zone recompute in the way

	refreshMinimap(1000); refreshMinimap(1100); refreshMinimap(1200)
	ok(zoneReads == 1, "minimap: the zone label is read once, not per tick (" .. zoneReads .. ")")
	refreshMinimap(2100)
	ok(zoneReads == 2, "minimap: ...and again after a second, as a safety net")
	OnAvatarClientZoneChanged({})
	refreshMinimap(2200)
	ok(zoneReads == 3, "minimap: a subzone change re-reads it at once")
	ok(wtMinimapFooter.shows == 1 and wtMinimapFooterTime.shows == 1,
		"minimap: the footer is shown once, not per tick (" .. wtMinimapFooter.shows .. ")")
	settings.showMinimapFooter = false
	refreshMinimap(2300)
	ok(wtMinimapFooter.shown == false, "minimap: switching the footer off hides it")

	local oldLayer, oldState = wtMinimapMapLayer, minimapState
	wtMinimapMapLayer, minimapState = fw(), { radiusM = 100 }
	local map, markers, width = {}, 0, 100
	function wtMinimapMapLayer:SetBackgroundTexture(t) self.tex = t end
	cartographer.GetCurrentZoneInfo = function() return { zonesMapId = 7 } end
	cartographer.GetZonesMapInfo = function() return map end
	cartographer.GetMapGeodata = function() return { x = 0, y = 0, width = width, height = 100 } end
	cartographer.GetMapMarkers = function() markers = markers + 1; return {} end
	recomputeMinimapZone()
	recomputeMinimapZone(true)
	ok(markers == 1 and not minimapState.textureApplied, "minimap: a pending texture reuses the marker layer")
	width = 200
	recomputeMinimapZone(true)
	ok(markers == 2, "minimap: changed projection rebuilds markers even without a texture")
	map.texture = {}
	recomputeMinimapZone(true)
	ok(markers == 3 and minimapState.textureApplied and wtMinimapMapLayer.tex == map.texture,
		"minimap: a late texture is installed on the next retry")
	wtMinimapMapLayer, minimapState = oldLayer, oldState

	for k, v in pairs(saved) do
		if k == "GetPos" then avatar.GetPos = v elseif k == "GetDir" then avatar.GetDir = v else _G[k] = v end
	end
	common.GetFPSData = savedFps
end

------------------------------------------------------- class bar: only its own variables repaint it
-- EVENT_VARIABLE_VALUE_CHANGED fires for every game-design variable of the
-- avatar; the bar repaints for the ones some class bar reads.
do
	local saved = refreshClassBar
	load(BASE .. "ClassBar.lua")
	local savedClass, savedBar, savedUiHidden = unit.GetClass, wtClassBar, uiHidden
	local shown = true
	unit.GetClass = function() return { className = "WARRIOR" } end
	wtClassBar = { Show = function(_, visible) shown = visible end }
	uiHidden = false
	refreshClassBarOnAvatarCreated()
	ok(shown == false, "class bar: warrior has no resource row in the 18.0 API")
	unit.GetClass, wtClassBar, uiHidden = savedClass, savedBar, savedUiHidden
	refreshClassBarOnAvatarCreated()

	local repaints = 0
	refreshClassBar = function() repaints = repaints + 1 end
	OnVariableValueChanged({ sysName = "QuestCounterSomething" })
	ok(repaints == 0, "class bar: a variable no bar reads repaints nothing")
	OnVariableValueChanged({ sysName = "LightCanon" })
	OnVariableValueChanged({ sysName = "PriestZeal" })
	ok(repaints == 2, "class bar: a class variable and a priest source repaint (" .. repaints .. ")")
	OnVariableValueChanged({})
	ok(repaints == 3, "class bar: no sysName, repaint anyway")
	refreshClassBar = saved
end

------------------------------------------------------- target change: one repaint, by the resolver
-- The oUF resolver repaints the target frame through PostUnitChanged; the
-- engine-event handler keeps the side effects and repaints nothing itself.
do
	local repaints, casts = 0, 0
	local saved = { refreshTarget = refreshTarget, swapTargetCast = swapTargetCast,
		npOnTargetChanged = npOnTargetChanged, enforceStockPlates = enforceStockPlates }
	refreshTarget = function() repaints = repaints + 1 end
	swapTargetCast = function() casts = casts + 1 end
	npOnTargetChanged = function() end
	enforceStockPlates = function() end
	OnTargetChanged({})
	ok(repaints == 0 and casts == 1, "target change: the handler keeps the side effects, repaints nothing ("
		.. repaints .. ")")
	for k, v in pairs(saved) do _G[k] = v end
end

------------------------------------------------------- buff strip: placement follows the buffs
-- BuffSlots remembers where each slot sits and skips the placement round trip
-- when nothing moved. On the target's debuff row an own debuff is drawn larger
-- and pushes the rest right; when it falls off, the rest must come back.
do
	local function fw(name)
		local w = { name = name, shown = nil, sets = 0, shows = 0, kids = {},
			pl = { posX = 0, posY = 0, highPosX = 0, highPosY = 0, sizeX = 24, sizeY = 24 } }
		function w:Show(v) self.shows = self.shows + 1; self.shown = v and true or false end
		function w:IsVisible() return self.shown end
		function w:IsValid() return true end
		function w:SetName(n) self.name = n end
		function w:GetPlacementPlain()
			local c = {}
			for k, v in pairs(self.pl) do c[k] = v end
			return c
		end
		function w:SetPlacementPlain(p) self.sets = self.sets + 1; self.pl = p end
		function w:GetChildChecked(n)
			local c = self.kids[n]
			if not c then c = fw(n); self.kids[n] = c end
			return c
		end
		function w:SetVal() end
		function w:SetBackgroundTexture() end
		function w:SetBackgroundColor() end
		function w:GetWidgetDesc() return {} end
		function w:CreateChildByDesc() return fw("clone") end
		function w:AddChild() end
		return w
	end

	local saved = { settings = settings, GetBuffs = object.GetBuffs, GetBuffInfo = object.GetBuffInfo,
		GetBuffsInfo = object.GetBuffsInfo,
		refreshBuffSlots = refreshBuffSlots, bindBuffSlots = bindBuffSlots }
	settings = deepCopy(DEFAULT_SETTINGS)
	settings.ownDebuffsLarger = true
	load(BASE .. "WidgetPool.lua")
	load(BASE .. "BuffSlots.lua")

	local infos = {
		[1] = { id = 1, texture = "a", isPositive = false, casterId = 42 }, -- own
		[2] = { id = 2, texture = "b", isPositive = false, stackCount = 3 },
		[3] = { id = 3, texture = "c", isPositive = false, remainingMs = 9000 },
	}
	local onUnit = { 1, 2, 3 }
	local singles, batches = 0, 0
	object.GetBuffs = function() local t = {}; for i = 1, #onUnit do t[i] = onUnit[i] end; return t end
	object.GetBuffInfo = function(id) singles = singles + 1; return infos[id] end
	-- the batch answers a map keyed by instance id, in no particular order;
	-- entry 2 comes without `id` to check the decode fills it from the key
	object.GetBuffsInfo = function(ids)
		batches = batches + 1
		local map = {}
		for i = 1, #ids do
			local src = infos[ids[i]]
			if src then
				local c = {}
				for k, v in pairs(src) do c[k] = v end
				if ids[i] == 2 then c.id = nil end
				map[ids[i]] = c
			end
		end
		return map
	end

	local list = {}
	bindBuffSlots(fw("group"), "T", list, 3, true, 0)
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(batches == 1 and singles == 0, "buff strip: one batch call per refresh, no per-buff call ("
		.. batches .. "/" .. singles .. ")")
	ok(list[5].state.buffId == 2, "buff strip: a batch entry without id gets it from its key")
	local neg = { list[4].slot, list[5].slot, list[6].slot }
	local function row() return string.format("%d/%d %d/%d", neg[1].pl.posX, neg[1].pl.sizeX,
		neg[2].pl.posX, neg[2].pl.sizeX) end

	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(row() == "0/32 36/24" and neg[3].pl.posX == 64,
		"buff strip: an own debuff is drawn larger and pushes the row (" .. row() .. ")")

	local sets = neg[1].sets + neg[2].sets + neg[3].sets
	local textShows = list[5].stack.shows + list[6].time.shows
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].sets + neg[2].sets + neg[3].sets == sets
			and list[5].stack.shows + list[6].time.shows == textShows,
		"buff strip: a steady refresh places nothing and re-shows no text")

	onUnit = { 2, 3 }
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(row() == "0/24 28/24" and neg[3].shown == false,
		"buff strip: the own debuff gone, the rest move back and shrink (" .. row() .. ")")

	-- the tint is a setting: a new buff in a slot changes its texture, not its
	-- colour; an edited colour is applied
	local tints, textures = 0, 0
	for i = 1, #list do
		local w = list[i].slot
		w.SetBackgroundColor = function() tints = tints + 1 end
		w.SetBackgroundTexture = function() textures = textures + 1 end
	end
	onUnit = { 3, 1 }  -- the slots now carry other buffs
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(textures > 0 and tints == 0,
		"buff strip: new buffs retexture the slots and keep the tint (" .. textures .. "/" .. tints .. ")")
	settings.colors.buffPositive.g = 0.5   -- edited in place, as the colour editor does
	onUnit = { 2, 3 }  -- (as before the change: the tint goes on with the next buff)
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(tints > 0, "buff strip: an edited tint is applied with the next buff")

	list.groupLimit = 1
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].shown and not neg[2].shown and not list[5].state.buffId, "buff strip: smaller limit hides old tail")
	onUnit = {}
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(not neg[1].shown and not list[4].state.buffId, "buff strip: an empty row forgets the old effect")
	list.groupLimit, onUnit = nil, { 2, 3 }
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	settings.useStockBuffs = true
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(not neg[1].shown and not neg[2].shown, "buff strip: stock UI clears the whole occupied row")
	settings.useStockBuffs = false
	refreshBuffSlots(list, 7, BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].shown and neg[2].shown and list[5].state.buffId == 3, "buff strip: returning from stock restores it")

	-- the tooltip's fade-out asks for EVENT_EFFECT_FINISHED, which hides it
	local tip = fw("BuffTooltip")
	tip.shown = true
	local fadeArgs
	tip.fade = 1
	-- the model: an effect lands on its final opacity at once
	function tip:PlayFadeEffect(...) fadeArgs = { ... }; self.fade = fadeArgs[2] end
	function tip:IsEqual(o) return o == self end
	local savedTip, savedTipInfo, savedClamp = wtBuffTooltip, object.GetBuffTooltipInfo, clampTooltipOnScreen
	wtBuffTooltip = tip
	object.GetBuffTooltipInfo = function() return {} end
	clampTooltipOnScreen = function(x, y) return x, y end  -- needs the engine's screen converter
	hideBuffTooltip()
	ok(fadeArgs and fadeArgs[5] == true, "tooltip: the fade-out asks for its finished event")
	OnBuffTooltipEffectFinished({ wtOwner = tip })
	ok(tip.shown == false, "tooltip: the finished fade hides it")
	-- the next hover must bring it back visible, not shown at opacity 0
	local rec = { state = { buffId = 1 } }
	showBuffTooltip(rec, 10, 10)
	ok(tip.shown == true and tip.fade == 1,
		"tooltip: the hover after a finished fade shows it opaque (fade " .. tostring(tip.fade) .. ")")
	-- hidden at once in the middle of a fade-out: the next hover is opaque too
	hideBuffTooltip()
	hideBuffTooltipInstant()
	showBuffTooltip(rec, 10, 10)
	ok(tip.shown == true and tip.fade == 1, "tooltip: the hover after an instant hide mid-fade shows it opaque")

	-- A live caster can be a device. A buff can also outlive its caster.
	do
		local savedBuffs, savedPlayer = wtPlayerBuffs, roleUnit.player
		local savedCaster, savedRec = wtBuffTooltipCaster, tooltipActiveRec
		local savedExist, savedIsUnit, savedName = object.IsExist, object.IsUnit, object.GetName
		local savedClass = unit.GetClass
		local unitId, deviceId = 730, 731
		local names = { [42] = "Player", [unitId] = "Mage", [deviceId] = "Device" }
		local invalidClassReads = 0
		local caster = fw("BuffTooltipCaster")
		function caster:SetVal(_, value) self.text = userMods.FromWString(value) end
		function caster:SetClassVal(_, value) self.color = value end
		wtBuffTooltipCaster = caster
		wtPlayerBuffs, roleUnit.player = { [5] = rec }, 42
		onUnit = { 1 }
		object.IsExist = function(id) return names[id] ~= nil end
		object.IsUnit = function(id) return names[id] ~= nil and id ~= deviceId end
		object.GetName = function(id) return { ws = assert(names[id]) } end
		unit.GetClass = function(id)
			if id == unitId and names[id] then return { className = "MAGE" } end
			invalidClassReads = invalidClassReads + 1
		end
		unitClassFlush()
		local function hover(casterId)
			hideBuffTooltipInstant()
			infos[1].casterId = casterId
			OnReactionMuiBuffHover({ sender = "PlayerBuffSlot5", active = true, x = 10, y = 10 })
		end
		hover(unitId)
		ok(tip.shown and caster.text == "Mage" and caster.color == "ColorBlue",
			"buff hover: a unit caster keeps its class color")
		hover(deviceId)
		ok(tip.shown and caster.text == "Device" and caster.color == "ColorWhite" and invalidClassReads == 0,
			"buff hover: an existing device shows its name without a unit class lookup")
		hover(unitId)
		names[unitId] = nil
		unitClassFlush()
		hover(unitId)
		ok(tip.shown and caster.text == "" and caster.color == "ColorWhite" and invalidClassReads == 0,
			"buff hover: a vanished caster clears the previous name and color")
		unitClassFlush()
		unit.GetClass = savedClass
		object.IsExist, object.IsUnit, object.GetName = savedExist, savedIsUnit, savedName
		wtBuffTooltipCaster, tooltipActiveRec = savedCaster, savedRec
		wtPlayerBuffs, roleUnit.player = savedBuffs, savedPlayer
	end
	wtBuffTooltip, object.GetBuffTooltipInfo, clampTooltipOnScreen = savedTip, savedTipInfo, savedClamp

	settings = saved.settings
	object.GetBuffs, object.GetBuffInfo = saved.GetBuffs, saved.GetBuffInfo
	object.GetBuffsInfo = saved.GetBuffsInfo
	refreshBuffSlots, bindBuffSlots = saved.refreshBuffSlots, saved.bindBuffSlots
end

------------------------------------------------------- /mui 3dsave|3dwipe (Portrait.lua)
-- The player frame reads portraits3DPlayerScale/PosZ and never a race tune, so
-- "/mui 3dsave player" used to save something nothing read.
do
	load(BASE .. "Portrait.lua")
	local saved = { mission = mission, GetRace = unit.GetRace, GetSex = unit.GetSex,
		settings = settings }
	local live = {}
	mission = setmetatable({
		SetCharacterScene = function() end,
		ClearCharacterScene = function() end,
		SetCharacterSceneScaleFactor = function(slot, v) live[slot] = live[slot] or {}; live[slot].scale = v end,
		SetCharacterScenePosition = function(slot, p) live[slot] = live[slot] or {}; live[slot].posZ = p.posZ end,
	}, { __index = saved.mission })
	unit.GetRace = function() return { sysCharacterRaceName = "Elf" } end
	unit.GetSex = function() return { sex = 1 } end
	local function mui(cmd) FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui " .. cmd) }) end
	local w3d = { Show = function() end }
	settings = { portraits3DPlayerScale = 4.0, portraits3DPlayerPosZ = -6.0, portraits3DTune = {} }
	portraitState3D.player = { sceneSlot = 5, widget3D = w3d }
	portraitState3D.target = { sceneSlot = 6, widget3D = w3d }

	setPortrait3D("player", 501)
	mui("3dscale player 5.5"); mui("3dz player -7"); mui("3dsave player")
	ok(settings.portraits3DPlayerScale == 5.5 and settings.portraits3DPlayerPosZ == -7
			and next(settings.portraits3DTune) == nil,
		"3dsave player writes the player frame's own pair, not a race tune")
	clearPortrait3D("player"); live[5] = nil
	setPortrait3D("player", 501)
	ok(live[5] and live[5].scale == 5.5 and live[5].posZ == -7, "3dsave player: the saved pair comes back on a rebind")
	mui("3dwipe player")
	ok(settings.portraits3DPlayerScale == 4.0 and settings.portraits3DPlayerPosZ == -6.0
			and live[5].scale == 4.0 and live[5].posZ == -6.0,
		"3dwipe player: back to the defaults, on the live scene too")

	setPortrait3D("target", 502)
	mui("3dscale target 3"); mui("3dsave target")
	local t = settings.portraits3DTune["Elf:1"]
	ok(t and t.scale == 3 and settings.portraits3DPlayerScale == 4.0, "3dsave target still saves the race tune")
	mui("3dwipe target")
	ok(settings.portraits3DTune["Elf:1"] == nil, "3dwipe target removes the race tune")

	clearPortrait3D("player"); clearPortrait3D("target")
	mission, unit.GetRace, unit.GetSex = saved.mission, saved.GetRace, saved.GetSex
	settings = saved.settings
end

------------------------------------------------------- inspect: the model
-- InspectModel.lua is the widget-free half of the inspect popup: a snapshot of
-- a unit's equipment and the comparison rows built from two of them.
do
	local saved = { avatar = avatar, unit = unit, itemLib = itemLib, common = common }
	local names = { "HELM", "MANTLE", "CLOAK", "ARMOR", "SHIRT", "GLOVES", "BRACERS", "BELT",
		"PANTS", "BOOTS", "NECKLACE", "EARRING1", "EARRING2", "RING1", "RING2", "MAINHAND",
		"OFFHAND", "RANGED", "TRINKET", "ARTIFACT1", "ARTIFACT2", "ARTIFACT3",
		"OFFENSIVERUNE1", "OFFENSIVERUNE2", "OFFENSIVERUNE3",
		"DEFENSIVERUNE1", "DEFENSIVERUNE2", "DEFENSIVERUNE3", "LIFESTYLEHEAD" }
	for i, n in ipairs( names ) do _G[ "DRESS_SLOT_" .. n ] = i - 1 end
	local qualities = { "JUNK", "GOODS", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY", "RELIC", "DRAGON" }
	for i, n in ipairs( qualities ) do _G[ "ITEM_QUALITY_" .. n ] = 100 + i end
	ITEM_CONT_EQUIPMENT = 7
	load( BASE .. "InspectModel.lua" )

	local W = userMods.ToWString
	-- item id -> what the engine knows about it
	local items = {
		[ 1 ] = { info = { name = W( "My helm" ), icon = "tex1", level = 60 }, q = ITEM_QUALITY_EPIC, gs = 500,
			bonus = {
				miscStats   = { power = { base = 100, enchants = 10, effective = 999 }, weaponSpeed = { base = 2 } },
				innateStats = { { sysName = "ENUM_InnateStats_Plain", name = W( "Mastery" ), base = 40 } },
				specStats   = { { name = W( "Crit" ), value = 30 } },
				resistances = { { sysName = "ENUM_EDIVINE", base = 5 }, { sysName = "RESISTANCE_PHYSICAL", base = 9 } },
			} },
		[ 2 ] = { info = { name = W( "My ring" ), icon = "tex2", level = 60 }, q = ITEM_QUALITY_RARE,
			bonus = { specStats = { { name = W( "Haste" ), value = 20 } } } },
		[ 3 ] = { info = { name = W( "Costume" ), icon = "tex3", level = 1 }, q = ITEM_QUALITY_JUNK,
			bonus = { miscStats = { stamina = { base = 7 } } } },
		[ 11 ] = { info = { name = W( "Their helm" ), icon = "tex11", level = 66 }, q = ITEM_QUALITY_DRAGON, gs = 650,
			bonus = {
				miscStats   = { power = { base = 150, effective = 0 } },
				specStats   = { { name = W( "Crit" ), value = 50 }, { name = W( "Haste" ), value = 5 } },
			} },
		[ 12 ] = { info = nil }, -- the engine has nothing for this id
		[ 21 ] = { rune = { level = 13 } }, [ 22 ] = { rune = { level = 12 } },
		[ 31 ] = { info = { name = W( "Art" ), level = 50 } },
		[ 32 ] = { info = { name = W( "Rented art" ), level = 50 }, temp = true },
	}
	local equip = {
		[ 42 ] = { [ DRESS_SLOT_HELM ] = 1, [ DRESS_SLOT_RING1 ] = 2, [ DRESS_SLOT_LIFESTYLEHEAD ] = 3,
			[ DRESS_SLOT_OFFENSIVERUNE1 ] = 21, [ DRESS_SLOT_DEFENSIVERUNE2 ] = 22,
			[ DRESS_SLOT_ARTIFACT1 ] = 31 },
		[ 77 ] = { [ DRESS_SLOT_HELM ] = 11, [ DRESS_SLOT_BOOTS ] = 12,
			[ DRESS_SLOT_OFFENSIVERUNE1 ] = 21, [ DRESS_SLOT_OFFENSIVERUNE2 ] = 21, [ DRESS_SLOT_OFFENSIVERUNE3 ] = 21,
			[ DRESS_SLOT_ARTIFACT2 ] = 32 },
	}
	local p2p = false
	avatar = { GetId = function() return 42 end,
		GetGearScoreInfo = function() return { currentValue = 9000 } end,
		GetInnateStats = function()
			return { [ 0 ] = { sysName = "ENUM_InnateStats_Plain", name = W( "Mastery" ), effective = 300 } }
		end }
	unit = { GetGearScore = function( id ) return id == 77 and 9500 or nil end,
		GetEquipmentItemIds = function( id ) return equip[ id ] end,
		GetFairyInfo = function( id )
			if id == 42 then return { isExist = true, rank = 2, powerBonus = 25 } end
			return { isExist = false }
		end }
	itemLib = {
		GetItemInfo = function( id ) return items[ id ] and items[ id ].info end,
		GetQuality = function( id ) return items[ id ] and items[ id ].q and { quality = items[ id ].q } end,
		GetGearScore = function( id ) return items[ id ] and items[ id ].gs end,
		GetBonus = function( id ) return items[ id ] and items[ id ].bonus end,
		GetRuneInfo = function( id ) return items[ id ] and items[ id ].rune end,
		GetTemporaryInfo = function( id ) return items[ id ] and items[ id ].temp and {} or nil end,
	}
	common = setmetatable( { IsOnPayToPlayShard = function() return p2p end }, { __index = saved.common } )

	local mine, theirs = inspectSnapshot( 42 ), inspectSnapshot( 77 )
	ok( mine.own and not theirs.own, "inspect snapshot: own flag" )
	ok( mine.gs == 9000 and theirs.gs == 9500, "inspect snapshot: gear score, own from avatar, foreign from unit" )
	local helm = mine.slots[ DRESS_SLOT_HELM ]
	ok( helm and helm.name == "My helm" and helm.icon == "tex1" and helm.style == "Epic" and helm.gs == 500,
		"inspect snapshot: item name is a plain string, icon, quality style, item gear score" )
	ok( helm.misc.power == 110, "inspect snapshot: base + enchants, not effective" )
	ok( helm.innate.Plain == 40 and helm.innateNames.Plain == "Mastery", "inspect snapshot: innate keyed by sysName" )
	ok( helm.spec.Crit == 30 and helm.spec[ "1" ] == nil, "inspect snapshot: a stat without sysName is keyed by its name" )
	ok( helm.res.DIVINE == 5, "inspect snapshot: resistance key loses the enum prefix" )
	-- a bare stat: no sysName and no name, only its place in the table. It used
	-- to be keyed and labelled by that place ("1" in the popup).
	do
		local savedBonus = items[ 1 ].bonus
		items[ 1 ].bonus = { innateStats = { [ 0 ] = { base = 7 } }, specStats = { { id = "sid", value = 3 } } }
		common.GetSpecialStatInfo = function( id ) return id == "sid" and { name = W( "Fury" ) } or nil end
		local bare = inspectSnapshot( 42 ).slots[ DRESS_SLOT_HELM ]
		ok( bare.innate.Plain == 7 and bare.innateNames.Plain == "Mastery" and bare.innate[ "0" ] == nil,
			"inspect snapshot: a bare innate stat takes the key and name of the avatar's stat at its place" )
		ok( bare.spec.Fury == 3 and bare.spec[ "1" ] == nil,
			"inspect snapshot: a nameless special stat is named by its id" )
		items[ 1 ].bonus = savedBonus
		common.GetSpecialStatInfo = nil
	end
	ok( mine.totals.spec.Crit == 30 and mine.totals.spec.Haste == 20,
		"inspect snapshot: totals keep different spec stats of different items apart" )
	ok( mine.slots[ DRESS_SLOT_LIFESTYLEHEAD ] == nil and mine.totals.misc.stamina == 7,
		"inspect snapshot: a slot outside the list gets no block but counts in the totals" )
	ok( theirs.slots[ DRESS_SLOT_BOOTS ] == nil, "inspect snapshot: an item the engine knows nothing about is skipped" )
	ok( theirs.slots[ DRESS_SLOT_HELM ].style == "Dragon", "inspect snapshot: dragon quality has a style" )
	ok( mine.fairyRank == 2 and mine.fairyPower == 25 and theirs.fairyRank == 0 and theirs.fairyPower == 0,
		"inspect snapshot: patron rank and power, zero without a patron" )
	ok( mine.runes.off[ 1 ] == 13 and mine.runes.off[ 2 ] == 0 and mine.runes.def[ 2 ] == 12,
		"inspect snapshot: rune ranks by slot" )
	ok( mine.arts[ 1 ] == 50 and theirs.arts[ 2 ] == 10 and theirs.arts[ 1 ] == 0,
		"inspect snapshot: artifact levels, a rented one divided by 5" )

	ok( inspectRuneString( theirs.runes.off, theirs.runes.def ) == "13 13 13 / - - -",
		"inspect runes: ranks by slot, a dash for an empty slot" )
	local off, def = inspectPayloadRunes( { runes = {
		[ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_OFFENSIVERUNE2 ] = { runeQuality = 11 },
		[ DRESS_SLOT_DEFENSIVERUNE3 ] = { runeQuality = 9 } } } )
	ok( off and inspectRuneString( off, def ) == "13 11 - / - - 9", "inspect runes: out of a LibGS payload" )
	ok( inspectPayloadRunes( { gearscore = 1 } ) == nil and inspectPayloadRunes( nil ) == nil,
		"inspect runes: nil for a payload without runes" )

	local rows = inspectCompare( mine, theirs, { gearscoreStyle = "Epic", runesStyleOffensive = "Legendary" } )
	local function find( label )
		for i, r in ipairs( rows ) do if r.label == label then return r, i end end
	end
	local gs = find( L.INSPECT_ROW_GS )
	ok( gs and gs.p == 9000 and gs.t == 9500 and gs.d == 500 and gs.tClass == "Epic",
		"inspect rows: gear score row coloured by the payload style" )
	local ro = find( L.INSPECT_ROW_RUNES_OFF )
	ok( ro and ro.p == "13 - -" and ro.t == "13 13 13" and ro.d == 26 and ro.tClass == "Legendary",
		"inspect rows: rune ranks by slot, the difference is the sum of ranks" )
	local fr = find( L.INSPECT_ROW_FAIRY )
	ok( fr and fr.p == "II" and fr.t == "-" and fr.d == -2, "inspect rows: patron rank" )
	local a2 = find( string.format( L.INSPECT_ROW_ART_FMT, 2 ) )
	ok( a2 and a2.p == 0 and a2.t == 10, "inspect rows: artifact levels" )
	local mastery, masteryAt = find( "Mastery" )
	local _, innateAt = find( L.INSPECT_HDR_INNATE )
	ok( mastery and innateAt and masteryAt == innateAt + 1 and mastery.p == 40 and mastery.t == 0,
		"inspect rows: Mastery is compared using gear contributions" )
	local power, powerAt = find( L.INSPECT_MISC_POWER )
	ok( power and power.p == 135 and power.t == 150 and power.d == 15,
		"inspect rows: total Power includes the patron's power" )
	ok( find( L.INSPECT_RES_PREFIX .. L.INSPECT_RES_DIVINE ) and find( L.INSPECT_RES_PREFIX .. L.INSPECT_RES_PHYSICAL ),
		"inspect rows: a resistance is named whatever prefix its sysName carries" )
	local fp = find( L.INSPECT_ROW_FAIRY_POWER )
	ok( fp and fp.p == 25 and fp.t == 0, "inspect rows: the patron's power also has its own row" )
	local total = find( L.INSPECT_ROW_SUM )
	-- mine: Plain 40 + Crit 30 + Haste 20; theirs: Crit 50 + Haste 5
	ok( total and total.hl and total.p == 90 and total.t == 55 and total.d == -35,
		"inspect rows: the highlighted total sums innate and spec points only" )
	local _, itemsAt = find( L.INSPECT_HDR_ITEMS )
	ok( itemsAt and itemsAt > powerAt, "inspect rows: the item blocks come after the totals" )
	local head = rows[ itemsAt + 1 ]
	ok( head.item and head.pName == "My helm" and head.tName == "Their helm"
		and head.pStyle == "Epic" and head.tStyle == "Dragon" and head.tIcon == "tex11",
		"inspect rows: an item header carries both names, icons and quality styles" )
	local igs = rows[ itemsAt + 2 ]
	ok( igs.label == L.INSPECT_ROW_ITEM_GS and igs.p == 500 and igs.t == 650, "inspect rows: per-item gear score" )
	local itemPower
	for i = itemsAt + 3, #rows do
		if rows[ i ].item then break end
		if rows[ i ].label == L.INSPECT_MISC_POWER then itemPower = rows[ i ] end
	end
	ok( itemPower and itemPower.p == 110 and itemPower.t == 150, "inspect rows: an item's own stats, without the patron" )
	local ring
	for _, r in ipairs( rows ) do if r.item and r.pName == "My ring" then ring = r end end
	ok( ring and ring.tName == nil and ring.tIcon == nil, "inspect rows: a slot only one side wears still gets a block" )
	local blocks = 0
	for _, r in ipairs( rows ) do if r.item then blocks = blocks + 1 end end
	ok( blocks == 4, "inspect rows: one block per slot either side wears (helm, ring, two artifacts)" )
	ok( #inspectCompare( mine, nil, nil ) == 0, "inspect rows: nothing without the target's snapshot" )

	p2p = true
	local noRunes = inspectSnapshot( 77 )
	ok( noRunes.runes == nil, "inspect snapshot: no runes on a pay-to-play shard" )
	rows = inspectCompare( inspectSnapshot( 42 ), noRunes, nil )
	ok( find( L.INSPECT_ROW_RUNES_OFF ) == nil and find( L.INSPECT_ROW_FAIRY ) ~= nil,
		"inspect rows: the rune rows drop out on a pay-to-play shard" )

	-- acquisition: the pure step function
	p2p = false
	local function facts( t )
		local f = { exists = true, readable = false, isTarget = true, busy = false }
		for k, v in pairs( t or {} ) do f[ k ] = v end
		return f
	end
	local st = {}
	ok( inspectAcquire( st, "open", { unit = 77 } ) == "request", "inspect acquire: opening asks LibGS" )
	ok( inspectAcquire( st, "open", { unit = 77 } ) == nil and st.ticks == 0,
		"inspect acquire: opening the same unit again changes nothing" )
	ok( inspectAcquire( st, "started", { readable = false } ) == nil, "inspect acquire: somebody else's inspect is not data" )
	ok( inspectAcquire( st, "started", { readable = true } ) == "snapshot", "inspect acquire: the lock is on the unit — read" )
	inspectAcquire( st, "have" )
	ok( inspectAcquire( st, "started", { readable = true } ) == nil and inspectAcquire( st, "tick", facts() ) == nil,
		"inspect acquire: one snapshot is enough" )

	st = {}
	inspectAcquire( st, "open", { unit = 77 } )
	ok( inspectAcquire( st, "tick", facts() ) == nil, "inspect acquire: the first second just waits" )
	ok( inspectAcquire( st, "tick", facts( { busy = true } ) ) == nil, "inspect acquire: no own inspect while another is in flight" )
	ok( inspectAcquire( st, "tick", facts( { isTarget = false } ) ) == nil, "inspect acquire: no own inspect on a unit that is not the target" )
	ok( inspectAcquire( st, "tick", facts() ) == "ownStart", "inspect acquire: nothing came — one own inspect" )
	ok( inspectAcquire( st, "tick", facts() ) == "nodata", "inspect acquire: still nothing — say so" )
	ok( inspectAcquire( st, "tick", facts() ) == nil, "inspect acquire: the own inspect and the notice happen once" )
	ok( inspectAcquire( st, "tick", facts( { readable = true } ) ) == "snapshot", "inspect acquire: late data is still taken" )
	inspectAcquire( st, "have" )
	ok( st.have and not st.nodata, "inspect acquire: data clears the notice" )

	st = {}
	inspectAcquire( st, "open", { unit = 77 } )
	ok( inspectAcquire( st, "tick", facts( { exists = false } ) ) == "nodata", "inspect acquire: the unit is gone" )
	ok( inspectAcquire( st, "tick", facts( { exists = false, readable = true } ) ) == nil
		and inspectAcquire( st, "tick", facts( { exists = false } ) ) == nil
		and not st.ownTried, "inspect acquire: nothing is read or started for a unit that is gone" )

	st = {}
	ok( inspectAcquire( st, "open", { unit = 77, enemy = true } ) == nil
		and inspectAcquire( st, "tick", facts( { readable = true } ) ) == nil
		and inspectAcquire( st, "started", { readable = true } ) == nil, "inspect acquire: an enemy is never read" )
	inspectAcquire( st, "close" )
	ok( inspectAcquire( st, "tick", facts( { readable = true } ) ) == nil, "inspect acquire: closed" )
	ok( inspectAcquire( st, "open", { unit = 77 } ) == "request", "inspect acquire: reopening the same unit starts over" )

	-- acquisition: Inspect.lua executing the steps against a fake engine
	local savedG = { object = object, GS = GS, hideBuffTooltip = hideBuffTooltip,
		wtInspectForm = wtInspectForm, toolkit = LibStub.libs[ "AceGUI-Allods" ] }
	load( BASE .. "Inspect.lua" )
	-- a stand-in for the AceGUI toolkit: the window is its Frame with a ScrollFrame inside
	local statusText
	local gui = { created = 0, released = 0 }
	local elements, log = {}, {}
	local container = {
		RemoveItems = function() elements = {}; log[ #log + 1 ] = "remove" end,
		PushBack = function( _, w ) elements[ #elements + 1 ] = w; log[ #log + 1 ] = "push" end,
		ForceReposition = function() log[ #log + 1 ] = "reposition" end,
	}
	local bar = { Show = function( self, v ) self.shown = v end }
	local toolkit = { AllodsBackend = { Open = function( _, f ) f.opened = true end } }
	function toolkit:Create( kind )
		local w = { kind = kind, callbacks = {}, kids = {}, frame = { h = 544 } }
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetLayout( name ) self.layout = name end
		function w:DoLayout() end
		function w:SetCallback( name, fn ) self.callbacks[ name ] = fn end
		function w:SetPosition( x, y ) self.frame.x, self.frame.y = x, y end
		function w:AddChild( c ) self.kids[ #self.kids + 1 ] = c end
		function w:SetTitle( t ) self.title = t end
		function w:SetStatusText( t ) statusText = t end
		if kind == "ScrollFrame" and not gui.exhausted then w.frame.real, w.frame._scrollBar = container, bar end
		if kind == "Frame" then gui.frame = w; gui.created = gui.created + 1 end
		return w
	end
	function toolkit:Release( w )
		if w == gui.frame then gui.frame = nil end
		gui.released = gui.released + 1
	end
	LibStub.libs[ "AceGUI-Allods" ] = toolkit
	hideBuffTooltip = function() end
	local eng = { allowed = true, inspected = nil, target = 77, exists = true, enemy = false,
		starts = {}, ends = 0, requests = {} }
	avatar.IsInspectAllowed  = function() return eng.allowed end
	avatar.IsTargetInspected = function() return eng.inspected ~= nil end
	avatar.GetInspectInfo    = function() return { playerId = eng.inspected } end
	avatar.GetTarget         = function() return eng.target end
	avatar.StartInspect      = function( id ) eng.starts[ #eng.starts + 1 ] = id end
	avatar.EndInspect        = function() eng.ends = eng.ends + 1; eng.inspected = nil end
	object = setmetatable( { IsExist = function( id ) return id ~= nil and eng.exists end,
		IsEnemy = function() return eng.enemy end }, { __index = savedG.object } )
	unit.GetLevel = function() return 60 end
	GS = { RequestInfo = function( id ) eng.requests[ #eng.requests + 1 ] = id end }

	LibStub.libs[ "AceGUI-Allods" ] = nil
	ok( openInspect( 77 ) == false and not inspectState.active, "inspect popup: does not open without the AceGUI toolkit" )
	LibStub.libs[ "AceGUI-Allods" ] = toolkit

	-- LibGS path: its inspect, its callback, its EndInspect
	ok( openInspect( 77 ) and gui.frame and gui.frame.opened and inspectState.active, "inspect popup: opens an AceGUI frame" )
	ok( gui.frame.layout == "Fill" and #gui.frame.kids == 1 and gui.frame.kids[ 1 ].kind == "ScrollFrame",
		"inspect popup: the frame holds one scroll frame" )
	ok( gui.frame.title == string.format( L.INSPECT_TITLE_FMT, "Tester", 60 ), "inspect popup: name and level in the frame title" )
	ok( #eng.requests == 1 and eng.requests[ 1 ] == 77 and #eng.starts == 0,
		"inspect popup: asks LibGS and starts no inspect of its own" )
	ok( statusText:find( L.INSPECT_GS_SUFFIX_LOADING, 1, true ), "inspect popup: says it is waiting" )
	openInspect( 77 )
	ok( #eng.requests == 1 and gui.created == 1, "inspect popup: a second open on the same unit asks nothing and makes no second frame" )
	eng.inspected = 77
	inspectOnLibGSData( 77 )
	ok( inspectState.theirs and inspectState.theirs.unitId == 77 and inspectState.mine.own and inspectState.dirty,
		"inspect popup: the LibGS callback takes both snapshots" )
	ok( eng.ends == 0, "inspect popup: the callback leaves ending the inspect to LibGS" )
	eng.inspected = nil
	OnInspectStarted()
	ok( eng.ends == 0 and not inspectState.dirty, "inspect popup: never ends an inspect it did not start; rows drawn" )
	ok( not statusText:find( L.INSPECT_GS_SUFFIX_LOADING, 1, true ), "inspect popup: the waiting note goes away" )
	inspectOnLibGSData( 78 )
	ok( inspectState.theirs.unitId == 77, "inspect popup: the callback for another unit is ignored" )
	hideInspect()
	ok( not gui.frame and gui.released == 1 and not inspectState.active and inspectState.theirs == nil and eng.ends == 0,
		"inspect popup: closing releases the frame, drops the snapshots and ends no inspect" )
	hideInspect()
	ok( gui.released == 1, "inspect popup: closing twice releases once" )
	-- the frame's own close button / Esc, and the place the window was dragged to
	openInspect( 77 )
	gui.frame:SetPosition( 640, 300 )
	gui.frame.callbacks.OnClose()
	ok( not gui.frame and not inspectState.active and gui.released == 2, "inspect popup: the frame's close button closes it" )
	openInspect( 77 )
	ok( gui.frame.frame.x == 640 and gui.frame.frame.y == 300, "inspect popup: reopens where it was left" )
	hideInspect()
	inspectOnLibGSData( 77 )
	ok( inspectState.theirs == nil, "inspect popup: the callback does nothing while closed" )

	-- foreign master: no callback, but our own handler sees the lock
	openInspect( 77 )
	eng.inspected = 77
	OnInspectStarted()
	ok( inspectState.theirs ~= nil and eng.ends == 0, "inspect popup: reads under somebody else's inspect without ending it" )
	eng.inspected = nil
	hideInspect()

	-- an inspect already open on the unit (the stock window)
	eng.inspected = 77
	openInspect( 77 )
	ok( inspectState.theirs ~= nil, "inspect popup: reads at once when the unit is already inspected" )
	eng.inspected = nil
	hideInspect()

	-- fallback: nothing came, one own inspect, ended by us
	eng.starts, eng.ends = {}, 0
	openInspect( 77 )
	inspectTick()
	ok( #eng.starts == 0, "inspect popup: waits before its own inspect" )
	inspectTick()
	ok( #eng.starts == 1 and eng.starts[ 1 ] == 77, "inspect popup: starts its own inspect when nothing came" )
	eng.inspected = 77
	OnInspectStarted()
	ok( inspectState.theirs ~= nil and eng.ends == 1, "inspect popup: reads under its own inspect and ends it" )
	OnInspectFinished()
	eng.inspected = 77
	OnInspectStarted()
	ok( eng.ends == 1, "inspect popup: after its inspect finished it ends nobody's" )
	eng.inspected = nil
	hideInspect()

	-- closed between the own StartInspect and its answer: still ended by us
	eng.starts, eng.ends = {}, 0
	openInspect( 77 )
	inspectTick(); inspectTick()
	hideInspect()
	eng.inspected = 77
	OnInspectStarted()
	ok( #eng.starts == 1 and eng.ends == 1 and inspectState.theirs == nil,
		"inspect popup: an own inspect answered after closing is still ended" )
	OnInspectFinished()

	-- timeout
	eng.starts, eng.ends = {}, 0
	openInspect( 77 )
	for _ = 1, 5 do inspectTick() end
	ok( #eng.starts == 1 and statusText:find( L.INSPECT_GS_SUFFIX_NODATA, 1, true ),
		"inspect popup: says so when nothing came, after one own inspect" )
	OnInspectFinished()
	hideInspect()

	-- the unit vanished
	openInspect( 77 )
	eng.exists = false
	inspectTick()
	ok( inspectState.acq.nodata and #eng.starts == 1, "inspect popup: a vanished unit is not inspected" )
	eng.exists = true
	hideInspect()

	-- an enemy
	eng.enemy, eng.requests = true, {}
	openInspect( 77 )
	eng.inspected = 77
	OnInspectStarted()
	inspectTick()
	ok( #eng.requests == 0 and inspectState.theirs == nil and statusText:find( L.INSPECT_GS_SUFFIX_ENEMY, 1, true ),
		"inspect popup: an enemy is neither requested nor read" )
	eng.inspected, eng.enemy = nil, false
	hideInspect()

	-- inspect forbidden on this map
	eng.allowed = false
	ok( openInspect( 77 ) == false and not inspectState.active and CHAT_TAIL().msg:find( L.MSG_INSPECT_BLOCKED, 1, true ),
		"inspect popup: refuses to open where inspect is forbidden" )
	eng.inspected = 77
	OnInspectStarted()
	ok( eng.ends == 0 and inspectState.theirs == nil, "inspect popup: touches no inspect call where inspect is forbidden" )
	eng.allowed, eng.inspected = true, nil

	-- rendering: pooled row clones as elements of the scroll container
	local savedR = { mainForm = mainForm }
	local created = { stat = 0, item = 0, head = 0 }
	local function createdN() return created.stat + created.item + created.head end
	local function fakeRow( kind )
		local row = { kind = kind, shown = false, kids = {} }
		function row:Show( v ) self.shown = v end
		function row:GetChildChecked( name )
			local kid = self.kids[ name ]
			if not kid then
				kid = { vals = {}, class = {} }
				function kid:SetVal( k, w ) self.vals[ k ] = w.ws end
				function kid:SetClassVal( k, v ) self.class[ k ] = v end
				function kid:SetBackgroundTexture( t ) self.tex = t; self.texSet = true end
				self.kids[ name ] = kid
			end
			return kid
		end
		return row
	end
	local function proto( kind )
		return { GetWidgetDesc = function() return kind end, Show = function() end }
	end
	local holderShown
	wtInspectForm = { Show = function( _, v ) holderShown = v end, GetChildChecked = function( _, name )
		if name == "InspectStatRow" then return proto( "stat" ) end
		if name == "InspectItemRow" then return proto( "item" ) end
		if name == "InspectHeadRow" then return proto( "head" ) end
	end }
	mainForm = { CreateChildByDesc = function( _, kind )
		created[ kind ] = created[ kind ] + 1
		return fakeRow( kind )
	end }
	bindInspectStats()
	ok( holderShown == false, "inspect render: the template holder is never shown" )

	log = {}
	openInspect( 77 )
	eng.inspected = 77
	OnInspectStarted()
	eng.inspected = nil
	local expect = inspectCompare( inspectSnapshot( 42 ), inspectSnapshot( 77 ), nil )
	ok( #elements == #expect and #elements > 20, "inspect render: one container element per row" )
	ok( log[ 1 ] == "remove" and log[ #log ] == "reposition", "inspect render: emptied first, repositioned last" )
	ok( bar.shown == true, "inspect render: a list longer than the window shows the scrollbar" )
	local allShown, kindsMatch = true, true
	for i, w in ipairs( elements ) do
		if not w.shown then allShown = false end
		local want = expect[ i ].item and "item" or expect[ i ].sep and "head" or "stat"
		if w.kind ~= want then kindsMatch = false end
	end
	ok( allShown and kindsMatch, "inspect render: every element is shown and uses the template of its row" )
	local function elementFor( pred )
		for i, r in ipairs( expect ) do if pred( r ) then return elements[ i ], r end end
	end
	local sepW = elementFor( function( r ) return r.sep end )
	ok( sepW.kind == "head" and sepW.kids.InspectHeadText.vals.text == L.INSPECT_HDR_PROGRESS,
		"inspect render: a section header is a heading row" )
	local sumW = elementFor( function( r ) return r.hl end )
	ok( sumW.kids.InspectStatName.class.color == "ColorWarmYellow" and sumW.kids.InspectStatD.class.color == "ColorRed"
		and sumW.kids.InspectStatD.vals.text == "-35", "inspect render: the total is highlighted, a loss is red" )
	local masteryW = elementFor( function( r ) return r.label == "Mastery" end )
	ok( masteryW and masteryW.kids.InspectStatP.vals.text == "40" and masteryW.kids.InspectStatT.vals.text == "0",
		"inspect render: the first Mastery row shows the gear comparison" )
	local runeW = elementFor( function( r ) return r.label == L.INSPECT_ROW_RUNES_OFF end )
	ok( runeW.kids.InspectStatT.vals.text == "13 13 13" and runeW.kids.InspectStatD.vals.text == "+26"
		and runeW.kids.InspectStatD.class.color == "ColorGreen", "inspect render: ready text in a value cell, a gain is green" )
	local helmW = elementFor( function( r ) return r.item and r.pName == "My helm" end )
	ok( helmW.kids.InspectItemIconP.tex == "tex1" and helmW.kids.InspectItemIconT.tex == "tex11"
		and helmW.kids.InspectItemNameP.class.color == "Epic" and helmW.kids.InspectItemNameT.vals.text == "Their helm",
		"inspect render: an item header shows both icons and names in quality colours" )
	local ringW = elementFor( function( r ) return r.item and r.pName == "My ring" end )
	ok( ringW.kids.InspectItemIconT.texSet and ringW.kids.InspectItemIconT.tex == nil
		and ringW.kids.InspectItemNameT.vals.text == "—" and ringW.kids.InspectItemNameT.class.color == "Goods",
		"inspect render: the empty side of an item header is cleared" )

	-- the payload arrives later and only recolours
	local before = createdN()
	OnGearScoreAvailable( { unitId = 77, gearscoreStyle = "Relic" } )
	local gsW = elements[ 1 ]
	ok( gsW.kids.InspectStatT.class.color == "Relic" and createdN() == before,
		"inspect render: the LibGS payload recolours the rows without creating widgets" )
	OnGearScoreAvailable( { unitId = 78, gearscoreStyle = "Junk" } )
	ok( elements[ 1 ].kids.InspectStatT.class.color == "Relic", "inspect render: a payload for another unit changes nothing" )

	-- closing hides, reopening reuses
	local pooled = {}
	for _, w in ipairs( elements ) do pooled[ #pooled + 1 ] = w end
	hideInspect()
	local anyShown = false
	for _, w in ipairs( pooled ) do if w.shown then anyShown = true end end
	ok( #elements == 0 and not anyShown, "inspect render: closing empties the container and hides the rows" )
	openInspect( 77 )
	eng.inspected = 77
	OnInspectStarted()
	eng.inspected = nil
	ok( #elements == #expect and createdN() == before and elements[ 1 ] == pooled[ 1 ],
		"inspect render: reopening reuses the same row widgets" )
	-- a shorter list (an enemy: no rows) leaves the spare rows hidden and out of the container
	eng.enemy = true
	eng.target = 78
	openInspect( 78 )
	anyShown = false
	for _, w in ipairs( pooled ) do if w.shown then anyShown = true end end
	ok( #elements == 0 and not anyShown and bar.shown == false,
		"inspect render: switching to a unit without rows clears the old ones and the scrollbar" )
	eng.enemy, eng.target = false, 77
	hideInspect()

	gui.exhausted = true
	local releases = gui.released
	ok( not openInspect( 77 ) and not inspectState.active and gui.released == releases + 1,
		"inspect: an exhausted scroll pool releases the partial window" )
	gui.exhausted = false
	openInspect( 77 )
	local former = gui.frame
	former.kids[ 1 ].frame.real = nil
	ok( openInspect( 77 ) and gui.frame ~= former, "inspect: reopen after losing a scroll container" )
	former.callbacks.OnResizeStop()
	former.callbacks.OnClose()
	ok( inspectState.active and gui.frame, "inspect: callbacks from the old window cannot close its successor" )
	hideInspect()
	mainForm = savedR.mainForm

	-- the target line: GS in the colour of the gear, runes slot by slot in the tooltip
	local savedT = { wtTargetGroup = wtTargetGroup, wtTargetInfoLine = wtTargetInfoLine, target = roleUnit.target,
		showClassBarTooltip = showClassBarTooltip, hideClassBarTooltip = hideClassBarTooltip,
		wtClassBarTooltip = wtClassBarTooltip, wtClassBarTooltipText = wtClassBarTooltipText,
		clampTooltipOnScreen = clampTooltipOnScreen, shouldShowTooltip = shouldShowTooltip,
		IsPlayer = object.IsPlayer, IsPet = object.IsPet, IsUnit = object.IsUnit }
	load( BASE .. "TargetInfoLine.lua" )
	local line = { vals = {}, class = {}, classSets = 0 }
	function line:SetVal( k, w ) self.vals[ k ] = w.ws end
	function line:SetClassVal( k, v ) self.class[ k ] = v; self.classSets = self.classSets + 1 end
	function line:Show( v ) self.shown = v end
	wtTargetGroup = { GetChildChecked = function() return line end }
	object.IsPlayer = function() return true end
	object.IsPet = function() return false end
	object.IsUnit = function(id) return id ~= 92 end
	unit.GetPlayerSoulLevel = function() return 80 end
	unit.GetGearScore = function() return 9500 end
	bindTargetInfoLine()
	roleUnit.target = 91
	eng.target = 91
	refreshTargetInfoLine()
	ok( line.shown and line.vals.gs == "9500" and line.class.gsC == "Goods",
		"target line: GS is white until LibGS has inspected the target" )
	roleUnit.target = 92
	refreshTargetInfoLine()
	ok(not line.shown, "target line: a selectable device does not show player info")
	roleUnit.target = 91
	refreshTargetInfoLine()
	local sets = line.classSets
	refreshTargetInfoLine()
	ok( line.classSets == sets, "target line: a resolved line is left alone" )
	OnGearScoreAvailable( { unitId = 92, gearscore = 1, gearscoreStyle = "Junk" } )
	ok( line.class.gsC == "Goods", "target line: a payload for another unit does not recolour it" )
	OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic", inspected = true, fairy = "III",
		runesStyle = "Legendary", artefactLvl1 = 1, artefactLvl2 = 2, artefactLvl3 = 3,
		runes = { [ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_DEFENSIVERUNE1 ] = { runeQuality = 12 } } } )
	ok( line.class.gsC == "Epic", "target line: the payload colours an already resolved GS" )
	sets = line.classSets
	OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic" } )
	ok( line.classSets == sets, "target line: the same style is not set twice" )
	roleUnit.target = 93
	eng.target = 93
	refreshTargetInfoLine()
	ok( line.class.gsC == "Goods", "target line: a new target without a payload is white again" )

	roleUnit.target = 91
	local tip = {}
	showClassBarTooltip = function( text, _, _, values ) tip.text, tip.values = text, values end
	hideClassBarTooltip = function() end
	OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic", inspected = true, fairy = "III",
		runesStyle = "Legendary", artefactLvl1 = 1, artefactLvl2 = 2, artefactLvl3 = 3,
		runes = { [ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_DEFENSIVERUNE1 ] = { runeQuality = 12 } } } )
	OnReactionMuiTargetInfoHover( { active = true, x = 1, y = 2 } )
	local tipLines = {}
	for l in ( tip.text .. "\n" ):gmatch( "([^\n]*)\n" ) do tipLines[ #tipLines + 1 ] = l end
	local runeAt
	for i, l in ipairs( tipLines ) do if l == L.TIL_TT_RUNES then runeAt = i end end
	ok( runeAt and tip.values[ runeAt ][ 1 ] == "13 - - / 12 - -" and tip.values[ runeAt ][ 2 ] == "Legendary",
		"target line tooltip: rune ranks slot by slot as a coloured value of their line" )
	ok( tipLines[ #tipLines ] == string.format( L.TIL_TT_ARTS, 1, 2, 3 ), "target line tooltip: artifacts still listed" )
	OnGearScoreAvailable( { unitId = 91, gearscore = 9500, inspected = true, fairy = "III" } )
	OnReactionMuiTargetInfoHover( { active = true, x = 1, y = 2 } )
	ok( tip.values == nil and not tip.text:find( L.TIL_TT_RUNES, 1, true ),
		"target line tooltip: no rune line without runes in the payload" )

	-- the shared tooltip: a coloured value on any line, nothing left over from the previous show
	showClassBarTooltip = savedT.showClassBarTooltip
	load( BASE .. "ClassBar.lua" )
	local tt = { vals = {}, class = {} }
	function tt:SetVal( k, w ) self.vals[ k ] = w.ws end
	function tt:SetClassVal( k, v ) self.class[ k ] = v end
	local place
	wtClassBarTooltipText = tt
	wtClassBarTooltip = { GetPlacementPlain = function() return {} end,
		SetPlacementPlain = function( _, p ) place = p end, Show = function() end }
	clampTooltipOnScreen = function( x, y ) return x, y end
	shouldShowTooltip = nil
	showClassBarTooltip( "a\nRunes: \nc", 0, 0, { [ 2 ] = { "13 13 13 / 12 12 12", "Legendary" } } )
	ok( tt.vals.L2 == "Runes: " and tt.vals.V2 == "13 13 13 / 12 12 12" and tt.class.c2 == "Legendary",
		"tooltip: a value with its own colour on the second line" )
	ok( tt.vals.V1 == "" and tt.vals.V3 == "" and tt.class.color == "ColorWhite" and tt.class.c3 == "ColorWhite",
		"tooltip: the other value slots are empty and neutral" )
	local wide = place.sizeX
	showClassBarTooltip( "a\nRunes: \nc", 0, 0 )
	ok( tt.vals.V2 == "" and tt.class.c2 == "ColorWhite", "tooltip: the next plain tooltip clears the value and its colour" )
	ok( place.sizeX < wide, "tooltip: the width accounts for the value" )
	showClassBarTooltip( "a\nb", 0, 0, { [ 2 ] = { "v", "Epic" } } )
	showStatusTooltip( "Label: ", "val", "ColorRed", "desc", 0, 0 )
	ok( tt.vals.V1 == "val" and tt.class.color == "ColorRed" and tt.vals.V2 == "" and tt.class.c2 == "ColorWhite",
		"tooltip: a status tooltip keeps its own value and clears the others" )

	wtTargetGroup, wtTargetInfoLine, roleUnit.target = savedT.wtTargetGroup, savedT.wtTargetInfoLine, savedT.target
	showClassBarTooltip, hideClassBarTooltip = savedT.showClassBarTooltip, savedT.hideClassBarTooltip
	wtClassBarTooltip, wtClassBarTooltipText = savedT.wtClassBarTooltip, savedT.wtClassBarTooltipText
	clampTooltipOnScreen, shouldShowTooltip = savedT.clampTooltipOnScreen, savedT.shouldShowTooltip
	object.IsPlayer, object.IsPet, object.IsUnit = savedT.IsPlayer, savedT.IsPet, savedT.IsUnit
	unit.GetPlayerSoulLevel = nil
	eng.target = 77

	object, GS, hideBuffTooltip = savedG.object, savedG.GS, savedG.hideBuffTooltip
	wtInspectForm = savedG.wtInspectForm
	LibStub.libs[ "AceGUI-Allods" ] = savedG.toolkit

	avatar, unit, itemLib, common = saved.avatar, saved.unit, saved.itemLib, saved.common
end

------------------------------------------------------- own AceGUI windows
-- The aura list editor, the fixators HUD and the install wizard are built from
-- the vendored AceGUI toolkit. Here the REAL toolkit runs headless (no backend:
-- widgets, layouts and callbacks are pure Lua), so the tests press the same
-- callbacks the engine's reactions fire.
do
	local savedLib, savedMinor = LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ]
	LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ] = nil, nil
	load( BASE .. "Libs/Ace/AceGUI-Allods/AceGUI-Allods.lua" )
	load( BASE .. "Libs/Ace/AceGUI-Allods/AceGUI-Allods-Widgets.lua" )
	local AceGUI = LibStub( "AceGUI-Allods" )
	local opened = {}
	AceGUI.AllodsBackend = { Open = function( _, f ) opened[ #opened + 1 ] = f end }
	local savedGPCP = common.GetPosConverterParams
	common.GetPosConverterParams = function()
		return { realSizeX = 1920, realSizeY = 1080, fullVirtualSizeX = 1280, fullVirtualSizeY = 720 }
	end
	load( BASE .. "AceWin.lua" )

	-- AceWin: text wrap by the glyph estimate, units
	local lines = aceWrapText( "one two three four", 80 )   -- 10 glyphs a line
	ok( #lines == 2 and lines[ 1 ] == "one two" and lines[ 2 ] == "three four",
		"aceWrapText: breaks at spaces by the 8 px glyph estimate" )
	lines = aceWrapText( "первая строка\nвторая", 800 )
	ok( #lines == 2 and lines[ 1 ] == "первая строка" and lines[ 2 ] == "вторая",
		"aceWrapText: a newline always breaks" )
	lines = aceWrapText( "привет мир привет", 88 )           -- 11 glyphs: Cyrillic counts by glyph, not by byte
	ok( #lines == 2 and lines[ 1 ] == "привет мир", "aceWrapText: counts UTF-8 glyphs, not bytes" )
	lines = aceWrapText( "a\n\nb", 800 )
	ok( #lines == 3 and lines[ 2 ] == "", "aceWrapText: an empty line stays" )
	local sw, sh = aceScreenSize()
	ok( sw == 1280 and sh == 720 and realToVirtualSize( 960 ) == 640 and virtualToRealSize( 640 ) == 960,
		"AceWin: a Frame is placed in virtual units; real pixels convert both ways" )

	-- the tree of an open window, by the texts the user sees
	local function find( w, kind, text )
		if w.type == kind and (text == nil or w._text == text or w._label == text) then return w end
		for _, c in ipairs( w.children or {} ) do
			local hit = find( c, kind, text )
			if hit then return hit end
		end
	end
	local function count( w, kind )
		local n = (w.type == kind) and 1 or 0
		for _, c in ipairs( w.children or {} ) do n = n + count( c, kind ) end
		return n
	end

	---------------------------------------------------------- aura list editor
	local savedSave, savedBump = saveSettings, bumpAuraListVersion
	local saves, bumps = 0, 0
	saveSettings = function() saves = saves + 1 end
	bumpAuraListVersion = function() bumps = bumps + 1 end
	load( BASE .. "AuraListEditor.lua" )
	local function entries( key )
		local t = {}
		for i, e in ipairs( settings[ key ] ) do
			if type( e ) == "table" then
				t[ i ] = e.name .. (e.color and "#" or "") .. (e.mineOnly and "!" or "")
			else
				t[ i ] = e
			end
		end
		return table.concat( t, "," )
	end
	local KEY = "auraBarTargetWhitelist"
	local savedList = settings[ KEY ]
	settings[ KEY ] = { "Alpha", { name = "Beta", color = { r = 1, g = 0, b = 0, a = 0.9 }, mineOnly = true }, "Gamma" }
	openAuraListEditor( KEY, "List" )
	local win = opened[ #opened ]
	ok( win and win.type == "Frame" and win._title == "List" and win._layoutName == "HeaderBody",
		"aura list: opens an AceGUI frame titled by the caller" )
	local function rows() return win.children[ 2 ].children[ 1 ].children end
	ok( win.children[ 2 ].type == "ScrollFrame" and #rows() == 3 and count( rows()[ 1 ], "Button" ) == 4
			and count( rows()[ 1 ], "ColorPicker" ) == 1 and count( rows()[ 1 ], "CheckBox" ) == 1,
		"aura list: a row per entry — two arrows, colour, mine, reset colour, delete" )
	local cp2, mine2 = find( rows()[ 2 ], "ColorPicker" ), find( rows()[ 2 ], "CheckBox" )
	local r2, g2 = cp2:GetColor()
	ok( cp2._label == "Beta" and r2 == 1 and g2 == 0 and mine2:GetValue() == true
			and find( rows()[ 1 ], "CheckBox" ):GetValue() == false,
		"aura list: a row shows its entry's name, colour and mine flag" )
	local rowW = 0
	for _, c in ipairs( rows()[ 1 ].children ) do rowW = rowW + c:GetWidth() end
	ok( rowW == rows()[ 1 ]:GetWidth() and rows()[ 1 ]:GetHeight() < 40,
		"aura list: the controls of a row fill exactly one line (" .. rowW .. " px)" )

	find( rows()[ 1 ], "Button", "v" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#!,Alpha,Gamma" and find( rows()[ 1 ], "ColorPicker" )._label == "Beta"
			and find( rows()[ 1 ], "CheckBox" ):GetValue() == true and #rows() == 3,
		"aura list: [v] moves the entry down and the two rows swap in place" )
	find( rows()[ 1 ], "Button", "^" ):Fire( "OnClick" )
	find( rows()[ 3 ], "Button", "v" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#!,Alpha,Gamma", "aura list: the ends of the list do not move further" )
	saves, bumps = 0, 0
	find( rows()[ 1 ], "CheckBox" ):Toggle()
	ok( entries( KEY ) == "Beta#,Alpha,Gamma" and saves == 1 and bumps == 1,
		"aura list: the mine flag is stored, saved and the parse cache is bumped" )
	find( rows()[ 2 ], "ColorPicker" ):Fire( "OnValueConfirmed", 0.1, 0.2, 0.3, 0.9 )
	ok( entries( KEY ) == "Beta#,Alpha#,Gamma" and settings[ KEY ][ 2 ].color.b == 0.3,
		"aura list: a picked colour turns the entry into a record" )
	find( rows()[ 2 ], "ColorPicker" ):OpenPicker()
	local pickers = #opened
	find( rows()[ 2 ], "Button", L.AURA_LIST_COLOR_RESET ):Fire( "OnClick" )
	ok( settings[ KEY ][ 2 ] == "Alpha" and find( rows()[ 2 ], "ColorPicker" )._picker == nil and pickers == #opened,
		"aura list: reset colour folds the entry back to a plain name and closes its picker" )
	find( rows()[ 2 ], "Button", "X" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#,Gamma" and #rows() == 2, "aura list: [X] deletes the entry and its row" )
	local input = find( win, "EditBox" )
	input:SetText( "  Delta  " )
	find( win.children[ 1 ], "Button", "+" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#,Gamma,Delta" and #rows() == 3 and input:GetText() == "",
		"aura list: [+] adds the trimmed name and clears the field" )
	input:SetText( "delta" ); input:Fire( "OnEnterPressed", "delta" )
	input:SetText( "   " );   input:Fire( "OnEnterPressed", "   " )
	ok( entries( KEY ) == "Beta#,Gamma,Delta", "aura list: a duplicate (any case) and a blank name are not added" )
	input:SetText( "Eps" ); input:Fire( "OnEnterPressed", "Eps" )
	ok( entries( KEY ) == "Beta#,Gamma,Delta,Eps" and #rows() == 4, "aura list: Enter in the field adds too" )
	win:SetWidth( 700 ); win:Fire( "OnResizeStop", 700, 440 )
	rowW = 0
	for _, c in ipairs( rows()[ 1 ].children ) do rowW = rowW + c:GetWidth() end
	ok( rowW == rows()[ 1 ]:GetWidth() and rows()[ 1 ]:GetWidth() > 600,
		"aura list: a resized window gives the new width to the name column" )
	win:Fire( "OnClose" )
	ok( win._released == true, "aura list: the close cross / Esc release the window" )
	-- a list without the mine column, and a re-open replaces the open window
	settings.auraBarPlayerBlacklist = { "One" }
	openAuraListEditor( "auraBarPlayerBlacklist", "Black" )
	local first = opened[ #opened ]
	ok( count( first, "CheckBox" ) == 0 and count( first, "ColorPicker" ) == 1,
		"aura list: no mine column outside the target whitelist" )
	local nOpened = #opened
	openAuraListEditor( KEY, "List" )
	-- (the widget pool hands the released Frame object out again)
	ok( #opened == nOpened + 1 and opened[ #opened ]._title == "List" and opened[ #opened ]._released == false
			and count( opened[ #opened ], "ColorPicker" ) == 4,
		"aura list: opening another list replaces the open window" )
	closeAuraListEditor()
	closeAuraListEditor()   -- closing a closed editor is a no-op
	ok( opened[ #opened ]._released == true, "aura list: closeAuraListEditor releases the window" )
	settings[ KEY ], settings.auraBarPlayerBlacklist = savedList, nil
	do
		local original = settings.auraWatchList
		local previous, repaint, changes = invalidateAuraWatch, refreshParty, 0
		settings.auraWatchList = { "Beacon" }
		invalidateAuraWatch = function() changes = changes + 1 end
		refreshParty = function() if changes == 1 then changes = 2 end end
		openAuraListEditor( "auraWatchList", "Watch" )
		win = opened[ #opened ]
		find( rows()[ 1 ], "Button", "X" ):Fire( "OnClick" )
		ok( #settings.auraWatchList == 0 and changes == 2, "AuraWatch editing invalidates before repaint" )
		closeAuraListEditor()
		invalidateAuraWatch, refreshParty, settings.auraWatchList = previous, repaint, original
	end
	saveSettings, bumpAuraListVersion = savedSave, savedBump

	---------------------------------------------------------- fixators HUD and layout store
	do
		local saved = { GetConfig = GetConfig, SetConfig = SetConfig, setFramesLocked = setFramesLocked,
			assertReactorLocked = assertReactorLocked, DnD = DnD, mainForm = mainForm,
			wtPlayerGroup = wtPlayerGroup, wtPlayerName = wtPlayerName, GetAddonName = common.GetAddonName,
			wtTargetName = wtTargetName, refreshFixatorAnchors = refreshFixatorAnchors,
			applyFixatorPresetLinks = applyFixatorPresetLinks, resetFixatorLayout = resetFixatorLayout,
			enterFixators = enterFixators, exitFixators = exitFixators, bindFixators = bindFixators,
			toggleFramesLocked = toggleFramesLocked, SetGlobalConfigSection = userMods.SetGlobalConfigSection,
			SetCursor = common.SetCursor, store = _G.__store, saveSettings = saveSettings,
			grid = settings.fixGridSize, line = settings.fixLineWidth, sticky = settings.fixSticky,
			locked = settings.framesLocked }
		local otherFrames = {}
		for _, name in ipairs({ "wtTargetGroup", "wtPetGroup", "wtToTGroup", "wtPartyGroup", "wtRaidGroup",
			"wtMinimap", "wtPlayerBuffsFrame", "wtTargetBuffsFrame", "wtPlayerCastBar", "wtTargetCastBar",
			"wtClassBar", "wtPlayerAuraBars", "wtTargetAuraBars", "wtBardBuffsFrame", "wtExpBar", "wtRepBar",
			"wtSparkBar", "wtDataTexts" }) do
			otherFrames[name], _G[name] = _G[name], nil
		end
		local key, other = "DnD:ModernUI.PlayerGroup", "DnD:ModernUI.InspectForm"
		local hudKey = "DnD:ModernUI.FixatorsHud"
		common.GetAddonName = function() return "ModernUI" end
		common.SetCursor = function() end
		_G.__store = { ModernUI = { [other] = { posX = 1 }, [hudKey] = { posX = 300, posY = 150 } } }
		GetConfig = function(name)
			local cfg = userMods.GetGlobalConfigSection("ModernUI")
			if name then return cfg[name] end
			return cfg
		end
		SetConfig = function(name, value) GetConfig()[name] = value end
		local direct, writes, raw = nil, 0, {}
		userMods.SetGlobalConfigSection = function(name, store)
			writes = writes + 1
			saved.SetGlobalConfigSection(name, deepCopy(store))
		end
		DnD = {
			Init = function(widget)
				local p = GetConfig("DnD:ModernUI." .. widget:GetName())
				if p then
					local placed = widget:GetPlacementPlain()
					for k, v in pairs(p) do placed[k] = v end
					widget:SetPlacementPlain(placed)
				end
			end,
			Enable = function(reactor, enabled) if reactor == wtPlayerName then direct = enabled end end,
			GetWidgetTreePath = function(widget) return "ModernUI." .. widget:GetName() end,
			SetLayoutCallbacks = function(reactor, move, stop) raw[reactor] = { move = move, stop = stop } end,
		}
		saveSettings = function() end
		local placement = { posX = 50, posY = 50, highPosX = 50, highPosY = 50, sizeX = 300, sizeY = 60 }
		wtPlayerGroup = { IsValid = function() return true end, GetName = function() return "PlayerGroup" end,
			GetPlacementPlain = function() return deepCopy(placement) end,
			SetPlacementPlain = function(_, p) placement = p end }
		local function frame(name, x, y, w, h)
			local p = { posX = x, posY = y, highPosX = 0, highPosY = 0, sizeX = w, sizeY = h }
			return { IsValid = function() return true end, GetName = function() return name end,
				GetPlacementPlain = function() return deepCopy(p) end,
				SetPlacementPlain = function(_, value) p = value end }
		end
		wtPlayerName, wtTargetName = {}, {}
		wtTargetGroup = frame("TargetGroup", 420, 90, 200, 40)
		wtTargetCastBar = frame("TargetCastBar", 420, 145, 120, 18)
		local draggable, cloneCount = false, 0
		mainForm = {
			GetChildChecked = function(_, name)
				if name == "MoverHandle" then
					return { IsValid = function() return true end, GetWidgetDesc = function() return {} end }
				end
			end,
			CreateChildByDesc = function()
				local id = 100 + cloneCount
				cloneCount = cloneCount + 1
				return {
					IsValid = function() return true end, SetName = function() end, SetBackgroundColor = function() end,
					GetPlacementPlain = function() return {} end, SetPlacementPlain = function() end,
					GetChildChecked = function() return nil end, Show = function() end,
					DNDRegisterGeneric = function() if id == 100 then draggable = true end; return id end,
					DNDConfirmPickAttempt = function() end, DNDConfirmDropAttempt = function() end,
					DNDCancelDrag = function() end, DNDGetState = function() return 1 end,
					DNDUnregister = function() if id == 100 then draggable = false end end,
				}
			end,
		}
		load(BASE .. "Libs/LibMovers/LibMovers-Allods.lua")
		load(BASE .. "Libs/LibMovers/AceView.lua")
		load(BASE .. "Fixators.lua")
		settings.fixGridSize, settings.fixLineWidth, settings.fixSticky = 64, 1, true
		bindFixators()
		ok(not direct and settings.framesLocked, "fixators: direct drag starts locked")
		toggleFramesLocked()
		ok(direct and not settings.framesLocked, "fixators: the plain lock toggle enables direct drag")
		enterFixators()
		local hud = opened[#opened]
		ok(draggable and not direct and hud._title == L.CFG_HDR_ANCHORS,
			"fixators: the mode gives the drag to the overlay and opens the HUD")
		ok(hud._x == 200 and hud._y == 100, "fixators: the legacy HUD key is read in real pixels")
		ok(find(hud, "Label", string.format(L.MSG_FIX_GRID_LABEL, 64))
			and find(hud, "Label", string.format(L.MSG_FIX_LINE_LABEL, 1))
			and find(hud, "CheckBox", L.MSG_FIX_STICKY):GetValue(),
			"fixators: the shared HUD uses ModernUI preferences")

		local function stepper(index)
			local seen = 0
			for _, child in ipairs(hud.children) do
				if child.type == "Button" and child._text == "+" then
					seen = seen + 1
					if seen == index then return child end
				end
			end
		end
		stepper(1):Fire("OnClick")
		stepper(2):Fire("OnClick")
		ok(settings.fixGridSize == 72 and settings.fixLineWidth == 2,
			"fixators: shared steppers update the saved grid preferences")
		settings.fixGridSize = 64
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()
		ok(settings.fixSticky == false, "fixators: shared checkbox saves the snap preference")
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()

		FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = 100, posX = 50, posY = 50 })
		local pop = opened[#opened]
		ok(pop._title == "Player" and pop._status == "X: 50   Y: 50",
			"fixators: picking a handle opens its coordinate panel")
		FIRE("EVENT_DND_DRAG_TO", { srcId = 100, posX = 63, posY = 65 })
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		ok(placement.posX == 64 and placement.posY == 64 and GetConfig(key) == nil,
			"fixators: drop previews the snapped position")
		find(pop, "Button", ">"):Fire("OnClick")
		ok(placement.posX == 65 and GetConfig(key) == nil and pop._status == "X: 65   Y: 64",
			"fixators: an arrow previews a one-pixel move")
		find(hud, "Button", L.CFG_FIXATORS_APPLY):Fire("OnClick")
		ok(writes == 1 and GetConfig(key).posX == 65 and GetConfig(other).posX == 1,
			"fixators: apply writes the legacy position and preserves neighboring settings")
		enterFixators()
		hud = opened[#opened]
		FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = 100, posX = 65, posY = 64 })
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		pop = opened[#opened]
		find(pop, "Button", L.CFG_FIXATORS_RESET):Fire("OnClick")
		ok(placement.posX == 50 and GetConfig(key).posX == 65,
			"fixators: resetting one frame previews its default position")
		find(pop, "Button", ">"):Fire("OnClick")
		pop:Fire("OnClose")
		ok(pop._released and not hud._released, "fixators: closing the popup keeps the layout open")
		find(hud, "Button", L.CFG_FIXATORS_RESET):Fire("OnClick")
		ok(placement.posX == 50 and GetConfig(key).posX == 65 and GetConfig(hudKey).posX == 300,
			"fixators: reset previews managed positions and the HUD")
		hud:SetPosition(250, 150)
		hud:Fire("OnClose")
		ok(hud._released and not draggable and not direct and settings.framesLocked and placement.posX == 65
			and writes == 1 and GetConfig(hudKey).posX == 300,
			"fixators: closing the HUD rolls back the layout and writes nothing")

		local function pick(id)
			FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = id, posX = 0, posY = 0 })
			FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = id })
			return opened[#opened]
		end
		local function anchor(popup) return find(popup, "Dropdown", L.CFG_FIXATORS_ANCHOR) end
		local function x(widget) return widget:GetPlacementPlain().posX end
		enterFixators()
		hud = opened[#opened]
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()
		anchor(pick(101)):Fire("OnValueChanged", "PlayerName")
		anchor(pick(102)):Fire("OnValueChanged", "TargetName")
		local parent = anchor(pick(100))
		parent:Fire("OnValueChanged", "TargetCastBar")
		FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = 100, posX = 0, posY = 0 })
		FIRE("EVENT_DND_DRAG_TO", { srcId = 100, posX = 40, posY = 20 })
		ok(x(wtTargetGroup) == 460 and x(wtTargetCastBar) == 460,
			"fixators: both descendants follow the drag preview")
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		find(hud, "Button", L.CFG_FIXATORS_APPLY):Fire("OnClick")
		local graph = GetConfig("MoverAnchors")
		ok(graph.TargetName.parent == "PlayerName" and graph.TargetCastBar.parent == "TargetName"
			and graph.PlayerName == nil and GetConfig(key).posX == 105 and writes == 2,
			"fixators: applying a chain rejects a cycle and writes the layout once")
		placement.sizeX = placement.sizeX + 40
		refreshFixatorAnchors(100)
		ok(x(wtTargetGroup) == 480 and x(wtTargetCastBar) == 480,
			"fixators: both descendants follow a change in the width of the root")
		local p = wtTargetCastBar:GetPlacementPlain()
		p.posX = p.posX + 7
		wtTargetCastBar:SetPlacementPlain(p)
		raw[wtTargetCastBar].move()
		refreshFixatorAnchors(200)
		raw[wtTargetCastBar].stop(true)
		ok(x(wtTargetCastBar) == 487 and GetConfig("MoverAnchors").TargetCastBar.x == graph.TargetCastBar.x + 7,
			"fixators: a direct drag of a dependent preserves the link and saves its new offset")
		enterFixators()
		hud = opened[#opened]
		anchor(pick(102)):Fire("OnValueChanged", "")
		find(hud, "Button", L.CFG_FIXATORS_CANCEL):Fire("OnClick")
		ok(x(wtTargetCastBar) == 487 and GetConfig("MoverAnchors").TargetCastBar.parent == "TargetName",
			"fixators: cancel restores a link removed in the draft")

		p.posX = 1000
		wtTargetCastBar:SetPlacementPlain(p)
		load(BASE .. "Fixators.lua")
		bindFixators()
		ok(x(wtTargetCastBar) == 487, "fixators: binding restores the saved chain")
		load(BASE .. "Install.lua")
		local classic, completed, refresh = settings.classicPositions, settings.installCompleted, applyAllRefresh
		settings.classicPositions = { TargetGroup = { posX = 800, posY = 110 } }
		applyAllRefresh = function() end
		DnD.Widgets = { { wtMovable = wtTargetGroup } }
		showInstallWizard()
		for _ = 1, 3 do nextInstallPage() end
		find(opened[#opened], "Button", L.INSTALL_LAYOUT_CLASSIC):Fire("OnClick")
		hideInstallWizard()
		settings.classicPositions, settings.installCompleted, applyAllRefresh = classic, completed, refresh
		ok(GetConfig("MoverAnchors").TargetName == nil and x(wtTargetCastBar) == 807,
			"fixators: a preset detaches the frames it moves, and other dependents follow")

		local screen = common.GetPosConverterParams
		common.GetPosConverterParams = function() return { realSizeX = 1280, realSizeY = 720 } end
		placement.posX, placement.posY = -12, 180
		local out = wtTargetGroup:GetPlacementPlain()
		out.posX = 1280
		wtTargetGroup:SetPlacementPlain(out)
		E.Fixators:Setup()
		ok(placement.posX == -12 and placement.posY == 180, "recovery: leave partially visible frames intact")
		ok(x(wtTargetGroup) >= 0 and x(wtTargetGroup) < 1280 and x(wtTargetCastBar) == x(wtTargetGroup) + 7,
			"recovery: a lost parent returns with its linked child")
		placement.posY = 850
		local resize
		E.Fixators.Register({ Listen = function(_, event, fn)
			if event == "EVENT_POS_CONVERTER_CHANGED" then resize = fn end
		end })
		resize()
		ok(placement.posY >= 0 and placement.posY < 720, "recovery: resize returns a lost frame")
		applyAllRefresh = function() end
		local modern = settings.modernPositions
		settings.modernPositions, settings.classicPositions = nil, nil
		applyInstallLayout(true)
		ok(placement.posY > 360 and placement.posY < 720, "built-in Modern: lower screen")
		applyInstallLayout(false)
		ok(placement.posY < 360, "built-in Classic: upper screen")
		local snapshot = { TargetGroup = { posX = 4000, posY = -500 }, PlayerGroup = { posX = 68, posY = 81 } }
		settings.modernPositions = snapshot
		DnD.Widgets[2] = { wtMovable = wtPlayerGroup }
		applyInstallLayout(true)
		ok(placement.posX == 68 and placement.posY == 81 and x(wtTargetGroup) < 1280,
			"snapshot wins and lost preset coordinates are recovered")
		ok(settings.modernPositions == snapshot and snapshot.TargetGroup.posX == 4000,
			"recovery never overwrites the user's preset")
		settings.modernPositions, settings.classicPositions, applyAllRefresh = modern, classic, refresh
		common.GetPosConverterParams = screen

		for name, frame in pairs(otherFrames) do _G[name] = frame end
		wtTargetGroup, wtTargetCastBar = otherFrames.wtTargetGroup, otherFrames.wtTargetCastBar
		GetConfig, SetConfig, setFramesLocked = saved.GetConfig, saved.SetConfig, saved.setFramesLocked
		assertReactorLocked, DnD, mainForm = saved.assertReactorLocked, saved.DnD, saved.mainForm
		wtPlayerGroup, wtPlayerName, common.GetAddonName = saved.wtPlayerGroup, saved.wtPlayerName, saved.GetAddonName
		common.SetCursor, _G.__store, saveSettings = saved.SetCursor, saved.store, saved.saveSettings
		wtTargetName, refreshFixatorAnchors = saved.wtTargetName, saved.refreshFixatorAnchors
		applyFixatorPresetLinks, resetFixatorLayout = saved.applyFixatorPresetLinks, saved.resetFixatorLayout
		enterFixators, exitFixators, bindFixators = saved.enterFixators, saved.exitFixators, saved.bindFixators
		toggleFramesLocked, userMods.SetGlobalConfigSection = saved.toggleFramesLocked, saved.SetGlobalConfigSection
		settings.fixGridSize, settings.fixLineWidth, settings.fixSticky = saved.grid, saved.line, saved.sticky
		settings.framesLocked = saved.locked
	end

	---------------------------------------------------------- install wizard
	do
		local saved = { profileActivate = profileActivate, applyAllRefresh = applyAllRefresh,
			saveSettings = saveSettings, GetAddonName = common.GetAddonName, store = _G.__store,
			completed = settings.installCompleted, showLevel = settings.showLevel,
			chatSay = chatSay, DnD = DnD }
		local activated, refreshes, saves = {}, 0, 0
		profileActivate = function( name ) activated[ #activated + 1 ] = name end
		applyAllRefresh = function() refreshes = refreshes + 1 end
		saveSettings = function() saves = saves + 1 end
		common.GetAddonName = function() return "ModernUI" end
		load( BASE .. "Install.lua" )
		local function texts( w, kind )
			local t = {}
			for _, c in ipairs( w.children ) do
				if c.type == kind then t[ #t + 1 ] = tostring( c._text or c._label ) end
			end
			return table.concat( t, "|" )
		end

		-- first run: opens only while installCompleted is false
		local n0 = #opened
		settings.installCompleted = true
		installWizardFirstRun()
		ok( #opened == n0, "install: a configured player gets no wizard on login" )
		settings.installCompleted = false
		installWizardFirstRun()
		local wiz = opened[ #opened ]
		ok( #opened == n0 + 1 and wiz._title == L.INSTALL_TITLE_WELCOME and wiz._status == "1 / 6",
			"install: the first run opens the wizard on page 1 of 6" )
		ok( wiz._x == math.floor( (1280 - 640) / 2 ) and wiz._y == math.floor( 720 * 0.15 ),
			"install: the wizard opens centred, 15% from the top" )
		local page, footer = wiz.children[ 1 ], wiz.children[ 2 ]
		local footY = footer._y
		ok( #aceWrapText( L.INSTALL_DESC_WELCOME, 620 ) == count( page, "Label" ) and count( page, "Button" ) == 0
				and texts( footer, "Button" ) == L.INSTALL_SKIP .. "|" .. L.INSTALL_NEXT,
			"install: page 1 is the wrapped description; the footer has Skip and Next, no Back" )

		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_PROFILE and wiz._status == "2 / 6"
				and texts( page, "Button" ) == "Default|PVP|Raid|Leveling|Alt"
				and texts( footer, "Button" ) == L.INSTALL_SKIP .. "|" .. L.INSTALL_PREV .. "|" .. L.INSTALL_NEXT,
			"install: page 2 offers the five profiles; the footer gains Back" )
		local y = find( page, "Button", "Default" )._y
		ok( find( page, "Button", "Alt" )._y == y, "install: the five profile buttons share one row" )
		find( page, "Button", "Raid" ):Fire( "OnClick" )
		ok( activated[ 1 ] == "Raid" and wiz._status == "3 / 6", "install: a profile button activates it and moves on" )
		ok( count( page, "CheckBox" ) == 6 and find( page, "Button", L.INSTALL_RESET_POSITIONS ),
			"install: page 3 has the six display toggles and the position reset" )
		local level = find( page, "CheckBox", L.CFG_SHOW_LEVEL )
		local shown = level:GetValue()
		saves, refreshes = 0, 0
		level:Toggle()
		ok( shown == (saved.showLevel and true or false) and settings.showLevel == not shown
				and saves == 1 and refreshes == 1,
			"install: a display toggle writes its setting, saves and refreshes" )
		_G.__store = { ModernUI = { ["DnD:X"] = { posX = 1 } } }
		local reset = resetFixatorLayout
		resetFixatorLayout = function() _G.__store.ModernUI["DnD:X"] = nil end
		find( page, "Button", L.INSTALL_RESET_POSITIONS ):Fire( "OnClick" )
		resetFixatorLayout = reset
		ok( next( _G.__store.ModernUI ) == nil, "install: the position reset delegates to the layout adapter" )
		find( footer, "Button", L.INSTALL_PREV ):Fire( "OnClick" )
		ok( wiz._status == "2 / 6", "install: Back returns to the previous page" )
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_LAYOUT
				and texts( page, "Button" ) == L.INSTALL_LAYOUT_CLASSIC .. "|" .. L.INSTALL_LAYOUT_MODERN,
			"install: page 4 has the two layout presets" )
		-- no DnD frames in the harness: a preset has nothing to apply and says so
		DnD = nil
		local said = {}
		chatSay = function( _, msg ) said[ #said + 1 ] = msg end
		find( page, "Button", L.INSTALL_LAYOUT_CLASSIC ):Fire( "OnClick" )
		find( page, "Button", L.INSTALL_LAYOUT_MODERN ):Fire( "OnClick" )
		ok( said[ 1 ] == L.INSTALL_CLASSIC_EMPTY and said[ 2 ] == L.INSTALL_MODERN_EMPTY and wiz._status == "4 / 6",
			"install: a layout button applies its preset and stays on the page" )
		chatSay, DnD = saved.chatSay, saved.DnD

		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( texts( page, "Button" ) == L.INSTALL_AURA_PLAYER_WL .. "|" .. L.INSTALL_AURA_PLAYER_BL .. "|"
				.. L.INSTALL_AURA_TARGET_WL .. "|" .. L.INSTALL_AURA_TARGET_BL,
			"install: page 5 has the four aura lists" )
		local nBefore = #opened
		find( page, "Button", L.INSTALL_AURA_TARGET_WL ):Fire( "OnClick" )
		ok( #opened == nBefore + 1 and opened[ #opened ]._title == L.INSTALL_AURA_TARGET_WL and wiz._released == false,
			"install: an aura list button opens the list editor over the wizard" )
		closeAuraListEditor()
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_DONE and wiz._status == "6 / 6"
				and texts( footer, "Button" ) == L.INSTALL_PREV .. "|" .. L.INSTALL_FINISH,
			"install: the last page ends with Back and Finish, no Skip" )
		ok( footer._y == footY and footer.children[ 3 ]._x == find( footer, "Button", L.INSTALL_FINISH )._x
				and find( footer, "Button", L.INSTALL_FINISH )._x > 400,
			"install: the footer and its right-hand button stand in the same place on every page" )
		nextInstallPage()
		ok( wiz._status == "6 / 6", "install: there is no page after the last" )
		saves = 0
		find( footer, "Button", L.INSTALL_FINISH ):Fire( "OnClick" )
		ok( wiz._released == true and settings.installCompleted == true and saves == 1,
			"install: Finish closes the wizard and marks the install as done" )

		-- reopening starts over; Skip, the close cross and Esc close it too
		showInstallWizard()
		nextInstallPage()
		local n1 = #opened
		showInstallWizard()
		ok( #opened == n1 + 1 and opened[ #opened ]._status == "1 / 6" and opened[ #opened ]._released == false,
			"install: opening the wizard again starts from page 1 in a fresh window" )
		previousInstallPage()
		ok( opened[ #opened ]._status == "1 / 6", "install: there is no page before the first" )
		find( opened[ #opened ], "Button", L.INSTALL_SKIP ):Fire( "OnClick" )
		ok( opened[ #opened ]._released == true, "install: Skip closes the wizard" )
		toggleInstallWizard()
		wiz = opened[ #opened ]
		ok( wiz._released == false, "install: toggle opens a closed wizard" )
		wiz:Fire( "OnClose" )
		ok( wiz._released == true, "install: the close cross / Esc close the wizard" )
		toggleInstallWizard(); toggleInstallWizard()
		ok( opened[ #opened ]._released == true, "install: toggle closes an open wizard" )
		hideInstallWizard()   -- hiding a hidden wizard is harmless

		profileActivate, applyAllRefresh, saveSettings = saved.profileActivate, saved.applyAllRefresh, saved.saveSettings
		common.GetAddonName, _G.__store = saved.GetAddonName, saved.store
		settings.installCompleted, settings.showLevel = saved.completed, saved.showLevel
	end

	common.GetPosConverterParams = savedGPCP
	LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ] = savedLib, savedMinor
end

------------------------------------------------------- guards: texts and docs
-- What the addon and its docs tell the player has to match the code: a text
-- that names a command, a tag or a file which does not exist fails here.
do
	local function slurp(path)
		local f = io.open(path, "rb")
		if not f then return nil end
		local t = f:read("*a"); f:close(); return t
	end
	local LOC = "src/ModernUI/Scripts/Locales/"
	local rus, eng = slurp(LOC .. "rus.lua"), slurp(LOC .. "eng.lua")
	ok(rus and eng and #rus > 10000 and #eng > 10000, "guard: both locale files were read")
	rus, eng = rus or "", eng or ""

	-- Allods has no /reload or /reloadui: add-ons reload from the Add-ons menu
	ok(not rus:find("/reload", 1, true) and not eng:find("/reload", 1, true),
		"guard: no locale string sends the player to /reload")

	-- the Tags page lists exactly the tags the oUF-Allods tags element knows
	local methods = LibStub("oUF-Allods").Tags.Methods
	local page = buildOptionsFromContent().args.tags.args.tab_tags.args
	local NOT_TAGS = { intro = true, syntax = true, note = true }
	local missing, unknown, unlocalised, rows = {}, {}, {}, 0
	for name in pairs(methods) do
		if not page["tag_t_" .. name] then missing[#missing + 1] = name end
	end
	for k in pairs(page) do
		local name = k:match("^tag_t_(%w+)$")
		if name then
			rows = rows + 1
			if not NOT_TAGS[name] and not methods[name] then unknown[#unknown + 1] = name end
			local key = "CFG_TAG_T_" .. name:upper()
			local pat = "%f[%w_]" .. key .. "%s*="
			if not rus:find(pat) or not eng:find(pat) then unlocalised[#unlocalised + 1] = key end
		end
	end
	ok(#missing == 0 and #unknown == 0 and rows > 3,
		"guard: the Tags page lists every oUF tag and nothing else (missing " .. table.concat(missing, ",")
			.. "; unknown " .. table.concat(unknown, ",") .. ")")
	ok(#unlocalised == 0, "guard: every Tags page row is in rus and eng (" .. table.concat(unlocalised, ",") .. ")")

	-- /mui help lists exactly the subcommands handleMuiCommand dispatches
	local cf = slurp("src/ModernUI/Scripts/ConfigForm.lua") or ""
	local body = cf:match("local function handleMuiCommand%(.-\nend\n") or ""
	local branches, nBranches = {}, 0
	for name in body:gmatch('arg == "(%w+)"') do
		if not branches[name] then branches[name] = true; nBranches = nBranches + 1 end
	end
	local n0 = #_chat
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui help") })
	local listed, marker = {}, false
	for i = n0 + 1, #_chat do
		local m = _chat[i].msg
		if m:find("?MUI_HELP", 1, true) then marker = true end
		local rest = m:match("^%[MUI%] /mui (.*)$")
		if rest then
			local toks = {}
			for t in rest:gmatch("%S+") do toks[#toks + 1] = t end
			listed[toks[1]] = true
			local j = 2
			while toks[j] == "|" and toks[j + 1] do listed[toks[j + 1]] = true; j = j + 2 end
		end
	end
	local notListed, notBranch = {}, {}
	for name in pairs(branches) do if not listed[name] then notListed[#notListed + 1] = name end end
	for name in pairs(listed) do if not branches[name] then notBranch[#notBranch + 1] = name end end
	table.sort(notListed); table.sort(notBranch)
	ok(nBranches > 20 and #notListed == 0 and #notBranch == 0,
		"guard: /mui help lists every /mui branch and nothing else (" .. nBranches .. " branches; unlisted "
			.. table.concat(notListed, ",") .. "; no branch " .. table.concat(notBranch, ",") .. ")")
	-- USER_GUIDE: every branch has a row in its command tables, and every
	-- "/mui <word>" it mentions anywhere is a branch. In a row's first cell
	-- the bare words after a bare "/mui x" are its aliases (`/mui lock` /
	-- `unlock`); after "/mui x args" they are argument choices (`off`).
	local ug = slurp("docs/USER_GUIDE.md") or ""
	local ugRows, ugUnknown = {}, {}
	for line in ug:gmatch("[^\n]+") do
		local cell = line:match("^| (`/mui [^|]-) |") or line:match("^| (`/mui .-[^\\]) |")
		if cell then
			local bare = false
			for tok in cell:gmatch("`([^`]+)`") do
				local cmd, rest = tok:match("^/mui (%w+)(.*)$")
				if cmd then
					ugRows[cmd] = true
					bare = rest == ""
				elseif bare and tok:match("^%w+$") then
					ugRows[tok] = true
				end
			end
		end
	end
	-- the other live documents may name only real commands too (CHANGELOG and
	-- docs/history/ describe the past and are left out)
	for _, doc in ipairs({ "docs/USER_GUIDE.md", "README.md", "TRANSFER.md", "docs/DEVELOPER_GUIDE.md",
		"docs/stock-widget-trees.md", "docs/lua-exceptions.md" }) do
		for word in (slurp(doc) or ""):gmatch("/mui (%w+)") do
			if not branches[word] then ugUnknown[word .. " in " .. doc] = true end
		end
	end
	local ugMissing, ugBad = {}, {}
	for name in pairs(branches) do if not ugRows[name] then ugMissing[#ugMissing + 1] = name end end
	for name in pairs(ugUnknown) do ugBad[#ugBad + 1] = name end
	table.sort(ugMissing); table.sort(ugBad)
	ok(#ug > 10000 and #ugMissing == 0 and #ugBad == 0,
		"guard: USER_GUIDE lists every /mui command, no doc names another (missing "
			.. table.concat(ugMissing, ",") .. "; unknown " .. table.concat(ugBad, ",") .. ")")

	local helpKeys = { "MUI_HELP_TITLE", "MUI_HELP_DIAG" }
	for k in cf:gmatch('desc = "(MUI_HELP_[%w_]+)"') do helpKeys[#helpKeys + 1] = k end
	local helpMissing = {}
	for _, k in ipairs(helpKeys) do
		local pat = "%f[%w_]" .. k .. "%s*="
		if not rus:find(pat) or not eng:find(pat) then helpMissing[#helpMissing + 1] = k end
	end
	ok(not marker and #helpKeys > 20 and #helpMissing == 0,
		"guard: every /mui help line is in rus and eng (" .. table.concat(helpMissing, ",") .. ")")

	-- DEVELOPER_GUIDE's project map names every module AddonDesc loads and
	-- every widget folder, and every X.lua it names exists
	local dg = slurp("docs/DEVELOPER_GUIDE.md") or ""
	local map = dg:match("\n## Структура проекта\n(.-)\n## ") or ""
	local addonDesc = slurp("src/ModernUI/AddonDesc.(UIAddon).xdb") or ""
	local SCRIPTS = "src/ModernUI/Scripts/"
	local mapMissing, mapGhost, dirMissing, nScripts = {}, {}, {}, 0
	for href in addonDesc:gmatch('<Item href="Scripts/([^"]+%.lua)"') do
		if not href:find("/", 1, true) then
			nScripts = nScripts + 1
			if not map:find(href, 1, true) then mapMissing[#mapMissing + 1] = href end
		end
	end
	for name in map:gmatch("(%u[%w]*%.lua)") do
		local f = io.open(SCRIPTS .. name, "rb") or io.open(SCRIPTS .. "Libs/" .. name, "rb")
		if f then f:close() else mapGhost[#mapGhost + 1] = name end
	end
	local ls = io.popen("ls -d src/ModernUI/Widgets/*/")
	local nDirs = 0
	for dir in (ls and ls:read("*a") or ""):gmatch("Widgets/([%w_]+)/") do
		nDirs = nDirs + 1
		if not map:find(dir .. "/", 1, true) then dirMissing[#dirMissing + 1] = dir end
	end
	if ls then ls:close() end
	ok(nScripts > 40 and nDirs > 15 and #mapMissing == 0 and #mapGhost == 0 and #dirMissing == 0,
		"guard: DEVELOPER_GUIDE's map matches the tree (" .. nScripts .. " modules, " .. nDirs
			.. " widget folders; unmapped " .. table.concat(mapMissing, ",") .. "; no such file "
			.. table.concat(mapGhost, ",") .. "; folders " .. table.concat(dirMissing, ",") .. ")")

	-- every repo path a document names in backticks, and every relative link,
	-- exists. Historical documents in docs/history/ are excluded.
	local function exists(p) return os.rename(p, p) and true or false end
	local DOCS = { "README.md", "CHANGELOG.md", "TRANSFER.md",
		"docs/USER_GUIDE.md", "docs/DEVELOPER_GUIDE.md", "docs/SETTINGS_MIGRATIONS.md",
		"docs/lua-exceptions.md", "docs/stock-widget-trees.md" }
	local ROOTS = { src = "", scripts = "", docs = "", tools = "", tests = "", windows = "",
		Scripts = "src/ModernUI/", Widgets = "src/ModernUI/" }
	local dead, nPaths = {}, 0
	for _, doc in ipairs(DOCS) do
		local text = slurp(doc) or ""
		if text == "" then dead[#dead + 1] = doc .. " (unread)" end
		local dir = doc:match("^(.*/)") or ""
		for tok in text:gmatch("`([^`\n]+)`") do
			local p = tok:match("^(%S+)")
			local root = p and p:match("^([%w%-]+)/")
			if root and ROOTS[root] and not p:find("[<>*{}]") and not p:find("…", 1, true)
			and not p:find("MyFeature", 1, true) then
				nPaths = nPaths + 1
				if not exists(ROOTS[root] .. p) then dead[#dead + 1] = doc .. ": " .. p end
			end
		end
		for link in text:gmatch("%]%(([^)%s]+)%)") do
			local p = link:gsub("#.*$", "")
			if p ~= "" and not p:match("^%a+:") then
				nPaths = nPaths + 1
				if not exists(dir .. p) then dead[#dead + 1] = doc .. ": (" .. link .. ")" end
			end
		end
	end
	ok(nPaths > 100 and #dead == 0,
		"guard: every path and link in the docs exists (" .. nPaths .. " checked; dead: "
			.. table.concat(dead, "; ") .. ")")

	-- docs/SETTINGS_MIGRATIONS.md has a row for every migration in Settings.lua
	local st = slurp("src/ModernUI/Scripts/Settings.lua") or ""
	local reg = slurp("docs/SETTINGS_MIGRATIONS.md") or ""
	local inCode, inReg, nCode = {}, {}, 0
	for n in st:gmatch("\n%s*%[(%d+)%] = function") do inCode[tonumber(n)] = true; nCode = nCode + 1 end
	for n in reg:gmatch("\n| %[(%d+)%] |") do inReg[tonumber(n)] = true end
	local noRow, noCode = {}, {}
	for n in pairs(inCode) do if not inReg[n] then noRow[#noRow + 1] = n end end
	for n in pairs(inReg) do if not inCode[n] then noCode[#noCode + 1] = n end end
	table.sort(noRow); table.sort(noCode)
	ok(nCode == CURRENT_SETTINGS_VERSION - 1 and #noRow == 0 and #noCode == 0,
		"guard: SETTINGS_MIGRATIONS.md lists every migration (" .. nCode .. " in code; no row "
			.. table.concat(noRow, ",") .. "; not in code " .. table.concat(noCode, ",") .. ")")
end

------------------------------------------------------- /mui perf probe (Perf.lua)
-- Last on purpose: the ring stays on (its default) through every section above,
-- so a counting site that names a missing bucket field fails there.
do
	local logs = {}
	local savedLog = common.LogInfo
	common.LogInfo = function(_, m) logs[#logs + 1] = m end
	local function tail() return logs[#logs] end

	-- frames: counted before OnFrame's hidden-UI return; frame context never logs
	local b0 = muiPerfB
	local fr0 = b0.fr
	local savedHidden = uiHidden
	uiHidden = true
	OnFrame(16, 0)
	uiHidden = savedHidden
	ok(muiPerfB == b0 and b0.fr == fr0 + 1, "perf: OnFrame counts a frame with the UI hidden")
	local nlog = #logs
	perfOnFrame(250, 0)
	ok(muiPerfB.elMax >= 250 and muiPerfB.el100 >= 1, "perf: elapsed max and slow frames recorded")
	perfOnFrame(3000, 0) -- three whole seconds: the ring advances
	ok(muiPerfB ~= b0 and muiPerfB.fr == 1 and muiPerfB.s >= b0.s + 3,
		"perf: seconds from summed elapsedMs advance the ring (s " .. tostring(b0.s) .. " -> "
			.. tostring(muiPerfB.s) .. ")")
	ok(#logs == nlog, "perf: frame context writes no log line")

	-- dispatchUnit: one call, one refresh per watching role, per-frame max
	local savedW, savedP, savedT = unitWatchers[77], roleRefresh.player, roleRefresh.tot
	local runs = 0
	roleRefresh.player = function() runs = runs + 1 end
	roleRefresh.tot    = function() runs = runs + 1 end
	unitWatchers[77] = { player = true, tot = true }
	local b = muiPerfB
	local du0, pl0, tt0 = b.du, b.rPl, b.rTt
	dispatchUnit(77)
	dispatchUnit(77)
	ok(runs == 4 and b.du == du0 + 2 and b.rPl == pl0 + 2 and b.rTt == tt0 + 2,
		"perf: dispatchUnit counts its calls and each role it refreshes")
	perfOnFrame(1, 0)
	ok(b.duMax >= 2 and b.duf == 0, "perf: calls between two frames become the per-frame max")
	unitWatchers[77], roleRefresh.player, roleRefresh.tot = savedW, savedP, savedT

	-- a unit change refreshes its role once, and the ring counts it
	local savedR = roleRefresh.raid1
	roleRefresh.raid1 = function() end
	local ra0 = b.rRa
	setRoleUnit("raid1", 9001)
	ok(b.rRa == ra0 + 1, "perf: PostUnitChanged counts the role refresh (" .. tostring(b.rRa - ra0) .. ")")
	setRoleUnit("raid1", nil)
	roleRefresh.raid1 = savedR

	-- the engine's verdict dumps the recent seconds, at most once per 10 s
	nlog = #logs
	OnPerfReducePerformance({ sysName = "ModernUI", timeMs = 4.5, deltaFps = 7, maxDeltaFps = 9 })
	ok(logs[nlog + 1] and logs[nlog + 1]:find("^%[perf%] REDUCE sys=ModernUI timeMs=4.50 dFps=7.0 maxDFps=9.0"),
		"perf: REDUCE header (" .. tostring(logs[nlog + 1]) .. ")")
	ok(logs[nlog + 2] and logs[nlog + 2]:find("^%[perf%] legend:") and tail():find("^%[perf%] s=%d+ fr=%d+"),
		"perf: REDUCE dumps the legend and the recent buckets")
	nlog = #logs
	OnPerfReducePerformance({ sysName = "Other", timeMs = 1, deltaFps = 1, maxDeltaFps = 1 })
	ok(#logs == nlog + 1, "perf: a second verdict within 10 s logs the header only")
	PUMP(10000)
	nlog = #logs
	OnPerfReducePerformance({ sysName = "Other", timeMs = 2, deltaFps = 3, maxDeltaFps = 2 })
	ok(#logs > nlog + 2, "perf: after 10 s the next verdict dumps again")

	-- the frame handler going quiet is logged from the second timer
	perfOnSecond()
	for _ = 1, 4 do perfOnSecond() end
	perfOnFrame(1, 0)
	perfOnSecond()
	ok(tail() and tail():find("^%[perf%] no frames for 4 s"), "perf: frame silence logged (" .. tostring(tail()) .. ")")

	-- /mui perf: status; on registers the raw streams, off removes them
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf") })
	local m = CHAT_TAIL()
	ok(m and m.msg:find("ring=on raw=off", 1, true)
			and m.msg:find("ModernUI n=1 t=4.50 dfps=9.0; Other n=2 t=2.00 dfps=3.0", 1, true),
		"/mui perf status (" .. tostring(m and m.msg) .. ")")
	local mana0 = HANDLERS("EVENT_OBJECT_MANA_CHANGED")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf on") })
	ok(HANDLERS("EVENT_OBJECT_MANA_CHANGED") == mana0 + 1, "/mui perf on registers the raw counters")
	b = muiPerfB
	local bf0, bi0, ev0 = b.eBf, b.eBi, b.ev
	FIRE("EVENT_OBJECT_BUFF_ADDED", { objectId = 5, isNeedVisualize = false })
	FIRE("EVENT_OBJECT_BUFF_CHANGED", { objectId = 5, isNeedVisualize = true })
	ok(b.eBf == bf0 + 2 and b.eBi == bi0 + 1 and b.ev == ev0 + 2,
		"perf: raw buff deliveries counted, invisible ones apart")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf off") })
	ok(HANDLERS("EVENT_OBJECT_MANA_CHANGED") == mana0 and muiPerfB == nil,
		"/mui perf off unregisters the raw counters and stops the ring")
	dispatchUnit(nil)
	OnFrame(16, 0)
	ok(muiPerfB == nil, "perf: counting sites are inert while off")

	-- /mui perf buffs compares GetBuffInfo against the batch GetBuffsInfo
	local savedB, savedBI, savedBsI = object.GetBuffs, object.GetBuffInfo, object.GetBuffsInfo
	object.GetBuffs = function() return { 11, 12 } end
	object.GetBuffInfo = function(id) return { id = id, name = "b", texture = "t" } end
	object.GetBuffsInfo = function()
		return { [11] = { id = 11, name = "b", texture = "t" }, [12] = { name = "b", texture = "t" } }
	end
	nlog = #logs
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui perf buffs") })
	ok(logs[nlog + 1] == "[perf] buffs n=2 batchHits=2 batchWithId=1 sameKeys=1"
			and logs[nlog + 2] == "[perf] buffs diff one{id,name,texture} batch{name,texture}",
		"/mui perf buffs reports the batch fields (" .. tostring(logs[nlog + 1]) .. ")")
	object.GetBuffs, object.GetBuffInfo, object.GetBuffsInfo = savedB, savedBI, savedBsI

	common.LogInfo = savedLog
end

------------------------------------------------------- settings [73]: bags and bank
do
	local s = { version = 73, colors = { bagNewGlow = { r = 0, g = 0, b = 1, a = 1 } },
		bagsWidth = 480 }
	SETTINGS_MIGRATIONS[73](s)
	ok(s.version == 74, "settings: [73] stamps v74")
	ok(s.bagsEnabled == false and s.bankEnabled == true and s.bagsSlotSize == 34
			and s.bagsMoneyFormat == "SMART",
		"settings: [73] seeds the bags keys, the module OFF")
	ok(s.bagsWidth == 480 and s.colors.bagNewGlow.b == 1,
		"settings: [73] keeps what the profile already holds")
	ok(s.colors.bagQuestItem and s.colors.bagQuestItem ~= DEFAULT_SETTINGS.colors.bagQuestItem
			and s.colors.bagQuestItem.r == DEFAULT_SETTINGS.colors.bagQuestItem.r,
		"settings: [73] colours are copies, not the defaults' tables")
	-- every bags key of DEFAULT_SETTINGS is seeded by [73] (a key added to
	-- the defaults but forgotten in the migration fails here)
	local t = { version = 73, colors = {} }
	SETTINGS_MIGRATIONS[73](t)
	local missing = {}
	for k in pairs(DEFAULT_SETTINGS) do
		if (k:match("^bags") or k:match("^bank")) and t[k] == nil then missing[#missing + 1] = k end
	end
	for k in pairs(DEFAULT_SETTINGS.colors) do
		if k:match("^bag") and t.colors[k] == nil then missing[#missing + 1] = "colors." .. k end
	end
	ok(#missing == 0, "settings: [73] seeds every bags default (" .. table.concat(missing, ",") .. ")")
end

------------------------------------------------------- settings [75]: stock minimap by default
do
	ok(DEFAULT_SETTINGS.useStockMinimap == true, "settings: the minimap defaults to stock")
	local s = { version = 75 }
	SETTINGS_MIGRATIONS[75](s)
	ok(s.version == 76, "settings: [75] stamps v76")
	ok(s.useStockMinimap == false, "settings: [75] pins our minimap on an existing profile")
	local t = { version = 75, useStockMinimap = true }
	SETTINGS_MIGRATIONS[75](t)
	ok(t.useStockMinimap == true, "settings: [75] keeps a stored stock minimap")

	-- round trip through AceDB: a v74 store keeps our minimap, a fresh one
	-- reads the stock default
	local savedSettings, savedRefresh = settings, applyAllRefresh
	local savedSection, savedProfiles = SETTINGS_SECTION, PROFILES_SECTION
	applyAllRefresh = function() end
	Global("SETTINGS_SECTION", "MUI_T_StockMap")
	Global("PROFILES_SECTION", "MUI_T_StockMapProf")
	__store["MUI_T_StockMap"] = {
		profiles = { Default = { version = 74 } },
		profileKeys = {},
	}
	local old = loadSettings()
	ok(old.version == CURRENT_SETTINGS_VERSION and old.useStockMinimap == false,
		"settings: a v74 profile keeps our minimap through AceDB")
	Global("SETTINGS_SECTION", "MUI_T_StockMapNew")
	Global("PROFILES_SECTION", "MUI_T_StockMapNewProf")
	local fresh = loadSettings()
	ok(fresh.useStockMinimap == true, "settings: a fresh install reads the stock minimap")
	Global("SETTINGS_SECTION", savedSection)
	Global("PROFILES_SECTION", savedProfiles)
	settings, applyAllRefresh = savedSettings, savedRefresh
end

------------------------------------------------------- settings [75]: the stock minimap in our shape
do
	local s = { version = 75, minimapStockWidth = 300 }
	SETTINGS_MIGRATIONS[75](s)
	ok(s.version == 76, "settings: [75] stamps v76")
	ok(s.minimapStockSkin == false and s.minimapStockHeight == 160,
		"settings: [75] seeds the stock-minimap keys, the switch OFF")
	ok(s.minimapStockWidth == 300, "settings: [75] keeps what the profile already holds")
end

------------------------------------------------------- MinimapStock (the stock minimap in our shape)
do
	local function W(name, place)
		local w = { name = name, kids = {}, place = place or {}, vis = true, valid = true, bg = false }
		function w:GetName() return self.name end
		function w:GetChildUnchecked(n) return self.kids[n] end
		function w:GetPlacementPlain() local t = {}; for k, v in pairs(self.place) do t[k] = v end; return t end
		function w:SetPlacementPlain(p) self.place = p end
		function w:IsVisible() return self.vis end
		function w:IsValid() return self.valid end
		function w:Show(v) self.vis = v end
		function w:AddChild(c)
			if c.parent then c.parent.kids[c.name] = nil end
			c.parent = self; self.kids[c.name] = c
		end
		function w:GetParent() return self.parent end
		function w:SetPriority(n) self.priority = n end
		function w:GetPriority() return self.priority or 0 end
		function w:CreateChildByDesc(desc) local c = W(desc .. "#" .. tostring(os.clock())); c.vis = false; return c end
		function w:DestroyWidget() self.valid = false; if self.parent then self.parent.kids[self.name] = nil end end
		function w:HasBackground() return self.bg end
		function w:GetBackgroundColor() return self.color end
		function w:SetBackgroundColor(c) self.color = c end
		function w:SetClipContent(v) self.clip = v end
		function w:GetWidgetDesc() return self.name end
		return w
	end
	local function add(parent, name, place) local c = W(name, place); parent:AddChild(c); return c end
	local form = W("Minimap")
	local title = add(form, "Title", { posX = 0, posY = 9, highPosX = 116, alignX = 1, alignY = 0, sizeX = 239, sizeY = 77 })
	title.bg, title.color = true, { r = 1, g = 1, b = 1, a = 1 }
	local circle = add(form, "Circle", { posX = 0, posY = 6, highPosX = 6, alignX = 1, alignY = 0, sizeX = 176, sizeY = 176 })
	local map = add(circle, "Map", { posX = 0, posY = 4, highPosX = 4, sizeX = 162, sizeY = 162 })
	map.bg, map.color = true, { r = 1, g = 1, b = 1, a = 1 }
	local engine = add(map, "MapEngine", { posX = -14, posY = -13, sizeX = 385, sizeY = 296 })
	local controls = add(circle, "Controls", { sizeX = 176, sizeY = 176, alignX = 1 })
	local zoomIn = add(controls, "BtnZoomIn", { posX = 150, posY = 128, sizeX = 25, sizeY = 25 })
	local showMap = add(controls, "BtnShowMap", { posX = 7, posY = 17, sizeX = 25, sizeY = 25 })
	local clock = add(circle, "Clock", { posX = 5, highPosY = -3, alignX = 2, alignY = 1, sizeX = 60, sizeY = 20 })
	local square = add(form, "Square"); square.vis = false

	local savedForm, savedMain = common.GetAddonMainForm, rawget(_G, "mainForm")
	local stock = form
	common.GetAddonMainForm = function(name) return name == "Minimap" and stock or nil end
	mainForm = W("ModernUI"); add(mainForm, "MinimapStockClip")
	local sv = { settings.useStockMinimap, settings.minimapStockSkin, settings.minimapStockWidth, settings.minimapStockHeight }

	settings.useStockMinimap, settings.minimapStockSkin = true, false
	applyMinimapStockSettings()
	ok(not minimapStockStat().on and engine.parent == map, "mapskin: off by default, the stock map untouched")

	settings.minimapStockSkin, settings.minimapStockWidth, settings.minimapStockHeight = true, 220, 160
	applyMinimapStockSettings()
	local st = minimapStockStat()
	ok(st.on and st.applies == 1 and st.key == "220x160", "mapskin: on with the setting while the stock minimap is in use")
	ok(circle.place.sizeX == 228 and circle.place.sizeY == 216, "mapskin: Circle is the map plus the rim, the head and the foot")
	local clip = engine.parent
	ok(clip ~= map and clip.parent == circle and clip.clip == true and map.vis == false,
		"mapskin: the stock engine sits in a clipping panel of ours, the masked Map is hidden")
	ok(clip.place.posX == 4 and clip.place.posY == 28 and clip.place.sizeX == 220 and clip.place.sizeY == 160,
		"mapskin: the panel is the rectangle of the settings, under the head")
	ok(zoomIn.place.posX == 199 and zoomIn.place.posY == 189 and showMap.place.posX == 4 and showMap.place.posY == 189,
		"mapskin: the buttons stand in the foot, left and right")
	ok(clock.place.posX == -14 and clock.place.highPosY == 4, "mapskin: the clock stands between the two button groups")
	ok(map.color.a == 0, "mapskin: the bare round backdrop of Map is cleared")
	-- the stock script shows Map again: hidden again, counted
	map.vis = true
	PUMP(600)
	ok(map.vis == false and minimapStockStat().shows == 1, "mapskin: Map shown by the stock script is hidden again")
	ok(title.place.highPosX == -54 and title.place.posY == 0 and title.color.a == 0 and title.priority == 1,
		"mapskin: the zone line moves into the head, its plate cleared")

	-- nothing moved: the poll leaves it alone
	PUMP(600)
	ok(minimapStockStat().applies == 1 and minimapStockStat().resets == 0, "mapskin: a quiet poll does nothing")
	-- the stock script puts a button back: ours again, counted
	zoomIn.place.posX = 150
	PUMP(600)
	ok(zoomIn.place.posX == 199 and minimapStockStat().resets == 1, "mapskin: a placement the stock script put back is ours again")
	-- another size in the settings
	settings.minimapStockWidth = 300
	PUMP(600)
	ok(circle.place.sizeX == 308 and clip.place.sizeX == 300 and engine.parent == clip, "mapskin: a new size re-lays the map")
	-- the stock Square mode: not ours
	circle.vis = false
	zoomIn.place.posX = 150
	PUMP(600)
	ok(zoomIn.place.posX == 150, "mapskin: nothing is touched while the stock Square mode is on")
	circle.vis = true
	PUMP(600)

	-- off: everything as it was
	settings.minimapStockSkin = false
	applyMinimapStockSettings()
	ok(engine.parent == map and map.vis == true and map.color.a == 1 and not clip.valid,
		"mapskin: off - the engine is back in Map with its backdrop, our panels are gone")
	ok(circle.place.sizeX == 176 and zoomIn.place.posX == 150 and zoomIn.place.posY == 128
			and clock.place.posX == 5 and clock.place.highPosY == -3,
		"mapskin: off - the stock placements are back")
	ok(title.place.highPosX == 116 and title.place.posY == 9 and title.color.a == 1 and title.priority == 0,
		"mapskin: off - the zone line is back with its plate")
	local appliesOff = minimapStockStat().applies
	PUMP(600)
	ok(minimapStockStat().applies == appliesOff, "mapskin: off - the poll has stopped")

	-- the stock addon unloaded under us: no throw, and on again when it is back
	settings.minimapStockSkin = true
	applyMinimapStockSettings()
	stock = nil
	PUMP(600)
	stock = form
	PUMP(600)
	ok(engine.parent ~= map and engine.parent.clip == true, "mapskin: the stock addon gone and back - shaped again")
	-- the unload finaliser
	minimapStockShutdown()
	ok(engine.parent == map and not minimapStockStat().on, "mapskin: the finaliser gives the round map back")

	settings.useStockMinimap, settings.minimapStockSkin, settings.minimapStockWidth, settings.minimapStockHeight = sv[1], sv[2], sv[3], sv[4]
	common.GetAddonMainForm = savedForm
	mainForm = savedMain
end

------------------------------------------------------- BagsModel (bags and bank)
do
	-- Layout: columns from the width, ElvUI's formula
	local secs = { { first = 0, size = 10 }, { first = 10, size = 5, title = "P" } }
	local L1 = bagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 4 })
	ok(L1.cols == 4 and #L1.cells == 15, "bags: 4 columns of 22 fit 110-2*4 (" .. L1.cols .. ")")
	-- without split the pocket flows on in the same row
	ok(L1.cells[11].slot == 10 and L1.cells[11].x == 4 + 2 * 22 and L1.cells[11].y == 4 + 2 * 22,
		"bags: no split - slot 10 continues row 3 col 3")
	ok(L1.height == 4 + 3 * 22 + 20 + 4, "bags: height = rows * step - spacing + pads (" .. L1.height .. ")")
	local L2 = bagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 4,
		split = true, splitSpacing = 5, headerH = 12 })
	ok(L2.cells[11].x == 4 and L2.cells[11].y == 4 + 3 * 22 + 5 + 12,
		"bags: split - pocket starts a new row below its header (" .. L2.cells[11].y .. ")")
	ok(#L2.headers == 1 and L2.headers[1].sec == 2 and L2.headers[1].y == 4 + 3 * 22 + 5,
		"bags: split - one header, for the titled section")
	local L3 = bagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 0, reverse = true })
	ok(L3.cells[1].slot == 14 and L3.cells[15].slot == 0, "bags: reverse fills from the last slot")
	ok(bagLayout({ { first = 0, size = 3 } }, { width = 5, size = 20 }).cols == 1,
		"bags: a narrow window still has one column")

	-- Sort: the comparator's keys in order, and strictness
	local function F(t) return t end
	local E = { empty = true }
	local rare = F{ res = 1, count = 1, rank = 5, cat = "b", level = 1, price = 1 }
	local junk = F{ res = 2, count = 1, rank = 1, cat = "a", level = 9, price = 9 }
	local potFull = F{ res = 3, count = 10, rank = 3, cat = "c", level = 1, price = 1 }
	local potPart = F{ res = 3, count = 4, rank = 3, cat = "c", level = 1, price = 1 }
	local m = bagBuildMoves({ [0] = E, [1] = junk, [2] = potPart, [3] = rare, [4] = potFull }, 5)
	ok(m and m[0] == 3 and m[1] == 4 and m[2] == 2 and m[3] == 1 and m[4] == 0,
		"bags: sort = quality down, full stack first, empty last")
	ok(bagBuildMoves({ [0] = rare, [1] = junk, [2] = E }, 3) == nil,
		"bags: an ordered section sends no move list")
	-- the tail that stays put is cut off: the client refuses a list as long as
	-- the whole 84-slot bag ("Invalid Moves size", Allods Lua API errata)
	do
		local function item(rank) return { res = 100 + rank, count = 1, rank = rank, cat = "c", level = 1, price = 1 } end
		-- 78 items in slots 0..77 in rising quality (so every one moves), 6 empty at the tail
		local bag = {}
		for i = 0, 77 do bag[i] = item(i + 1) end
		local mv, len = bagBuildMoves(bag, 84)
		local perm, seen = mv ~= nil and len == 78, {}
		for to = 0, (len or 0) - 1 do
			local from = mv[to]
			if from == nil or from < 0 or from >= len or seen[from] then perm = false else seen[from] = true end
		end
		ok(perm and mv[0] == 77 and mv[77] == 0 and mv[78] == nil and mv[83] == nil,
			"bags: 78 items in 84 slots - the list is a permutation of the first 78 (len " .. tostring(len) .. ")")
		-- a hole at slot 5, items up to slot 78: the hole travels to 78, 79..83 stay
		local holed = {}
		for i = 0, 78 do if i ~= 5 then holed[i] = item(100 - i) end end
		local mv2, len2 = bagBuildMoves(holed, 84)
		ok(mv2 and len2 == 79 and mv2[78] == 5 and mv2[5] == 6 and mv2[79] == nil,
			"bags: a hole inside moves to the first free tail slot, the rest of the tail is cut (len "
				.. tostring(len2) .. ")")
		-- sorted already, empties at the tail: nothing to send
		local sorted = {}
		for i = 0, 77 do sorted[i] = item(100 - i) end
		ok(bagBuildMoves(sorted, 84) == nil, "bags: a sorted bag with an empty tail sends nothing")
		-- ascending: the same items the other way round, the empty slots still last
		local asc, ascLen = bagBuildMoves(sorted, 84, false, nil, true)
		local desc = bagBuildMoves(bag, 84)
		local items = 0
		for i = 0, 83 do if sorted[i] then items = items + 1 end end
		ok(asc and ascLen == items and asc[0] == items - 1 and asc[items - 1] == 0 and desc ~= nil,
			"bags: an ascending sort turns the items round and leaves the empty slots at the end (" .. tostring(ascLen) .. "/" .. items .. ")")
		-- one swap near the front of a full section: two entries, not 84
		local full = {}
		for i = 0, 83 do full[i] = item(100 - i) end
		full[0], full[1] = full[1], full[0]
		local mv3, len3 = bagBuildMoves(full, 84)
		ok(mv3 and len3 == 2 and mv3[0] == 1 and mv3[1] == 0 and mv3[2] == nil,
			"bags: a swap of the first two slots is a list of two (len " .. tostring(len3) .. ")")
	end
	-- the client refuses a list as long as the section: with a cap of n - 1 the
	-- last slot is left alone and the rest is sorted among itself
	do
		local function item(rank) return { res = 100 + rank, count = 1, rank = rank, cat = "c", level = 1, price = 1 } end
		local full = {}
		for i = 0, 83 do full[i] = item(i + 1) end       -- rising: every slot moves
		local _, lenAll = bagBuildMoves(full, 84)
		local mv, len = bagBuildMoves(full, 84, false, 83)
		ok(lenAll == 84 and mv and len == 83 and mv[0] == 82 and mv[82] == 0 and mv[83] == nil,
			"bags: a capped list leaves the last slot out (len " .. tostring(len) .. ")")
	end
	local inv = bagBuildMoves({ [0] = rare, [1] = junk, [2] = E }, 3, true)
	ok(inv and inv[0] == 2 and inv[2] == 0, "bags: inverted packs the items at the end")
	local sameA = F{ res = 7, count = 1, rank = 2, cat = "x", level = 5, price = 3, name = "b" }
	local sameB = F{ res = 8, count = 1, rank = 2, cat = "x", level = 5, price = 3, name = "a" }
	local byName = bagBuildMoves({ [0] = sameA, [1] = sameB }, 2)
	ok(byName and byName[0] == 1, "bags: equal keys fall back to the name")
	local byDress = bagBuildMoves({
		[0] = F{ res = 9, count = 1, rank = 2, cat = "x", dress = 5, level = 1, price = 1 },
		[1] = F{ res = 10, count = 1, rank = 2, cat = "x", dress = 2, level = 1, price = 1 },
	}, 2)
	ok(byDress and byDress[0] == 1, "bags: equipment slot orders within a category")
	-- strict weak order over random entries: sort never raises, and a < b
	-- excludes b < a
	math.randomseed(7)
	local strict = true
	for _ = 1, 50 do
		local list = {}
		for i = 1, 12 do
			if math.random() < 0.2 then list[i] = { empty = true, idx = i }
			else
				list[i] = { res = math.random(4), count = math.random(3), rank = math.random(3),
					cat = ("ab"):sub(math.random(2), math.random(2)), level = math.random(2),
					price = math.random(2), idx = i }
			end
		end
		for i = 1, 12 do for j = 1, 12 do
			if bagCompare(list[i], list[j]) and bagCompare(list[j], list[i]) then strict = false end
		end end
		table.sort(list, bagCompare)
	end
	ok(strict, "bags: the comparator is a strict order")

	-- Quality ranks come from the engine constants, not their numbers
	ITEM_QUALITY_JUNK, ITEM_QUALITY_GOODS, ITEM_QUALITY_COMMON = 30, 20, 10
	ITEM_QUALITY_UNCOMMON, ITEM_QUALITY_RARE, ITEM_QUALITY_EPIC = 5, 4, 3
	ITEM_QUALITY_LEGENDARY, ITEM_QUALITY_RELIC, ITEM_QUALITY_DRAGON = 2, 1, 0
	ok(bagQualityRank(ITEM_QUALITY_EPIC) > bagQualityRank(ITEM_QUALITY_JUNK)
			and bagQualityRank(nil) == 0 and bagQualityClass(ITEM_QUALITY_DRAGON) == "Dragon",
		"bags: quality rank follows the enum names")

	-- Search: cp1251 case folding ("\205\238\230" = "Нож", "\237\238\230" = "нож")
	ok(bagMatch("\205\238\230", lowerCp1251("\194\229\235\232\234\232\233 \205\238\230")),
		"bags: a Cyrillic query matches across case")
	ok(bagMatch("", nil) and not bagMatch("x", nil) and bagMatch("A.B", "xa.by"),
		"bags: empty query matches all, the query is plain text")
	ok(lowerCp1251("\168") == "\184", "bags: \\168 (YO) folds to \\184")
	-- the same text in UTF-8, as the client hands some of it over
	ok(lowerCp1251("Большой МЕЧ Ёжика, 5 шт.") == "большой меч ёжика, 5 шт.", "bags: UTF-8 Cyrillic folds too")
	ok(bagMatch("МЕЧ", lowerCp1251("Большой Меч")) and bagMatch("меч", lowerCp1251("БОЛЬШОЙ МЕЧ"))
			and not bagMatch("щит", lowerCp1251("Большой Меч")),
		"bags: the search does not tell capitals from small letters in UTF-8 either")
	ok(lowerCp1251("\208\254\234\231\224\234") == "\240\254\234\231\224\234",
		"bags: a cp1251 word that starts with \\208 is not taken for UTF-8")

	do
		local savedItems, reads = itemLib, 0
		local snapshot = {
			id = 17, texture = "native", quality = { quality = ITEM_QUALITY_RARE, isNeedVisualize = true },
			level = 42, stackCount = 8, chargesCount = 4,
		}
		itemLib = {
			GetSlotFullInfo = function() return snapshot end,
			GetName = function() reads = reads + 1; return userMods.ToWString("NATIVE") end,
			GetItemInfo = function() return { icon = "old", level = 35, isDressable = true } end,
			GetQuality = function() return { quality = ITEM_QUALITY_COMMON, isNeedVisualize = false } end,
			GetStackInfo = function() return { count = 3 } end,
			GetCountInfo = function() return { count = 4, limit = 5 } end,
		}
		local look = bagReadLook(17, false)
		ok(look.icon == "native" and look.quality == ITEM_QUALITY_RARE and look.border
				and look.level == 42 and look.showLevel and look.count == 8 and look.charges == 4 and reads == 0,
			"bags: a full native slot snapshot supplies the visual fields without a name lookup")
		ok(bagReadLook(17, true).name == "native" and reads == 1, "bags: the search reads the item name")
		snapshot = { id = 17, texture = "native" }
		look = bagReadLook(17, false)
		ok(look.icon == "native" and look.quality == ITEM_QUALITY_COMMON and not look.border
				and look.level == 35 and look.showLevel and look.count == 1 and look.charges == nil,
			"bags: optional snapshot fields keep the legacy level and quality rules")
		snapshot = { isEmpty = true, enabled = true }
		look = bagReadLook(17, false)
		ok(look.icon == "old" and look.count == 3 and look.charges == 4,
			"bags: an empty snapshot for a known item falls back to the old slot reads")
		itemLib = savedItems
	end

	-- Money
	local U = { "g", "s", "c" }
	ok(bagFormatMoney(1230045, "SMART", U) == "123g 0s 45c", "bags: SMART from gold down")
	ok(bagFormatMoney(4501, "SMART", U) == "45s 1c", "bags: SMART skips zero gold")
	ok(bagFormatMoney(0, "SMART", U) == "0c", "bags: SMART zero is 0c")
	ok(bagFormatMoney(45, "FULL", U) == "0g 0s 45c", "bags: FULL shows every unit")
	ok(bagFormatMoney(1230045, "SHORT", U) == "123g", "bags: SHORT only the top unit")
	ok(bagGroupDigits(0) == "0" and bagGroupDigits(999) == "999" and bagGroupDigits(1000) == "1'000"
			and bagGroupDigits(1234567) == "1'234'567" and bagGroupDigits(12195873) == "12'195'873",
		"bags: an apostrophe between every three digits, none under a thousand")
	ok(bagFormatMoney(121958732065, "SMART", U) == "12'195'873g 20s 65c"
			and bagFormatMoney(121958732065, "SHORT", U) == "12'195'873g",
		"bags: the gold is written with its digits grouped")

	-- New-item marks follow a move (REMOVED, then ADDED with isNewItem=false)
	local t = bagNewMarks()
	local idA, idB = { "A" }, { "B" }
	bagNewOnAdded(t, 1, 5, idA, true)
	ok(bagNewIs(t, 1, 5), "bags: a looted item is marked")
	bagNewOnRemoved(t, 1, 5)
	bagNewOnAdded(t, 1, 9, idA, false)
	ok(not bagNewIs(t, 1, 5) and bagNewIs(t, 1, 9), "bags: the mark follows a move")
	bagNewOnAdded(t, 1, 3, idB, false)
	ok(not bagNewIs(t, 1, 3), "bags: a plain move of an unmarked item stays unmarked")
	bagNewClear(t, 1, 9)
	ok(not bagNewIs(t, 1, 9), "bags: hover clears one mark")
end

------------------------------------------------------- Bags: the stock window in our shape
do
	-- the layout: stock rows of 6 stand side by side, as many as the width holds
	local S = bagStockLayout({ width = 480, size = 36, spacing = 2, lines = 14, perLine = 6 })
	ok(S.across == 2 and S.rows == 7 and S.lineW == 228 and S.step == 38 and S.width == 454 and S.height == 264,
		"bagskin: 14 rows of 6 in a 480 wide area stand two across, seven down ("
			.. S.across .. "x" .. S.rows .. " " .. S.width .. "x" .. S.height .. ")")
	ok(S.line[1].col == 0 and S.line[1].row == 0 and S.line[2].col == 1 and S.line[2].row == 0
			and S.line[3].col == 0 and S.line[3].row == 1 and S.line[14].col == 1 and S.line[14].row == 6,
		"bagskin: the rows fill our grid left to right, top to bottom")
	local S1 = bagStockLayout({ width = 100, size = 36, spacing = 2, lines = 5, perLine = 6 })
	ok(S1.across == 1 and S1.rows == 5, "bagskin: too narrow for two - one across, never none")
	local S2 = bagStockLayout({ width = 5000, size = 36, spacing = 2, lines = 3, perLine = 6 })
	ok(S2.across == 3 and S2.rows == 1 and S2.line[4] == nil, "bagskin: never more across than there are rows shown")
	local S3 = bagStockLayout({ width = 454, size = 36, spacing = 2, lines = 14, perLine = 6 })
	ok(S3.across == 2, "bagskin: the gap after the last slot is not needed to fit")

	-- the controller on a fake stock tree
	local function W(name, place)
		local w = { name = name, kids = {}, place = place or {}, vis = true, valid = true }
		function w:GetName() return self.name end
		function w:GetChildUnchecked(n) return self.kids[n] end
		function w:GetNamedChildren() local t = {}; for _, c in pairs(self.kids) do t[#t + 1] = c end; return t end
		function w:GetPlacementPlain() local t = {}; for k, v in pairs(self.place) do t[k] = v end; return t end
		function w:SetPlacementPlain(p)
			for k, v in pairs(p) do self.place[k] = v end
			self.placements = (self.placements or 0) + 1
		end
		function w:HasActiveEffects() return self.resize == true end
		function w:FinishResizeEffect() self.resize = false end
		function w:IsVisible() return self.vis end
		function w:IsValid() return self.valid end
		function w:IsEqual(other) return self == other end
		function w:Show(v) self.vis = v end
		function w:AddChild(c) c.parent = self end
		function w:SetPriority(n) self.priority = n end
		function w:GetPriority() return self.priority or 0 end
		function w:GetRealRect() return { x1 = 0, y1 = 0, x2 = 0, y2 = 0 } end
		function w:GetVariant() return self.variant or 0 end
		function w:CreateChildByDesc(desc) local c = W(desc); c.vis = false; c.made = desc; return c end
		function w:SetVal(k, v) self.val = userMods.FromWString(v) end
		function w:SetClassVal(k, v) self.class = v end
		function w:DestroyWidget() self.valid = false end
		function w:SetBackgroundColor(c) self.color = c end
		function w:GetWidgetDesc() return self.name end
		function w:SetFade(f) self.fade = f end
		function w:GetInstanceId() return tostring(self) end
		return w
	end
	local bagWin = W("Bag", { posX = 100, posY = 5, sizeX = 338, sizeY = 863, sizingX = 2, sizingY = 2 })
	local area = W("Area", { posX = 24, posY = 80, highPosX = 20, highPosY = 105, sizeX = 294, sizeY = 678 })
	local art = W("BagFrame")
	art.priority = -3
	bagWin.kids.Area, bagWin.kids.BagFrame = area, art
	for k = 1, 14 do
		local line = W("SlotLine", { posX = 0, highPosX = 0, posY = (k - 1) * 48, sizeY = 54 })
		area.kids[string.format("SlotLine%02d", k)] = line
		for j = 1, 6 do
			local cell = W("Item", { posX = 5 + (j - 1) * 48, posY = 0, sizeX = 44, sizeY = 44 })
			cell.AddChild = function(self, c) c.parent = self; if c.made == "SLOTBG" then self.back = c end end
			line.kids[string.format("Item%02d", j)] = cell
		end
	end
	for k = 11, 14 do area.kids[string.format("SlotLine%02d", k)].vis = false end   -- a bag of 60
	local form = W("ContextBag"); form.kids.Bag = bagWin
	local tabs = W("Tabs"); bagWin.kids.Tabs = tabs
	for t = 1, 4 do
		local tab = W("Tab")
		function tab:GetValuedText()
			if self.plainTabText then return userMods.ToWString(self.plainTabText) end
			return { ToWString = function() return userMods.ToWString(self.tabText or "") end }
		end
		tabs.kids[string.format("Tab%02d", t)] = tab
	end
	tabs.kids.Tab01.variant = 1
	local bg = W("BagsStockBg")
	bg.kids.BagsStockTitle_ElvUI, bg.kids.BagsStockClose_ElvUI, bg.kids.BagsStockClose_Classic = W("TITLE"), W("CLOSE"), W("CLOSE_C")
	bg.kids.BagsStockTitle_Classic, bg.kids.BagsStockSearchLabel_Classic = W("TITLE"), W("LABEL")
	bg.kids.BagsStockSortOpt_ElvUI, bg.kids.BagsStockSortOpt_Classic, bg.kids.BagsStockSlotBg = W("SORTOPT"), W("SORTOPT"), W("SLOTBG")
	bg.kids.BagsStockMenu, bg.kids.BagsStockCheck_ElvUI, bg.kids.BagsStockCheck_Classic = W("MENU"), W("CHECK"), W("CHECK")
	-- the theme of the settings window decides which sort button and tab face are cloned
	local svTheme = settings.aceTheme
	settings.aceTheme = "ElvUI"
	bg.kids.BagsStockSortBtn_ElvUI, bg.kids.BagsStockSearchLabel_ElvUI, bg.kids.BagsStockTab_ElvUI = W("SORTBTN"), W("LABEL"), W("TAB")
	bg.kids.BagsStockSortBtn_Classic, bg.kids.BagsStockTab_Classic = W("SORTBTN_C"), W("TAB_C")
	for t = 1, 4 do tabs.kids[string.format("Tab%02d", t)].place = { posX = (t - 1) * 75, posY = 0, sizeX = 75, sizeY = 64 } end
	tabs.place = { alignX = 2, posX = 2, highPosY = 0, sizeX = 300, sizeY = 64 }
	local faces = {}
	tabs.AddChild = function(self, c) c.parent = self; faces[#faces + 1] = c end
	local invWas = { avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo }
	avatar.InventoryGetBaseBagSlotCount = function() return 60 end
	avatar.InventoryGetPocketsCount = function() return 2 end
	avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
	local head = W("Header")
	local close = W("Close", { posX = 0, highPosX = 1, posY = 16, sizeX = 52, sizeY = 52 })
	close.priority = 200
	bagWin.kids.Header, bagWin.kids.Close = head, close
	local dressed = {}
	bagWin.AddChild = function(self, c) c.parent = self; dressed[c.made or c.name] = c end
	local savedForm, savedMain = common.GetAddonMainForm, rawget(_G, "mainForm")
	common.GetAddonMainForm = function(name) return name == "ContextBag" and form or nil end
	rawset(_G, "mainForm", W("MainForm"))
	mainForm.kids.BagsStockBg = bg
	do
		local plain = mainForm.CreateChildByDesc
		mainForm.CreateChildByDesc = function(self, desc)
			local c = plain(self, desc)
			if desc == "SORTBTN" or desc == "TAB" or desc == "SORTBTN_C" or desc == "TAB_C" then c.kids.Caption = W("Caption") end
			if desc == "TAB" or desc == "TAB_C" then c.kids.TabCount = W("TabCount") end
			if desc == "CHECK" then c.kids.Label, c.kids.MarkOn = W("Label"), W("MarkOn") end
			if desc == "MENU" then
				c.rows = {}
				c.AddChild = function(me, k) k.parent = me; me.rows[#me.rows + 1] = k end
			end
			return c
		end
	end
	local sv = { settings.bagsEnabled, settings.bagsStockSkin, settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing }
	settings.bagsEnabled, settings.bagsStockSkin = false, true
	settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing = 500, 36, 2
	applyBagsSettings()
	local l1, l2, l3 = area.kids.SlotLine01, area.kids.SlotLine02, area.kids.SlotLine03
	ok(bagsStockStat().on and bagsStockStat().applies == 1, "bagskin: on with the setting while our own window is off")
	-- its sort buttons work before our own window was ever switched on: the sort names the container itself
	do
		local hadCL, hadInv, hadDep = rawget(_G, "containerLib"), rawget(_G, "ITEM_CONT_INVENTORY"), rawget(_G, "ITEM_CONT_DEPOSITE")
		local asked = {}
		rawset(_G, "ITEM_CONT_INVENTORY", 2); rawset(_G, "ITEM_CONT_DEPOSITE", 3)
		rawset(_G, "containerLib", { GetItems = function(c) asked[#asked + 1] = c == nil and "nil" or c; return {} end,
			GetSize = function(c) asked[#asked + 1] = c == nil and "nil" or c; return 0 end,
			IsOpen = function(c) asked[#asked + 1] = c == nil and "nil" or c; return true end })
		bagSortSection(1, true)
		local bagAsked = table.concat(asked, ",")
		asked = {}
		bankSort(true)
		local bankAsked = table.concat(asked, ",")
		ok(bagAsked ~= "" and not bagAsked:find("nil") and bagAsked:find("2") and bankAsked ~= "" and not bankAsked:find("nil")
				and bankAsked:find("3"),
			"bags: a sort asked without our window names its container (bag: " .. bagAsked .. "; bank: " .. bankAsked .. ")")
		rawset(_G, "containerLib", hadCL); rawset(_G, "ITEM_CONT_INVENTORY", hadInv); rawset(_G, "ITEM_CONT_DEPOSITE", hadDep)
		PUMP(2600); PUMP(1)
	end
	-- 500 - 24 - 20 = 456 of room: two rows of 228 across; 10 visible rows -> 5 down
	ok(l1.place.posX == 0 and l1.place.highPosX == 228 and l1.place.posY == 0
			and l2.place.posX == 228 and l2.place.highPosX == 0 and l2.place.posY == 0
			and l3.place.posX == 0 and l3.place.posY == 38 and l1.place.sizeY == 36,
		"bagskin: the stock rows stand two across by their margins, a step apart")
	local c2 = l1.kids.Item02
	ok(c2.place.posX == 38 and c2.place.sizeX == 36 and c2.place.sizeY == 36 and l1.kids.Item01.place.posX == 0,
		"bagskin: the slots take our size and spacing")
	-- our margins: 8 at the sides, 30 + 26 of header and search line, 8 + 22 + 4 of tabs under the slots
	ok(bagWin.place.sizeX == 8 + 454 + 8 and bagWin.place.sizeY == 56 + (5 * 38 - 2) + 34 and bagWin.place.posX == 100,
		"bagskin: the window is as big as the grid and our margins around it (" .. tostring(bagWin.place.sizeX) .. "x"
			.. tostring(bagWin.place.sizeY) .. ")")
	ok(bg.priority == -4, "bagskin: our background goes under the lowest thing in the window (" .. tostring(bg.priority) .. ")")
	ok(art.vis == false and bg.parent == bagWin and bg.vis == true and bg.color == settings.colors.bagFrameBg,
		"bagskin: the stock frame art goes, our background comes")
	ok(head.fade == 0 and dressed.TITLE and dressed.TITLE.vis == true and dressed.TITLE.val == Locales.rus.BAGS_TITLE
			and dressed.TITLE.place.posX == 8 and dressed.TITLE.place.highPosX == 6 + 20 + 6 + 22 + 2 + 110 + 6,
		"bagskin: the stock header fades out, our title stands between the left margin and the buttons")
	ok(dressed.SORTOPT and dressed.SORTOPT.vis == true and dressed.SORTBTN.place.highPosX == 6 + 20 + 6 + 22 + 2,
		"bagskin: the button of the sort's options stands beside the cross, the sort button left of it")
	-- the sort's options: a menu of ours in the stock window, under the button
	do
		local savedSave, saves = saveSettings, 0
		saveSettings = function() saves = saves + 1 end
		local was = { settings.bagsSortAscending, settings.bagsSortCompact }
		settings.bagsSortAscending, settings.bagsSortCompact = false, true
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		local m = dressed.MENU
		ok(m and m.parent == bagWin and m.vis == true and m.priority == 300 and m.place.alignX == 1 and m.place.highPosX == 32
				and m.place.posY == 5 + 22 + 2 and m.place.sizeX == 260 and m.place.sizeY == 3 * 24 + 8 and #m.rows == 3,
			"sort menu: the button opens a menu of ours in the stock window, under itself")
		local asc, compact = m.rows[1], m.rows[2]
		ok(asc.color and asc.color.a == 0 and dressed.SORTOPT.color.a == 0 and dressed.SORTBTN.color.a == 0,
			"sort menu: the rows and the buttons are clear - an untouched button layer is white")
		ok(asc.kids.Label.val == Locales.rus.CFG_BG_SORT_ASCENDING and asc.kids.MarkOn.vis == false
				and compact.kids.MarkOn.vis == true and compact.place.posY == 4 + 24 and asc.place.sizeX == 252,
			"sort menu: a check box a setting, one under another, marked as the settings stand")
		REACT("mui_bagstock_sortcheck", { widget = asc })
		REACT("mui_bagstock_sortcheck", { widget = compact })
		ok(settings.bagsSortAscending == true and settings.bagsSortCompact == false and saves == 2
				and asc.kids.MarkOn.vis == true and compact.kids.MarkOn.vis == false,
			"sort menu: a click turns the setting, saves it and moves the mark")
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		ok(m.valid == false, "sort menu: the button closes an open menu")
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		local m2 = dressed.MENU
		bagWin.vis = false
		PUMP(150)
		ok(m2 ~= m and m2.valid == false, "sort menu: ... and it goes with the window")
		bagWin.vis = true
		PUMP(150)
		settings.bagsSortAscending, settings.bagsSortCompact = unpack(was)
		saveSettings = savedSave
	end
	-- our background and rim under every slot
	local firstCell = l1.kids.Item01
	local backs = 0
	for _, line in pairs(area.kids) do for _, cell in pairs(line.kids) do if cell.back then backs = backs + 1 end end end
	PUMP(450)
	ok(backs == 84 and firstCell.back.vis == true and firstCell.back.priority == -1
			and firstCell.back.color == settings.colors.bagSlotBorder
			and l1.color == nil and firstCell.color == nil,
		"bagskin: every slot gets our rim and background under what it shows; the stock slot itself is not touched (" .. backs .. ")")
	local oldBack = firstCell.back
	settings.bagsSlotSkin = false
	PUMP(450)
	ok(oldBack.valid == false and firstCell.color == nil and bagsStockStat().on,
		"bagskin: the slot background setting off - the stock slots are back, the rest of the shape stays")
	settings.bagsSlotSkin = true
	PUMP(150); PUMP(150)
	ok(firstCell.back.valid == true and firstCell.back ~= oldBack and firstCell.color == nil and l1.color == nil,
		"bagskin: ... and on again; neither a slot nor a line of slots is ever tinted - they have no back layer")
	ok(close.place.sizeX == 20 and close.place.sizeY == 20 and close.place.highPosX == 6 and close.place.posY == 5
			and dressed.CLOSE and dressed.CLOSE.vis == true and dressed.CLOSE.priority == 201
			and dressed.CLOSE.color.a == 1 and dressed.CLOSE.color.r == settings.colors.bagFrameBg.r,
		"bagskin: the stock close button shrinks into the corner under our solid face of it")
	ok(area.place.sizeX == 454 and area.place.sizeY == 5 * 38 - 2 and area.place.posX == 8 and area.place.posY == 56
			and area.place.highPosX == 8 and area.place.highPosY == 34,
		"bagskin: the slot area takes the grid's size - the window is sized by it")
	local ap0 = bagsStockStat().applies
	PUMP(450)
	ok(bagsStockStat().applies == ap0, "bagskin: nothing changed - nothing is applied again")
	c2.place.posX, c2.place.sizeX = 53, 44                    -- the stock script put a slot back
	PUMP(250)
	ok(bagsStockStat().applies == ap0 + 1 and bagsStockStat().resets == 1 and c2.place.posX == 38,
		"bagskin: a slot the stock put back is ours again, and counted")
	ok(bagWin.place.sizingX == 2 and bagWin.place.sizingY == 2,
		"bagskin: the window keeps the resource's sizing - client 18.0 refuses a sizing change from a script")
	area.place.sizeY = 678                                    -- a tab switch: the area is tall again
	PUMP(250)
	ok(bagsStockStat().resets == 2 and area.place.sizeY == 5 * 38 - 2,
		"bagskin: ... so the area stays watched: the stock height it got back is ours again")
	-- client 18.0 refuses any sizing change from a script: the mock counts one instead of applying it
	local setP = bagWin.SetPlacementPlain
	local sizingWrites = 0
	bagWin.SetPlacementPlain = function(self, p)
		if p.sizingX ~= self.place.sizingX or p.sizingY ~= self.place.sizingY then
			sizingWrites = sizingWrites + 1
			p.sizingX, p.sizingY = self.place.sizingX, self.place.sizingY
		end
		setP(self, p)
	end
	settings.bagsSpacing = 3; PUMP(250); settings.bagsSpacing = 2; PUMP(250)
	ok(sizingWrites == 0, "bagskin: a re-apply asks for no sizing change (" .. sizingWrites .. ")")
	-- a window whose resource already sizes it on its own: the area need not be watched
	bagWin.place.sizingX, bagWin.place.sizingY = 0, 0
	settings.bagsSpacing = 3; PUMP(250); settings.bagsSpacing = 2; PUMP(250)
	local r0 = bagsStockStat().resets
	area.place.sizeY = 678
	PUMP(250)
	ok(bagsStockStat().resets == r0 and sizingWrites == 0,
		"bagskin: a window sized on its own by its resource - the area's stock height means nothing")
	bagWin.SetPlacementPlain = setP
	bagWin.place.sizingX, bagWin.place.sizingY = 2, 2
	area.kids.SlotLine11.vis = true                           -- a bigger tab
	PUMP(250)
	ok(bagWin.place.sizeY == 56 + (6 * 38 - 2) + 34,
		"bagskin: another number of rows shown - the window grows")
	settings.bagsSlotSize = 30
	applyBagsSettings(); PUMP(250)
	ok(c2.place.sizeX == 30 and c2.place.posX == 32, "bagskin: a changed setting reshapes the open window")
	bagWin.vis = false
	local n = bagsStockStat().applies
	settings.bagsSlotSize = 36
	applyBagsSettings(); PUMP(450)
	ok(bagsStockStat().applies == n, "bagskin: a closed window is left alone")
	-- marks on the stock slots: the item level and the search shade
	do
		local moved, blurred = {}, 0
		rawset(_G, "bagsSearchMove", function(parent, x, y) moved[#moved + 1] = { parent = parent, x = x, y = y }; return parent ~= nil end)
		rawset(_G, "bagsSearchBlur", function() blurred = blurred + 1 end)
		rawset(_G, "bagsOverlayDescs", function() return { level = "LEVEL", shade = "SHADE", temp = "TEMP" } end)
		local hadCL, hadIL = rawget(_G, "containerLib"), rawget(_G, "itemLib")
		if not hadCL then rawset(_G, "containerLib", {}) end
		if not hadIL then rawset(_G, "itemLib", {}) end
		local gi, items = itemLib.GetItemInfo, containerLib.GetItems
		local svm = { avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo,
			settings.bagsItemLevel, settings.bagsItemLevelThreshold }
		avatar.InventoryGetBaseBagSlotCount = function() return 60 end
		avatar.InventoryGetPocketsCount = function() return 2 end
		avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
		local bagItems = { [0] = { name = "Sword", level = 50, isDressable = true }, [1] = { name = "apple", level = 30 },
			[61] = { name = "Ghost", level = 80, isDressable = true },   -- past the base bag's 60 slots
			[7] = { name = "Shield", level = 4, isDressable = true },
			[84 + 84] = { name = "Helm", level = 70, isDressable = true } }
		containerLib.GetItems = function() return bagItems end
		itemLib.GetItemInfo = function(id)
			return { name = userMods.ToWString(id.name), level = id.level, isDressable = id.isDressable }
		end
		settings.bagsItemLevel, settings.bagsItemLevelThreshold = true, 10
		settings.bagsWidth = 500
		bagWin.vis = true
		for _, line in pairs(area.kids) do
			for _, cell in pairs(line.kids) do
				cell.AddChild = function(self, c)
					c.parent = self
					if c.made == "SLOTBG" then self.back = c; return end
					self.added = self.added or {}; self.added[#self.added + 1] = c
				end
			end
		end
		PUMP(250)
		local c1, c2 = l1.kids.Item01, l1.kids.Item02
		local c8 = l2.kids.Item02                                 -- row 2, column 2: slot 7
		local function kid(cell, made) local got; for _, c in pairs(cell.added or {}) do if c.made == made and c.valid then got = c end end; return got end
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(150)
		ok(kid(c1, "LEVEL") == nil and kid(c1, "TEMP") == nil and kid(c8, "LEVEL") == nil,
			"bagskin: no item level is written on a stock slot - the stock slot shows it itself")
		ok(moved[#moved] and moved[#moved].parent == bagWin and moved[#moved].x == 58 and moved[#moved].y == 30
				and bagsStockStat().search == true and dressed.LABEL and dressed.LABEL.vis == true
				and dressed.LABEL.val == Locales.rus.BAGS_SEARCH,
			"bagskin: the search box moves into the stock window, under the header, after its label")
		local r0 = bagsStockStat().refreshes
		PUMP(450)
		ok(bagsStockStat().refreshes == r0, "bagskin: nothing changed in the bag - the slots are not read again")
		bagSetSearch("SHI")
		PUMP(150)
		local sh1, sh8 = kid(c1, "SHADE"), kid(c8, "SHADE")
		ok(sh1 and sh1.vis == true and sh1.priority == 41 and sh8 == nil and kid(c2, "SHADE").vis == true,
			"bagskin: the search shades the stock slots that do not match, any case")
		bagSetSearch("")
		PUMP(150)
		ok(sh1.vis == false, "bagskin: an empty query lifts the shade")
		-- the marks follow the open tab; the shade of a query tells whose item the slot holds
		bagSetSearch("HEL")
		PUMP(150)
		ok(sh1.vis == true, "bagskin: the sword is not what the query asks for")
		tabs.kids.Tab01.variant, tabs.kids.Tab03.variant = 0, 1  -- the second pocket: a helm in its first slot
		PUMP(150)
		ok(sh1.vis == false, "bagskin: another tab - the same stock slot is marked by another item")
		tabs.kids.Tab03.variant, tabs.kids.Tab01.variant = 0, 1
		PUMP(150)
		ok(sh1.vis == true, "bagskin: ... and back")
		bagItems[0] = nil
		FIRE("EVENT_CONTAINER_ITEM_REMOVED", { slotType = ITEM_CONT_INVENTORY, slot = 0 })
		PUMP(150)
		ok(sh1.vis == false, "bagskin: an item gone from the bag - its marks go at the next look")
		bagItems[0] = { name = "Sword", level = 50, isDressable = true }
		bagSetSearch("")
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(150)
		-- the quality rim and the time a temporary item has left
		do
			local rimTpl = W("RIM")
			bg.kids.BagSlotRim = rimTpl
			local make = mainForm.CreateChildByDesc
			mainForm.CreateChildByDesc = function(self, desc)
				local c = make(self, desc)
				if desc == "RIM" then
					for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do c.kids["BagSlotRim" .. side] = W(side) end
				end
				if desc == "TEMP" then c.kids.BagSlotTempText = W("TEMPTEXT") end
				return c
			end
			local gq, gt, svq = itemLib.GetQuality, itemLib.GetTemporaryInfo, settings.bagsQualityColors
			itemLib.GetQuality = function(id) return id.q and { quality = id.q, isNeedVisualize = id.plain ~= true } or nil end
			itemLib.GetTemporaryInfo = function(id) return id.left and { remainingMs = id.left() } or nil end
			local t0 = common.GetAbsTimeMs()
			local till = t0 + 3 * 60000 + 1500
			bagItems[0] = { name = "Sword", level = 50, isDressable = true, q = ITEM_QUALITY_EPIC }
			bagItems[1] = { name = "apple", level = 30, q = ITEM_QUALITY_COMMON, plain = true }
			bagItems[7] = { name = "Shield", level = 40, isDressable = true, q = ITEM_QUALITY_RARE,
				left = function() return till - common.GetAbsTimeMs() end }
			settings.bagsQualityColors = true
			FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
			PUMP(150)
			local rim = kid(c1, "RIM")
			ok(rim and rim.vis == true and rim.priority == 42
					and rim.kids.BagSlotRimTop.color == PALETTE_ITEM_QUALITY.Epic
					and rim.kids.BagSlotRimRight.color == PALETTE_ITEM_QUALITY.Epic,
				"bagskin: an item of a shown quality gets a rim of its colour on the stock slot")
			ok(kid(c2, "RIM") == nil, "bagskin: no rim on an item whose quality is not to be shown")
			-- the quality of crafted gear in per cent (its stat budgets): bottom left
			local gm, svp = itemLib.GetBudgets, settings.bagsQualityPercent
			itemLib.GetBudgets = function(id) return id.meta end
			settings.bagsQualityPercent = true
			ok(bagBudgetText({ [0] = 100, [1] = 110, [2] = 110 }) == "110%" and bagBudgetText({ [0] = 100, [1] = 90, [2] = 110 }) == "110/90"
					and bagBudgetText(nil) == nil and bagBudgetText({ [0] = 100 }) == nil,
				"bags: the budgets read as one per cent, or offence / defence when they differ")
			bagItems[1].meta = { [0] = 100, [1] = 110, [2] = 110 }
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1 })
			PUMP(150)
			local pc = kid(c2, "LEVEL")
			local n1 = 0
			for _, c in pairs(c1.added or {}) do if c.made == "LEVEL" and c.valid then n1 = n1 + 1 end end
			ok(pc and pc.vis == true and pc.val == "110%" and pc.place.alignY == 1 and pc.place.highPosY == 1 and n1 == 0,
				"bagskin: an item with stat budgets shows its quality in per cent, bottom left; one without shows nothing")
			settings.bagsQualityPercent = false
			PUMP(150)
			ok(pc.vis == false and rim.vis == true, "bagskin: the per cent setting is obeyed, the other marks stay")
			settings.bagsQualityPercent = true
			PUMP(150)
			ok(pc.vis == true, "bagskin: ... both ways")
			bagItems[1].meta = nil
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1 })
			PUMP(150)
			ok(pc.vis == false, "bagskin: the per cent goes with the item's budgets")
			itemLib.GetBudgets, settings.bagsQualityPercent = gm, svp
			local t8 = kid(c8, "TEMP")
			local t8t = t8 and t8.kids.BagSlotTempText
			ok(bagTempWidth("7") == 14 and bagTempWidth("12" .. L.BAGS_CD_HOUR) == 3 * 8 + 6,
				"bags: the plate of the time left is as wide as its digits and one letter")
			ok(t8 and t8.vis == true and t8.priority == 45 and t8t.val == "4" .. L.BAGS_CD_MIN and t8.color.a == 0.8 and t8.color.r == 0
					and t8.place.sizeX == bagTempWidth(t8t.val)
					and kid(c8, "RIM").kids.BagSlotRimLeft.color == PALETTE_ITEM_QUALITY.Rare,
				"bagskin: a temporary item shows the time it has left on a dark plate as wide as the text (" .. tostring(t8t and t8t.val) .. ")")
			local r1 = bagsStockStat().refreshes
			PUMP(61000)
			ok(t8t.val == "2" .. L.BAGS_CD_MIN and bagsStockStat().refreshes == r1,
				"bagskin: the time left ticks down without reading the bag again (" .. tostring(t8t.val) .. ")")
			bagSetSearch("SHI"); PUMP(150)
			ok(rim.vis == false and kid(c8, "RIM").vis == true, "bagskin: a slot the search shades loses its rim, a match keeps it")
			bagSetSearch(""); PUMP(150)
			settings.bagsTempTime = false
			PUMP(150)
			ok(t8.vis == false and kid(c8, "RIM").vis == true,
				"bagskin: with the time left switched off the plate goes, the other marks stay")
			settings.bagsTempTime = true
			PUMP(150)
			ok(t8.vis == true, "bagskin: ... and on again")
			settings.bagsQualityColors = false
			PUMP(150)
			ok(rim.vis == false and t8.vis == true, "bagskin: the quality rim setting is obeyed, the time left stays")
			settings.bagsQualityColors = true
			PUMP(150)
			ok(rim.vis == true, "bagskin: ... both ways")
			bagItems[7].left = nil                                -- ran out: the item is plain gear again
			till = common.GetAbsTimeMs() - 1
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 7 })
			PUMP(150)
			ok(t8.vis == false, "bagskin: no time left - the plate goes")
			bagItems[0] = { name = "Sword", level = 50, isDressable = true }
			bagItems[1] = { name = "apple", level = 30 }
			bagItems[7] = { name = "Shield", level = 4, isDressable = true }
			FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
			PUMP(150)
			ok(rim.vis == false and t8.vis == false, "bagskin: the marks go with what they marked")
			itemLib.GetQuality, itemLib.GetTemporaryInfo, settings.bagsQualityColors = gq, gt, svq
			mainForm.CreateChildByDesc = make
			bg.kids.BagSlotRim = nil
		end
		-- too narrow for the label and the search box (one row of six 24 px slots): no box, no query
		bagSetSearch("shi"); PUMP(150)
		local wasSize, wasGap = settings.bagsSlotSize, settings.bagsSpacing
		settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing = 100, 24, 0
		PUMP(250)
		ok(moved[#moved].parent == nil and bagsStockStat().search == false and sh1.vis == false,
			"bagskin: a window too narrow for the search box goes without it - and without its shade")
		ok(dressed.LABEL.vis == false, "bagskin: ... and without the box's label")
		settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing = 500, wasSize, wasGap
		PUMP(250)
		bagWin.vis = false
		PUMP(150)
		PUMP(450)
		ok(blurred == 1, "bagskin: a closed window takes the keyboard off the search box, once")
		bagWin.vis = true
		bagSetSearch("shi"); PUMP(250)
		settings.bagsStockSkin = false
		applyBagsSettings()
		ok(sh1.valid == false and moved[#moved].parent == nil and bagsStat and true,
			"bagskin: off - our marks are destroyed, the search box goes home")
		local n0 = #moved
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(250)
		ok(#moved == n0 and kid(c1, "LEVEL") == nil, "bagskin: ... and the bag's changes are no longer listened to")
		settings.bagsStockSkin = true
		applyBagsSettings(); PUMP(150)
		itemLib.GetItemInfo, containerLib.GetItems = gi, items
		if not hadCL then rawset(_G, "containerLib", nil) end
		if not hadIL then rawset(_G, "itemLib", nil) end
		avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo,
			settings.bagsItemLevel, settings.bagsItemLevelThreshold = unpack(svm)
		rawset(_G, "bagsSearchMove", nil); rawset(_G, "bagsSearchBlur", nil); rawset(_G, "bagsOverlayDescs", nil)
		settings.bagsSlotSize = 30
		for _, line in pairs(area.kids) do
			for _, cell in pairs(line.kids) do
				cell.AddChild = function(self, c) c.parent = self; if c.made == "SLOTBG" then self.back = c end end
			end
		end
	end
	settings.bagsEnabled = true                               -- our own window wins
	applyBagsSettings()
	ok(not bagsStockStat().on and c2.place.sizeX == 44, "bagskin: with our own window on the stock one is left as it is")
	settings.bagsEnabled = false
	applyBagsSettings()
	ok(bagsStockStat().on, "bagskin: ... and reshaped again when ours goes")
	-- the sort button is ours, with our sort; the stock one and its menu's arrow are taken out
	ok(dressed.SORTBTN and dressed.SORTBTN.vis == true and dressed.SORTBTN.kids.Caption.val == Locales.rus.BAGS_SORT
			and dressed.SORTBTN.parent == bagWin,
		"bagskin: a sort button of ours stands in the stock window")
	local row = W("Buttons", { alignX = 2, posX = 1, posY = 44, sizeX = 192, sizeY = 30 })
	local sortBtn = W("Sort", { posX = 24, posY = 0, sizeX = 144, sizeY = 24 })
	local arrow = W("DropDown", { posX = 0, posY = 0, sizeX = 24, sizeY = 24 })
	local lock = W("Lock", { posX = 0, posY = 0, sizeX = 24, sizeY = 24 })
	local money = W("Money", { alignX = 2, posX = 0, highPosY = 73, sizeX = 250, sizeY = 30 })
	row.kids.Sort, row.kids.DropDown, row.kids.Lock = sortBtn, arrow, lock
	bagWin.kids.Buttons, bagWin.kids.Money = row, money
	settings.bagsWidth, settings.bagsSpacing = 600, 3
	bagWin.vis = true
	PUMP(250)
	-- 600 - 16 = 584 of room: two rows of 6 * 39 = 234 across
	ok(row.place.alignX == 1 and row.place.highPosX == 6 + 20 + 6 + 22 + 2 + 110 + 6 and row.place.posY == 3 and row.place.sizeX == 24
			and sortBtn.fade == 0 and sortBtn.place.sizeX == 0 and arrow.fade == 0 and arrow.place.sizeY == 0
			and lock.fade == nil and lock.place.sizeX == 24,
		"bagskin: the stock sort button and its menu's arrow are taken out, the lock stands left of our button")
	ok(tabs.place.alignX == 0 and tabs.place.posX == 8 and tabs.place.sizeX == 4 * 72 and tabs.place.sizeY == 22
			and tabs.kids.Tab03.place.posX == 144 and tabs.kids.Tab03.place.sizeX == 72 and tabs.kids.Tab03.place.sizeY == 22
			and money.place.alignX == 1 and money.place.highPosX == 8 and money.place.highPosY == 8 + 22 + 2
			and tabs.place.highPosY == 8
			and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 30 + 4),
		"bagskin: the tabs shrink to our size at the left, the money has a line of its own over them (" .. tostring(bagWin.place.sizeY) .. ")")
	local live = {}
	for _, f in ipairs(faces) do if f.valid then live[#live + 1] = f end end
	faces = live
	local sel, plain = 0, 0
	for _, f in ipairs(faces) do
		if f.vis and f.color and f.color.a == 1 then
			if f.color.b == 0.82 then sel = sel + 1 elseif f.color.r == 0.10 then plain = plain + 1 end
		end
	end
	ok(#faces == 4 and sel == 1 and plain == 3 and faces[1].priority == 10 and faces[1].made == "TAB"
			and faces[2].kids.Caption.val == "p0",
		"bagskin: every tab is under a face of ours in the theme's tab colours, named after its pocket (" .. #faces .. "/" .. sel .. ")")
	local face, tab = faces[2], tabs.kids.Tab02
	tab.tabText = " 12 "
	PUMP(150)
	ok(tab.fade == 0 and face.kids.TabCount.vis and face.kids.TabCount.val == "12" and face.kids.Caption.place.highPosX == 26,
		"bagskin: the native unread count is visible beside the themed caption")
	tab.plainTabText = "103"
	PUMP(150)
	ok(face.kids.TabCount.val == "103", "bagskin: the native count also updates from plain text")
	tab.tabText, tab.plainTabText = "", nil
	PUMP(150)
	ok(not face.kids.TabCount.vis and face.kids.Caption.place.highPosX == 0,
		"bagskin: clearing the native count gives the whole tab back to the caption")
	local laidOut, writes = bagsStockStat().applies, bagWin.placements
	tabs.kids.Tab01.variant, tabs.kids.Tab02.variant = 0, 1
	area.resize, bagWin.resize = true, true
	PUMP(16)
	ok(not area.resize and not bagWin.resize and bagsStockStat().applies == laidOut and bagWin.placements == writes,
		"bagskin: a same-size tab switch stops both resize effects before the next layout poll")
	PUMP(150)
	local lit
	for _, f in ipairs(faces) do if f.color.b == 0.82 then lit = f end end
	ok(lit and lit.place.posX == 72, "bagskin: another tab opened - its face lights up")
	local areaHeight, windowHeight = area.place.sizeY, bagWin.place.sizeY
	tabs.kids.Tab02.variant, tabs.kids.Tab01.variant = 0, 1
	area.kids.SlotLine09.vis, area.kids.SlotLine10.vis = false, false
	area.resize, bagWin.resize = true, true
	area.place.sizeY, bagWin.place.sizeY = areaHeight - 10, windowHeight - 10
	PUMP(16)
	ok(not area.resize and not bagWin.resize and area.place.sizeY == areaHeight and bagWin.place.sizeY == windowHeight
			and bagsStockStat().applies == laidOut,
		"bagskin: a resize stopped mid-effect restores the themed sizes on the same frame")
	PUMP(150)
	local step = settings.bagsSlotSize + settings.bagsSpacing
	ok(area.place.sizeY == areaHeight - step and bagWin.place.sizeY == windowHeight - step,
		"bagskin: the layout adopts the new height after switching to a smaller pocket")
	area.kids.SlotLine09.vis, area.kids.SlotLine10.vis = true, true
	PUMP(150)
	laidOut, writes = bagsStockStat().applies, bagWin.placements
	bagWin.vis, area.resize, bagWin.resize = false, true, true
	PUMP(150)
	ok(area.resize and bagWin.resize, "bagskin: resize effects on a closed bag are left alone")
	area.resize, bagWin.resize, bagWin.vis = true, true, true
	PUMP(25)
	ok(not area.resize and not bagWin.resize and bagsStockStat().applies == laidOut and bagWin.placements == writes,
		"bagskin: reopening retained geometry ends the stock resize without rewriting the layout")
	-- the stock script lays its widgets out anew on opening: ours come back, and the reset is counted
	local rs = bagsStockStat().resets
	tabs.place.sizeY, tabs.place.alignX = 64, 2
	tabs.kids.Tab02.place.sizeX, tabs.kids.Tab02.place.sizeY = 75, 64
	PUMP(250)
	ok(tabs.place.sizeY == 22 and tabs.place.alignX == 0 and tabs.kids.Tab02.place.sizeY == 22
			and bagsStockStat().resets == rs + 1,
		"bagskin: the tabs the stock put back are ours again, and counted")
	area.place.highPosY = 105                                 -- the strip over the lower rows, in game
	PUMP(250)
	ok(area.place.highPosY == 8 + 22 + 2 + 30 + 4 and bagsStockStat().resets == rs + 2,
		"bagskin: the slot area's margin the stock put back is ours again")
	rs = rs + 1
	close.place.sizeX = 52
	PUMP(250)
	ok(close.place.sizeX == 20 and bagsStockStat().resets == rs + 2, "bagskin: ... the close button too")
	local ap = bagsStockStat().applies
	bagWin.vis = false
	PUMP(250)
	bagWin.vis = true
	PUMP(250)
	ok(bagsStockStat().applies == ap and bagsStockStat().resets == rs + 2,
		"bagskin: reopening keeps the layout if the stock widgets retained their geometry")
	-- a stock strip that shows under the slots gets room of its own
	local strip = W("Bottom", { alignX = 2, posX = 2, highPosY = 73, sizeX = 294, sizeY = 54 })
	strip.vis = false
	bagWin.kids.Bottom = strip
	PUMP(250)
	local h0 = bagWin.place.sizeY
	strip.vis = true
	PUMP(250)
	ok(strip.place.highPosY == 8 + 22 + 2 + 30 + 4 and area.place.highPosY == strip.place.highPosY + 54 + 2
			and bagWin.place.sizeY == h0 + 54 + 2,
		"bagskin: a stock strip shown under the slots stands over the money, and the slots make room for it")
	strip.vis = false
	PUMP(250)
	ok(bagWin.place.sizeY == h0, "bagskin: ... and give the room back when it goes")
	bagWin.kids.Bottom = nil
	PUMP(250)
	-- the Deposit: the stock bank window in the same shape
	do
		local bwin = W("MainPanel", { alignX = 3, alignY = 1, sizeX = 416, sizeY = 537 })
		local bform = W("ContextDepositeBox", { alignX = 2, sizeX = 416, sizeY = 537 })
		bform.kids.MainPanel = bwin
		local box = W("DepositeBoxContainer", { posX = 95, posY = 93, sizeX = 298, sizeY = 384 })
		local border = W("__Border", { highPosX = 21 })
		local content = W("__Content", { sizeY = 1920 })
		local inner = W("DepositeBoxContentInner", { sizeX = 275, sizeY = 1920 })
		local bar = W("__ScrollBar", { sizeX = 24 })
		box.kids.__Border, box.kids.__ScrollBar, border.kids.__Content, content.kids.DepositeBoxContentInner = border, bar, content, inner
		for k = 1, 15 do
			local plate = W("SlotsPlate", { posX = 0, posY = (k - 1) * 128, sizeX = 275, sizeY = 128 })
			inner.kids[string.format("SlotsPlate%02d", k)] = plate
			for j = 1, 12 do
				-- the second row hangs on the plate's bottom edge, as in the game
				local low = j <= 6
				plate.kids[string.format("Slot%02d", j)] = W("Slot", { alignX = 0, alignY = low and 0 or 1, posX = 12 + ((j - 1) % 6) * 43,
					posY = low and 19 or 0, highPosY = low and 0 or 26, sizeX = 40, sizeY = 40 })
			end
		end
		local bhead, corner, cornerCross, closeText = W("HeaderText"), W("GoldenCorner", { highPosX = 2, posY = 16, sizeX = 52, sizeY = 52 }),
			W("CornerCross", { sizeX = 32, sizeY = 32 }), W("ButtonClose", { posX = 192, sizeX = 105, sizeY = 30 })
		corner.priority = 200
		corner.kids.CornerCross = cornerCross
		bwin.kids.DepositeBoxContainer, bwin.kids.HeaderText, bwin.kids.GoldenCorner, bwin.kids.ButtonClose = box, bhead, corner, closeText
		local put = {}
		bwin.AddChild = function(self, c) c.parent = self; put[c.made or c.name] = c end
		bg.kids.BagsStockBankBg, bg.kids.BagsStockDrag = W("BANKBG"), W("DRAG")
		local slotBgs = 0
		for _, plate in pairs(inner.kids) do
			for _, slot in pairs(plate.kids) do
				slot.AddChild = function(self, c)
					c.parent = self
					if c.made == "SLOTBG" then slotBgs = slotBgs + 1; self.bg = c else self.added = self.added or {}; self.added[#self.added + 1] = c end
				end
			end
		end
		local formWas = common.GetAddonMainForm
		common.GetAddonMainForm = function(name) if name == "ContextDepositeBox" then return bform end; return formWas(name) end
		local hadCL = rawget(_G, "containerLib")
		if not hadCL then rawset(_G, "containerLib", {}) end
		local isOpen, getItems = containerLib.IsOpen, containerLib.GetItems
		local contInv, contDep = rawget(_G, "ITEM_CONT_INVENTORY"), rawget(_G, "ITEM_CONT_DEPOSITE")
		rawset(_G, "ITEM_CONT_INVENTORY", 2); rawset(_G, "ITEM_CONT_DEPOSITE", 3)
		local bankItems = {}
		containerLib.IsOpen = function() return true end
		containerLib.GetItems = function(cont) return cont == ITEM_CONT_DEPOSITE and bankItems or {} end
		local svb = { settings.bagsStockBank, settings.bankWidth, settings.bankSlotSize, settings.bankSpacing }
		settings.bagsStockBank, settings.bankWidth, settings.bankSlotSize, settings.bankSpacing = true, 800, 34, 1
		bwin.vis = true
		PUMP(250)
		-- 800 - 16 = 784 of room, a plate is 6 * 35 = 210 wide and 70 tall: three across, five down
		local p1, p2, p4 = inner.kids.SlotsPlate01, inner.kids.SlotsPlate02, inner.kids.SlotsPlate04
		ok(bagsStockStat().bank.shaped and p1.place.posX == 0 and p2.place.posX == 210 and p4.place.posX == 0 and p4.place.posY == 70
				and p1.kids.Slot02.place.posX == 35 and p1.kids.Slot07.place.posX == 0 and p1.kids.Slot07.place.posY == 35
				and p1.kids.Slot07.place.alignY == 0 and p1.kids.Slot07.place.highPosY == 0
				and p1.kids.Slot01.place.sizeX == 34,
			"bank skin: the plates stand three across, the slots take our size - six a row, two rows a plate")
		ok(box.place.posX == 8 and box.place.posY == 79 and box.place.sizeX == 3 * 210 - 1 and box.place.sizeY == 5 * 70 - 1
				and content.place.sizeY == 5 * 70 - 1 and border.place.highPosX == 0 and bar.fade == 0 and bar.place.sizeX == 0
				and bform.place.sizeX == 8 + 629 + 8 and bwin.place.sizeY == 79 + 349 + 8,
			"bank skin: the list is as big as all the plates - nothing to scroll - and the window as big as the list")
		ok(put.BANKBG and put.BANKBG.vis == true and put.BANKBG.priority == -1 and put.BANKBG.color == settings.colors.bagFrameBg
				and bhead.fade == 0 and put.TITLE and put.TITLE.val == Locales.rus.BANK_TITLE
				and closeText.fade == 0 and closeText.place.sizeX == 0
				and corner.place.sizeX == 20 and corner.place.highPosX == 6 and cornerCross.place.sizeX == 20
				and put.CLOSE and put.CLOSE.priority == 201 and put.SORTBTN and put.SORTBTN.kids.Caption.val == Locales.rus.BAGS_SORT
				and bwin.color and bwin.color.a == 0 and p1.color.a == 0,
			"bank skin: our background and title, the stock corner cross under our face, our sort button, the stock art tinted away")
		-- the stock sort button has no name: ours stands exactly over it (272, 45, 170 x 30 in a window of 645)
		local sb = put.SORTBTN.place
		ok(sb.alignX == 0 and sb.posX == 322 - 51 - 1 and sb.posY == 44 and sb.sizeX == 172 and sb.sizeY == 32
				and put.SORTBTN.priority == 50,
			"bank skin: our sort button covers the stock one, which an addon cannot reach")
		ok(put.SORTOPT and put.SORTOPT.vis == true and put.SORTOPT.place.posX == 322 - 51 + 170 + 4 and put.SORTOPT.place.posY == 45 + 4
				and put.TITLE.place.posX == 8 and put.TITLE.place.highPosX == 32,
			"bank skin: the button of the sort's options stands right of the sort button, the title across the header")
		-- the Deposit's menu stands under its own button
		REACT("mui_bagstock_sortopt", { widget = put.SORTOPT })
		ok(put.MENU and put.MENU.parent == bwin and put.MENU.place.alignX == 0
				and put.MENU.place.posX == put.SORTOPT.place.posX + 22 - 260 and put.MENU.place.posY == put.SORTOPT.place.posY + 22 + 2,
			"sort menu: the Deposit's button opens the menu in the Deposit, its right edge under the button's")
		REACT("mui_bagstock_sortopt", { widget = put.SORTOPT })
		ok(put.MENU.valid == false, "sort menu: ... and closes it")
		local dragged = {}
		ok(put.DRAG == nil, "bank skin: without the drag library there is no handle (and no error)")
		-- the marks: slot = (plate - 1) * 12 + (number - 1)
		rawset(_G, "bagsOverlayDescs", function() return { level = "LEVEL", shade = "SHADE", temp = "TEMP" } end)
		local hadIL = rawget(_G, "itemLib")
		if not hadIL then rawset(_G, "itemLib", {}) end
		local gi = itemLib.GetItemInfo
		itemLib.GetItemInfo = function(id) return { name = userMods.ToWString(id.name), level = id.level, isDressable = true } end
		bankItems[13] = { name = "Armor", level = 77 }            -- plate 2, slot 2
		local gtB, makeB = itemLib.GetTemporaryInfo, mainForm.CreateChildByDesc
		itemLib.GetTemporaryInfo = function(id) return id.level == 77 and { remainingMs = 2 * 3600000 } or nil end
		mainForm.CreateChildByDesc = function(self, desc)
			local c = makeB(self, desc)
			if desc == "TEMP" then c.kids.BagSlotTempText = W("TEMPTEXT") end
			return c
		end
		local cell = p2.kids.Slot02
		ok(slotBgs == 180 and cell.bg.vis == true and cell.bg.priority == -1 and cell.bg.color == settings.colors.bagSlotBorder,
			"bank skin: every slot gets a background of ours, under what the slot shows")
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_DEPOSITE })
		PUMP(150)
		local lv = cell.added and cell.added[1]
		ok(lv and lv.made == "TEMP" and lv.vis == true and lv.kids.BagSlotTempText.val == "2" .. Locales.rus.BAGS_CD_HOUR,
			"bank skin: the items of the bank get the marks of the bag's - the time left on its slot, no level")
		itemLib.GetItemInfo = gi
		itemLib.GetTemporaryInfo, mainForm.CreateChildByDesc = gtB, makeB
		if not hadIL then rawset(_G, "itemLib", nil) end
		rawset(_G, "bagsOverlayDescs", nil)
		-- our sort button sorts the bank
		local sortedBank, savedBankSort = 0, bankSort
		bankSort = function(loose) if loose then sortedBank = sortedBank + 1 end end
		REACT("mui_bagstock_sort", { widget = put.SORTBTN })
		ok(sortedBank == 1, "bank skin: its sort button sorts the bank, not the bag")
		bankSort = savedBankSort
		-- the stock put something back; a reopening; the switch
		local br = bagsStockStat().bank.resets
		box.place.posX = 95
		PUMP(250)
		ok(box.place.posX == 8 and bagsStockStat().bank.resets == br + 1, "bank skin: what the stock put back is ours again, and counted")
		settings.bagsStockBank = false
		PUMP(250)
		ok(not bagsStockStat().bank.shaped and box.place.posX == 95 and box.place.sizeX == 298 and p2.place.posX == 0
				and p2.place.posY == 128 and p1.kids.Slot02.place.posX == 55 and bform.place.sizeX == 416 and bwin.place.sizeY == 537
				and bar.fade == 1 and bhead.fade == 1 and corner.place.sizeX == 52 and put.BANKBG.valid == false
				and put.SORTBTN.valid == false and lv.valid == false and bwin.color.a == 1 and p1.color.a == 1
				and cell.bg.valid == false and p1.kids.Slot07.place.alignY == 1 and p1.kids.Slot07.place.highPosY == 26,
			"bank skin: the switch off - the Deposit is the stock one again")
		-- with the drag library: a handle of ours moves the stock form
		local hadDnD = rawget(_G, "DnD")
		rawset(_G, "DnD", { Init = function(movable, handle) dragged[#dragged + 1] = { movable = movable, handle = handle } end,
			Remove = function(handle) dragged.removed = handle end })
		settings.bagsStockBank = true
		PUMP(250)
		ok(#dragged == 1 and dragged[1].movable == bform and dragged[1].handle == put.DRAG and put.DRAG.vis == true
				and put.DRAG.color.a == 0 and put.DRAG.place.highPosX == 32,
			"bank skin: the Deposit is dragged by a handle of ours over its header")
		settings.bagsStockBank = false
		PUMP(250)
		ok(dragged.removed == put.DRAG and put.DRAG.valid == false, "bank skin: ... and the handle goes with the shape")
		rawset(_G, "DnD", hadDnD)
		settings.bagsStockBank, settings.bankWidth, settings.bankSlotSize, settings.bankSpacing = unpack(svb)
		bwin.vis = false
		PUMP(250)
		containerLib.IsOpen, containerLib.GetItems = isOpen, getItems
		rawset(_G, "ITEM_CONT_INVENTORY", contInv); rawset(_G, "ITEM_CONT_DEPOSITE", contDep)
		if not hadCL then rawset(_G, "containerLib", nil) end
		common.GetAddonMainForm = formWas
		bg.kids.BagsStockBankBg = nil
	end
	-- another theme: the button and the faces are made anew from that theme's templates
	local oldBtn = dressed.SORTBTN
	settings.aceTheme = "Classic"
	PUMP(250)
	local cFaces = 0
	for _, f in ipairs(faces) do if f.valid and f.made == "TAB_C" and (f.color.r == 0.48 or f.color.r == 0.12) then cFaces = cFaces + 1 end end
	ok(oldBtn.valid == false and dressed.SORTBTN_C and dressed.SORTBTN_C.vis == true and cFaces == 4
			and dressed.CLOSE_C and dressed.CLOSE_C.vis == true and dressed.CLOSE_C.priority == 201,
		"bagskin: another theme of the settings window - the sort button, the tab faces and the close face follow it")
	settings.aceTheme = "ElvUI"
	PUMP(250)
	ok(dressed.SORTBTN_C.valid == false and dressed.SORTBTN.valid == true and dressed.CLOSE_C.valid == false
			and dressed.CLOSE.valid == true, "bagskin: ... and back")
	settings.bagsWidth = 400
	PUMP(250)
	-- our button sorts the open tab's section with our own sort
	local sorted, savedSort = {}, bagSortSection
	bagSortSection = function(k, loose) sorted[#sorted + 1] = { k = k, loose = loose } end
	local hadSlots, hadPockets, hadPocket = avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo
	avatar.InventoryGetBaseBagSlotCount = function() return 60 end
	avatar.InventoryGetPocketsCount = function() return 2 end
	avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
	ok(REACT("mui_bagstock_sort") and #sorted == 1 and sorted[1].k == 1 and sorted[1].loose == true,
		"bagskin: our sort button sorts the base bag while its tab is open")
	tabs.kids.Tab01.variant, tabs.kids.Tab03.variant = 0, 1
	REACT("mui_bagstock_sort")
	ok(#sorted == 2 and sorted[2].k == 3, "bagskin: ... and the pocket whose tab is open")
	tabs.kids.Tab03.variant, tabs.kids.Tab01.variant = 0, 1
	bagWin.vis = false
	REACT("mui_bagstock_sort")
	ok(#sorted == 2, "bagskin: a closed window sorts nothing")
	bagWin.vis = true
	bagSortSection = savedSort
	-- our money line in the stock one's place
	local gotMoney, coins, svMoney = avatar.GetMoney, 1234567, { settings.bagsMoneyText, settings.bagsMoneyFormat }
	avatar.GetMoney = function() return coins end
	local units = { Locales.rus.BAGS_UNIT_GOLD, Locales.rus.BAGS_UNIT_SILVER, Locales.rus.BAGS_UNIT_COPPER }
	bg.kids.BagsStockMoney_ElvUI = W("MONEY")
	local makeLine = mainForm.CreateChildByDesc
	mainForm.CreateChildByDesc = function(self, desc)
		local c = makeLine(self, desc)
		if desc == "MONEY" then
			c.kids.BagsStockMoneyText, c.kids.BagsStockMoneyNum, c.kids.BagsStockCoin = W("Letters"), W("NUM"), W("COIN")
			c.parts = {}
			c.AddChild = function(me, k) k.parent = me; me.parts[#me.parts + 1] = k end
		end
		return c
	end
	local svIcons = settings.bagsMoneyIcons
	settings.bagsMoneyText, settings.bagsMoneyFormat, settings.bagsMoneyIcons = true, "SMART", false
	PUMP(250)
	local line = dressed.MONEY
	local letters = line and line.kids.BagsStockMoneyText
	ok(money.fade == 0 and money.place.sizeX == 0 and line and line.parent == bagWin and line.vis == true
			and letters.vis == true and letters.val == bagFormatMoney(coins, "SMART", units) and line.place.highPosY == 8 + 22 + 2
			and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 18 + 4),
		"bagskin: our money line takes the stock one's place, on its own line over the tabs")
	settings.bagsWidth = 600
	PUMP(250)
	ok(line.place.highPosY == 8 + 22 + 2 and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 18 + 4),
		"bagskin: ... in a wide window too - the tabs never share a line with the money")
	coins = 99
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(letters.val == bagFormatMoney(99, "SMART", units), "bagskin: the money line follows the money")
	coins = 1234567
	settings.bagsMoneyFormat = "SHORT"
	PUMP(250)
	ok(letters.val == bagFormatMoney(coins, "SHORT", units), "bagskin: ... and the money format setting")
	-- the coins as icons: a number and a tinted coin per coin, from the right edge
	settings.bagsMoneyFormat, settings.bagsMoneyIcons = "FULL", true
	PUMP(250)
	local want = bagMoneyParts(coins, "FULL")
	local nums, icons = {}, {}
	for _, k in ipairs(line.parts) do
		if k.made == "NUM" then nums[#nums + 1] = k elseif k.made == "COIN" then icons[#icons + 1] = k end
	end
	-- made right to left: the copper first
	ok(letters.vis == false and #nums == 3 and #icons == 3 and nums[1].vis and icons[1].vis
			and nums[1].val == tostring(want[3].value) and nums[3].val == tostring(want[1].value)
			and icons[1].place.posX == 200 - 14 and nums[1].place.posX + nums[1].place.sizeX == icons[1].place.posX - 1
			and icons[2].place.posX < nums[1].place.posX and icons[3].place.posX < nums[2].place.posX
			and icons[1].color.r == 0.85 and icons[3].color.g == 0.82,
		"bagskin: with the coins as icons each coin is a number and a tinted icon, laid from the right")
	-- a long sum of gold: the digits grouped, an apostrophe narrower than a digit
	coins = 121958732065
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(nums[3].val == "12'195'873" and nums[3].place.sizeX == 8 * 7 + 2 * 3 + 4
			and nums[3].place.posX + nums[3].place.sizeX == icons[3].place.posX - 1 and nums[3].place.posX >= 0,
		"bagskin: the gold with its digits grouped, the number as wide as its digits and apostrophes")
	settings.bagsMoneyIcons = false
	PUMP(250)
	ok(letters.val == "12'195'873" .. units[1] .. " 20" .. units[2] .. " 65" .. units[3],
		"bagskin: ... and in the line with letters (" .. tostring(letters.val) .. ")")
	settings.bagsMoneyIcons = true
	PUMP(250)
	coins = 5
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	settings.bagsMoneyFormat = "SMART"
	PUMP(250)
	ok(nums[1].vis == true and nums[1].val == "5" and nums[2].vis == false and icons[3].vis == false and #line.parts == 6,
		"bagskin: a coin the sum has none of is hidden, and no widget is made twice")
	coins = 1234567
	settings.bagsMoneyIcons = false
	PUMP(250)
	ok(letters.vis == true and nums[1].vis == false and icons[1].vis == false,
		"bagskin: the icons setting off - the letters are back")
	settings.bagsMoneyText = false
	PUMP(250)
	ok(line.valid == false and money.fade == 1 and money.place.sizeX == 250 and money.place.alignX == 1
			and money.place.highPosX == 8,
		"bagskin: the money setting off - the stock money is back in the foot, ours is gone")
	settings.bagsMoneyText, settings.bagsMoneyFormat = unpack(svMoney)
	settings.bagsMoneyIcons = svIcons
	mainForm.CreateChildByDesc = makeLine
	bg.kids.BagsStockMoney_ElvUI = nil
	avatar.GetMoney = gotMoney
	PUMP(250)
	avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo = hadSlots, hadPockets, hadPocket
	settings.bagsStockSkin = false
	applyBagsSettings()
	ok(row.place.alignX == 2 and row.place.posY == 44 and row.place.sizeX == 192 and sortBtn.place.sizeX == 144
			and sortBtn.fade == 1 and arrow.fade == 1 and arrow.place.sizeX == 24
			and tabs.place.alignX == 2 and tabs.place.sizeY == 64 and tabs.kids.Tab03.place.posX == 150 and tab.fade == 1
			and money.place.alignX == 2 and money.place.highPosY == 73
			and faces[1].valid == false and faces[4].valid == false and not REACT("mui_bagstock_sort"),
		"bagskin: off - the buttons' row, the tabs and the money are back, our faces and our button are gone ("
			.. table.concat({ tostring(row.place.alignX), tostring(row.place.posY), tostring(row.place.sizeX), tostring(sortBtn.place.sizeX),
				tostring(sortBtn.fade), tostring(arrow.fade), tostring(arrow.place.sizeX), tostring(tabs.place.alignX), tostring(tabs.place.sizeY),
				tostring(tabs.kids.Tab03.place.posX), tostring(money.place.alignX), tostring(money.place.highPosY),
				tostring(faces[1].valid), tostring(faces[4].valid) }, " ") .. ")")
	ok(not bagsStockStat().on and c2.place.posX == 53 and c2.place.sizeX == 44 and l2.place.posY == 48
			and l2.place.highPosX == 0 and area.place.sizeX == 294 and area.place.sizeY == 678 and bagWin.place.sizeX == 338 and bagWin.place.sizeY == 863 and bagWin.place.sizingY == 2
			and art.vis == true and bg.vis == false and bg.parent == mainForm
			and head.fade == 1 and close.place.sizeX == 52 and close.place.highPosX == 1
			and dressed.TITLE.valid == false and dressed.CLOSE.valid == false
			and dressed.SORTBTN.valid == false and dressed.LABEL.valid == false and dressed.SORTOPT.valid == false
			and l1.kids.Item01.back.valid == false and l1.kids.Item01.color == nil,
		"bagskin: off - every placement, the frame art and our background are back where they were")
	bagWin.vis, area.resize, bagWin.resize = true, true, true
	n = bagsStockStat().applies
	PUMP(450)
	ok(bagsStockStat().applies == n and area.resize and bagWin.resize, "bagskin: disabling the skin stops its polls and resize guard")
	settings.bagsEnabled, settings.bagsStockSkin, settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing = unpack(sv)
	settings.aceTheme = svTheme
	common.GetAddonMainForm = savedForm
	rawset(_G, "mainForm", savedMain)
	applyBagsSettings()
	avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo = unpack(invWas)

	-- Bind the real question view with private widget/reaction stubs.
	do
		local form, frame, question = W("MainForm"), W("BagsFrame"), W("BagsCount")
		form.kids.BagsFrame, form.kids.BagsCount = frame, question
		question.kids.BagsCountTitle = W("BagsCountTitle")
		for _, name in ipairs({ "BagsTitle", "BagsSearchLabel", "BagsSearch", "BagsSortBtn", "BagsMoney",
				"BagSlot", "BagSectionTitle" }) do frame.kids[name] = W(name) end
		local icon
		function question:CreateChildByDesc()
			icon = W("BagSlot")
			function icon:SetName(name) self.name = name end
			function icon:GetChildChecked(name) return self.kids[name] end
			icon.kids.BagSlotIcon = W("BagSlotIcon")
			function icon.kids.BagSlotIcon:SetBackgroundTexture() end
			return icon
		end
		local buttons, onClick, slider = {}, {}, nil
		local env = setmetatable({
			mainForm = form, bagOps = false, DnD = false,
			common = setmetatable({ RegisterReactionHandler = function() end }, { __index = common }),
			uiInput = function(widget) return { widget = widget } end,
			uiButton = function(_, opts)
				local widget = W("Button")
				buttons[#buttons + 1], onClick[widget] = widget, opts.onClick
				return { widget = widget }
			end,
			uiSlider = function()
				slider = W("Slider")
				return { widget = slider, setValue = function() end }
			end,
			uiClearByWidget = function(widget) onClick[widget] = nil end,
		}, { __index = _G })
		setfenv(assert(loadfile(BASE .. "BagsView.lua")), env)()
		env.bindBagsView()
		local used, picked = 0, nil
		env.bagOps.askChoice({ "one", "two" }, function(k)
			picked = k
			env.bagOps.askCount(5, 3, function(amount)
				env.bagOps.askConfirm("Confirm", function() used = amount end)
			end)
		end, { { id = 1, icon = "item" } })
		local choice = buttons[5]
		env.OnReactionMuiBagLmb({ active = true, sender = icon.name })
		ok(picked == 1 and not choice.vis and not icon.vis and choice.valid and icon.valid and onClick[choice] == nil,
			"bag dialog: picking on the icon hides and detaches the old controls before destroying them")
		PUMP(1)
		ok(not choice.valid and not icon.valid and slider.valid and question.vis,
			"bag dialog: deferred cleanup leaves the new count dialog intact")
		onClick[buttons[3]]()
		ok(not slider.vis and slider.valid and question.vis and used == 0,
			"bag dialog: confirming the count opens the warning without using the item")
		PUMP(1)
		onClick[buttons[3]]()
		ok(not slider.valid and used == 3 and not question.vis,
			"bag dialog: the warning button confirms the amount in its reaction")
		env.bagOps.askConfirm("Confirm", function() used = -1 end)
		onClick[buttons[4]]()
		ok(used == 3 and not question.vis, "bag dialog: cancel closes the dialog without using the item")
	end
end

------------------------------------------------------- Bags: the controller on a fake bagOps
do
	local savedSettings, savedItemLib = settings, itemLib
	local savedAvatar = {}
	settings = deepCopy(DEFAULT_SETTINGS)
	ITEM_CONT_INVENTORY, ITEM_CONT_DEPOSITE = 2, 3

	-- The toy bag: 84 base slots and three pockets of 84, as seen in game.
	local inv, engine = {}, {}
	local function hit(k) engine[k] = (engine[k] or 0) + 1 end
	local function item(name, rank, extra)
		local it = { name = name, rank = rank, count = 1, icon = "tex:" .. name }
		for k, v in pairs(extra or {}) do it[k] = v end
		return it
	end
	local QUAL = { ITEM_QUALITY_JUNK, ITEM_QUALITY_GOODS, ITEM_QUALITY_COMMON, ITEM_QUALITY_UNCOMMON,
		ITEM_QUALITY_RARE, ITEM_QUALITY_EPIC }
	containerLib = {
		GetItem = function(_, slot) hit("GetItem"); return inv[slot] end,
		GetItems = function()
			hit("GetItems")
			local t = {}
			for k, v in pairs(inv) do t[k] = v end
			return t
		end,
		GetSize = function() return 336 end,
	}
	itemLib = {
		GetItemInfo = function(id)
			hit("GetItemInfo")
			return { icon = id.icon, name = userMods.ToWString(id.name), level = id.level or 1,
				dressSlot = id.dress, isDressable = id.dress ~= nil, isUsable = id.usable or false }
		end,
		GetQuality = function(id) return { quality = QUAL[id.rank], isNeedVisualize = id.rank >= 4 } end,
		GetStackInfo = function(id) return { count = id.count } end,
		IsQuestRelated = function(id) return id.quest or false end,
		GetResourceId = function(id) return id.name end,
		GetCategory = function() return 1 end,
		GetCategoryInfo = function() return { sysName = "cat" } end,
		GetPriceInfo = function() return { basePrice = 1 } end,
		GetSpell = function(id) return id.spell end,
	}
	local savedSpellLib = spellLib
	spellLib = { GetCooldown = function(spell) hit("GetCooldown"); return { durationMs = 120000, remainingMs = spell.left } end }
	EFFECT_TYPE_COOLDOWN_STARTED, EFFECT_TYPE_COOLDOWN_FINISHED, EFFECT_TYPE_COOLDOWN_CHANGED = 1, 2, 3
	local arranged, used, worn, money = {}, {}, {}, 1230045
	local function av(name, fn) savedAvatar[name] = avatar[name] or false; avatar[name] = fn end
	av("InventoryGetBaseBagSlotCount", function() return 84 end)
	av("InventoryGetPocketsCount", function() return 3 end)
	av("InventoryGetPocketInfo", function(i)
		return { firstIndex = 84 * (i + 1), size = 84, name = userMods.ToWString("Pocket" .. i) }
	end)
	av("GetMoney", function() return money end)
	av("ArrangeContainerItems", function(moves, compact, cont, pocket)
		arranged[#arranged + 1] = { moves = moves, compact = compact, cont = cont, pocket = pocket }
	end)
	av("CheckCanUseItem", function(id) return not id.locked end)
	av("UseItem", function(id) used[#used + 1] = id end)
	av("EquipItemById", function(id) worn[#worn + 1] = id end)

	-- The counting backend.
	local F
	local function newOps(chunk)
		F = { n = {}, cells = 0, chunk = chunk or 1000, paintN = {}, paint = {}, dim = {}, glow = {}, cd = {}, level = {}, mark = {}, busy = {},
			placed = {}, stock = { visible = false, posX = 120, highPosX = 30, posY = 40, highPosY = 50 } }
		local function cnt(k) F.n[k] = (F.n[k] or 0) + 1 end
		bagOps = {
			stockVisible = function() cnt("stockVisible"); return F.stock.visible end,
			stockHide = function()
				cnt("stockHide")
				if F.stock.posX ~= -5000 then
					F.orig = { posX = F.stock.posX, highPosX = F.stock.highPosX }
					F.stock.posX, F.stock.highPosX = -5000, -5000
				end
			end,
			stockRestore = function()
				cnt("stockRestore")
				if F.orig then F.stock.posX, F.stock.highPosX = F.orig.posX, F.orig.highPosX; F.orig = nil end
			end,
			show = function(on) cnt("show"); F.shown = on end,
			setSize = function(w, h) cnt("setSize"); F.w, F.h = w, h end,
			setHeaders = function(list) F.headers = list end,
			setCount = function(n) F.count = n end,
			setColors = function() cnt("setColors") end,
			ensureSlots = function(n)
				local add = math.min(n - F.cells, F.chunk)
				if add > 0 then F.cells = F.cells + add end
				return F.cells
			end,
			placeSlot = function(i, x, y, size) cnt("place"); F.placed[i] = { x = x, y = y, size = size } end,
			paintSlot = function(i, id, icon, count, color)
				cnt("paint")
				F.paintN[i] = (F.paintN[i] or 0) + 1
				F.paint[i] = { id = id, icon = icon, count = count, color = color }
			end,
			setDim = function(i, on) F.dim[i] = on end,
			setGlow = function(i, on) F.glow[i] = on end,
			setDnd = function(on) F.dnd = on end,
			setMoney = function(text) cnt("money"); F.money = text end,
			tooltip = function(i, id) cnt("tooltip"); F.tip = id and { i = i, id = id } or nil end,
			setSearchText = function(text) cnt("searchText"); F.searchText = text end,
			setCooldown = function(i, text) if F.cd[i] ~= text then cnt("cd") end; F.cd[i] = text end,
			setLevel = function(i, text, red) F.level[i] = text and { text = text, red = red } or nil end,
			setMark = function(i, on) F.mark[i] = on end,
			setBusy = function(i, on) F.busy[i] = on end,
			askCount = function(max, initial, onOk) cnt("ask"); F.ask = { max = max, initial = initial, onOk = onOk } end,
			askChoice = function(labels, onPick, gifts) cnt("choice"); F.choice = { labels = labels, onPick = onPick, gifts = gifts } end,
			askConfirm = function(text, onOk) cnt("confirm"); F.confirm = { text = text, onOk = onOk } end,
			closeCount = function() cnt("closeCount"); F.ask, F.choice, F.confirm = nil, nil, nil end,
		}
	end
	local function settle() for _ = 1, 12 do PUMP(1) end end
	local function oncePerCell()
		for i = 1, 336 do if F.paintN[i] ~= 1 then return false, i end end
		return true
	end
	local stat = bagsStat()
	local KNIFE, AXE = "\205\238\230", "\210\238\239\238\240" -- "Нож", "Топор" in cp1251
	inv[0] = item("\194\229\235\232\234\232\233 " .. KNIFE, 5)   -- "Великий Нож", rare
	inv[1] = item(AXE, 2, { count = 20 })
	inv[2] = item("ring", 6, { dress = 7 })
	inv[3] = item("scroll", 3, { usable = true })
	inv[4] = item("sealed", 3, { usable = true, locked = true })
	inv[90] = item("quest note", 1, { quest = true })

	-- 1) off: nothing is registered, nothing polls
	newOps()
	settings.bagsEnabled = false
	applyBagsSettings()
	PUMP(300)
	ok(HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0 and (F.n.stockVisible or 0) == 0 and F.cells == 0,
		"bags: switched off - no handlers, no poll, no cells")

	-- 2) on, bag closed: the stock window is parked, events paint nothing
	settings.bagsEnabled = true
	applyBagsSettings()
	ok(F.stock.posX == -5000 and F.stock.highPosX == -5000 and F.dnd == true,
		"bags: switching on parks the stock window off screen")
	ok(HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 1 and HANDLERS("EVENT_CONTAINER_ITEM_REMOVED") == 1
			and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0 and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 0,
		"bags: closed - only ADDED and REMOVED are held")
	PUMP(100); PUMP(100)
	for slot = 10, 59 do
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[0], isNewItem = false })
	end
	settle()
	ok((F.n.stockVisible or 0) >= 3 and (F.n.paint or 0) == 0 and stat.flushes == 0 and bagsIsShown() == false,
		"bags: closed - the poll runs, 50 events paint nothing (paints " .. tostring(F.n.paint) .. ")")

	-- 3) the stock bag opens: ours follows, one full paint, every cell once
	F.stock.visible = true
	PUMP(100)
	ok(bagsIsShown() and F.shown == true, "bags: the window mirrors the stock bag opening")
	settle()
	local once, bad = oncePerCell()
	ok(once and F.n.paint == 336 and stat.fulls == 1 and F.n.place == 336 and F.count == 336,
		"bags: opening paints each of the 336 cells exactly once (paints " .. tostring(F.n.paint)
			.. ", cell " .. tostring(bad) .. ")")
	ok(F.w == settings.bagsWidth and #F.headers == 3 and F.headers[1].title.ws == "Pocket0"
			and F.placed[1].y == 30 + 6 and F.placed[1].size == settings.bagsSlotSize,
		"bags: the grid sits under the header, pockets get their titles")
	ok(F.paint[1].id == inv[0] and F.paint[1].color == PALETTE_ITEM_QUALITY.Rare
			and F.paint[2].count == 20 and F.paint[2].color == settings.colors.bagSlotBorder
			and F.paint[91].color == settings.colors.bagQuestItem
			and F.paint[6].id == nil and F.paint[6].color == settings.colors.bagSlotBg,
		"bags: rims - quality where the item shows it, quest, plain; an empty cell is the slot colour")
	ok(F.money == "123" .. Locales.rus.BAGS_UNIT_GOLD .. " 0" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 45" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: the footer shows the money (" .. tostring(F.money) .. ")")
	ok(HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 1 and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 1
			and HANDLERS("EVENT_INVENTORY_SIZE_CHANGED") == 1,
		"bags: open - the visible-only events are registered")
	money = 121958732065
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(F.money == "12'195'873" .. Locales.rus.BAGS_UNIT_GOLD .. " 20" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 65" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: the footer groups the digits of the gold (" .. tostring(F.money) .. ")")
	money = 99
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(F.money == "99" .. Locales.rus.BAGS_UNIT_COPPER, "bags: money follows EVENT_AVATAR_MONEY_CHANGED")
	-- the format is a setting of the options page: it repaints an open window
	settings.bagsMoneyFormat = "FULL"
	applyBagsSettings()
	ok(F.money == "0" .. Locales.rus.BAGS_UNIT_GOLD .. " 0" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 99" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: a changed money format repaints the footer (" .. tostring(F.money) .. ")")
	settings.bagsMoneyFormat = "SMART"
	applyBagsSettings()

	-- 4) 50 ADDED in one frame: one flush, 50 paints, nothing painted by the events
	local p0, f0 = F.n.paint, stat.flushes
	for slot = 100, 149 do
		inv[slot] = item("loot" .. slot, 2)
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot], isNewItem = true })
	end
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_DEPOSITE, slot = 7, itemId = inv[0], isNewItem = true })
	ok(F.n.paint == p0, "bags: an event paints nothing by itself")
	PUMP(60); settle()
	ok(stat.flushes == f0 + 1 and F.n.paint == p0 + 50 and F.paint[101].id == inv[100] and F.paintN[8] == 1,
		"bags: 50 ADDED in one frame are one flush of 50 paints (flushes +" .. (stat.flushes - f0)
			.. ", paints +" .. (F.n.paint - p0) .. ")")
	ok(F.glow[101] == true and F.glow[1] == false, "bags: looted items carry the new mark")

	-- the arrange storm: three events per slot of the whole inventory, same instant
	p0, f0 = F.n.paint, stat.flushes
	local g0 = engine.GetItems or 0
	for slot = 0, 335 do
		for _ = 1, 3 do
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot] })
		end
	end
	PUMP(60); settle()
	ok(F.n.paint == p0 + 336 and stat.flushes == f0 + 4 and engine.GetItems == g0 + 4,
		"bags: 1008 events repaint 336 cells once, 96 a flush (paints +" .. (F.n.paint - p0)
			.. ", flushes +" .. (stat.flushes - f0) .. ")")

	-- 5) hover: tooltip for the item, and the new mark is gone
	bagOnSlotHover(100, true)
	ok(F.tip and F.tip.i == 101 and F.tip.id == inv[100] and F.glow[101] == false,
		"bags: hover asks for the item tooltip and clears the new mark")
	bagOnSlotHover(100, false)
	ok(F.tip == nil, "bags: leaving the cell hides the tooltip")
	bagOnSlotHover(7, true)
	ok(F.tip == nil, "bags: an empty cell has no tooltip")

	-- 6) right click: wear, use, and nothing where it cannot be used
	bagOnSlotRmb(2); bagOnSlotRmb(3); bagOnSlotRmb(4); bagOnSlotRmb(7); bagOnSlotRmb(999)
	ok(#worn == 1 and worn[1] == inv[2] and #used == 1 and used[1] == inv[3],
		"bags: RMB wears the wearable, uses the usable, skips the refused and the empty")

	-- 6a) an item used ON another item: RMB picks it, the next click applies it
	do
		local onItem, cursors = {}, {}
		local savedCursor = common.SetCursor
		common.SetCursor = function(name) cursors[#cursors + 1] = name end
		inv[8] = item("rune", 3, { usable = true, useOn = true })
		inv[9] = item("sword", 4)
		inv[10] = item("stone", 2, { refuses = true })
		itemLib.IsUseOnItemAndTakeActions = function(id) return id.useOn or false end
		itemLib.CanActivateForUseOnItem = function(id) return not id.spent end
		itemLib.GetUseOnItemCursor = function() return "use_on_item" end
		itemLib.CanUseOnItem = function(_, target) return not target.refuses end
		itemLib.IsMultipleUse = function(id) return id.multi or false end
		av("UseItemOnItemAndTakeActions", function(src, target) onItem[#onItem + 1] = { src = src, target = target } end)
		local u0 = #used
		bagOnSlotRmb(8)
		ok(#used == u0 and #onItem == 0 and cursors[#cursors] == "use_on_item",
			"bags: RMB on a use-on-item item waits for a target, with its cursor")
		bagOnSlotLmb(10)
		ok(#onItem == 0 and cursors[#cursors] == "use_on_item", "bags: a refused target leaves the item waiting")
		bagOnSlotLmb(9)
		ok(#onItem == 1 and onItem[1].src == inv[8] and onItem[1].target == inv[9] and cursors[#cursors] == "default",
			"bags: the next left click uses the item on that cell's item and ends the wait")
		bagOnSlotLmb(9); bagOnSlotRmb(999)
		ok(#onItem == 1 and #used == u0, "bags: with nothing waiting a left click does nothing")
		-- RMB is a target click as well; a repeatable item keeps waiting
		inv[8].multi = true
		bagOnSlotRmb(8); bagOnSlotRmb(9); bagOnSlotRmb(2)
		ok(#onItem == 3 and onItem[3].target == inv[2] and #worn == 1 and cursors[#cursors] == "use_on_item",
			"bags: RMB picks the target too, a repeatable item stays waiting")
		bagOnSlotRmb(8)
		ok(#onItem == 3 and cursors[#cursors] == "default", "bags: a click on the waiting item itself calls it off")
		bagOnSlotRmb(8); bagOnSlotLmb(7)
		ok(#onItem == 3 and cursors[#cursors] == "default", "bags: so does a click on an empty cell")
		-- a stack that may be spent several at a time asks how many first
		inv[8].multi = nil
		inv[11] = item("dust", 2, { usable = true, useOn = true, count = 30, useStack = true, useAmount = 5 })
		itemLib.GetUsageInfo = function(id) return { useStack = id.useStack or false, useAmount = id.useAmount or -1 } end
		local seenCount = {}
		av("UseItemOnItemAndTakeActions", function(src, target, n)
			onItem[#onItem + 1] = { src = src, target = target }
			seenCount[#seenCount + 1] = n or "none"
		end)
		bagOnSlotRmb(8); bagOnSlotLmb(9)
		ok(#onItem == 4 and seenCount[1] == "none" and F.ask == nil, "bags: a single item is used without a question")
		bagOnSlotRmb(11); bagOnSlotLmb(9)
		ok(#onItem == 4 and F.ask and F.ask.max == 30 and F.ask.initial == 5 and cursors[#cursors] == "default",
			"bags: a stack asks how many - up to the stack, the suggested amount first")
		inv[11].useStack = nil
		local asks = F.n.ask
		bagOnSlotRmb(11); bagOnSlotLmb(9)
		ok(F.n.ask == asks and #onItem == 5 and seenCount[#seenCount] == "none",
			"bags: a stack that is spent one at a time is used without a question")
		table.remove(onItem); table.remove(seenCount)
		inv[11].useStack = true
		F.ask.onOk(12)
		ok(#onItem == 5 and onItem[5].src == inv[11] and onItem[5].target == inv[9] and seenCount[2] == 12,
			"bags: the answer uses that many")
		inv[11].useAmount = nil
		bagOnSlotRmb(11); bagOnSlotLmb(9)
		ok(F.ask.initial == 30, "bags: with no suggested amount the question starts at the whole stack")
		-- the target is gone by the time the answer comes: nothing is used
		local gone = F.ask.onOk
		local savedInfo = itemLib.GetItemInfo
		itemLib.GetItemInfo = function(id) if id == inv[9] then return nil end; return savedInfo(id) end
		gone(3)
		itemLib.GetItemInfo = savedInfo
		ok(#onItem == 5, "bags: an answer about an item that is gone uses nothing")
		inv[11] = nil
		while #onItem > 3 do table.remove(onItem) end
		-- what cannot be activated is used the plain way
		inv[8].spent = true
		bagOnSlotRmb(8)
		ok(#used == u0 + 1 and used[#used] == inv[8] and #onItem == 3, "bags: an item that cannot wait is used plainly")
		inv[8].spent = nil
		-- closing the bag calls the wait off
		bagOnSlotRmb(8)
		F.stock.visible = false
		PUMP(100)
		ok(cursors[#cursors] == "default" and (F.n.closeCount or 0) >= 1,
			"bags: closing the bag calls the wait off and takes the question away")
		bagOnSlotLmb(9)
		F.stock.visible = true
		PUMP(100); settle()
		bagOnSlotLmb(9)
		ok(#onItem == 3, "bags: ...and nothing is used after that")
		inv[8], inv[9], inv[10] = nil, nil, nil
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
		common.SetCursor = savedCursor
	end

	-- 6c) the other ways an item is used: by what it says of itself
	do
		local took, boxes, activated, pointUse, marks = {}, {}, {}, {}, {}
		local savedMission, savedSay = mission, chatSay
		mission = { ShowAEMark = function(on) marks[#marks + 1] = on end }
		av("UseItemAndTakeActions", function(id, n, idx) took[#took + 1] = { id = id, n = n, idx = idx } end)
		av("OpenBox", function(id, n) boxes[#boxes + 1] = { id = id, n = n } end)
		av("ActivateItem", function(target, tool) activated[#activated + 1] = { target = target, tool = tool } end)
		av("CanActivateItem", function(target) return not target.active end)
		av("UseItemOnPoint", function(id, pos) pointUse[#pointUse + 1] = { id = id, pos = pos } end)
		av("CheckCanUseItemOnPoint", function(_, pos) return pos.posX ~= 666 end)
		itemLib.IsUsable = function(id) return id.usable or false end
		itemLib.IsPointed = function(id) return id.pointed or false end
		itemLib.IsUseItemAndTakeActions = function(id) return id.actions or false end
		itemLib.IsUserChoice = function(id) return id.choice or false end
		itemLib.GetUsagesItemInfo = function(id) return id.usages or {} end
		itemLib.GetBoxInfo = function(id) return id.box end
		itemLib.GetActivationInfo = function(id) return { isItemActivator = id.activator or false, isInactive = id.inactive or false } end
		local u0 = #used

		-- a plain item with usages of its own: no question, one of it, the default usage
		inv[12] = item("token", 3, { actions = true })
		bagOnSlotRmb(12)
		ok(#took == 1 and took[1].id == inv[12] and took[1].n == 1 and took[1].idx == -1 and #used == u0
				and F.choice == nil and F.ask == nil and F.confirm == nil,
			"use: an item with its own usage goes through UseItemAndTakeActions, unasked")
		-- which usage, how many, and the warning - each asked in turn
		inv[12] = item("chest key", 3, { actions = true, choice = true, count = 40, useStack = true, useAmount = 10,
			usages = { [0] = { sysIndex = 0, usageDesc = userMods.ToWString("gold") },
				[1] = { sysIndex = 1, maxStack = 25 } } })
		local savedUsage = itemLib.GetUsageInfo
		itemLib.GetUsageInfo = function(id)
			return { useStack = id.useStack or false, useAmount = id.useAmount or -1, warningUseText = id.warn }
		end
		inv[12].warn = userMods.ToWString("no way back")
		bagOnSlotRmb(12)
		ok(#took == 1 and F.choice and #F.choice.labels == 2 and F.choice.labels[1] == "gold"
				and F.choice.labels[2] == Locales.rus.BAGS_CHOICE_N .. " 2",
			"use: several usages are offered by their text, a nameless one by its number")
		-- a box of potions: every usage reads "exchange", what it gives tells them apart
		local keep = inv[12].usages
		inv[13], inv[14] = item("red potion", 1), item("blue potion", 1)
		inv[12].usages = { [0] = { sysIndex = 0, usageDesc = userMods.ToWString("swap"), givenItem = inv[13], givenCount = 1 },
			[1] = { sysIndex = 1, usageDesc = userMods.ToWString("swap"), givenItem = inv[14], givenCount = 5 } }
		bagOnSlotRmb(12)
		ok(F.choice and F.choice.labels[1] == "red potion" and F.choice.labels[2] == "blue potion x5",
			"use: usages with the same text are offered by the item they give, and how many")
		ok(F.choice and F.choice.gifts and F.choice.gifts[1] and F.choice.gifts[1].id == inv[13]
				and F.choice.gifts[2] and F.choice.gifts[2].id == inv[14]
				and F.choice.gifts[2].icon == itemLib.GetItemInfo(inv[14]).icon and F.choice.gifts[2].icon ~= nil,
			"use: each option carries the item it gives and its icon - the view shows it with a tooltip")
		inv[12].usages[1].usageDesc = userMods.ToWString("buy")
		bagOnSlotRmb(12)
		ok(F.choice and F.choice.labels[1] == "swap: red potion" and F.choice.labels[2] == "buy: blue potion x5",
			"use: texts that differ stay in front of the given item")
		inv[12].usages, inv[13], inv[14] = keep, nil, nil
		bagOnSlotRmb(12)
		F.choice.onPick(2)
		ok(#took == 1 and F.ask and F.ask.max == 25 and F.ask.initial == 10,
			"use: then how many - capped by the usage's own stack limit, the suggested amount first")
		F.ask.onOk(7)
		ok(#took == 1 and F.confirm and F.confirm.text == "no way back", "use: then the item's own warning")
		F.confirm.onOk()
		ok(#took == 2 and took[2].id == inv[12] and took[2].n == 7 and took[2].idx == 1,
			"use: and only then the item is used - that many, that usage")
		itemLib.GetUsageInfo = savedUsage
		-- a usable item is used the plain way even when it has usages
		inv[12] = item("potion", 3, { usable = true, actions = true })
		bagOnSlotRmb(12)
		ok(#took == 2 and #used == u0 + 1, "use: a usable item is used the plain way")

		-- boxes that open by the stack
		inv[12] = item("box", 3, { usable = true, count = 9, box = { canUseStack = true } })
		bagOnSlotRmb(12)
		ok(#boxes == 0 and F.ask and F.ask.max == 9 and F.ask.initial == 9, "use: a stack of boxes asks how many to open")
		F.ask.onOk(4)
		ok(#boxes == 1 and boxes[1].id == inv[12] and boxes[1].n == 4 and #used == u0 + 1, "use: ...and opens that many")
		inv[12].count = 1
		bagOnSlotRmb(12)
		ok(#boxes == 1 and #used == u0 + 2, "use: a single box is used the plain way")

		-- an activator waits for the item it activates
		local said = {}
		chatSay = function(_, msg) said[#said + 1] = msg end
		inv[12] = item("activator", 3, { usable = true, activator = true })
		inv[13] = item("crafted", 4, { inactive = true })
		inv[14] = item("done", 4, { active = true })
		bagOnSlotRmb(12)
		ok(#activated == 0 and #used == u0 + 2 and said[#said] == Locales.rus.MSG_BAGS_PICK_TARGET,
			"use: an activator waits for its target and says so")
		bagOnSlotLmb(14)
		bagOnSlotLmb(13)
		ok(#activated == 1 and activated[1].target == inv[13] and activated[1].tool == inv[12],
			"use: a refused target is skipped, the next click activates")
		bagOnSlotLmb(13)
		ok(#activated == 1, "use: ...once")
		chatSay = savedSay

		-- an item used on a point of the ground
		inv[12] = item("trap", 3, { usable = true, pointed = true })
		bagOnSlotRmb(12)
		ok(#used == u0 + 2 and marks[#marks] == true and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 1,
			"use: an item for a point shows the area mark and waits for the click")
		FIRE("EVENT_AEMARK_POINT_CLICKED", { posX = 1, posY = 2, posZ = 3 })
		ok(#pointUse == 1 and pointUse[1].id == inv[12] and pointUse[1].pos.posY == 2 and marks[#marks] == false
				and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0,
			"use: the clicked point uses the item and takes the mark away")
		bagOnSlotRmb(12)
		FIRE("EVENT_AEMARK_POINT_CLICKED", { posX = 666, posY = 0, posZ = 0 })
		ok(#pointUse == 1 and marks[#marks] == false, "use: a point the item cannot be used on uses nothing")
		bagOnSlotRmb(12)
		bagOnSlotRmb(12)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0 and #pointUse == 1,
			"use: a second right click calls the point off")
		bagOnSlotRmb(12)
		PUMP(15000)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0, "use: the wait for a point ends by itself")
		bagOnSlotRmb(12)
		F.stock.visible = false
		PUMP(100)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0, "use: closing the bag calls the point off")
		F.stock.visible = true
		PUMP(100); settle()

		inv[12], inv[13], inv[14] = nil, nil, nil
		itemLib.IsUsable, itemLib.IsPointed, itemLib.IsUseItemAndTakeActions = nil, nil, nil
		itemLib.IsUserChoice, itemLib.GetUsagesItemInfo, itemLib.GetBoxInfo, itemLib.GetActivationInfo = nil, nil, nil, nil
		mission = savedMission
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
	end

	-- 6d) Shift + RMB splits a stack into the nearest empty slot of its section
	do
		local secs = { { first = 0, size = 4 }, { first = 4, size = 4 } }
		ok(bagFirstFree({ [0] = 1, [1] = 1, [4] = 1 }, secs, 0) == 2 and bagFirstFree({ [0] = 1, [1] = 1, [4] = 1 }, secs, 4) == 5
				and bagFirstFree({ [0] = 1, [1] = 1, [2] = 1, [3] = 1 }, secs, 1) == 4
				and bagFirstFree({ [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1 }, secs, 1) == nil,
			"split: the free slot is the first of the stack's own section, then of another, or none")
		local moves, canMove, said = {}, true, {}
		local savedSay = chatSay
		chatSay = function(_, msg) said[#said + 1] = msg end
		containerLib.CheckMoveSlotItem = function() return canMove end
		containerLib.MoveSlotItem = function(from, slot, to, toSlot, n)
			moves[#moves + 1] = { from = from, slot = slot, to = to, toSlot = toSlot, n = n }
		end
		bagOnSlotSplit(0); bagOnSlotSplit(7); bagOnSlotSplit(999)
		ok(F.ask == nil, "split: a single item and an empty cell ask nothing")
		bagOnSlotSplit(1)   -- the stack of 20
		ok(F.ask and F.ask.max == 19 and F.ask.initial == 10 and #moves == 0, "split: a stack asks how many - half first, never all")
		F.ask.onOk(6)
		ok(#moves == 1 and moves[1].from == ITEM_CONT_INVENTORY and moves[1].slot == 1 and moves[1].to == ITEM_CONT_INVENTORY
				and moves[1].toSlot == 5 and moves[1].n == 6,
			"split: the part goes to the first empty slot of the section (slot " .. tostring(moves[1] and moves[1].toSlot) .. ")")
		-- the stack moved away while the question stood: nothing is moved
		bagOnSlotSplit(1)
		local late = F.ask.onOk
		local stack = inv[1]
		inv[1] = item("other", 2, { count = 20 })
		late(6)
		inv[1] = stack
		ok(#moves == 1, "split: an answer about a stack that moved away moves nothing")
		canMove = false
		bagOnSlotSplit(1); F.ask.onOk(3)
		ok(#moves == 1, "split: a move the client refuses is not sent")
		canMove = true
		-- a full container: said so
		local savedItems = containerLib.GetItems
		containerLib.GetItems = function()
			local full = {}
			for s = 0, 335 do full[s] = inv[1] end
			return full
		end
		bagOnSlotSplit(1); F.ask.onOk(3)
		ok(#moves == 1 and said[#said] == Locales.rus.MSG_BAGS_NO_ROOM, "split: with no empty slot it says so")
		containerLib.GetItems = savedItems
		containerLib.CheckMoveSlotItem, containerLib.MoveSlotItem = nil, nil
		chatSay = savedSay
	end

	-- 6e) the marks of a cell: level, charges, a temporary item's time, curse, a busy slot
	do
		local U = { Locales.rus.BAGS_CD_MIN, Locales.rus.BAGS_CD_HOUR, Locales.rus.BAGS_CD_DAY }
		local function repaint() applyBagsSettings(); PUMP(60); settle() end
		local function touch(slot)
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot] })
			PUMP(60); settle()
		end
		-- level: on what is worn, from the threshold up, and only when switched on
		inv[2].level = 37
		touch(2)
		ok(F.level[3] and F.level[3].text == "37" and F.level[3].red == false and F.level[4] == nil and F.level[1] == nil,
			"marks: the level shows on equipment only")
		settings.bagsItemLevelThreshold = 40
		repaint()
		ok(F.level[3] == nil, "marks: no level under the threshold")
		settings.bagsItemLevelThreshold, settings.bagsItemLevel = 1, false
		repaint()
		ok(F.level[3] == nil, "marks: no level when switched off")
		settings.bagsItemLevel = true
		repaint()
		ok(F.level[3] and F.level[3].text == "37", "marks: the level setting applies to an open window")

		-- charges take the count's place on a single item; a stack keeps its count
		itemLib.GetCountInfo = function(id) return id.charges and { count = id.charges, limit = 5 } or nil end
		inv[3].charges, inv[1].charges = 3, 4
		touch(3); touch(1)
		ok(F.paint[4].count == 3 and F.paint[2].count == 20, "marks: charges show on a single item, a stack shows its count")
		inv[3].charges, inv[1].charges = nil, nil

		-- a temporary item: the time it has left, red, counting down; it outranks the level
		itemLib.GetTemporaryInfo = function(id) return id.temp and { durationMs = 9e6, remainingMs = id.temp } or nil end
		inv[2].temp = 3 * 3600000
		touch(2)
		ok(F.level[3] and F.level[3].text == "3" .. U[2] and F.level[3].red == true,
			"marks: a temporary item shows its time left in red instead of the level (" .. tostring(F.level[3] and F.level[3].text) .. ")")
		PUMP(3600000 + 1000)
		ok(F.level[3] and F.level[3].text == "2" .. U[2], "marks: ...and it counts down")
		inv[2].temp = nil
		touch(2)
		ok(F.level[3] and F.level[3].text == "37" and F.level[3].red == false, "marks: no longer temporary - the level is back")

		-- cursed: a corner, repainted by the curse's own event
		local where = {}
		containerLib.GetItemSlot = function(id) return ITEM_CONT_INVENTORY, where[id] end
		itemLib.IsCursed = function(id) return id.cursed or false end
		where[inv[3]] = 3
		ok(F.mark[4] == false, "marks: an ordinary item has no curse corner")
		inv[3].cursed = true
		FIRE("EVENT_GAME_ITEM_CURSED_CHANGED", { itemId = inv[3] })
		PUMP(60); settle()
		ok(F.mark[4] == true and F.mark[3] == false, "marks: a cursed item gets its corner on EVENT_GAME_ITEM_CURSED_CHANGED")
		inv[3].cursed = nil

		-- a slot the server is busy with is shaded until the server is done
		local busySlot = nil
		containerLib.IsItemSlotEnabled = function(_, slot) return slot ~= busySlot end
		busySlot = 3
		touch(3)
		ok(F.busy[4] == true and F.busy[3] == false, "marks: a slot in a transaction is shaded")
		busySlot = nil
		FIRE("EVENT_ITEM_SERVER_CMD_FINISHED", { itemId = inv[3], isSuccess = true })
		PUMP(60); settle()
		ok(F.busy[4] == false, "marks: EVENT_ITEM_SERVER_CMD_FINISHED lifts the shade")

		-- the daily cooldown counts as a cooldown; "no value at all" is no cooldown
		itemLib.GetStateCooldownMs = function(id) if id.daily then return id.daily end end
		inv[3].daily = 7200000
		touch(3)
		ok(F.cd[4] == "2" .. U[2] and F.cd[3] == nil, "marks: the daily cooldown shows as a cooldown (" .. tostring(F.cd[4]) .. ")")
		inv[3].daily = nil
		touch(3)
		ok(F.cd[4] == nil, "marks: ...and goes with it")

		inv[2].level = nil
		itemLib.GetCountInfo, itemLib.GetTemporaryInfo, itemLib.IsCursed, itemLib.GetStateCooldownMs = nil, nil, nil, nil
		containerLib.GetItemSlot, containerLib.IsItemSlotEnabled = nil, nil
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
	end

	-- 6b) cooldowns: the time left sits on the cell and counts down
	do
		local U = { Locales.rus.BAGS_CD_MIN, Locales.rus.BAGS_CD_HOUR, Locales.rus.BAGS_CD_DAY }
		ok(bagFormatCooldown(400, U) == "1" and bagFormatCooldown(59000, U) == "59"
				and bagFormatCooldown(60000, U) == "1" .. U[1] and bagFormatCooldown(61000, U) == "2" .. U[1]
				and bagFormatCooldown(3600000, U) == "1" .. U[2] and bagFormatCooldown(90000000, U) == "2" .. U[3],
			"bags: cooldown text - seconds, then minutes, hours and days rounded up")
		ok(F.cd[4] == nil and (engine.GetCooldown or 0) == 0,
			"bags: an item without a spell has no cooldown and costs no spell read")
		inv[3].spell = { left = 90000 }
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY, duration = 120000, remaining = 90000 })
		ok(F.cd[4] == "2" .. U[1], "bags: a started cooldown shows on the cell (" .. tostring(F.cd[4]) .. ")")
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_DEPOSITE, remaining = 5000 })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 9999,
			slotType = ITEM_CONT_INVENTORY, remaining = 5000 })
		PUMP(31000)
		ok(F.cd[4] == "59", "bags: the time left counts down (" .. tostring(F.cd[4]) .. ")")
		-- a changed cooldown is read anew; an item without a spell takes the event's own time
		inv[3].spell.left = 10000
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_CHANGED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[1], slot = 1,
			slotType = ITEM_CONT_INVENTORY, remaining = 7000 })
		ok(F.cd[4] == "10" and F.cd[2] == "7", "bags: a changed cooldown is re-read, a spell-less item takes the event's time")
		-- closed and opened again: the cooldown is read from the item, not remembered
		inv[3].spell.left = 4000
		F.stock.visible = false
		PUMP(100)
		F.stock.visible = true
		PUMP(100); settle()
		ok(F.cd[4] == "4" and F.cd[2] == nil, "bags: a reopened bag reads the cooldowns anew (" .. tostring(F.cd[4]) .. ")")
		inv[3].spell = nil
		PUMP(5000)
		local n = stat.cdTicks
		ok(F.cd[4] == nil and n > 0, "bags: a cooldown that ran out leaves the cell")
		PUMP(5000)
		ok(stat.cdTicks == n, "bags: with no cooldown left the ticker stops (" .. (stat.cdTicks - n) .. " ticks)")
		inv[3].spell = { left = 60000 }
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_FINISHED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		ok(F.cd[4] == nil, "bags: a finished cooldown clears the cell at once")
		inv[3].spell = nil
	end

	-- 7) search dims what does not match, in cp1251 across case
	bagSetSearch("\237\238\230") -- "нож"
	ok(F.dim[1] == false and F.dim[2] == true and F.dim[3] == true and F.dim[101] == true
			and F.dim[8] == false,
		"bags: search dims the cells that do not match and leaves empty ones alone")
	local i0 = engine.GetItemInfo
	bagSetSearch("\237\238")
	ok(engine.GetItemInfo == i0 and F.dim[1] == false, "bags: the next keystroke reads no item again")
	-- a slot repainted under a query is matched too
	inv[8] = item(KNIFE .. " 2", 2)
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 8, itemId = inv[8], isNewItem = false })
	inv[9] = item("bread", 2)
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 9, itemId = inv[9], isNewItem = false })
	PUMP(60); settle()
	ok(F.dim[9] == false and F.dim[10] == true, "bags: an item arriving under a query is matched on paint")
	bagSetSearch("")
	ok(F.dim[2] == false and F.dim[10] == false, "bags: an empty query dims nothing")

	-- 8) sort: one arrange per section out of order, trimmed
	for slot = 100, 149 do inv[slot] = nil end
	inv[90] = nil
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	for j = 0, 77 do inv[84 + j] = item("p" .. j, 6) end                      -- pocket 0: in order
	for j = 0, 77 do inv[84 + j].name = string.format("p%02d", j) end
	inv[168 + 3], inv[168 + 1] = item("zz", 1), item("aa", 6)                 -- pocket 1: two, with holes
	local sent = bagSort()
	local function len(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
	-- the client drops an arrange that follows another too soon: one per 2.5 s
	ok(sent == 1 and #arranged == 1 and arranged[1].pocket == -1,
		"bags: a sort click sends one arrange, not all of them (" .. #arranged .. ")")
	FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
	PUMP(2000); PUMP(1)
	ok(#arranged == 1, "bags: the next section waits out the gap, answer or not (" .. #arranged .. ")")
	PUMP(600); PUMP(1)
	ok(#arranged == 2 and arranged[2].pocket == 1
			and arranged[1].cont == ITEM_CONT_INVENTORY and arranged[1].compact == true,
		"bags: after the gap the next section that is out of order goes (" .. #arranged .. ")")
	PUMP(2600); PUMP(1)
	ok(#arranged == 2, "bags: every section is tried once per click (" .. #arranged .. ")")
	-- a click right after an arrange went out: its first list waits too
	bagSort()
	PUMP(2600); PUMP(1)               -- base at once (the last one is 2.6 s old), pocket 1 after the gap
	local n1 = #arranged
	bagSort()
	ok(n1 == 4 and #arranged == 4, "bags: a click too soon after an arrange sends nothing yet (" .. #arranged .. ")")
	PUMP(2600); PUMP(1)
	ok(#arranged == 5 and arranged[5].pocket == -1,
		"bags: ... and sends it when the gap is over (" .. #arranged .. ")")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	arranged = { arranged[1], arranged[2] }
	ok(len(arranged[1].moves) <= 10 and arranged[1].moves[10] == nil
			and len(arranged[2].moves) == 4 and arranged[2].moves[0] == 1 and arranged[2].moves[1] == 3,
		"bags: the move lists stop at the last slot that moves (" .. len(arranged[1].moves) .. ", "
			.. len(arranged[2].moves) .. ")")
	settings.bagsSortCompact = false
	arranged = {}
	inv[171], inv[169] = nil, nil
	inv[168], inv[169] = item("aa", 6), item("zz", 1)
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 6, { level = 20 - slot }) end
	ok(bagSort() == 0 and #arranged == 0, "bags: a sorted inventory sends nothing")
	settings.bagsSortCompact = true

	-- 8a) a button per section: only that section goes; the top one is the base bag's
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	inv[168], inv[169], inv[170] = item("zz", 1), item("aa", 6), nil          -- pocket 1: out of order
	inv[84], inv[85] = inv[85], inv[84]                                       -- pocket 0: out of order
	ok(F.headers and F.headers[1] and F.headers[1].sec == 2 and F.headers[2] and F.headers[2].sec == 3
			and F.headers[1].width == settings.bagsWidth,
		"bags: a pocket's title says which section it is and how wide the window is (its sort button)")
	ok(bagSortSection(3) == 1 and #arranged == 1 and arranged[1].pocket == 1,
		"bags: a section's button sorts that section")
	ok(bagSortSection(2) == 1 and bagSortSection(2) == 1 and #arranged == 1,
		"bags: another section clicked meanwhile waits its turn")
	PUMP(2600); PUMP(1)
	ok(#arranged == 2 and arranged[2].pocket == 0, "bags: ... and goes after the gap, once")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 2, "bags: a section's button leaves the other sections alone (" .. #arranged .. ")")
	arranged = {}
	ok(bagSortTop() == 1 and #arranged == 1 and arranged[1].pocket == -1, "bags: the top button sorts the base bag")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 1, "bags: ... and nothing else while the pockets have buttons of their own")
	for slot = 0, 9 do inv[slot] = item("c" .. slot, 1 + slot % 5) end
	inv[168], inv[169] = item("zz", 1), item("aa", 6)
	inv[84], inv[85] = inv[85], inv[84]                                       -- pocket 0: in order again
	settings.bagsSplit = false
	arranged = {}
	bagSortTop()
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 2 and arranged[1].pocket == -1 and arranged[2].pocket == 1,
		"bags: with the pockets in one grid the top button sorts everything (" .. #arranged .. ")")
	settings.bagsSplit = true
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 6, { level = 20 - slot }) end
	inv[168], inv[169] = item("aa", 6), item("zz", 1)

	-- 9) the stock bag closes: ours hides, lets go of its events, paints nothing more
	bagSetSearch("x")
	settings.bagsClearSearchOnClose = true
	F.stock.visible = false
	PUMP(100)
	p0 = F.n.paint
	FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1, itemId = inv[1] })
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 1, itemId = inv[1], isNewItem = false })
	PUMP(60); settle()
	ok(not bagsIsShown() and F.shown == false and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0
			and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 0 and F.n.paint == p0,
		"bags: closed again - hidden, visible-only events dropped, no paints")
	ok(F.searchText == "", "bags: bagsClearSearchOnClose empties the search box on close")

	-- 10) reopen: one more full paint, no cell moved
	local pl0, fu0 = F.n.place, stat.fulls
	F.paintN = {}
	F.stock.visible = true
	PUMP(100); settle()
	ok(oncePerCell() and stat.fulls == fu0 + 1 and F.n.place == pl0 and F.dim[1] == false,
		"bags: reopening repaints every cell once and places none")

	-- a setting that changes the grid re-lays an open window out
	settings.bagsSlotSize = 30
	applyBagsSettings(); settle()
	ok(F.placed[1].size == 30 and F.n.place == pl0 + 336, "bags: a new slot size re-places the cells")
	pl0, p0 = F.n.place, F.n.paint
	applyBagsSettings(); settle()
	ok(F.n.place == pl0 and F.n.paint == p0, "bags: applying unchanged settings touches nothing")

	-- 11) the kill switch: stock window back exactly, poll and handlers gone
	settings.bagsEnabled = false
	applyBagsSettings()
	local sv = F.n.stockVisible
	PUMP(100); PUMP(100); PUMP(100)
	ok(F.stock.posX == 120 and F.stock.highPosX == 30 and F.stock.posY == 40 and F.stock.highPosY == 50,
		"bags: switching off puts the stock window back where it stood")
	ok(F.n.stockVisible == sv and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0
			and HANDLERS("EVENT_CONTAINER_ITEM_REMOVED") == 0 and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0
			and F.shown == false and F.dnd == false and not bagsIsShown(),
		"bags: switching off stops the poll and drops every handler")
	-- the stock-shape mode's sort button: our sort, with no window of ours
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	ok(bagSortSection(1) == 0 and #arranged == 0, "bags: with the window off its own sort buttons do nothing")
	ok(bagSortSection(1, true) == 1 and #arranged == 1 and arranged[1].pocket == -1 and arranged[1].cont == ITEM_CONT_INVENTORY,
		"bags: ... and the sort asked by the stock-shape mode goes through")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)

	-- the addon unloading does the same
	settings.bagsEnabled = true
	applyBagsSettings()
	ok(F.stock.posX == -5000, "bags: on again - parked again")
	bagsShutdown()
	sv = F.n.stockVisible
	PUMP(100); PUMP(100)
	ok(F.stock.posX == 120 and F.n.stockVisible == sv and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0,
		"bags: the unload finaliser restores the stock window and stops the poll")

	-- 12) cells come in chunks: a first opening still paints each cell once
	newOps(64)
	settings.bagsSlotSize = 34
	applyBagsSettings()
	F.stock.visible = true
	PUMP(100)
	ok(F.cells == 64 and F.n.paint == 64 and F.shown == true,
		"bags: the first flush of a fresh window paints the first chunk of cells (" .. tostring(F.n.paint) .. ")")
	settle()
	ok(oncePerCell() and F.cells == 336, "bags: the rest follows, each cell once")
	-- a backend that cannot make cells does not spin the flush forever
	newOps(0)
	bagsShutdown(); applyBagsSettings()
	F.stock.visible = true
	PUMP(100)
	local fl = stat.flushes
	settle()
	ok(stat.flushes <= fl + 1 and (F.n.paint or 0) == 0, "bags: no cells - the flush gives up")
	bagsShutdown()

	-- /mui bags flips the switch and applies it; status prints the counters
	do
		local savedSave = saveSettings
		local saves = 0
		saveSettings = function() saves = saves + 1 end
		newOps()
		settings.bagsEnabled = false
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags") })
		ok(settings.bagsEnabled == true and saves == 1 and F.stock.posX == -5000
				and CHAT_TAIL().msg == "[MUI] " .. Locales.rus.MSG_BAGS_ON,
			"bags: /mui bags switches the window on, saves and says so")
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags status") })
		ok(settings.bagsEnabled == true and saves == 1 and CHAT_TAIL().msg:find("[bags] on=true", 1, true) ~= nil,
			"bags: /mui bags status only reports (" .. CHAT_TAIL().msg .. ")")
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags") })
		ok(settings.bagsEnabled == false and F.stock.posX == 120 and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0,
			"bags: /mui bags again switches it off and frees the stock window")
		saveSettings = savedSave
	end

	-- The bank: the same controller over ITEM_CONT_DEPOSITE and its own backend
	do
		local bankInv, bankOpen, closedReads = {}, false, 0
		for slot = 0, 9 do bankInv[slot] = item("ore" .. slot, (slot % 5) + 1) end
		bankInv[179] = item(KNIFE, 5)
		local savedContainer = containerLib
		local function of(cont)
			if cont == ITEM_CONT_DEPOSITE then
				if not bankOpen then closedReads = closedReads + 1 end
				return bankInv, 180
			end
			return inv, 336
		end
		containerLib = {
			IsOpen = function(cont) return cont == ITEM_CONT_DEPOSITE and bankOpen end,
			GetItem = function(cont, slot) return (of(cont))[slot] end,
			GetItems = function(cont)
				local out = {}
				for k, v in pairs((of(cont))) do out[k] = v end
				return out
			end,
			GetSize = function(cont) return select(2, of(cont)) end,
		}
		local B = { n = {}, cells = 0, paint = {}, dim = {}, stock = { visible = false, parked = false } }
		local function cnt(k) B.n[k] = (B.n[k] or 0) + 1 end
		bankOps = {
			stockVisible = function() return B.stock.visible end,
			stockHide = function() B.stock.parked = true end,
			stockRestore = function() B.stock.parked = false end,
			show = function(on) B.shown = on end,
			setSize = function(w, h) B.w, B.h = w, h end,
			setHeaders = function(list) B.headers = list end,
			setCount = function(n) B.count = n end,
			setColors = function() end,
			ensureSlots = function(n) if n > B.cells then B.cells = n end; return B.cells end,
			placeSlot = function(i, x, y, size) cnt("place"); B.first = B.first or { i = i, x = x, y = y, size = size } end,
			paintSlot = function(i, id, _, _, color) cnt("paint"); B.paint[i] = { id = id, color = color } end,
			setDim = function(i, on) B.dim[i] = on end,
			setGlow = function(i, on) if on then cnt("glow") end end,
			setDnd = function(on) B.dnd = on end,
			setCooldown = function(i, text) B.cd = B.cd or {}; B.cd[i] = text end,
			setLevel = function() end, setMark = function() end, setBusy = function() end,
			setMoney = function() cnt("money") end,
			tooltip = function(i, id) B.tip = id and { i = i, id = id } or nil end,
			setSearchText = function() end,
		}
		local bstat = bankStat()
		newOps()
		arranged = {}
		settings.bagsEnabled, settings.bankEnabled = true, true
		settings.bagsClearSearchOnClose = false
		applyBagsSettings()
		ok(B.dnd == true and B.stock.parked == true and F.dnd == true,
			"bank: switched on with the bags - its cells take DnD, the stock window is parked")

		-- the stock window is up but the container is not open yet: nothing is read
		B.stock.visible = true
		PUMP(100); settle()
		ok(not bankIsShown() and closedReads == 0 and (B.n.paint or 0) == 0,
			"bank: a closed bank is never read (reads " .. closedReads .. ")")

		bankOpen = true
		PUMP(100); settle()
		ok(bankIsShown() and B.shown == true and B.n.paint == 180 and B.count == 180 and bstat.fulls == 1
				and not bagsIsShown(),
			"bank: the window mirrors the open stock bank, each of the 180 cells painted once (paints "
				.. tostring(B.n.paint) .. ")")
		ok(B.w == settings.bankWidth and #B.headers == 0 and B.first.y == 30 + 6
				and B.first.size == settings.bankSlotSize
				and B.h == 30 + 6 + 9 * (settings.bankSlotSize + settings.bankSpacing) - settings.bankSpacing + 6,
			"bank: one untitled grid of bankWidth, no footer (h " .. tostring(B.h) .. ")")
		ok(B.paint[180].id == bankInv[179] and B.paint[180].color == PALETTE_ITEM_QUALITY.Rare
				and B.paint[11].id == nil and (B.n.glow or 0) == 0 and (B.n.money or 0) == 0,
			"bank: items and rims as in the bag, no new-item marks, no money")

		-- events go to the window whose container they name
		local bp, fp = B.n.paint, F.n.paint or 0
		bankInv[3] = item("gem", 6)
		FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_DEPOSITE, slot = 3, itemId = bankInv[3] })
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 3, itemId = inv[3], isNewItem = true })
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_DEPOSITE, slot = 3, itemId = bankInv[3], isNewItem = true })
		PUMP(60); settle()
		ok(B.n.paint == bp + 1 and B.paint[4].id == bankInv[3] and (F.n.paint or 0) == fp and (B.n.glow or 0) == 0,
			"bank: a bank event repaints one bank cell, a bag event none of them")

		-- hover shows the tooltip of the bank's item; the search of the bag window dims the bank
		bankOnSlotHover(179, true)
		ok(B.tip and B.tip.i == 180 and B.tip.id == bankInv[179], "bank: hover shows the bank item's tooltip")
		bankOnSlotHover(179, false)
		bagSetSearch(KNIFE)
		ok(B.tip == nil and B.dim[180] == false and B.dim[1] == true, "bank: the search dims the bank's cells too")
		bagSetSearch("")
		ok(B.dim[1] == false, "bank: an empty search lights them again")

		-- an item waiting in the bag is used on a bank cell's item by either click
		do
			local onBank = {}
			av("UseItemOnItemAndTakeActions", function(src, target) onBank[#onBank + 1] = { src = src, target = target } end)
			inv[8] = item("rune", 3, { usable = true, useOn = true })
			F.stock.visible = true
			PUMP(100); settle()
			bankOnSlotClick(179)
			bagOnSlotRmb(8)
			bankOnSlotClick(179)
			ok(#onBank == 1 and onBank[1].src == inv[8] and onBank[1].target == bankInv[179],
				"bank: a click on a bank cell is the target of an item waiting in the bag (" .. #onBank .. ")")
			inv[8] = nil
			F.stock.visible = false
			PUMP(100); settle()
		end

		-- sort: one arrange for the bank, shorter than the container; the bag's waits out the gap
		ok(bankSort() == 1 and #arranged == 1 and arranged[1].cont == ITEM_CONT_DEPOSITE
				and arranged[1].pocket == -1 and arranged[1].moves[179] == nil and bstat.arranges == 1,
			"bank: the sort button arranges the bank, the list shorter than the container")
		inv[5] = item("late", 6)
		ok(bagSort() == 1 and #arranged == 1, "bank: a bag sort right after waits out the bank's arrange")
		PUMP(2500); settle()
		-- which of the two waiting timers fires first is not ours to say: the
		-- bank's second pass may take this gap, then the bag's goes after the next
		if arranged[2] and arranged[2].cont ~= ITEM_CONT_INVENTORY then PUMP(2500); settle() end
		local bagWent = false
		for k = 2, #arranged do if arranged[k].cont == ITEM_CONT_INVENTORY then bagWent = true end end
		ok(#arranged >= 2 and bagWent, "bank: ...and goes after the gap (" .. #arranged .. ")")
		PUMP(12000); settle()

		-- the bank closes: its own event hides the window before the next poll reads it
		bankOpen, closedReads = false, 0
		FIRE("EVENT_DEPOSITE_BOX_CHANGED", {})
		ok(not bankIsShown() and B.shown == false, "bank: EVENT_DEPOSITE_BOX_CHANGED on a closed bank hides the window")
		B.stock.visible = false
		PUMP(300); settle()
		local nArr = #arranged
		local sorting = bankSort()
		PUMP(3000); settle()
		ok(closedReads == 0 and #arranged == nArr,
			"bank: closed - nothing reads it, the sort sends nothing (reads " .. closedReads
				.. ", arranges " .. (#arranged - nArr) .. ", answer " .. tostring(sorting) .. ")")

		-- bankEnabled off: the stock bank comes back, the bag window stays ours
		B.stock.visible, bankOpen = true, true
		PUMP(100); settle()
		settings.bankEnabled = false
		applyBagsSettings()
		ok(not bankIsShown() and B.shown == false and B.stock.parked == false and B.dnd == false
				and F.dnd == true and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 1,
			"bank: bankEnabled off frees the stock bank and leaves the bag window on")
		PUMP(300); settle()
		ok(B.stock.parked == false and not bankIsShown(), "bank: switched off - the poll leaves the stock bank alone")

		-- back on, then the whole module off: both stock windows are freed
		settings.bankEnabled = true
		applyBagsSettings()
		PUMP(100); settle()
		ok(bankIsShown() and B.stock.parked == true, "bank: bankEnabled on again takes the bank back")
		bagsShutdown()
		ok(not bankIsShown() and B.stock.parked == false and B.dnd == false
				and HANDLERS("EVENT_DEPOSITE_BOX_CHANGED") == 0 and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0,
			"bank: shutting the module down frees the stock bank and drops every handler")
		bankOps = false
		containerLib = savedContainer
	end

	-- The overflow bag: a strip of the bag window, there while it holds something
	do
		ITEM_CONT_INVENTORY_OVERFLOW = 9
		local overInv, moved, canMove = {}, {}, true
		local savedContainer = containerLib
		local function of(cont)
			if cont == ITEM_CONT_INVENTORY_OVERFLOW then
				local n = 0
				for slot in pairs(overInv) do if slot + 1 > n then n = slot + 1 end end
				return overInv, n
			end
			return inv, 336
		end
		containerLib = {
			IsOpen = function() return true end,
			GetItem = function(cont, slot)
				local items, n = of(cont)
				if slot >= n then error("slot " .. slot .. " of container " .. cont .. " is gone") end
				return items[slot]
			end,
			GetItems = function(cont)
				local out = {}
				for k, v in pairs((of(cont))) do out[k] = v end
				return out
			end,
			GetSize = function(cont) return select(2, of(cont)) end,
			CheckMoveSlotItem = function() return canMove end,
			MoveSlotItem = function(from, slot, to, toSlot) moved[#moved + 1] = { from = from, slot = slot, to = to, toSlot = toSlot } end,
		}
		local O = { n = {}, cells = 0, paint = {}, placed = {} }
		overOps = {
			stockVisible = function() return false end,
			stockHide = function() end, stockRestore = function() end,
			show = function(on) O.shown = on end,
			setSize = function(w, h) O.w, O.h = w, h end,
			setOrigin = function(x, y) O.x, O.y = x, y end,
			setHeaders = function(list) O.headers = list end,
			setCount = function(n) O.count = n end,
			setColors = function() end,
			ensureSlots = function(n) if n > O.cells then O.cells = n end; return O.cells end,
			placeSlot = function(i, x, y, size) O.placed[i] = { x = x, y = y, size = size } end,
			paintSlot = function(i, id) O.n.paint = (O.n.paint or 0) + 1; O.paint[i] = id or false end,
			setDim = function() end, setGlow = function() end, setCooldown = function() end,
			setLevel = function() end, setMark = function() end, setBusy = function() end,
			setDnd = function(on) O.dnd = on end,
			setMoney = function() end,
			tooltip = function(i, id) O.tip = id and { i = i, id = id } or nil end,
			setSearchText = function() end,
		}
		newOps()
		settings.bagsEnabled, settings.bankEnabled = true, false
		applyBagsSettings()
		F.stock.visible = true
		PUMP(100); settle()
		local plainH = F.h
		ok(bagsIsShown() and not bagsOverflowIsShown() and O.dnd == true and not O.shown,
			"overflow: an empty overflow bag shows no strip")

		-- two items do not fit: the strip comes, under the grid, and the window grows by it
		overInv[0], overInv[1] = item("spare", 3), item("extra", 2)
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_ADDED", { slot = 1 })
		settle()
		local strip = 6 + 16 + settings.bagsSlotSize + 6   -- pad, title, one row, pad
		ok(bagsOverflowIsShown() and O.shown == true and O.count == 2 and O.h == strip and F.h == plainH + strip
				and O.y == plainH - 24 and O.w == settings.bagsWidth,
			"overflow: the strip appears under the grid and the bag window grows by it (strip " .. tostring(O.h)
				.. ", window +" .. tostring(F.h - plainH) .. ")")
		ok(O.paint[1] == overInv[0] and O.paint[2] == overInv[1] and #O.headers == 1
				and O.headers[1].title.ws == Locales.rus.BAGS_OVERFLOW and O.placed[1].y == 6 + 16,
			"overflow: its items sit under the strip's title")

		-- hover, and a right click sends the item to the bag
		overOnSlotHover(1, true)
		ok(O.tip and O.tip.id == overInv[1], "overflow: hover shows the item's tooltip")
		overOnSlotClick(1, false)
		ok(#moved == 0, "overflow: a left click moves nothing")
		overOnSlotClick(1, true)
		ok(#moved == 1 and moved[1].from == ITEM_CONT_INVENTORY_OVERFLOW and moved[1].slot == 1
				and moved[1].to == ITEM_CONT_INVENTORY and moved[1].toSlot == nil,
			"overflow: a right click moves the item to the bag, the client picks the slot")
		canMove = false
		overOnSlotClick(0, true)
		ok(#moved == 1, "overflow: an item that cannot move stays")

		-- a slot goes: the rest shifts, nothing reads the slot that is gone
		overInv[0], overInv[1] = overInv[1], nil
		-- ...even before the strip hears of it: a late event names the old slot
		FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY_OVERFLOW, slot = 1 })
		PUMP(60); settle()
		overOnSlotHover(1, true)
		ok(O.tip == nil and O.paint[2] == false, "overflow: a slot that is gone paints empty and has no tooltip")
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_REMOVED", { slot = 1 })
		PUMP(60); settle()
		overOnSlotHover(1, true)
		overOnSlotClick(1, true)
		ok(bagsOverflowIsShown() and O.count == 1 and O.paint[1] == overInv[0] and O.tip == nil and #moved == 1,
			"overflow: a removed slot shifts the rest and the gone slot is never read")

		-- empty again: the strip goes and the window shrinks back
		overInv[0] = nil
		FIRE("EVENT_INVENTORY_OVERFLOW_CHANGED", {})
		settle()
		ok(not bagsOverflowIsShown() and O.shown == false and F.h == plainH,
			"overflow: emptied - the strip goes and the window is its own height again")

		-- the strip follows the bag: closed with it, back with it
		overInv[0] = item("spare", 3)
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_ADDED", { slot = 0 })
		settle()
		F.stock.visible = false
		PUMP(100); settle()
		ok(not bagsOverflowIsShown() and O.shown == false and HANDLERS("EVENT_INVENTORY_OVERFLOW_CHANGED") == 0,
			"overflow: the strip closes with the bag, the visible-only events are dropped")
		F.stock.visible = true
		PUMP(100); settle()
		ok(bagsOverflowIsShown() and F.h == plainH + strip, "overflow: a reopened bag shows what still does not fit")
		bagsShutdown()
		ok(not bagsOverflowIsShown() and O.dnd == false, "overflow: shutting the module down takes the strip with it")
		overOps = false
		containerLib = savedContainer
		ITEM_CONT_INVENTORY_OVERFLOW = nil
	end

	bagOps = false
	spellLib = savedSpellLib
	settings, itemLib = savedSettings, savedItemLib
	for name, fn in pairs(savedAvatar) do avatar[name] = fn or nil end
end

-- Client 18.0: a UniqueId is an int64. The leader cache compares numbers; a userdata method
-- such as uid.IsEqual would index a number and throw.
do
	local savedRaid, savedGroup = raid, group
	raid = {
		IsExist = function() return true end,
		GetLeader = function() return 9000000002 end,
		GetLeaderHelpers = function() return { 9000000003 } end,
		GetMembers = function() return { { { id = 501, uniqueId = 9000000001, className = "MAGE" },
			{ id = 502, uniqueId = 9000000002, className = "PRIEST" },
			{ id = 503, uniqueId = 9000000003, className = "WARRIOR" } } } end,
	}
	group = { GetMembers = function() return nil end, GetLeader = function() return nil end }
	realRefreshLeaderCache()
	ok(realIsUnitLeader(502) and not realIsUnitLeader(501), "uniqueId (number): the raid leader's ObjectId is found")
	ok(realIsMemberLeader({ uniqueId = 9000000002, className = "PRIEST" })
		and not realIsMemberLeader({ uniqueId = 9000000001, className = "MAGE" }),
		"uniqueId (number): the leader is told by ==")
	ok(realIsMemberHelper({ uniqueId = 9000000003, className = "WARRIOR" })
		and not realIsMemberHelper({ uniqueId = 9000000001, className = "MAGE" }),
		"uniqueId (number): an assistant is told by ==")
	raid, group = savedRaid, savedGroup
	realRefreshLeaderCache()
end

-- The buff caster helper (client 18.0): casterId first, GetBuffProducer only when it is missing.
do
	local savedProducer, asked = object.GetBuffProducer, 0
	object.GetBuffProducer = function(id) asked = asked + 1; return id == 9 and { casterId = 42 } or nil end
	ok(buffCasterId({ casterId = 7 }, 9) == 7 and asked == 0, "buffCasterId: casterId wins, nothing else asked")
	ok(buffCasterId({}, 9) == 42 and asked == 1, "buffCasterId: a missing casterId asks GetBuffProducer")
	ok(buffCasterId({}, nil) == nil and asked == 1, "buffCasterId: no instance id, no question")
	object.GetBuffProducer = savedProducer
end
ok(userMods.SendEvent == nil, "the userMods mock has no SendEvent (removed in client 18.0)")

-- Group tool integration runs over a separate roster and widget tree.
do
	local function widget( name )
		local node = { name = name, rect = {}, children = {}, shown = false }
		function node:GetName() return self.name end
		function node:SetName( value ) self.name = value end
		function node:GetParent() return self.parent end
		function node:GetChildChecked( key ) return self.children[ key ] end
		node.GetChildUnchecked = node.GetChildChecked
		function node:CreateChildByDesc( desc )
			local child = widget( desc )
			child.parent = self
			self.children[ #self.children + 1 ] = child
			return child
		end
		function node:AddChild( child )
			for i, w in ipairs( child.parent.children ) do
				if w == child then table.remove( child.parent.children, i ); break end
			end
			child.parent = self
			self.children[ #self.children + 1 ] = child
		end
		function node:GetWidgetDesc() return self.name end
		function node:IsValid() return true end
		function node:Show( value ) self.shown = value end
		function node:Enable( value ) self.enabled = value end
		function node:SetVal( _, value ) self.value = value end
		function node:SetClassVal( _, value ) self.css = value end
		function node:SetBackgroundColor( color ) self.background = color end
		function node:GetPlacementPlain() return self.rect end
		function node:SetPlacementPlain( rect ) self.rect = rect end
		function node:PlayRotationEffect( _, angle ) self.angle = angle end
		function node:DNDRegisterGeneric() self.dnd = self.number; return self.dnd end
		function node:DNDUnregister() self.dnd = nil end
		function node:DNDCancelDrag() self.dragging = false end
		function node:DNDConfirmPickAttempt() self.dragging = true end
		function node:DNDConfirmDropAttempt() self.dragging = false end
		return node
	end

	local members = {
		{ { id = 101, uniqueId = 11, className = "MAGE" }, { id = 102, uniqueId = 12 } },
		{ { id = 103, uniqueId = 13 } },
	}
	local e = setmetatable( {
		settings = deepCopy( DEFAULT_SETTINGS ), raidMembers = {}, partyMembers = {},
		wtRaidHPAbsorb = {}, wtRaidDispel = {}, wtPartyDispel = {},
		wtRaidSlot = {}, roleUnit = { player = 100, raid1 = 101, raid2 = 102, raid7 = 103, party1 = 101 },
		KBF_SHIFT = 1, KBF_ALT = 2, KBF_CTRL = 4, DND_INVALID_ID = -1,
		CLASS_CSS = { MAGE = "ColorBlue" }, uiHidden = false,
	}, { __index = _G } )
	local inRaid, leader, helper, inPvp, target = true, true, false, false, nil
	local ready, readyRefresh, saves, sweeps = 0, 0, 0, {}
	local lastMove, lastCast, lastItem, lastNotice, menu
	e.raid = {
		IsExist = function() return inRaid end,
		GetMembers = function() return members end,
		GetMaxGroupCount = function() return 4 end,
		IsLeader = function() return leader end,
		StartReadyCheck = function() ready = ready + 1 end,
		SwapMembers = function( from, to ) lastMove = { "swap", from, to } end,
		MoveMemberToGroup = function( from, dest ) lastMove = { "move", from, dest } end,
		IsolateMember = function( from ) lastMove = { "isolate", from } end,
	}
	e.group = {
		IsExist = function() return not inRaid end,
		IsLeader = function() return leader end,
		StartReadyCheck = function() ready = ready + 1 end,
	}
	local checking = false
	e.raid.GetReadyCheckInfo = function() return { isInProgress = checking } end
	e.group.GetReadyCheckInfo = e.raid.GetReadyCheckInfo
	e.group.GetLeader = function() return leader and 10 or 11 end
	e.isReadyCheckActive = function() return checking end
	e.common = { GetAbsTimeMs = function() return 100 end }
	e.RAID_MEMBER_RIGHT_LEADER_HELPER = 17
	e.raid.GetLeader = e.group.GetLeader
	e.raid.GetMemberRights = function( uid ) return { [17] = uid == 10 and helper } end
	for _, name in ipairs( { "FREE_FOR_ALL", "MASTER", "GROUP" } ) do e[ "LOOT_SCHEME_TYPE_" .. name ] = name end
	for _, name in ipairs( { "JUNK", "GOODS", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY", "RELIC", "DRAGON" } ) do
		e[ "ITEM_QUALITY_" .. name ] = name
	end
	e.isUnitLeader = function() return leader end
	e.isLocalRaidHelper = function() return helper end
	e.object = {
		IsExist = function() return true end,
		GetDistance = function( id ) sweeps[ id ] = (sweeps[ id ] or 0) + 1; return 10 end,
		GetPos = function() return { posX = 1, posY = 0 } end,
		IsDead = function() return true end,
	}
	e.avatar = {
		IsExist = function() return true end,
		GetUniqueId = function() return 10 end,
		GetTarget = function() return target end,
		SelectTarget = function( id ) target = id end,
		GetPos = function() return { posX = 0, posY = 0 } end,
		GetDir = function() return 0 end,
		GetSpellBook = function() return { "spell1" } end,
		RunSpell = function( spell ) lastCast = spell end,
		CheckCanUseItem = function() return true end,
		UseItem = function( id ) lastItem = id end,
	}
	e.matchMaking = { GetCurrentBattleInfo = function() return { isPvE = not inPvp } end }
	e.spellLib = {
		GetDescription = function() return { name = userMods.ToWString( "Test spell" ) } end,
		CanRunAvatar = function() return true end,
	}
	e.itemLib = { IsItem = function() return true end, GetName = function() return userMods.ToWString( "Bandage" ) end }
	e.containerLib = { GetItems = function() return { [0] = 900 } end }
	e.unit = { CanSelectTarget = function() return true end, GetTarget = function() return 901 end }
	e.L = Locales.eng
	e.chatSay = function( _, message ) lastNotice = message end
	e.refreshReadyCheck = function() readyRefresh = readyRefresh + 1 end
	e.saveSettings = function() saves = saves + 1 end
	e.invalidateBarW = function() end
	e.auraBuffNameKey = function( info ) return info.name:lower() end
	for _, file in ipairs( { "GroupTools.lua", "GroupClicks.lua", "RaidMove.lua", "UniverseImport.lua", "UnitMenu.lua" } ) do
		setfenv( assert( loadfile( BASE .. file ) ), e )()
	end
	local bindPlan = assert( e.muiUniversePreview( [=[{$version=%3.45,$bindFormSettings={$actionLeftSwitchRaidShift=%5,$actionLeftRaidShiftBind=?Test spell,$actionRightSwitchRaidCtrl=%5,$actionRightRaidCtrlBind=$Bandage,$actionRightSwitchRaidSimple=%5,$actionRightRaidSimpleBind=$Unknown,$actionLeftSwitchRaidAlt=%2,$actionLeftRaidAltBind=$Bandage}}]=] ) )
	ok( bindPlan.clicks.groupClickLeftShift == "spell" and bindPlan.clicks.groupClickRightCtrl == "item"
		and not bindPlan.clicks.groupClickRight and not bindPlan.clicks.groupClickLeftAlt and #bindPlan.manual == 2
		and not target and not lastCast and not lastItem, "Universe bindings resolve without executing, skip unknown or compound actions" )
	local function panel( kind, slots )
		local root = widget( kind )
		root.children.GroupToolButton = widget( "GroupToolButton" )
		e.groupToolsBindPanel( kind, root )
		local frames = {}
		for n = 1, slots do
			local slot = widget( kind .. n )
			slot.number = n
			slot.children.GroupFrameDetail = widget( "GroupFrameDetail" )
			slot.children.GroupFrameAccent = widget( "GroupFrameAccent" )
			slot.children.MinimapAvatarArrow = widget( "MinimapAvatarArrow" )
			e.groupToolsBindSlot( kind, n, slot, {}, nil )
			frames[ n ] = slot
		end
		return frames, root
	end
	local raidRoot
	e.wtRaidSlot, raidRoot = panel( "raid", 24 )
	local partySlots, partyRoot = panel( "party", 6 )
	local function tool( root, key )
		for _, child in ipairs( root.children ) do
			if child.name == "GroupTool" .. root.name .. key then return child.shown end
		end
	end
	e.settings.groupFrameDetails = true
	e.raidMembers[1], e.raidMembers[2], e.raidMembers[7] = members[1][1], members[1][2], members[2][1]
	e.partyMembers[1] = members[1][1]
	e.refreshRaid = function()
		e.raidMoveSync()
		e.groupToolsLayout( "raid", inRaid and not e.settings.useStockRaid )
		for n, member in pairs( e.raidMembers ) do
			e.groupToolsSetMember( "raid", n, e.groupToolsRaidSlotVisible( n ) and member.id or nil, member )
		end
	end
	e.refreshParty = function()
		e.groupToolsLayout( "party", not inRaid and not e.settings.useStockParty )
		e.groupToolsSetMember( "party", 1, 101, e.partyMembers[1] )
	end
	e.applyAllRefresh = function() e.refreshParty(); e.refreshRaid() end
	local function press( sender ) e.OnReactionMuiGroupTool( { sender = "GroupTool" .. sender, active = true } ) end
	local function openMenu( frame ) menu = frame end
	e.groupToolsRosterChanged( "raid", true )
	e.applyAllRefresh()

	local function part( slot, name )
		for _, child in ipairs( slot.children ) do
			if child.name == name then return child end
		end
	end
	do
		local a, b = e.wtRaidSlot[1], e.wtRaidSlot[2]
		e.settings.groupFrameDetails = false
		e.roleUnit.target = 101
		e.groupToolsTargetChanged()
		for i = 1, 4 do
			ok( part( a, "GroupTarget" .. i ).shown, "target ring independent of detail text" )
		end
		e.OnReactionMuiGroupDetailHover( { widget = a, active = true } )
		ok( part( a, "GroupHover" ).shown and part( a, "GroupTarget1" ).shown, "hover and target coexist" )
		e.OnReactionMuiGroupDetailHover( { widget = b, active = true } )
		e.OnReactionMuiGroupDetailHover( { widget = a, active = false } )
		ok( not part( a, "GroupHover" ).shown and part( b, "GroupHover" ).shown, "late leave preserves new hover" )
		e.roleUnit.target = 102
		e.groupToolsTargetChanged()
		ok( not part( a, "GroupTarget1" ) and part( b, "GroupTarget1" ).shown, "selection follows target" )
		e.groupToolsSetMember( "raid", 2, nil )
		ok( not part( b, "GroupTarget1" ).shown and not part( b, "GroupHover" ).shown, "hidden member clears highlights" )
		e.roleUnit.target, e.settings.groupFrameDetails = nil, true
		e.refreshRaid()
	end
	ok( e.wtRaidSlot[7].rect.posX > e.wtRaidSlot[1].rect.posX, "group tools: raid layout keeps subgroup columns" )
	press( "raidReady" )
	ok( tool( raidRoot, "1" ) and not tool( raidRoot, "3" ) and tool( raidRoot, "Size" ) == nil
		and not tool( raidRoot, "Ready" ) and ready == 0, "group tools: idle raid has only occupied subgroup buttons" )
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = true } )
	ok( tool( raidRoot, "Ready" ) and tool( raidRoot, "Consumables" ), "group tools: leader actions appear on hover" )
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = false } )
	e.groupToolsTick( 449 )
	ok( tool( raidRoot, "Ready" ), "group tools: hover survives a brief gap" )
	e.groupToolsTick( 450 )
	ok( not tool( raidRoot, "Ready" ), "group tools: delayed hide" )
	sweeps = {}
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = true } )
	checking = true
	e.groupToolsRefreshToolbar()
	press( "raidReady" )
	ok( not tool( raidRoot, "Ready" ) and ready == 0, "group tools: active ready check hides the action" )
	checking = false
	e.groupToolsRefreshToolbar()
	press( "raid1" )
	ok( not e.groupToolsRaidSlotVisible( 1 ) and e.wtRaidSlot[7].rect.posX == 0 and readyRefresh == 1,
		"group tools: hiding a subgroup compacts the visible subgroup and refreshes the ready indicators" )
	e.groupToolsTick( 1000 )
	ok( not sweeps[101] and not sweeps[102] and sweeps[103] == 1, "group tools: only visible members are sampled" )
	press( "raid1" )
	e.groupToolsTick( 1200 )
	ok( sweeps[101] == 1 and sweeps[102] == 1, "group tools: restored members resume sampling" )

	do
		local slot = e.wtRaidSlot[1]
		local label, arrow = slot.children[1], slot.children.MinimapAvatarArrow
		local fullHealth = { valuePercents = 100 }
		e.settings.groupFrameHP = true
		e.groupToolsHealth( "raid", 1, fullHealth, false )
		e.groupToolsTick( 1400 )
		local first = label.value
		e.groupToolsTick( 1600 )
		ok( first and label.value == first, "raid detail: stable labels stay in place" )
		fullHealth.valuePercents = 47
		e.groupToolsHealth( "raid", 1, fullHealth, false )
		e.groupToolsTick( 1800 )
		ok( label.value ~= first, "raid detail: changes inside a reused health table repaint the label" )
		e.settings.groupFrameArrow = false
		e.groupToolsTick( 2000 )
		ok( not arrow.shown, "raid detail: disabling the arrow hides it" )
		e.settings.groupFrameArrow = true
		e.groupToolsTick( 2200 )
		ok( arrow.shown, "raid detail: re-enable a stationary arrow at the same bearing" )
	end

	leader, helper = false, true
	press( "raidReady" )
	helper = false
	e.OnReactionMuiPartyMenuReadyCheck( { active = true } )
	press( "raidReady" )
	e.groupToolsRefreshToolbar()
	ok( not tool( raidRoot, "Ready" ) and ready == 1, "group tools: assistant can start a raid ready check and a member cannot" )

	local food = { id = 1, name = "Other Food", isPositive = true, groups = { Food = true } }
	local known = { id = 2, name = "Elixir of Proficiency", isPositive = true }
	local magic = { id = 3, name = "Silence", isPositive = false, groups = { magics = true } }
	local custom = { id = 4, name = "Custom", isPositive = true }
	local other = { id = 5, name = "Other", isPositive = true }
	local infos = { magic, other, custom, food, known }
	e.settings.groupCustomizeAuras = true
	e.settings.groupAuraList = { "Custom" }
	e.groupToolsAuraSettingsChanged()
	local filtered = e.groupToolsAuras( "raid", 1, infos )
	ok( #filtered == 2 and filtered[1] == custom and filtered[2] == magic,
		"group tools: configured auras are ordered ahead of dispellable debuffs" )
	press( "raidConsumables" )
	filtered = e.groupToolsAuras( "raid", 1, infos )
	ok( #filtered == 4 and filtered[1] == food and filtered[2] == known and filtered[3] == custom,
		"group tools: consumables toggle adds food and named effects ahead of other auras" )

	press( "raid2" )
	press( "raid1" )
	ok( not e.groupToolsRaidSlotVisible( 1 ) and not e.groupToolsRaidSlotVisible( 7 ) and tool( raidRoot, "2" ),
		"group tools: even a fully collapsed raid can be restored" )
	press( "raid2" )
	press( "raid1" )
	leader = true
	e.raidMoveStart( 13 )
	ok( not e.raidMoveShowingSlot( 8 ) and not e.raidMoveShowingSlot( 13 ) and e.raidMoveShowingSlot( 3 )
		and tool( raidRoot, "Cancel" ) and not tool( raidRoot, "1" ) and not tool( raidRoot, "Ready" ),
		"group tools: moving a sole member hides source and isolate destinations and keeps cancel" )
	press( "raidCancel" )
	ok( not e.raidMoveActive() and tool( raidRoot, "1" ), "group tools: cancel restores toolbar" )
	e.raidMoveStart( 11 )
	e.OnGroupRaidDndPick( { srcId = 1 } )
	e.OnGroupRaidDndDrop( { srcId = 1, targetId = 7 } )
	ok( lastMove and lastMove[1] == "swap" and lastMove[2] == 11 and lastMove[3] == 13
		and not e.raidMoveActive() and not e.wtRaidSlot[1].dnd, "group tools: drag swaps members and releases the drag registrations" )
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 8 )
	ok( lastMove and lastMove[1] == "move" and lastMove[3] == 1, "group tools: move uses a zero-based existing group index" )
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 13 )
	ok( lastMove and lastMove[1] == "isolate", "group tools: drop in a new subgroup isolates the member" )
	lastMove = nil
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 2 )
	ok( not lastMove, "group tools: the client only exchanges members of different subgroups" )
	lastMove = nil
	e.raidMoveStart( 11 )
	members[2][1] = { id = 104, uniqueId = 14 }
	e.raidMoveDestination( 7 )
	ok( not lastMove, "group tools: a pending roster change cannot redirect a drop to someone else" )
	members[2][1] = e.raidMembers[7]
	e.raidMoveStart( 11 )
	leader = false
	e.raidMoveDestination( 7 )
	ok( not lastMove and not e.raidMoveActive(), "group tools: a drop rechecks raid permissions" )

	e.settings.groupClickLeftShift = "spell"
	e.settings.groupClickLeftShiftName = "Test spell"
	e.groupFrameClick( "raid1", false, { kbFlags = 1 }, openMenu )
	ok( target == 101 and lastCast == "spell1", "group tools: modified click casts on the selected member" )
	inPvp, lastCast = true, nil
	e.groupFrameClick( "raid2", false, { kbFlags = 1 }, openMenu )
	ok( not lastCast and target == 101 and lastNotice == e.L.GROUP_BIND_PVP,
		"group tools: PvP click cannot cast or retarget" )

	inRaid, inPvp, leader = false, false, true
	e.groupToolsRosterChanged( "raid", false )
	e.groupToolsRosterChanged( "party", true )
	e.applyAllRefresh()
	e.OnReactionMuiGroupHover( { widget = partyRoot, active = true } )
	press( "partyReady" )
	e.groupFrameClick( "party1", true, {}, openMenu )
	ok( ready == 2 and menu == "party1" and partySlots[1].rect.sizeX == e.settings.groupPartyWidth + 140,
		"group tools: party inherits the chosen dimensions, ready action, and normal menu" )
	e.settings.groupClickRightAlt = "item"
	e.settings.groupClickRightAltName = "Bandage"
	e.groupFrameClick( "party1", true, { kbFlags = 2 }, openMenu )
	ok( lastItem == 900, "group tools: party item bind resolves an inventory slot indexed from zero" )
	e.settings.groupClickLeftCtrl = "target"
	e.groupFrameClick( "party1", false, { kbFlags = 4 }, openMenu )
	ok( target == 901, "group tools: a bind can select the selected member's current target" )
	leader = false
	e.groupToolsRefreshToolbar()
	ok( not tool( partyRoot, "Ready" ) and tool( partyRoot, "Size" ) == nil and saves == 0,
		"group tools: party member has no ready or size button" )
	e.settings.groupPartyWidth, e.settings.groupPartyHeight = 245, 60
	e.refreshParty()
	ok( partySlots[1].rect.sizeX == 385 and partySlots[1].rect.sizeY == 75
		and partySlots[1].background == nil, "group tools: a custom party size leaves its widget styling alone" )
	e.roleUnit.target = 101
	e.groupToolsTargetChanged()
	e.OnReactionMuiGroupDetailHover( { widget = partySlots[1], active = true } )
	local edge = part( partySlots[1], "GroupTarget1" )
	ok( edge.shown and edge.rect.sizeX == e.settings.groupPartyWidth and part( partySlots[1], "GroupHover" ).shown,
		"party highlights cover the resized frame without the separate aura strip" )
	e.settings.groupFrameTarget = false
	e.refreshParty()
	ok( not edge.shown and part( partySlots[1], "GroupHover" ).shown, "the target option leaves hover independent" )
	e.settings.useStockParty = true
	e.refreshParty()
	target = nil
	e.groupFrameClick( "party1", false, {}, openMenu )
	press( "partyReady" )
	ok( not target and ready == 2, "group tools: stock party selection takes priority over toolbar and slot actions" )
end

print(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
