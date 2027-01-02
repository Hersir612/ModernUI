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
ADDON_STATE_LOADED, ADDON_STATE_NOT_LOADED = 3, 1
local _stockLoaded = { Raid = true, Minimap = true, ContextOvertip = true, Castbar = true, Buffs = true, TargetSelection = true, Plates = true }
local function pekey(e, id) return tostring(e) .. "|" .. tostring(id) end

function Global(name, value) _G[name] = value end

_reactions = {}
function REACT(name, params) local fn = _reactions[name]; if fn then fn(params or {}) end; return fn ~= nil end

common = {
	GetLocalization = function() return "rus" end,
	GetAbsTimeMs = function() return _absms end,
	GetAddonMainForm = function() return nil end,
	GetStateManagedAddons = function()
		local list = {}
		for name, loaded in pairs(_stockLoaded) do
			list[#list+1] = {name=name, state=loaded and ADDON_STATE_LOADED or ADDON_STATE_NOT_LOADED}
		end
		return list
	end,
	StateLoadManagedAddon = function(name) assert(not _stockLoaded[name]); _stockLoaded[name] = true end,
	StateUnloadManagedAddon = function(name) assert(_stockLoaded[name]); _stockLoaded[name] = false end,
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
avatar = { GetVariableInfo = function() end, GetWarriorDamagePoolInfo = function() end,
	GetId = function() return 42 end, IsExist = function() return true end,
	GetShardLevelCap = function() return 1 end, GetTarget = function() return __targetId end,
	GetActiveBuild = function() return 0 end, GetBuildsUnlockedCount = function() return 2 end }
object = { GetName = function() return { ws = "Tester" } end, IsExist = function(id) return id ~= nil end,
	IsDead = function() return false end, GetHealthInfo = function() return { value = 100, limit = 100 } end,
	IsPlayer = function() return true end,             -- replaces deprecated unit.IsPlayer
	IsUnit = function() return true end, IsPet = function() return false end,
	GetBuffProducer = function() return nil end }      -- caster fallback when BuffInfo.casterId is nil
unit = { GetPlayerShardName = function() return { ws = "Realm" } end,
	GetClass = function() return { className = "MAGE", manaType = 1 } end,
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

load(BASE .. "Core/Engine.lua")
load(BASE .. "Core/Lifecycle.lua") -- AceAddon shell: E + modules (Phase D)
load(BASE .. "Shared/AceWin.lua")
load(BASE .. "Core/State.lua")
load(BASE .. "Diagnostics/Perf.lua")
load(BASE .. "Shared/Formatting.lua")
load(BASE .. "Locales.lua")
load(BASE .. "Locales/rus.lua")
load(BASE .. "Locales/eng.lua")
load(BASE .. "Core/UnitEvents.lua")
load(BASE .. "Shared/UnitInfo.lua")
-- the real leader cache and member tests, before the stubs below replace the cache refresh
local realRefreshLeaderCache, realIsMemberLeader, realIsMemberHelper, realIsUnitLeader =
	E.Units.RefreshLeaderCache, E.Units.IsMemberLeader, E.Units.IsMemberHelper, E.Units.IsUnitLeader
load(BASE .. "Shared/Bars.lua")      -- pure helpers only at file scope (colour/number/text)
load(BASE .. "Shared/Roster.lua")
load(BASE .. "Shared/Cast.lua")
load(BASE .. "Modules/Nameplates/Decorations.lua")
load(BASE .. "Modules/Nameplates/Auras.lua")
load(BASE .. "Modules/Nameplates/Rules.lua")
load(BASE .. "Modules/Nameplates/Scene.lua")
load(BASE .. "Modules/Nameplates/Layout.lua")
load(BASE .. "Modules/Nameplates/Cast.lua")
load(BASE .. "Modules/Nameplates/Pool.lua")
load(BASE .. "Modules/Nameplates/Marks.lua")
load(BASE .. "Modules/Nameplates/Selection.lua")
load(BASE .. "Modules/Nameplates/Text.lua")
load(BASE .. "Modules/Nameplates/Preview.lua")
load(BASE .. "Modules/Nameplates/Health.lua")
load(BASE .. "Modules/Nameplates/Controller.lua")
load(BASE .. "Diagnostics/Nameplates.lua") -- widget work behind npOps; tests install a fake
load(BASE .. "Modules/Bags/BagsModel.lua")  -- pure: layout, sort, search, money, new marks
load(BASE .. "Shared/Colors.lua")    -- stock colour tables (the bag rims read the quality one)
load(BASE .. "Modules/Bags/Bags.lua")       -- the bag window controller; widgets behind bagOps
load(BASE .. "Modules/Bags/Sorting.lua")
load(BASE .. "Modules/Bags/BagsStock.lua")  -- the stock bag window in our shape; the stock tree is faked in the test
load(BASE .. "Modules/Minimap/MinimapStock.lua") -- the stock minimap in our shape; the stock tree is faked in the test
load(BASE .. "Config/ClassPanels.lua")
load(BASE .. "Config/Defaults.lua")
load(BASE .. "Config/Migrations.lua")
load(BASE .. "Config/Database.lua")
load(BASE .. "Config/Profiles.lua")
load(BASE .. "Config/BuildProfiles.lua")
load(BASE .. "Config/Import.lua")
load(BASE .. "Config/ProfileShare.lua")
load(BASE .. "Config/Options/Controls.lua")
load(BASE .. "Config/Options/Actions.lua")
load(BASE .. "Diagnostics/Commands.lua")
load(BASE .. "Config/Options/Schema.lua")
load(BASE .. "Config/Options/ClassPanels.lua")
load(BASE .. "Config/Options/Dialog.lua") -- registers /mui through AceConsole at file scope
local applyConfiguredRefresh = E.Config.ApplyAllRefresh
load(BASE .. "Modules/Stock/ClassPanels.lua")
load(BASE .. "Modules/Stock/Stock.lua")
load(BASE .. "Diagnostics/Diagnostics.lua")
load(BASE .. "Core/Scheduler.lua")
load(BASE .. "Shared/UnitBindings.lua")
load(BASE .. "Modules/Player/Lifecycle.lua")
load(BASE .. "Modules/Target/Lifecycle.lua")
load(BASE .. "Modules/AuraBars/Lifecycle.lua")
load(BASE .. "Modules/Interface/Lifecycle.lua")
load(BASE .. "Modules/Group/Group.lua")
load(BASE .. "Modules/Minimap/Lifecycle.lua")
load(BASE .. "Modules/DataBars/Lifecycle.lua")
load(BASE .. "Modules/ClassBar/Resources.lua")
load(BASE .. "Modules/ClassBar/Lifecycle.lua")
load(BASE .. "Modules/Nameplates/Lifecycle.lua")
load(BASE .. "Modules/Inspect/Lifecycle.lua")
load(BASE .. "Modules/Bags/Lifecycle.lua")
load(BASE .. "Modules/Interface/Interface.lua")
E.Config:RegisterCommand()
load(BASE .. "Init.lua")       -- safe headless: Init() aborts on mainForm == nil

-- Globals owned by the widget-bound modules the harness deliberately does not
-- load (Minimap, Party, Raid, CastIcon, …). Core's module Setup() calls a few of
-- them unconditionally, and the AceAddon lifecycle drains on the first event any
-- section FIREs — so they must exist before the very first FIRE, not just inside
-- the Phase D block. Sections that assert on call order overwrite them locally.
E.ClassBar.RefreshBardBuffs = function() end
E.ClassBar.RefreshClassBar = function() end
E.Target.RefreshPet = function() end
E.Target.RefreshToT = function() end
E.AuraBars.ResizeAuraBars = function() end
E.AuraBars.AuraBarsSettingsChanged = function() end
E.AuraBars.RefreshPlayerAuraBars = function() end
E.AuraBars.RefreshTargetAuraBars = function() end
E.DataBars.RebindDataBars = function() end
E.Fixators.RefreshFixatorAnchors = function() end
E.Player.RefreshPlayer       = function() end
E.Target.RefreshTarget       = function() end
E.Units.RefreshLeaderCache  = function() end
E.Group.RecomputePartyRoles = function() end
E.Group.RefreshParty        = function() end
E.Group.RecomputeRaidRoles  = function() end
E.Group.RefreshRaid         = function() end
E.Minimap.RecomputeMinimapZone = function() end
E.Minimap.RefreshMinimap      = function() end
E.Stock.EnforceStockPlates  = function() end
E.Cast.CastIconRebuild     = function() end
E.Fixators.Setup    = function() end
E.Fixators.IsEditing = function() return false end
E.Config.IsInstallWizardOpen = function() return false end
E.Config.IsAuraListEditorOpen = function() return false end

--------------------------------------------------------------- assertions
local inject = dofile("tests/fixtures/modules.lua")
local doubles = inject(_G, E)
local pass, fail = 0, 0
local function ok(cond, msg)
	if cond then pass = pass + 1 else fail = fail + 1; print("  FAIL: " .. msg) end
end

local function delayRef() return _delayedRef end

assert(loadfile("tests/unit/core.lua"))(ok)
assert(loadfile("tests/unit/scheduler.lua"))(ok, BASE)
assert(loadfile("tests/integration/events.lua"))(ok)
assert(loadfile("tests/integration/profiles.lua"))(ok, _stockLoaded)
assert(loadfile("tests/integration/lifecycle.lua"))(ok)
assert(loadfile("tests/integration/build_profiles.lua"))(ok)
assert(loadfile("tests/integration/options.lua"))(ok, delayRef, applyConfiguredRefresh)
assert(loadfile("tests/unit/formatting.lua"))(ok)
assert(loadfile("tests/integration/nameplates.lua"))(ok)
assert(loadfile("tests/integration/settings.lua"))(ok, BASE, load, doubles)
assert(loadfile("tests/integration/unit_events.lua"))(ok)
assert(loadfile("tests/integration/minimap.lua"))(ok, BASE, load, doubles)
assert(loadfile("tests/integration/unit_frames.lua"))(ok, BASE, load, doubles)
assert(loadfile("tests/unit/aura_rows.lua"))(ok, BASE)
assert(loadfile("tests/integration/portrait.lua"))(ok, BASE, load)
assert(loadfile("tests/integration/inspect.lua"))(ok, BASE, load)
assert(loadfile("tests/integration/windows.lua"))(ok, BASE, load, doubles)
assert(loadfile("tests/unit/docs.lua"))(ok, _chat)
assert(loadfile("tests/integration/perf.lua"))(ok)
assert(loadfile("tests/integration/stock_settings.lua"))(ok)
assert(loadfile("tests/integration/stock_map.lua"))(ok)
assert(loadfile("tests/unit/bags_model.lua"))(ok)
assert(loadfile("tests/integration/stock_bags.lua"))(ok, BASE, inject)
assert(loadfile("tests/integration/bags.lua"))(ok)
assert(loadfile("tests/unit/roster.lua"))(ok, realRefreshLeaderCache, realIsMemberLeader, realIsMemberHelper, realIsUnitLeader)
assert(loadfile("tests/integration/group_tools.lua"))(ok, BASE, inject)

print(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
