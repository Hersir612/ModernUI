-- SPDX-License-Identifier: GPL-3.0-or-later

-- Every other EVENT_SECOND_TIMER = the 0.5Hz DataBars safety sweep (below).
local _dataBarsSweep = false

function OnSecondTimer( _params )
	if E.bound and not E.entered and avatar.IsExist() then E:AvatarSetup() end
	-- /mui perf: logs how long the frame handler went silent (Perf.lua).
	if perfOnSecond then perfOnSecond() end
	enforceHideStockProgress()
	enforceStockPlates()
	-- While the inspect popup is open: its acquisition timeouts and redraw.
	if inspectState and inspectState.active and inspectTick then
		inspectTick()
	end
	-- BardDrive-style buff tracker: decays + timer text only need 1Hz precision.
	if tickBardBuffs then tickBardBuffs() end
	-- Nameplates: 1Hz reconcile against avatar.GetUnitList() — catches
	-- missed spawn/despawn batches and re-culls by distance.
	if npEnforceTick then npEnforceTick() end
	if not uiHidden and E.entered then
		recoverPartySlots()
		recoverRaidSlots()
	end
	-- Party/raid range fade: distance moves without an event (Bars.lua).
	if groupRangeSweep then groupRangeSweep() end
	-- DataBars safety sweep. exp/rep/spark all have their own events and repaint
	-- from them (DataBars.lua: OnAvatarExperienceChanged / OnReputationChanged /
	-- OnSoulProgressChanged), so this only has to cover values that drift without
	-- an event — rested-XP accrual and bonus multipliers. It used to ride the 2Hz
	-- unit tick inside OnFrame, where every pass paid a full fetch BEFORE the
	-- render gate could reject it: avatar.GetExperience, four soulProgressLib
	-- calls, and above all avatar.GetReputationsList (the entire faction list,
	-- rescanned to find the one tracked faction). At 0.5Hz that is a quarter of
	-- the calls, and none of them land in the frame path.
	_dataBarsSweep = not _dataBarsSweep
	if _dataBarsSweep then
		if refreshExpBar   then refreshExpBar()   end
		if refreshRepBar   then refreshRepBar()   end
		if refreshSparkBar then refreshSparkBar() end
	end
end

-- LibAce migration (docs/history/libace-migration.md §3): the engine allows ONE frame handler
-- per addon and AceTimer-3.0's lazy driver is it (ModernUI never calls
-- common.RegisterFrameHandler itself). OnFrame rides that driver directly via
-- RegisterFrameCallback — the engine's own (elapsedMs, timeMs) pass through,
-- with no 0.01s repeating timer or timer-wheel bookkeeping in between.
function startFrameTicker()
	LibStub( "AceTimer-3.0" ):RegisterFrameCallback( OnFrame )
end

-- Periodic work, ONE slice per frame. The 500 ms work used to run in a single
-- frame — player, target, both aura-bar lists, pet, ToT, data texts, PvP — with
-- the 100 ms minimap refresh often landing on the same frame: the heaviest run
-- of the frame handler, the one call with a hard 5 ms limit. Each slice keeps
-- its own cadence (settings key `period`); a frame runs only the most overdue
-- slice that is due, so the load spreads over consecutive frames. At very low
-- FPS the slices take turns instead of piling into every frame.
local PERIODIC = {
	{ period = "minimapTickMs", fallback = 100, due = 0, run = function( nowMs )
		local b = muiPerfB if b then b.mm = b.mm + 1 end
		refreshMinimap( nowMs )
	end },
	{ period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = muiPerfB if b then b.tk = b.tk + 1 end
		refreshPlayer( nowMs )
		if refreshPlayerAuraBars then refreshPlayerAuraBars( nowMs ) end
	end },
	{ period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = muiPerfB if b then b.tk = b.tk + 1 end
		refreshTarget( nowMs )
		if refreshTargetAuraBars then refreshTargetAuraBars( nowMs ) end
	end },
	{ period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = muiPerfB if b then b.tk = b.tk + 1 end
		-- exp/rep/spark are NOT polled here: all three are event-driven
		-- (EVENT_AVATAR_EXPERIENCE_CHANGED / EVENT_REPUTATION_*_CHANGED /
		-- EVENT_SOUL_PROGRESS_EXPERIENCE_CHANGED); their 0.5Hz safety sweep lives
		-- in OnSecondTimer.
		if refreshDataTexts then refreshDataTexts( nowMs ) end
		-- the player's square; the target slice painted the target's
		if refreshPvpFlagFor then refreshPvpFlagFor( "player" ) end
		if pvpFlagTooltipTick then pvpFlagTooltipTick() end
		-- Phase F: pet/tot unit RESOLUTION rides oUF-Allods' 0.5s pollers
		-- (claims move + PostUnitChanged mirrors/refreshes on change); this
		-- slice keeps only the periodic visual refresh.
		refreshPet()
		refreshToT( nowMs )
		if tooltipActiveRec and tooltipActiveRec.state.buffId then
			local rem = 0
			if tooltipActiveRec.state.expiresAt and tooltipActiveRec.state.expiresAt > 0 then
				rem = tooltipActiveRec.state.expiresAt - nowMs
				if rem < 0 then rem = 0 end
			end
			setTooltipTime( rem )
		end
	end },
}

local function slicePeriod( p )
	return (settings and settings[ p.period ]) or p.fallback
end

-- Every slice counts as having just run at timeMs (the tests align the
-- cadence with their clock through this).
function periodicAlign( timeMs )
	for i = 1, #PERIODIC do
		local p = PERIODIC[ i ]
		p.due = timeMs + slicePeriod( p )
	end
end

function OnFrame( elapsedMs, timeMs )
	-- /mui perf ring (Perf.lua): counts every frame, hidden UI included.
	if perfOnFrame then perfOnFrame( elapsedMs, timeMs ) end
	-- A new frame window for the unit-event coalescing (PE.lua); advances with
	-- the UI hidden too. The waiting repaints run in a delayed call of their own.
	if peNewFrame then peNewFrame() end
	if uiHidden then return end
	if not roleUnit.player then return end
	if refreshFixatorAnchors then refreshFixatorAnchors( timeMs ) end

	-- Clear the per-frame unit-class memo so it stays bounded and never outlives
	-- an object-id recycle (UnitInfo.unitClass caches GetClass within one pass).
	if unitClassFlush then unitClassFlush() end

	-- ClassBar barriers fill animation (cheap; throttled inside).
	if classBarOnFrameTick then classBarOnFrameTick( timeMs ) end

	-- ElvUI smoothbars: lerp each tracked HP/MP/cast fill toward its target.
	if smoothBarsOnFrameTick then smoothBarsOnFrameTick( elapsedMs ) end

	-- FrameHandler.timeMs is the same game timer used by GetAbsTimeMs
	-- (18.0). Pass it on instead of crossing the API again every frame.
	local nowMs = timeMs

	-- AuraBars: advance the time labels while the engine animates fill width.
	if aurasOnFrameTick then aurasOnFrameTick( nowMs ) end
	npTimerTick( nowMs )
	if groupToolsTick then groupToolsTick( nowMs ) end
	if muiTest then muiTestTick( nowMs ) end

	-- Cast bars (player + target) — Cast.lua hides idle bars + auto-finishes
	-- casts whose engine FINISH was dropped.
	castOnFrameTick( nowMs )

	-- The periodic slices (PERIODIC above): the most overdue due one, if any.
	-- The minimap's own, faster cadence keeps the arrow / pan / party dots
	-- smoother than the unit-frame numerics.
	local pick
	for i = 1, #PERIODIC do
		local p = PERIODIC[ i ]
		if p.due <= timeMs and (pick == nil or p.due < pick.due) then pick = p end
	end
	if pick then
		pick.due = timeMs + slicePeriod( pick )
		pick.run( nowMs )
	end
end

function E.Scheduler:Register()
	self:Listen( "EVENT_SECOND_TIMER", OnSecondTimer )
	startFrameTicker()
end

function E.Scheduler:Shutdown()
	self:UnregisterFrameCallback( OnFrame )
end
