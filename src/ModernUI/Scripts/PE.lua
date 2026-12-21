-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: PE — unit roles on oUF-Allods (Phase F)
--
-- The role machinery ("наш oUF" per docs/history/libace-migration.md §3) now rides the real
-- oUF-Allods framework: one logical oUF frame per role. The library owns unit
-- RESOLUTION (player/target via engine events, pet/tot via its 0.5s pollers),
-- the AceEvent v2 personal-event CLAIMS (token = frame; shared units share one
-- engine filter with any other consumer) and id-matched event delivery.
-- ModernUI's render layer is unchanged: frames carry NO lib elements — their
-- event handlers route into the same Init.lua handlers as before, and
-- PostUnitChanged drives the role's refresh exactly like monitorAssign did.
--
-- Kept as PUBLIC mirrors (dozens of modules read them every tick):
--   roleUnit[role]     — role -> current ObjectId (updated in PostUnitChanged)
--   unitWatchers[id]   — id -> { role = true } dispatch index for the GLOBAL
--                        event streams (level/dead are not PE-able; their
--                        Init.lua handlers call dispatchUnit)
--   roleRefresh[role]  — role -> refresh fn (Monitor.lua API unchanged)
--
-- setRoleUnit(role, id) stays the API for the MANUAL roles (partyN / raidN —
-- Party.lua/Raid.lua assign slots from the roster); for the fixed roles
-- (player/target/pet/tot) the resolvers own the binding and setRoleUnit is a
-- no-op (the old call sites for those are gone).
--------------------------------------------------------------------------------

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
function peNewFrame()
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
			local full = pendFull[ role ]
			cancelPending( role )
			local fn
			if full then
				lastFull[ role ] = peWindow
				fn = roleRefresh[ role ]
			else
				lastHp[ role ] = peWindow
				fn = roleHealth[ role ] or roleRefresh[ role ]
			end
			if fn and not uiHidden then
				n = n + 1
				local b = muiPerfB
				if b then local f = PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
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

-- The four personal events every role watches (PE_EVENTS, Globals.lua). oUF
-- hands a unit event to EVERY role frame bound to that unit, so each frame
-- refreshes its own role and nothing else. Going through dispatchUnit here
-- refreshed every role watching the id once per frame — when two roles share
-- a unit (ToT = player, a healer's target in the raid) one event cost two
-- refreshes of each.
local function peFrameHandler( frame, event, params )
	local b = muiPerfB
	if b then b.pe = b.pe + 1; b.duf = b.duf + 1 end
	-- Every buff display reads GetBuffs(id, true), which leaves out the buffs
	-- the client does not visualize: such a buff cannot change what we draw.
	if params and params.isNeedVisualize == false then return end
	local role = frame.role
	-- BardBuffs tracks the avatar's own buffs: once per event, from the
	-- player frame (its handlers check objectId themselves).
	if role == "player" then
		if event == "EVENT_OBJECT_BUFF_ADDED" or event == "EVENT_OBJECT_BUFF_REMOVED" then
			if OnBardBuffAddedOrRemoved then OnBardBuffAddedOrRemoved( params ) end
		elseif event == "EVENT_OBJECT_BUFF_CHANGED" then
			if OnBardBuffChanged then OnBardBuffChanged( params ) end
		end
	end
	if uiHidden then return end
	if (role == "player" or role == "target") and event ~= "EVENT_OBJECT_HEALTH_CHANGED"
		and auraBarsBuffChanged then auraBarsBuffChanged( frame.id ) end
	-- a health change repaints the HP part (roleHealth) where the role has one;
	-- a second one in the same window waits for the next frame (see peFlush)
	local fn
	if event == "EVENT_OBJECT_HEALTH_CHANGED" and roleHealth[ role ] then
		if lastHp[ role ] == peWindow or lastFull[ role ] == peWindow then
			pend( pendHp, role ); return
		end
		lastHp[ role ] = peWindow
		if pendFull[ role ] then pendHp[ role ] = nil else cancelPending( role ) end
		fn = roleHealth[ role ]
	else
		if lastFull[ role ] == peWindow then pend( pendFull, role ); return end
		lastFull[ role ] = peWindow
		cancelPending( role )
		fn = roleRefresh[ role ]
	end
	if fn then
		if b then local f = PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
		fn()
	end
end

-- Stable callback identity lets oUF deduplicate repeated avatar setup and
-- share the underlying claim when the druid targets themselves.
local function playerManaChanged( frame, _, params )
	if not params or params.id ~= frame.id or uiHidden or (muiTest and muiTest.class) then return end
	refreshClassBar()
	if settings.npClassResources then npUpdateResource() end
end

function syncPlayerManaEvent( frame, className )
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

	for _, e in ipairs( PE_EVENTS ) do
		frame:RegisterEvent( e, peFrameHandler )
	end
	-- Client 18.0 forms EVENT_OBJECT_MANA_CHANGED only for objects enrolled
	-- with a personal-event claim. The target always tracks its own MP.
	if role == "target" then
		frame:RegisterEvent( "EVENT_OBJECT_MANA_CHANGED", function( _, _, params )
			OnManaChanged( params )
		end )
	end

	frame.PostUnitChanged = function( self, id )
		cancelPending( role )
		lastFull[ role ], lastHp[ role ] = nil, nil
		-- maintain the legacy mirrors
		local old = roleUnit[ role ]
		if old ~= nil and unitWatchers[ old ] then
			unitWatchers[ old ][ role ] = nil
			if not next( unitWatchers[ old ] ) then unitWatchers[ old ] = nil end
		end
		roleUnit[ role ] = id
		if role == "player" then
			local class = id and unit.GetClass( id )
			syncPlayerManaEvent( self, class and class.className )
		end
		if role == "target" and E.bound then groupToolsTargetChanged() end
		if id ~= nil then
			local w = unitWatchers[ id ]
			if w then w[ role ] = true else unitWatchers[ id ] = { [role] = true } end
		end
		if auraBarsRoleChanged then auraBarsRoleChanged( role ) end
		-- refresh once on the unit change (monitorAssign parity)
		local fn = roleRefresh[ role ]
		if fn then
			local b = muiPerfB
			if b then local f = PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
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
	for n = 1, (PARTY_SLOTS or 5) do
		frames[ "party" .. n ] = oUF:Spawn( "party" .. n )
	end
	for n = 1, (RAID_SLOTS or 24) do
		frames[ "raid" .. n ] = oUF:Spawn( "raid" .. n )
	end
end )

-- role -> oUF frame (Core.lua module gates use it)
function roleFrame( role )
	return frames[ role ]
end

-- Manual slot assignment (partyN / raidN). Fixed roles are resolver-owned;
-- calls for them are ignored (their legacy call sites are gone).
function setRoleUnit( role, newId )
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
function dispatchUnit( id )
	local b = muiPerfB
	if b then b.du = b.du + 1; b.duf = b.duf + 1 end
	if uiHidden then return end
	if not id then return end
	local watchers = unitWatchers[ id ]
	if not watchers then return end
	for role in pairs( watchers ) do
		local fn = roleRefresh[ role ]
		if fn then
			if b then local f = PERF_ROLE_FIELD[ role ] if f then b[ f ] = b[ f ] + 1 end end
			fn()
		end
	end
end

-- The bundled oUF dispatcher belongs to this addon. Release all of its
-- personal claims (including shared player/target ids) and poll timers.
function shutdownRoleEvents()
	if flushRef then common.CancelDelayedCall( flushRef ); flushRef = nil end
	oUF:DisableFactory()
	oUF.dispatcher:CancelAllTimers()
	oUF.dispatcher:UnregisterAllEvents()
	for role, frame in pairs( frames ) do
		frame.PostUnitChanged = nil
		roleUnit[ role ], manualAssign[ role ] = nil, nil
	end
	for id in pairs( unitWatchers ) do unitWatchers[ id ] = nil end
end
