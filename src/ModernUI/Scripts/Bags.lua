-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Bags — the bag and the bank windows (ElvUI Bags), controller
--
-- EXPERIMENTAL: part of the bag API is protected (see RMB below), so these
-- windows cannot replace the stock ones. They have no settings rows and are
-- turned on with /mui bags only; the way forward is the stock window in our
-- shape (BagsStock.lua).
--
-- One window for the whole inventory: the base bag and every pocket under its
-- title; and one for the bank (ITEM_CONT_DEPOSITE), which mirrors the stock
-- ContextDepositeBox window the same way and shares everything below - a "box"
-- is the state of one of the two. What the phase-0 probe (BagsProbe.lua, Allods Lua API errata) settled is
-- what this file is built on:
--   * mirror  — the stock ContextBag stays loaded (unloading it takes the bag
--               key away, and its script events never reach an addon). Its
--               window is parked (faded out) and ours copies its IsVisible()
--               from a 100 ms DelayedCall poll: the bag key and Esc stay with
--               the stock code, so our window has no close button.
--   * DnD     — every cell is registered with the stock bag's own DnD id, so
--               the stock ContextDragNDrop moves, sells and binds the items;
--               there is no move or sell code here.
--   * RMB     — use / equip only: an addon cannot tell the stock code
--               "sell this" or "attach this" (no quick click at the vendor,
--               the mail, the bank, the trade or the auction). An item that
--               is used ON another one is picked with RMB and applied with
--               the next click on a cell of either window.
--   * sort    — one avatar.ArrangeContainerItems per section; one call makes
--               the client fire three events per item of the WHOLE inventory,
--               so a repaint is never done from an event: events mark slots
--               dirty and one delayed flush paints them, under a budget.
--
-- Layers:
--   - bagOps   — the widget backend (BagsView.lua builds the real one on the
--                first enable; the harness installs a counting fake). Engine
--                getters are called from here directly, as Nameplates does.
--   - cells    — cell i shows inventory slot i - 1, for life: its DnD id never
--                changes, the layout only moves it.
--   - events   — ADDED / REMOVED are held while the module is on (the "new
--                item" marks need them with the window closed); the rest are
--                registered on show and unregistered on hide.
--
-- The bank's content can be read only while it is open (a getter on a closed
-- bank logs an engine error), so every read of it is behind containerLib.IsOpen.
-- Its cells take the stock bank's DnD id; there is no right click in the bank.
--
-- With settings.bagsEnabled off nothing here runs: no handlers, no poll, no
-- widgets. settings.bankEnabled off leaves the stock bank window alone. Chat and log text stays ASCII (CI re-encodes only Locales/rus.lua).
--------------------------------------------------------------------------------

local BAG_POLL_MS      = 100  -- mirror poll period
local BAG_EXILE_POLLS  = 10   -- re-park the stock windows every this many polls
local BAG_FLUSH_MS     = 50   -- dirty slots wait this long for their neighbours
local BAG_SORT_GAP_MS  = 2500 -- between two arranges; a sooner one is dropped
local BAG_PAINT_BUDGET = 96   -- slot paints per flush; the rest go next frame
local BAG_BULK_READ    = 8    -- more dirty slots than this: one GetItems
local BAG_CD_TICK_MS   = 500  -- the time left on the cells is rewritten this often
-- Window chrome around the grid (the XDB of Widgets/Bags agrees with these).
local BAG_HEADER_H  = 30
local BAG_FOOTER_H  = 24
local BAG_PAD       = 6
local BAG_SECTION_H = 16

-- Widget backends; false until the first enable (see npOps for why not nil).
Global( "bagOps", false )
Global( "bankOps", false )
Global( "overOps", false )
-- /mui bagprobe kb puts a function here: it is told about every cell click.
Global( "bagProbeOnClick", false )

-- One window's state. `stat` are the counters the harness reads.
local function newBox( headerH, footerH )
	return {
		cont = nil,           -- ITEM_CONT_*, set on enable
		ops = false,          -- the window's backend while the box is in use
		headerH = headerH,    -- chrome above and below the grid
		footerH = footerH,
		h = 0,                -- height of the last layout, chrome included
		shown = false,        -- our window mirrors an open stock one
		sortGen = 0,          -- a sort step dies when its generation is stale
		sortQueue = nil,      -- sections a running sort still has to look at (indices); nil = idle
		sortAgain = false,    -- that section is on its second pass
		total = 0,            -- slots of the container
		geomKey = nil,        -- what the current layout was computed from
		lookKey = nil,        -- ...and what the cells were painted with
		layoutGen = 0,
		pos = {},             -- [slot] = { x, y } of the current layout
		slotSize = 0,
		placedGen = {},       -- [slot] = layoutGen the cell was last placed for
		slots = {},           -- [slot] = look of the painted item, nil when empty
		cds = {},             -- [slot] = abs ms when the item's cooldown ends
		temps = {},           -- [slot] = abs ms when a temporary item is gone
		dirty = {}, dirtyN = 0, dirtyLo = 0, dirtyHi = -1,
		flushPending = false,
		cellsSeen = 0,        -- cells the backend had at the last flush
		stat = { flushes = 0, paints = 0, fulls = 0, polls = 0, arranges = 0, cdTicks = 0 },
	}
end

local bag  = newBox( BAG_HEADER_H, BAG_FOOTER_H )
local bank = newBox( BAG_HEADER_H, 0 )
-- The overflow bag (ITEM_CONT_INVENTORY_OVERFLOW): what did not fit. Not a
-- window of its own - a strip at the bottom of the bag window, there only
-- while it holds something. Its size floats with its content, so it is never
-- read by slot number (containerLib.GetItem throws on a slot that is gone).
local over = newBox( 0, 0 )

-- What the two windows share.
local mod = {
	on = false,           -- module enabled: poll and ADDED/REMOVED live
	pollGen = 0,          -- a poll chain dies when its generation is stale
	polls = 0,
	visible = 0,          -- windows shown: the visible-only events follow it
	sortSentAt = nil,     -- when the last arrange went out (abs ms), either window
	hoverSlot = nil,      -- the bag slot the cursor was over last (the probe asks)
	useSrc = nil,         -- the item waiting to be used on another one
	useActivator = false, -- ...as its activator (avatar.ActivateItem)
	pointSrc = nil,       -- the item waiting for a point on the ground
	pointGen = 0,
	cdGen = 0,            -- the cooldown ticker dies when its generation is stale
	cdTicking = false,
	query = "",           -- search text as typed (cp1251)
	marks = bagNewMarks(),
}

-- Counters the harness reads (and /mui bags status prints).
local bagStat = bag.stat

function bagsStat()
	return bagStat
end

function bankStat()
	return bank.stat
end

function bagsIsShown()
	return bag.shown
end

function bankIsShown()
	return bank.shown
end

function bagsOverflowIsShown()
	return over.shown
end

-- The bank answers its getters only while it is open.
local function readable( b )
	return b ~= bank or (containerLib.IsOpen( b.cont ) and true or false)
end

--------------------------------------------------------------------------------
-- Dirty slots and the flush
--------------------------------------------------------------------------------

local function scheduleFlush( b, ms )
	if b.flushPending then return end
	b.flushPending = true
	E.Bags:Delay( ms, b.flushFn )
end

local function clearDirty( b )
	b.dirty, b.dirtyN, b.dirtyLo, b.dirtyHi = {}, 0, 0, -1
end

local function markDirty( b, slot )
	if type( slot ) ~= "number" or slot < 0 or slot >= b.total then return end
	if not b.dirty[ slot ] then
		b.dirty[ slot ] = true
		if b.dirtyN == 0 then
			b.dirtyLo, b.dirtyHi = slot, slot
		else
			if slot < b.dirtyLo then b.dirtyLo = slot end
			if slot > b.dirtyHi then b.dirtyHi = slot end
		end
		b.dirtyN = b.dirtyN + 1
	end
	scheduleFlush( b, BAG_FLUSH_MS )
end

local function markAllDirty( b )
	b.dirty = {}
	for slot = 0, b.total - 1 do b.dirty[ slot ] = true end
	b.dirtyN, b.dirtyLo, b.dirtyHi = b.total, 0, b.total - 1
end

-- Rim colour of a painted item: quest first, then quality, then the plain rim.
local function rimColor( look )
	local colors = settings.colors
	if look.quest then return colors.bagQuestItem end
	if look.border and settings.bagsQualityColors then
		local class = bagQualityClass( look.quality )
		local c = class and PALETTE_ITEM_QUALITY[ class ]
		if c then return c end
	end
	return colors.bagSlotBorder
end

-- Cooldowns. A cell remembers when its item's cooldown ends; one ticker for
-- both windows rewrites the time left while any cell of a shown window has
-- one, and stops itself when none does. A closed window's entries go stale:
-- opening it repaints every cell, and a paint reads the cooldown anew.

local cdTick -- forward: setCooldown starts it

local function cdText( left )
	return bagFormatCooldown( left, { L.BAGS_CD_MIN, L.BAGS_CD_HOUR, L.BAGS_CD_DAY } )
end

local function cdStart()
	if mod.cdTicking then return end
	mod.cdTicking = true
	mod.cdGen = mod.cdGen + 1
	E.Bags:Delay( BAG_CD_TICK_MS, cdTick, mod.cdGen )
end

-- `left` = ms until the item of `slot` can be used again, nil = it can now.
local function setCooldown( b, slot, left )
	if not left then
		b.cds[ slot ] = nil
		b.ops.setCooldown( slot + 1, nil )
		return
	end
	b.cds[ slot ] = (common.GetAbsTimeMs() or 0) + left
	b.ops.setCooldown( slot + 1, cdText( left ) )
	cdStart()
end

-- The cell's top-left text: the time a temporary item has left (red, ticked
-- with the cooldowns), else the level of an item that shows it.
local function setCorner( b, slot, look )
	local left = look and look.tempLeft
	if left then
		b.temps[ slot ] = (common.GetAbsTimeMs() or 0) + left
		b.ops.setLevel( slot + 1, cdText( left ), true )
		cdStart()
		return
	end
	b.temps[ slot ] = nil
	local s = settings
	if look and s.bagsItemLevel and look.showLevel and (look.level or 0) >= (s.bagsItemLevelThreshold or 1) then
		b.ops.setLevel( slot + 1, tostring( look.level ), false )
	else
		b.ops.setLevel( slot + 1, nil, false )
	end
end

local function cdTickBox( b, now )
	local any = false
	if not b.shown then return any end
	for slot, endsAt in pairs( b.cds ) do
		local left = endsAt - now
		if left > 0 then
			any = true
			b.ops.setCooldown( slot + 1, cdText( left ) )
		else
			b.cds[ slot ] = nil
			b.ops.setCooldown( slot + 1, nil )
		end
	end
	for slot, endsAt in pairs( b.temps ) do
		local left = endsAt - now
		if left > 0 then
			any = true
			b.ops.setLevel( slot + 1, cdText( left ), true )
		else
			b.temps[ slot ] = nil
			b.ops.setLevel( slot + 1, nil, false )
		end
	end
	return any
end

-- One cell: where it stands (only when the layout changed under it), then what
-- it holds. `id` is the item in the slot or nil.
local function paintSlot( b, slot, id )
	local i = slot + 1
	local ops = b.ops
	if b.placedGen[ slot ] ~= b.layoutGen then
		local p = b.pos[ slot ]
		if p then ops.placeSlot( i, p.x, p.y, b.slotSize ) end
		b.placedGen[ slot ] = b.layoutGen
	end
	b.stat.paints = b.stat.paints + 1
	if id == nil then
		b.slots[ slot ] = nil
		ops.paintSlot( i, nil, nil, 0, settings.colors.bagSlotBg )
		ops.setDim( i, false )
		ops.setGlow( i, false )
		setCooldown( b, slot, nil )
		setCorner( b, slot, nil )
		ops.setMark( i, false )
		ops.setBusy( i, false )
		return
	end
	local query = mod.query
	local look = bagReadLook( id, query ~= "" )
	-- itemLib.IsQuestRelated has a card and no function in the client (in game,
	-- 2026-10-08): without it there is simply no quest rim.
	local isQuest = itemLib.IsQuestRelated
	look.quest = settings.bagsQuestColors and isQuest and isQuest( id ) or false
	b.slots[ slot ] = look
	-- A single item with charges shows them where a stack shows its count.
	local count = look.count
	if count <= 1 and look.charges then count = look.charges end
	ops.paintSlot( i, id, look.icon, count, rimColor( look ) )
	ops.setDim( i, query ~= "" and not bagMatch( query, look.name ) )
	ops.setGlow( i, settings.bagsNewItemGlow
		and bagNewIs( mod.marks, b.cont, slot ) or false )
	setCooldown( b, slot, bagReadCooldown( id ) )
	setCorner( b, slot, look )
	ops.setMark( i, look.cursed )
	-- A slot the server is still working on takes no action: it is shaded. Not
	-- asked of the overflow strip - its slot numbers go stale.
	local enabled = containerLib.IsItemSlotEnabled
	ops.setBusy( i, enabled ~= nil and b ~= over and enabled( b.cont, slot ) == false )
end

-- Paint the dirty slots, lowest first, up to the budget; what is left (and
-- what has no cell yet — the backend creates them a chunk per call) goes to
-- the next frame.
local function flushNow( b )
	local ops = b.ops
	if not b.shown or not ops or not readable( b ) then clearDirty( b ); return end
	if b.dirtyN == 0 then return end
	b.stat.flushes = b.stat.flushes + 1
	local have = ops.ensureSlots( b.dirtyHi + 1 )
	-- A storm repaints most of the bag: one GetItems instead of a GetItem each.
	local items = nil
	if b.dirtyN > BAG_BULK_READ or b == over then
		items = containerLib.GetItems( b.cont ) or {}
	end
	local budget = BAG_PAINT_BUDGET
	local slot, hi = b.dirtyLo, b.dirtyHi
	while slot <= hi and slot < have and budget > 0 do
		if b.dirty[ slot ] then
			b.dirty[ slot ] = nil
			b.dirtyN = b.dirtyN - 1
			budget = budget - 1
			local id
			if items then id = items[ slot ] else id = containerLib.GetItem( b.cont, slot ) end
			paintSlot( b, slot, id )
		end
		slot = slot + 1
	end
	if b.dirtyN == 0 then
		clearDirty( b )
	elseif budget == BAG_PAINT_BUDGET and have == b.cellsSeen then
		-- Nothing painted and no new cell either: the backend cannot make
		-- more. Give up instead of spinning a flush per frame.
		clearDirty( b )
	else
		b.dirtyLo = slot
		scheduleFlush( b, 1 )
	end
	b.cellsSeen = have
end

--------------------------------------------------------------------------------
-- Layout, money
--------------------------------------------------------------------------------

local function colorKey( c )
	return c and (c.r .. "," .. c.g .. "," .. c.b .. "," .. c.a) or "-"
end

-- The grid settings of a window. The bank is one section: nothing to split.
-- The overflow strip takes the bag's cells and is "split" for its title's sake.
local function geometry( b )
	local s = settings
	if b == over then
		return { width = s.bagsWidth, size = s.bagsSlotSize, spacing = s.bagsSpacing, pad = BAG_PAD,
			split = true, splitSpacing = 0, headerH = BAG_SECTION_H, reverse = false }
	end
	if b == bank then
		return { width = s.bankWidth, size = s.bankSlotSize, spacing = s.bankSpacing, pad = BAG_PAD,
			split = false, splitSpacing = 0, headerH = BAG_SECTION_H, reverse = s.bagsReverseSlots }
	end
	return { width = s.bagsWidth, size = s.bagsSlotSize, spacing = s.bagsSpacing, pad = BAG_PAD,
		split = s.bagsSplit, splitSpacing = s.bagsSplitSpacing, headerH = BAG_SECTION_H,
		reverse = s.bagsReverseSlots }
end

local setShown   -- forward: the bank closes from its own event, the strip with the bag
local overPrepare

-- Recompute the grid when what it depends on changed (settings, the sizes of
-- the sections) and mark every slot dirty when the look did. Returns false
-- without an avatar, and for a closed bank: the getters need both.
local function relayout( b )
	if not avatar.IsExist() or not readable( b ) then return false end
	local ops = b.ops
	local g = geometry( b )
	local sections = bagReadSections( b.cont )
	-- The bag window grows by the overflow strip, laid out first.
	local extra = b == bag and overPrepare() or 0
	if b == over and sections[ 1 ] then sections[ 1 ].title = userMods.ToWString( L.BAGS_OVERFLOW ) end
	local parts = { g.width, g.size, g.spacing, tostring( g.split ), g.splitSpacing, tostring( g.reverse ), extra }
	local total = 0
	for _, sec in ipairs( sections ) do
		parts[ #parts + 1 ] = sec.first .. ":" .. sec.size
		if sec.first + sec.size > total then total = sec.first + sec.size end
	end
	local geomKey = table.concat( parts, "|" )
	if geomKey ~= b.geomKey then
		b.geomKey = geomKey
		b.total = total
		local layout = bagLayout( sections, g )
		b.pos = {}
		for _, cell in ipairs( layout.cells ) do
			b.pos[ cell.slot ] = { x = cell.x, y = b.headerH + cell.y }
		end
		b.slotSize = g.size
		b.layoutGen = b.layoutGen + 1
		local headers = {}
		for k, h in ipairs( layout.headers ) do
			headers[ k ] = { title = sections[ h.sec ].title, y = b.headerH + h.y, sec = h.sec, width = g.width }
		end
		b.h = b.headerH + layout.height + b.footerH
		ops.setSize( g.width, b.h + extra )
		if b == bag and over.shown then over.ops.setOrigin( 0, b.headerH + layout.height ) end
		ops.setHeaders( headers )
		ops.setCount( total )
		b.lookKey = nil
	end
	local s = settings
	local c = s.colors
	local lookKey = table.concat( { tostring( s.bagsQualityColors ), tostring( s.bagsQuestColors ),
		tostring( s.bagsNewItemGlow ), tostring( s.bagsItemLevel ), tostring( s.bagsItemLevelThreshold ), colorKey( c.bagSlotBg ), colorKey( c.bagSlotBorder ),
		colorKey( c.bagQuestItem ), colorKey( c.bagNewGlow ), colorKey( c.bagFrameBg ) }, "|" )
	if lookKey ~= b.lookKey then
		b.lookKey = lookKey
		ops.setColors( c.bagFrameBg, c.bagNewGlow )
		markAllDirty( b )
	end
	return true
end

-- Show or hide the overflow strip to match its content and lay it out;
-- returns the height the bag window gives it.
overPrepare = function()
	if not over.ops then return 0 end
	if not bag.shown or (containerLib.GetSize( over.cont ) or 0) <= 0 then
		setShown( over, false )
		return 0
	end
	if over.shown then relayout( over ) else setShown( over, true ) end
	return over.shown and over.h or 0
end

local function paintMoney()
	local units = { L.BAGS_UNIT_GOLD, L.BAGS_UNIT_SILVER, L.BAGS_UNIT_COPPER }
	bag.ops.setMoney( bagFormatMoney( avatar.GetMoney(), settings.bagsMoneyFormat, units ) )
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

-- The box an event's slotType belongs to, if that box is in use.
local function boxOf( p )
	if not p then return nil end
	if p.slotType == bag.cont then return bag end
	if bank.ops and p.slotType == bank.cont then return bank end
	if over.ops and p.slotType == over.cont then return over end
	return nil
end

-- Held while the module is on: the marks follow loot and moves with the
-- window closed too. Nothing is painted from here — a visible window only
-- gets the slot marked dirty.
local function onItemAdded( p )
	local b = boxOf( p )
	if not b then return end
	if b == bag then
		bagNewOnAdded( mod.marks, b.cont, p.slot, p.itemId,
			p.isNewItem and settings.bagsNewItemGlow and true or false )
	end
	if b.shown then markDirty( b, p.slot ) end
end

local function onItemRemoved( p )
	local b = boxOf( p )
	if not b then return end
	if b == bag then bagNewOnRemoved( mod.marks, b.cont, p.slot ) end
	if b.shown then markDirty( b, p.slot ) end
end

-- Held only while a window is visible.
local function onItemChanged( p )
	local b = boxOf( p )
	if b and b.shown then markDirty( b, p.slot ) end
end

local function onContainerChanged( p )
	local b = boxOf( p )
	if not b or not b.shown then return end
	markAllDirty( b )
	scheduleFlush( b, BAG_FLUSH_MS )
end

-- An item's cooldown started, ended or was changed. The time is read from
-- the item's spell (milliseconds by its card); the event's own `remaining`
-- is the fallback for an item without one.
local function onItemEffect( p )
	local b = boxOf( p )
	if not b or not b.shown or type( p.slot ) ~= "number" or p.slot < 0 or p.slot >= b.total then return end
	if p.effect == EFFECT_TYPE_COOLDOWN_FINISHED then
		setCooldown( b, p.slot, nil )
	elseif p.effect == EFFECT_TYPE_COOLDOWN_STARTED or p.effect == EFFECT_TYPE_COOLDOWN_CHANGED then
		local left = p.itemId and bagReadCooldown( p.itemId ) or nil
		if not left and (tonumber( p.remaining ) or 0) > 0 then left = tonumber( p.remaining ) end
		setCooldown( b, p.slot, left )
	end
end

-- Something about one item changed that no container event tells of: its
-- curse, or the server finished working on it. Its cell is repainted.
local function onItemTouched( p )
	if not p or not p.itemId or not containerLib.GetItemSlot then return end
	local cont, slot = containerLib.GetItemSlot( p.itemId )
	local b = boxOf( { slotType = cont } )
	if b and b.shown then markDirty( b, slot ) end
end

local function onSizeChanged()
	if bag.shown and relayout( bag ) then scheduleFlush( bag, BAG_FLUSH_MS ) end
end

-- The overflow bag gained or lost a slot, or its content changed: the strip
-- comes, goes or grows with it (the bag window's height follows), and every
-- cell of it is repainted - a removed slot shifts the ones after it.
local function onOverflowChanged()
	if not over.ops or not bag.shown then return end
	if relayout( bag ) then scheduleFlush( bag, BAG_FLUSH_MS ) end
	if over.shown then
		markAllDirty( over )
		scheduleFlush( over, BAG_FLUSH_MS )
	end
end

-- The bank was opened, closed or resized (the event carries nothing).
local function onBankChanged()
	if not bank.shown then return end
	if not readable( bank ) then setShown( bank, false ); return end
	if relayout( bank ) then scheduleFlush( bank, BAG_FLUSH_MS ) end
end

local function onMoneyChanged()
	if bag.shown then paintMoney() end
end

local VISIBLE_EVENTS = {
	{ "EVENT_CONTAINER_ITEM_CHANGED", onItemChanged },
	{ "EVENT_CONTAINER_CHANGED",      onContainerChanged },
	{ "EVENT_CONTAINER_ITEM_EFFECT",  onItemEffect },
	{ "EVENT_GAME_ITEM_CURSED_CHANGED", onItemTouched },
	{ "EVENT_ITEM_SERVER_CMD_FINISHED", onItemTouched },
	{ "EVENT_INVENTORY_SIZE_CHANGED", onSizeChanged },
	{ "EVENT_DEPOSITE_BOX_CHANGED",   onBankChanged },
	{ "EVENT_INVENTORY_OVERFLOW_CHANGED",      onOverflowChanged },
	{ "EVENT_INVENTORY_OVERFLOW_SLOT_ADDED",   onOverflowChanged },
	{ "EVENT_INVENTORY_OVERFLOW_SLOT_REMOVED", onOverflowChanged },
	{ "EVENT_AVATAR_MONEY_CHANGED",   onMoneyChanged },
}

--------------------------------------------------------------------------------
-- Show / hide, the mirror
--------------------------------------------------------------------------------

setShown = function( b, v )
	if v == b.shown then return end
	local ops = b.ops
	if v then
		-- Everything may have changed while the window was closed: the whole
		-- grid is repainted, the first budget of it before the window shows.
		b.shown = true
		if not relayout( b ) then b.shown = false; return end
		markAllDirty( b )
		b.stat.fulls = b.stat.fulls + 1
		mod.visible = mod.visible + 1
		if mod.visible == 1 then
			for _, e in ipairs( VISIBLE_EVENTS ) do common.RegisterEventHandler( e[ 2 ], e[ 1 ] ) end
		end
		if b == bag then paintMoney() end
		flushNow( b )
		ops.show( true )
	else
		if b == bag then setShown( over, false ) end
		b.shown = false
		mod.visible = mod.visible - 1
		if mod.visible == 0 then
			for _, e in ipairs( VISIBLE_EVENTS ) do common.UnRegisterEventHandler( e[ 2 ], e[ 1 ] ) end
		end
		ops.tooltip( nil, nil )
		ops.show( false )
		clearDirty( b )
		if b == bag then
			mod.useCancel()
			mod.pointCancel()
			ops.closeCount()
		end
		if b == bag and settings.bagsClearSearchOnClose and mod.query ~= "" then
			bagSetSearch( "" )
			ops.setSearchText( "" )
		end
	end
end

-- One window's share of a poll tick. The stock window is re-parked on the
-- first tick, on every opening and once a second: the stock code may put it
-- back where it was.
local function mirror( b )
	local ops = b.ops
	local visible = ops.stockVisible() and true or false
	if mod.polls % BAG_EXILE_POLLS == 1 or (visible and not b.shown) then
		ops.stockHide()
	end
	return visible
end

local function pollTick( gen )
	if gen ~= mod.pollGen or not mod.on then return end
	mod.polls = mod.polls + 1
	bagStat.polls = bagStat.polls + 1
	local bagVisible = mirror( bag )
	local bankVisible = bank.ops and mirror( bank ) and readable( bank ) or false
	-- The next tick is booked before a window is touched: an error while
	-- painting must not stop the mirror and leave the bag key dead.
	E.Bags:Delay( BAG_POLL_MS, pollTick, gen )
	setShown( bag, bagVisible )
	if bank.ops then setShown( bank, bankVisible ) end
end

-- The bank half follows settings.bankEnabled while the module is on.
local function bankOn()
	if bank.ops then return end
	if not bankOps and bindBankView then bindBankView() end
	if not bankOps then return end
	bank.cont = ITEM_CONT_DEPOSITE
	bank.ops = bankOps
	bank.ops.setDnd( true )
end

local function bankOff()
	if not bank.ops then return end
	bank.sortGen, bank.sortQueue = bank.sortGen + 1, nil
	setShown( bank, false )
	bank.ops.setDnd( false )
	bank.ops.stockRestore()
	bank.ops = false
	bank.geomKey, bank.lookKey = nil, nil
end

local function enable()
	if not bagOps and bindBagsView then bindBagsView() end
	-- No backend (the templates are missing, or headless): stay off.
	if not bagOps then return end
	mod.on = true
	bag.cont = ITEM_CONT_INVENTORY
	bag.ops = bagOps
	mod.marks = bagNewMarks()
	common.RegisterEventHandler( onItemAdded,   "EVENT_CONTAINER_ITEM_ADDED" )
	common.RegisterEventHandler( onItemRemoved, "EVENT_CONTAINER_ITEM_REMOVED" )
	bag.ops.setDnd( true )
	if not overOps and bindOverView then bindOverView() end
	if overOps then
		over.cont = ITEM_CONT_INVENTORY_OVERFLOW
		over.ops = overOps
		over.ops.setDnd( true )
	end
	if settings.bankEnabled then bankOn() end
	mod.pollGen = mod.pollGen + 1
	mod.polls = 0
	pollTick( mod.pollGen )
end

-- The kill switch: our windows go, the stock ones return to where they stood.
local function disable()
	mod.pollGen = mod.pollGen + 1
	bag.sortGen, bag.sortQueue = bag.sortGen + 1, nil
	bankOff()
	setShown( bag, false )
	mod.on = false
	common.UnRegisterEventHandler( onItemAdded,   "EVENT_CONTAINER_ITEM_ADDED" )
	common.UnRegisterEventHandler( onItemRemoved, "EVENT_CONTAINER_ITEM_REMOVED" )
	bag.ops.setDnd( false )
	bag.ops.stockRestore()
	bag.ops = false
	bag.geomKey, bag.lookKey = nil, nil
	if over.ops then
		over.ops.setDnd( false )
		over.ops = false
		over.geomKey, over.lookKey = nil, nil
	end
end

-- Settings were loaded or edited (E:AvatarSetup, applyAllRefresh, a profile
-- switch): turn the module on or off, or re-lay an open window out.
function applyBagsSettings()
	local want = settings and settings.bagsEnabled and true or false
	-- The main mode - the stock window in our shape - only without the
	-- experimental window of our own.
	if bagsStockSkin then bagsStockSkin( not want and settings and settings.bagsStockSkin and avatar.IsExist() ) end
	if not want then
		if mod.on then disable() end
		return
	end
	if not mod.on then
		if avatar.IsExist() then enable() end
		return
	end
	if settings.bankEnabled then bankOn() else bankOff() end
	if bag.shown and relayout( bag ) then
		paintMoney()   -- the money format is a setting too
		flushNow( bag )
	end
	if bank.shown and relayout( bank ) then flushNow( bank ) end
	if over.shown then flushNow( over ) end
end

-- The addon is unloading (Init.lua's finaliser).
function bagsShutdown()
	mod.pointCancel()
	if bagsStockSkin then bagsStockSkin( false ) end
	if mod.on then disable() end
end

--------------------------------------------------------------------------------
-- What the windows' widgets ask for (BagsView.lua's reactions call these)
--------------------------------------------------------------------------------

local function slotItem( b, slot )
	if not b.shown or type( slot ) ~= "number" or slot < 0 or slot >= b.total then return nil end
	if not readable( b ) then return nil end
	-- The overflow bag may have shrunk since its strip was laid out.
	if b == over and slot >= (containerLib.GetSize( b.cont ) or 0) then return nil end
	return containerLib.GetItem( b.cont, slot )
end

-- Hover: the item tooltip, and the "new" mark has been seen.
local function hover( b, slot, active )
	if not mod.on or not b.ops then return end
	if active and b == bag then mod.hoverSlot = slot end
	local id = active and slotItem( b, slot ) or nil
	if not id then b.ops.tooltip( nil, nil ); return end
	b.ops.tooltip( slot + 1, id )
	if bagNewIs( mod.marks, b.cont, slot ) then
		bagNewClear( mod.marks, b.cont, slot )
		b.ops.setGlow( slot + 1, false )
	end
end

-- The bag slot the cursor was over last: /mui bagprobe takes it when no slot
-- is named.
function bagsHoverSlot()
	return mod.hoverSlot
end

function bagOnSlotHover( slot, active )
	hover( bag, slot, active )
end

function bankOnSlotHover( slot, active )
	hover( bank, slot, active )
end

function overOnSlotHover( slot, active )
	hover( over, slot, active )
end

-- An item that is used on another item (itemLib.IsUseOnItemAndTakeActions): the
-- stock bag keeps it "waiting" and applies it to the next slot pressed; that
-- state is the stock window's own, so ours is kept here. The functions are
-- known from their cards only - without them the item is used the plain way.

local function useCancel()
	if not mod.useSrc then return end
	mod.useSrc, mod.useActivator = nil, false
	if common.SetCursor then common.SetCursor( "default" ) end
end

local function stackOf( id )
	local stack = itemLib.GetStackInfo( id )
	return stack and stack.count or 1
end

-- Returns true when `id` is now waiting for its target.
local function useBegin( id )
	local isUseOn = itemLib.IsUseOnItemAndTakeActions
	if not isUseOn or not avatar.UseItemOnItemAndTakeActions or not isUseOn( id ) then return false end
	local canActivate = itemLib.CanActivateForUseOnItem
	if canActivate and canActivate( id ) == false then return false end
	mod.useSrc = id
	local cursor = itemLib.GetUseOnItemCursor and itemLib.GetUseOnItemCursor( id )
	if common.SetCursor and type( cursor ) == "string" and cursor ~= "" then common.SetCursor( cursor ) end
	return true
end

-- A click on a cell while an item waits: use it on what the cell holds.
-- Returns false when nothing waits (the click is then an ordinary one). An
-- empty cell or the waiting item itself calls the use off; a refused target
-- leaves the item waiting for another one.
local function useApply( b, slot )
	local src = mod.useSrc
	if not src then return false end
	local target = slotItem( b, slot )
	if not target or target == src or not itemLib.GetItemInfo( src ) then
		useCancel()
		return true
	end
	if mod.useActivator then
		-- CanActivateItem's card names no return value: only a plain false stops.
		local can = avatar.CanActivateItem
		if can and can( target, src ) == false then return true end
		useCancel()
		avatar.ActivateItem( target, src )
		return true
	end
	local canUse = itemLib.CanUseOnItem
	if canUse and canUse( src, target ) == false then return true end
	local multiple = itemLib.IsMultipleUse
	if not (multiple and multiple( src )) then useCancel() end
	-- A stack that may be spent several at a time (itemLib.GetUsageInfo:
	-- useStack, useAmount - the suggested number, -1 = all of it): the stock
	-- bag asks how many, and so does ours. The answer comes from the dialog's
	-- button, a mouse reaction again; the items are read anew by then.
	local usage = itemLib.GetUsageInfo and itemLib.GetUsageInfo( src )
	local have = stackOf( src )
	if usage and usage.useStack and have > 1 then
		local suggested = tonumber( usage.useAmount ) or -1
		bag.ops.askCount( have, suggested > 0 and math.min( suggested, have ) or have, function( n )
			if mod.on and itemLib.GetItemInfo( src ) and itemLib.GetItemInfo( target ) then
				avatar.UseItemOnItemAndTakeActions( src, target, n )
			end
		end )
		return true
	end
	avatar.UseItemOnItemAndTakeActions( src, target )
	return true
end
mod.useCancel = useCancel   -- setShown is above: a closed bag calls the use off

-- An activator (itemLib.GetActivationInfo: isItemActivator) waits for the
-- crafted item it activates, the same way. It has no cursor of its own, so
-- the chat says what the next click will do.
local function activatorBegin( id )
	local getInfo = itemLib.GetActivationInfo
	local info = getInfo and avatar.ActivateItem and getInfo( id )
	if not (info and info.isItemActivator) then return false end
	mod.useSrc, mod.useActivator = id, true
	chatSay( "notice", L.MSG_BAGS_PICK_TARGET )
	return true
end

-- A box that opens by the stack (itemLib.GetBoxInfo: canUseStack): how many?
local function boxBegin( id )
	local box = itemLib.GetBoxInfo and avatar.OpenBox and itemLib.GetBoxInfo( id )
	local have = stackOf( id )
	if not (box and box.canUseStack) or have <= 1 then return false end
	bag.ops.askCount( have, have, function( n )
		if mod.on and itemLib.GetItemInfo( id ) then avatar.OpenBox( id, n ) end
	end )
	return true
end

-- An item used on a point of the ground (itemLib.IsPointed): the client's
-- area mark picks the point. The card of avatar.UseItemOnPoint asks for a
-- mouse reaction and the mark's click is an event - whether the client takes
-- the call from there is not known. The wait ends with the click, with
-- another right click, with the bag closing, or by itself.
local BAG_POINT_WAIT_MS = 15000

local onPointClicked

local function pointCancel()
	if not mod.pointSrc then return end
	mod.pointSrc = nil
	mod.pointGen = mod.pointGen + 1
	common.UnRegisterEventHandler( onPointClicked, "EVENT_AEMARK_POINT_CLICKED" )
	mission.ShowAEMark( false )
end
mod.pointCancel = pointCancel

onPointClicked = function( pos )
	local id = mod.pointSrc
	pointCancel()
	if not id or type( pos ) ~= "table" or not itemLib.GetItemInfo( id ) then return end
	local check = avatar.CheckCanUseItemOnPoint
	if check and not check( id, pos, true ) then return end
	avatar.UseItemOnPoint( id, pos )
end

local function pointBegin( id )
	if not (mission.ShowAEMark and avatar.UseItemOnPoint) then return false end
	if avatar.CheckCanUseItem and not avatar.CheckCanUseItem( id, true ) then return true end
	pointCancel()
	mod.pointSrc = id
	common.RegisterEventHandler( onPointClicked, "EVENT_AEMARK_POINT_CLICKED" )
	mission.ShowAEMark( true )
	local gen = mod.pointGen
	E.Bags:Delay( BAG_POINT_WAIT_MS, function() if gen == mod.pointGen then pointCancel() end end )
	return true
end

-- An item with usages of its own (itemLib.IsUseItemAndTakeActions,
-- IsUserChoice): which usage, how many of the stack, and the item's warning -
-- each asked only when the item calls for it - then
-- avatar.UseItemAndTakeActions from the last button's reaction.
local function actionsBegin( id )
	if not avatar.UseItemAndTakeActions then return false end
	local usage = itemLib.GetUsageInfo and itemLib.GetUsageInfo( id ) or {}
	local list = {}
	for _, u in pairs( itemLib.GetUsagesItemInfo and itemLib.GetUsagesItemInfo( id ) or {} ) do
		if type( u ) == "table" then list[ #list + 1 ] = u end
	end
	table.sort( list, function( a, b ) return (a.sysIndex or 0) < (b.sysIndex or 0) end )

	local function run( picked, n )
		if mod.on and itemLib.GetItemInfo( id ) then
			avatar.UseItemAndTakeActions( id, n, picked and picked.sysIndex or -1 )
		end
	end
	local function confirm( picked, n )
		if not usage.warningUseText then run( picked, n ); return end
		bag.ops.askConfirm( userMods.FromWString( usage.warningUseText ) or "", function() run( picked, n ) end )
	end
	local function count( picked )
		local have = stackOf( id )
		local cap = picked and tonumber( picked.maxStack ) or 0
		if cap > 0 and cap < have then have = cap end
		if not usage.useStack or have <= 1 then confirm( picked, 1 ); return end
		local suggested = tonumber( usage.useAmount ) or -1
		bag.ops.askCount( have, suggested > 0 and math.min( suggested, have ) or have,
			function( n ) confirm( picked, n ) end )
	end

	local isChoice = itemLib.IsUserChoice and itemLib.IsUserChoice( id )
	if isChoice and #list > 1 then
		-- What a usage gives says more than its text: a box of three potions
		-- calls all three "exchange". The text stays when it tells them apart.
		local descs, same = {}, true
		for k, u in ipairs( list ) do
			descs[ k ] = u.usageDesc and userMods.FromWString( u.usageDesc ) or ""
			if descs[ k ] ~= descs[ 1 ] then same = false end
		end
		local labels, gifts = {}, {}
		for k, u in ipairs( list ) do
			local given = u.givenItem and itemLib.GetItemInfo( u.givenItem )
			if given then gifts[ k ] = { id = u.givenItem, icon = given.icon } end
			local name = given and given.name and userMods.FromWString( given.name ) or ""
			if name ~= "" and (tonumber( u.givenCount ) or 1) > 1 then name = name .. " x" .. u.givenCount end
			local text = descs[ k ]
			if name ~= "" then text = (same or text == "") and name or (text .. ": " .. name) end
			labels[ k ] = text ~= "" and text or (L.BAGS_CHOICE_N .. " " .. k)
		end
		bag.ops.askChoice( labels, function( k ) count( list[ k ] ) end, gifts )
	else
		count( list[ 1 ] )
	end
	return true
end

-- Right click: wear what is worn, use the rest - by what the item says of
-- itself, in the order the stock code asks (ScriptContextBuyPlusAdv). Must
-- run inside the mouse reaction: avatar.UseItem works nowhere else for an
-- addon. Every call is known from its card only; a missing one makes the
-- click fall through to the next way instead of throwing.
function bagOnSlotRmb( slot )
	if not mod.on or useApply( bag, slot ) then return end
	if mod.pointSrc then pointCancel(); return end
	local id = slotItem( bag, slot )
	if not id then return end
	local info = itemLib.GetItemInfo( id )
	if info and info.isDressable and avatar.EquipItemById then
		avatar.EquipItemById( id )
		return
	end
	if useBegin( id ) or activatorBegin( id ) or boxBegin( id ) then return end
	local usable = info and info.isUsable
	if itemLib.IsUsable then usable = itemLib.IsUsable( id ) end
	local pointed = itemLib.IsPointed and itemLib.IsPointed( id ) or false
	local actions = (itemLib.IsUseItemAndTakeActions and itemLib.IsUseItemAndTakeActions( id ))
		or (itemLib.IsUserChoice and itemLib.IsUserChoice( id )) or false
	if usable and pointed and pointBegin( id ) then return end
	if actions and not usable and not pointed and actionsBegin( id ) then return end
	if avatar.UseItem and (not avatar.CheckCanUseItem or avatar.CheckCanUseItem( id, true )) then
		avatar.UseItem( id )
	end
end

-- Shift + right click on a stack: part of it goes to an empty slot, the
-- nearest in the same section. How many is asked first; by the answer the
-- stack is looked at again - it may have moved or gone.
local function split( b, slot )
	if not mod.on or not b.ops or mod.useSrc or not containerLib.MoveSlotItem then return end
	local id = slotItem( b, slot )
	local have = id and stackOf( id ) or 0
	if have <= 1 then return end
	bag.ops.askCount( have - 1, math.floor( have / 2 ), function( n )
		if not mod.on or slotItem( b, slot ) ~= id or n >= stackOf( id ) then return end
		local to = bagFirstFree( containerLib.GetItems( b.cont ) or {}, bagReadSections( b.cont ), slot )
		if not to then chatSay( "notice", L.MSG_BAGS_NO_ROOM ); return end
		local check = containerLib.CheckMoveSlotItem
		if check and not check( b.cont, slot, b.cont, to, n ) then return end
		containerLib.MoveSlotItem( b.cont, slot, b.cont, to, n )
	end )
end

function bagOnSlotSplit( slot )
	split( bag, slot )
end

function bankOnSlotSplit( slot )
	split( bank, slot )
end

-- Left click on a bag cell, either click on a bank cell: only the target of a
-- waiting item (the left button is drag and drop's otherwise, and the bank
-- has no quick click).
function bagOnSlotLmb( slot )
	if mod.on then useApply( bag, slot ) end
end

function bankOnSlotClick( slot )
	if mod.on and bank.ops then useApply( bank, slot ) end
end

-- A click on a cell of the overflow strip: the target of a waiting item, or
-- (right button) the item goes to the bag - the first slot the client finds.
function overOnSlotClick( slot, right )
	if not mod.on or not over.ops or useApply( over, slot ) or not right then return end
	if not slotItem( over, slot ) or not containerLib.MoveSlotItem then return end
	local check = containerLib.CheckMoveSlotItem
	if check and not check( over.cont, slot, bag.cont, nil ) then return end
	containerLib.MoveSlotItem( over.cont, slot, bag.cont, nil )
end

-- Search box (the bag window has it, both windows obey): cells that do not
-- match dim. The names are read once per item and kept with the slot until it
-- is repainted.
local function dimBox( b, text )
	if not b.shown then return end
	for slot = 0, b.total - 1 do
		local look = b.slots[ slot ]
		-- A dirty slot is about to be repainted with the new query anyway.
		if look and not b.dirty[ slot ] then
			if text ~= "" and look.name == nil then
				local info = itemLib.GetItemInfo( look.id )
				look.name = info and info.name
					and lowerCp1251( userMods.FromWString( info.name ) or "" ) or ""
			end
			b.ops.setDim( slot + 1, text ~= "" and not bagMatch( text, look.name ) )
		end
	end
end

function bagSetSearch( text )
	text = text or ""
	if text == mod.query then return end
	mod.query = text
	if bagsStockQuery then bagsStockQuery( text ) end
	dimBox( bag, text )
	dimBox( bank, text )
	dimBox( over, text )
end

-- Sort buttons. The client drops an avatar.ArrangeContainerItems that comes
-- too soon after the one before it, silently: sent 0.1-0.4 s apart every second
-- one was lost, 2.4 s apart all went through (in game, 2026-10-08). So the
-- sections go one by one, BAG_SORT_GAP_MS apart, on a timer - the answer to an
-- arrange (EVENT_CONTAINER_CHANGED) comes sooner than the next may be sent, and
-- a refused list brings no answer at all. A whole bag takes a few seconds. The
-- gap is kept between the two windows as well: an arrange of one waits out the
-- other's.

-- Send the arrange of the first queued section that is out of order. Returns
-- true when one was sent; ends the run otherwise.
local function sortSendNext( b )
	local items = containerLib.GetItems( b.cont ) or {}
	local sections = bagReadSections( b.cont )
	local queue = b.sortQueue or {}
	while queue[ 1 ] do
		local k = queue[ 1 ]
		local sec = sections[ k ]
		local entries = {}
		for j = 0, (sec and sec.size or 0) - 1 do
			local id = items[ sec.first + j ]
			if id then entries[ j ] = bagReadFacts( id, true ) end
		end
		-- A list as long as the section is refused ("Invalid Moves size"), so
		-- the last slot is left out. When it holds an item, compacting pulls
		-- that item forward and a second pass over the same section puts it
		-- in its place; a section is never tried more than twice a click.
		local again = b.sortAgain
		local moves = sec and bagBuildMoves( entries, sec.size, settings.bagsSortInverted, sec.size - 1,
			settings.bagsSortAscending )
		if moves and not again and entries[ sec.size - 1 ] then
			b.sortAgain = true
		else
			table.remove( queue, 1 )
			b.sortAgain = false
		end
		if moves then
			b.stat.arranges = b.stat.arranges + 1
			avatar.ArrangeContainerItems( moves, settings.bagsSortCompact and true or false,
				b.cont, sec.pocket )
			return true
		end
	end
	b.sortQueue, b.sortAgain = nil, false
	return false
end

local function sortStep( b, gen )
	if gen ~= b.sortGen or not (mod.on or b.sortLoose) or not b.sortQueue then return end
	local now = common.GetAbsTimeMs() or 0
	local wait = BAG_SORT_GAP_MS - (now - (mod.sortSentAt or -BAG_SORT_GAP_MS))
	if wait > 0 then
		E.Bags:Delay( wait, b.sortFn, gen )
		return
	end
	if not avatar.IsExist() or not readable( b ) or not sortSendNext( b ) then b.sortQueue = nil; return end
	mod.sortSentAt = now
	b.sortGen = b.sortGen + 1
	E.Bags:Delay( BAG_SORT_GAP_MS, b.sortFn, b.sortGen )
end

-- Start a sort. `only` = the index of one section (its own button), nil = all
-- of them. A click for everything while a sort runs starts over; a click for
-- one section joins the running sort's queue. The first arrange goes at once
-- unless the previous one is too fresh. Returns 1 when there is something to
-- sort, 0 when everything is in order already.
-- `loose` = asked by the stock-shape mode (BagsStock.lua): the sort runs
-- without our window.
local function sortStart( b, only, loose )
	-- A box learns its container when our window is switched on; a sort asked
	-- without the window (in game, 2026-10-11: both sort buttons of the
	-- stock-shape mode did nothing, the client refused a nil container) must
	-- name it itself.
	if loose and not b.cont then b.cont = b == bank and ITEM_CONT_DEPOSITE or ITEM_CONT_INVENTORY end
	if not (loose or (mod.on and b.ops)) or not avatar.IsExist() or not readable( b ) then return 0 end
	b.sortLoose = loose and true or false
	if only and b.sortQueue then
		for _, k in ipairs( b.sortQueue ) do if k == only then return 1 end end
		b.sortQueue[ #b.sortQueue + 1 ] = only
		return 1
	end
	local queue = {}
	if only then
		queue[ 1 ] = only
	else
		for k = 1, #bagReadSections( b.cont ) do queue[ k ] = k end
	end
	b.sortQueue, b.sortAgain = queue, false
	b.sortGen = b.sortGen + 1
	sortStep( b, b.sortGen )
	return b.sortQueue and 1 or 0
end

-- The button of one section (pocket headers carry it): its index in
-- bagReadSections order.
function bagSortSection( k, loose )
	return sortStart( bag, k, loose )
end

-- The button at the top of the bag window. With the pockets apart each has a
-- button of its own, so this one is the base bag's; otherwise it sorts all.
function bagSortTop()
	if settings.bagsSplit and #bagReadSections( bag.cont ) > 1 then return sortStart( bag, 1 ) end
	return sortStart( bag )
end

function bagSort()
	return sortStart( bag )
end

function bankSort( loose )
	return sortStart( bank, nil, loose )
end

cdTick = function( gen )
	if gen ~= mod.cdGen then return end
	bagStat.cdTicks = bagStat.cdTicks + 1
	local now = common.GetAbsTimeMs() or 0
	local bagAny = cdTickBox( bag, now )
	local bankAny = cdTickBox( bank, now )
	local overAny = cdTickBox( over, now )
	if mod.on and (bagAny or bankAny or overAny) then
		E.Bags:Delay( BAG_CD_TICK_MS, cdTick, gen )
	else
		mod.cdTicking = false
	end
end

-- The delayed halves of a box: its flush and its sort step.
local function wire( b )
	b.flushFn = function()
		b.flushPending = false
		flushNow( b )
	end
	b.sortFn = function( gen ) sortStep( b, gen ) end
end
wire( bag )
wire( bank )
wire( over )

--------------------------------------------------------------------------------
-- /mui bags [status]
--------------------------------------------------------------------------------

function muiBagsCommand( sub )
	if sub == "status" then
		chatSay( "notice", string.format(
			"[bags] on=%s shown=%s slots=%d dirty=%d polls=%d fulls=%d flushes=%d paints=%d arranges=%d",
			tostring( mod.on ), tostring( bag.shown ), bag.total, bag.dirtyN, bagStat.polls,
			bagStat.fulls, bagStat.flushes, bagStat.paints, bagStat.arranges ) )
		local st = bagsStockStat and bagsStockStat()
		if st and st.on then
			chatSay( "notice", string.format( "[bagskin] applies=%d resets=%d changed=%d",
				st.applies, st.resets, st.changed ) )
		end
		if bank.ops then
			chatSay( "notice", string.format(
				"[bank] shown=%s slots=%d dirty=%d fulls=%d flushes=%d paints=%d arranges=%d",
				tostring( bank.shown ), bank.total, bank.dirtyN,
				bank.stat.fulls, bank.stat.flushes, bank.stat.paints, bank.stat.arranges ) )
		end
		return
	end
	settings.bagsEnabled = not settings.bagsEnabled
	saveSettings()
	applyBagsSettings()
	chatSay( "notice", settings.bagsEnabled and L.MSG_BAGS_ON or L.MSG_BAGS_OFF )
end
