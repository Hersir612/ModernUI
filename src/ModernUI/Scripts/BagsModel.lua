-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: BagsModel — the widget-free half of the bags-and-bank module
--
-- Everything here is a plain function of its arguments (plus reads of
-- containerLib / itemLib / avatar where the name says "read"), so the harness
-- tests it without widgets: sections of a container, the grid layout, the
-- per-slot facts, the sort comparator and the move list it turns into for
-- avatar.ArrangeContainerItems, the search match, the money text and the
-- "new item" marks.
--
-- Slot numbers are the engine's: 0-based, absolute within the container; a
-- pocket is a run [first, first + size) of the inventory. ArrangeContainerItems
-- takes pocket-local indices, bagBuildMoves returns them.
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- Sections
--------------------------------------------------------------------------------

-- Read: the sections of one container, in display order. A section is
-- { cont, pocket, first, size, title } — `pocket` is what ArrangeContainerItems
-- wants (-1 = the base bag), `title` a WString or nil. The inventory is the base
-- bag plus the pockets; any other container is one section.
function bagReadSections( cont )
	local out = {}
	if cont == ITEM_CONT_INVENTORY then
		local base = avatar.InventoryGetBaseBagSlotCount() or 0
		out[ 1 ] = { cont = cont, pocket = -1, first = 0, size = base }
		local n = avatar.InventoryGetPocketsCount() or 0
		for i = 0, n - 1 do
			local info = avatar.InventoryGetPocketInfo( i )
			if type( info ) == "table" and (info.size or 0) > 0 then
				out[ #out + 1 ] = { cont = cont, pocket = i, first = info.firstIndex or 0,
					size = info.size, title = info.name }
			end
		end
	else
		local size = containerLib.GetSize( cont ) or 0
		if size > 0 then out[ 1 ] = { cont = cont, pocket = -1, first = 0, size = size } end
	end
	return out
end

-- The slot a part of the stack in `slot` goes to: the first empty one of the
-- same section, else the first empty one of any other; nil when there is none.
-- `items` is containerLib.GetItems of the container.
function bagFirstFree( items, sections, slot )
	local own, fallback = nil, nil
	for _, sec in ipairs( sections ) do
		local mine = slot >= sec.first and slot < sec.first + sec.size
		for s = sec.first, sec.first + sec.size - 1 do
			if items[ s ] == nil then
				if mine then own = own or s else fallback = fallback or s end
				break
			end
		end
	end
	return own or fallback
end

--------------------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------------------

-- The grid, ElvUI style: as many columns as fit the width, slots left to right.
-- opts = { width, size, spacing, pad, split, splitSpacing, headerH, reverse }.
-- With `split` every section starts a new row, and a titled one gets a header
-- row of headerH above it; sections after the first are pushed down by
-- splitSpacing. `reverse` fills from the last slot of the last section.
-- Returns { cols, cells = { { sec, slot, x, y } ... }, headers = { { sec, y } },
-- height } — height of the grid area, pads included.
function bagLayout( sections, opts )
	local size, spacing, pad = opts.size, opts.spacing or 0, opts.pad or 0
	local step = size + spacing
	local cols = math.floor( (opts.width - 2 * pad + spacing) / step )
	if cols < 1 then cols = 1 end
	local cells, headers = {}, {}
	local y = pad
	local col = 0
	local rowUsed = false
	local order = {}
	for i = 1, #sections do order[ i ] = opts.reverse and (#sections + 1 - i) or i end
	for k, si in ipairs( order ) do
		local sec = sections[ si ]
		if opts.split then
			if rowUsed then y = y + step; col = 0; rowUsed = false end
			if k > 1 then y = y + (opts.splitSpacing or 0) end
			if sec.title and (opts.headerH or 0) > 0 then
				headers[ #headers + 1 ] = { sec = si, y = y }
				y = y + opts.headerH
			end
		end
		for j = 0, sec.size - 1 do
			local slot = opts.reverse and (sec.first + sec.size - 1 - j) or (sec.first + j)
			if col >= cols then y = y + step; col = 0 end
			cells[ #cells + 1 ] = { sec = si, slot = slot, x = pad + col * step, y = y }
			col = col + 1
			rowUsed = true
		end
	end
	local height = y + (rowUsed and size or 0) + pad
	return { cols = cols, cells = cells, headers = headers, height = height }
end

-- The stock bag window reshaped (BagsStock.lua). The stock grid is `lines`
-- rows of `perLine` slots, each row a widget of its own that the stock script
-- shows or hides whole; so the new grid keeps the rows and stands several of
-- them side by side. opts = { width (the room for slots), size, spacing,
-- lines (visible rows), perLine }. Returns { across (rows of the stock grid in
-- one of ours), rows, lineW, step, width, height, line = { [k] = { col, row } } }
-- - width and height of the slot area, without the gap after the last slot.
function bagStockLayout( opts )
	local size, spacing, perLine = opts.size, opts.spacing or 0, opts.perLine
	local step = size + spacing
	local lineW = perLine * step
	local lines = math.max( 1, opts.lines or 1 )
	local across = math.floor( ((opts.width or 0) + spacing) / lineW )
	if across < 1 then across = 1 end
	if across > lines then across = lines end
	local rows = math.ceil( lines / across )
	local line = {}
	for k = 1, lines do
		line[ k ] = { col = (k - 1) % across, row = math.floor( (k - 1) / across ) }
	end
	return { across = across, rows = rows, lineW = lineW, step = step,
		width = across * lineW - spacing, height = rows * step - spacing, line = line }
end

--------------------------------------------------------------------------------
-- Slot facts
--------------------------------------------------------------------------------

-- ITEM_QUALITY_* is an engine enum with no documented numeric order, so the
-- sort ranks through its own table (built on first use: the harness defines
-- the constants inside its test).
local qualityMaps = nil -- { rank = {}, class = {} }

local function quality()
	if qualityMaps then return qualityMaps end
	local rankOf, classOf = {}, {}
	local list = {
		{ ITEM_QUALITY_JUNK, "Junk" }, { ITEM_QUALITY_GOODS, "Goods" },
		{ ITEM_QUALITY_COMMON, "Common" }, { ITEM_QUALITY_UNCOMMON, "Uncommon" },
		{ ITEM_QUALITY_RARE, "Rare" }, { ITEM_QUALITY_EPIC, "Epic" },
		{ ITEM_QUALITY_LEGENDARY, "Legendary" }, { ITEM_QUALITY_RELIC, "Relic" },
		{ ITEM_QUALITY_DRAGON, "Dragon" },
	}
	for rank, e in ipairs( list ) do
		if e[ 1 ] ~= nil then
			rankOf[ e[ 1 ] ] = rank
			classOf[ e[ 1 ] ] = e[ 2 ]
		end
	end
	qualityMaps = { rank = rankOf, class = classOf }
	return qualityMaps
end

function bagQualityRank( q )
	if q == nil then return 0 end
	return quality().rank[ q ] or 0
end

-- PALETTE_ITEM_QUALITY class name for an ITEM_QUALITY_* value, or nil.
function bagQualityClass( q )
	if q == nil then return nil end
	return quality().class[ q ]
end

-- cp1251-aware lowercase. Names (userMods.FromWString) and chat/input text
-- arrive as cp1251 bytes and string.lower folds ASCII only: А-Я is 0xC0-0xDF,
-- Ё is 0xA8 (its lowercase 0xB8).
function lowerCp1251( s )
	s = string.lower( tostring( s ) )
	-- The client hands some text over in UTF-8 (in game, 2026-10-10: the
	-- search told capitals from small letters). A string that is valid UTF-8
	-- with Cyrillic in it is folded as such: U+0410-042F and U+0401.
	if string.find( s, "[\208\209][\128-\191]" ) then
		local rest = string.gsub( s, "[\194-\223][\128-\191]", "" )
		rest = string.gsub( rest, "[\224-\239][\128-\191][\128-\191]", "" )
		if not string.find( rest, "[\128-\255]" ) then
			return (string.gsub( s, "\208([\129\144-\175])", function( ch )
				local b = string.byte( ch )
				if b == 129 then return "\209\145" end
				if b < 160 then return "\208" .. string.char( b + 32 ) end
				return "\209" .. string.char( b - 32 )
			end ))
		end
	end
	return (string.gsub( s, "[\168\192-\223]", function( ch )
		local b = string.byte( ch )
		return string.char( b == 168 and 184 or b + 32 )
	end ))
end

-- Read: what the painter and the comparator need of one item. `name` (lower
-- case, cp1251) is filled only when `withName` — the search and the sort want
-- it, a plain repaint does not.
function bagReadFacts( itemId, withName )
	local f = { id = itemId }
	local info = itemLib.GetItemInfo( itemId )
	if info then
		f.icon, f.level, f.dress = info.icon, info.level or 0, info.dressSlot
		f.showLevel = info.isDressable or info.forceShowLevel or false
		if withName and info.name then
			f.name = lowerCp1251( userMods.FromWString( info.name ) or "" )
		end
	end
	local q = itemLib.GetQuality( itemId )
	if q then
		f.quality, f.border = q.quality, q.isNeedVisualize and true or false
	end
	f.rank = bagQualityRank( f.quality )
	local st = itemLib.GetStackInfo( itemId )
	f.count = st and st.count or 1
	f.res = itemLib.GetResourceId( itemId )
	local cat = itemLib.GetCategory( itemId )
	local ci = cat and itemLib.GetCategoryInfo( cat )
	f.cat = ci and ci.sysName or ""
	local price = itemLib.GetPriceInfo( itemId )
	-- basePrice, not sellPrice: the sell price follows the current vendor, and
	-- the order must not change with the NPC one talks to.
	f.price = price and price.basePrice or 0
	return f
end

local function bagSlotInfo( itemId )
	local slot = itemLib.GetSlotFullInfo and itemLib.GetSlotFullInfo( itemId )
	if slot and not slot.isEmpty and slot.id == itemId then return slot end
end

local function bagLookName( itemId, info )
	local name = (info and info.name) or (itemLib.GetName and itemLib.GetName( itemId ))
	if name then return lowerCp1251( userMods.FromWString( name ) or "" ) end
	if not info then
		local fallback = itemLib.GetItemInfo( itemId )
		if fallback and fallback.name then return lowerCp1251( userMods.FromWString( fallback.name ) or "" ) end
	end
end

-- Read: what a slot painter needs: { id, icon, count, quality, border } and,
-- with `withName`, the lower-case cp1251 name for the search; then the marks -
-- level (and whether the item shows it), charges, the time a temporary item
-- has left, cursed. The native slot snapshot supplies the common visual fields.
function bagReadLook( itemId, withName )
	local look = { id = itemId, count = 1 }
	local slot = bagSlotInfo( itemId )
	local info
	-- The stock snapshot can omit level for gear whose level ModernUI shows.
	if not (slot and slot.texture and slot.level) then info = itemLib.GetItemInfo( itemId ) end
	look.icon = (slot and slot.texture) or (info and info.icon)
	look.level = (slot and slot.level) or (info and info.level) or 0
	look.showLevel = slot ~= nil and slot.level ~= nil
		or (info ~= nil and (info.isDressable or info.forceShowLevel) and true or false)
	if withName then look.name = bagLookName( itemId, info ) end
	local q = (slot and slot.quality) or itemLib.GetQuality( itemId )
	if q then
		look.quality, look.border = q.quality, q.isNeedVisualize and true or false
	end
	if slot then
		look.count = slot.stackCount or 1
	else
		local st = itemLib.GetStackInfo( itemId )
		if st and st.count then look.count = st.count end
	end
	local charges = (not slot or slot.chargesCount) and itemLib.GetCountInfo and itemLib.GetCountInfo( itemId )
	if charges and (charges.limit or 0) > 1 then look.charges = charges.count end
	local temp = itemLib.GetTemporaryInfo and itemLib.GetTemporaryInfo( itemId )
	if temp and (tonumber( temp.remainingMs ) or 0) > 0 then look.tempLeft = tonumber( temp.remainingMs ) end
	look.cursed = itemLib.IsCursed and itemLib.IsCursed( itemId ) or false
	return look
end

-- The item's quality in per cent, as a slot has room for it, or nil. It is
-- the item's stat budgets (itemLib.GetBudgets): only crafted gear has them,
-- as { [0] = 100, [1] = 110, [2] = 110 } - the main one, always 100, then the
-- defence and the offence ones (in game, 2026-10-11; GetMetaInfo().improvement
-- is -100 on everything that is not a meta item and is not this number).
-- Both alike: "110%"; apart: offence / defence, "110/90".
function bagBudgetText( budgets )
	if type( budgets ) ~= "table" then return nil end
	local def, off = tonumber( budgets[ 1 ] ), tonumber( budgets[ 2 ] )
	local one = off or def
	if not one then return nil end
	if def and off and def ~= off then return math.floor( off ) .. "/" .. math.floor( def ) end
	return math.floor( one ) .. "%"
end

-- Read: the little the stock-shape mode writes on a stock slot - the level
-- (and whether the item shows one), the quality the item wants shown, the
-- time a temporary item has left and, with `withName`, the lower-case name
-- for the search. Four engine calls.
function bagReadMark( itemId, withName )
	local info = itemLib.GetItemInfo( itemId )
	if not info then return { level = 0, showLevel = false } end
	local mark = { level = info.level or 0, showLevel = (info.isDressable or info.forceShowLevel) and true or false }
	if withName and info.name then mark.name = lowerCp1251( userMods.FromWString( info.name ) or "" ) end
	local q = itemLib.GetQuality and itemLib.GetQuality( itemId )
	if q and q.isNeedVisualize then mark.quality = q.quality end
	local temp = itemLib.GetTemporaryInfo and itemLib.GetTemporaryInfo( itemId )
	if temp and (tonumber( temp.remainingMs ) or 0) > 0 then mark.tempLeft = tonumber( temp.remainingMs ) end
	-- Its quality in per cent (crafted gear only).
	mark.budget = bagBudgetText( itemLib.GetBudgets and itemLib.GetBudgets( itemId ) )
	return mark
end

-- Read: milliseconds until the item can be used again, or nil. An item's
-- cooldown is the cooldown of the spell it carries, or its daily one
-- (itemLib.GetStateCooldownMs), whichever ends later.
function bagReadCooldown( itemId )
	local left = 0
	local spell = itemLib.GetSpell and itemLib.GetSpell( itemId )
	if spell then
		local cd = spellLib.GetCooldown( spell )
		left = cd and tonumber( cd.remainingMs ) or 0
	end
	if itemLib.GetStateCooldownMs then
		-- It returns no value at all without a cooldown (Allods Lua API errata):
		-- the parentheses make that nil.
		local daily = tonumber( (itemLib.GetStateCooldownMs( itemId )) ) or 0
		if daily > left then left = daily end
	end
	return left > 0 and left or nil
end

-- Time left as the few characters a cell has room for: seconds as a bare
-- number, then minutes, hours and days rounded up, with the unit's suffix.
-- units = { m, h, d }.
function bagFormatCooldown( ms, units )
	local s = math.ceil( ms / 1000 )
	if s < 60 then return tostring( s ) end
	if s < 3600 then return math.ceil( s / 60 ) .. units[ 1 ] end
	if s < 86400 then return math.ceil( s / 3600 ) .. units[ 2 ] end
	return math.ceil( s / 86400 ) .. units[ 3 ]
end

-- Width of the dark plate the time a temporary item has left is written on:
-- the digits and one letter of the unit, 8 px a character at the plate's font
-- (the addon cannot measure a text).
function bagTempWidth( text )
	local digits = #string.match( text, "^%d*" )
	return (digits + (#text > digits and 1 or 0)) * 8 + 6
end

--------------------------------------------------------------------------------
-- Sort
--------------------------------------------------------------------------------

-- ElvUI's DefaultSort (Sort.lua) on Allods fields. Keys, first difference wins:
-- empty slots last; the same resource together, fuller stacks first; quality
-- down; category; equipment slot; level down; price down; name; and the
-- original index last, so the order is strict (table.sort needs that — a
-- non-strict comparator raises "invalid order function").
-- a, b: { empty = true } or facts, both carrying `idx`.
function bagCompare( a, b )
	if a.empty ~= b.empty then return b.empty == true end
	if a.empty then return a.idx < b.idx end
	if a.res ~= nil and a.res == b.res then
		if a.count ~= b.count then return a.count > b.count end
		return a.idx < b.idx
	end
	if a.rank ~= b.rank then return a.rank > b.rank end
	if a.cat ~= b.cat then return a.cat < b.cat end
	local da, db = a.dress or -1, b.dress or -1
	if da ~= db then return da < db end
	if a.level ~= b.level then return a.level > b.level end
	if a.price ~= b.price then return a.price > b.price end
	local na, nb = a.name or "", b.name or ""
	if na ~= nb then return na < nb end
	return a.idx < b.idx
end

-- One section's move list for avatar.ArrangeContainerItems: moves[to] = from,
-- both pocket-local and 0-based. `entries[i]` (i = 0..n-1, pocket-local) is
-- facts or { empty = true }. `inverted` packs the items at the end instead.
--
-- The list is a permutation of 0..len-1 with len <= n: the trailing run of
-- slots that keep their content is cut off. The client refuses a list as long
-- as the whole 84-slot bag with "Invalid Moves size" while shorter ones pass
-- (Allods Lua API errata), and a slot that stays put has nothing to say anyway.
-- Empty slots sort by index, so the empties already at the tail stay there
-- and the cut is the deepest one a permutation allows.
-- Returns moves, len — or nil when the section is already in order (no server
-- round trip for nothing).
--
-- `cap` (optional) is the longest list the client takes. In game (2026-10-08) a
-- list as long as the section - 84 of 84 - is refused whatever it holds, and
-- 80, 81, 82 and 83 pass: the caller gives n - 1. Only the first `cap` slots
-- are then sorted among themselves; the slots past them stay as they are.
function bagBuildMoves( entries, n, inverted, cap, ascending )
	if cap and cap < n then n = cap end
	local list = {}
	for i = 0, n - 1 do
		local e = entries[ i ] or { empty = true }
		e.idx = i
		list[ i + 1 ] = e
	end
	table.sort( list, bagCompare )
	-- Ascending: the items in the opposite order, the empty slots still last.
	if ascending then
		local m = 0
		for i = 1, n do if not list[ i ].empty then m = i end end
		for i = 1, math.floor( m / 2 ) do list[ i ], list[ m + 1 - i ] = list[ m + 1 - i ], list[ i ] end
	end
	local moves, last = {}, -1
	for to = 0, n - 1 do
		local from = inverted and list[ n - to ].idx or list[ to + 1 ].idx
		moves[ to ] = from
		if from ~= to then last = to end
	end
	if last < 0 then return nil end
	for to = last + 1, n - 1 do moves[ to ] = nil end
	return moves, last + 1
end

--------------------------------------------------------------------------------
-- Search
--------------------------------------------------------------------------------

-- Plain substring, case-folded: `query` as typed (cp1251), `name` already lower
-- case (bagReadFacts). An empty query matches everything.
function bagMatch( query, name )
	if query == nil or query == "" then return true end
	if not name then return false end
	return string.find( name, lowerCp1251( query ), 1, true ) ~= nil
end

--------------------------------------------------------------------------------
-- Money
--------------------------------------------------------------------------------

-- A whole number with an apostrophe between every three digits: 12'195'873.
function bagGroupDigits( n )
	local s = string.format( "%.0f", n )
	local k
	repeat s, k = string.gsub( s, "^(%d+)(%d%d%d)", "%1'%2" ) until k == 0
	return s
end

-- Coppers as text. fmt: "FULL" — every unit; "SHORT" — the highest non-zero unit
-- only; "SMART" (default) — from the highest non-zero unit down. units =
-- { g, s, c } suffixes (locale). avatar.GetMoney is typed int64: tonumber
-- turns whatever the client hands over into a number.
-- The coins a sum is shown in, highest first: { { unit = 1 gold | 2 silver |
-- 3 copper, value = number, text = the value with its digits grouped } ... },
-- by the money format setting.
function bagMoneyParts( copper, fmt )
	local m = splitMoney( math.max( 0, tonumber( copper ) or 0 ) )
	local parts = {}
	local vals = { m.gold, m.silver, m.copper }
	local started = fmt == "FULL"
	for i = 1, 3 do
		if vals[ i ] > 0 or started or (i == 3 and #parts == 0) then
			parts[ #parts + 1 ] = { unit = i, value = vals[ i ], text = bagGroupDigits( vals[ i ] ) }
			started = true
			if fmt == "SHORT" then break end
		end
	end
	return parts
end

function bagFormatMoney( copper, fmt, units )
	local out = {}
	for i, part in ipairs( bagMoneyParts( copper, fmt ) ) do out[ i ] = part.text .. units[ part.unit ] end
	return table.concat( out, " " )
end

--------------------------------------------------------------------------------
-- New-item marks
--------------------------------------------------------------------------------

-- marks[cont][slot] = itemId. A move inside the bags arrives as REMOVED then
-- ADDED with isNewItem = false: the mark follows the item when the removed one
-- was marked (ObjectId compares with ==, never as a table key — O.5).
function bagNewMarks()
	return { marks = {}, moving = {} }
end

function bagNewOnAdded( t, cont, slot, itemId, isNew )
	t.marks[ cont ] = t.marks[ cont ] or {}
	if isNew then
		t.marks[ cont ][ slot ] = itemId
		return true
	end
	for i = #t.moving, 1, -1 do
		if t.moving[ i ] == itemId then
			table.remove( t.moving, i )
			t.marks[ cont ][ slot ] = itemId
			return true
		end
	end
	return false
end

function bagNewOnRemoved( t, cont, slot )
	local m = t.marks[ cont ]
	local id = m and m[ slot ]
	if id == nil then return false end
	m[ slot ] = nil
	t.moving[ #t.moving + 1 ] = id
	-- A removal that is not half of a move never gets its ADDED: keep the
	-- carry list short.
	if #t.moving > 8 then table.remove( t.moving, 1 ) end
	return true
end

function bagNewIs( t, cont, slot )
	local m = t.marks[ cont ]
	return m ~= nil and m[ slot ] ~= nil
end

function bagNewClear( t, cont, slot )
	if slot == nil then
		t.marks[ cont ] = nil
	elseif t.marks[ cont ] then
		t.marks[ cont ][ slot ] = nil
	end
	t.moving = {}
end
