--------------------------------------------------------------------------------
-- oUF-Allods :: Castbar element (port of oUF elements/castbar.lua)
--
-- Widget: self.Castbar — a Bar adapter. Optional sub-widgets on the element:
--   .Text - Text adapter for the spell name
--   .Time - Text adapter for remaining seconds ("2.4")
--
-- Player casts arrive via EVENT_ACTION_PROGRESS_START/UPDATE/FREEZE/FINISH
-- (no unit id — the stream is avatar-only); other units' via
-- EVENT_MOB_ACTION_PROGRESS_START/FREEZE/FINISH with params.id. Both carry
-- duration and progress in MILLISECONDS (progress = already elapsed). Engine
-- realities (verified against official docs + Universe/MBM):
-- * cast events are NOT personal-event filterable and only arrive for the
--   avatar's target / nearby mobs — the shared per-mob snapshot below lets a
--   frame acquiring a unit mid-cast bootstrap (the ModernUI Cast.lua pattern);
-- * MOB_..._UPDATE is not in the official API (registered defensively, may
--   never fire) and mob FREEZE is broken server-side per Universe's notes —
--   the duration+grace auto-expiry below compensates for both and for
--   dropped FINISH (documented glitch).
--
-- Options:
--   .frozenColor / .castColor - colors (default oUF.colors.frozen / .cast)
--   .tickInterval             - fallback fill period in seconds (default 0.05)
--   .useResizeEffect          - false forces the per-frame fill even when the
--                               engine effect API is available (default true).
--                               When active, the fill is ONE PlayResizeEffect
--                               call (engine-animated, zero per-frame Lua) and
--                               the ticker only drives Time text + expiry.
--                               Set bar.noEffects for ALIGN_BOTH/SIZING_*
--                               fills, where the engine effect does not work.
--
-- Hooks: element:PostCastStart(cast), element:PostCastUpdate(cast),
--        element:PostCastFreeze(cast), element:PostCastStop(),
--        element.ForceUpdate().
--------------------------------------------------------------------------------

local oUF = LibStub('oUF-Allods')
local AceCore = LibStub('AceCore-3.0')
local now, FromWS = AceCore.now, AceCore.FromWS
local Dispatcher = oUF.dispatcher

local next, type, format = next, type, string.format

local GRACE_MS = 1000
local HARD_TTL_MS = 30000

-- shared state ---------------------------------------------------------------
local enabledFrames = {}          -- frame -> true
local mobCasts = {}               -- mobId -> cast { startMs, durationMs, frozen, name }
local playerCast = nil            -- cast or nil
local wired = false
local ticker = nil
local prunedAt = 0

local function castFromParams(params, old)
	local duration = (params and params.duration) or (old and old.durationMs) or 0
	-- params.progress is ELAPSED MILLISECONDS ("так как событие может прийти с
	-- задержкой" — MobActionProgressStart.md), NOT a fraction.
	local progress = (params and params.progress) or 0
	local name = (params and params.name) or (old and old.rawName)
	return {
		startMs = now() - progress,
		durationMs = duration,
		frozen = old and old.frozen or false,
		rawName = name,
		name = name and (type(name) == 'string' and name or FromWS(name)) or '',
		recordedMs = now(),
	}
end

local function pruneMobCasts()
	local t = now()
	if(t < prunedAt + 5000) then return end
	prunedAt = t
	for id, cast in next, mobCasts do
		local age = t - (cast.recordedMs or 0)
		if(age > (cast.durationMs or 0) + GRACE_MS or age > HARD_TTL_MS) then
			mobCasts[id] = nil
		end
	end
end

-- per-frame render ------------------------------------------------------------
local function castFor(frame)
	if(frame.unit == 'player') then return playerCast end
	return frame.id ~= nil and mobCasts[frame.id] or nil
end

local function stopEffect(element)
	if(element.__effectActive) then
		element.__effectActive = false
		if(element.StopAnimation) then element:StopAnimation() end
	end
end

local function stopBar(frame)
	local element = frame.Castbar
	if(not element.__casting) then return end
	element.__casting = false
	stopEffect(element)
	element:Show(false)
	if(element.Text) then element.Text:Show(false) end
	if(element.Time) then element.Time:Show(false) end
	--[[ Callback: Castbar:PostCastStop() ]]
	if(element.PostCastStop) then element:PostCastStop() end
end

local function startBar(frame, cast)
	local element = frame.Castbar
	element.__casting = true
	element:SetMinMaxValues(0, cast.durationMs)
	element:SetStatusBarColor(cast.frozen and (element.frozenColor or frame.colors.frozen)
		or (element.castColor or frame.colors.cast))
	element:Show(true)
	if(element.Text) then
		element.Text:SetText(cast.name or '')
		element.Text:Show(true)
	end
	if(element.Time) then element.Time:Show(true) end

	-- engine-side fill: ONE PlayResizeEffect call animates current->full over
	-- the remaining time (the Universe pattern); the ticker then only serves
	-- the Time text and the expiry watchdog. Per-frame SetValue is the
	-- fallback (no effect API / bar.noEffects / element.useResizeEffect==false).
	stopEffect(element)
	local elapsed = now() - cast.startMs
	if(elapsed < 0) then elapsed = 0 end
	if(elapsed > cast.durationMs) then elapsed = cast.durationMs end
	if(not cast.frozen and element.useResizeEffect ~= false and element.AnimateValue) then
		element.__effectActive = element:AnimateValue(elapsed, cast.durationMs, cast.durationMs - elapsed)
	end
	if(not element.__effectActive) then
		element:SetValue(elapsed)
	end

	--[[ Callback: Castbar:PostCastStart(cast) ]]
	if(element.PostCastStart) then element:PostCastStart(cast) end
end

local function tickFrame(frame, t)
	local element = frame.Castbar
	local cast = castFor(frame)

	if(not cast or (cast.durationMs or 0) <= 0) then
		stopBar(frame)
		return
	end

	local elapsed = t - cast.startMs
	if(elapsed > cast.durationMs + GRACE_MS) then
		-- dropped FINISH: expire the cast ourselves
		if(frame.unit == 'player') then playerCast = nil else mobCasts[frame.id] = nil end
		stopBar(frame)
		return
	end

	if(not element.__casting) then startBar(frame, cast) end

	if(cast.frozen) then
		if(not element.__frozenApplied) then
			element.__frozenApplied = true
			stopEffect(element) -- pin the fill where the engine left it
			element:SetStatusBarColor(element.frozenColor or frame.colors.frozen)
			--[[ Callback: Castbar:PostCastFreeze(cast) ]]
			if(element.PostCastFreeze) then element:PostCastFreeze(cast) end
		end
	else
		if(element.__frozenApplied) then
			element.__frozenApplied = false
			element:SetStatusBarColor(element.castColor or frame.colors.cast)
			-- after an unfreeze the per-frame path resumes the fill below
		end
		if(elapsed > cast.durationMs) then elapsed = cast.durationMs end
		if(not element.__effectActive) then
			element:SetValue(elapsed)
		end
		if(element.Time) then
			element.Time:SetText(format('%.1f', (cast.durationMs - elapsed) / 1000))
		end
	end
end

local function anyCasting()
	if(playerCast) then return true end
	return next(mobCasts) ~= nil
end

local function tick()
	local t = now()
	local active = false
	for frame in next, enabledFrames do
		if(frame:IsShown()) then
			tickFrame(frame, t)
		end
		if(frame.Castbar.__casting) then active = true end
	end
	if(not active and not anyCasting() and ticker) then
		Dispatcher:CancelTimer(ticker)
		ticker = nil
	end
end

local function ensureTicker(interval)
	if(ticker) then return end
	ticker = Dispatcher:ScheduleRepeatingTimer(tick, interval or 0.05)
end

-- engine events ----------------------------------------------------------------
local ensureTickerForAny -- forward declaration (handlers below reference it)

local function onPlayerCast(event, params)
	if(event == 'EVENT_ACTION_PROGRESS_FINISH') then
		playerCast = nil
	elseif(event == 'EVENT_ACTION_PROGRESS_FREEZE') then
		if(playerCast) then playerCast.frozen = true end
	else -- START / UPDATE
		playerCast = castFromParams(params, event == 'EVENT_ACTION_PROGRESS_UPDATE' and playerCast or nil)
	end
	ensureTickerForAny()
end

local function onMobCast(event, params)
	local id = params and params.id
	if(id == nil) then return end
	pruneMobCasts()
	if(event == 'EVENT_MOB_ACTION_PROGRESS_FINISH') then
		mobCasts[id] = nil
	elseif(event == 'EVENT_MOB_ACTION_PROGRESS_FREEZE') then
		local cast = mobCasts[id]
		if(cast) then cast.frozen = true end
	else -- START / UPDATE
		mobCasts[id] = castFromParams(params, event == 'EVENT_MOB_ACTION_PROGRESS_UPDATE' and mobCasts[id] or nil)
	end
	ensureTickerForAny()
end

function ensureTickerForAny()
	local interval
	for frame in next, enabledFrames do
		interval = frame.Castbar.tickInterval or interval
	end
	if(anyCasting() and next(enabledFrames)) then ensureTicker(interval) end
end

local function wire()
	if(wired) then return end
	wired = true
	Dispatcher:RegisterEvent('EVENT_ACTION_PROGRESS_START', onPlayerCast)
	Dispatcher:RegisterEvent('EVENT_ACTION_PROGRESS_UPDATE', onPlayerCast)
	Dispatcher:RegisterEvent('EVENT_ACTION_PROGRESS_FREEZE', onPlayerCast)
	Dispatcher:RegisterEvent('EVENT_ACTION_PROGRESS_FINISH', onPlayerCast)
	Dispatcher:RegisterEvent('EVENT_MOB_ACTION_PROGRESS_START', onMobCast)
	Dispatcher:RegisterEvent('EVENT_MOB_ACTION_PROGRESS_UPDATE', onMobCast)
	Dispatcher:RegisterEvent('EVENT_MOB_ACTION_PROGRESS_FREEZE', onMobCast)
	Dispatcher:RegisterEvent('EVENT_MOB_ACTION_PROGRESS_FINISH', onMobCast)
end

-- element contract --------------------------------------------------------------
local function Update(self, _event, _params)
	-- runs on UnitChanged/ForceUpdate: bootstrap from the snapshot (mid-cast
	-- target acquisition) or hide a stale bar from the previous unit.
	local cast = castFor(self)
	if(cast) then
		startBar(self, cast)
		ensureTicker(self.Castbar.tickInterval)
	else
		stopBar(self)
	end
end

local function Path(self, ...)
	--[[ Override: Castbar.Override(self, event, params) ]]
	return (self.Castbar.Override or Update)(self, ...)
end

local function ForceUpdate(element)
	return Path(element.__owner, 'ForceUpdate')
end

local function Enable(self)
	local element = self.Castbar
	if(element) then
		element.__owner = self
		element.ForceUpdate = ForceUpdate
		element.__casting = false

		enabledFrames[self] = true
		wire()
		element:Show(false)

		return true
	end
end

local function Disable(self)
	local element = self.Castbar
	if(element) then
		enabledFrames[self] = nil
		stopBar(self)
	end
end

oUF:AddElement('Castbar', Path, Enable, Disable)
