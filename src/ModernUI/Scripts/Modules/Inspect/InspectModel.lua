-- SPDX-License-Identifier: GPL-3.0-or-later

local Inspect = E.Inspect

--------------------------------------------------------------------------------
-- ModernUI :: InspectModel — the widget-free half of the inspect popup
--
-- Everything here is a plain function of its arguments (plus reads of unit /
-- itemLib / avatar where the name says "read"), so the harness tests it without
-- widgets: the snapshot of a unit's equipment, the comparison rows built from
-- two snapshots, the rune string of the target line.
--
-- A snapshot is taken in one pass while the inspect lock is held (foreign item
-- data dies with avatar.EndInspect) and holds plain Lua values only, so it
-- outlives the lock. inspectSnapshot never touches widgets or the locale: LibGS
-- calls it from inside its own inspect cycle (see Inspect.lua).
--------------------------------------------------------------------------------

-- miscStats keys that get a row; the rest of the table is weapon speed, DPS
-- flags and the like. Labels are resolved at compare time via L[labelKey].
local MISC_STATS_KEYS = {
	{ key = "power",        labelKey = "INSPECT_MISC_POWER"      },
	{ key = "stamina",      labelKey = "INSPECT_MISC_STAMINA"    },
	{ key = "wisdom",       labelKey = "INSPECT_MISC_WISDOM"     },
	{ key = "spellPower",   labelKey = "INSPECT_MISC_SPELLPOWER" },
	{ key = "minDamage",    labelKey = "INSPECT_MISC_DMG_MIN"    },
	{ key = "maxDamage",    labelKey = "INSPECT_MISC_DMG_MAX"    },
}

local FAIRY_TEXT = { "-", "I", "II", "III", "IV", "V" }

-- DRESS_SLOT_* / ITEM_QUALITY_* are engine enums, so the tables are built on
-- first use (the harness defines the constants inside its test).
local consts = nil

local function C()
	if consts then return consts end
	local function list( ... )
		local out = {}
		for i = 1, select( "#", ... ) do
			local v = select( i, ... )
			if v ~= nil then out[ #out + 1 ] = v end
		end
		return out
	end
	local classOf = {}
	local quality = {
		{ ITEM_QUALITY_JUNK, "Junk" }, { ITEM_QUALITY_GOODS, "Goods" },
		{ ITEM_QUALITY_COMMON, "Common" }, { ITEM_QUALITY_UNCOMMON, "Uncommon" },
		{ ITEM_QUALITY_RARE, "Rare" }, { ITEM_QUALITY_EPIC, "Epic" },
		{ ITEM_QUALITY_LEGENDARY, "Legendary" }, { ITEM_QUALITY_RELIC, "Relic" },
		{ ITEM_QUALITY_DRAGON, "Dragon" },
	}
	for _, e in ipairs( quality ) do
		if e[ 1 ] ~= nil then classOf[ e[ 1 ] ] = e[ 2 ] end
	end
	consts = {
		-- The slots that get a block, in display order. A whitelist: costume,
		-- bag, deposit and rune slots never show up here.
		slots = list(
			DRESS_SLOT_HELM, DRESS_SLOT_MANTLE, DRESS_SLOT_CLOAK, DRESS_SLOT_ARMOR,
			DRESS_SLOT_SHIRT, DRESS_SLOT_GLOVES, DRESS_SLOT_BRACERS, DRESS_SLOT_BELT,
			DRESS_SLOT_PANTS, DRESS_SLOT_BOOTS, DRESS_SLOT_NECKLACE,
			DRESS_SLOT_EARRING1, DRESS_SLOT_EARRING2, DRESS_SLOT_RING1, DRESS_SLOT_RING2,
			DRESS_SLOT_MAINHAND, DRESS_SLOT_OFFHAND, DRESS_SLOT_RANGED, DRESS_SLOT_TRINKET,
			DRESS_SLOT_ARTIFACT1, DRESS_SLOT_ARTIFACT2, DRESS_SLOT_ARTIFACT3 ),
		runesOff = list( DRESS_SLOT_OFFENSIVERUNE1, DRESS_SLOT_OFFENSIVERUNE2, DRESS_SLOT_OFFENSIVERUNE3 ),
		runesDef = list( DRESS_SLOT_DEFENSIVERUNE1, DRESS_SLOT_DEFENSIVERUNE2, DRESS_SLOT_DEFENSIVERUNE3 ),
		arts     = list( DRESS_SLOT_ARTIFACT1, DRESS_SLOT_ARTIFACT2, DRESS_SLOT_ARTIFACT3 ),
		class    = classOf,
	}
	consts.shown = {}
	for _, slot in ipairs( consts.slots ) do consts.shown[ slot ] = true end
	return consts
end

-- Quality style ('Junk'..'Dragon') for an ITEM_QUALITY_* value, or nil.
function Inspect.InspectQualityClass( q )
	if q == nil then return nil end
	return C().class[ q ]
end

--------------------------------------------------------------------------------
-- Snapshot
--------------------------------------------------------------------------------

-- Per-item stat objects from itemLib.GetBonus expose three numeric fields:
--   base       — raw gear contribution (works for foreign targets)
--   enchants   — bonus from socketed enchants
--   effective  — talent/buff-scaled total (0 on foreign targets — no scaling)
-- The table compares raw gear + enchants (apples-to-apples across own vs
-- foreign); when both are absent it falls back to effective, then value.
--
-- The key is the stat's sysName, else the table's own string key (miscStats),
-- else the localized name, else the index: specStats is documented as an array
-- without sysName, and keying it by index would merge different stats of
-- different items under "1", "2", …
--
-- An item's innate stat can come bare — no sysName, no name, only its place in
-- the table — and the row was then labelled with that place ("1"). The table is
-- laid out like avatar.GetInnateStats(), so `byIndex` (innateByIndex below)
-- gives such an entry the key and the name the avatar's own stat has there. A
-- special stat without a name asks common.GetSpecialStatInfo by its id.
local function statName( v )
	local nm = nil ---@type string?
	if v.name then nm = userMods.FromWString( v.name ) end
	if (nm == nil or nm == "") and v.tooltipName then nm = userMods.FromWString( v.tooltipName ) end
	if (nm == nil or nm == "") and v.id ~= nil and common.GetSpecialStatInfo then
		local info = common.GetSpecialStatInfo( v.id )
		if type( info ) == "table" and info.name then nm = userMods.FromWString( info.name ) end
	end
	if nm == "" then nm = nil end
	return nm
end

local function addStats( target, srcTable, names, byIndex )
	if type( srcTable ) ~= "table" then return end
	for k, v in pairs( srcTable ) do
		if type( v ) == "table" then
			local base     = type( v.base ) == "number" and v.base or 0
			local enchants = type( v.enchants ) == "number" and v.enchants or 0
			local val = base + enchants
			if val == 0 then
				val = (type( v.effective ) == "number" and v.effective)
				   or (type( v.value ) == "number" and v.value)
				   or 0
			end
			if val ~= 0 then
				local nm = statName( v )
				local known = byIndex and type( k ) == "number" and byIndex[ k ] or nil
				local key
				if type( v.sysName ) == "string" then
					-- resistance keys: ENUM_EDIVINE -> DIVINE
					key = (v.sysName:gsub( "^ENUM_InnateStats_", "" ):gsub( "^ENUM_E", "" ))
				elseif type( k ) == "string" then
					key = k
				elseif known then
					key = known.key
					nm = nm or known.name
				else
					key = nm or tostring( k )
				end
				target[ key ] = (target[ key ] or 0) + val
				if names and nm and not names[ key ] then names[ key ] = nm end
			end
		end
	end
end

local function newStats()
	return { misc = {}, res = {}, innate = {}, spec = {},
		resNames = {}, innateNames = {}, specNames = {} }
end

-- Read once: place in avatar.GetInnateStats() -> { key, name } of the stat there.
local innateIndex = nil
local function innateByIndex()
	if innateIndex then return innateIndex end
	local out = {}
	local s = avatar.GetInnateStats()
	if type( s ) ~= "table" then return out end
	local i = 0
	while s[ i ] do
		local stat = s[ i ]
		if type( stat ) == "table" and type( stat.sysName ) == "string" then
			local sn = (stat.sysName:gsub( "^ENUM_InnateStats_", "" ))
			local nm = stat.name and userMods.FromWString( stat.name ) or ""
			out[ i ] = { key = sn, name = nm ~= "" and nm or nil }
		end
		i = i + 1
	end
	if next( out ) then innateIndex = out end
	return out
end

local function addBonus( stats, bonus )
	if type( bonus ) ~= "table" then return end
	addStats( stats.innate, bonus.innateStats, stats.innateNames, innateByIndex() )
	addStats( stats.spec,   bonus.specStats,   stats.specNames )
	addStats( stats.misc,   bonus.miscStats,   nil )
	addStats( stats.res,    bonus.resistances, stats.resNames )
end

-- Read: one equipped item as plain values, or nil when the engine has nothing
-- for the id (a foreign item outside the inspect lock).
local function readItem( itemId )
	local info = itemLib.GetItemInfo( itemId )
	if type( info ) ~= "table" then return nil end
	local item = newStats()
	item.name = info.name and userMods.FromWString( info.name ) or ""
	item.icon = info.icon
	local q = itemLib.GetQuality( itemId )
	item.style = type( q ) == "table" and Inspect.InspectQualityClass( q.quality ) or nil
	-- per-item gear score is newer than the corpus card on some clients
	if itemLib.GetGearScore then
		local gs = itemLib.GetGearScore( itemId )
		if type( gs ) == "number" then item.gs = gs end
	end
	addBonus( item, itemLib.GetBonus( itemId ) )
	return item
end

local function runeRanks( ids, slots )
	local out = {}
	for i, slot in ipairs( slots ) do
		local id   = ids[ slot ]
		local info = id and itemLib.GetRuneInfo( id ) or nil
		out[ i ] = type( info ) == "table" and info.level or 0
	end
	return out
end

local function artifactLevel( id )
	if not id then return 0 end
	local info = itemLib.GetItemInfo( id )
	local lvl  = type( info ) == "table" and info.level or 0
	-- a temporary (rented) artifact reports level * 5 — the same adjustment LibGS makes
	if itemLib.GetTemporaryInfo( id ) then lvl = lvl / 5 end
	return lvl
end

-- Read: everything the popup shows about one unit. The caller guarantees the
-- unit's equipment is readable right now (own avatar, or the inspect lock is
-- on this unit). Returns
--   { unitId, own, gs, slots = { [slot] = item }, totals, fairyPower,
--     fairyRank, runes = { off = {r,r,r}, def = {r,r,r} } | nil, arts = {l,l,l} }
-- where item and totals are { misc, res, innate, spec, *Names } and an item
-- also carries name / icon / style / gs.
function Inspect.InspectSnapshot( unitId )
	local c = C()
	local own = unitId == avatar.GetId()
	local snap = { unitId = unitId, own = own, slots = {}, totals = newStats(),
		fairyPower = 0, fairyRank = 0, arts = { 0, 0, 0 } }

	if own then
		local info = avatar.GetGearScoreInfo()
		snap.gs = type( info ) == "table" and info.currentValue or 0
	else
		snap.gs = unit.GetGearScore( unitId ) or 0
	end

	local ids = unit.GetEquipmentItemIds( unitId, ITEM_CONT_EQUIPMENT )
	if type( ids ) ~= "table" then ids = {} end
	for slot, itemId in pairs( ids ) do
		if c.shown[ slot ] then
			local item = readItem( itemId )
			if item then
				snap.slots[ slot ] = item
				for _, g in ipairs( { "misc", "res", "innate", "spec" } ) do
					for k, v in pairs( item[ g ] ) do
						snap.totals[ g ][ k ] = (snap.totals[ g ][ k ] or 0) + v
					end
				end
				for _, g in ipairs( { "resNames", "innateNames", "specNames" } ) do
					for k, v in pairs( item[ g ] ) do
						if not snap.totals[ g ][ k ] then snap.totals[ g ][ k ] = v end
					end
				end
			end
		else
			-- not shown as a block (runes, ritual gear, …) but still part of the totals
			addBonus( snap.totals, itemLib.GetBonus( itemId ) )
		end
	end

	local fairy = unit.GetFairyInfo( unitId )
	if type( fairy ) == "table" and fairy.isExist then
		snap.fairyRank  = fairy.rank or 0
		snap.fairyPower = fairy.powerBonus or 0
	end

	-- runes do not exist on pay-to-play shards
	if not (common.IsOnPayToPlayShard and common.IsOnPayToPlayShard()) then
		snap.runes = { off = runeRanks( ids, c.runesOff ), def = runeRanks( ids, c.runesDef ) }
	end
	for i, slot in ipairs( c.arts ) do
		snap.arts[ i ] = artifactLevel( ids[ slot ] )
	end
	return snap
end

--------------------------------------------------------------------------------
-- Runes
--------------------------------------------------------------------------------

local function sum( list )
	local s = 0
	for _, v in ipairs( list ) do s = s + v end
	return s
end

local function ranksText( list )
	local parts = {}
	for i, v in ipairs( list ) do parts[ i ] = v > 0 and tostring( v ) or "-" end
	return table.concat( parts, " " )
end

-- "13 13 13 / 12 12 12": three offensive ranks, three defensive, "-" for an
-- empty slot.
function Inspect.InspectRuneString( off, def )
	return ranksText( off ) .. " / " .. ranksText( def )
end

-- The rune ranks out of a LIBGS_GEARSCORE_AVAILABLE payload, as two lists, or
-- nil when the payload has no runes (pay-to-play shard, unit not inspected).
function Inspect.InspectPayloadRunes( payload )
	if type( payload ) ~= "table" or type( payload.runes ) ~= "table" then return nil end
	local c = C()
	local function ranks( slots )
		local out = {}
		for i, slot in ipairs( slots ) do
			local r = payload.runes[ slot ]
			out[ i ] = type( r ) == "table" and r.runeQuality or 0
		end
		return out
	end
	return ranks( c.runesOff ), ranks( c.runesDef )
end

--------------------------------------------------------------------------------
-- Comparison rows
--------------------------------------------------------------------------------

-- A row is one of
--   { sep = true, label }                                  group header
--   { label, p, t, d, hl, tClass }                         stat line
--   { item = true, pName, pIcon, pStyle, tName, tIcon, tStyle }   item header
-- p / t are numbers or ready strings, nil shows as "—"; d is a number or nil;
-- hl marks the highlighted total; tClass colours the target cell.

local function statRow( rows, label, p, t )
	rows[ #rows + 1 ] = { label = label, p = p, t = t, d = t - p }
end

local function sortedKeys( a, b )
	local seen, keys = {}, {}
	for k in pairs( a ) do seen[ k ] = true end
	for k in pairs( b ) do seen[ k ] = true end
	for k in pairs( seen ) do keys[ #keys + 1 ] = k end
	table.sort( keys, function( x, y ) return tostring( x ) < tostring( y ) end )
	return keys
end

-- One group of name-keyed stats; `label( key )` resolves the row label.
local function emitGroup( rows, header, pmap, tmap, label )
	local keys = sortedKeys( pmap, tmap )
	if #keys == 0 then return end
	if header then rows[ #rows + 1 ] = { sep = true, label = header } end
	for _, k in ipairs( keys ) do
		statRow( rows, label( k ), pmap[ k ] or 0, tmap[ k ] or 0 )
	end
end

local function namesLabel( pnames, tnames )
	return function( k ) return pnames[ k ] or tnames[ k ] or tostring( k ) end
end

local function resLabel( pnames, tnames )
	local known = {
		PHYSICAL  = L.INSPECT_RES_PHYSICAL,
		ELEMENTAL = L.INSPECT_RES_ELEMENTAL,
		DIVINE    = L.INSPECT_RES_DIVINE,
		NATURE    = L.INSPECT_RES_NATURE,
	}
	return function( k )
		-- the key is what is left of the stat's sysName, and clients differ in
		-- how much prefix that is (ENUM_EDIVINE, RESISTANCE_DIVINE)
		local upper = tostring( k ):upper()
		local name = pnames[ k ] or tnames[ k ]
		for word, label in pairs( known ) do
			if upper:find( word, 1, true ) then name = label end
		end
		return L.INSPECT_RES_PREFIX .. (name or tostring( k ))
	end
end

local function mapSum( m )
	local s = 0
	for _, v in pairs( m ) do s = s + v end
	return s
end

local EMPTY = newStats()

-- The stats of one stat block (the totals or one item) as rows.
local function emitStats( rows, p, t, headers )
	emitGroup( rows, headers and L.INSPECT_HDR_INNATE, p.innate, t.innate,
		namesLabel( p.innateNames, t.innateNames ) )
	emitGroup( rows, headers and L.INSPECT_HDR_SPEC, p.spec, t.spec,
		namesLabel( p.specNames, t.specNames ) )
	if headers then
		-- gear points only: power, damage and resistances are other units
		local ps = mapSum( p.innate ) + mapSum( p.spec )
		local ts = mapSum( t.innate ) + mapSum( t.spec )
		if ps ~= 0 or ts ~= 0 then
			rows[ #rows + 1 ] = { label = L.INSPECT_ROW_SUM, p = ps, t = ts, d = ts - ps, hl = true }
		end
		rows[ #rows + 1 ] = { sep = true, label = L.INSPECT_HDR_EQUIP }
	end
	for _, def in ipairs( MISC_STATS_KEYS ) do
		local pv = p.misc[ def.key ] or 0
		local tv = t.misc[ def.key ] or 0
		if headers or pv ~= 0 or tv ~= 0 then
			statRow( rows, L[ def.labelKey ], pv, tv )
		end
	end
end

-- Totals with the patron's power folded into Power, the way the player sees it.
local function withFairy( snap )
	local misc = {}
	for k, v in pairs( snap.totals.misc ) do misc[ k ] = v end
	misc.power = (misc.power or 0) + snap.fairyPower
	local out = {}
	for k, v in pairs( snap.totals ) do out[ k ] = v end
	out.misc = misc
	return out
end

-- The rows of the popup from two snapshots. `theirs` is nil while the target's
-- equipment has not been read (or never will be: an enemy) — then only what
-- needs no inspect lock is listed. `payload` is the target's LibGS payload or
-- nil; it only supplies colours.
function Inspect.InspectCompare( mine, theirs, payload )
	local rows = {}
	payload = type( payload ) == "table" and payload or {}

	if not theirs then return rows end

	rows[ #rows + 1 ] = { label = L.INSPECT_ROW_GS, p = mine.gs, t = theirs.gs,
		d = theirs.gs - mine.gs, tClass = payload.gearscoreStyle }

	-- Progression: runes, patron, artifacts
	rows[ #rows + 1 ] = { sep = true, label = L.INSPECT_HDR_PROGRESS }
	if mine.runes and theirs.runes then
		rows[ #rows + 1 ] = { label = L.INSPECT_ROW_RUNES_OFF,
			p = ranksText( mine.runes.off ), t = ranksText( theirs.runes.off ),
			d = sum( theirs.runes.off ) - sum( mine.runes.off ),
			tClass = payload.runesStyleOffensive }
		rows[ #rows + 1 ] = { label = L.INSPECT_ROW_RUNES_DEF,
			p = ranksText( mine.runes.def ), t = ranksText( theirs.runes.def ),
			d = sum( theirs.runes.def ) - sum( mine.runes.def ),
			tClass = payload.runesStyleDefensive }
	end
	rows[ #rows + 1 ] = { label = L.INSPECT_ROW_FAIRY,
		p = FAIRY_TEXT[ mine.fairyRank + 1 ] or "-", t = FAIRY_TEXT[ theirs.fairyRank + 1 ] or "-",
		d = theirs.fairyRank - mine.fairyRank, tClass = payload.fairyStyle }
	for i = 1, 3 do
		statRow( rows, string.format( L.INSPECT_ROW_ART_FMT, i ), mine.arts[ i ], theirs.arts[ i ] )
	end

	-- Totals
	local pt, tt = withFairy( mine ), withFairy( theirs )
	emitStats( rows, pt, tt, true )
	statRow( rows, L.INSPECT_ROW_FAIRY_POWER, mine.fairyPower, theirs.fairyPower )
	emitGroup( rows, L.INSPECT_HDR_RESIST, pt.res, tt.res, resLabel( pt.resNames, tt.resNames ) )

	-- Item by item
	local first = true
	for _, slot in ipairs( C().slots ) do
		local p, t = mine.slots[ slot ], theirs.slots[ slot ]
		if p or t then
			if first then
				rows[ #rows + 1 ] = { sep = true, label = L.INSPECT_HDR_ITEMS }
				first = false
			end
			rows[ #rows + 1 ] = { item = true,
				pName = p and p.name, pIcon = p and p.icon, pStyle = p and p.style,
				tName = t and t.name, tIcon = t and t.icon, tStyle = t and t.style }
			p, t = p or EMPTY, t or EMPTY
			if p.gs or t.gs then
				statRow( rows, L.INSPECT_ROW_ITEM_GS, p.gs or 0, t.gs or 0 )
			end
			emitStats( rows, p, t, false )
			emitGroup( rows, nil, p.res, t.res, resLabel( p.resNames, t.resNames ) )
		end
	end
	return rows
end

--------------------------------------------------------------------------------
-- Acquisition
--------------------------------------------------------------------------------

-- LibGS owns the inspect: it inspects every new target and closes the inspect
-- inside its own EVENT_INSPECT_STARTED handler. The popup therefore never
-- starts an inspect on the normal path — it asks LibGS and takes its snapshot
-- while LibGS (or anybody else) holds the lock. Only when nothing came for
-- OWN_AFTER ticks does it start one inspect of its own (LibGS switches
-- itself off until the next zone after an inspect-forbidden map and then
-- swallows requests silently), and after GIVE_UP ticks it says so.
local OWN_AFTER = 2
local GIVE_UP   = 5

-- One step of the popup's acquisition for the unit it is open on. `st` is the
-- state table (start with {}), `ev` the event, `f` the facts the event needs:
--   "open"    { unit, enemy }   the popup opens on / switches to a unit
--   "have"                      a snapshot was taken
--   "started" { readable }      EVENT_INSPECT_STARTED, or LibGS has the data
--   "tick"    { exists, readable, isTarget, busy }   once a second while open
--   "close"
-- `readable` — the inspect lock is on this unit right now; `busy` — some
-- inspect is in flight. Returns what the caller has to do, or nil:
--   "request"   ask LibGS for the unit
--   "snapshot"  read the equipment now
--   "ownStart"  start the popup's own inspect (once per unit)
--   "nodata"    tell the player nothing came
function Inspect.InspectAcquire( st, ev, f )
	if ev == "open" then
		-- re-entrant: the unit menu opens the popup before the target switches,
		-- the target change then opens it again for the same unit
		if st.unit == f.unit then return nil end
		st.unit, st.enemy = f.unit, f.enemy and true or false
		st.have, st.ticks, st.ownTried, st.nodata = false, 0, false, false
		-- an enemy's equipment is not ours to read
		if st.enemy then return nil end
		return "request"
	end
	if ev == "close" then
		st.unit = nil
		return nil
	end
	if not st.unit or st.enemy then return nil end
	if ev == "have" then
		st.have, st.nodata = true, false
		return nil
	end
	if st.have then return nil end
	if ev == "started" then
		return f.readable and "snapshot" or nil
	end
	if ev == "tick" then
		st.ticks = st.ticks + 1
		if f.exists and f.readable then return "snapshot" end
		if f.exists and not st.ownTried and st.ticks >= OWN_AFTER
				and f.isTarget and not f.busy then
			st.ownTried = true
			return "ownStart"
		end
		if not st.nodata and (not f.exists or st.ticks >= GIVE_UP) then
			st.nodata = true
			return "nodata"
		end
	end
	return nil
end
