-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars
local ClassBar = E.ClassBar
local Diagnostics = E.Diagnostics
local UnitEvents = E.UnitEvents
local Visibility = E.Visibility

local oUF = LibStub( "oUF-Allods" )

local frames = {}        -- role -> oUF frame
local manualAssign = {}  -- role -> ObjectId (partyN / raidN slots)

-- token -> role: 'targettarget' plays the legacy 'tot' role name
local function roleOf( unitToken )
	if unitToken == "targettarget" then return "tot" end
	return unitToken
end

-- manual resolver for the roster slots: Party.lua/Raid.lua push ids in
oUF:RegisterUnitResolver( {
	match   = function( u ) return u:match( "^party%d+$" ) or u:match( "^raid%d+$" ) end,
	resolve = function( u ) return manualAssign[ u ] end,
	-- no events / no poll: setRoleUnit() forces re-resolution explicitly
} )

-- Coalescing. The first event of a kind (health / everything else) for a role
-- in one frame window repaints at once; more of the same kind in that window
-- only queue the role, and a delayed call a frame later repaints each waiting
-- role once, oldest first, PE_FLUSH_CAP per call (another call follows while
-- roles wait). At 60 FPS almost nothing waits. At 2 FPS behind an alt-tab, or
-- when the client hands over a backlog, a role costs one repaint per kind per
-- frame instead of one per event. An immediate repaint shows the current
-- state, so it also settles whatever of that kind the role still had waiting.
-- The flush is a DelayedCall of its own, not part of OnFrame: the frame
-- handler is the one call with a hard 5 ms limit (100 overruns and the engine
-- drops it), and the flush must not stack on the 500 ms block there.
local PE_FLUSH_CAP = 6
local peWindow = 0
local roleAura = {}

function UnitEvents.MonitorAura( role, handler )
	roleAura[ role ] = handler
end

local lastHp, lastFull = {}, {}   -- role -> window of its last immediate repaint
local pendHp, pendFull = {}, {}   -- role -> true while a repaint waits
local pendQueue, pendIndex = {}, {} -- FIFO and each waiting role's position
local pendHead, pendTail = 1, 0
local flushRef = nil              -- the scheduled flush, if any

local flushPending

local function scheduleFlush()
	if not flushRef then flushRef = common.DelayedCall( 1, flushPending ) end
end

local function pend( set, role )
	if not pendIndex[ role ] then
		pendTail = pendTail + 1
		pendQueue[ pendTail ], pendIndex[ role ] = role, pendTail
	end
	set[ role ] = true
	scheduleFlush()
end

local function cancelPending( role )
	local index = pendIndex[ role ]
	if not index then return end
	pendQueue[ index ], pendIndex[ role ] = nil, nil
	pendFull[ role ], pendHp[ role ] = nil, nil
end

-- A new frame window (OnFrame, first thing; cheap).
function UnitEvents.PeNewFrame()
	peWindow = peWindow + 1
end

-- Repaint up to PE_FLUSH_CAP waiting roles; a waiting full refresh covers a
-- waiting health one. With the UI hidden the waiting repaints are dropped:
-- un-hiding repaints everything.
flushPending = function()
	flushRef = nil
	local n = 0
	while pendHead <= pendTail and n < PE_FLUSH_CAP do
		local role = pendQueue[ pendHead ]
		pendHead = pendHead + 1
		if role then
			local full, health = pendFull[ role ], pendHp[ role ]
			cancelPending( role )
			local fn
			if full then
				lastFull[ role ] = peWindow
				fn = (not health and roleAura[ role ]) or UnitEvents.roleRefresh[ role ]
			else
				lastHp[ role ] = peWindow
				fn = UnitEvents.roleHealth[ role ] or UnitEvents.roleRefresh[ role ]
			end
			if fn and not Visibility.uiHidden then
				n = n + 1
				local b = Diagnostics.muiPerfB
				if b then local f = Diagnostics.PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
				fn()
			end
		end
	end
	if pendHead > pendTail then
		pendHead, pendTail = 1, 0
	else
		scheduleFlush()
	end
end

-- The four personal events every role watches (PE_EVENTS, State.lua). oUF
-- hands a unit event to EVERY role frame bound to that unit, so each frame
-- refreshes its own role and nothing else. Going through dispatchUnit here
-- refreshed every role watching the id once per frame — when two roles share
-- a unit (ToT = player, a healer's target in the raid) one event cost two
-- refreshes of each.
local function peFrameHandler( frame, event, params )
	local b = Diagnostics.muiPerfB
	if b then b.pe = b.pe + 1; b.duf = b.duf + 1 end
	-- Every buff display reads GetBuffs(id, true), which leaves out the buffs
	-- the client does not visualize: such a buff cannot change what we draw.
	if params and params.isNeedVisualize == false then return end
	local role = frame.role
	-- BardBuffs tracks the avatar's own buffs: once per event, from the
	-- player frame (its handlers check objectId themselves).
	if role == "player" then
		if ClassBar.liveClass == "STALKER" and event ~= "EVENT_OBJECT_HEALTH_CHANGED" then
			ClassBar.OnWoundBuff( event, params )
		end
		if event == "EVENT_OBJECT_BUFF_ADDED" or event == "EVENT_OBJECT_BUFF_REMOVED" then
			if ClassBar.OnBardBuffAddedOrRemoved then ClassBar.OnBardBuffAddedOrRemoved( params ) end
		elseif event == "EVENT_OBJECT_BUFF_CHANGED" then
			if ClassBar.OnBardBuffChanged then ClassBar.OnBardBuffChanged( params ) end
		end
	end
	if Visibility.uiHidden then return end
	if (role == "player" or role == "target") and event ~= "EVENT_OBJECT_HEALTH_CHANGED"
		and AuraBars.AuraBarsBuffChanged then AuraBars.AuraBarsBuffChanged( frame.id ) end
	-- a health change repaints the HP part (roleHealth) where the role has one;
	-- a second one in the same window waits for the next frame (see peFlush)
	local fn
	if event == "EVENT_OBJECT_HEALTH_CHANGED" and UnitEvents.roleHealth[ role ] then
		if lastHp[ role ] == peWindow or lastFull[ role ] == peWindow then
			pend( pendHp, role ); return
		end
		lastHp[ role ] = peWindow
		if pendFull[ role ] then pendHp[ role ] = nil else cancelPending( role ) end
		fn = UnitEvents.roleHealth[ role ]
	else
		if lastFull[ role ] == peWindow then pend( pendFull, role ); return end
		-- An aura-only repaint must never consume a queued health update.
		fn = (not pendHp[ role ] and roleAura[ role ]) or UnitEvents.roleRefresh[ role ]
		lastFull[ role ] = peWindow
		cancelPending( role )
	end
	if fn then
		if b then local f = Diagnostics.PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
		fn()
	end
end

-- Stable callback identity lets oUF deduplicate repeated avatar setup and
-- share the underlying claim when the druid targets themselves.
local function playerManaChanged( frame, _, params )
	if not params or params.id ~= frame.id or Visibility.uiHidden then return end
	ClassBar.RefreshClassBar( true )
	if E.Config.profile.npClassResources then E:SendMessage( "MUI_RESOURCES_CHANGED" ) end
end

function UnitEvents.SyncPlayerManaEvent( frame, className )
	if not frame then return end
	if className == "DRUID" then
		frame:RegisterEvent( "EVENT_OBJECT_MANA_CHANGED", playerManaChanged )
	else
		frame:UnregisterEvent( "EVENT_OBJECT_MANA_CHANGED", playerManaChanged )
	end
end

oUF:RegisterStyle( "ModernUI", function( frame, unitToken )
	local role = roleOf( unitToken )
	frame.role = role
	-- visibility is the render layer's business (settings toggles), not oUF's
	frame.autoVisibility = false
	-- pet/tot poll only re-resolves the unit; the 500ms tick keeps calling
	-- refreshPet/refreshToT itself, exactly like before
	frame.fullUpdateOnPoll = false

	for _, e in ipairs( UnitEvents.PE_EVENTS ) do
		frame:RegisterEvent( e, peFrameHandler )
	end
	-- Client 18.0 forms EVENT_OBJECT_MANA_CHANGED only for objects enrolled
	-- with a personal-event claim. The target always tracks its own MP.
	if role == "target" then
		frame:RegisterEvent( "EVENT_OBJECT_MANA_CHANGED", function( _, _, params )
			E.Target.OnManaChanged( params )
		end )
	end

	frame.PostUnitChanged = function( self, id )
		cancelPending( role )
		lastFull[ role ], lastHp[ role ] = nil, nil
		-- maintain the legacy mirrors
		local old = UnitEvents.roleUnit[ role ]
		if old ~= nil and UnitEvents.unitWatchers[ old ] then
			UnitEvents.unitWatchers[ old ][ role ] = nil
			if not next( UnitEvents.unitWatchers[ old ] ) then UnitEvents.unitWatchers[ old ] = nil end
		end
		UnitEvents.roleUnit[ role ] = id
		if role == "player" then
			local class = id and unit.GetClass( id )
			UnitEvents.SyncPlayerManaEvent( self, class and class.className )
		end
		if role == "target" and E.bound then E.Group.GroupToolsTargetChanged() end
		if id ~= nil then
			local w = UnitEvents.unitWatchers[ id ]
			if w then w[ role ] = true else UnitEvents.unitWatchers[ id ] = { [role] = true } end
		end
		if AuraBars.AuraBarsRoleChanged then AuraBars.AuraBarsRoleChanged( role ) end
		-- refresh once on the unit change (monitorAssign parity)
		local fn = UnitEvents.roleRefresh[ role ]
		if fn then
			local b = Diagnostics.muiPerfB
			if b then local f = Diagnostics.PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
			fn()
		end
	end
end )

oUF:Factory( function()
	oUF:SetActiveStyle( "ModernUI" )
	frames.player = oUF:Spawn( "player" )
	frames.target = oUF:Spawn( "target" )
	frames.pet    = oUF:Spawn( "pet" )
	frames.tot    = oUF:Spawn( "targettarget" )
	for n = 1, (E.Roster.PARTY_SLOTS or 5) do
		frames[ "party" .. n ] = oUF:Spawn( "party" .. n )
	end
	for n = 1, (E.Group.RAID_SLOTS or 24) do
		frames[ "raid" .. n ] = oUF:Spawn( "raid" .. n )
	end
end )

-- role -> oUF frame (Engine.lua module gates use it)
function UnitEvents.RoleFrame( role )
	return frames[ role ]
end

-- Manual slot assignment (partyN / raidN). Fixed roles are resolver-owned;
-- calls for them are ignored (their legacy call sites are gone).
function UnitEvents.SetRoleUnit( role, newId )
	local frame = frames[ role ]
	if not frame then return end
	if not (role:match( "^party%d+$" ) or role:match( "^raid%d+$" )) then return end
	-- The roster can name an id before oUF can bind its world object.
	if manualAssign[ role ] == newId and frame.id == newId then return end
	manualAssign[ role ] = newId
	frame:ForceUpdate() -- re-resolve: claims move, PostUnitChanged mirrors + refreshes
end

-- Dispatch for the GLOBAL (non-PE) event streams — the level / dead handlers
-- in Init.lua call this.
function UnitEvents.DispatchUnit( id )
	local b = Diagnostics.muiPerfB
	if b then b.du = b.du + 1; b.duf = b.duf + 1 end
	if Visibility.uiHidden then return end
	if not id then return end
	local watchers = UnitEvents.unitWatchers[ id ]
	if not watchers then return end
	for role in pairs( watchers ) do
		local fn = UnitEvents.roleRefresh[ role ]
		if fn then
			if b then local f = Diagnostics.PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
			fn()
		end
	end
end

-- The bundled oUF dispatcher belongs to this addon. Release all of its
-- personal claims (including shared player/target ids) and poll timers.
function UnitEvents.ShutdownRoleEvents()
	if flushRef then common.CancelDelayedCall( flushRef ); flushRef = nil end
	oUF:DisableFactory()
	oUF.dispatcher:CancelAllTimers()
	oUF.dispatcher:UnregisterAllEvents()
	for role, frame in pairs( frames ) do
		frame.PostUnitChanged = nil
		UnitEvents.roleUnit[ role ], manualAssign[ role ] = nil, nil
	end
	for id in pairs( UnitEvents.unitWatchers ) do UnitEvents.unitWatchers[ id ] = nil end
end

function UnitEvents.Monitor( role, refreshFn )
	if not role or type( refreshFn ) ~= "function" then return end
	UnitEvents.roleRefresh[ role ] = refreshFn
end

-- The role's health-only repaint for EVENT_OBJECT_HEALTH_CHANGED (UnitEvents.lua);
-- without one the health event takes the full refresh.
function UnitEvents.MonitorHealth( role, healthFn )
	if not role or type( healthFn ) ~= "function" then return end
	UnitEvents.roleHealth[ role ] = healthFn
end

function UnitEvents.MonitorAssign( role, id )
	if not role then return end
	UnitEvents.SetRoleUnit( role, id )
	local fn = UnitEvents.roleRefresh[ role ]
	if fn then fn() end
end

function UnitEvents.MonitorId( role )
	return role and UnitEvents.roleUnit[ role ] or nil
end

function UnitEvents.MonitorRefresh( role )
	local fn = role and UnitEvents.roleRefresh[ role ]
	if fn then fn() end
end

function UnitEvents:Shutdown()
	UnitEvents.ShutdownRoleEvents()
end
