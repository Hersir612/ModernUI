-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Cast = E.Cast
local Config = E.Config
local NP = E.Nameplates
local Player = E.Player
local Target = E.Target
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: Cast
--
-- Cast-bar bookkeeping for Player/Target frames. Handles:
--   - castStart / castUpdate / castFreeze / castFinish — mutate a castState
--     struct (playerCast / targetCast) on engine cast events.
--   - refreshCast — draw a castState into a (bar, fill, text, icon) tuple.
--   - mobCasts map + GC — keeps a per-mob snapshot of in-flight casts so
--     a target acquired mid-cast still shows the bar.
--   - swapTargetCast — invoked from OnTargetChanged; resets targetCast and
--     bootstraps it from the mobCasts snapshot.
--   - castOnFrameTick — drives the visible cast bars from OnFrame.
--   - OnMobAction* updates the snapshot before dispatch to nameplates.
--
--------------------------------------------------------------------------------

function Cast.CastStart( castState, params, now )
	now = now or common.GetAbsTimeMs()
	castState.active   = true
	castState.frozen   = false
	castState.frozenAt, castState.frozenProgress, castState.name = nil, nil, nil
	castState.duration = params.duration or 0
	castState.startMs  = now - (params.progress or 0)
	if params.name then
		castState.name = userMods.FromWString( params.name ) or "..."
	end
	-- Resolve spell icon once at cast start. spellLib.GetIcon returns a
	-- TextureId that SetBackgroundTexture accepts directly. spellId is
	-- absent on item-use / mount toggle / context action / mob auto-attack
	-- (engine sends only the action name) — fall back to the name->texture
	-- map populated by CastIcon.lua from spellbook + inventory + mounts.
	castState.spellId     = params.spellId
	if params.spellId then
		castState.iconTexture = spellLib.GetIcon(params.spellId)
	elseif params.name then
		-- Reuse castState.name (already FromWString'd above) as the icon-map key
		-- instead of converting params.name a second time.
		castState.iconTexture = castState.name and Cast.castIconByName[ castState.name ] or nil
	else
		castState.iconTexture = nil
	end
	-- params.progress at start = time elapsed since server-side cast start
	-- (delivery delay), i.e. one-way network latency. Stored for the lag
	-- overlay on the player castbar — mob casts also get it but we only
	-- display it on player's own cast (target frame is informational).
	castState.latencyMs = params.progress or 0
	-- Invalidate the per-frame draw caches refreshCast keeps on this struct so
	-- the fresh cast always redraws. Necessary because the idle path in
	-- castOnFrameTick hides the bar/icon OUTSIDE refreshCast — without this a
	-- new cast whose width/icon/colour coincidentally matched the previous
	-- cast's last-applied value would stay hidden / blank.
	castState._lastSizeX,  castState._lastPosX     = nil, nil
	castState._lastFrozen, castState._lastTenths   = nil, nil
	castState._lastIcon,   castState._lastIconShown = nil, nil
	castState._lastBarShown = nil
	-- Latency-overlay draw cache (Bars.lua refreshCastLatency); reset so a fresh
	-- cast whose overlay width coincidentally equals the previous one's redraws.
	castState._lastLatWidth, castState._lastLatShown, castState._lastLatColored = nil, nil, nil
	castState.fillLaunched  = false  -- (re)launch the native fill effect for this cast
	-- Player cast → arm the rank-3 Esc lock so Esc can interrupt it. Gated by
	-- the setting + manager readiness inside escCastEnable; mob/target casts
	-- (castState ~= playerCast) never arm it.
	if castState == Cast.playerCast and Widgets.EscCastEnable then Widgets.EscCastEnable() end
end

function Cast.CastUpdate( castState, params )
	if not castState.active then return end
	local now = common.GetAbsTimeMs()
	castState.startMs = now - (params.progress or 0)
	castState.fillLaunched = false  -- timing re-synced -> relaunch the native fill
	if params.name then
		-- EVENT_ACTION_PROGRESS_UPDATE carries the name every update; only reassign
		-- (and force the name/time text to redraw) when it ACTUALLY changed —
		-- otherwise the unconditional _lastTenths reset re-ran string.format every
		-- update for identical text.
		local nm = userMods.FromWString( params.name )
		if nm and nm ~= castState.name then
			castState.name = nm
			castState._lastTenths = nil -- name changed → redraw the name/time text next frame
		end
	end
	-- Engine may send spellId only mid-cast; pick it up if it changed.
	if params.spellId and params.spellId ~= castState.spellId then
		castState.spellId     = params.spellId
		castState.iconTexture = spellLib.GetIcon(params.spellId)
	end
end

function Cast.CastFreeze( castState, params, now )
	castState.frozen = true
	castState.frozenAt = now or common.GetAbsTimeMs()
	castState.frozenProgress = params and params.progress or (castState.frozenAt - castState.startMs)
	castState.fillLaunched = false  -- re-evaluate the native fill (freeze holds it)
	if params and params.progress then
		now = now or common.GetAbsTimeMs()
		castState.startMs = now - params.progress
	end
end

function Cast.CastFinish( castState )
	castState.active      = false
	castState.frozen      = false
	castState.spellId     = nil
	castState.iconTexture = nil
	castState.latencyMs   = nil
	-- Release the Esc lock on every finish path (engine event OR the OnFrame
	-- timeout). escCastDisable is a no-op when the lock isn't held, so calling
	-- it after the engine already popped it (Esc-triggered StopCasting) is safe.
	if castState == Cast.playerCast and Widgets.EscCastDisable then Widgets.EscCastDisable() end
end

function Cast.RefreshCast( castState, bar, fill, txt, iconW, nowMs )
	if not bar then return end
	if not castState.active then
		-- Idle: hide the bar entirely. The user can drag the bar only while
		-- a cast is in progress, but they preferred that over an always-on
		-- empty rectangle.
		bar:Show( false )
		if iconW then iconW:Show(false) end
		if fill then fill:FinishResizeEffect() end  -- stop any running native fill
		return
	end

	-- When the icon is actually displayed, the visible cast-progress area is
	-- the bar minus the icon's left strip; offset the fill so it starts where
	-- the icon ends (otherwise the first CASTBAR_ICON_W pixels of fill render
	-- under the icon and the cast looks like it starts late).
	local iconShown  = (iconW ~= nil) and (castState.iconTexture ~= nil)
	local iconOffset = iconShown and Cast.CASTBAR_ICON_W or 0
	local total      = Config.profile.barWidth or 300
	local available  = total - iconOffset

	local elapsed = castState.frozen and castState.frozenProgress or (nowMs - castState.startMs)
	local pct = 0
	if castState.duration and castState.duration > 0 then
		pct = (elapsed / castState.duration) * 100
		if pct > 100 then pct = 100 end
	end
	if fill then
		-- Native fill animation (pilot): instead of resizing the fill in Lua every
		-- frame, hand the whole growth (current width → full) to the engine via
		-- PlayResizeEffect and only (re)launch it when the cast (re)syncs — start /
		-- update / freeze clear castState.fillLaunched. A fresh ET_RESIZE effect
		-- auto-interrupts the running one, so no explicit stop between segments. A
		-- frozen cast holds at its current width (FinishResizeEffect, no growth).
		if not castState.fillLaunched then
			castState.fillLaunched = true
			local startW = (pct / 100) * available
			local remain = math.max( 0, (castState.duration or 0) - elapsed )
			-- Seed posX (the effect animates size only) + start width so a cast
			-- acquired mid-progress (mob bootstrap) doesn't snap from 0.
			local p = fill:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = iconOffset, iconOffset
				p.sizeX = startW
				fill:SetPlacementPlain( p )
			end
			if (not castState.frozen) and remain > 0 then
				fill:PlayResizeEffect({ sizeX = startW }, { sizeX = available }, remain, EA_MONOTONOUS_INCREASE)
			else
				fill:FinishResizeEffect()  -- frozen / done: stop; seeded startW holds
			end
		end
		-- Fill colour only flips on freeze; skip SetBackgroundColor otherwise.
		if castState._lastFrozen ~= castState.frozen then
			Bars.SetFillColor( fill, castState.frozen and Config.profile.colors.castFreeze or Config.profile.colors.cast )
			castState._lastFrozen = castState.frozen
		end
	end

	-- Time text changes at most every 100ms (%.1fs); gate the format +
	-- ToWString + SetVal on a tenth-of-a-second key (castUpdate clears it on
	-- a name change so a rename still shows immediately).
	local remaining = math.max( 0, (castState.duration or 0) - elapsed )
	local tenths = math.floor( remaining / 100 )
	if castState._lastTenths ~= tenths then
		castState._lastTenths = tenths
		Bars.SetBarText( txt, string.format( "%s  %.1fs",
			castState.name or "casting", remaining / 1000 ) )
	end

	if iconW then
		if castState.iconTexture then
			-- Re-set the texture only when it actually changed (cast start /
			-- mid-cast spellId swap), not every frame.
			if castState._lastIcon ~= castState.iconTexture then
				iconW:SetBackgroundTexture(castState.iconTexture)
				castState._lastIcon = castState.iconTexture
			end
			if castState._lastIconShown ~= true then
				iconW:Show(true)
				castState._lastIconShown = true
			end
		elseif castState._lastIconShown ~= false then
			iconW:Show(false)
			castState._lastIconShown = false
		end
	end

	if castState._lastBarShown ~= true then
		bar:Show( true )
		if Widgets.AssertReactorLocked then Widgets.AssertReactorLocked( bar ) end
		castState._lastBarShown = true
	end
end

--------------------------------------------------------------------------------
-- Keep event snapshots for both consumers. The optional mob-only getter
-- is used on initial attachment, never on every frame.
-- Auto-GC: prune entries whose cast has presumably ended, so a mob whose
-- FINISH event got dropped (pet despawn, line-of-sight loss — documented
-- engine glitch, see Universe GUIController.lua:2443 comments) doesn't
-- leak forever. Throttled to once every 5s; iteration is bounded by the
-- small number of casting mobs in range.
--------------------------------------------------------------------------------

local MOBCAST_GRACE_MS    =  1000
local MOBCAST_HARD_TTL_MS = 30000
local _mobCastsPruneAt    = 0

local function pruneMobCasts( now )
	if now < _mobCastsPruneAt then return end
	_mobCastsPruneAt = now + 5000
	for id, e in pairs( Cast.mobCasts ) do
		local age = now - (e.recordedMs or 0)
		local dur = e.duration or 0
		if (not e.frozen and age > dur + MOBCAST_GRACE_MS) or age > MOBCAST_HARD_TTL_MS then
			Cast.mobCasts[ id ] = nil
		end
	end
end

function Cast.RecordMobCast( params, frozen )
	if not (params and params.id) then return end
	-- START and FREEZE can arrive before the despawn notification.
	-- A reused id must not inherit the old cast, even on a missed despawn.
	if not object.IsExist( params.id ) then
		Cast.mobCasts[ params.id ] = nil
		return
	end
	local now = common.GetAbsTimeMs()
	pruneMobCasts( now )
	local e = frozen and Cast.mobCasts[ params.id ] or nil
	if not e then
		if not params.duration then return end
		e = { name = params.name, spellId = params.spellId, duration = params.duration,
			isChannel = params.isChannel, isPrecast = params.isPrecast }
	end
	e.progress, e.frozen, e.recordedMs = params.progress or 0, frozen or false, now
	Cast.mobCasts[ params.id ] = e
	return now
end

function Cast.MobCastProgress( entry, now )
	if not entry or (entry.duration or 0) <= 0 then return end
	local age = math.max( 0, now - (entry.recordedMs or now) )
	if entry.frozen then
		if age < MOBCAST_HARD_TTL_MS then return entry.progress or 0 end
		return
	end
	local elapsed = (entry.progress or 0) + age
	if elapsed < entry.duration then return elapsed end
end

-- Called from OnTargetChanged. Replaces targetCast with a fresh empty struct
-- and bootstraps it from the mobCasts snapshot when the new target is
-- already casting. Pure no-op when newTarget is nil / never seen mid-cast.
function Cast.SwapTargetCast( newTarget )
	Cast.targetCast = { active = false }
	local entry = newTarget and Cast.mobCasts[ newTarget ]
	if not entry then return end
	if (entry.duration or 0) <= 0 then return end
	local nowMs   = common.GetAbsTimeMs()
	local synth = Cast.MobCastProgress( entry, nowMs )
	if not synth then
		Cast.mobCasts[ newTarget ] = nil
		return
	end
	Cast.CastStart( Cast.targetCast, {
		id       = newTarget,
		duration = entry.duration,
		progress = synth,
		name     = entry.name,
		spellId  = entry.spellId,
	}, nowMs )
	if entry.frozen then Cast.CastFreeze( Cast.targetCast, entry, entry.recordedMs ) end
end

local function targetExpired( cast, now )
	if cast.frozenAt then return now - cast.frozenAt >= MOBCAST_HARD_TTL_MS end
	return now - cast.startMs > (cast.duration or 0) + 500
end

local function expireLiveCast( cast, nowMs )
	if cast.active and targetExpired( cast, nowMs ) then Cast.CastFinish( cast ) end
end

-- Called from OnFrame. Refreshes the visible player/target cast bars,
-- auto-finishes casts that overrun their duration (FINISH event lost),
-- and caches "we already hid this bar" so idle frames don't re-issue
-- Show(false) every tick (each :Show and pcall has non-zero cost).
-- FrameHandler.timeMs and GetAbsTimeMs use the same clock. Calls outside
-- OnFrame (e.g. restoring a real cast after preview) can omit the time.
function Cast.CastOnFrameTick( nowMs )
	if Cast._playerCastHidden and Cast._targetCastHidden and not Cast.playerCast.active and not Cast.targetCast.active then return end
	nowMs = nowMs or common.GetAbsTimeMs()
	if TestMode.active and TestMode.active.cast then
		-- Keep the real cast timeout and Esc lock independent of the preview.
		expireLiveCast( Cast.playerCast, nowMs )
		expireLiveCast( Cast.targetCast, nowMs )
		return
	end
	if Config.profile.showPlayerCast and not Config.profile.useStockCastbar and Cast.playerCast.active then
		Cast._playerCastHidden = false
		Cast.RefreshCast( Cast.playerCast, Player.wtPlayerCastBar, Player.wtPlayerCastFill, Player.wtPlayerCastText, Player.wtPlayerCastIcon, nowMs )
		Bars.RefreshCastLatency( Player.wtPlayerCastLatency, Cast.playerCast )
		if nowMs - Cast.playerCast.startMs > (Cast.playerCast.duration or 0) + 500 then
			Cast.CastFinish( Cast.playerCast )
			if Player.wtPlayerCastBar     then Player.wtPlayerCastBar:Show( false ) end
			if Player.wtPlayerCastIcon    then Player.wtPlayerCastIcon:Show(false) end
			if Player.wtPlayerCastLatency then Player.wtPlayerCastLatency:Show(false) end
			Cast._playerCastHidden = true
		end
	elseif Player.wtPlayerCastBar and not Cast._playerCastHidden then
		Player.wtPlayerCastBar:Show( false )
		if Player.wtPlayerCastIcon    then Player.wtPlayerCastIcon:Show(false) end
		if Player.wtPlayerCastLatency then Player.wtPlayerCastLatency:Show(false) end
		Cast._playerCastHidden = true
	end

	if Config.profile.showTargetCast and not Config.profile.useStockCastbar and Cast.targetCast.active then
		Cast._targetCastHidden = false
		Cast.RefreshCast( Cast.targetCast, Target.wtTargetCastBar, Target.wtTargetCastFill, Target.wtTargetCastText, Target.wtTargetCastIcon, nowMs )
		if targetExpired( Cast.targetCast, nowMs ) then
			Cast.CastFinish( Cast.targetCast )
			if Target.wtTargetCastBar  then Target.wtTargetCastBar:Show( false ) end
			if Target.wtTargetCastIcon then Target.wtTargetCastIcon:Show(false) end
			Cast._targetCastHidden = true
		end
	elseif Target.wtTargetCastBar and not Cast._targetCastHidden then
		Target.wtTargetCastBar:Show( false )
		if Target.wtTargetCastIcon then Target.wtTargetCastIcon:Show(false) end
		Cast._targetCastHidden = true
	end
end

--------------------------------------------------------------------------------
-- Engine event handlers — registered by name from Init.lua.
--------------------------------------------------------------------------------

local function sampleCast( state, side, index, now, duration, full )
	local cast = state[ side ]
	if full or not cast or now >= cast.startMs + duration then
		cast = { active = true, frozen = false, duration = duration, startMs = now - (now + index * 700) % duration,
			iconTexture = TestMode.MuiTestIcon( index ), latencyMs = 170, name = L.TEST_EFFECTS[ index ] }
		state[ side ] = cast
	end
	return cast
end

function Cast.TestCastBars( now, full )
	local own = sampleCast( TestMode.active.cast, "player", 1, now, 3500, full )
	local other = sampleCast( TestMode.active.cast, "target", 2, now, 5000, full )
	Cast.RefreshCast( own, Player.wtPlayerCastBar, Player.wtPlayerCastFill, Player.wtPlayerCastText, Player.wtPlayerCastIcon, now )
	Bars.RefreshCastLatency( Player.wtPlayerCastLatency, own )
	Cast.RefreshCast( other, Target.wtTargetCastBar, Target.wtTargetCastFill, Target.wtTargetCastText, Target.wtTargetCastIcon, now )
end

function Cast.TestCastEnd( resetting )
	for _, cast in ipairs( { Cast.playerCast, Cast.targetCast } ) do
		cast.fillLaunched, cast._lastFrozen, cast._lastTenths = nil, nil, nil
		cast._lastIcon, cast._lastIconShown, cast._lastBarShown = nil, nil, nil
		cast._lastLatWidth, cast._lastLatShown, cast._lastLatColored = nil, nil, nil
	end
	Player.wtPlayerCastFill:FinishResizeEffect()
	Target.wtTargetCastFill:FinishResizeEffect()
	Cast._playerCastHidden, Cast._targetCastHidden = false, false
	if not resetting and not E.Visibility.uiHidden then Cast.CastOnFrameTick( common.GetAbsTimeMs() ) end
end

function Cast.OnPlayerActionStart(  params ) Cast.CastStart(  Cast.playerCast, params ) end
function Cast.OnPlayerActionUpdate( params ) Cast.CastUpdate( Cast.playerCast, params ) end
function Cast.OnPlayerActionFreeze( params ) Cast.CastFreeze( Cast.playerCast, params ) end
function Cast.OnPlayerActionFinish( _params ) Cast.CastFinish( Cast.playerCast )        end

function Cast.OnMobActionStart( params )
	local now = Cast.RecordMobCast( params )
	if not now then return end
	if params.id == UnitEvents.roleUnit.target then Cast.CastStart( Cast.targetCast, params, now ) end
	NP.OnNpMobCast( params )
end
function Cast.OnMobActionFreeze( params )
	local now = Cast.RecordMobCast( params, true )
	if not now then return end
	if Cast.targetCast.active and params.id == UnitEvents.roleUnit.target then Cast.CastFreeze( Cast.targetCast, params, now ) end
	NP.OnNpMobCastFreeze( params )
end
function Cast.ForgetMobCast( id )
	if Cast.mobCasts then Cast.mobCasts[ id ] = nil end
	if id == UnitEvents.roleUnit.target then Cast.CastFinish( Cast.targetCast ) end
end

function Cast.OnMobActionFinish( params )
	if params and params.id then Cast.ForgetMobCast( params.id ) end
	NP.OnNpMobCastFinish( params )
end

function Cast:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		if self.CastOnFrameTick then self.CastOnFrameTick( now ) end
	end )
end
