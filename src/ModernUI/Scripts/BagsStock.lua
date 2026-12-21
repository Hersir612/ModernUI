--------------------------------------------------------------------------------
-- BagsStock.lua — the stock bag window in our shape.
--
-- The way the bags go: part of the bag API is protected, so a window of our own
-- (Bags.lua, experimental, /mui bags) can never do all the stock one does.
--
-- The other way round from Bags.lua: instead of parking the stock window and
-- mirroring it, the stock window stays and does all the work - every way of
-- using an item, the chat link, the currencies - and this file only reshapes
-- it: the frame art goes, our background comes, the slots take our size and
-- spacing and stand as many across as the width allows.
--
-- What the probes settled (/mui bagprobe attach, restyle; 2026-10-09):
--   * a widget of ours can be a child of the stock window (AddChild), and its
--     reactions still reach us;
--   * SetPlacementPlain on the stock widgets holds - the stock script does not
--     put them back while the window is dragged; a slot's content scales with
--     the slot;
--   * the stock grid: Bag -> Area -> SlotLine01..14 -> Item01..06. A line is
--     stretched across Area (align both: posX / highPosX are its margins), the
--     stock script hides whole lines past the bag's size.
-- Not known yet: whether a tab switch or a sort resets anything (so a poll
-- looks and puts ours back, counting how often), and where the header, the
-- tabs, the money and the buttons land in a window of another size - their
-- placements were read from the log of the game.
--
-- What it adds to the stock window: the search box (borrowed from our bag
-- window - the two are never shown together) and, on the stock slots, the item
-- level, the time a temporary item has left (red, in the level's place), the
-- quality of crafted gear in per cent (its stat budgets, bottom left), the rim in the item's
-- quality colour and the shade of a slot the search does
-- not match. For those it must
-- know which item a stock slot shows: the open tab is the TabNN button whose
-- variant is 1 (/mui bagprobe tabs, 2026-10-09), Tab01 is the base bag, Tab02
-- the first pocket; slot = the section's first + (row - 1) * 6 + (column - 1).
--
-- On with settings.bagsStockSkin while the experimental window of our own
-- (bagsEnabled) is off.
--------------------------------------------------------------------------------

local STOCK_ADDON  = "ContextBag"
local AceTimer     = LibStub( "AceTimer-3.0" )
local LINES        = 14
local PER_LINE     = 6
local POLL_MS      = 100
local OPEN_POLL_MS = 25
-- A widget sized by its own sizeX / sizeY. The stock window is sized by a
-- child (2); Area reads 0, and it is the plain one.
local SIZING_OWN   = rawget( _G, "WIDGET_SIZING_DEFAULT" ) or 0
-- The window's own margins give way to ours, those of our settings window:
-- PAD at the sides and the bottom; at the top a header line (the title, the
-- lock, the sort button, the close cross) and a line for the search box.
local PAD, HEAD_H, ROW_H = 8, 30, 26
-- The search box (150 wide) stands after its label.
local SEARCH_W, LABEL_W = 150, 50
-- Under the slots: the money, and under it the tabs in our look - a line
-- each (side by side the tabs lay over the money, in game 2026-10-11).
local TAB_W, TAB_H, FOOT_GAP = 72, 22, 4
local TAB_COUNT_MARGIN = 26
-- The sort button and the faces of the tabs and of the close button follow the theme of the settings
-- window (settings.aceTheme): a template of each per theme
-- (scripts/gen-bag-theme.py), and the fill of the selected / another tab -
-- the THEMES table of the AceGUI backend, which does not hand it out.
local THEME = {
	Tetra   = { suffix = "",         tabOn = { r = 0.60, g = 0.42, b = 0.14, a = 1 }, tabOff = { r = 0.14, g = 0.11, b = 0.08, a = 1 } },
	ElvUI   = { suffix = "_ElvUI",   tabOn = { r = 0.09, g = 0.52, b = 0.82, a = 1 }, tabOff = { r = 0.10, g = 0.10, b = 0.10, a = 1 } },
	Classic = { suffix = "_Classic", tabOn = { r = 0.48, g = 0.10, b = 0.07, a = 1 }, tabOff = { r = 0.12, g = 0.12, b = 0.14, a = 1 } },
}
-- Our money line (bagsMoneyText), the size of its template.
local MONEY_W, MONEY_H = 200, 18
-- ... with the coins as icons (bagsMoneyIcons): a number and a coin per coin,
-- laid from the right edge. One grey coin texture, tinted.
local COIN_SIZE, COIN_GAP, DIGIT_W, SEP_W, NUM_PAD = 14, 6, 7, 3, 4
local COIN_TINT = {
	{ r = 1.00, g = 0.82, b = 0.20, a = 1 },   -- gold
	{ r = 0.80, g = 0.83, b = 0.88, a = 1 },   -- silver
	{ r = 0.85, g = 0.50, b = 0.25, a = 1 },   -- copper
}
-- Our marks on a stock slot, over its quality rim (40), under its button (70).
local PRIO_SHADE, PRIO_RIM, PRIO_LEVEL = 41, 42, 45
-- The plate under the time a temporary item has left.
local COLOR_TEMP = { r = 0.00, g = 0.00, b = 0.00, a = 0.80 }
local ALIGN_HIGH_Y = rawget( _G, "WIDGET_ALIGN_HIGH" ) or 1
-- The stock close button, made the size of ours and put in the corner; our
-- sort button left of it, the stock lock left of that.
local CLOSE_SIZE, CLOSE_PAD, CLOSE_Y = 20, 6, 5
local ALIGN_LOW    = rawget( _G, "WIDGET_ALIGN_LOW" ) or 0
local ALIGN_HIGH   = rawget( _G, "WIDGET_ALIGN_HIGH" ) or 1
local SORT_W, ICON_W, ROW_GAP = 110, 24, 6
local SORT_REACTION = "mui_bagstock_sort"
-- The button beside the sort button opens the sort's options: a menu of ours
-- in the stock window, a check box a setting. (An AceGUI window was tried
-- first: it lives in our own form and so stood under the stock window, apart
-- from its button - in game, 2026-10-11.)
local SORT_OPT_REACTION, OPT_W = "mui_bagstock_sortopt", 22
local SORT_CHECK_REACTION = "mui_bagstock_sortcheck"
local MENU = { w = 260, row = 24, pad = 4, prio = 300 }
-- A button of ours stands on an empty scaling layer, which is white until it
-- is given a colour: clear keeps it pickable and out of sight (the menu's rows
-- were white in game, 2026-10-11; the AceGUI backend does the same).
local PICK_ONLY = { r = 0, g = 0, b = 0, a = 0 }
local SORT_OPTIONS = {
	{ key = "bagsSortAscending", label = "CFG_BG_SORT_ASCENDING" },
	{ key = "bagsSortCompact",   label = "CFG_BG_SORT_COMPACT" },
	{ key = "bagsSortInverted",  label = "CFG_BG_SORT_INVERTED" },
}
local RIM_SIDES    = { "BagSlotRimTop", "BagSlotRimBottom", "BagSlotRimLeft", "BagSlotRimRight" }
local TEMP_TICK_MS = 1000
local COLOR_SHADE  = { r = 0.00, g = 0.00, b = 0.00, a = 0.65 }
local MARK_EVENTS  = { "EVENT_CONTAINER_ITEM_ADDED", "EVENT_CONTAINER_ITEM_REMOVED",
	"EVENT_CONTAINER_ITEM_CHANGED", "EVENT_CONTAINER_CHANGED" }

---@type table<string, any>
local skin = {
	on = false,
	gen = 0,          -- a poll dies when its generation is stale
	saved = {},       -- [n] = { w, orig } - every placement we changed
	touched = {},     -- [widget] = true: already in `saved`
	art = nil,        -- the stock frame art we hid
	faded = {},       -- the stock widgets we faded out (the header, the sort button, its menu's arrow)
	title = nil,      -- our title, a child of the stock window while on
	cross = nil,      -- our face of the stock close button, the same
	sortBtn = nil,    -- our sort button, the same
	sortOpt = nil,    -- the button of the sort's options, the same
	cells = {},       -- [n] = { w, fill }: our background of one slot (bagsSlotSkin)
	slotSkin = nil,   -- whether the last apply gave the slots our background
	label = nil,      -- the search box's label, the same
	tabs = {},        -- [t] = { face, text, sel }: our faces of the stock tabs, children of the stock Tabs
	foot = nil,       -- what apply() worked out for the tabs and the money
	money = nil,      -- our money line, a child of the stock window while on
	moneyOwn = nil,   -- whether the last apply put ours in the stock one's place
	theme = nil,      -- the theme (a THEME entry) the sort button and the tab faces were made in
	moneyText = nil,  -- what it says
	coins = {},       -- [unit] = { num, coin }: the number and the icon of one coin, made on demand
	bg = nil,         -- our background, a child of the stock window while on
	key = nil,        -- what the last apply was made of
	guard = nil,      -- { w, posX, sizeX }: one slot, to see the stock put things back
	watch = {},       -- [n] = { w, fields, name }: the other placements the poll looks at again
	area = nil, areaSize = nil,      -- the slot area and the size we gave it
	window = nil, windowSize = nil,  -- the stock window and the size we gave it
	ownSize = false,            -- the window took a size of its own: Area need not be watched
	applies = 0, resets = 0,
	query = "",       -- the search text
	marks = {},       -- [cell index] = { level, shade, rim, pct (our widgets, made on demand), text, red, dim, class, pctText }
	temps = {},       -- [cell index] = when (abs ms) the temporary item in it runs out
	tempAt = 0,       -- the next rewrite of those times
	rimDesc = nil,    -- the rim template's desc (false = the client has none)
	marksKey = nil,   -- what the marks were painted for
	dirty = true,     -- the inventory changed since
	search = false,   -- the search box stands in the stock window
	wasOpen = false, refreshes = 0,
}

-- The stock bank window - the game calls it the Deposit - in our shape: the
-- same state as the bag's, of its own window. Its tree, from the log of the
-- game (/mui bagprobe bank tree, 2026-10-11): ContextDepositeBox -> MainPanel
-- (416 x 537, stretched across its form) -> DepositeBoxContainer (scrollable,
-- 298 x 384 at 95, 93) -> __Border -> __Content -> DepositeBoxContentInner ->
-- SlotsPlate01..15 (275 x 128, one under another) -> Slot01..12 (40 x 40, six
-- a row, two rows); HeaderText; GoldenCorner -> CornerCross (the close
-- button); ButtonClose (a text button at the bottom); Sorting (a hidden menu).
---@type table<string, any>
local bank = {
	saved = {}, touched = {}, watch = {}, faded = {},
	key = nil, guard = nil, wasOpen = false, shaped = false, tinted = false,
	bg = nil, title = nil, cross = nil, sortBtn = nil, sortOpt = nil, drag = nil, theme = nil,
	cells = {},       -- [n] = { w, fill }: our background of one slot (the plates' own art is tinted away)
	marks = {}, temps = {}, marksKey = nil, dirty = true,
	applies = 0, resets = 0,
}
local BANK_ADDON, BANK_COLS, BANK_ROWS, BANK_PER_PLATE = "ContextDepositeBox", 6, 2, 12
-- The stock sort button of the Deposit has no name, so an addon cannot reach
-- it - not to hide it, not to move it. It stands 45 down from the window's
-- top, 170 x 30, its left edge 51 left of the window's middle (the rects of
-- what the window shows, in game 2026-10-11). Our sort button takes exactly
-- that place, a pixel wider each way: it covers the stock one and takes its
-- clicks. The slots start under it.
local BANK_SORT = { y = 45, w = 170, h = 30, left = 51 }

-- The window being worked on: setPlace, origOf, fadeOut and the marks write
-- into its state.
local S = skin

-- The open menu of the sort's options: { panel, rows = { { w, mark, key } }, owner = skin | bank }.
---@type table<string, any>?
local menu = nil

local function stockBag()
	local form = common.GetAddonMainForm( STOCK_ADDON )
	return form and form:GetChildUnchecked( "Bag", false )
end

local function lineOf( area, k )
	return area:GetChildUnchecked( string.format( "SlotLine%02d", k ), false )
end

-- A clone of a template of ours as a child of a stock widget.
local function overlay( parent, desc, prio )
	local w = mainForm:CreateChildByDesc( desc )
	parent:AddChild( w )
	w:SetPriority( prio )
	return w
end

-- Our background of a stock slot: a rim (colors.bagSlotBorder) with the fill
-- (colors.bagSlotBg) a pixel inside, under everything the slot shows. `host`
-- carries the template.
local function slotBack( cells, n, cell, host )
	local c = cells[ n ]
	if not c then
		local tpl = host:GetChildUnchecked( "BagsStockSlotBg", false )
		if not tpl then return end
		local w = overlay( cell, tpl:GetWidgetDesc(), -1 )
		c = { w = w, fill = w:GetChildUnchecked( "BagsStockSlotFill", false ) }
		w:Show( true )
		cells[ n ] = c
	end
	c.w:SetBackgroundColor( settings.colors.bagSlotBorder )
	if c.fill then c.fill:SetBackgroundColor( settings.colors.bagSlotBg ) end
end

local function dropCells( cells )
	for _, c in pairs( cells ) do
		if c.w:IsValid() then c.w:DestroyWidget() end
	end
end

local function closeMenu( owner )
	if not menu or (owner and menu.owner ~= owner) then return end
	if menu.panel:IsValid() then menu.panel:DestroyWidget() end
	menu = nil
end

-- Our title in the theme's window title format: centred, as the settings
-- window's is, between the left margin and what stands at the right.
local function placeTitle( title, left, right )
	local p = title:GetPlacementPlain()
	if type( p ) == "table" and (p.posX ~= left or p.highPosX ~= right) then
		p.posX, p.highPosX = left, right
		title:SetPlacementPlain( p )
	end
end

-- Change fields of a placement, keeping the first one seen to put it back.
-- `watch` = the poll looks at these fields again (shaped): the stock script
-- is known to lay some of its widgets out anew when the window opens.
local function setPlace( w, fields, watch )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	if watch then S.watch[ #S.watch + 1 ] = { w = w, fields = fields, name = watch } end
	if not S.touched[ w ] then
		S.touched[ w ] = true
		local orig = {}
		for k, v in pairs( p ) do orig[ k ] = v end
		S.saved[ #S.saved + 1 ] = { w = w, orig = orig }
	end
	local changed = false
	for k, v in pairs( fields ) do
		if p[ k ] ~= v then p[ k ], changed = v, true end
	end
	if changed then w:SetPlacementPlain( p ) end
end

local function origOf( w )
	for _, r in ipairs( S.saved ) do if r.w == w then return r.orig end end
	return w:GetPlacementPlain()
end

local function visibleLines( area )
	local n = 0
	for k = 1, LINES do
		local line = lineOf( area, k )
		if line and line:IsVisible() then n = n + 1 end
	end
	return n
end

-- The stock Tabs panel and its visible tabs, in order: { t = number, w = tab }.
local function visibleTabs( bagWin )
	local tabs = bagWin:GetChildUnchecked( "Tabs", false )
	local list = {}
	for t = 1, 8 do
		local tab = tabs and tabs:GetChildUnchecked( string.format( "Tab%02d", t ), false )
		if tab and tab:IsVisible() then list[ #list + 1 ] = { t = t, w = tab } end
	end
	return tabs, list
end

local function settingsKey( bagWin, lines )
	local c = settings.colors and settings.colors.bagFrameBg or {}
	local _, tabs = visibleTabs( bagWin )
	local strips = ""
	for _, name in ipairs( { "Overflow", "Bottom" } ) do
		local strip = bagWin:GetChildUnchecked( name, false )
		strips = strips .. ((strip and strip:IsVisible()) and "1" or "0")
	end
	local f, b = settings.colors and settings.colors.bagSlotBg or {}, settings.colors and settings.colors.bagSlotBorder or {}
	return table.concat( { lines, #tabs, strips, tostring( settings.bagsMoneyText ), tostring( settings.bagsMoneyFormat ),
		tostring( settings.bagsMoneyIcons ), tostring( settings.bagsSlotSkin ),
		tostring( f.r ), tostring( f.g ), tostring( f.b ), tostring( f.a ),
		tostring( b.r ), tostring( b.g ), tostring( b.b ), tostring( b.a ),
		settings.bagsWidth, settings.bagsSlotSize, settings.bagsSpacing,
		tostring( c.r ), tostring( c.g ), tostring( c.b ), tostring( c.a ) }, "|" )
end

-- A stock widget out of sight, and out of the cursor's way: faded out (which
-- alone leaves it clickable) and given no size.
local function fadeOut( w, noSize )
	if not S.faded[ w ] then S.faded[ w ] = true; w:SetFade( 0 ) end
	if noSize then setPlace( w, { sizeX = 0, sizeY = 0 } ) end
end

local function solid( c, lift )
	local function ch( v ) return math.min( 1, (v or 0) + lift ) end
	return { r = ch( c.r ), g = ch( c.g ), b = ch( c.b ), a = 1 }
end

-- What stands under the slots, placed: the stock tabs made small (they stay
-- the ones that switch the pocket) and the stock money. Returns the height
-- the two take. The stock strips that show at times - the full bag's
-- overflow, the row of the extra slots - follow the new margins.
local function placeFoot( bagWin, own )
	local tabs, list = visibleTabs( bagWin )
	local money = bagWin:GetChildUnchecked( "Money", false )
	local m0 = money and origOf( money ) or {}
	-- Our money line takes the stock one's place, and the stock one goes.
	local moneyH = own and MONEY_H or (money and (m0.sizeY or 0) or 0)
	local tabsW = #list * TAB_W
	local rowH = #list > 0 and TAB_H or 0
	local foot = PAD + rowH + (moneyH == 0 and 0 or (moneyH + 2)) + FOOT_GAP
	if tabs then
		setPlace( tabs, { alignX = ALIGN_LOW, posX = PAD, highPosX = 0, posY = PAD, highPosY = PAD,
			sizeX = tabsW, sizeY = TAB_H }, "Tabs" )
		for i, e in ipairs( list ) do
			setPlace( e.w, { posX = (i - 1) * TAB_W, posY = 0, sizeX = TAB_W, sizeY = TAB_H }, "Tab" .. e.t )
		end
	end
	local moneyY = PAD + rowH + (rowH > 0 and 2 or 0)
	if money and own then
		fadeOut( money, true )
	elseif money then
		setPlace( money, { alignX = ALIGN_HIGH, posX = PAD, highPosX = PAD, posY = moneyY, highPosY = moneyY } )
	end
	-- The stock strips that show at times - what did not fit into the bag, the
	-- row of the extra slots - stand between the slots and the money, and the
	-- slots make room for the ones that are shown (they must not lie over the
	-- lower rows).
	for _, name in ipairs( { "Overflow", "Bottom" } ) do
		local strip = bagWin:GetChildUnchecked( name, false )
		if strip then
			local fields = { posY = foot, highPosY = foot }
			if name == "Overflow" then fields.posX, fields.highPosX = PAD, PAD end
			setPlace( strip, fields )
			if strip:IsVisible() then foot = foot + (origOf( strip ).sizeY or 0) + 2 end
		end
	end
	skin.foot = { tabs = tabs, list = list, moneyY = moneyY }
	return foot
end

local function themeNow()
	return THEME[ settings.aceTheme ] or THEME.ElvUI
end

-- Whether our money line stands in the stock one's place: the setting, and
-- the template to make it of.
local function moneyWanted()
	if not settings.bagsMoneyText then return false end
	local bg = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	return bg ~= nil and bg:GetChildUnchecked( "BagsStockMoney" .. themeNow().suffix, false ) ~= nil
end

local function paintMoney()
	local line = skin.money
	if not line then return end
	local s = settings
	local icons = s.bagsMoneyIcons and true or false
	local parts = bagMoneyParts( avatar.GetMoney(), s.bagsMoneyFormat )
	local units = { L.BAGS_UNIT_GOLD, L.BAGS_UNIT_SILVER, L.BAGS_UNIT_COPPER }
	local text = bagFormatMoney( avatar.GetMoney(), s.bagsMoneyFormat, units )
	local key = (icons and "i" or "t") .. text
	if key == skin.moneyText then return end
	skin.moneyText = key
	local letters = line:GetChildUnchecked( "BagsStockMoneyText", false )
	local numTpl = line:GetChildUnchecked( "BagsStockMoneyNum", false )
	local coinTpl = line:GetChildUnchecked( "BagsStockCoin", false )
	-- Without the templates of the icons the letters stay.
	icons = icons and numTpl ~= nil and coinTpl ~= nil
	if letters then
		if not icons then letters:SetVal( "text", userMods.ToWString( text ) ) end
		letters:Show( not icons )
	end
	local shown = {}
	if icons then
		-- From the right edge: ... number, coin, gap, number, coin.
		local x = MONEY_W
		for i = #parts, 1, -1 do
			local part = parts[ i ]
			local c = skin.coins[ part.unit ]
			if not c then
				c = { num = overlay( line, numTpl:GetWidgetDesc(), 1 ), coin = overlay( line, coinTpl:GetWidgetDesc(), 1 ) }
				c.coin:SetBackgroundColor( COIN_TINT[ part.unit ] )
				skin.coins[ part.unit ] = c
			end
			-- The apostrophes between the digit groups are narrower than a digit.
			local digits = part.text
			local seps = select( 2, string.gsub( digits, "'", "" ) )
			local w = (#digits - seps) * DIGIT_W + seps * SEP_W + NUM_PAD
			local p = c.coin:GetPlacementPlain()
			p.posX = x - COIN_SIZE
			c.coin:SetPlacementPlain( p )
			p = c.num:GetPlacementPlain()
			p.posX, p.sizeX = x - COIN_SIZE - 1 - w, w
			c.num:SetPlacementPlain( p )
			c.num:SetVal( "text", userMods.ToWString( digits ) )
			x = x - COIN_SIZE - 1 - w - COIN_GAP
			shown[ part.unit ] = true
		end
	end
	for unit, c in pairs( skin.coins ) do
		local on = shown[ unit ] == true
		c.num:Show( on )
		c.coin:Show( on )
	end
end

-- The header, the close button, the sort button and the tabs in our look.
--   * The stock header is faded out and our title stands in the corner.
--   * Only the stock code can close the window or switch the pocket, so the
--     stock close button and the stock tabs stay and work under our faces of
--     them: solid panels that cover their art and take no input (and so have
--     no hover of their own).
--   * The sort is ours (bagSortSection: the open tab's section), so its
--     button is a real one of ours; the stock sort button and the arrow of
--     its menu are taken out, the stock lock stays beside ours.
local function dress( bagWin, bg, left )
	local c = settings.colors.bagFrameBg
	local theme = skin.theme or themeNow()
	local head = bagWin:GetChildUnchecked( "Header", false )
	if head then fadeOut( head ) end
	local tpl = bg:GetChildUnchecked( "BagsStockTitle" .. theme.suffix, false )
	if tpl and not skin.title then
		skin.title = overlay( bagWin, tpl:GetWidgetDesc(), 1 )
		skin.title:SetVal( "text", userMods.ToWString( L.BAGS_TITLE ) )
		skin.title:Show( true )
	end

	local close = bagWin:GetChildUnchecked( "Close", false )
	tpl = close and bg:GetChildUnchecked( "BagsStockClose" .. theme.suffix, false )
	if tpl then
		setPlace( close, { posX = CLOSE_PAD, highPosX = CLOSE_PAD, posY = CLOSE_Y, sizeX = CLOSE_SIZE, sizeY = CLOSE_SIZE }, "Close" )
		if not skin.cross then
			local pr = close:GetPriority()
			skin.cross = overlay( bagWin, tpl:GetWidgetDesc(), (type( pr ) == "number" and pr or 200) + 1 )
			skin.cross:Show( true )
		end
		-- Solid: the stock cross under it must not show through.
		skin.cross:SetBackgroundColor( solid( c, 0 ) )
	end

	-- From the cross leftwards: the button of the sort's options, the sort
	-- button, the stock lock.
	local edge = CLOSE_PAD + CLOSE_SIZE + ROW_GAP
	tpl = bg:GetChildUnchecked( "BagsStockSortOpt" .. theme.suffix, false )
	if tpl and not skin.sortOpt then
		skin.sortOpt = overlay( bagWin, tpl:GetWidgetDesc(), 50 )
		skin.sortOpt:SetBackgroundColor( PICK_ONLY )
		skin.sortOpt:Show( true )
	end
	if skin.sortOpt then edge = edge + OPT_W + 2 end
	tpl = bg:GetChildUnchecked( "BagsStockSortBtn" .. theme.suffix, false )
	if tpl and not skin.sortBtn then
		skin.sortBtn = overlay( bagWin, tpl:GetWidgetDesc(), 50 )
		skin.sortBtn:SetBackgroundColor( PICK_ONLY )
		local cap = skin.sortBtn:GetChildUnchecked( "Caption", false )
		if cap then cap:SetVal( "text", userMods.ToWString( L.BAGS_SORT ) ) end
		skin.sortBtn:Show( true )
	end
	if skin.sortBtn then
		local p = skin.sortBtn:GetPlacementPlain()
		if type( p ) == "table" and p.highPosX ~= edge then
			p.posX, p.highPosX = edge, edge
			skin.sortBtn:SetPlacementPlain( p )
		end
	end
	local taken = edge + (skin.sortBtn and SORT_W + ROW_GAP or 0)
	local row = bagWin:GetChildUnchecked( "Buttons", false )
	if row then
		local at = taken
		taken = taken + ICON_W + ROW_GAP
		setPlace( row, { alignX = ALIGN_HIGH, posX = at, highPosX = at, posY = CLOSE_Y - 2, sizeX = ICON_W }, "Buttons" )
		if skin.sortBtn then
			for _, name in ipairs( { "Sort", "DropDown" } ) do
				local w = row:GetChildUnchecked( name, false )
				if w then fadeOut( w, true ) end
			end
		end
	end

	if skin.title then placeTitle( skin.title, left, taken ) end

	tpl = bg:GetChildUnchecked( "BagsStockSearchLabel" .. theme.suffix, false )
	if tpl and not skin.label then
		skin.label = overlay( bagWin, tpl:GetWidgetDesc(), 1 )
		skin.label:SetVal( "text", userMods.ToWString( L.BAGS_SEARCH ) )
	end
	if skin.label then skin.label:Show( skin.search and true or false ) end

	local foot = skin.foot
	tpl = bg:GetChildUnchecked( "BagsStockMoney" .. theme.suffix, false )
	if tpl and skin.moneyOwn and foot then
		if not skin.money then
			skin.money = overlay( bagWin, tpl:GetWidgetDesc(), 1 )
			skin.money:Show( true )
		end
		local p = skin.money:GetPlacementPlain()
		if type( p ) == "table" and p.posY ~= foot.moneyY then
			p.posY, p.highPosY = foot.moneyY, foot.moneyY
			skin.money:SetPlacementPlain( p )
		end
		paintMoney()
	end

	-- The tabs: a face per visible stock tab, named after its pocket.
	tpl = bg:GetChildUnchecked( "BagsStockTab" .. theme.suffix, false )
	if not tpl or not foot or not foot.tabs then return end
	local names = {}
	for _, sec in ipairs( bagReadSections( ITEM_CONT_INVENTORY ) ) do names[ sec.pocket + 2 ] = sec.title end
	local seen = {}
	for i, e in ipairs( foot.list ) do
		local f = skin.tabs[ e.t ]
		if not f then
			local face = overlay( foot.tabs, tpl:GetWidgetDesc(), 10 )
			f = { face = face, text = face:GetChildUnchecked( "Caption", false ),
				badge = face:GetChildUnchecked( "TabCount", false ) }
			skin.tabs[ e.t ] = f
		end
		f.stock = e.w
		fadeOut( e.w, false )
		seen[ e.t ] = true
		local p = f.face:GetPlacementPlain()
		if type( p ) == "table" and p.posX ~= (i - 1) * TAB_W then p.posX = (i - 1) * TAB_W; f.face:SetPlacementPlain( p ) end
		if f.text then f.text:SetVal( "text", names[ e.t ] or userMods.ToWString( L.BAGS_TITLE ) ) end
		f.face:Show( true )
		f.sel = nil
	end
	for t, f in pairs( skin.tabs ) do
		if not seen[ t ] then f.face:Show( false ) end
	end
end

-- The native tab button renders the stock new-item count. Read its visible
-- text so the themed face can show that count inside the shorter tab.
local function stockTabCount( tab )
	---@type ValuedText|WString|nil
	local value = tab:GetValuedText()
	if not value then return "" end
	local text
	if apitype( value ) == "WString" then
		---@cast value WString
		text = value
	else
		---@cast value ValuedText
		text = value:ToWString()
	end
	local plain = userMods.FromWString( text )
	return plain and plain:match( "^%s*([1-9]%d*)%s*$" ) or ""
end

local function paintTabCount( f, valid )
	if not f.badge then return end
	local count = valid and stockTabCount( f.stock ) or ""
	if f.count == count then return end
	f.count = count
	if f.text then f.text:SetPlacementPlain( { highPosX = count ~= "" and TAB_COUNT_MARGIN or 0 } ) end
	if count ~= "" then f.badge:SetVal( "text", userMods.ToWString( count ) ) end
	f.badge:Show( count ~= "" )
end

-- Match the stock tab's selection and unread count.
local function paintTabs()
	local theme = skin.theme or themeNow()
	for _, f in pairs( skin.tabs ) do
		local valid = f.stock:IsValid() and f.face:IsVisible()
		local sel = valid and f.stock:GetVariant() == 1
		if f.sel ~= sel then
			f.sel = sel
			f.face:SetBackgroundColor( sel and theme.tabOn or theme.tabOff )
		end
		paintTabCount( f, valid )
	end
end

local function apply( bagWin, area, lines )
	local size, spacing = settings.bagsSlotSize, settings.bagsSpacing
	skin.watch = {}
	local left, right, top = PAD, PAD, HEAD_H + ROW_H
	skin.moneyOwn = moneyWanted()
	skin.theme = themeNow()
	skin.slotSkin = settings.bagsSlotSkin and true or false
	local cells = {}
	local bottom = placeFoot( bagWin, skin.moneyOwn )
	local lay = bagStockLayout( { width = settings.bagsWidth - left - right, size = size, spacing = spacing,
		lines = lines, perLine = PER_LINE } )
	for k = 1, LINES do
		local line = lineOf( area, k )
		local at = lay.line[ k ]
		if line and at then
			setPlace( line, { posX = at.col * lay.lineW, highPosX = (lay.across - 1 - at.col) * lay.lineW,
				posY = at.row * lay.step, sizeY = size } )
		end
		for j = 1, PER_LINE do
			local cell = line and line:GetChildUnchecked( string.format( "Item%02d", j ), false )
			if cell then
				setPlace( cell, { posX = (j - 1) * lay.step, posY = 0, sizeX = size, sizeY = size } )
				if k == 1 and j == 2 then skin.guard = { w = cell, posX = lay.step, sizeX = size } end
				cells[ #cells + 1 ] = { n = (k - 1) * PER_LINE + j, w = cell }
			end
		end
	end
	-- The window takes its size from Area and the margins around it (its own
	-- sizeX / sizeY were accepted and changed nothing, in game 2026-10-09 -
	-- 338 x 863 is exactly Area's 294 x 678 plus the margins). So Area gets
	-- the grid's size; the window's own is set too, for a client that reads it.
	-- The stock script gives the slot area its own bottom margin back when the
	-- window opens. Commit its size and margins in the same placement.
	local margins = { posX = left, posY = top, highPosX = right, highPosY = bottom }
	local placement = { sizeX = lay.width, sizeY = lay.height }
	for k, v in pairs( margins ) do placement[ k ] = v end
	setPlace( area, placement )
	skin.watch[ #skin.watch + 1 ] = { w = area, fields = margins, name = "Area" }
	skin.area, skin.areaSize = area, { sizeX = lay.width, sizeY = lay.height }
	-- Better still, the window stops asking Area: with a size of its own Area
	-- (stretched inside it) follows the window, and the stock height a tab
	-- switch gives Area back means nothing - no jump to put right. Client 18.0
	-- refuses any sizing change from a script ("Change placementX.sizing is
	-- prohibited", an error per call), so only the size is set and the
	-- resource's sizing is read back; while it is not our own, Area stays watched.
	local windowSize = { sizeX = left + lay.width + right, sizeY = top + lay.height + bottom }
	setPlace( bagWin, windowSize )
	skin.window, skin.windowSize = bagWin, windowSize
	local back = bagWin:GetPlacementPlain()
	skin.ownSize = type( back ) == "table" and back.sizingX == SIZING_OWN and back.sizingY == SIZING_OWN

	local width = left + lay.width + right
	-- The search box has the line under the header to itself, after its label.
	skin.search = bagsSearchMove ~= nil
		and bagsSearchMove( width >= left + LABEL_W + SEARCH_W + right and bagWin or nil, left + LABEL_W, HEAD_H )
	if not skin.search and skin.query ~= "" then bagSetSearch( "" ) end

	-- The frame art out, our background in - last: these two are the calls
	-- nobody has tried on this window.
	local art = bagWin:GetChildUnchecked( "BagFrame", false )
	if art and not skin.art then skin.art = art; art:Show( false ) end
	local bg = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	if bg then
		if not skin.bg then
			skin.bg = bg
			-- Under everything in the window: the higher priority draws on top,
			-- and with 0 ours lay over the slots (in game, 2026-10-09).
			local low = 0
			for _, c in ipairs( bagWin:GetNamedChildren() or {} ) do
				local pr = c:GetPriority()
				if type( pr ) == "number" and pr < low then low = pr end
			end
			bagWin:AddChild( bg )
			bg:SetPriority( low - 1 )
		end
		bg:SetBackgroundColor( settings.colors.bagFrameBg )
		bg:Show( true )
		dress( bagWin, bg, left )
		-- Our background and rim under every slot (bagsSlotSkin). The stock
		-- slot is left as it is: neither a slot nor a line of slots has a back
		-- layer to tint away (SetBackgroundColor on them throws - in game,
		-- 2026-10-11), and with ours under it the slot looks right as it is.
		if skin.slotSkin then
			for _, e in ipairs( cells ) do slotBack( skin.cells, e.n, e.w, bg ) end
		end
	end
	skin.applies = skin.applies + 1
end

-- Marks on the stock slots -----------------------------------------------

local function onInventory()
	skin.dirty, bank.dirty = true, true
end

-- The section of the inventory the stock window shows now, or nil.
local function openSection( bagWin )
	local tabs = bagWin:GetChildUnchecked( "Tabs", false )
	if not tabs then return nil end
	local open
	for t = 1, 8 do
		local tab = tabs:GetChildUnchecked( string.format( "Tab%02d", t ), false )
		if tab and tab:IsVisible() and tab:GetVariant() == 1 then open = t; break end
	end
	if not open then return nil end
	for _, sec in ipairs( bagReadSections( ITEM_CONT_INVENTORY ) ) do
		if sec.pocket == open - 2 then return sec, open end
	end
	return nil
end

-- The rim template rides in our background (BagsStockBg), nil without it.
local function rimDesc()
	if skin.rimDesc == nil then
		local host = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
		local tpl = host and host:GetChildUnchecked( "BagSlotRim", false )
		skin.rimDesc = tpl and tpl:GetWidgetDesc() or false
	end
	return skin.rimDesc or nil
end

local function tempText( left )
	return bagFormatCooldown( left, { L.BAGS_CD_MIN, L.BAGS_CD_HOUR, L.BAGS_CD_DAY } )
end

-- The time a temporary item has left, in the top left corner of a marked
-- cell: a dark plate as wide as the text, the text bright on it.
local function markText( m, text )
	if text and m.text ~= text then
		m.tempText:SetVal( "text", userMods.ToWString( text ) )
		local w = bagTempWidth( text )
		if m.tempW ~= w then
			m.tempW = w
			local p = m.temp:GetPlacementPlain()
			if type( p ) == "table" then
				p.sizeX = w
				m.temp:SetPlacementPlain( p )
			end
		end
	end
	if (m.text ~= nil) ~= (text ~= nil) then m.temp:Show( text ~= nil ) end
	m.text = text
end

-- text: the time a temporary item has left, nil = none; dim: the search
-- shade; class: the quality (a PALETTE_ITEM_QUALITY name) of the rim, nil =
-- no rim; pct: the text of the bottom left corner (the item's quality in per
-- cent), nil = none. The item's level is not written: the stock slot shows it.
local function markCell( n, cell, text, dim, class, pct, descs )
	local m = S.marks[ n ]
	if not m then
		if not text and not dim and not class and not pct then return end
		m = { text = nil, dim = false, class = nil }
		S.marks[ n ] = m
	end
	if m.text ~= text then
		if text and not m.temp then
			m.temp = overlay( cell, descs.temp, PRIO_LEVEL )
			m.temp:SetBackgroundColor( COLOR_TEMP )
			m.tempText = m.temp:GetChildUnchecked( "BagSlotTempText", false )
		end
		if m.temp then markText( m, text ) end
	end
	if m.pctText ~= pct then
		if pct and not m.pct then
			-- The level's template, at the bottom of the slot.
			m.pct = overlay( cell, descs.level, PRIO_LEVEL )
			local p = m.pct:GetPlacementPlain()
			if type( p ) == "table" then
				p.alignY, p.posY, p.highPosY = ALIGN_HIGH_Y, 1, 1
				m.pct:SetPlacementPlain( p )
			end
			m.pct:SetClassVal( "color", "ColorWhite" )
		end
		if pct then m.pct:SetVal( "text", userMods.ToWString( pct ) ) end
		if (m.pctText ~= nil) ~= (pct ~= nil) then m.pct:Show( pct ~= nil ) end
		m.pctText = pct
	end
	if m.class ~= class then
		local desc = class and not m.rim and rimDesc()
		if desc then
			m.rim = overlay( cell, desc, PRIO_RIM )
			m.sides = {}
			for i, name in ipairs( RIM_SIDES ) do m.sides[ i ] = m.rim:GetChildUnchecked( name, false ) end
		end
		if m.rim then
			if class then
				for _, side in ipairs( m.sides ) do side:SetBackgroundColor( PALETTE_ITEM_QUALITY[ class ] ) end
			end
			if (m.class ~= nil) ~= (class ~= nil) then m.rim:Show( class ~= nil ) end
			m.class = class
		end
	end
	if m.dim ~= dim then
		if dim and not m.shade then
			m.shade = overlay( cell, descs.shade, PRIO_SHADE )
			m.shade:SetBackgroundColor( COLOR_SHADE )
		end
		m.shade:Show( dim )
		m.dim = dim
	end
end

-- The marks of one stock slot by the item in it (nil = an empty slot).
local function markItem( n, cell, id, query, now, descs )
	local s = settings
	local text, dim, class, pct = nil, false, nil, nil
	if id then
		local mark = bagReadMark( id, query ~= "" )
		if mark.tempLeft and s.bagsTempTime then
			text = tempText( mark.tempLeft )
			S.temps[ n ] = now + mark.tempLeft
		end
		dim = query ~= "" and not bagMatch( query, mark.name )
		if s.bagsQualityPercent then pct = mark.budget end
		-- A shaded slot goes without its rim: a bright rim reads as a match.
		if s.bagsQualityColors and mark.quality and not dim then
			class = bagQualityClass( mark.quality )
			if class and not PALETTE_ITEM_QUALITY[ class ] then class = nil end
		end
	end
	markCell( n, cell, text, dim, class, pct, descs )
end

-- What the marks are painted of, besides the items.
local function marksKeyOf( tab )
	local s = settings
	return table.concat( { tostring( tab ), skin.query, tostring( s.bagsQualityColors ),
		tostring( s.bagsTempTime ), tostring( s.bagsQualityPercent ) }, "|" )
end

local function refreshMarks( bagWin, area )
	local descs = bagsOverlayDescs and bagsOverlayDescs()
	if not descs then return end
	local sec, tab = openSection( bagWin )
	local key = marksKeyOf( tab )
	if key == skin.marksKey and not skin.dirty then return end
	skin.marksKey, skin.dirty = key, false
	skin.refreshes = skin.refreshes + 1
	local items = sec and containerLib.GetItems( ITEM_CONT_INVENTORY ) or {}
	local query = skin.query
	local now = common.GetAbsTimeMs() or 0
	skin.temps, skin.tempAt = {}, now + TEMP_TICK_MS
	for k = 1, LINES do
		local line = lineOf( area, k )
		for j = 1, PER_LINE do
			local n = (k - 1) * PER_LINE + j
			local cell = line and line:GetChildUnchecked( string.format( "Item%02d", j ), false )
			local id = sec and n <= sec.size and items[ sec.first + n - 1 ] or nil
			if cell then markItem( n, cell, id, query, now, descs ) end
		end
	end
end

-- Once a second: the times left are rewritten from what the last read
-- remembered, with no engine call; an item that ran out asks for a new read.
local function tickTemps()
	if not next( skin.temps ) and not next( bank.temps ) then return end
	local now = common.GetAbsTimeMs() or 0
	if now < skin.tempAt then return end
	skin.tempAt = now + TEMP_TICK_MS
	for _, st in ipairs( { skin, bank } ) do
		for n, till in pairs( st.temps ) do
			local m, left = st.marks[ n ], till - now
			if left <= 0 then
				st.dirty = true
			elseif m and m.temp and m.text then
				local text = tempText( left )
				if text ~= m.text then markText( m, text ) end
			end
		end
	end
end

local function dropMarks( st )
	for _, m in pairs( st.marks ) do
		if m.temp and m.temp:IsValid() then m.temp:DestroyWidget() end
		if m.shade and m.shade:IsValid() then m.shade:DestroyWidget() end
		if m.rim and m.rim:IsValid() then m.rim:DestroyWidget() end
		if m.pct and m.pct:IsValid() then m.pct:DestroyWidget() end
	end
	st.marks, st.marksKey, st.dirty, st.temps = {}, nil, true, {}
end

-- The search box asks (through bagSetSearch, Bags.lua).
function bagsStockQuery( text )
	skin.query = text or ""
end

local function restore()
	dropMarks( skin )
	if bagsSearchMove then bagsSearchMove( nil ) end
	skin.search = false
	if skin.query ~= "" then bagSetSearch( "" ) end
	for _, r in ipairs( skin.saved ) do
		if r.w:IsValid() then r.w:SetPlacementPlain( r.orig ) end
	end
	skin.saved, skin.touched, skin.guard, skin.key = {}, {}, nil, nil
	skin.area, skin.areaSize, skin.window, skin.windowSize = nil, nil, nil, nil
	if skin.art and skin.art:IsValid() then skin.art:Show( true ) end
	skin.art = nil
	for w in pairs( skin.faded ) do
		if w:IsValid() then w:SetFade( 1 ) end
	end
	skin.faded, skin.foot = {}, nil
	for _, f in pairs( skin.tabs ) do
		if f.face:IsValid() then f.face:DestroyWidget() end
	end
	skin.tabs = {}
	skin.moneyOwn, skin.moneyText, skin.coins, skin.theme, skin.slotSkin = nil, nil, {}, nil, nil
	dropCells( skin.cells )
	skin.cells = {}
	closeMenu( skin )
	for _, name in ipairs( { "sortBtn", "sortOpt", "label", "money" } ) do
		if skin[ name ] and skin[ name ]:IsValid() then skin[ name ]:DestroyWidget() end
		skin[ name ] = nil
	end
	if skin.title and skin.title:IsValid() then skin.title:DestroyWidget() end
	if skin.cross and skin.cross:IsValid() then skin.cross:DestroyWidget() end
	skin.title, skin.cross = nil, nil
	if skin.bg then
		skin.bg:Show( false )
		mainForm:AddChild( skin.bg )
		skin.bg = nil
	end
end

-- True when the window stands as we shaped it: the settings it was made of
-- and the two things the stock script is known to touch - a slot, and (while
-- the window is sized by it) the size of the slot area, which a tab switch
-- puts back (in game, 2026-10-09).
local function shaped( area, key )
	local g = skin.guard
	if key ~= skin.key or not g or not g.w:IsValid() then return true, false end
	local p, pa = g.w:GetPlacementPlain(), area:GetPlacementPlain()
	local slotOurs = type( p ) == "table" and p.posX == g.posX and p.sizeX == g.sizeX
	local size = skin.areaSize
	local areaOurs = skin.ownSize or (type( pa ) == "table" and pa.sizeX == size.sizeX and pa.sizeY == size.sizeY)
	local moved = false
	for _, e in ipairs( skin.watch ) do
		local q = e.w:IsValid() and e.w:GetPlacementPlain()
		if type( q ) == "table" then
			for k, v in pairs( e.fields ) do
				if q[ k ] ~= v then moved = true; break end
			end
		end
		if moved then break end
	end
	if slotOurs and areaOurs and not moved then return false, false end
	skin.resets = skin.resets + 1
	return true, true
end

-- The Deposit ---------------------------------------------------------------

local function stockBank()
	local form = common.GetAddonMainForm( BANK_ADDON )
	return form and form:GetChildUnchecked( "MainPanel", false ), form
end

-- The plates of the bank's slots that are shown, in order: { k = number, w }.
local function bankPlates( inner )
	local list = {}
	for k = 1, 40 do
		local plate = inner:GetChildUnchecked( string.format( "SlotsPlate%02d", k ), false )
		if not plate then break end
		if plate:IsVisible() then list[ #list + 1 ] = { k = k, w = plate } end
	end
	return list
end

local function bankInner( win )
	local box = win:GetChildUnchecked( "DepositeBoxContainer", false )
	local border = box and box:GetChildUnchecked( "__Border", false )
	local content = border and border:GetChildUnchecked( "__Content", false )
	local inner = content and content:GetChildUnchecked( "DepositeBoxContentInner", false )
	return inner, content, border, box
end

local function bankKey( plates )
	local c = settings.colors and settings.colors.bagFrameBg or {}
	local f, b = settings.colors and settings.colors.bagSlotBg or {}, settings.colors and settings.colors.bagSlotBorder or {}
	return table.concat( { #plates, tostring( b.r ), tostring( b.g ), tostring( b.b ), tostring( b.a ), settings.bankWidth, settings.bankSlotSize, settings.bankSpacing,
		tostring( settings.aceTheme ), tostring( c.r ), tostring( c.g ), tostring( c.b ), tostring( c.a ),
		tostring( f.r ), tostring( f.g ), tostring( f.b ), tostring( f.a ) }, "|" )
end

-- The Deposit in the shape of the bag: our margins and background, the slots
-- in our size - a plate of twelve stays six across and two down, the plates
-- stand as many across as the width allows, and the list is as tall as all of
-- them, so nothing is left to scroll. Our title, our sort button (the sort is
-- ours: Bags.lua) over the stock one, the stock corner cross under our face
-- of it.
local function applyBank( win, form )
	local inner, content, border, box = bankInner( win )
	if not inner then return end
	bank.watch = {}
	local size, gap = settings.bankSlotSize, settings.bankSpacing
	local step = size + gap
	local plates = bankPlates( inner )
	local plateW, plateH = BANK_COLS * step, BANK_ROWS * step
	local across = math.max( 1, math.min( #plates, math.floor( (settings.bankWidth - 2 * PAD + gap) / plateW ) ) )
	local rows = math.ceil( #plates / across )
	local gridW, gridH = across * plateW - gap, math.max( rows, 1 ) * plateH - gap
	bank.guard = nil
	local slots = {}
	for i, e in ipairs( plates ) do
		-- The alignment is set too: the stock hangs the second row of a plate
		-- on its bottom edge, and that row lay over the first (in game).
		setPlace( e.w, { alignX = ALIGN_LOW, alignY = ALIGN_LOW, highPosX = 0, highPosY = 0,
			posX = ((i - 1) % across) * plateW, posY = math.floor( (i - 1) / across ) * plateH,
			sizeX = plateW, sizeY = plateH } )
		for j = 1, BANK_PER_PLATE do
			local slot = e.w:GetChildUnchecked( string.format( "Slot%02d", j ), false )
			if slot then
				setPlace( slot, { alignX = ALIGN_LOW, alignY = ALIGN_LOW, highPosX = 0, highPosY = 0,
					posX = ((j - 1) % BANK_COLS) * step, posY = math.floor( (j - 1) / BANK_COLS ) * step,
					sizeX = size, sizeY = size } )
				if i == 1 and j == 2 then bank.guard = { w = slot, posX = step, sizeX = size } end
				slots[ #slots + 1 ] = { n = (e.k - 1) * BANK_PER_PLATE + j, w = slot }
			end
		end
	end
	local top = BANK_SORT.y + BANK_SORT.h + 4
	local width, height = PAD + gridW + PAD, top + gridH + PAD
	setPlace( inner, { sizeX = gridW, sizeY = gridH } )
	setPlace( content, { sizeY = gridH }, "Content" )
	setPlace( border, { highPosX = 0 } )
	setPlace( box, { posX = PAD, posY = top, sizeX = gridW, sizeY = gridH }, "Box" )
	local bar = box:GetChildUnchecked( "__ScrollBar", false )
	if bar then fadeOut( bar, true ) end
	-- The window is stretched across its form, and the form is the size of the
	-- stock window: both take ours.
	local fp = form:GetPlacementPlain()
	if type( fp ) == "table" and (fp.sizeX or 0) > 0 and (fp.sizeX or 0) < 1500 then
		setPlace( form, { sizeX = width, sizeY = math.max( height, 1 ) } )
	end
	setPlace( win, { sizeY = height }, "Window" )

	local theme = themeNow()
	bank.theme = theme
	local c = settings.colors.bagFrameBg
	local host = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	if not host then bank.applies = bank.applies + 1; return end
	local tpl = host:GetChildUnchecked( "BagsStockBankBg", false )
	if tpl and not bank.bg then
		local low = 0
		for _, k in ipairs( win:GetNamedChildren() or {} ) do
			local pr = k:GetPriority()
			if type( pr ) == "number" and pr < low then low = pr end
		end
		bank.bg = overlay( win, tpl:GetWidgetDesc(), low - 1 )
		bank.bg:Show( true )
	end
	if bank.bg then bank.bg:SetBackgroundColor( c ) end
	-- A background of ours under every slot: with the plates' art gone an
	-- empty slot was hard to see (in game).
	for _, e in ipairs( slots ) do slotBack( bank.cells, e.n, e.w, host ) end
	-- The window is dragged by a handle of ours: in our shape the stock way
	-- of dragging it stopped working (in game; why is not known).
	tpl = host:GetChildUnchecked( "BagsStockDrag", false )
	if tpl and not bank.drag and DnD and DnD.Init then
		bank.drag = overlay( win, tpl:GetWidgetDesc(), 2 )
		-- The whole header but the cross: the sort button stands under it.
		local p = bank.drag:GetPlacementPlain()
		if type( p ) == "table" then
			p.highPosX = CLOSE_PAD + CLOSE_SIZE + ROW_GAP
			bank.drag:SetPlacementPlain( p )
		end
		bank.drag:SetBackgroundColor( { r = 0, g = 0, b = 0, a = 0 } )
		bank.drag:Show( true )
		DnD.Init( form, bank.drag, false, false )
	end

	local head = win:GetChildUnchecked( "HeaderText", false )
	if head then fadeOut( head ) end
	tpl = host:GetChildUnchecked( "BagsStockTitle" .. theme.suffix, false )
	if tpl and not bank.title then
		bank.title = overlay( win, tpl:GetWidgetDesc(), 1 )
		bank.title:SetVal( "text", userMods.ToWString( L.BANK_TITLE ) )
		bank.title:Show( true )
	end
	if bank.title then placeTitle( bank.title, PAD, CLOSE_PAD + CLOSE_SIZE + ROW_GAP ) end
	-- The text button at the bottom goes: Esc and the cross close the window.
	local closeText = win:GetChildUnchecked( "ButtonClose", false )
	if closeText then fadeOut( closeText, true ) end
	-- The corner with the cross: made the size of our cross, under our face.
	local corner = win:GetChildUnchecked( "GoldenCorner", false )
	tpl = corner and host:GetChildUnchecked( "BagsStockClose" .. theme.suffix, false )
	if tpl then
		setPlace( corner, { posX = CLOSE_PAD, highPosX = CLOSE_PAD, posY = CLOSE_Y, sizeX = CLOSE_SIZE, sizeY = CLOSE_SIZE }, "Corner" )
		local cross = corner:GetChildUnchecked( "CornerCross", false )
		if cross then setPlace( cross, { posX = 0, highPosX = 0, posY = 0, sizeX = CLOSE_SIZE, sizeY = CLOSE_SIZE } ) end
		if not bank.cross then
			local pr = corner:GetPriority()
			bank.cross = overlay( win, tpl:GetWidgetDesc(), (type( pr ) == "number" and pr or 200) + 1 )
			bank.cross:Show( true )
		end
		bank.cross:SetBackgroundColor( solid( c, 0 ) )
	end
	tpl = host:GetChildUnchecked( "BagsStockSortBtn" .. theme.suffix, false )
	if tpl and not bank.sortBtn then
		bank.sortBtn = overlay( win, tpl:GetWidgetDesc(), 50 )
		-- Solid here: it must cover the stock sort button under it.
		bank.sortBtn:SetBackgroundColor( solid( c, 0 ) )
		local cap = bank.sortBtn:GetChildUnchecked( "Caption", false )
		if cap then cap:SetVal( "text", userMods.ToWString( L.BAGS_SORT ) ) end
		bank.sortBtn:Show( true )
	end
	if bank.sortBtn then
		-- Over the stock sort button, whatever the window's width.
		local p = bank.sortBtn:GetPlacementPlain()
		if type( p ) == "table" then
			p.alignX, p.highPosX = ALIGN_LOW, 0
			p.posX, p.posY = math.floor( width / 2 ) - BANK_SORT.left - 1, BANK_SORT.y - 1
			p.sizeX, p.sizeY = BANK_SORT.w + 2, BANK_SORT.h + 2
			bank.sortBtn:SetPlacementPlain( p )
		end
	end
	-- The button of the sort's options, right of it.
	tpl = host:GetChildUnchecked( "BagsStockSortOpt" .. theme.suffix, false )
	if tpl and not bank.sortOpt then
		bank.sortOpt = overlay( win, tpl:GetWidgetDesc(), 50 )
		bank.sortOpt:SetBackgroundColor( PICK_ONLY )
		bank.sortOpt:Show( true )
	end
	if bank.sortOpt then
		local p = bank.sortOpt:GetPlacementPlain()
		if type( p ) == "table" then
			p.alignX, p.highPosX = ALIGN_LOW, 0
			p.posX = math.floor( width / 2 ) - BANK_SORT.left + BANK_SORT.w + 4
			p.posY = BANK_SORT.y + math.floor( (BANK_SORT.h - OPT_W) / 2 )
			bank.sortOpt:SetPlacementPlain( p )
		end
	end
	bank.applies = bank.applies + 1
	-- Last, and once: the window's and the plates' own art is their back
	-- layer, which has no widget to hide - it is tinted away. Whether a stock
	-- widget takes the tint is not known; the flag is set first, so a refusal
	-- costs one poll.
	if not bank.tinted then
		bank.tinted = true
		local clear = { r = 1, g = 1, b = 1, a = 0 }
		win:SetBackgroundColor( clear )
		for _, e in ipairs( plates ) do e.w:SetBackgroundColor( clear ) end
	end
end

local function restoreBank()
	if not bank.shaped then return end
	bank.shaped = false
	closeMenu( bank )
	dropMarks( bank )
	for _, r in ipairs( bank.saved ) do
		if r.w:IsValid() then r.w:SetPlacementPlain( r.orig ) end
	end
	bank.saved, bank.touched, bank.watch, bank.guard, bank.key = {}, {}, {}, nil, nil
	for w in pairs( bank.faded ) do
		if w:IsValid() then w:SetFade( 1 ) end
	end
	bank.faded = {}
	if bank.drag and DnD and DnD.Remove then DnD.Remove( bank.drag ) end
	dropCells( bank.cells )
	bank.cells = {}
	for _, name in ipairs( { "bg", "title", "cross", "sortBtn", "sortOpt", "drag" } ) do
		if bank[ name ] and bank[ name ]:IsValid() then bank[ name ]:DestroyWidget() end
		bank[ name ] = nil
	end
	if bank.tinted then
		bank.tinted = false
		local win = stockBank()
		local inner = win and bankInner( win )
		if win then
			local plain = { r = 1, g = 1, b = 1, a = 1 }
			win:SetBackgroundColor( plain )
			for _, e in ipairs( inner and bankPlates( inner ) or {} ) do e.w:SetBackgroundColor( plain ) end
		end
	end
end

-- The marks on the bank's slots: the same as on the bag's, by the same
-- settings and the bag's search text. Slot of a cell = (plate - 1) * 12 +
-- (its number - 1) - by the order of the names, not seen in game. The bank is
-- read only while it is open: a getter of a closed one logs an error.
local function refreshBankMarks( inner )
	local descs = bagsOverlayDescs and bagsOverlayDescs()
	if not descs or not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then return end
	local key = marksKeyOf( "bank" )
	if key == bank.marksKey and not bank.dirty then return end
	bank.marksKey, bank.dirty = key, false
	local items = containerLib.GetItems( ITEM_CONT_DEPOSITE ) or {}
	local now = common.GetAbsTimeMs() or 0
	bank.temps = {}
	for _, e in ipairs( bankPlates( inner ) ) do
		for j = 1, BANK_PER_PLATE do
			local cell = e.w:GetChildUnchecked( string.format( "Slot%02d", j ), false )
			local n = (e.k - 1) * BANK_PER_PLATE + j
			if cell then markItem( n, cell, items[ n - 1 ], skin.query, now, descs ) end
		end
	end
end

local function bankMoved()
	local g = bank.guard
	if not g or not g.w:IsValid() then return true end
	local p = g.w:GetPlacementPlain()
	if type( p ) ~= "table" or p.posX ~= g.posX or p.sizeX ~= g.sizeX then return true end
	for _, e in ipairs( bank.watch ) do
		local q = e.w:IsValid() and e.w:GetPlacementPlain()
		if type( q ) == "table" then
			for k, v in pairs( e.fields ) do
				if q[ k ] ~= v then return true end
			end
		end
	end
	return false
end

local function pollBank()
	S = bank
	if not settings.bagsStockBank then restoreBank(); return end
	local win, form = stockBank()
	local inner = win and win:IsVisible() and bankInner( win )
	if not win or not inner then
		bank.wasOpen = false
		closeMenu( bank )
		return
	end
	-- Opened: laid out anew, as the bag is. Another theme: start over.
	if not bank.wasOpen then bank.key = nil end
	bank.wasOpen = true
	if bank.theme ~= nil and bank.theme ~= themeNow() then restoreBank() end
	local key = bankKey( bankPlates( inner ) )
	if key ~= bank.key then
		bank.key, bank.shaped = key, true
		applyBank( win, form )
	elseif bankMoved() then
		bank.resets = bank.resets + 1
		applyBank( win, form )
	end
	refreshBankMarks( inner )
end

local function finishStockResize( widget, size )
	if not widget:HasActiveEffects( ET_RESIZE ) then return end
	widget:FinishResizeEffect( false, false )
	-- The effect may already have changed the dimensions before this frame.
	local place = size and widget:GetPlacementPlain()
	if type( place ) == "table" and (place.sizeX ~= size.sizeX or place.sizeY ~= size.sizeY) then
		widget:SetPlacementPlain( size )
	end
end

-- A tab can start the native resize even when both pockets have the same size.
local function onBagFrame()
	local bagWin, area = skin.window, skin.area
	if not bagWin or not bagWin:IsValid() or not bagWin:IsVisible() then return end
	if area and area:IsValid() then finishStockResize( area, skin.areaSize ) end
	finishStockResize( bagWin, skin.windowSize )
end

local function pollBag( gen )
	if gen ~= skin.gen then return end
	S = skin
	local bagWin = stockBag()
	local area = bagWin and bagWin:IsVisible() and bagWin:GetChildUnchecked( "Area", false )
	-- Pick up openings promptly; keep the usual refresh rate while open.
	E.Bags:Delay( area and POLL_MS or OPEN_POLL_MS, pollBag, gen )
	if not bagWin or not area then
		-- Closed: the search box must not keep the keyboard, the sort's
		-- options go with the window.
		if skin.wasOpen then
			AceTimer:UnregisterFrameCallback( onBagFrame )
			if bagsSearchBlur then bagsSearchBlur() end
		end
		closeMenu( skin )
		skin.wasOpen = false
		return
	end
	if not skin.wasOpen then AceTimer:RegisterFrameCallback( onBagFrame ) end
	skin.wasOpen = true
	-- WidgetSafe implements ResourceId:IsEqual in the client.
	---@cast area +ResourceId
	---@cast bagWin +ResourceId
	local sameArea = skin.area and skin.area:IsValid() and area:IsEqual( skin.area )
	local sameWindow = skin.window and skin.window:IsValid() and bagWin:IsEqual( skin.window )
	finishStockResize( area, sameArea and skin.areaSize )
	finishStockResize( bagWin, sameWindow and skin.windowSize )
	local lines = visibleLines( area )
	-- Another money line (the stock one was given no size) or another theme
	-- (a widget cannot swap its template): start over.
	if (skin.moneyOwn ~= nil and skin.moneyOwn ~= moneyWanted())
		or (skin.theme ~= nil and skin.theme ~= themeNow())
		or (skin.slotSkin ~= nil and skin.slotSkin ~= (settings.bagsSlotSkin and true or false)) then
		restore()
	end
	local key = settingsKey( bagWin, lines )
	if not sameArea or not sameWindow or shaped( area, key ) then
		skin.key = key
		apply( bagWin, area, lines )
	end
	refreshMarks( bagWin, area )
	paintTabs()
end

local function poll( gen )
	if gen ~= skin.gen then return end
	-- The next look is booked first: an error below must not stop the poll.
	E.Bags:Delay( POLL_MS, poll, gen )
	pollBank()
	tickTemps()
	S = skin
end

-- Our sort button: the section of the open tab, by the sort of our own
-- window (Bags.lua), which needs no window for it. The Deposit's button has
-- the same reaction and is told by its widget.
local function onSortClick( p )
	if bank.sortBtn and p and p.widget and bank.sortBtn:IsValid() and p.widget:GetInstanceId() == bank.sortBtn:GetInstanceId() then
		if bankSort then bankSort( true ) end
		return
	end
	local bagWin = stockBag()
	local sec = bagWin and bagWin:IsVisible() and openSection( bagWin )
	if not sec or not bagSortSection then return end
	for k, e in ipairs( bagReadSections( ITEM_CONT_INVENTORY ) ) do
		if e.pocket == sec.pocket then bagSortSection( k, true ); return end
	end
end

-- The menu of the sort's options, a child of the stock window `win`: under
-- the button that opens it, over everything in the window. `place` writes
-- where it stands into its placement.
local function openMenu( owner, win, place )
	local host = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	local tpl = host and host:GetChildUnchecked( "BagsStockMenu", false )
	local rowTpl = host and host:GetChildUnchecked( "BagsStockCheck" .. themeNow().suffix, false )
	if not tpl or not rowTpl then return end
	local panel = overlay( win, tpl:GetWidgetDesc(), MENU.prio )
	local p = panel:GetPlacementPlain()
	if type( p ) == "table" then
		p.sizeX, p.sizeY = MENU.w, #SORT_OPTIONS * MENU.row + 2 * MENU.pad
		place( p )
		panel:SetPlacementPlain( p )
	end
	panel:SetBackgroundColor( settings.colors.bagSlotBorder )
	local fill = panel:GetChildUnchecked( "BagsStockMenuFill", false )
	if fill then fill:SetBackgroundColor( solid( settings.colors.bagFrameBg, 0.05 ) ) end
	local rows = {}
	for i, o in ipairs( SORT_OPTIONS ) do
		local w = overlay( panel, rowTpl:GetWidgetDesc(), 5 )
		local q = w:GetPlacementPlain()
		if type( q ) == "table" then
			q.posX, q.posY, q.sizeX, q.sizeY = MENU.pad, MENU.pad + (i - 1) * MENU.row, MENU.w - 2 * MENU.pad, MENU.row
			w:SetPlacementPlain( q )
		end
		w:SetBackgroundColor( PICK_ONLY )
		local label, mark = w:GetChildUnchecked( "Label", false ), w:GetChildUnchecked( "MarkOn", false )
		if label then label:SetVal( "text", userMods.ToWString( L[ o.label ] ) ) end
		if mark then mark:Show( settings[ o.key ] and true or false ) end
		w:Show( true )
		rows[ i ] = { w = w, mark = mark, key = o.key }
	end
	panel:Show( true )
	menu = { panel = panel, rows = rows, owner = owner }
end

-- The button beside a sort button: opens the menu of its window, closes an
-- open one (the other window's menu gives way).
local function onSortOptClick( p )
	local owner = skin
	if bank.sortOpt and p and p.widget and bank.sortOpt:IsValid()
		and p.widget:GetInstanceId() == bank.sortOpt:GetInstanceId() then
		owner = bank
	end
	local same = menu and menu.owner == owner
	closeMenu()
	if same then return end
	if owner == bank then
		local win = stockBank()
		local at = bank.sortOpt:GetPlacementPlain()
		if not win or type( at ) ~= "table" then return end
		openMenu( bank, win, function( q )
			q.alignX, q.highPosX = ALIGN_LOW, 0
			q.posX, q.posY = math.max( PAD, (at.posX or 0) + OPT_W - MENU.w ), (at.posY or 0) + OPT_W + 2
		end )
	else
		local win = stockBag()
		if not win or not skin.sortOpt then return end
		-- Its right edge under the button's.
		local edge = CLOSE_PAD + CLOSE_SIZE + ROW_GAP
		openMenu( skin, win, function( q )
			q.alignX, q.posX, q.highPosX, q.posY = ALIGN_HIGH, edge, edge, CLOSE_Y + OPT_W + 2
		end )
	end
end

-- A row of the menu: the setting is turned, saved, and the mark follows.
local function onSortCheck( p )
	if not menu or not p or not p.widget then return end
	local id = p.widget:GetInstanceId()
	for _, row in ipairs( menu.rows ) do
		if row.w:IsValid() and row.w:GetInstanceId() == id then
			settings[ row.key ] = not settings[ row.key ]
			saveSettings()
			if row.mark then row.mark:Show( settings[ row.key ] and true or false ) end
			return
		end
	end
end

-- Follow the settings: called by applyBagsSettings (Bags.lua) and on unload
-- (want = false).
function bagsStockSkin( want )
	want = want and true or false
	-- Already so: a changed setting changes the key, the next poll redoes.
	if want == skin.on then return end
	skin.on = want
	skin.gen = skin.gen + 1
	if want then
		for _, e in ipairs( MARK_EVENTS ) do common.RegisterEventHandler( onInventory, e ) end
		common.RegisterReactionHandler( onSortClick, SORT_REACTION )
		common.RegisterReactionHandler( onSortOptClick, SORT_OPT_REACTION )
		common.RegisterReactionHandler( onSortCheck, SORT_CHECK_REACTION )
		common.RegisterEventHandler( paintMoney, "EVENT_AVATAR_MONEY_CHANGED" )
		poll( skin.gen )
		pollBag( skin.gen )
	else
		AceTimer:UnregisterFrameCallback( onBagFrame )
		skin.wasOpen = false
		for _, e in ipairs( MARK_EVENTS ) do common.UnRegisterEventHandler( onInventory, e ) end
		common.UnRegisterReactionHandler( onSortClick, SORT_REACTION )
		common.UnRegisterReactionHandler( onSortOptClick, SORT_OPT_REACTION )
		common.UnRegisterReactionHandler( onSortCheck, SORT_CHECK_REACTION )
		common.UnRegisterEventHandler( paintMoney, "EVENT_AVATAR_MONEY_CHANGED" )
		S = bank
		restoreBank()
		S = skin
		restore()
	end
end

function bagsStockStat()
	return { on = skin.on, applies = skin.applies, resets = skin.resets, changed = #skin.saved,
		refreshes = skin.refreshes, search = skin.search,
		bank = { shaped = bank.shaped, applies = bank.applies, resets = bank.resets, changed = #bank.saved } }
end
