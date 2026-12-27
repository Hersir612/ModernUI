-- SPDX-License-Identifier: GPL-3.0-or-later

local Bags = E.Bags
local Formatting = E.Formatting

--------------------------------------------------------------------------------
-- ModernUI :: BagsProbe — /mui bagprobe, phase 0 of the bags-and-bank module
--
-- The module (Bags.lua) stands in for the stock bag (ContextBag) and, later,
-- the bank (ContextDepositeBox). The probe settles what the stock code does,
-- read off the strings of its bytecode (LuaCompiledIngame_x64.pak):
--   * the bag key is the binding `toggle_bags`, whose ACTION_EVENT is
--     SCRIPT_TOGGLE_BAGS (Main/ScriptInput, ContextPinMenu3); vendor, mail,
--     trade, auction, craft and the bank ask ContextBag for a mode with
--     SCRIPT_REQUEST_BAG { mode = BAG_MODE_* };
--   * ContextBag reports its own state with SCRIPT_BAG_ACTIVE_STATE_CHANGED;
--   * a right click on a stock slot sends SCRIPT_ITEM_SLOT_PRESSED
--     { itemId, mode } and ContextItemUsage (ScriptBagModes) does the work:
--     sells to the vendor (protectedActions), attaches to mail, places in trade,
--     moves to the bank;
--   * common.SendEvent from a stock addon reaches stock addons only, and from a
--     user addon user addons only (CommonSendEvent.md) — so both directions
--     are open questions: `listen` and `send`/`press` answer them.
-- The results go to Allods Lua API errata and decide how the module takes over
-- (the plan's D1..D6). Sub-probes that have served their purpose are removed.
--
-- Chat and mods.txt text here stays ASCII (CI re-encodes only Locales/rus.lua;
-- mods.txt writes Cyrillic as '?').
--------------------------------------------------------------------------------

-- Client/GlobalScript.lua (lua-decompiled): stock constants, not part of the
-- addon API, so they are local copies.
local BAG_MODES = {
	default = 0, vendor = 1, trade = 2, alchemy = 3, craft = 4, mail = 5,
	auction = 6, deposite = 7, fromdeposite = 8,
}
local DND_CONTAINER_STEP = 1000
local DND_INVENTORY      = 1
local DND_DEPOSITE       = 5

local STOCK_BAG  = "ContextBag"
local STOCK_BANK = "ContextDepositeBox"
-- Stock addons around the bag the status line reports on.
local STOCK_AROUND = { STOCK_BAG, STOCK_BANK, "ContextItemUsage", "ContextDragNDrop" }

local function say( msg )
	Formatting.ChatSay( "notice", "[bag] " .. msg )
	common.LogInfo( "ModernUI", "[bag] " .. msg )
end

local function log( msg )
	common.LogInfo( "ModernUI", "[bag] " .. msg )
end

-- One-level dump of an event payload: `k=v` pairs, tables as their size.
local function fmtParams( p )
	if type( p ) ~= "table" then return tostring( p ) end
	local parts = {}
	for k, v in pairs( p ) do
		local s
		if type( v ) == "table" then
			local n = 0
			for _ in pairs( v ) do n = n + 1 end
			s = "{" .. n .. "}"
		else
			s = Formatting.Advtostring( v )
		end
		parts[ #parts + 1 ] = tostring( k ) .. "=" .. s
	end
	table.sort( parts )
	return table.concat( parts, " " )
end

local function managedState( name )
	local addons = common.GetStateManagedAddons()
	if type( addons ) ~= "table" then return "?" end
	for _, a in ipairs( addons ) do
		if a and a.name == name then return tostring( a.state ) end
	end
	return "absent"
end

-- The stock bag window: ContextBag's form holds it as "Bag" (xdb tree
-- /stockaddons/xdb/ContextBag/Bag). nil while the addon is unloaded.
local function stockBagWindow()
	local form = common.GetAddonMainForm( STOCK_BAG )
	return form and form:GetChildUnchecked( "Bag", false ), form
end

local function visTag( w )
	if not w then return "nil" end
	return tostring( w:IsVisible() ) .. "/" .. tostring( w:IsVisibleEx() )
end

local function now()
	return common.GetAbsTimeMs() or 0
end

--------------------------------------------------------------------------------
-- listen: passive handlers on the stock script events and the engine events
-- the module would use; per-event counts for the status line.
--------------------------------------------------------------------------------

local LISTEN_EVENTS = {
	"EVENT_DEPOSITE_BOX_CHANGED",
	"EVENT_CONTAINER_ITEM_ADDED", "EVENT_CONTAINER_ITEM_REMOVED",
	"EVENT_CONTAINER_ITEM_CHANGED", "EVENT_CONTAINER_CHANGED",
	"EVENT_INVENTORY_SLOT_CHANGED", "EVENT_INVENTORY_SIZE_CHANGED",
	"EVENT_ITEM_MOVED", "EVENT_ITEM_SERVER_CMD_FINISHED", "EVENT_GAME_ITEM_CHANGED",
	"EVENT_CONTAINER_ITEM_EFFECT", "EVENT_AVATAR_MONEY_CHANGED",
	"EVENT_TALK_STARTED", "EVENT_TALK_STOPPED", "EVENT_INTERACTION_STARTED",
	"EVENT_MAILBOX_ACTIVATED", "EVENT_MAILBOX_CLOSED",
	"EVENT_ITEMS_EXCHANGE_STARTED", "EVENT_ITEMS_EXCHANGE_FINISHED",
	"EVENT_INVENTORY_OVERFLOW_CHANGED", "EVENT_INVENTORY_OVERFLOW_SLOT_ADDED",
	"EVENT_INVENTORY_OVERFLOW_SLOT_REMOVED", "EVENT_GAME_ITEM_CURSED_CHANGED",
	"EVENT_ITEM_DISABLED", "EVENT_BOX_OPERATION_RESULT", "EVENT_AEMARK_POINT_CLICKED",
}
-- Stock-addon events: outside the engine's event list by nature.
local LISTEN_SCRIPT = {
	"SCRIPT_TOGGLE_BAGS", "SCRIPT_REQUEST_BAG",
	"SCRIPT_BAG_ACTIVE_STATE_CHANGED", "SCRIPT_ITEM_SLOT_PRESSED",
}

local listenOn = false
local listenCount = {}
local listenFn = {}

local function makeListener( name )
	return function( params )
		listenCount[ name ] = (listenCount[ name ] or 0) + 1
		local bag = stockBagWindow()
		local line = string.format( "ev %d %s bag=%s %s", now(), name, visTag( bag ),
			fmtParams( params ) )
		-- Slot-level storms would flood the chat; the log gets every one.
		if string.find( name, "^SCRIPT_" ) or name == "EVENT_DEPOSITE_BOX_CHANGED"
				or string.find( name, "TALK" ) or string.find( name, "MAILBOX" )
				or string.find( name, "EXCHANGE" ) then
			say( line )
		else
			log( line )
		end
	end
end

local function setListen( on )
	if on == listenOn then return end
	listenOn = on
	for _, name in ipairs( LISTEN_EVENTS ) do
		listenFn[ name ] = listenFn[ name ] or makeListener( name )
		if on then
			common.RegisterEventHandler( listenFn[ name ], name )
		else
			common.UnRegisterEventHandler( listenFn[ name ], name )
		end
	end
	for _, name in ipairs( LISTEN_SCRIPT ) do
		listenFn[ name ] = listenFn[ name ] or makeListener( name )
		if on then
			-- см. docs/lua-exceptions.md#7
			---@diagnostic disable-next-line: param-type-mismatch
			common.RegisterEventHandler( listenFn[ name ], name )
		else
			-- см. docs/lua-exceptions.md#7
			---@diagnostic disable-next-line: param-type-mismatch
			common.UnRegisterEventHandler( listenFn[ name ], name )
		end
	end
end

--------------------------------------------------------------------------------
-- watch: poll the stock bag window's visibility every WATCH_MS and log every
-- flip — how fast a mirror would follow the B key.
--------------------------------------------------------------------------------

local WATCH_MS = 100
local watchOn = false
local watchLast = nil
local watchPolls = 0

local function watchTick()
	if not watchOn then return end
	watchPolls = watchPolls + 1
	local bag = stockBagWindow()
	local v = bag and bag:IsVisible() or false
	if v ~= watchLast then
		say( string.format( "watch %d bag visible %s -> %s (poll %d)", now(),
			tostring( watchLast ), tostring( v ), watchPolls ) )
		watchLast = v
	end
	Bags:Delay( WATCH_MS, watchTick )
end

--------------------------------------------------------------------------------
-- hide: three ways to keep the stock bag window out of sight.
--------------------------------------------------------------------------------

local hiddenPlacement = nil

local function probeHide( how )
	local bag, form = stockBagWindow()
	if not bag then
		say( "hide: no Bag window (form=" .. tostring( form ~= nil ) .. ")" )
		if form then
			local kids = form:GetNamedChildren()
			if type( kids ) == "table" then
				local names = {}
				for _, c in ipairs( kids ) do names[ #names + 1 ] = tostring( c:GetName() ) end
				say( "hide: form children: " .. table.concat( names, "," ) )
			end
		end
		return
	end
	if how == "a" then
		bag:Show( false )
	elseif how == "b" then
		local p = bag:GetPlacementPlain()
		if type( p ) == "table" then
			if not hiddenPlacement then
				hiddenPlacement = { posX = p.posX, posY = p.posY,
					highPosX = p.highPosX, highPosY = p.highPosY }
			end
			p.posX, p.highPosX = -5000, -5000
			bag:SetPlacementPlain( p )
		end
	elseif how == "c" then
		bag:SetFade( 0 )
	elseif how == "off" then
		bag:SetFade( 1 )
		if hiddenPlacement then
			local p = bag:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.posY = hiddenPlacement.posX, hiddenPlacement.posY
				p.highPosX, p.highPosY = hiddenPlacement.highPosX, hiddenPlacement.highPosY
				bag:SetPlacementPlain( p )
			end
			hiddenPlacement = nil
		end
	else
		say( "hide: usage /mui bagprobe hide a|b|c|off" )
		return
	end
	say( "hide " .. how .. ": bag=" .. visTag( bag )
		.. " - now press B twice, open a vendor, press Esc; is the stock bag seen?" )
end

--------------------------------------------------------------------------------
-- tree: named-widget trees of both stock forms, visibility per node.
--------------------------------------------------------------------------------

local function dumpTree( addonName )
	local form = common.GetAddonMainForm( addonName )
	if not form then log( "tree " .. addonName .. ": form nil" ); return end
	log( "tree " .. addonName .. " vis=" .. visTag( form ) )
	local budget = 150
	local function walk( w, prefix, depth )
		if depth > 3 then return end
		local kids = w:GetNamedChildren()
		if type( kids ) ~= "table" then return end
		for _, c in ipairs( kids ) do
			if budget <= 0 then return end
			budget = budget - 1
			log( "tree " .. prefix .. tostring( c:GetName() ) .. " vis=" .. visTag( c ) )
			walk( c, prefix .. "  ", depth + 1 )
		end
	end
	walk( form, "  ", 0 )
	if budget <= 0 then log( "tree " .. addonName .. " TRUNCATED at 150" ) end
end

--------------------------------------------------------------------------------
-- Container facts.
--------------------------------------------------------------------------------

local function countItems( cont )
	local items = containerLib.GetItems( cont )
	local n = 0
	if type( items ) == "table" then
		for _ in pairs( items ) do n = n + 1 end
	end
	return n
end

-- A closed bank has no size and no items to ask for: GetSize and GetItems
-- then log "Container [Deposit] not opened" and bump the addon's error counter
-- (/mui bagprobe status, 2026-10-08).
local function bankFacts()
	if not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then return "closed", 0 end
	return tostring( containerLib.GetSize( ITEM_CONT_DEPOSITE ) ), countItems( ITEM_CONT_DEPOSITE )
end

local function itemAt( cont, slot )
	local size = containerLib.GetSize( cont ) or 0
	if not slot or slot < 0 or slot >= size then return nil end
	return containerLib.GetItem( cont, slot )
end

local function status()
	local stock = {}
	for _, name in ipairs( STOCK_AROUND ) do
		local form = common.GetAddonMainForm( name )
		stock[ #stock + 1 ] = name .. "=" .. managedState( name )
			.. (form and ("/form " .. visTag( form )) or "/noform")
	end
	say( "stock: " .. table.concat( stock, " " ) )
	say( "stock Bag window=" .. visTag( ( stockBagWindow() ) )
		.. " listen=" .. tostring( listenOn ) .. " watch=" .. tostring( watchOn ) )
	if not avatar.IsExist() then say( "no avatar" ); return end
	local inv = containerLib.GetSize( ITEM_CONT_INVENTORY ) or 0
	local base = avatar.InventoryGetBaseBagSlotCount()
	local pockets = avatar.InventoryGetPocketsCount() or 0
	say( string.format( "inventory size=%d items=%d base=%s pockets=%d overflow=%s/%d",
		inv, countItems( ITEM_CONT_INVENTORY ), tostring( base ), pockets,
		tostring( containerLib.GetSize( ITEM_CONT_INVENTORY_OVERFLOW ) ),
		countItems( ITEM_CONT_INVENTORY_OVERFLOW ) ) )
	for i = 0, pockets - 1 do
		local info = avatar.InventoryGetPocketInfo( i )
		-- fmtParams, not field reads: `image` exists only in the UI state
		-- (the card says so), the gate stubs do not know it.
		say( "pocket " .. i .. ": " .. fmtParams( info ) )
	end
	say( string.format( "bank open=%s interacting=%s size=%s items=%d",
		tostring( containerLib.IsOpen( ITEM_CONT_DEPOSITE ) ),
		tostring( containerLib.IsInteracting( ITEM_CONT_DEPOSITE ) ),
		bankFacts() ) )
	local talking = avatar.IsTalking()
	say( string.format( "money=%s talking=%s vendor=%s mail=%s exchange=%s",
		tostring( avatar.GetMoney() ), tostring( talking ),
		-- Without an interactor IsInteractorVendor logs "cannot get interactor
		-- info" (same status run), so it is asked only while talking.
		tostring( talking and avatar.IsInteractorVendor() ), tostring( mailBox.IsActive() ),
		tostring( interaction.IsExchangeInProgress() ) ) )
	local counts = {}
	for name, n in pairs( listenCount ) do counts[ #counts + 1 ] = name .. "=" .. n end
	table.sort( counts )
	if #counts > 0 then say( "counts: " .. table.concat( counts, " " ) ) end
end

-- item <slot>: every field the slot painter and the sort comparator would read.
local function probeItem( slot )
	if not avatar.IsExist() then say( "no avatar" ); return end
	local id = itemAt( ITEM_CONT_INVENTORY, slot )
	if not id then say( "item: slot " .. tostring( slot ) .. " empty or out of range" ); return end
	local info = itemLib.GetItemInfo( id )
	local q = itemLib.GetQuality( id )
	local st = itemLib.GetStackInfo( id )
	local cat = itemLib.GetCategory( id )
	local catInfo = cat and itemLib.GetCategoryInfo( cat )
	local price = itemLib.GetPriceInfo( id )
	say( string.format( "item %d id=%s res=%s pocket=%s enabled=%s", slot, tostring( id ),
		tostring( itemLib.GetResourceId( id ) ), tostring( avatar.InventoryGetItemPocket( id ) ),
		tostring( containerLib.IsItemSlotEnabled( ITEM_CONT_INVENTORY, slot ) ) ) )
	if type( info ) == "table" then
		say( string.format( "  name='%s' level=%s forceShowLevel=%s dressSlot=%s usable=%s dressable=%s icon=%s sysName=%s",
			tostring( info.name and userMods.FromWString( info.name ) ), tostring( info.level ),
			tostring( info.forceShowLevel ), tostring( info.dressSlot ), tostring( info.isUsable ),
			tostring( info.isDressable ), tostring( info.icon ~= nil ), tostring( info.sysName ) ) )
	end
	say( "  quality: " .. fmtParams( q ) )
	say( "  stack: " .. fmtParams( st ) )
	say( "  category: " .. fmtParams( catInfo ) )
	say( "  price: " .. fmtParams( price ) )
	say( "  stateCooldownMs=" .. -- No value at all for an item without a cooldown (in game, 2026-10-08): the
		-- parentheses turn "nothing" into nil for tostring.
		tostring( (itemLib.GetStateCooldownMs( id )) ) )
end

-- use <slot>: everything the right click and the cell marks would decide on.
-- A function the client does not have prints as "absent" instead of throwing
-- (itemLib.IsQuestRelated has a card and no function - Allods Lua API errata).
local function ask( lib, name, ... )
	local f = lib and lib[ name ]
	if not f then return "absent" end
	local a, b = f( ... )
	if b ~= nil then return fmtParams( a ) .. " , " .. fmtParams( b ) end
	return fmtParams( a )
end

local function probeUse( slot )
	if not avatar.IsExist() then say( "no avatar" ); return end
	local id = itemAt( ITEM_CONT_INVENTORY, slot )
	if not id then say( "use: slot " .. tostring( slot ) .. " empty or out of range" ); return end
	local info = itemLib.GetItemInfo( id )
	say( string.format( "use %d '%s' usable=%s dressable=%s", slot,
		tostring( info and info.name and userMods.FromWString( info.name ) ),
		tostring( info and info.isUsable ), tostring( info and info.isDressable ) ) )
	for _, name in ipairs( { "IsUsable", "IsPointed", "IsUseItemAndTakeActions", "IsUseOnItemAndTakeActions",
			"IsUseOnMountAndTakeActions", "IsUserChoice", "IsMultipleUse", "CanActivateForUseItem",
			"CanActivateForUseOnItem", "GetUsageInfo", "GetUsageItemInfo", "GetBoxInfo", "GetActivationInfo",
			"GetTemporaryInfo", "GetCountInfo", "GetStackInfo", "IsCursed", "GetLevel", "GetGearScore",
			"GetBindingInfo", "GetStateCooldownMs" } ) do
		say( "  " .. name .. ": " .. ask( itemLib, name, id ) )
	end
	-- Lists come back as tables of tables: one line per element.
	for _, name in ipairs( { "GetUsagesItemInfo", "GetActivators", "GetActivatorsAlternative" } ) do
		local f = itemLib[ name ]
		local list = f and f( id )
		if type( list ) ~= "table" then
			say( "  " .. name .. ": " .. (f and tostring( list ) or "absent") )
		else
			for k, v in pairs( list ) do say( "  " .. name .. "[" .. tostring( k ) .. "]: " .. fmtParams( v ) ) end
		end
	end
	local spell = itemLib.GetSpell and itemLib.GetSpell( id )
	say( "  spell: " .. tostring( spell ) .. " cooldown: " .. (spell and fmtParams( spellLib.GetCooldown( spell ) ) or "-") )
	say( "  canUse: " .. ask( avatar, "CheckCanUseItem", id, false )
		.. " slotEnabled: " .. ask( containerLib, "IsItemSlotEnabled", ITEM_CONT_INVENTORY, slot ) )
end

-- over: the overflow bag. Its size floats with its content (the GetSize card).
local function probeOverflow()
	if not avatar.IsExist() then say( "no avatar" ); return end
	local cont = ITEM_CONT_INVENTORY_OVERFLOW
	local size = containerLib.GetSize( cont ) or 0
	say( "over: cont=" .. tostring( cont ) .. " open=" .. tostring( containerLib.IsOpen( cont ) ) .. " size=" .. size )
	local items = containerLib.GetItems( cont )
	if type( items ) ~= "table" then say( "over: GetItems " .. tostring( items ) ); return end
	for slot, id in pairs( items ) do
		local info = itemLib.GetItemInfo( id )
		say( string.format( "  over[%s] '%s' canMove=%s", tostring( slot ),
			tostring( info and info.name and userMods.FromWString( info.name ) ),
			ask( containerLib, "CheckMoveSlotItem", cont, slot, ITEM_CONT_INVENTORY, nil ) ) )
	end
end

-- attach btn|cell|status|off: can our widgets live inside the stock bag window?
-- Another addon does it to the talents window (stock:AddChild of its own form).
-- `btn` puts a button into the window, `cell` a small one into the first slot
-- (the stand-in of an item level mark); `status` says whether they are still
-- there - run it after switching tabs, sorting, closing and reopening the bag.
-- One step per call: a step that throws must not hide the others.
local attached = {}   -- btn / cell = uiButton state

local function attachDrop( key )
	local st = attached[ key ]
	if not st then return end
	attached[ key ] = nil
	E.Widgets.UiClearByWidget( st.widget )
	if st.widget:IsValid() then st.widget:DestroyWidget() end
end

local function rectTag( w )
	local r = w:GetRealRect()
	if type( r ) ~= "table" then return "rect=?" end
	return string.format( "rect=%s,%s-%s,%s", tostring( r.x1 ), tostring( r.y1 ), tostring( r.x2 ), tostring( r.y2 ) )
end

local function attachTo( key, parent, opts )
	attachDrop( key )
	local clicks = 0
	opts.onClick = function()
		clicks = clicks + 1
		say( "attach " .. key .. ": click " .. clicks .. " reached the addon" )
	end
	local st = E.Widgets.UiButton( mainForm, opts )
	if not st then say( "attach " .. key .. ": no button template" ); return end
	attached[ key ] = st
	log( "attach " .. key .. ": made, AddChild next" )
	parent:AddChild( st.widget )
	st.widget:Show( true )
	say( "attach " .. key .. ": AddChild done vis=" .. visTag( st.widget ) .. " " .. rectTag( st.widget )
		.. " parent " .. rectTag( parent ) )
end

local function probeAttach( step )
	local bagWin = stockBagWindow()
	if step == "off" then
		attachDrop( "btn" ); attachDrop( "cell" )
		say( "attach: removed" )
		return
	end
	if not bagWin then say( "attach: no stock bag window" ); return end
	if E.Config.profile.bagsEnabled then
		say( "attach: the ModernUI bag is on and hides the stock window - turn it off to see the result" )
	end
	if step == "btn" then
		attachTo( "btn", bagWin, { x = 20, y = 40, w = 110, h = 22, label = "MUI" } )
	elseif step == "cell" then
		local cell = bagWin:GetChildUnchecked( "Item01", true )
		if not cell then say( "attach cell: Item01 not found" ); return end
		local kids = {}
		for _, c in ipairs( cell:GetNamedChildren() or {} ) do kids[ #kids + 1 ] = tostring( c:GetName() ) end
		say( "attach cell: Item01 " .. rectTag( cell ) .. " children: " .. table.concat( kids, " " ) )
		attachTo( "cell", cell, { x = 0, y = 0, w = 18, h = 14, label = "9" } )
	else
		say( "attach status: stock bag vis=" .. visTag( bagWin ) .. " " .. rectTag( bagWin ) )
		for _, key in ipairs( { "btn", "cell" } ) do
			local st = attached[ key ]
			if not st then
				say( "attach status: " .. key .. " - not attached" )
			elseif not st.widget:IsValid() then
				say( "attach status: " .. key .. " - widget is gone (destroyed by the stock addon?)" )
			else
				say( "attach status: " .. key .. " valid vis=" .. visTag( st.widget ) .. " " .. rectTag( st.widget ) )
			end
		end
	end
end

-- restyle grid|size|frame|status|off: can the stock bag window be reshaped into
-- ours? `grid` puts the 14 rows of 6 slots two in a row (12 x 7) and widens the
-- window, `size` shrinks every slot to 3/4, `frame` hides the stock frame art.
-- `status` compares what stands now with what was set - run it after switching
-- tabs, sorting, closing and reopening: does the stock script put things back?
-- `off` restores the saved placements. One step per call.
local restyled = {}   -- [n] = { w, name, orig = placement, set = { field = value } }

local function restyleSet( w, name, fields )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then say( "restyle: " .. name .. " has no placement" ); return end
	local rec
	for _, r in ipairs( restyled ) do if r.name == name then rec = r end end
	if not rec then
		local orig = {}
		for k, v in pairs( p ) do orig[ k ] = v end
		rec = { w = w, name = name, orig = orig, set = {} }
		restyled[ #restyled + 1 ] = rec
	end
	for k, v in pairs( fields ) do p[ k ] = v; rec.set[ k ] = v end
	w:SetPlacementPlain( p )
end

local function placeTag( w )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return "placement=?" end
	return string.format( "pos=%s,%s size=%sx%s align=%s,%s", tostring( p.posX ), tostring( p.posY ),
		tostring( p.sizeX ), tostring( p.sizeY ), tostring( p.alignX ), tostring( p.alignY ) )
end

local function probeRestyle( step )
	local bagWin = stockBagWindow()
	if not bagWin then say( "restyle: no stock bag window" ); return end
	if E.Config.profile.bagsEnabled then
		say( "restyle: the ModernUI bag is on and hides the stock window - turn it off to see the result" )
	end
	local area = bagWin:GetChildUnchecked( "Area", false )
	if step == "off" then
		for _, r in ipairs( restyled ) do
			if r.w:IsValid() then r.w:SetPlacementPlain( r.orig ) end
		end
		local art = bagWin:GetChildUnchecked( "BagFrame", false )
		if art then art:Show( true ) end
		say( "restyle: " .. #restyled .. " placement(s) restored" )
		restyled = {}
	elseif step == "grid" then
		if not area then say( "restyle grid: Area not found" ); return end
		local line1 = area:GetChildUnchecked( "SlotLine01", false )
		local line2 = area:GetChildUnchecked( "SlotLine02", false )
		if not (line1 and line2) then say( "restyle grid: SlotLine01/02 not found" ); return end
		say( "restyle grid: before - Bag " .. placeTag( bagWin ) .. " | Area " .. placeTag( area )
			.. " | line1 " .. placeTag( line1 ) .. " | line2 " .. placeTag( line2 ) )
		local p1, p2 = line1:GetPlacementPlain(), line2:GetPlacementPlain()
		local lineW, rowStep = p1.sizeX, p2.posY - p1.posY
		for k = 1, 14 do
			local line = area:GetChildUnchecked( string.format( "SlotLine%02d", k ), false )
			if line then
				local col, row = (k - 1) % 2, math.floor( (k - 1) / 2 )
				restyleSet( line, "line" .. k, { posX = p1.posX + col * lineW, posY = p1.posY + row * rowStep } )
			end
		end
		local pa, pb = area:GetPlacementPlain(), bagWin:GetPlacementPlain()
		restyleSet( area, "area", { sizeX = pa.sizeX + lineW } )
		restyleSet( bagWin, "bag", { sizeX = pb.sizeX + lineW } )
		say( "restyle grid: 14 lines two in a row, window wider by " .. tostring( lineW )
			.. " (row step " .. tostring( rowStep ) .. ")" )
	elseif step == "size" then
		if not area then say( "restyle size: Area not found" ); return end
		local n = 0
		for k = 1, 14 do
			local line = area:GetChildUnchecked( string.format( "SlotLine%02d", k ), false )
			for j = 1, 6 do
				local cell = line and line:GetChildUnchecked( string.format( "Item%02d", j ), false )
				if cell then
					local p = cell:GetPlacementPlain()
					if k == 1 and j <= 2 then say( "restyle size: Item0" .. j .. " before " .. placeTag( cell ) ) end
					restyleSet( cell, "cell" .. k .. "_" .. j, { sizeX = math.floor( p.sizeX * 0.75 ),
						sizeY = math.floor( p.sizeY * 0.75 ), posX = math.floor( p.posX * 0.75 ) } )
					n = n + 1
				end
			end
		end
		say( "restyle size: " .. n .. " slot(s) to 3/4 - look whether the icon and the frame shrank with them" )
	elseif step == "frame" then
		local art = bagWin:GetChildUnchecked( "BagFrame", false )
		if not art then say( "restyle frame: BagFrame not found" ); return end
		art:Show( false )
		say( "restyle frame: BagFrame hidden, vis=" .. visTag( art ) )
	else
		local kept, reset, gone = 0, 0, 0
		for _, r in ipairs( restyled ) do
			if not r.w:IsValid() then
				gone = gone + 1
			else
				local p, same = r.w:GetPlacementPlain(), true
				for k, v in pairs( r.set ) do if p[ k ] ~= v then same = false end end
				if same then
					kept = kept + 1
				else
					reset = reset + 1
					if reset <= 4 then say( "restyle status: " .. r.name .. " was put back: " .. placeTag( r.w ) ) end
				end
			end
		end
		local art = bagWin:GetChildUnchecked( "BagFrame", false )
		say( "restyle status: kept=" .. kept .. " put back=" .. reset .. " gone=" .. gone
			.. " BagFrame vis=" .. visTag( art ) .. " | Bag " .. placeTag( bagWin ) )
	end
end

-- tabs: which tab of the stock bag is open? Nothing in the API says, and the
-- stock-shape mode needs it to know which item a stock slot shows (search,
-- item level). Dumps the Tabs subtree and the first slot's children with all
-- that can be read off a widget - run it on every tab and compare.
local function widgetFacts( w )
	local out = { "vis=" .. visTag( w ), "prio=" .. tostring( w:GetPriority() ) }
	if w.IsEnabled then out[ #out + 1 ] = "enabled=" .. tostring( w:IsEnabled() ) end
	if w.GetVariant then
		out[ #out + 1 ] = "variant=" .. tostring( w:GetVariant() ) .. "/" .. tostring( w:GetVariantCount() )
	end
	if w.GetFade then out[ #out + 1 ] = "fade=" .. tostring( w:GetFade() ) end
	if w.GetClassName then out[ #out + 1 ] = "class=" .. tostring( w:GetClassName() ) end
	local p = w:GetPlacementPlain()
	if type( p ) == "table" then
		out[ #out + 1 ] = string.format( "pos=%s,%s size=%sx%s", tostring( p.posX ), tostring( p.posY ),
			tostring( p.sizeX ), tostring( p.sizeY ) )
	end
	return table.concat( out, " " )
end

local function probeTabs()
	local bagWin = stockBagWindow()
	if not bagWin then say( "tabs: no stock bag window" ); return end
	local n = 0
	local function walk( w, prefix, depth )
		for _, c in ipairs( w:GetNamedChildren() or {} ) do
			n = n + 1
			log( "tabs " .. prefix .. tostring( c:GetName() ) .. " " .. widgetFacts( c ) )
			if depth < 3 then walk( c, prefix .. "  ", depth + 1 ) end
		end
	end
	for _, name in ipairs( { "Tabs", "Header", "Buttons" } ) do
		local w = bagWin:GetChildUnchecked( name, false )
		if w then
			log( "tabs " .. name .. " " .. widgetFacts( w ) )
			walk( w, "  ", 1 )
		end
	end
	local cell = bagWin:GetChildUnchecked( "Item01", true )
	if cell then
		log( "tabs Item01 " .. widgetFacts( cell ) )
		walk( cell, "  ", 2 )
	end
	say( "tabs: " .. n .. " widget(s) -> mods.txt; switch the tab and run it again" )
end

-- kb [off]: print the keyboard flags of the clicks on the bag's cells. The
-- KBF_* globals are nil in an addon's sandbox (seen in ModernDamageMeter), and
-- only Shift = 1 is known; hold Ctrl, Alt and their pairs and click.
local function probeKb( arg )
	if arg == "off" then
		Bags.bagProbeOnClick = false
		say( "kb: off" )
		return
	end
	Bags.bagProbeOnClick = function( kind, params )
		say( string.format( "kb %s kbFlags=%s active=%s sender=%s", kind, tostring( params.kbFlags ),
			tostring( params.active ), tostring( params.sender ) ) )
	end
	say( "kb: on. globals KBF_NONE=" .. tostring( rawget( _G, "KBF_NONE" ) )
		.. " KBF_SHIFT=" .. tostring( rawget( _G, "KBF_SHIFT" ) )
		.. " KBF_CTRL=" .. tostring( rawget( _G, "KBF_CTRL" ) )
		.. " KBF_ALT=" .. tostring( rawget( _G, "KBF_ALT" ) ) )
end

-- link <slot> [text|edit|send]: can an addon put an item link into the chat line?
-- The stock slot sends the closed SCRIPT_CHAT_ITEM_LINK; the documented pieces
-- are itemLib.GetValuedObject, ValuedText and mission.SetChatInputText. One
-- way per call: a way that throws must not hide the others.
local function probeLink( slot, way )
	if not avatar.IsExist() then say( "no avatar" ); return end
	local id = itemAt( ITEM_CONT_INVENTORY, slot )
	if not id then say( "link: slot " .. tostring( slot ) .. " empty or out of range" ); return end
	if not itemLib.GetValuedObject then say( "link: itemLib.GetValuedObject absent" ); return end
	local vo = itemLib.GetValuedObject( id )
	if way == "send" then
		-- см. docs/lua-exceptions.md#7
		---@diagnostic disable-next-line: param-type-mismatch
		common.SendEvent( "SCRIPT_CHAT_ITEM_LINK", { itemId = id } )
		say( "link send: SCRIPT_CHAT_ITEM_LINK sent; look at the chat line" )
		return
	end
	local vt = common.CreateValuedText()
	vt:SetFormat( userMods.ToWString( "<html><o name=\"item\"/></html>" ) )
	vt:SetVal( "item", vo )
	if way == "edit" then
		-- SetChatInputData reads "the items" out of an EditLine: ours is the
		-- search box (the stock ChatInput's children are not to be touched).
		local w = Bags.BagsSearchWidget()
		if not w then say( "link edit: open the bag first (no search box)" ); return end
		w:SetText( vt:ToWString() )
		say( "link edit: search box posObjects=" .. tostring( w:GetPosObjectCount() ) )
		mission.SetChatInputData( w )
		say( "link edit: SetChatInputData done; input: " .. fmtParams( mission.GetChatInput() ) )
		return
	end
	if way == "text" then
		local w = vt:ToWString()
		mission.SetChatInputText( w, 0 )
		local input = mission.GetChatInput()
		say( "link text: SetChatInputText done; input: " .. fmtParams( input ) )
		return
	end
	say( "link: vo type=" .. tostring( apitype and apitype( vo ) ) .. " isVO=" .. tostring( Formatting.IsVo( vo ) )
		.. " text='" .. tostring( userMods.FromWString( vo:GetText() ) ) .. "'" )
	say( "link: vt hasObjects=" .. tostring( vt:HasObjects() ) .. " empty=" .. tostring( vt:IsEmpty() )
		.. " plain='" .. tostring( userMods.FromWString( vt:ToWString() ) ) .. "'" )
	say( "link: next - 'link " .. slot .. " text', then 'link " .. slot .. " edit'" )
end

local function probeCurrencies()
	if not avatar.IsExist() then say( "no avatar" ); return end
	local ids = avatar.GetCurrencies()
	if type( ids ) ~= "table" then say( "cur: not a table" ); return end
	local n = 0
	for _, cid in pairs( ids ) do
		n = n + 1
		local info = cid:GetInfo()
		local val = avatar.GetCurrencyValue( cid )
		say( "cur " .. fmtParams( info ) .. " | value " .. fmtParams( val ) )
	end
	say( "cur total=" .. n )
end

--------------------------------------------------------------------------------
-- arrange: avatar.ArrangeContainerItems shapes. With `listen` on, the log
-- shows the events one call produces.
--------------------------------------------------------------------------------

local function probeArrange( how, arg )
	if not avatar.IsExist() then say( "no avatar" ); return end
	local compact = arg == "compact"
	if how == "swap" then
		avatar.ArrangeContainerItems( { [0] = 1, [1] = 0 }, compact, ITEM_CONT_INVENTORY, -1 )
	elseif how == "pocket" then
		local p = tonumber( arg ) or 0
		if p < 0 or p >= (avatar.InventoryGetPocketsCount() or 0) then
			say( "arrange pocket: no pocket " .. tostring( p ) ); return
		end
		avatar.ArrangeContainerItems( { [0] = 1, [1] = 0 }, false, ITEM_CONT_INVENTORY, p )
	elseif how == "rev" then
		-- A full permutation of the 84-slot base bag holding 78 items was refused
		-- with "Invalid Moves size" (in game, 2026-10-08): `rev <n>` reverses the
		-- first n slots to find what size the client accepts.
		local n = tonumber( arg ) or avatar.InventoryGetBaseBagSlotCount() or 0
		compact = false
		local moves = {}
		for i = 0, n - 1 do moves[ i ] = n - 1 - i end
		avatar.ArrangeContainerItems( moves, compact, ITEM_CONT_INVENTORY, -1 )
	elseif how == "bank" then
		if not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then
			say( "arrange bank: bank is not open" ); return
		end
		avatar.ArrangeContainerItems( { [0] = 1, [1] = 0 }, compact, ITEM_CONT_DEPOSITE, -1 )
	else
		say( "arrange: usage /mui bagprobe arrange swap|bank [compact] | rev [n] | pocket <n>" )
		return
	end
	say( "arrange " .. how .. " " .. tostring( arg ) .. " sent at " .. now() )
end

--------------------------------------------------------------------------------
-- send / press: can a user addon's event reach the stock bag code?
--------------------------------------------------------------------------------

local function probeSend( what, arg )
	if what == "toggle" then
		common.SendEvent( "SCRIPT_TOGGLE_BAGS", {} )
		say( "send: common.SendEvent SCRIPT_TOGGLE_BAGS - did the stock bag toggle?" )
	elseif what == "toggle2" then
		common.SendUserModsEvent( "SCRIPT_TOGGLE_BAGS", {} )
		say( "send: common.SendUserModsEvent SCRIPT_TOGGLE_BAGS - did the stock bag toggle?" )
	elseif what == "press" then
		-- press <slot> sells/attaches/moves per the mode ContextItemUsage holds;
		-- the mode word picks BAG_MODE_*.
		local slot = tonumber( arg ) or 0
		local id = avatar.IsExist() and itemAt( ITEM_CONT_INVENTORY, slot )
		if not id then say( "press: slot " .. slot .. " empty" ); return end
		return id, slot
	else
		say( "send: usage /mui bagprobe send toggle|toggle2" )
	end
end

local function probePress( slotArg, modeArg )
	local id, slot = probeSend( "press", slotArg )
	if not id then return end
	local mode = BAG_MODES[ modeArg or "default" ]
	if not mode then say( "press: mode default|vendor|mail|trade|auction|deposite" ); return end
	common.SendEvent( "SCRIPT_ITEM_SLOT_PRESSED", { itemId = id, mode = mode } )
	say( string.format( "press: SCRIPT_ITEM_SLOT_PRESSED slot=%d mode=%d sent - did the item move/sell?",
		slot, mode ) )
end

--------------------------------------------------------------------------------
-- bank: open the bank without the stock addon.
--------------------------------------------------------------------------------

-- Report the live canvas and the clipping rectangle in window units. The
-- original list retains its own (now unrelated) offset while it is hidden.
local function probeDepositGrid( win )
	local scroll, grid
	for _, child in ipairs( win:GetNamedChildren() ) do
		local name = child:GetName()
		if name == "MuiBankCanvas" then grid = child end
		if name:match( "^MuiDepositScroll" ) then scroll = child end
	end
	if scroll and scroll:GetElementCount() > 0 then grid = scroll:At( 1 ) end
	if not grid then return end
	local window = win:GetSmartPlacementPlain()
	local view = (scroll or grid):GetSmartPlacementPlain()
	local area = grid:GetSmartPlacementPlain()
	local cols, count = 0, 0
	for _, wrapper in ipairs( grid:GetNamedChildren() ) do
		for _, cell in ipairs( wrapper:GetNamedChildren() ) do
			count = count + 1
			if cell:GetPlacementPlain().posY == 0 then cols = cols + 1 end
		end
	end
	local offset = scroll and scroll:GetContainerOffset() or 0
	local limit = scroll and scroll:GetMaxContainerOffset() or 0
	log( string.format( "banktree ModernUI window=%gx%g slots=%d cols=%d grid=%g,%g-%g,%g view=%g,%g-%g,%g offset=%g/%g",
		window.sizeX, window.sizeY, count, cols, view.posX, view.posY - offset,
		view.posX + area.sizeX, view.posY - offset + area.sizeY,
		view.posX, view.posY, view.posX + view.sizeX, view.posY + view.sizeY, offset, limit ) )
end

-- bank tree: the stock bank window (the game calls it the Deposit) with
-- everything a reshaping needs - the placement, the priority and the rect of
-- every widget, down to the cells. Run it at the banker, the window open. Of
-- widgets named alike (Slot01, Slot02 ...) the first two are walked, the rest
-- counted; the elements of the scrollable container are asked for as well -
-- they are not its named children.
local function probeBankTree()
	local form = common.GetAddonMainForm( STOCK_BANK )
	local win = form and form:GetChildUnchecked( "MainPanel", false )
	if not win then say( "bank tree: no MainPanel" ); return end
	local box = win:GetChildUnchecked( "DepositeBoxContainer", false ) or win:GetChildUnchecked( "Container", false )
	probeDepositGrid( win )
	---@cast box +ResourceId
	local boxId = box and box:IsValid() and box:GetInstanceId()
	local budget = 400
	local function describe( w, prefix )
		local p, r = w:GetPlacementPlain(), w:GetRealRect()
		if type( p ) ~= "table" then p = {} end
		log( string.format( "banktree %s%s vis=%s prio=%s pos=%s,%s high=%s,%s size=%sx%s align=%s,%s sizing=%s,%s rect=%s,%s-%s,%s",
			prefix, tostring( w:GetName() ), visTag( w ), tostring( w:GetPriority() ), tostring( p.posX ), tostring( p.posY ),
			tostring( p.highPosX ), tostring( p.highPosY ), tostring( p.sizeX ), tostring( p.sizeY ), tostring( p.alignX ),
			tostring( p.alignY ), tostring( p.sizingX ), tostring( p.sizingY ), tostring( r and r.x1 ), tostring( r and r.y1 ),
			tostring( r and r.x2 ), tostring( r and r.y2 ) ) )
	end
	local walk
	local function walkList( list, prefix, depth )
		local seen = {}
		for _, c in ipairs( list ) do
			local stem = string.gsub( tostring( c:GetName() ), "%d+", "#" )
			seen[ stem ] = (seen[ stem ] or 0) + 1
			if seen[ stem ] <= 2 and budget > 0 then
				budget = budget - 1
				describe( c, prefix )
				walk( c, prefix .. "  ", depth + 1 )
			end
		end
		for stem, n in pairs( seen ) do
			if n > 2 then log( "banktree " .. prefix .. "... " .. n .. " x " .. stem ) end
		end
	end
	walk = function( w, prefix, depth )
		if depth > 8 then return end
		local kids = w:GetNamedChildren()
		if type( kids ) == "table" then walkList( kids, prefix, depth ) end
		-- Only the bank list is a ScrollableContainer. Other widgets can
		-- also be called Container in client 18.
		if boxId and boxId ~= 0 and w.GetElementCount and w:GetInstanceId() == boxId then
			local n = w:GetElementCount() or 0
			log( "banktree " .. prefix .. "elements: " .. n .. " offset=" .. tostring( w:GetContainerOffset() )
				.. "/" .. tostring( w:GetMaxContainerOffset() ) )
			-- Client 18.0 counts container positions from 1.
			for i = 1, n do
				if (i <= 2 or i == n) and budget > 0 then
					local e = w:At( i )
					if e then
						local label = prefix .. "[e" .. i .. "] "
						describe( e, label )
						walk( e, label .. "  ", depth + 1 )
					end
				end
			end
		end
	end
	describe( form, "form " )
	-- What is shown in the window and is not in the list of slots: a widget
	-- without a name cannot be asked for, but its rect is in this list. Ours
	-- are left out (ADDON_TYPE_USER); the argument is not optional, whatever
	-- its card says (in game, 2026-10-11). Each rect also in the window's own
	-- units, from its top left corner.
	local br, wr, wp = box and box:GetRealRect(), win:GetRealRect(), win:GetPlacementPlain()
	local scale = (wr and type( wp ) == "table" and (wp.sizeX or 0) > 0) and (wr.x2 - wr.x1) / wp.sizeX or 1
	-- The enum's globals are not there under the names of the card
	-- (ADDON_TYPE_USER: nil in game); a widget of ours says the value itself.
	---@type any
	local skip = mainForm:GetAddonType()
	local seen, shown = {}, 0
	---@type table<string, number>[]
	local rects = skip ~= nil and win:GetActiveChildrenRects( skip ) or {}
	log( "banktree shown rects: " .. #rects .. " (exclude type " .. tostring( skip ) .. ", scale " .. tostring( scale ) .. ")" )
	for _, r in ipairs( rects ) do
		local cx, cy = (r.x1 + r.x2) / 2, (r.y1 + r.y2) / 2
		local inList = br and cx >= br.x1 and cx <= br.x2 and cy >= br.y1 and cy <= br.y2
		local key = string.format( "%s,%s-%s,%s", tostring( r.x1 ), tostring( r.y1 ), tostring( r.x2 ), tostring( r.y2 ) )
		-- Inside the list too, while they are few: the button may stand over it.
		if (not inList or #rects <= 80) and not seen[ key ] and shown < 80 then
			seen[ key ] = true
			shown = shown + 1
			log( string.format( "banktree shown rect %s%s | in window: %.0f,%.0f size %.0fx%.0f", key, inList and " (over the list)" or "",
				wr and (r.x1 - wr.x1) / scale or 0, wr and (r.y1 - wr.y1) / scale or 0,
				(r.x2 - r.x1) / scale, (r.y2 - r.y1) / scale ) )
		end
	end
	-- The form's other children first: a stock widget that is not in the
	-- window's own tree may stand beside the window, not in it.
	for _, c in ipairs( form and form:GetNamedChildren() or {} ) do
		if c:GetName() ~= "MainPanel" then
			describe( c, "beside " )
			walk( c, "beside   ", 0 )
		end
	end
	describe( win, "" )
	walk( win, "  ", 0 )
	say( string.format( "bank tree -> mods.txt (window %s, open=%s size=%s items=%d)", visTag( win ),
		tostring( containerLib.IsOpen( ITEM_CONT_DEPOSITE ) ), bankFacts() ) )
end

local function probeBank( what )
	if what == "tree" then probeBankTree(); return end
	if what == "open" then
		if containerLib.IsInteracting( ITEM_CONT_DEPOSITE ) and not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then
			containerLib.Open( ITEM_CONT_DEPOSITE )
			say( "bank: Open sent" )
			Bags:Delay( 1000, function() probeBank() end )
		else
			say( "bank: not interacting or already open" )
		end
	elseif what == "close" then
		if containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then
			containerLib.Close( ITEM_CONT_DEPOSITE )
			say( "bank: Close sent" )
			Bags:Delay( 1000, function() probeBank() end )
		end
	end
	say( string.format( "bank open=%s interacting=%s size=%s items=%d",
		tostring( containerLib.IsOpen( ITEM_CONT_DEPOSITE ) ),
		tostring( containerLib.IsInteracting( ITEM_CONT_DEPOSITE ) ),
		bankFacts() ) )
end

--------------------------------------------------------------------------------
-- dnd <slot>: one probe cell cloned from the buff-slot template, registered
-- with the stock id layout (slot * DND_CONTAINER_STEP + DND_INVENTORY). Does
-- the stock ContextDragNDrop pick it up — cursor icon, drop on the vendor
-- window sells, drop on the action bar binds?
--------------------------------------------------------------------------------

local dndCell = nil
local dndFn = nil
local dndRegistered = false

local function dndLogger( params )
	if not params then return end
	local src = params.srcWidget
	say( string.format( "dnd %d src=%s mod=%s srcW=%s target=%s ours=%s", now(),
		tostring( params.srcId ),
		params.srcId and tostring( params.srcId % DND_CONTAINER_STEP ) or "-",
		src and tostring( src:GetName() ) or "-",
		tostring( params.targetId ),
		tostring( src ~= nil and src:GetName() == "MuiBagProbeCell" ) ) )
end

local function probeDnd( arg )
	if arg == "off" then
		if dndCell then
			if dndRegistered then dndCell:DNDUnregister() end
			dndRegistered = false
			dndCell:Show( false )
		end
		if dndFn then
			for _, e in ipairs( { "EVENT_DND_PICK_ATTEMPT", "EVENT_DND_DROP_ATTEMPT", "EVENT_DND_DRAG_CANCELLED" } ) do
				common.UnRegisterEventHandler( dndFn, e )
			end
			dndFn = nil
		end
		say( "dnd: off" )
		return
	end
	if not avatar.IsExist() then say( "no avatar" ); return end
	local slot = tonumber( arg ) or 0
	local id = itemAt( ITEM_CONT_INVENTORY, slot )
	if not id then say( "dnd: slot " .. slot .. " empty" ); return end
	if not dndCell then
		local rec = E.Player.wtPlayerBuffs and E.Player.wtPlayerBuffs[ 1 ]
		local desc = rec and rec.slot and rec.slot:GetWidgetDesc()
		if not desc then say( "dnd: no buff-slot template to clone" ); return end
		dndCell = mainForm:CreateChildByDesc( desc )
		dndCell:SetName( "MuiBagProbeCell" )
	end
	local p = dndCell:GetPlacementPlain()
	if type( p ) == "table" then
		p.posX, p.highPosX, p.posY, p.highPosY = 400, 400, 300, 300
		p.sizeX, p.sizeY = 40, 40
		dndCell:SetPlacementPlain( p )
	end
	local info = itemLib.GetItemInfo( id )
	if info and info.icon then dndCell:SetBackgroundTexture( info.icon ) end
	-- DNDUnregister throws "Widget not registered for DnD" on a fresh widget.
	if dndRegistered then dndCell:DNDUnregister() end
	dndCell:DNDRegister( slot * DND_CONTAINER_STEP + DND_INVENTORY, false )
	dndRegistered = true
	dndCell:Show( true )
	if not dndFn then
		dndFn = dndLogger
		for _, e in ipairs( { "EVENT_DND_PICK_ATTEMPT", "EVENT_DND_DROP_ATTEMPT", "EVENT_DND_DRAG_CANCELLED" } ) do
			common.RegisterEventHandler( dndFn, e )
		end
	end
	say( "dnd: cell at 400,300 carries slot " .. slot .. " (id " .. (slot * DND_CONTAINER_STEP + DND_INVENTORY)
		.. ") - drag it: cursor icon? drop on vendor / action bar / world / stock bag? Do NOT right-click it." )
end

--------------------------------------------------------------------------------
-- Dispatcher: /mui bagprobe <sub> [a] [b]
--------------------------------------------------------------------------------

-- The slot a probe works on: the named one, else the bag slot the cursor was
-- over last (numbers run through the base bag, then the pockets in order).
local function slotArg( a )
	local slot = tonumber( a )
	if slot then return slot end
	slot = Bags.BagsHoverSlot() or 0
	say( "slot " .. slot .. " (the last one under the cursor)" )
	return slot
end

-- quality: what the client says of every piece of gear in the bag - to find
-- the number the tooltip shows as the item's quality in per cent. One line
-- per item, to mods.txt.
local function probeQuality()
	if not avatar.IsExist() then say( "no avatar" ); return end
	local items = containerLib.GetItems( ITEM_CONT_INVENTORY ) or {}
	local n = 0
	for slot, id in pairs( items ) do
		local info = itemLib.GetItemInfo( id )
		if info and (info.isDressable or info.forceShowLevel) and n < 60 then
			n = n + 1
			local line = string.format( "quality slot %s '%s' level=%s", tostring( slot ),
				tostring( info.name and userMods.FromWString( info.name ) ), tostring( info.level ) )
			for _, name in ipairs( { "GetMetaInfo", "GetQuality", "GetBudgets", "GetGearScore", "GetSource",
					"GetBindingInfo", "GetDestroyValue" } ) do
				line = line .. " | " .. name .. ": " .. ask( itemLib, name, id )
			end
			common.LogInfo( "ModernUI", "[bag] " .. line )
			-- Every plain field of the item's info: the number may be there.
			common.LogInfo( "ModernUI", "[bag]   info: " .. fmtParams( info ) )
			local bonus = itemLib.GetBonus and itemLib.GetBonus( id )
			if type( bonus ) == "table" then
				for k, v in pairs( bonus ) do
					common.LogInfo( "ModernUI", "[bag]   bonus." .. tostring( k ) .. ": " .. fmtParams( v ) )
				end
			end
		end
	end
	say( "quality: " .. n .. " item(s) -> mods.txt" )
end

function E.Diagnostics.DiagBagProbe( sub, a, b )
	if sub == "" or sub == nil or sub == "status" then
		status()
	elseif sub == "tree" then
		dumpTree( STOCK_BAG )
		dumpTree( STOCK_BANK )
		say( "tree -> mods.txt (bag window " .. visTag( ( stockBagWindow() ) ) .. ")" )
	elseif sub == "listen" then
		setListen( a ~= "off" )
		say( "listen " .. tostring( listenOn ) )
	elseif sub == "watch" then
		watchOn = a ~= "off"
		watchLast, watchPolls = nil, 0
		if watchOn then watchTick() end
		say( "watch " .. tostring( watchOn ) )
	elseif sub == "hide" then
		probeHide( a )
	elseif sub == "unload" or sub == "load" then
		local name = (a == "bank") and STOCK_BANK or (a == "usage" and "ContextItemUsage") or STOCK_BAG
		if sub == "unload" then
			common.StateUnloadManagedAddon( name )
		else
			common.StateLoadManagedAddon( name )
		end
		say( sub .. " " .. name .. " sent; state now " .. managedState( name ) )
	elseif sub == "bank" then
		probeBank( a )
	elseif sub == "arrange" then
		probeArrange( a, b )
	elseif sub == "item" then
		probeItem( slotArg( a ) )
	elseif sub == "cur" then
		probeCurrencies()
	elseif sub == "use" then
		probeUse( slotArg( a ) )
	elseif sub == "over" then
		probeOverflow()
	elseif sub == "quality" then
		probeQuality()
	elseif sub == "attach" then
		probeAttach( a )
	elseif sub == "restyle" then
		probeRestyle( a )
	elseif sub == "tabs" then
		probeTabs()
	elseif sub == "kb" then
		probeKb( a )
	elseif sub == "link" then
		-- 'link text' = the hovered slot, way "text".
		if a and not tonumber( a ) then a, b = nil, a end
		probeLink( slotArg( a ), b )
	elseif sub == "send" then
		probeSend( a, b )
	elseif sub == "press" then
		probePress( a, b )
	elseif sub == "dnd" then
		probeDnd( a )
	elseif sub == "globals" then
		say( "globals: BAG_MODE_VENDOR=" .. tostring( rawget( _G, "BAG_MODE_VENDOR" ) )
			.. " DND_INVENTORY=" .. tostring( rawget( _G, "DND_INVENTORY" ) )
			.. " DND_DEPOSITE(local)=" .. DND_DEPOSITE )
	else
		say( "subs: status tree listen[off] watch[off] hide a|b|c|off unload|load [bank|usage] "
			.. "bank [open|close|tree] arrange ... item [slot] use [slot] over quality kb [off] attach btn|cell|status|off restyle grid|size|frame|status|off tabs link [slot] [text|edit|send] (no slot = last hovered) "
			.. "cur send toggle|toggle2 "
			.. "press <slot> <mode> dnd <slot>|off globals" )
	end
end

function E.Diagnostics.BagsProbeShutdown()
	watchOn = false
	setListen( false )
	if dndFn or dndRegistered then probeDnd( "off" ) end
end
