-- SPDX-License-Identifier: GPL-3.0-or-later

local Diagnostics = E.Diagnostics
local Formatting = E.Formatting
local Group = E.Group

--------------------------------------------------------------------------------
-- ModernUI :: Perf — the /mui perf probe
--
-- Now and then (after an alt-tab, say) the client flags an addon as "reducing
-- FPS" — EVENT_ADDON_REDUCE_PERFOMANCE. By the time the player sees the sign,
-- whatever caused it is gone. This probe keeps the last RING seconds of cheap
-- counters in a ring of one-second buckets and writes the recent ones to
-- mods.txt from that event's handler, so the log shows what ModernUI (and the
-- client's frame pacing) did in the seconds before the complaint.
--
-- Rules the counting sites follow:
--   * frame context (perfOnFrame) allocates nothing, calls no engine function
--     and never logs — logging is not allowed there;
--   * a counting site is `local b = muiPerfB if b then b.x = b.x + 1 end`, so
--     `/mui perf off` (muiPerfB = nil) turns every site into one nil test;
--   * the raw engine-stream counters (`/mui perf on`) are extra event handlers,
--     registered only while on — they cost deliveries, so they are opt-in.
--
-- Seconds are counted by summing the frame handler's elapsedMs, not by
-- dividing timeMs: the docs type timeMs as int64 and the rest of the addon only
-- ever subtracts it.
--------------------------------------------------------------------------------

local RING       = 64    -- seconds kept
local DUMP_AUTO  = 15    -- seconds written when the client complains
local DUMP_CMD   = 30    -- seconds written by /mui perf dump
local AUTO_GAP_MS = 10000 -- at most one automatic dump per this many ms
local SILENT_SECS = 3    -- second-timer ticks without a frame worth a log line

-- Bucket fields, all numbers. The order is the order of the dump line.
local FIELDS = {
	"fr", "elMax", "el100",     -- frames, max elapsedMs, frames over 100 ms
	"du", "duf", "duMax",       -- dispatchUnit calls; since last frame; max per frame
	"pe",                       -- personal-event frame-handler calls (oUF fan-out)
	"tk", "mm",                 -- 500 ms block runs, minimap refreshes
	"rPl", "rTg", "rTt", "rPt", "rPa", "rRa", -- role refreshes by role family
	"bk", "uc",                 -- roster bucket fires, UNITS_CHANGED full recomputes
	"np", "npMax",              -- nameplate reconciles, max candidates
	"auraReads", "auraPaints",  -- AuraBars snapshot reads and stack repaints
	"fpr", "fri",               -- FPS range changes, last range index
	"ev", "evf", "evMax",       -- raw deliveries (on); since last frame; max per frame
	"eHp", "eBf", "eBi", "eMn", "eMw", "eDd", "eLv", "eUc", "eNh",
}
local NF = #FIELDS

local ring = {}
for i = 1, RING do
	local b = { s = 0 }
	for k = 1, NF do b[ FIELDS[ k ] ] = 0 end
	ring[ i ] = b
end
local head       = 1
local accMs      = 0     -- elapsedMs not yet turned into a whole second
local secIndex   = 0     -- seconds since load (bucket key)
local frameTotal = 0     -- frames since load (the silence check reads it)
local rawOn      = false

-- Current bucket (State.lua; nil = probe off). The ring starts on.
Diagnostics.muiPerfB = ring[ head ]

-- role -> bucket field for the per-role refresh counters (UnitEvents.lua)
Diagnostics.PERF_ROLE_FIELD.player = "rPl"
Diagnostics.PERF_ROLE_FIELD.target = "rTg"
Diagnostics.PERF_ROLE_FIELD.tot    = "rTt"
Diagnostics.PERF_ROLE_FIELD.pet    = "rPt"
for n = 1, E.Roster.PARTY_SLOTS do Diagnostics.PERF_ROLE_FIELD[ Group.PARTY_ROLE_KEYS[ n ] ] = "rPa" end
for n = 1, Group.RAID_SLOTS  do Diagnostics.PERF_ROLE_FIELD[ Group.RAID_ROLE_KEYS[ n ] ]  = "rRa" end

local function advance()
	head = head % RING + 1
	secIndex = secIndex + 1
	local b = ring[ head ]
	for k = 1, NF do b[ FIELDS[ k ] ] = 0 end
	b.s = secIndex
	return b
end

-- First statement of OnFrame (before its uiHidden / no-avatar returns), so
-- frames are counted whatever the UI state.
function Diagnostics.PerfOnFrame( elapsedMs, _timeMs )
	local b = Diagnostics.muiPerfB
	if not b then return end
	frameTotal = frameTotal + 1
	-- close the "since last frame" windows on the bucket they accrued in
	if b.duf > b.duMax then b.duMax = b.duf end
	b.duf = 0
	if b.evf > b.evMax then b.evMax = b.evf end
	b.evf = 0
	local el = tonumber( elapsedMs ) or 0
	accMs = accMs + el
	if accMs >= 1000 then
		local n = math.floor( accMs / 1000 )
		accMs = accMs - n * 1000
		if n > RING then n = RING end
		for _ = 1, n do b = advance() end
		Diagnostics.muiPerfB = b
	end
	b.fr = b.fr + 1
	if el > b.elMax then b.elMax = el end
	if el > 100 then b.el100 = b.el100 + 1 end
end

------------------------------------------------------------------ logging
-- ASCII only: mods.txt writes Cyrillic as '?'.
local function log( m ) common.LogInfo( "ModernUI", m ) end

local LEGEND = "[perf] legend: fr frames | el max elapsed ms/frames>100ms"
	.. " | du dispatchUnit calls/max unit-event handler calls per frame (PE + du)"
	.. " | pe PE role-frame handler calls | tk 500ms ticks"
	.. " | mm minimap | r refreshes player,target,tot,pet,party,raid"
	.. " | bk roster bucket/units-changed recomputes | np reconciles/max candidates"
	.. " | fps range changes/last index | ev raw deliveries/max per frame (on)"
	.. " | hp bf/invisible mn/watched dd lv uc nh"
	.. " | aura reads/paints"

local function bucketLine( b )
	return string.format(
		"[perf] s=%d fr=%d el=%d/%d du=%d/%d pe=%d tk=%d mm=%d r=%d,%d,%d,%d,%d,%d"
		.. " bk=%d/%d np=%d/%d fps=%d/%d ev=%d/%d hp=%d bf=%d/%d mn=%d/%d dd=%d lv=%d uc=%d nh=%d aura=%d/%d",
		b.s, b.fr, b.elMax, b.el100, b.du, b.duMax, b.pe, b.tk, b.mm,
		b.rPl, b.rTg, b.rTt, b.rPt, b.rPa, b.rRa,
		b.bk, b.uc, b.np, b.npMax, b.fpr, b.fri, b.ev, b.evMax,
		b.eHp, b.eBf, b.eBi, b.eMn, b.eMw, b.eDd, b.eLv, b.eUc, b.eNh, b.auraReads, b.auraPaints )
end

-- Oldest first; buckets from before load (s == 0) are skipped.
local function dumpLast( n )
	log( LEGEND )
	if n > RING then n = RING end
	for i = n - 1, 0, -1 do
		local b = ring[ (head - 1 - i) % RING + 1 ]
		if b.s > 0 then log( bucketLine( b ) ) end
	end
end

local function fpsText()
	local f = common.GetFPSData and common.GetFPSData()
	if type( f ) ~= "table" then return "?" end
	return string.format( "%.0f/%.0f/%.0f", f.avg or -1, f.min or -1, f.instant or -1 )
end

-- GetAbsTimeMs is latched per frame. Use the local clock for elapsed
-- wall time inside a single startup event, and log only outside OnFrame.
function Diagnostics.StartupTime()
	return common.GetLocalDateTimeMs and tonumber( common.GetLocalDateTimeMs() ) or 0
end

function Diagnostics.StartupReport( phase, start, split, finish )
	log( string.format( "[perf] START phase=%s firstMs=%d secondMs=%d totalMs=%d fps=%s",
		phase, split - start, finish - split, finish - start, fpsText() ) )
end

------------------------------------------------------------ engine complaints
local reduceBy   = {}     -- sysName -> { n, timeMs, dFps }
local reduceOrder = {}    -- sysNames in first-seen order
local lastAutoDumpMs = nil

local function sysNameText( v )
	if v == nil then return "?" end
	if type( v ) == "string" then return v end
	return userMods.FromWString( v ) or "?"
end

function Diagnostics.OnPerfReducePerformance( params )
	if not params then return end
	local name  = sysNameText( params.sysName )
	local t     = tonumber( params.timeMs ) or 0
	local dFps  = tonumber( params.deltaFps ) or 0
	local mdFps = tonumber( params.maxDeltaFps ) or 0
	local r = reduceBy[ name ]
	if not r then
		r = { n = 0, timeMs = 0, dFps = 0 }
		reduceBy[ name ] = r
		reduceOrder[ #reduceOrder + 1 ] = name
	end
	r.n = r.n + 1
	if t > r.timeMs then r.timeMs = t end
	if mdFps > r.dFps then r.dFps = mdFps end
	if dFps > r.dFps then r.dFps = dFps end

	log( string.format( "[perf] REDUCE sys=%s timeMs=%.2f dFps=%.1f maxDFps=%.1f fps=%s s=%d",
		name, t, dFps, mdFps, fpsText(), secIndex ) )
	if not Diagnostics.muiPerfB then return end
	local now = common.GetAbsTimeMs()
	if lastAutoDumpMs and (now - lastAutoDumpMs) < AUTO_GAP_MS then return end
	lastAutoDumpMs = now
	dumpLast( DUMP_AUTO )
end

function Diagnostics.OnPerfFpsRangeChanged( params )
	local b = Diagnostics.muiPerfB
	if not b then return end
	b.fpr = b.fpr + 1
	b.fri = tonumber( params and params.rangeIndex ) or -1
	if rawOn then
		log( string.format( "[perf] fps range %d/%d s=%d", b.fri,
			tonumber( params and params.rangeMax ) or -1, secIndex ) )
	end
end

------------------------------------------------------------ frame silence
-- The engine drops an addon's frame handler after 100 overruns, and a
-- minimized client may stop calling it at all. EVENT_SECOND_TIMER is an event,
-- so it can tell — and log — when frames stopped and for how long.
local lastFrameTotal, silentSecs = -1, 0

-- Roster buckets and aura events may run in frame context. Accumulate
-- creation bursts until EVENT_SECOND_TIMER, where logging is permitted.
local groupInit = {}
function Diagnostics.RecordGroupInit( phase, start, created )
	if created == 0 then return end
	local elapsed = Diagnostics.StartupTime() - start
	local sample = groupInit[ phase ]
	if not sample then
		sample = { count = 0, ms = 0 }
		groupInit[ phase ] = sample
	end
	sample.count, sample.ms = sample.count + created, sample.ms + elapsed
end

function Diagnostics.PerfOnSecond()
	for phase, sample in pairs( groupInit ) do
		log( string.format( "[perf] START phase=%s created=%d totalMs=%d", phase, sample.count, sample.ms ) )
		groupInit[ phase ] = nil
	end
	if not Diagnostics.muiPerfB then return end
	if frameTotal == lastFrameTotal then
		silentSecs = silentSecs + 1
		return
	end
	if silentSecs >= SILENT_SECS then
		log( string.format( "[perf] no frames for %d s (s=%d fps=%s)",
			silentSecs, secIndex, fpsText() ) )
	end
	silentSecs = 0
	lastFrameTotal = frameTotal
end

------------------------------------------------------------ raw streams (on)
local function rawHit( b, field )
	b[ field ] = b[ field ] + 1
	b.ev  = b.ev + 1
	b.evf = b.evf + 1
end

local function counter( field )
	return function( _params )
		local b = Diagnostics.muiPerfB
		if b then rawHit( b, field ) end
	end
end

local function onRawBuff( params )
	local b = Diagnostics.muiPerfB
	if not b then return end
	rawHit( b, "eBf" )
	if params and params.isNeedVisualize == false then b.eBi = b.eBi + 1 end
end

local function onRawMana( params )
	local b = Diagnostics.muiPerfB
	if not b then return end
	rawHit( b, "eMn" )
	if params and params.id and E.UnitEvents.unitWatchers[ params.id ] then b.eMw = b.eMw + 1 end
end

local function onRawUiToggle( params )
	if not params then return end
	log( string.format( "[perf] ui toggle hide=%s s=%d",
		tostring( params.hide and true or false ), secIndex ) )
end

-- Registered and unregistered with identical arguments (the engine requires
-- it). No filter and registerPersonal=false: the probe must not enable any
-- personal event itself — it sees exactly the stream AceEvent already gets.
local RAW = {
	{ "EVENT_OBJECT_HEALTH_CHANGED",  counter( "eHp" ) },
	{ "EVENT_OBJECT_BUFF_ADDED",      onRawBuff },
	{ "EVENT_OBJECT_BUFF_REMOVED",    onRawBuff },
	{ "EVENT_OBJECT_BUFF_CHANGED",    onRawBuff },
	{ "EVENT_OBJECT_MANA_CHANGED",    onRawMana },
	{ "EVENT_UNIT_DEAD_CHANGED",      counter( "eDd" ) },
	{ "EVENT_UNIT_LEVEL_CHANGED",     counter( "eLv" ) },
	{ "EVENT_UNITS_CHANGED",          counter( "eUc" ) },
	{ "EVENT_OBJECTS_HEALTH_CHANGED", counter( "eNh" ) },
	{ "EVENT_INTERFACE_TOGGLE",       onRawUiToggle },
}

local function setRaw( on )
	if on == rawOn then return end
	rawOn = on
	for i = 1, #RAW do
		local ev, fn = RAW[ i ][ 1 ], RAW[ i ][ 2 ]
		if on then
			common.RegisterEventHandler( fn, ev, nil, false )
		else
			common.UnRegisterEventHandler( fn, ev, nil, false )
		end
	end
end

------------------------------------------------------------ /mui perf buffs
-- Phase 2 wants object.GetBuffsInfo(ids, true) in place of N GetBuffInfo
-- calls. Its docs promise the same table format; this checks that on the live
-- client for the avatar's visible buffs — above all whether `id` is there.
local function sortedKeys( t )
	local keys = {}
	for k in pairs( t ) do keys[ #keys + 1 ] = tostring( k ) end
	table.sort( keys )
	return keys
end

local function diagBuffs()
	if not avatar.IsExist() then log( "[perf] buffs: no avatar" ); return end
	local myId = avatar.GetId()
	local ids = object.GetBuffs( myId, true )
	if type( ids ) ~= "table" or #ids == 0 then log( "[perf] buffs: none visible" ); return end
	local batch = object.GetBuffsInfo( ids, true )
	local hits, withId, sameKeys, diff = 0, 0, 0, {}
	for i = 1, #ids do
		local one = object.GetBuffInfo( ids[ i ] )
		local two = type( batch ) == "table" and batch[ ids[ i ] ] or nil
		if two then
			hits = hits + 1
			if two.id ~= nil then withId = withId + 1 end
			if one then
				local a = table.concat( sortedKeys( one ), "," )
				local c = table.concat( sortedKeys( two ), "," )
				if a == c then
					sameKeys = sameKeys + 1
				elseif #diff < 2 then
					diff[ #diff + 1 ] = "one{" .. a .. "} batch{" .. c .. "}"
				end
			end
		end
	end
	log( string.format( "[perf] buffs n=%d batchHits=%d batchWithId=%d sameKeys=%d",
		#ids, hits, withId, sameKeys ) )
	for i = 1, #diff do log( "[perf] buffs diff " .. diff[ i ] ) end
end

------------------------------------------------------------ /mui perf
local function status()
	local parts = {}
	for i = 1, #reduceOrder do
		local name = reduceOrder[ i ]
		local r = reduceBy[ name ]
		parts[ #parts + 1 ] = string.format( "%s n=%d t=%.2f dfps=%.1f",
			name, r.n, r.timeMs, r.dFps )
	end
	local line = string.format( "[perf] ring=%s raw=%s s=%d frames=%d reduce: %s",
		Diagnostics.muiPerfB and "on" or "off", rawOn and "on" or "off", secIndex, frameTotal,
		#parts > 0 and table.concat( parts, "; " ) or "none" )
	log( line )
	Formatting.ChatSay( "notice", line )
end

-- /mui perf [on|off|dump|buffs]
function Diagnostics.DiagPerf( arg )
	if arg == "on" then
		Diagnostics.muiPerfB = ring[ head ]
		setRaw( true )
		Formatting.ChatSay( "notice", "[perf] on: ring + raw event counters" )
	elseif arg == "off" then
		setRaw( false )
		Diagnostics.muiPerfB = nil
		Formatting.ChatSay( "notice", "[perf] off" )
	elseif arg == "dump" then
		dumpLast( DUMP_CMD )
		Formatting.ChatSay( "notice", "[perf] dump -> mods.txt" )
	elseif arg == "buffs" then
		diagBuffs()
		Formatting.ChatSay( "notice", "[perf] buffs -> mods.txt" )
	else
		status()
	end
end

function Diagnostics.PerfStopRaw() setRaw( false ) end
