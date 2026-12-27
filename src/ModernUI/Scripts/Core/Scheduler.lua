-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local ClassBar = E.ClassBar
local DataBars = E.DataBars
local Diagnostics = E.Diagnostics
local Group = E.Group
local Inspect = E.Inspect
local NP = E.Nameplates
local Scheduler = E.Scheduler
local UnitEvents = E.UnitEvents

-- Every other EVENT_SECOND_TIMER = the 0.5Hz DataBars safety sweep (below).
local dataBarsSweep = false

function Scheduler.OnSecondTimer( _params )
	if E.bound and not E.entered and avatar.IsExist() then E:AvatarSetup() end
	-- /mui perf: logs how long the frame handler went silent (Perf.lua).
	if Diagnostics.PerfOnSecond then Diagnostics.PerfOnSecond() end
	E.Stock.EnforceHideStockProgress()
	E.Stock.EnforceStockPlates()
	-- While the inspect popup is open: its acquisition timeouts and redraw.
	if Inspect.inspectState and Inspect.inspectState.active and Inspect.InspectTick then
		Inspect.InspectTick()
	end
	-- BardDrive-style buff tracker: decays + timer text only need 1Hz precision.
	if ClassBar.TickBardBuffs then ClassBar.TickBardBuffs() end
	-- Nameplates: 1Hz reconcile against avatar.GetUnitList() — catches
	-- missed spawn/despawn batches and re-culls by distance.
	if NP.NpEnforceTick then NP.NpEnforceTick() end
	if not E.Visibility.uiHidden and E.entered then
		Group.RecoverPartySlots()
		Group.RecoverRaidSlots()
	end
	-- Party/raid range fade: distance moves without an event (Bars.lua).
	if Bars.GroupRangeSweep then Bars.GroupRangeSweep() end
	-- DataBars safety sweep. exp/rep/spark all have their own events and repaint
	-- from them (DataBars.lua: OnAvatarExperienceChanged / OnReputationChanged /
	-- OnSoulProgressChanged), so this only has to cover values that drift without
	-- an event — rested-XP accrual and bonus multipliers. It used to ride the 2Hz
	-- unit tick inside OnFrame, where every pass paid a full fetch BEFORE the
	-- render gate could reject it: avatar.GetExperience, four soulProgressLib
	-- calls, and above all avatar.GetReputationsList (the entire faction list,
	-- rescanned to find the one tracked faction). At 0.5Hz that is a quarter of
	-- the calls, and none of them land in the frame path.
	dataBarsSweep = not dataBarsSweep
	if dataBarsSweep then
		if DataBars.RefreshExpBar   then DataBars.RefreshExpBar()   end
		if DataBars.RefreshRepBar   then DataBars.RefreshRepBar()   end
		if DataBars.RefreshSparkBar then DataBars.RefreshSparkBar() end
	end
end


-- Periodic work, ONE slice per frame. The 500 ms work used to run in a single
-- frame — player, target, both aura-bar lists, pet, ToT, data texts, PvP — with
-- the 100 ms minimap refresh often landing on the same frame: the heaviest run
-- of the frame handler, the one call with a hard 5 ms limit. Each slice keeps
-- its own cadence (settings key `period`); a frame runs only the most overdue
-- slice that is due, so the load spreads over consecutive frames. At very low
-- FPS the slices take turns instead of piling into every frame.
---@class MuiSlice
---@field period string
---@field fallback number
---@field due number
---@field run fun(nowMs: number)

---@type MuiSlice[]
local PERIODIC = {}
local frameTasks = {}

---@param run fun(nowMs: number, elapsedMs: number)
function Scheduler:EveryFrame( run )
	frameTasks[ #frameTasks + 1 ] = run
end

---@param task MuiSlice
function Scheduler:Periodic( task )
	PERIODIC[ #PERIODIC + 1 ] = task
end

-- Schedule after scripts have loaded. Ties use this order, independent of
-- the order in which the modules happened to bind their widgets.
local scheduled = false
local function schedule()
	if scheduled then return end
	scheduled = true
	for _, owner in ipairs( {
		E.Minimap, E.Player, E.Target, E.DataBars, E.ClassBar, E.Bars,
		E.AuraBars, E.Nameplates, E.Group, E.TestMode, E.Cast,
	} ) do
		if owner.Schedule then owner:Schedule( Scheduler ) end
	end
end

function Scheduler:RemoveFrame( run )
	for i = #frameTasks, 1, -1 do
		if frameTasks[ i ] == run then table.remove( frameTasks, i ) end
	end
end

function Scheduler.StartFrameTicker()
	schedule()
	Scheduler:RegisterFrameCallback( Scheduler.OnFrame )
end

local function slicePeriod( p )
	return (E.Config.profile and E.Config.profile[ p.period ]) or p.fallback
end

-- Every slice counts as having just run at timeMs (the tests align the
-- cadence with their clock through this).
function Scheduler.PeriodicAlign( timeMs )
	schedule()
	for i = 1, #PERIODIC do
		local p = PERIODIC[ i ]
		p.due = timeMs + slicePeriod( p )
	end
end

function Scheduler.OnFrame( elapsedMs, timeMs )
	-- /mui perf ring (Perf.lua): counts every frame, hidden UI included.
	if Diagnostics.PerfOnFrame then Diagnostics.PerfOnFrame( elapsedMs, timeMs ) end
	-- A new frame window for the unit-event coalescing (UnitEvents.lua); advances with
	-- the UI hidden too. The waiting repaints run in a delayed call of their own.
	if UnitEvents.PeNewFrame then UnitEvents.PeNewFrame() end
	if E.Visibility.uiHidden then return end
	if not UnitEvents.roleUnit.player then return end
	if E.Fixators.RefreshFixatorAnchors then E.Fixators.RefreshFixatorAnchors( timeMs ) end

	-- Clear the per-frame unit-class memo so it stays bounded and never outlives
	-- an object-id recycle (UnitInfo.unitClass caches GetClass within one pass).
	if E.Units.UnitClassFlush then E.Units.UnitClassFlush() end

	local nowMs = timeMs
	for i = 1, #frameTasks do frameTasks[ i ]( nowMs, elapsedMs ) end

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

function Scheduler:Register()
	self:Listen( "EVENT_SECOND_TIMER", function( owner, params ) owner.OnSecondTimer( params ) end )
	Scheduler.StartFrameTicker()
end

function Scheduler:Shutdown()
	self:UnregisterFrameCallback( Scheduler.OnFrame )
	PERIODIC, frameTasks = {}, {}
end
