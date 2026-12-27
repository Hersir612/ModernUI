-- SPDX-License-Identifier: GPL-3.0-or-later

local Bags = E.Bags
local Config = E.Config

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

local LINES        = 14
local PER_LINE     = 6
local POLL_MS      = 100
local OPEN_POLL_MS = 25
-- A widget sized by its own sizeX / sizeY. The stock window is sized by a
-- child (2); Area reads 0, and it is the plain one.
local SIZING_OWN   = rawget( _G, "WIDGET_SIZING_DEFAULT" ) or 0
local SIZING_CHILDREN = rawget( _G, "WIDGET_SIZING_CHILDREN" ) or 2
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

-- ContextDepositeBox -> MainPanel. The stock list may expose each plate as
-- an element or one scrollable panel holding named SlotsPlateNN children.
-- The client owns the slots, including input, tooltips and drag registrations.
---@type table<string, any>
local bank = {
	saved = {}, touched = {}, watch = {}, faded = {},
	key = nil, guard = nil, shaped = false, tints = {}, visibility = {},
	bg = nil, title = nil, cross = nil, sortBtn = nil, sortOpt = nil, drag = nil, theme = nil,
	cells = {},       -- [n] = { w, fill }: our background of one slot (the original plates stay in the hidden stock list)
	marks = {}, temps = {}, marksKey = nil, dirty = true,
	applies = 0, resets = 0,
}
local BANK_ADDON, BANK_PER_PLATE = "ContextDepositeBox", 12
local BANK_HEADER, BANK_RAIL = 210, 24 -- 20-unit AceGUI track plus a gap
local ALIGN_BOTH = rawget( _G, "WIDGET_ALIGN_BOTH" ) or 3
local ALIGN_CENTER = rawget( _G, "WIDGET_ALIGN_CENTER" ) or 2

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
local overlaySerial = 0
local function overlay( parent, desc, prio )
	local w = mainForm:CreateChildByDesc( desc )
	overlaySerial = overlaySerial + 1
	w:SetName( "MuiBagOverlay" .. overlaySerial )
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
	c.w:SetBackgroundColor( Config.profile.colors.bagSlotBorder )
	if c.fill then c.fill:SetBackgroundColor( Config.profile.colors.bagSlotBg ) end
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
	local id = S == bank and w:GetInstanceId() or w
	-- Sizing is resource-only, including when restoring a placement.
	if S == bank then p.sizingX, p.sizingY = nil, nil end
	if not S.touched[ id ] then
		S.touched[ id ] = true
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
	local c = Config.profile.colors and Config.profile.colors.bagFrameBg or {}
	local _, tabs = visibleTabs( bagWin )
	local strips = ""
	for _, name in ipairs( { "Overflow", "Bottom" } ) do
		local strip = bagWin:GetChildUnchecked( name, false )
		strips = strips .. ((strip and strip:IsVisible()) and "1" or "0")
	end
	local f, b = Config.profile.colors and Config.profile.colors.bagSlotBg or {}, Config.profile.colors and Config.profile.colors.bagSlotBorder or {}
	return table.concat( { lines, #tabs, strips, tostring( Config.profile.bagsMoneyText ), tostring( Config.profile.bagsMoneyFormat ),
		tostring( Config.profile.bagsMoneyIcons ), tostring( Config.profile.bagsSlotSkin ),
		tostring( f.r ), tostring( f.g ), tostring( f.b ), tostring( f.a ),
		tostring( b.r ), tostring( b.g ), tostring( b.b ), tostring( b.a ),
		Config.profile.bagsWidth, Config.profile.bagsSlotSize, Config.profile.bagsSpacing,
		tostring( c.r ), tostring( c.g ), tostring( c.b ), tostring( c.a ) }, "|" )
end

-- A stock widget out of sight, and out of the cursor's way: faded out (which
-- alone leaves it clickable) and given no size.
local function fadeOut( w, noSize )
	local id = w:GetInstanceId()
	if not S.faded[ id ] then S.faded[ id ] = { w = w, fade = w:GetFade() }; w:SetFade( 0 ) end
	if noSize then setPlace( w, { sizeX = 0, sizeY = 0 } ) end
end

local function restoreFades( owner )
	for _, r in pairs( owner.faded ) do
		if r.w:IsValid() then r.w:SetFade( r.fade ) end
	end
	owner.faded = {}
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
	return THEME[ Config.profile.aceTheme ] or THEME.ElvUI
end

-- Whether our money line stands in the stock one's place: the setting, and
-- the template to make it of.
local function moneyWanted()
	if not Config.profile.bagsMoneyText then return false end
	local bg = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	return bg ~= nil and bg:GetChildUnchecked( "BagsStockMoney" .. themeNow().suffix, false ) ~= nil
end

local function paintMoney()
	local line = skin.money
	if not line then return end
	local s = Config.profile
	local icons = s.bagsMoneyIcons and true or false
	local parts = Bags.BagMoneyParts( avatar.GetMoney(), s.bagsMoneyFormat )
	local units = { L.BAGS_UNIT_GOLD, L.BAGS_UNIT_SILVER, L.BAGS_UNIT_COPPER }
	local text = Bags.BagFormatMoney( avatar.GetMoney(), s.bagsMoneyFormat, units )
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
	local c = Config.profile.colors.bagFrameBg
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
	for _, sec in ipairs( Bags.BagReadSections( ITEM_CONT_INVENTORY ) ) do names[ sec.pocket + 2 ] = sec.title end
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
	local size, spacing = Config.profile.bagsSlotSize, Config.profile.bagsSpacing
	skin.watch = {}
	local left, right, top = PAD, PAD, HEAD_H + ROW_H
	skin.moneyOwn = moneyWanted()
	skin.theme = themeNow()
	skin.slotSkin = Config.profile.bagsSlotSkin and true or false
	local cells = {}
	local bottom = placeFoot( bagWin, skin.moneyOwn )
	local lay = Bags.BagStockLayout( { width = Config.profile.bagsWidth - left - right, size = size, spacing = spacing,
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
	skin.search = Bags.BagsSearchMove ~= nil and width >= left + LABEL_W + SEARCH_W + right
		and Bags.BagsSearchMove( bagWin, left + LABEL_W, HEAD_H )
	if not skin.search then
		if Bags.BagsSearchMove then Bags.BagsSearchMove( nil ) end
		if not bank.search and skin.query ~= "" then Bags.BagSetSearch( "" ) end
	end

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
		bg:SetBackgroundColor( Config.profile.colors.bagFrameBg )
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

local function onInventory( p )
	skin.dirty, bank.dirty = true, true
	if p and p.slotType == ITEM_CONT_DEPOSITE then bank.rebind = true end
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
	for _, sec in ipairs( Bags.BagReadSections( ITEM_CONT_INVENTORY ) ) do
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
	return E.Formatting.FormatCooldown( left, { L.BAGS_CD_MIN, L.BAGS_CD_HOUR, L.BAGS_CD_DAY } )
end

-- The time a temporary item has left, in the top left corner of a marked
-- cell: a dark plate as wide as the text, the text bright on it.
local function markText( m, text )
	if text and m.text ~= text then
		m.tempText:SetVal( "text", userMods.ToWString( text ) )
		local w = Bags.BagTempWidth( text )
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
				for _, side in ipairs( m.sides ) do side:SetBackgroundColor( E.Colors.PALETTE_ITEM_QUALITY[ class ] ) end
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
	local s = Config.profile
	local text, dim, class, pct = nil, false, nil, nil
	if id then
		local mark = Bags.BagReadMark( id, query ~= "" )
		if mark.tempLeft and s.bagsTempTime then
			text = tempText( mark.tempLeft )
			S.temps[ n ] = now + mark.tempLeft
		end
		dim = query ~= "" and not Bags.BagMatch( query, mark.name )
		if s.bagsQualityPercent then pct = mark.budget end
		-- A shaded slot goes without its rim: a bright rim reads as a match.
		if s.bagsQualityColors and mark.quality and not dim then
			class = Bags.BagQualityClass( mark.quality )
			if class and not E.Colors.PALETTE_ITEM_QUALITY[ class ] then class = nil end
		end
	end
	markCell( n, cell, text, dim, class, pct, descs )
end

-- What the marks are painted of, besides the items.
local function marksKeyOf( tab )
	local s = Config.profile
	return table.concat( { tostring( tab ), skin.query, tostring( s.bagsQualityColors ),
		tostring( s.bagsTempTime ), tostring( s.bagsQualityPercent ) }, "|" )
end

local function refreshMarks( bagWin, area )
	local descs = Bags.BagsOverlayDescs and Bags.BagsOverlayDescs()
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
				if m.temp:IsValid() then
					local text = tempText( left )
					if text ~= m.text then markText( m, text ) end
				elseif st == bank then
					bank.rebind, bank.dirty = true, true
				end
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
function Bags.BagsStockQuery( text )
	skin.query = text or ""
end

local function restore()
	dropMarks( skin )
	if Bags.BagsSearchMove then Bags.BagsSearchMove( nil ) end
	skin.search = false
	if not bank.search and skin.query ~= "" then Bags.BagSetSearch( "" ) end
	for _, r in ipairs( skin.saved ) do
		if r.w:IsValid() then r.w:SetPlacementPlain( r.orig ) end
	end
	skin.saved, skin.touched, skin.guard, skin.key = {}, {}, nil, nil
	skin.area, skin.areaSize, skin.window, skin.windowSize = nil, nil, nil, nil
	if skin.art and skin.art:IsValid() then skin.art:Show( true ) end
	skin.art = nil
	restoreFades( skin )
	skin.foot = nil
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

-- GetParent can return a factory cache on close. Its IsEqual overload
-- rejects a WidgetPanel. Compare live instance IDs across wrapper types.
local function sameWidget( a, b )
	if not a or not b or not a:IsValid() or not b:IsValid() then return false end
	local id = a:GetInstanceId()
	return id ~= nil and id ~= 0 and id == b:GetInstanceId()
end

local function stockBank()
	local form = common.GetAddonMainForm( BANK_ADDON )
	return form and form:GetChildUnchecked( "MainPanel", false ), form
end

-- The positions in a ScrollableContainer start at one. Keep the actual
-- ordinal even for a sparse list: a hidden block still owns its 12 slots.
local function bankLayout( win )
	local box = win:GetChildUnchecked( "DepositeBoxContainer", false ) or win:GetChildUnchecked( "Container", false )
	if not box or not box.GetElementCount then return end
	local capacity = containerLib.GetSize( ITEM_CONT_DEPOSITE ) or 0
	if capacity <= 0 then return end
	local count = box:GetElementCount() or 0
	local first = count > 0 and box:At( 1 )
	local inner, pattern, offset
	if not first or first:GetName() == "DepositeBoxContentInner" then
		local border = box:GetChildUnchecked( "__Border", false )
		local content = border and border:GetChildUnchecked( "__Content", false )
		inner = first or (content and content:GetChildUnchecked( "DepositeBoxContentInner", false ))
		if not inner then return end
		pattern = (inner:GetChildUnchecked( "Plate00", false ) or inner:GetChildUnchecked( "Plate01", false ))
			and "Plate%02d" or "SlotsPlate%02d"
		offset = inner:GetChildUnchecked( string.format( pattern, 0 ), false ) and 1 or 0
		count = math.ceil( capacity / BANK_PER_PLATE )
	elseif count < math.ceil( capacity / BANK_PER_PLATE ) then
		return
	end
	local plates = {}
	for k = 1, count do
		local plate
		if inner then
			plate = inner:GetChildUnchecked( string.format( pattern, k - offset ), false )
		else
			plate = k == 1 and first or box:At( k )
		end
		if not plate then return end
		if plate:IsVisible() and (k - 1) * BANK_PER_PLATE < capacity then
			local host = plate:GetChildUnchecked( "Deposite", false ) or plate
			plates[ #plates + 1 ] = { k = k, w = plate, host = host }
		end
	end
	if #plates > 0 then return { box = box, capacity = capacity, plates = plates } end
end

-- Some releases name the slot within its plate, others use an absolute
-- index. Read the actual names rather than the order of GetNamedChildren.
local function bankSlots( layout )
	local slots = {}
	for _, e in ipairs( layout.plates ) do
		local base = (e.k - 1) * BANK_PER_PLATE
		e.names = {}
		local host = e.host
		local first = host:GetChildUnchecked( "Slot00", false ) and 0 or 1
		if base > 0 and not host:GetChildUnchecked( string.format( "Slot%02d", first ), false ) then
			first = host:GetChildUnchecked( string.format( "Slot%02d", base ), false ) and base or base + 1
		end
		for j = 0, math.min( BANK_PER_PLATE, layout.capacity - base ) - 1 do
			local name = string.format( "Slot%02d", first + j )
			local cell = host:GetChildUnchecked( name, false )
			if not cell or not cell:IsValid() then return end
			local parent = cell:GetParent()
			if not sameWidget( parent, host ) then return end
			e.names[ name ] = true
			slots[ #slots + 1 ] = { n = base + j + 1, k = e.k, w = cell, parent = parent, name = name }
		end
	end
	return slots
end

local function sameBlocks( a, b )
	if not a or #a ~= #b then return false end
	for i, entry in ipairs( b ) do
		local old = a[ i ]
		if old.k ~= entry.k or not sameWidget( entry.host, old.host ) then return false end
	end
	return true
end

local function clearBankArt( w )
	if w:HasBackground() then
		bank.tints[ w ] = w:GetBackgroundColor()
		w:SetBackgroundColor( { r = 1, g = 1, b = 1, a = 0 } )
	end
end

local function bankKey( plates )
	local c = Config.profile.colors and Config.profile.colors.bagFrameBg or {}
	local f, b = Config.profile.colors and Config.profile.colors.bagSlotBg or {}, Config.profile.colors and Config.profile.colors.bagSlotBorder or {}
	return table.concat( { #plates, tostring( b.r ), tostring( b.g ), tostring( b.b ), tostring( b.a ), Config.profile.bankWidth, Config.profile.bankSlotSize, Config.profile.bankSpacing,
		tostring( Config.profile.aceTheme ), tostring( c.r ), tostring( c.g ), tostring( c.b ), tostring( c.a ),
		tostring( f.r ), tostring( f.g ), tostring( f.b ), tostring( f.a ) }, "|" )
end

-- The client can set visibility independently of geometry. Remember the
-- initial state once and suppress its title even if just its fade was reset.
local function hideBankControl( w, title )
	if not w or not w:IsValid() then return end
	local id, current = w:GetInstanceId(), w:IsVisible()
	if not id or id == 0 then return end
	if not bank.visibility[ id ] then bank.visibility[ id ] = { w = w, visible = current } end
	if current then w:Show( false ) end
	if title then
		local fade = w:GetFade()
		if not bank.faded[ id ] then bank.faded[ id ] = { w = w, fade = fade } end
		if fade ~= 0 then w:SetFade( 0 ) end
	end
end

local function bankControls( win, form )
	hideBankControl( bank.box )
	for _, parent in ipairs( { win, form } ) do
		hideBankControl( parent:GetChildUnchecked( "HeaderText", false ), true )
		hideBankControl( parent:GetChildUnchecked( "Header", false ), true )
	end
	if bank.search then hideBankControl( win:GetChildUnchecked( "Search", false ) ) end
	hideBankControl( win:GetChildUnchecked( "SortPanel", false ) )
	hideBankControl( win:GetChildUnchecked( "Sorting", false ) )
	if bank.extraClose and bank.extraClose:IsValid() then hideBankControl( bank.extraClose ) end
end

-- Only the stock window on first open and a completed drag choose an
-- anchor. The stock alignment is just the coordinate system for LibDnD.
local function bankAxis( align, low, high, size, screen )
	local room = screen - size
	local start = low or 0
	if align == ALIGN_HIGH then start = room - (high or 0)
	elseif align == ALIGN_CENTER then start = room / 2 + start end

	-- A tall or wide window can cross the middle while touching one edge.
	local anchor = 0.5
	if room > 0 then
		if start <= 0.001 or start + size <= screen / 2 then anchor = 0
		elseif room - start <= 0.001 or start >= screen / 2 then anchor = 1 end
	end
	return { anchor = anchor, offset = start - room * anchor }
end

local function anchorBank( movable, sw, sh )
	local p = movable:GetSmartPlacementPlain()
	bank.x = bankAxis( p.alignX, p.posX, p.highPosX, p.sizeX, sw )
	bank.y = bankAxis( p.alignY, p.posY, p.highPosY, p.sizeY, sh )
end

-- Clamp only the displayed position. Recomputing it from the original
-- offset keeps half-unit centres and makes a temporary clamp reversible.
local function fitAxis( axis, align, room )
	local wanted = room * axis.anchor + axis.offset
	local start = math.max( 0, math.min( wanted, room ) )
	if align == ALIGN_HIGH then return room - start end
	if align == ALIGN_CENTER then return start - room / 2 end
	return start
end

local function fitBank( win, form, grid, sw, sh )
	local width, height = grid.windowW, grid.windowH
	local fp = form:GetPlacementPlain()
	local fixed = (fp.sizeX or 0) > 0 and fp.alignX ~= ALIGN_BOTH and fp.alignY ~= ALIGN_BOTH
	local movable = fixed and form or win
	if not bank.x then anchorBank( movable, sw, sh ) end
	local p = movable:GetPlacementPlain()
	local ax = p.alignX == ALIGN_BOTH and ALIGN_LOW or p.alignX
	local ay = p.alignY == ALIGN_BOTH and ALIGN_LOW or p.alignY

	-- On the live form the hidden stock list still sizes MainPanel. Its
	-- margins and viewport, never the full scrollable grid, set the height.
	local panel = fixed and win:GetPlacementPlain() or p
	if panel.sizingY == SIZING_CHILDREN then
		setPlace( bank.box, { posY = grid.top, sizeY = grid.viewH, highPosY = PAD }, "Container" )
		height = win:GetSmartPlacementPlain().sizeY
	end
	-- LibDnD reads the plain size on pick. Keep it equal to the measured
	-- size even on a child-sized panel, where sizeY alone has no effect.
	setPlace( movable, { alignX = ax, alignY = ay, sizeX = width, sizeY = height }, "Form" )
	if fixed then
		setPlace( win, { alignX = ALIGN_LOW, alignY = ALIGN_LOW, posX = 0, posY = 0,
			sizeX = width, sizeY = height }, "Window" )
	end
	local actual = movable:GetSmartPlacementPlain()
	setPlace( movable, {
		[ax == ALIGN_HIGH and "highPosX" or "posX"] = fitAxis( bank.x, ax, sw - actual.sizeX ),
		[ay == ALIGN_HIGH and "highPosY" or "posY"] = fitAxis( bank.y, ay, sh - actual.sizeY ),
	} )
	return movable
end

-- Only our canvas is ever an element of our list. Reinsert it at final
-- height after a resize: some clients measure the element only at PushBack.
local function detachGrid()
	local scroll = bank.scroll
	bank.scroll = nil
	if not scroll or not scroll:IsValid() then return 0 end
	local offset = scroll:GetContainerOffset()
	scroll:Show( false )
	if scroll:GetElementCount() > 0 then scroll:RemoveItems() end
	mainForm:AddChild( scroll )
	return offset
end

-- One transparent panel per source plate keeps repeated SlotNN names in
-- separate namespaces. All panels use the same origin and the same grid.
local function bindGrid( desc )
	local canvas = mainForm:CreateChildByDesc( desc )
	canvas:SetName( "MuiBankCanvas" )
	bank.canvas = canvas
	local wrapper
	for i, e in ipairs( bank.slots ) do
		if i == 1 or e.k ~= bank.slots[ i - 1 ].k then
			wrapper = canvas:CreateChildByDesc( desc )
			wrapper:SetName( "MuiDepositPlate" .. e.k )
			wrapper:SetPlacementPlain( { alignX = ALIGN_BOTH, alignY = ALIGN_BOTH } )
			wrapper:Show( true )
		end
		e.wrapper = wrapper
		wrapper:AddChild( e.w )
	end
end

local function placeBankGrid( win, grid, scroll )
	local offset = detachGrid()
	local canvas = bank.canvas
	local overflow = grid.height > grid.viewH
	canvas:SetPlacementPlain( { posX = overflow and 0 or grid.left, posY = overflow and 0 or grid.top,
		sizeX = grid.width, sizeY = grid.height } )
	local size = Config.profile.bankSlotSize
	for i, e in ipairs( bank.slots ) do
		local cell = grid.cells[ i ]
		setPlace( e.w, { alignX = ALIGN_LOW, alignY = ALIGN_LOW, highPosX = 0, highPosY = 0,
			posX = cell.x, posY = cell.y, sizeX = size, sizeY = size } )
	end
	bank.guard = { w = bank.slots[ 1 ].w, posX = 0, sizeX = size }
	canvas:Show( true )
	if overflow then
		bank.scroll = scroll
		win:AddChild( scroll )
		scroll:SetPlacementPlain( { posX = grid.left, posY = grid.top, sizeX = grid.viewW, sizeY = grid.viewH } )
		scroll:Show( true )
		scroll:PushBack( canvas )
		scroll:ForceReposition()
		scroll:SetContainerOffset( math.min( offset, scroll:GetMaxContainerOffset() ) )
	else
		win:AddChild( canvas )
	end
end

local function applyBank( win, form, grid, sw, sh, scroll )
	bank.watch = {}
	local movable = fitBank( win, form, grid, sw, sh )
	placeBankGrid( win, grid, scroll )
	local theme = themeNow()
	bank.theme = theme
	local c = Config.profile.colors.bagFrameBg
	local host = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
	local tpl = host:GetChildUnchecked( "BagsStockBankBg", false )
	if not bank.bg then
		clearBankArt( win )
		bank.bg = overlay( win, tpl:GetWidgetDesc(), -1 )
		bank.bg:Show( true )
		-- Cover even an unnamed stock title. Input still reaches the cross.
		bank.head = overlay( win, tpl:GetWidgetDesc(), BANK_HEADER )
		bank.head:SetPlacementPlain( { alignY = ALIGN_LOW, posY = 0, sizeY = HEAD_H } )
		bank.head:Show( true )
	end
	bank.bg:SetBackgroundColor( c )
	bank.head:SetBackgroundColor( solid( c, 0 ) )
	for _, e in ipairs( bank.slots ) do slotBack( bank.cells, e.n, e.w, host ) end

	local edge = CLOSE_PAD + CLOSE_SIZE + ROW_GAP + OPT_W + 2
	local right = edge + SORT_W + ROW_GAP
	tpl = host:GetChildUnchecked( "BagsStockDrag", false )
	if tpl and not bank.drag and DnD and DnD.Init then
		bank.drag = overlay( win, tpl:GetWidgetDesc(), BANK_HEADER + 2 )
		bank.drag:SetPlacementPlain( { highPosX = right } )
		bank.drag:SetBackgroundColor( PICK_ONLY )
		bank.drag:Show( true )
		DnD.Init( movable, bank.drag, false, true )
		DnD.SetLayoutCallbacks( bank.drag, function()
			bank.dragging = true
		end, function( success )
			if success and bank.dragging then anchorBank( movable, E.Widgets.AceScreenSize() ) end
			bank.dragging = false
		end )
	end
	if not bank.title then
		tpl = host:GetChildUnchecked( "BagsStockTitle" .. theme.suffix, false )
		bank.title = overlay( win, tpl:GetWidgetDesc(), BANK_HEADER + 1 )
		bank.title:SetVal( "text", userMods.ToWString( L.BANK_TITLE ) )
		placeTitle( bank.title, PAD, right )
		bank.title:Show( true )
	end
	tpl = host:GetChildUnchecked( "BagsStockSearchLabel" .. theme.suffix, false )
	if tpl and bank.search and not bank.label then
		bank.label = overlay( win, tpl:GetWidgetDesc(), 1 )
		bank.label:SetVal( "text", userMods.ToWString( L.BAGS_SEARCH ) )
		bank.label:Show( true )
	end

	-- Keep the client's close reaction, including the text-only variant.
	local corner = win:GetChildUnchecked( "GoldenCorner", false )
	local cross = corner and corner:IsVisible() and corner:GetChildUnchecked( "CornerCross", false )
	local button = win:GetChildUnchecked( "ButtonClose", false ) or win:GetChildUnchecked( "Close", false )
	local close = button
	if cross and cross:IsVisible() then
		close, bank.extraClose = corner, button
		setPlace( cross, { posX = 0, highPosX = 0, posY = 0, sizeX = CLOSE_SIZE, sizeY = CLOSE_SIZE } )
	end
	if close then
		setPlace( close, { alignX = ALIGN_HIGH, alignY = ALIGN_LOW, posX = CLOSE_PAD, highPosX = CLOSE_PAD,
			posY = CLOSE_Y, sizeX = CLOSE_SIZE, sizeY = CLOSE_SIZE }, "Close" )
		if not bank.cross then
			tpl = host:GetChildUnchecked( "BagsStockClose" .. theme.suffix, false )
			bank.cross = overlay( win, tpl:GetWidgetDesc(), math.max( BANK_HEADER, close:GetPriority() ) + 1 )
			bank.cross:Show( true )
		end
		bank.cross:SetBackgroundColor( solid( c, 0 ) )
	end
	if not bank.sortBtn then
		tpl = host:GetChildUnchecked( "BagsStockSortBtn" .. theme.suffix, false )
		bank.sortBtn = overlay( win, tpl:GetWidgetDesc(), BANK_HEADER + 1 )
		bank.sortBtn:SetPlacementPlain( { posX = edge, highPosX = edge } )
		bank.sortBtn:SetBackgroundColor( PICK_ONLY )
		local cap = bank.sortBtn:GetChildUnchecked( "Caption", false )
		if cap then cap:SetVal( "text", userMods.ToWString( L.BAGS_SORT ) ) end
		bank.sortBtn:Show( true )
		tpl = host:GetChildUnchecked( "BagsStockSortOpt" .. theme.suffix, false )
		bank.sortOpt = overlay( win, tpl:GetWidgetDesc(), BANK_HEADER + 1 )
		bank.sortOpt:SetBackgroundColor( PICK_ONLY )
		bank.sortOpt:Show( true )
	end
	bank.applies = bank.applies + 1
end

local function restoreBank( rebind )
	if not bank.shaped then return end
	bank.shaped = false
	bank.dragging = false
	-- Cancelling an active drag restores the pick placement. Do that before
	-- restoring the original stock geometry.
	if bank.drag and bank.drag:IsValid() and DnD and DnD.Remove then DnD.Remove( bank.drag ) end
	if bank.search then
		Bags.SetDepositSearch( nil )
		if not rebind and not skin.search then Bags.BagSetSearch( "" ) end
	end
	bank.search = false
	closeMenu( bank )
	dropMarks( bank )
	-- DestroyWidget also destroys foreign children, even though their owner
	-- has not changed. Release every live client slot before its wrapper.
	for _, e in ipairs( bank.slots ) do
		if e.w:IsValid() then
			local parent = e.w:GetParent()
			-- A cached slot has already left the grid. If an ID is unavailable,
			-- the unique slot name in its own wrapper still proves membership.
			if sameWidget( parent, e.wrapper )
				or (e.wrapper:IsValid() and e.wrapper:GetChildUnchecked( e.name, false )) then
				if e.parent:IsValid() and not e.parent:GetChildUnchecked( e.name, false ) then
					e.parent:AddChild( e.w )
				else
					-- A replacement already occupies SlotNN. Use the client
					-- form, or park the orphan if the entire form went away.
					local form = bank.form:IsValid() and bank.form or common.GetAddonMainForm( BANK_ADDON )
					e.w:Show( false )
					local host = form or mainForm:GetFactoryCache()
					host:AddChild( e.w )
				end
			end
		end
	end
	detachGrid()
	for _, r in ipairs( bank.saved ) do
		if r.w:IsValid() then r.w:SetPlacementPlain( r.orig ) end
	end
	bank.saved, bank.touched, bank.watch, bank.guard, bank.key = {}, {}, {}, nil, nil
	restoreFades( bank )
	for _, entry in pairs( bank.visibility ) do
		if entry.w:IsValid() then entry.w:Show( entry.visible ) end
	end
	for w, color in pairs( bank.tints ) do
		if w:IsValid() then w:SetBackgroundColor( color ) end
	end
	bank.visibility, bank.tints, bank.extraClose = {}, {}, nil
	bank.box, bank.plates, bank.slots, bank.theme, bank.form = nil, nil, nil, nil, nil
	dropCells( bank.cells )
	bank.cells = {}
	for _, name in ipairs( { "canvas", "head", "bg", "title", "cross", "sortBtn", "sortOpt", "drag", "label" } ) do
		if bank[ name ] and bank[ name ]:IsValid() then bank[ name ]:DestroyWidget() end
		bank[ name ] = nil
	end
end

-- Read the sparse item array by zero-based slot, never by display order.
local function refreshBankMarks()
	local key = marksKeyOf( "bank" )
	if key == bank.marksKey and not bank.dirty then return end
	local descs = Bags.BagsOverlayDescs and Bags.BagsOverlayDescs()
	if not descs or not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then return end
	bank.marksKey, bank.dirty = key, false
	local items = containerLib.GetItems( ITEM_CONT_DEPOSITE ) or {}
	local now = common.GetAbsTimeMs() or 0
	bank.temps = {}
	for _, e in ipairs( bank.slots ) do
		if not e.w:IsValid() then bank.rebind, bank.dirty = true, true; return end
		markItem( e.n, e.w, items[ e.n - 1 ], skin.query, now, descs )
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

local function closeBank()
	if Bags.bank.sortQueue then Bags.CancelBankSort() end
	restoreBank()
end

local function bankChanged()
	bank.dirty, bank.rebind = true, true
	if not containerLib.IsOpen( ITEM_CONT_DEPOSITE ) then closeBank() end
end

-- Detect replacement of a plate's contents while its size stays unchanged.
-- During normal operation every visible SlotNN is in one of our wrappers.
local function cellsChanged()
	if not bank.canvas or not bank.canvas:IsValid() or not bank.guard or not bank.guard.w:IsValid() then return true end
	for _, plate in ipairs( bank.plates ) do
		for _, child in ipairs( plate.host:GetNamedChildren() or {} ) do
			local name = child:GetName()
			if plate.names[ name ] then return true end
		end
	end
	return false
end

-- LibDnD restores the last drop on converter changes, even when the
-- physical resolution changes but the virtual dimensions stay the same.
local function bankScreenChanged()
	bank.key = nil
end

local function pollBank()
	S = bank
	if not Config.profile.bagsStockBank then
		closeBank()
		bank.x, bank.y = nil, nil
		return
	end
	local win, form = stockBank()
	local layout = win and win:IsVisible()
		and containerLib.IsOpen( ITEM_CONT_DEPOSITE ) and bankLayout( win )
	if not layout then closeBank(); return end

	local theme = themeNow()
	local changed = not sameWidget( layout.box, bank.box )
		or not sameBlocks( bank.plates, layout.plates ) or bank.theme ~= theme
		or bank.capacity ~= layout.capacity or cellsChanged()
	if changed then
		restoreBank( true )
		local slots = bankSlots( layout )
		local tpl = mainForm:GetChildUnchecked( "MuiDepositGrid", false )
		local host = skin.bg or mainForm:GetChildUnchecked( "BagsStockBg", false )
		if not slots or not tpl or not host then closeBank(); return end
		for _, name in ipairs( { "BagsStockTitle", "BagsStockSortBtn", "BagsStockSortOpt", "BagsStockClose" } ) do
			if not host:GetChildUnchecked( name .. theme.suffix, false ) then closeBank(); return end
		end
		if not host:GetChildUnchecked( "BagsStockBankBg", false ) then closeBank(); return end
		bank.shaped, bank.box, bank.plates, bank.slots = true, layout.box, layout.plates, slots
		bank.capacity, bank.form = layout.capacity, form
		bindGrid( tpl:GetWidgetDesc() )
	end
	-- LibDnD owns the placement from pick to drop, including its undo copy.
	if bank.dragging then return end
	if not bank.search and Bags.SetDepositSearch then
		bank.search = Bags.SetDepositSearch( win, PAD + LABEL_W, HEAD_H )
	end
	local sw, sh = E.Widgets.AceScreenSize()
	local key = table.concat( { bankKey( layout.plates ), tostring( bank.search ), sw, sh }, "|" )
	local resize = key ~= bank.key or bankMoved()
	if resize or bank.rebind then
		for _, e in ipairs( bank.slots ) do
			if not e.w:IsValid() then closeBank(); return end
		end
		bank.rebind = false
	end
	if resize then
		if key == bank.key then bank.resets = bank.resets + 1 end
		local settings = Config.profile
		local grid = Bags.DepositLayout( #bank.slots, {
			width = settings.bankWidth, screenW = sw, screenH = sh,
			size = settings.bankSlotSize, spacing = settings.bankSpacing,
			pad = PAD, top = HEAD_H + (bank.search and ROW_H or 0), rail = BANK_RAIL,
		} )
		local scroll = bank.scroll or mainForm:GetChildUnchecked( "MuiDepositScroll" .. theme.suffix, false )
		if grid.height > grid.viewH and not scroll then closeBank(); return end
		applyBank( win, form, grid, sw, sh, scroll )
		bank.key = key
	end
	bankControls( win, form )
	refreshBankMarks()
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
	Bags:Delay( area and POLL_MS or OPEN_POLL_MS, pollBag, gen )
	if not bagWin or not area then
		-- Closed: the search box must not keep the keyboard, the sort's
		-- options go with the window.
		if skin.wasOpen then
			E.Scheduler:RemoveFrame( onBagFrame )
			if Bags.BagsSearchBlur then Bags.BagsSearchBlur() end
		end
		closeMenu( skin )
		skin.wasOpen = false
		return
	end
	if not skin.wasOpen then E.Scheduler:EveryFrame( onBagFrame ) end
	skin.wasOpen = true
	local sameArea = sameWidget( area, skin.area )
	local sameWindow = sameWidget( bagWin, skin.window )
	finishStockResize( area, sameArea and skin.areaSize )
	finishStockResize( bagWin, sameWindow and skin.windowSize )
	local lines = visibleLines( area )
	-- Another money line (the stock one was given no size) or another theme
	-- (a widget cannot swap its template): start over.
	if (skin.moneyOwn ~= nil and skin.moneyOwn ~= moneyWanted())
		or (skin.theme ~= nil and skin.theme ~= themeNow())
		or (skin.slotSkin ~= nil and skin.slotSkin ~= (Config.profile.bagsSlotSkin and true or false)) then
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
	Bags:Delay( POLL_MS, poll, gen )
	pollBank()
	tickTemps()
	S = skin
end

-- Our sort button: the section of the open tab, by the sort of our own
-- window (Bags.lua), which needs no window for it. The Deposit's button has
-- the same reaction and is told by its widget.
local function onSortClick( p )
	if p and sameWidget( p.widget, bank.sortBtn ) then
		if Bags.BankSort then Bags.BankSort( true ) end
		return
	end
	local bagWin = stockBag()
	local sec = bagWin and bagWin:IsVisible() and openSection( bagWin )
	if not sec or not Bags.BagSortSection then return end
	for k, e in ipairs( Bags.BagReadSections( ITEM_CONT_INVENTORY ) ) do
		if e.pocket == sec.pocket then Bags.BagSortSection( k, true ); return end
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
	panel:SetBackgroundColor( Config.profile.colors.bagSlotBorder )
	local fill = panel:GetChildUnchecked( "BagsStockMenuFill", false )
	if fill then fill:SetBackgroundColor( solid( Config.profile.colors.bagFrameBg, 0.05 ) ) end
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
		if mark then mark:Show( Config.profile[ o.key ] and true or false ) end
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
	if p and sameWidget( p.widget, bank.sortOpt ) then
		owner = bank
	end
	local same = menu and menu.owner == owner
	closeMenu()
	if same then return end
	local win
	if owner == bank then win = stockBank() else win = stockBag() end
	if not win or not owner.sortOpt then return end
	local edge = CLOSE_PAD + CLOSE_SIZE + ROW_GAP
	openMenu( owner, win, function( q )
		q.alignX, q.posX, q.highPosX, q.posY = ALIGN_HIGH, edge, edge, CLOSE_Y + OPT_W + 2
	end )
end

-- A row of the menu: the setting is turned, saved, and the mark follows.
local function onSortCheck( p )
	if not menu or not p or not p.widget then return end
	for _, row in ipairs( menu.rows ) do
		if sameWidget( p.widget, row.w ) then
			Config.profile[ row.key ] = not Config.profile[ row.key ]
			Config.SaveSettings()
			if row.mark then row.mark:Show( Config.profile[ row.key ] and true or false ) end
			return
		end
	end
end

-- Follow the settings: called by applyBagsSettings (Bags.lua) and on unload
-- (want = false).
function Bags.BagsStockSkin( want )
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
		common.RegisterEventHandler( bankChanged, "EVENT_DEPOSITE_BOX_CHANGED" )
		common.RegisterEventHandler( bankScreenChanged, "EVENT_POS_CONVERTER_CHANGED" )
		common.RegisterEventHandler( paintMoney, "EVENT_AVATAR_MONEY_CHANGED" )
		poll( skin.gen )
		pollBag( skin.gen )
	else
		E.Scheduler:RemoveFrame( onBagFrame )
		skin.wasOpen = false
		for _, e in ipairs( MARK_EVENTS ) do common.UnRegisterEventHandler( onInventory, e ) end
		common.UnRegisterReactionHandler( onSortClick, SORT_REACTION )
		common.UnRegisterReactionHandler( onSortOptClick, SORT_OPT_REACTION )
		common.UnRegisterReactionHandler( onSortCheck, SORT_CHECK_REACTION )
		common.UnRegisterEventHandler( bankChanged, "EVENT_DEPOSITE_BOX_CHANGED" )
		common.UnRegisterEventHandler( bankScreenChanged, "EVENT_POS_CONVERTER_CHANGED" )
		common.UnRegisterEventHandler( paintMoney, "EVENT_AVATAR_MONEY_CHANGED" )
		Bags.CancelBankSort()
		S = bank
		restoreBank()
		bank.x, bank.y = nil, nil
		S = skin
		restore()
	end
end

function Bags.BagsStockStat()
	return { on = skin.on, applies = skin.applies, resets = skin.resets, changed = #skin.saved,
		refreshes = skin.refreshes, search = skin.search,
		bank = { shaped = bank.shaped, applies = bank.applies, resets = bank.resets, changed = #bank.saved } }
end
