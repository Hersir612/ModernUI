-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars
local Auras = E.Auras
local Bars = E.Bars
local Config = E.Config
local Formatting = E.Formatting
local Group = E.Group
local Player = E.Player
local Target = E.Target
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Units = E.Units
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: BuffSlots
--------------------------------------------------------------------------------

local BUFF_POOL_KEY = "BuffSlot"

-- Slot sizing: regular buffs/debuffs render at SLOT_SZ; the target's debuffs
-- cast by the player render at SLOT_SZ_OWN (anchored to the same bottom line
-- so larger slots stick up). Cumulative posX is recomputed in refreshBuffSlots
-- so a row of mixed sizes packs together with constant GAP.
local SLOT_SZ      = 24
local SLOT_SZ_OWN  = 32
local GAP          = 4
-- Default baseY for legacy callers that don't pass one (target frame inside
-- TargetGroup uses Y=94). Per-list baseY is captured by bindBuffSlots and
-- read back in refreshBuffSlots from slotList.baseY.
local BASE_Y       = 94

-- Place a slot at (cumX, posY) with the given size. Returns the next cumX.
-- gap defaults to module GAP; callers with denser strips (raid 10px icons)
-- pass a smaller value so 10 slots still fit a 130px-wide raid row.
-- The Get/Set round trip only runs when the slot moves or resizes: a steady
-- strip used to re-place every occupied slot on every refresh (two widget
-- calls and a placement table each). This is the only writer of a strip slot's
-- placement after bindBuffSlots, and a rebind builds fresh records, so the
-- remembered position cannot go stale.
local function _placeSlot( rec, cumX, posY, sz, gap )
	local st = rec.state
	if st.placeX ~= cumX or st.placeY ~= posY or st.placeSz ~= sz then
		local p = rec.slot:GetPlacementPlain()
		if type( p ) == "table" then
			p.posX, p.highPosX = cumX, cumX
			p.posY, p.highPosY = posY, posY
			p.sizeX, p.sizeY   = sz,   sz
			rec.slot:SetPlacementPlain(p)
			st.placeX, st.placeY, st.placeSz = cumX, posY, sz
		end
	end
	return cumX + sz + (gap or GAP)
end

-- Tint a buff icon only when the colour differs, by value, from the one this
-- record last set (st.tintR..tintA; nil until the first write). The tint is a
-- setting — constant between edits, and edited in place — yet it was re-set on
-- every buff change of every slot. Shared by the strip, the group aspect slot
-- and the aura bars (hence global: they are separate chunks).
function Auras.SetBuffTint( w, st, c )
	if st.tintR ~= c.r or st.tintG ~= c.g or st.tintB ~= c.b or st.tintA ~= c.a then
		st.tintR, st.tintG, st.tintB, st.tintA = c.r, c.g, c.b, c.a
		w:SetBackgroundColor( c )
	end
end

-- Show/hide a slot's stack or time text only on a change (stackShown /
-- timeShown on the record state; nil until the first write).
local function _showText( w, st, key, on )
	if st[ key ] ~= on then
		st[ key ] = on
		w:Show( on )
	end
end

-- Apply buff content to a slot record (texture, color, stack, time, state).
-- Slot tint stays at settings.colors.buffPositive (white = no tint) for both
-- positive buffs and negative debuffs — the icon's own colors carry the
-- meaning, the tint just identifies "is something there". Position in the
-- layout (debuffs in the bottom row / sized differently) already conveys
-- buff-vs-debuff visually.
local timerLabels = {} -- keyed by the bounded labels from fmtRemainingMs
local function updateBuffTime( rec, time, nowMs, enabled )
	if time then
		if enabled and rec.state.expiresAt > 0 then
			local remMs = rec.state.expiresAt - nowMs
			-- fmtRemainingMs is integer-seconds-granular (math.floor); a
			-- key of math.floor(remMs/1000) catches that exactly. Negative
			-- remMs (expired-but-not-yet-cleaned-up) collapses to -1 so
			-- the boundary "0s" → "" transition still recomputes.
			local secs = (remMs > 0) and math.floor( remMs / 1000 ) or -1
			if rec.state.lastSecs ~= secs then
				rec.state.lastSecs = secs
				local s = Units.FmtRemainingMs( remMs )
				if rec.state.timeText ~= s then
					rec.state.timeText = s
					if not timerLabels[ s ] then timerLabels[ s ] = userMods.ToWString( s ) end
					time:SetVal( "text", timerLabels[ s ] )
				end
			end
			_showText( time, rec.state, "timeShown", true )
		else
			rec.state.timeText = nil
			rec.state.lastSecs = nil
			_showText( time, rec.state, "timeShown", false )
		end
	end
end

local function _applyBuff( rec, info, nowMs, layout )
	if rec.state.buffId ~= info.id then
		rec.slot:SetBackgroundTexture(info.texture)
	end
	local tint = layout and layout.groupTint and layout.groupTint[ info.id ] or Config.profile.colors.buffPositive
	Auras.SetBuffTint( rec.slot, rec.state, tint )
	local opacity = layout and layout.groupOpacity
	if opacity and opacity ~= rec.state.opacity then
		rec.state.opacity = opacity
		rec.slot:SetFade( opacity )
	end
	-- Skip the Show(true) C++ crossing when the slot is already visible (a
	-- steadily-occupied slot pays one bool compare per tick instead). Mirrors
	-- Bars.lua _absorbCache's c.shown guard.
	if rec.state.shown ~= true then
		rec.state.shown = true
		rec.slot:Show(true)
	end
	rec.state.buffId     = info.id
	rec.state.expiresAt  = (info.remainingMs and info.remainingMs > 0)
		and (nowMs + info.remainingMs) or 0
	rec.state.stackCount = info.stackCount or 0
	-- Per-slot text caches. Two tiers:
	--   * lastStackCount / lastSecs : numeric snapshots of the input that
	--     drive the rendered text. Compared BEFORE we allocate the string
	--     so the cache hit costs one integer compare instead of a fresh
	--     tostring() / fmtRemainingMs() call.
	--   * stackText / timeText : the rendered strings themselves. Acts as
	--     a second-line guard for any external code path that nudges the
	--     widget text without going through here (none today, but cheap
	--     belt-and-suspenders).
	-- Buff timers tick at second precision so on a 30s buff the cache hits
	-- ~29 out of every 30 invocations for time text; tens-thresholds are
	-- equally stable for stacks.
	if rec.stack then
		if rec.state.stackCount > 1 then
			if rec.state.lastStackCount ~= rec.state.stackCount then
				rec.state.lastStackCount = rec.state.stackCount
				local s = tostring( rec.state.stackCount )
				rec.state.stackText = s
				rec.stack:SetVal( "text", userMods.ToWString( s ) )
			end
			_showText( rec.stack, rec.state, "stackShown", true )
		else
			rec.state.stackText      = nil
			rec.state.lastStackCount = nil
			_showText( rec.stack, rec.state, "stackShown", false )
		end
	end
	if layout and layout.groupLimit then
		updateBuffTime( rec, rec.groupTime, nowMs, layout.groupTimers )
	else
		updateBuffTime( rec, rec.time, nowMs, true )
	end
end

local function _hideSlot( rec )
	-- Skip the Show(false) C++ crossing when the slot is already hidden (a
	-- steady-empty strip slot pays one bool compare per tick). The pure-Lua
	-- resets below always run, so an external Show(false) that desynced
	-- `shown` still leaves the record clean. Mirrors Bars.lua _absorbHide.
	if rec.state.shown ~= false then
		rec.state.shown = false
		rec.slot:Show(false)
	end
	rec.state.buffId          = nil
	rec.state.expiresAt       = 0
	rec.state.stackCount      = 0
	-- Drop cached text + tier-1 numeric snapshots so the next _applyBuff
	-- forces a fresh SetVal even on identical inputs.
	rec.state.stackText       = nil
	rec.state.timeText        = nil
	rec.state.lastStackCount  = nil
	rec.state.lastSecs        = nil
end

local function createBuffSlot( group, desc, prefix, i, small, groupTime )
	local clone = Widgets.PoolAcquire( BUFF_POOL_KEY, group ) or group:CreateChildByDesc( desc )
	if not (clone and clone.IsValid and clone:IsValid()) then return end
	clone:SetName( prefix .. i )
	local rec = {
		slot  = clone,
		stack = clone:GetChildChecked( "BuffStackText", false ),
		time  = clone:GetChildChecked( "BuffTimeText", false ),
		state = { expiresAt = 0, stackCount = 0, shown = false },
	}
	if groupTime then rec.groupTime = rec.time end
	if small then
		if rec.stack then rec.stack:Show( false ); rec.stack = nil end
		if rec.time then rec.time:Show( false ); rec.time = nil end
	end
	clone:Show( false )
	return rec
end

function Auras.BindBuffSlots( group, prefix, outList, count, splitRows, baseY, slotSize, slotGap, baseX, lazy )
	if not group then return end
	local template = group:GetChildChecked( "BuffSlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	local n = count or (Config.profile and Config.profile.maxBuffs) or 10
	if n < 1 then n = 1 elseif n > Auras.MAX_BUFF_SLOTS then n = Auras.MAX_BUFF_SLOTS end

	-- Per-list slot sizing. Raid frames pack a 10px strip into the 130×38
	-- row; the default 24px slots are used by player / target / ToT.
	local sz = slotSize or SLOT_SZ
	local gp = slotGap  or GAP

	-- baseY is the row 1 Y inside the parent container. For target buffs
	-- inside TargetGroup it's 94 (legacy layout); for the player buffs frame
	-- (a dedicated draggable container) it's 0.
	local by   = baseY or BASE_Y

	-- Keep the logical row boundaries fixed. A party member with only
	-- debuffs may have slot 7 without slots 1..6; allocated stays dense.
	if lazy then
		outList.lazy = { group=group, desc=desc, prefix=prefix, small=sz < 16, capacity=n }
		outList.allocated = {}
	else
		for i = 1, (splitRows and 2*n or n) do
			local rec = createBuffSlot( group, desc, prefix, i, sz < 16, outList.preview )
			outList[ i ] = rec
			if rec then
				local x = (baseX or 0) + ((i-1) % n) * (sz + gp)
				_placeSlot( rec, x, i > n and by + sz + gp or by, sz, gp )
			end
		end
	end
	-- Stash layout context on the list itself so refreshBuffSlots can read it
	-- without having every caller pass the same args twice.
	outList.baseY     = by
	outList.baseX     = baseX or 0
	outList.splitRows = splitRows or false
	outList.slotSize  = sz
	outList.slotGap   = gp
	outList.firstUsed, outList.secondUsed = 0, 0
end

function Auras.RebindBuffSlots()
	Auras.tooltipActiveRec = nil
	Auras.HideBuffTooltip()
	-- Each entry: { container, prefix, list, splitRows, baseY, count }
	-- Player and target buffs each live in their own draggable container
	-- (baseY=0). ToT has a tighter cap (6 per row) since the frame is only
	-- 200px wide.
	local maxN = Config.profile and Config.profile.maxBuffs
	for _, pair in ipairs( {
		{ Player.wtPlayerBuffsFrame, "PlayerBuffSlot", Player.wtPlayerBuffs, true, 0,  maxN },
		{ Target.wtTargetBuffsFrame, "TargetBuffSlot", Target.wtTargetBuffs, true, 0,  maxN },
		{ Target.wtToTGroup,         "ToTBuffSlot",    Target.wtToTBuffs,    true, 40, 6    },
	} ) do
		local group, prefix, list, split, by, count = pair[1], pair[2], pair[3], pair[4], pair[5], pair[6]
		if list then
			for i = 1, #list do
				local rec = list[ i ]
				if rec and rec.slot then
					Widgets.PoolRelease( BUFF_POOL_KEY, rec.slot )
				end
				list[ i ] = nil
			end
		end
		if group and list then
			Auras.BindBuffSlots( group, prefix, list, count, split, by )
		end
	end
end

-- mode (one of the BUFF_MODE_* constants in State.lua, or nil):
--   nil                    - mixed buffs+debuffs in slot order, single row,
--                            regular size. Used by callers that don't want
--                            sort/split.
--   BUFF_MODE_SPLIT        - top row = positive buffs, bottom row = negative
--                            debuffs. slotList must hold 2*N entries:
--                            1..N top, N+1..2N bottom. No own-debuff sizing
--                            (player frame).
--   BUFF_MODE_TARGET_SPLIT - same row layout as SPLIT, PLUS in the bottom
--                            (negative) row own debuffs come first and
--                            render at SLOT_SZ_OWN. Larger slots are top-
--                            anchored to row2 so they extend down, not into
--                            row 1 — frame Y.Size must accommodate row2 + 32.
-- Truncate a list-shaped table to length 0 without dropping its identity.
-- Used by refreshBuffSlots to recycle its intermediate buckets on every
-- call rather than allocating fresh ones each tick. The hash-part keys
-- (baseY, slotSize, etc.) attached by bindBuffSlots are untouched because
-- we only walk the integer-indexed array part.
local function _clearListPart( t )
	if not t then return end
	for i = #t, 1, -1 do t[i] = nil end
end

local function _clearSet( t )
	if not t then return end
	for k in pairs( t ) do t[k] = nil end
end

-- Occupied slots form a prefix in each row. Overwrite that prefix and
-- clear only its disappearing tail, including when a group limit shrinks.
local function fillRow( slots, start, capacity, used, list, y, x, sz, gap, ownSet, now )
	local count = math.min( capacity, slots.groupLimit or capacity, #list )
	local startMs, created
	for j = 1, count do
		local index = start + j - 1
		local rec, info = slots[ index ], list[ j ]
		if not rec and slots.lazy then
			local spec = slots.lazy
			if not startMs then startMs, created = E.Diagnostics.StartupTime(), 0 end
			rec = createBuffSlot( spec.group, spec.desc, spec.prefix, index, spec.small, true )
			if rec then
				slots[ index ] = rec
				slots.allocated[ #slots.allocated + 1 ] = rec
				created = created + 1
			end
		end
		if rec and rec.slot then
			local size = ownSet and ownSet[ info ] and SLOT_SZ_OWN or sz
			x = _placeSlot( rec, x, y, size, gap )
			_applyBuff( rec, info, now, slots )
		end
	end
	if startMs then E.Diagnostics.RecordGroupInit( "effects", startMs, created ) end
	for j = count + 1, used or capacity do
		local rec = slots[ start + j - 1 ]
		if rec and rec.slot then _hideSlot( rec ) end
	end
	return count
end

local function clearStrip( slots )
	if slots.firstUsed == 0 and slots.secondUsed == 0 then return end
	for _, rec in ipairs( slots.allocated or slots ) do
		if rec.state.shown or rec.state.buffId then _hideSlot( rec ) end
	end
	slots.firstUsed, slots.secondUsed = 0, 0
end

-- Decode an id-list (object.GetBuffs) into an array of buff-info tables
-- (object.GetBuffInfo) ONCE, so the four party/raid consumers — aspect slot,
-- aura-watch beacon, dispel wash and buff strip — share a single decode instead
-- of each re-running GetBuffInfo over the same ids (a ~10-buff member used to
-- pay ~40 GetBuffInfo per tick). Declared as a top-level function (not a file
-- local) because Party/Raid are separate chunks loaded after BuffSlots and can
-- only see it as a cross-module global, same as the other refresh* functions.
-- `out` is reused across ticks: its array part is cleared (hash keys, if any,
-- untouched) exactly like refreshBuffSlots' _entries — no per-tick allocation.
-- nil infos are dropped so the array stays hole-free; order is preserved, which
-- keeps every consumer's first-match / layout order identical to decoding the
-- id-list inline (the `if info` drop is the same guard each consumer applied).
-- Returns `out`.
-- One engine call for the whole list: object.GetBuffsInfo(ids, true) answers
-- a map keyed by buff instance id (includeResourceInfo=true carries texture /
-- isPositive), and walking `buffs` keeps the engine's application order.
-- Checked on the live client with /mui perf buffs (2026-09-27): every id found
-- in the batch, `id` present, the same fields as GetBuffInfo. `id` is still
-- filled from the key if a batch entry ever lacks it — consumers key on it.
function Auras.DecodeBuffInfos( buffs, out )
	if not out then out = {} end
	_clearListPart( out )
	if type( buffs ) == "table" and #buffs > 0 then
		local map = object.GetBuffsInfo( buffs, true )
		if type( map ) == "table" then
			for i = 1, #buffs do
				local id = buffs[ i ]
				local info = map[ id ]
				if info then
					if info.id == nil then info.id = id end
					out[ #out + 1 ] = info
				end
			end
		end
	end
	return out
end

function Auras.RefreshBuffSlots( slotList, unitId, mode, excludeId, buffs, infos, nowMs )
	if not slotList or (not slotList.lazy and #slotList == 0) then return end
	if Config.profile and Config.profile.useStockBuffs and not slotList.preview then
		clearStrip( slotList )
		return
	end
	-- buffs may be supplied by a caller that already fetched object.GetBuffs
	-- for this unit (party/raid slots share one fetch with the aspect slot);
	-- only fetch it here when not provided. `infos` is the pre-decoded buff-info
	-- array (decodeBuffInfos) party/raid share across all four consumers — when
	-- present we skip both the GetBuffs fetch and our own GetBuffInfo pass. Both
	-- stay nil for the player/target/ToT callers, which keep the old behaviour.
	if infos == nil and buffs == nil and unitId and object.IsExist( unitId ) then
		buffs = object.GetBuffs(unitId, true)
	end
	-- Not pre-decoded: decode the id-list here, in one batch call, into a
	-- bucket kept on the list (decodeBuffInfos).
	if infos == nil and type( buffs ) == "table" then
		infos = Auras.DecodeBuffInfos( buffs, slotList._decoded )
		slotList._decoded = infos
	end
	if not infos or #infos == 0 then clearStrip( slotList ); return end

	-- Single pass: gather valid buff infos. Caller-supplied excludeId drops
	-- one buff (raid uses this to skip the aspect shown in the important
	-- slot so the strip below doesn't duplicate it). Bucket tables live on
	-- the slotList so they survive across calls — clearing their array part
	-- is much cheaper than the fresh `local entries = {}` allocation we
	-- used to do on every tick.
	local entries = slotList._entries
	if not entries then entries = {}; slotList._entries = entries
	else _clearListPart( entries ) end
	for i = 1, #infos do
		local info = infos[ i ]
		if info.texture and (not excludeId or info.id ~= excludeId) then
			entries[ #entries + 1 ] = info
		end
	end
	if #entries == 0 then clearStrip( slotList ); return end
	nowMs = nowMs or common.GetAbsTimeMs()

	-- Per-list layout context (set by bindBuffSlots). slotSize/slotGap/baseX
	-- let compact frames (party at 14px, X=202) share the split path with the
	-- 24px player/target frames instead of it being hardcoded to SLOT_SZ/GAP.
	local by    = slotList.baseY or BASE_Y
	local szRow = slotList.slotSize or SLOT_SZ
	local gpRow = slotList.slotGap  or GAP
	local bxRow = slotList.baseX or 0
	local row2  = by + szRow + gpRow

	if mode == Auras.BUFF_MODE_SPLIT or mode == Auras.BUFF_MODE_TARGET_SPLIT then
		-- Two rows: positive on top, negative on bottom. slotList is sized 2*N.
		local pos = slotList._pos
		if not pos then pos = {}; slotList._pos = pos else _clearListPart( pos ) end
		local neg = slotList._neg
		if not neg then neg = {}; slotList._neg = neg else _clearListPart( neg ) end
		for _, info in ipairs( entries ) do
			if info.isPositive then pos[ #pos + 1 ] = info
			else                    neg[ #neg + 1 ] = info end
		end

		-- targetSplit: in the negative row, own debuffs come first and render
		-- larger (SLOT_SZ_OWN, top-anchored to row2 so they extend downward
		-- — frame Y.Size must accommodate row2 + SLOT_SZ_OWN).
		local enlargeOwn = (mode == Auras.BUFF_MODE_TARGET_SPLIT) and (Config.profile and Config.profile.ownDebuffsLarger ~= false)
		local isOwn = slotList._isOwn
		if not isOwn then isOwn = {}; slotList._isOwn = isOwn else _clearSet( isOwn ) end
		if enlargeOwn then
			local myId = avatar.GetId()
			local own = slotList._own
			if not own then own = {}; slotList._own = own else _clearListPart( own ) end
			local rest = slotList._rest
			if not rest then rest = {}; slotList._rest = rest else _clearListPart( rest ) end
			for _, info in ipairs( neg ) do
				if Formatting.BuffCasterId( info, info.id ) == myId then
					own[ #own + 1 ] = info
					isOwn[ info ] = true
				else
					rest[ #rest + 1 ] = info
				end
			end
			-- Re-pack neg in order: own first, then rest. Reuse the existing
			-- neg list so we don't allocate a replacement.
			_clearListPart( neg )
			for _, e in ipairs( own )  do neg[ #neg + 1 ] = e end
			for _, e in ipairs( rest ) do neg[ #neg + 1 ] = e end
		end

		local half = slotList.lazy and slotList.lazy.capacity or math.floor( #slotList / 2 )
		slotList.firstUsed = fillRow( slotList, 1, half, slotList.firstUsed, pos, by, bxRow, szRow, gpRow, nil, nowMs )
		slotList.secondUsed = fillRow( slotList, half + 1, half, slotList.secondUsed, neg, row2,
			bxRow, szRow, gpRow, enlargeOwn and isOwn or nil, nowMs )
	else
		local capacity = slotList.lazy and slotList.lazy.capacity or #slotList
		slotList.firstUsed = fillRow( slotList, 1, capacity, slotList.firstUsed, entries, by,
			bxRow, szRow, gpRow, nil, nowMs )
	end
end

-- A solo frame and its movable aura strip have independent test switches.
function Auras.UpdateLiveStrip( holder, list, id, enabled, mode, nowMs )
	if E.Visibility.uiHidden or not holder or (TestMode.active and TestMode.active.buffs) then return end
	local visible = enabled and id and object.IsExist( id ) or false
	if visible then Auras.RefreshBuffSlots( list, id, mode, nil, nil, nil, nowMs ) end
	holder:Show( visible )
	if visible then Widgets.AssertReactorLocked( holder ) end
end

-- Sample lists use the standard positioning and time/stack paint. They have
-- no unit owner and are never eligible for tooltip or cancellation queries.
function Auras.TestBuffSlots( slots, state, now, phase, full )
	if not full and state.nextExpiry and now < state.nextExpiry then
		for _, rec in ipairs( slots ) do
			if rec.state.shown then updateBuffTime( rec, rec.time, now, true ) end
		end
		return
	end
	slots.preview = true
	local effects = TestMode.MuiTestEffects( state, now, phase, math.min( #slots, 12 ) )
	Auras.RefreshBuffSlots( slots, nil, phase == 2 and Auras.BUFF_MODE_TARGET_SPLIT or Auras.BUFF_MODE_SPLIT, nil, nil, effects, now )
end

local function clearTestSlots( list )
	list.preview = nil
	clearStrip( list )
end

function Auras.TestBuffEnd( old )
	if old.buffs then
		clearTestSlots( Player.wtPlayerBuffs )
		clearTestSlots( Target.wtTargetBuffs )
		Player.wtPlayerBuffsFrame:Show( false )
		Target.wtTargetBuffsFrame:Show( false )
	end
	if old.tot then clearTestSlots( Target.wtToTBuffs ) end
end

function Auras.TickGroupBuffTimers( slotList, nowMs )
	if not slotList or not slotList.groupTimers then return end
	for _, rec in ipairs( slotList.allocated or slotList ) do
		if rec.state.shown then updateBuffTime( rec, rec.groupTime, nowMs, true ) end
	end
end

-- This fires every FRAME (60 Hz) while a buff tooltip is hovered, but the
-- displayed remaining string only changes ~1 Hz (fmtRemainingMs granularity).
-- Cache it and skip the ToWString + SetVal when unchanged; the hide paths reset
-- _lastTipTimeStr so a freshly opened tooltip always writes its time.
local _lastTipTimeStr
function Auras.SetTooltipTime( remainingMs )
	if not Auras.wtBuffTooltipName then return end
	local s = ""
	if remainingMs and remainingMs > 0 then
		s = "(" .. Units.FmtRemainingMs( remainingMs ) .. ")"
	end
	if s == _lastTipTimeStr then return end
	_lastTipTimeStr = s
	Auras.wtBuffTooltipName:SetVal("time", userMods.ToWString( s ))
end

local TOOLTIP_FADE_OUT_MS = 150
local tooltipFading = false

function Auras.ShowBuffTooltip( rec, x, y, remainingMs )
	if not Auras.wtBuffTooltip then return end
	if Bars.ShouldShowTooltip and not Bars.ShouldShowTooltip() then Auras.HideBuffTooltipInstant(); return end
	local buffId = rec and rec.state and rec.state.buffId
	if not buffId then Auras.HideBuffTooltipInstant(); return end
	local info  = object.GetBuffTooltipInfo(buffId)
	if not info then Auras.HideBuffTooltipInstant(); return end
	local info2 = object.GetBuffInfo(buffId)
	Auras.tooltipActiveRec = rec

	-- Name (fontsize=14). info.name can be a ValuedText with <rs id=.../>
	-- localization placeholders that the engine resolves at render time.
	-- Our previous attempts to strip the template were either too soft
	-- (counted "<rs id="..."/>" template chars → nameW=685) or too hard
	-- (stripped the placeholder entirely → nameW=9). After SetVal,
	-- TextView:GetWString() returns the resolved displayed text — let the
	-- engine do the substitution and read the actual visible glyphs back.
	local nameStr = ""
	if Auras.wtBuffTooltipName and info.name then
		Auras.wtBuffTooltipName:SetVal("text", info.name)
		local rendered = Auras.wtBuffTooltipName:GetWString()
		local s = rendered and userMods.FromWString(rendered) or ""
		if type( s ) == "string" then
			-- Belt-and-suspenders: drop any wrapper tags GetWString may
			-- still return (engine-dependent).
			s = s:gsub( "<[^>]+>", "" )
			nameStr = s
		end
	end
	Auras.SetTooltipTime( remainingMs )

	-- Description (fontsize=11). May arrive as WString or ValuedText and can
	-- contain inline markup like <rs ...> / <r name=.../>; strip tags so they
	-- don't inflate width estimation (their resolved values DO render, so
	-- replace placeholders with a single visible-char stand-in).
	local descStr = ""
	if Auras.wtBuffTooltipDesc and info.description then
		Auras.wtBuffTooltipDesc:SetVal("text", info.description)
		local wstr = info.description
		local aty  = apitype and apitype( wstr ) or nil
		if aty == "ValuedText" or (wstr and wstr.ToWString) then
			wstr = wstr:ToWString()
		end
		local s = wstr and userMods.FromWString(wstr) or ""
		if type( s ) == "string" then
			s = s:gsub( "<r%s+name[^/>]*/>", "X" )
			s = s:gsub( "<[^>]+>", "" )
			descStr = s
		end
	end

	-- Spell ID — bottom-left
	local spellStr = ""
	if Auras.wtBuffTooltipSpellId then
		-- Client 18.0 keeps the producer out of BuffInfo (the costliest part);
		-- the tooltip asks for it on its own, once per hover.
		local sid
		local prod = info2 and object.GetBuffProducer( buffId )
		if prod then
			sid = prod.spellId or prod.abilityId or prod.buffId
		end
		spellStr = sid and ("ID: " .. tostring( sid )) or ""
		Auras.wtBuffTooltipSpellId:SetVal("text", userMods.ToWString( spellStr ))
	end

	-- Caster name — bottom-right, class-colored
	local casterStr = ""
	if Auras.wtBuffTooltipCaster then
		local casterCss = "ColorWhite"
		local casterId = info2 and Formatting.BuffCasterId( info2, buffId )
		if casterId and object.IsExist( casterId ) then
			local nameW = object.GetName(casterId)
			if nameW then
				casterStr = userMods.FromWString(nameW) or ""
				if type( casterStr ) ~= "string" then casterStr = "" end
			end
			-- A buff can come from an existing device. Only units have a class.
			if Units.CssForClass and object.IsUnit( casterId ) then
				casterCss = Units.CssForClass( casterId )
			end
		end
		Auras.wtBuffTooltipCaster:SetClassVal("color", casterCss)
		Auras.wtBuffTooltipCaster:SetVal("text", userMods.ToWString( casterStr ))
	end

	-- Autosize. Width comes from the longest content row across all four
	-- fields. Description is allowed to wrap (paragraph text); if its
	-- unwrapped width would exceed DESC_WRAP_W we clamp width there and bump
	-- the line count instead. Footer (spellId + caster) needs room for both
	-- side-by-side, with a gap.
	local nameW,   _,           _      = Bars.EstimateTextBlock( nameStr,   14 )
	local descRawW, _,           _      = Bars.EstimateTextBlock( descStr,   11 )
	local casterW, _,           _      = Bars.EstimateTextBlock( casterStr, 11 )
	local spellW,  _,           _      = Bars.EstimateTextBlock( spellStr,  11 )
	local footerRowW = spellW + casterW + 24  -- 24 px gap between footer cols

	local DESC_WRAP_W = 360
	local descW       = descRawW <= DESC_WRAP_W and descRawW or DESC_WRAP_W
	local maxContent  = math.max( nameW, descW, footerRowW )
	local tw          = math.max( 220, math.min( 520, maxContent + 44 ) )

	-- Description height. Wrap is per-paragraph: each \n-separated chunk
	-- contributes 1 line if it fits, else ceil(its-rawW / innerW). The old
	-- formula only wrapped the single widest paragraph and counted the rest
	-- as 1 line each — under-counted multi-paragraph descriptions like
	-- "Заслуги в Битве за амброзию" and clipped the bottom of the tooltip.
	local innerW   = tw - 44
	local descLines = Bars.CountWrappedLines( descStr, 11, innerW )
	local descH = descLines * 16 + 8   -- 16 = fontsize 11 + 5 leading

	-- Structural top/bottom chrome (matches inner widgets' XDB anchors).
	-- Max bumped from 400 to 560 for descriptions long enough to need it.
	local nameChromeH   = 44
	local footerChromeH = 34
	local totalH = math.max( 80, math.min( 560, nameChromeH + descH + footerChromeH ) )

	local p = Auras.wtBuffTooltip:GetPlacementPlain()
	if type( p ) == "table" then
		local nx, ny = Bars.ClampTooltipOnScreen( x, y, tw, totalH )
		p.posX, p.posY         = nx, ny
		p.sizeX, p.sizeY       = tw, totalH
		p.highPosX, p.highPosY = 0, 0
		Auras.wtBuffTooltip:SetPlacementPlain(p)
	end
	-- Every show brings the opacity back to full (it also cuts short a fade-out
	-- still running). A fade-out that ran to its end, or one left to finish on
	-- a tooltip hidden instantly, leaves the widget at opacity 0 — and since
	-- the finished event arrives (875eede) nothing else restores it: the next
	-- hover then showed an invisible tooltip until the cursor moved on.
	tooltipFading = false
	Auras.wtBuffTooltip:PlayFadeEffect(1.0, 1.0, 1, EA_MONOTONOUS_INCREASE)
	Auras.wtBuffTooltip:Show(true)
end

function Auras.HideBuffTooltipInstant()
	if Auras.wtBuffTooltip then Auras.wtBuffTooltip:Show(false) end
	tooltipFading = false
	Auras.tooltipActiveRec = nil
	_lastTipTimeStr = nil
end

function Auras.HideBuffTooltip()
	if not Auras.wtBuffTooltip then return end
	if tooltipFading then return end
	if not (Auras.wtBuffTooltip.IsVisible and Auras.wtBuffTooltip:IsVisible()) then return end
	if Config.profile and Config.profile.tooltipFadeOut == false then
		Auras.HideBuffTooltipInstant()
		return
	end
	tooltipFading = true
	Auras.tooltipActiveRec = nil
	_lastTipTimeStr = nil
	-- needEvent = true: EVENT_EFFECT_FINISHED is only sent when asked for, and
	-- OnBuffTooltipEffectFinished is what hides the faded tooltip. Without it
	-- the tooltip stayed shown at alpha 0 and tooltipFading stuck at true.
	Auras.wtBuffTooltip:PlayFadeEffect(1.0, 0.0, TOOLTIP_FADE_OUT_MS, EA_MONOTONOUS_INCREASE, true)
end

function Auras.OnBuffTooltipEffectFinished( params )
	if not params or not params.wtOwner then return end
	if not Auras.wtBuffTooltip then return end
	if not params.wtOwner:IsEqual( Auras.wtBuffTooltip ) then return end
	if not tooltipFading then return end
	tooltipFading = false
	Auras.wtBuffTooltip:Show(false)
end

local function hoverSlot( sender )
	local list, idx, owner
	-- Raid slots name their buffs Raid<N>BuffSlot<M> (e.g. "Raid7BuffSlot3"),
	-- so the per-slot bucket lookup needs the raid-slot index before the buff
	-- index. Check this pattern first because the legacy %a+ pattern would
	-- not match "Raid7" (alpha-only group) anyway. Party uses the same
	-- naming shape — Party<N>BuffSlot<M> — and routes to wtPartyBuffs.
	-- `owner` is the ObjectId of the unit each slot belongs to — resolved for
	-- EVERY slot type so the stale-id guard below can validate against live
	-- buffs (not just aura bars).
	local _, _, raidN, raidM = string.find( sender, "^Raid(%d+)BuffSlot(%d+)$" )
	local _, _, partyN, partyM = string.find( sender, "^Party(%d+)BuffSlot(%d+)$" )
	local _, _, abPlayer = string.find( sender, "^PlayerAuraBar(%d+)$" )
	local _, _, abTarget = string.find( sender, "^TargetAuraBar(%d+)$" )
	if raidN then
		local rNum = tonumber( raidN )
		list  = rNum and Group.wtRaidBuffs and Group.wtRaidBuffs[ rNum ] or nil
		idx   = tonumber( raidM )
		owner = rNum and UnitEvents.roleUnit and UnitEvents.roleUnit[ "raid" .. rNum ] or nil
	elseif partyN then
		local pNum = tonumber( partyN )
		list  = pNum and Group.wtPartyBuffs and Group.wtPartyBuffs[ pNum ] or nil
		idx   = tonumber( partyM )
		owner = pNum and UnitEvents.roleUnit and UnitEvents.roleUnit[ "party" .. pNum ] or nil
	elseif abPlayer then
		list  = AuraBars.wtPlayerAuraBarList
		idx   = tonumber( abPlayer )
		owner = UnitEvents.roleUnit and UnitEvents.roleUnit.player or nil
	elseif abTarget then
		list  = AuraBars.wtTargetAuraBarList
		idx   = tonumber( abTarget )
		owner = UnitEvents.roleUnit and UnitEvents.roleUnit.target or nil
	else
		local _, _, sideChar, nStr = string.find( sender, "^(%a+)BuffSlot(%d+)$" )
		list =
			sideChar == "Player" and Player.wtPlayerBuffs or
			sideChar == "Target" and Target.wtTargetBuffs or
			sideChar == "ToT"    and Target.wtToTBuffs    or nil
		owner = UnitEvents.roleUnit and (
			sideChar == "Player" and UnitEvents.roleUnit.player or
			sideChar == "Target" and UnitEvents.roleUnit.target or
			sideChar == "ToT"    and UnitEvents.roleUnit.tot    or nil ) or nil
		idx = tonumber( nStr )
	end
	return list, idx, owner
end

function Auras.OnReactionMuiBuffHover( params )
	if Config.profile and Config.profile.tooltipEnable == false then return end
	if not params or not params.sender then return end
	if not params.active then Auras.HideBuffTooltip(); return end
	local list, idx, owner = hoverSlot( params.sender )
	if not list or list.preview or not idx then return end
	local rec = list[ idx ]
	local buffId = rec and rec.state and rec.state.buffId
	if not buffId then Auras.HideBuffTooltip(); return end
	-- Buff ids are cached on the 500ms refresh tick, so an instance can expire
	-- between refreshes. Validate against the owner's live buffs before the
	-- tooltip query — otherwise object.GetBuffTooltipInfo spams a C-side
	-- "Buff … not found" warning that pcall can't suppress (it's emitted
	-- before the nil return). Every buff slot is unit-bound, so a nil owner
	-- means the unit is gone (target dropped, member left) and the cached id
	-- is stale by definition — bail. Otherwise do the cheap pure-Lua
	-- membership check (ObjectId is value-indexable so == compares identity).
	if not owner then Auras.HideBuffTooltip(); return end
	local live  = object.GetBuffs(owner, true)
	local alive = false
	if type( live ) == "table" then
		for i = 1, #live do
			if live[ i ] == buffId then alive = true; break end
		end
	end
	if not alive then Auras.HideBuffTooltip(); return end
	local remMs = 0
	if rec.state.expiresAt and rec.state.expiresAt > 0 then
		remMs = rec.state.expiresAt - common.GetAbsTimeMs()
		if remMs < 0 then remMs = 0 end
	end
	Auras.ShowBuffTooltip( rec, params.x, params.y, remMs )
end

function Auras.OnReactionMuiBuffRmb( params )
	if not params or not params.sender then return end
	if not params.active then return end
	local sender = params.sender
	local list, owner, idx
	local _, _, abPlayer = string.find( sender, "^PlayerAuraBar(%d+)$" )
	local _, _, abTarget = string.find( sender, "^TargetAuraBar(%d+)$" )
	if abPlayer then
		list, owner = AuraBars.wtPlayerAuraBarList, UnitEvents.roleUnit.player
		idx = tonumber( abPlayer )
	elseif abTarget then
		list, owner = AuraBars.wtTargetAuraBarList, UnitEvents.roleUnit.target
		idx = tonumber( abTarget )
	else
		local _, _, sideChar, nStr = string.find( sender, "^(%a+)BuffSlot(%d+)$" )
		if     sideChar == "Player" then list, owner = Player.wtPlayerBuffs, UnitEvents.roleUnit.player
		elseif sideChar == "Target" then list, owner = Target.wtTargetBuffs, UnitEvents.roleUnit.target
		elseif sideChar == "ToT"    then list, owner = Target.wtToTBuffs,    UnitEvents.roleUnit.tot
		end
		idx = tonumber( nStr )
	end
	if not list or list.preview or not idx then return end
	local rec = list[ idx ]
	local buffId = rec and rec.state and rec.state.buffId
	if not buffId then return end

	-- object.RemoveBuff only accepts buffs owned by the avatar / pet / ship
	-- (per FunctionObjectRemoveBuff docs). Calling it on another player's or
	-- mob's buff spams a C-side warning the Lua pcall can't suppress — bail
	-- silently before reaching the engine. No chat notice: user established
	-- the rule the first time and doesn't need a reminder on every click.
	if owner ~= UnitEvents.roleUnit.player and owner ~= UnitEvents.roleUnit.pet then return end

	local info = object.GetBuffInfo(buffId)
	if not info then return end
	if not info.canDetach then
		Formatting.ChatSay( "notice", L.MSG_BUFF_UNREMOV )
		return
	end
	object.RemoveBuff(buffId)
	Auras.HideBuffTooltip()
end
