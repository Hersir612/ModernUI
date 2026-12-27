-- SPDX-License-Identifier: GPL-3.0-or-later

local Bags = E.Bags
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: BagsView — the bag and bank windows' widgets, the real bagOps
-- and bankOps
--
-- Bags.lua decides, this file touches the engine's widgets: the BagsFrame and
-- BankFrame panels of Widgets/Bags, one BagSlot clone per slot, the stock
-- ContextBag and ContextDepositeBox windows that are parked (faded out).
-- bindBagsView() and bindBankView() run on the first enable, not at load — a
-- switched-off module binds nothing and registers nothing.
--
-- Every writer here remembers what it last wrote and skips the widget call
-- when nothing changed: a reopened bag repaints 336 cells that mostly look
-- the same.
--------------------------------------------------------------------------------

-- Client/GlobalScript.lua (lua-decompiled): the stock DnD id of a bag slot is
-- slot * DND_CONTAINER_STEP + DND_INVENTORY, of a bank slot the same with
-- DND_DEPOSITE. None of the constants is visible to an addon
-- (Allods Lua API errata), so they are local copies.
local DND_CONTAINER_STEP = 1000
local DND_INVENTORY      = 1
local DND_DEPOSITE       = 5

local EXILE_X     = -5000  -- where a stock window waits, off screen
local CELL_CHUNK  = 64     -- cells cloned per ensureSlots call
local BAG_PREFIX  = "MuiBagSlot"
local BANK_PREFIX = "MuiBankSlot"
local OVER_PREFIX = "MuiOverSlot"
local SORT_W = 110   -- a section's sort button, as wide as the window's
local ASK_PREFIX  = "MuiAskSlot"   -- the icons of the choice question
local DND_INVENTORY_OVERFLOW = 22

local COLOR_PLAIN = { r = 1.00, g = 1.00, b = 1.00, a = 1.00 }
local COLOR_DIM   = { r = 0.25, g = 0.25, b = 0.25, a = 0.60 }
local COLOR_FIELD = { r = 0.04, g = 0.04, b = 0.04, a = 0.55 }
local COLOR_SHADE = { r = 0.00, g = 0.00, b = 0.00, a = 0.60 }
-- The plate under the time a temporary item has left.
local COLOR_TEMP  = { r = 0.00, g = 0.00, b = 0.00, a = 0.80 }
local COLOR_CURSE = { r = 0.70, g = 0.25, b = 0.95, a = 1.00 }

local slotDesc, sectionDesc   -- BagsFrame's clone templates, both windows use them
local search   = nil  -- uiInput state of the search box (the bag window's)
local searchField = nil   -- its backdrop panel (BagsSearch), a child of the bag window
local searchHome  = nil   -- { parent, placement } while the stock-shape mode borrows it
local depositField, depositSearch
local overlayDescs = nil  -- { level, shade }: descs of a cell's level text and shade
local slotTemplate = nil  -- the BagSlot template widget they are read from

-- The EditLine of the search box, or nil: the link probe borrows it.
function Bags.BagsSearchWidget()
	return search and search.widget
end

local function makeSearch( field )
	field:SetBackgroundColor( COLOR_FIELD )
	local input
	input = Widgets.UiInput( field, { x = 4, y = 0, w = 142, h = 22,
		value = Bags.state.query ~= "" and Bags.state.query or nil,
		onChange = function( text ) Bags.BagSetSearch( text ) end,
		onEnter = function() input.widget:SetFocus( false ) end,
		onEsc = function()
			Bags.BagSetSearch( "" )
			input.widget:SetFocus( false )
		end,
	} )
	return input
end

-- Leave the cursor and selection alone in the editor the player is typing in.
function Bags.SyncSearchText( text )
	if search and search.widget:IsValid() and search.getText() ~= text then search.setText( text ) end
	if depositSearch and depositSearch.widget:IsValid() and depositSearch.getText() ~= text then
		depositSearch.setText( text )
	end
end

local function placeSearch( field, x, y )
	field:SetPlacementPlain( { alignX = WIDGET_ALIGN_LOW, posX = x, highPosX = 0, posY = y } )
end

-- Create the edit line under our own panel before attaching it to the client.
function Bags.SetDepositSearch( parent, x, y )
	if depositField then
		if depositSearch then Widgets.UiClearByWidget( depositSearch.widget ) end
		if depositField:IsValid() then depositField:DestroyWidget() end
		depositField, depositSearch = nil, nil
	end
	if not parent then return false end
	if not searchField then Bags.BindBagsView() end
	if not searchField or not searchField:IsValid() then return false end
	local field = mainForm:CreateChildByDesc( searchField:GetWidgetDesc() )
	field:SetName( "MuiDepositSearch" )
	local input = makeSearch( field )
	if not input then field:DestroyWidget(); return false end
	depositField, depositSearch = field, input
	parent:AddChild( field )
	placeSearch( field, x, y )
	field:Show( true )
	return true
end

-- The stock-shape mode (BagsStock.lua) borrows the search box: it becomes a
-- child of `parent` at x, y (from its top left); parent = nil gives it back to
-- the bag window. Returns true when the box stands in `parent`.
function Bags.BagsSearchMove( parent, x, y )
	if not searchField and not Bags.bagOps and Bags.BindBagsView then Bags.BindBagsView() end
	if not searchField then return false end
	if parent then
		if not searchHome then
			searchHome = { parent = mainForm:GetChildUnchecked( "BagsFrame", false ),
				placement = searchField:GetPlacementPlain() }
		end
		local id = parent:GetInstanceId()
		if searchHome.host ~= id then
			parent:AddChild( searchField )
			searchHome.host = id
		end
		placeSearch( searchField, x, y )
		return true
	end
	if searchHome then
		Bags.BagsSearchBlur()
		if searchHome.parent then searchHome.parent:AddChild( searchField ) end
		searchField:SetPlacementPlain( searchHome.placement )
		searchHome = nil
	end
	return false
end

function Bags.BagsSearchBlur()
	if search then search.widget:SetFocus( false ) end
end

-- Descs of the level text, the time-left plate and the shade of a cell: the
-- stock-shape mode puts clones of them on the stock slots. nil without the
-- templates.
function Bags.BagsOverlayDescs()
	if not slotTemplate and not Bags.bagOps and Bags.BindBagsView then Bags.BindBagsView() end
	-- Asked for by that mode only: our own window does not pay for them.
	if not overlayDescs and slotTemplate then
		overlayDescs = { level = slotTemplate:GetChildChecked( "BagSlotLevel", false ):GetWidgetDesc(),
			temp = slotTemplate:GetChildChecked( "BagSlotTemp", false ):GetWidgetDesc(),
			shade = slotTemplate:GetChildChecked( "BagSlotShade", false ):GetWidgetDesc() }
	end
	return overlayDescs
end

local function place( w, x, y, sizeX, sizeY )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	if x then p.posX, p.highPosX = x, x end
	if y then p.posY, p.highPosY = y, y end
	if sizeX then p.sizeX = sizeX end
	if sizeY then p.sizeY = sizeY end
	w:SetPlacementPlain( p )
end

-- Shift in a reaction's keyboard flags. The KBF_* globals are nil in an addon's
-- sandbox; Shift = 1 was seen in game (ModernDamageMeter), Ctrl and Alt were not.
local KB_SHIFT = rawget( _G, "KBF_SHIFT" ) or 1

local function shiftHeld( params )
	return bit.band( tonumber( params.kbFlags ) or 0, KB_SHIFT ) ~= 0
end

local askHover, askPick   -- the choice question's icons, defined with the panel

-- The slot a cell's reaction came from. Bank cells are clones of the same
-- template, so both windows answer the same reactions: the name tells them
-- apart.
local function slotOfSender( sender, prefix )
	if type( sender ) ~= "string" then return nil end
	local _, _, n = string.find( sender, "^" .. prefix .. "(%d+)$" )
	return n and tonumber( n ) - 1 or nil
end

function Bags.OnReactionMuiBagHover( params )
	if not params then return end
	local active = params.active and true or false
	local pick = slotOfSender( params.sender, ASK_PREFIX )
	if pick then askHover( pick + 1, active ); return end
	local slot = slotOfSender( params.sender, BAG_PREFIX )
	if slot then Bags.BagOnSlotHover( slot, active ); return end
	slot = slotOfSender( params.sender, BANK_PREFIX )
	if slot then Bags.BankOnSlotHover( slot, active ); return end
	slot = slotOfSender( params.sender, OVER_PREFIX )
	if slot then Bags.OverOnSlotHover( slot, active ) end
end

-- Wear / use is the bag's only: there is no quick click in the bank. A bank
-- cell still takes the click as the target of an item waiting to be used.
function Bags.OnReactionMuiBagRmb( params )
	if params and Bags.bagProbeOnClick then Bags.bagProbeOnClick( "rmb", params ) end
	if not params or not params.active then return end
	local shift = shiftHeld( params )   -- Shift + RMB splits a stack
	local slot = slotOfSender( params.sender, BAG_PREFIX )
	if slot then
		if shift then Bags.BagOnSlotSplit( slot ) else Bags.BagOnSlotRmb( slot ) end
		return
	end
	slot = slotOfSender( params.sender, BANK_PREFIX )
	if slot then
		if shift then Bags.BankOnSlotSplit( slot ) else Bags.BankOnSlotClick( slot ) end
		return
	end
	slot = slotOfSender( params.sender, OVER_PREFIX )
	if slot then Bags.OverOnSlotClick( slot, true ) end
end

-- Left click: only the target of a waiting item (dragging is DnD's).
function Bags.OnReactionMuiBagLmb( params )
	if params and Bags.bagProbeOnClick then Bags.bagProbeOnClick( "lmb", params ) end
	if not params or not params.active then return end
	local slot = slotOfSender( params.sender, BAG_PREFIX )
	if slot then Bags.BagOnSlotLmb( slot ); return end
	slot = slotOfSender( params.sender, BANK_PREFIX )
	if slot then Bags.BankOnSlotClick( slot ); return end
	slot = slotOfSender( params.sender, OVER_PREFIX )
	if slot then Bags.OverOnSlotClick( slot, false ); return end
	slot = slotOfSender( params.sender, ASK_PREFIX )
	if slot then askPick( slot + 1 ) end
end

function Bags.OnReactionMuiBagSort( params )
	if not params or not params.active then return end
	Bags.BagSortTop()
end

function Bags.OnReactionMuiBankSort( params )
	if not params or not params.active then return end
	Bags.BankSort()
end

-- The question panel (BagsCount): "how many?", "which one?" and "are you
-- sure?" before an item is used. One question at a time; a new one replaces
-- the one on screen. The answer's callback runs inside the button's mouse
-- reaction - the avatar.Use* calls it leads to work nowhere else.
--   count   - a slider from 1 to `max` with a step button at each end;
--   choice  - a button per option;
--   confirm - the item's own warning and two buttons.
-- The slider and the option buttons are made anew for every question.
local ASK_W = 260
---@class MuiQuestionControl
---@field widget WidgetSafe
---@field setValue function

---@class MuiBagQuestion
---@field frame? WidgetSafe
---@field title? TextViewSafe
---@field slider? MuiQuestionControl
---@field minus? MuiQuestionControl
---@field plus? MuiQuestionControl
---@field ok? MuiQuestionControl
---@field cancel? MuiQuestionControl
local ask = { frame = nil, title = nil, slider = nil, value = 1, max = 1, onOk = nil,
	minus = nil, plus = nil, ok = nil, cancel = nil, options = {},
	icons = {}, gifts = nil, onPick = nil, tip = false }

local function askTitle( text )
	ask.title:SetVal( "text", userMods.ToWString( text ) )
end

local function countPaint()
	askTitle( L.BAGS_COUNT .. " " .. ask.value .. " / " .. ask.max )
end

local function countClose()
	if not ask.frame then return end
	ask.onOk, ask.onPick = nil, nil
	if ask.tip then ask.tip = false; common.CallTooltip( false, nil ) end
	ask.frame:Show( false )
end

local function destroyAskWidget( widget )
	if widget:IsValid() then widget:DestroyWidget() end
end

local function askDrop( widget )
	if not widget:IsValid() then return end
	Widgets.UiClearByWidget( widget )
	widget:Show( false )
	-- A choice button can open the next question from its own reaction.
	Bags:Delay( 1, destroyAskWidget, widget )
end

-- Clear the panel for the next question: `mode` says which fixed buttons stay.
local function askReset( mode, height )
	if ask.slider then askDrop( ask.slider.widget ) end
	ask.slider = nil
	for _, o in ipairs( ask.options ) do askDrop( o.widget ) end
	ask.options = {}
	for _, w in pairs( ask.icons ) do askDrop( w ) end
	ask.icons, ask.gifts = {}, nil
	ask.minus.widget:Show( mode == "count" )
	ask.plus.widget:Show( mode == "count" )
	ask.ok.widget:Show( mode ~= "choice" )
	place( ask.ok.widget, nil, height - 34 )
	place( ask.cancel.widget, mode == "choice" and 81 or 134, height - 34 )
	place( ask.frame, nil, nil, ASK_W, height )
end

-- `fromSlider`: the slider already stands there - moving it from its own
-- reaction could fire the reaction again.
local function countSet( v, fromSlider )
	v = math.max( 1, math.min( ask.max, math.floor( (tonumber( v ) or 1) + 0.5 ) ) )
	ask.value = v
	if ask.slider and not fromSlider then ask.slider.setValue( v, true ) end
	countPaint()
end

local function countAsk( max, initial, onOk )
	if not ask.frame then return end
	askReset( "count", 100 )
	ask.max, ask.onOk = max, onOk
	ask.slider = Widgets.UiSlider( ask.frame, { x = 42, y = 38, w = 176, h = 16, min = 1, max = max, value = initial,
		onChange = function( v ) countSet( v, true ) end } )
	countSet( initial, true )
	ask.frame:Show( true )
end

askPick = function( k )
	local onPick = ask.onPick
	if not onPick then return end
	countClose()
	onPick( k )
end

-- The cursor over the icon of option k: the tooltip of the item it gives.
askHover = function( k, active )
	if not common.CallTooltip or TOOLTIP_ITEM == nil then return end
	local gift, w = ask.gifts and ask.gifts[ k ], ask.icons[ k ]
	if not (active and gift and w) then
		if ask.tip then ask.tip = false; common.CallTooltip( false, nil ) end
		return
	end
	ask.tip = true
	common.CallTooltip( true, { tooltip = TOOLTIP_ITEM, itemId = gift.id, rect = w:GetRealRect() } )
end

-- labels = { text ... } (cp1251); onPick( k ) gets the index of the pressed one.
-- gifts (or nil) = { [k] = { id, icon } }: the item option k gives - its icon
-- stands after the button, a bag cell that shows the item's tooltip and picks
-- the option like the button does.
local function choiceAsk( labels, onPick, gifts )
	if not ask.frame then return end
	askReset( "choice", 34 + #labels * 28 + 40 )
	ask.onOk, ask.onPick, ask.gifts = nil, onPick, gifts
	askTitle( L.BAGS_CHOICE )
	local indent = (gifts and next( gifts ) and slotDesc) and 28 or 0
	for k, text in ipairs( labels ) do
		local y = 34 + (k - 1) * 28
		local gift = indent > 0 and gifts[ k ]
		if gift and gift.icon then
			local w = ask.frame:CreateChildByDesc( slotDesc )
			w:SetName( ASK_PREFIX .. k )
			place( w, ASK_W - 12 - 24, y, 24, 24 )
			local icon = w:GetChildChecked( "BagSlotIcon", false )
			icon:SetBackgroundTexture( gift.icon )
			icon:Show( true )
			w:Show( true )
			ask.icons[ k ] = w
		end
		ask.options[ k ] = Widgets.UiButton( ask.frame, { x = 12, y = y, w = ASK_W - 24 - indent, h = 24,
			label = text, onClick = function() askPick( k ) end } )
	end
	ask.frame:Show( true )
end

local function confirmAsk( text, onOk )
	if not ask.frame then return end
	askReset( "confirm", 76 )
	ask.value, ask.onOk = 1, onOk
	askTitle( text )
	ask.frame:Show( true )
end

local function bindCount()
	local frame = mainForm:GetChildUnchecked( "BagsCount", false )
	local title = frame and frame:GetChildUnchecked( "BagsCountTitle", false )
	if not title then return end
	---@cast title TextViewSafe
	ask.frame, ask.title = frame, title
	ask.minus = Widgets.UiButton( frame, { x = 12,  y = 34, w = 24, h = 24, label = "-", onClick = function() countSet( ask.value - 1 ) end } )
	ask.plus  = Widgets.UiButton( frame, { x = 224, y = 34, w = 24, h = 24, label = "+", onClick = function() countSet( ask.value + 1 ) end } )
	ask.ok = Widgets.UiButton( frame, { x = 28, y = 66, w = 98, h = 24, label = L.BAGS_COUNT_OK, onClick = function()
		local onOk, value = ask.onOk, ask.value
		countClose()
		if onOk then onOk( value ) end
	end } )
	ask.cancel = Widgets.UiButton( frame, { x = 134, y = 66, w = 98, h = 24, label = L.BAGS_COUNT_CANCEL, onClick = countClose } )
end

-- The backend of one window. win = { frame, money (or nil), prefix (cell
-- names), dndKind (DND_* of the container), stockAddon, stockChild (the stock
-- window this one mirrors), hasSearch, sectionSort (a sort button per titled
-- section) }.
local function makeOps( win )
	local ops = {}
	local wtFrame, wtMoney = win.frame, win.money
	local cells    = {}   -- [i] = { w, icon, count, glow, st, ist, ... }
	local sections = {}   -- section title clones
	local sorters, sorterSec = {}, {}   -- their sort buttons (the bag's only), the section each sorts
	local cellCount = 0   -- cells in use (container size); the rest stay hidden
	local dndOn    = false
	local glowColor = nil
	local moneyText = nil
	local stockPlace = nil -- the stock window's own placement while it is parked

	-- The stock window is a child of the stock addon's form: ContextBag's "Bag",
	-- ContextDepositeBox's "MainPanel" (docs/stock-widget-trees.md). Asked for
	-- every time: the stock addon can be reloaded under us.
	local function stockWindow()
		if not win.stockAddon then return nil end   -- the overflow strip mirrors nothing
		local form = common.GetAddonMainForm( win.stockAddon )
		return form and form:GetChildUnchecked( win.stockChild, false ) or nil
	end

	-- DNDUnregister throws on a widget that was never registered, so each cell
	-- remembers its own state.
	local function cellDnd( c, i, on )
		if c.dnd == on then return end
		c.dnd = on
		if on then
			c.w:DNDRegister( (i - 1) * DND_CONTAINER_STEP + win.dndKind, false )
		else
			c.w:DNDUnregister()
		end
	end

	-- The stock window --------------------------------------------------------

	function ops.stockVisible()
		local w = stockWindow()
		return w ~= nil and w:IsVisible() or false
	end

	-- Park the stock window. In game (2026-10-08) only SetFade( 0 ) took it out
	-- of sight: moved off screen it was still seen, and Show( false ) does not
	-- hold - the stock code shows the window again. So it is faded, told to let
	-- the mouse through, and moved away as well in case the move does hold.
	-- Whatever placement it has when found on screen is the one to give back.
	function ops.stockHide()
		local w = stockWindow()
		if not w then return end
		w:SetFade( 0 )
		w:SetTransparentInput( true )
		local p = w:GetPlacementPlain()
		if type( p ) ~= "table" or p.posX == EXILE_X then return end
		stockPlace = { posX = p.posX, posY = p.posY, highPosX = p.highPosX, highPosY = p.highPosY }
		p.posX, p.highPosX = EXILE_X, EXILE_X
		w:SetPlacementPlain( p )
	end

	function ops.stockRestore()
		local saved = stockPlace
		stockPlace = nil
		local w = stockWindow()
		if not w then return end
		w:SetFade( 1 )
		w:SetTransparentInput( false )
		if not saved then return end
		local p = w:GetPlacementPlain()
		if type( p ) ~= "table" then return end
		p.posX, p.posY, p.highPosX, p.highPosY = saved.posX, saved.posY, saved.highPosX, saved.highPosY
		w:SetPlacementPlain( p )
	end

	-- The window -------------------------------------------------------------

	function ops.show( on )
		if not on and win.hasSearch then Bags.BagsSearchBlur() end
		wtFrame:Show( on )
	end

	function ops.setSize( w, h )
		place( wtFrame, nil, nil, w, h )
	end

	-- Where a strip stands inside its window.
	function ops.setOrigin( x, y )
		place( wtFrame, x, y )
	end

	function ops.setColors( frameBg, glow )
		if not win.noBackground then wtFrame:SetBackgroundColor( frameBg ) end
		glowColor = glow
		for _, c in ipairs( cells ) do c.glow:SetBackgroundColor( glow ) end
	end

	-- list = { { title = WString, y = number } ... }
	function ops.setHeaders( list )
		for k, h in ipairs( list ) do
			local w = sections[ k ]
			if not w then
				w = wtFrame:CreateChildByDesc( sectionDesc )
				w:SetName( "MuiBagSection" .. k )
				sections[ k ] = w
			end
			if h.title then w:SetVal( "text", h.title ) end
			place( w, nil, h.y )
			w:Show( h.title ~= nil )
			-- The section's own sort button, at the right end of its title.
			local btn = sorters[ k ]
			if not btn and win.sectionSort then
				btn = Widgets.UiButton( wtFrame, { x = 0, y = 0, w = SORT_W, h = 16, label = L.BAGS_SORT,
					onClick = function() Bags.BagSortSection( sorterSec[ k ] ) end } )
				sorters[ k ] = btn
			end
			if btn then
				sorterSec[ k ] = h.sec
				place( btn.widget, (h.width or 0) - 8 - SORT_W, h.y )
				btn.widget:Show( h.title ~= nil and h.sec ~= nil )
			end
		end
		for k = #list + 1, #sections do
			sections[ k ]:Show( false )
			if sorters[ k ] then sorters[ k ].widget:Show( false ) end
		end
	end

	function ops.setMoney( text )
		if not wtMoney or text == moneyText then return end
		moneyText = text
		wtMoney:SetVal( "text", userMods.ToWString( text ) )
	end

	function ops.setSearchText( text )
		if win.hasSearch and search then search.setText( text ) end
	end

	-- The stock item tooltip, anchored to the cell. common.CallTooltip is known
	-- from its card only: if the client does not have it (or TOOLTIP_ITEM), a
	-- hover shows nothing instead of throwing on every cell.
	function ops.tooltip( i, itemId )
		if not common.CallTooltip or TOOLTIP_ITEM == nil then return end
		local c = i and cells[ i ]
		if not c or not itemId then
			common.CallTooltip( false, nil )
			return
		end
		common.CallTooltip( true, { tooltip = TOOLTIP_ITEM, itemId = itemId, rect = c.w:GetRealRect() } )
	end

	-- Cells ------------------------------------------------------------------

	-- Make cells 1..n exist, a chunk per call; returns how many there are.
	function ops.ensureSlots( n )
		local made = 0
		while #cells < n and made < CELL_CHUNK do
			local i = #cells + 1
			local w = wtFrame:CreateChildByDesc( slotDesc )
			w:SetName( win.prefix .. i )
			local c = {
				w     = w,
				icon  = w:GetChildChecked( "BagSlotIcon",  false ),
				count = w:GetChildChecked( "BagSlotCount", false ),
				glow  = w:GetChildChecked( "BagSlotGlow",  false ),
				shade = w:GetChildChecked( "BagSlotShade", false ),
				cd    = w:GetChildChecked( "BagSlotCd",    false ),
				level = w:GetChildChecked( "BagSlotLevel", false ),
				mark  = w:GetChildChecked( "BagSlotMark",  false ),
				st = {}, ist = {},   -- last tint of the rim, of the icon
				shown = false, dnd = false,
			}
			if glowColor then c.glow:SetBackgroundColor( glowColor ) end
			c.shade:SetBackgroundColor( COLOR_SHADE )
			c.mark:SetBackgroundColor( COLOR_CURSE )
			cells[ i ] = c
			cellDnd( c, i, dndOn )
			made = made + 1
		end
		return #cells
	end

	-- Cells past the container's size are hidden; the others show once placed.
	function ops.setCount( n )
		cellCount = n
		for i = n + 1, #cells do
			local c = cells[ i ]
			if c.shown then c.shown = false; c.w:Show( false ) end
		end
	end

	function ops.placeSlot( i, x, y, size )
		local c = cells[ i ]
		if not c then return end
		if c.x ~= x or c.y ~= y or c.size ~= size then
			c.x, c.y, c.size = x, y, size
			place( c.w, x, y, size, size )
		end
		if not c.shown and i <= cellCount then c.shown = true; c.w:Show( true ) end
	end

	-- itemId nil = an empty slot; `color` is the rim (or the empty slot's fill).
	-- The cell's own colour is the rim around the icon; a dimmed cell shows it
	-- darkened by the same factor as the icon.
	local function applyRim( c )
		local color = c.rim
		if not color then return end
		if c.dim then
			local d = c.rimDim
			if not d then d = {}; c.rimDim = d end
			d.r, d.g, d.b = color.r * COLOR_DIM.r, color.g * COLOR_DIM.g, color.b * COLOR_DIM.b
			d.a = color.a
			color = d
		end
		E.Auras.SetBuffTint( c.w, c.st, color )
	end

	function ops.paintSlot( i, itemId, icon, count, color )
		local c = cells[ i ]
		if not c then return end
		c.rim = color
		applyRim( c )
		local hasIcon = itemId ~= nil and icon ~= nil
		if hasIcon and c.itemId ~= itemId then c.icon:SetBackgroundTexture( icon ) end
		c.itemId = itemId
		if c.hasIcon ~= hasIcon then c.hasIcon = hasIcon; c.icon:Show( hasIcon ) end
		local n = itemId ~= nil and count or 0
		if c.n ~= n then
			c.n = n
			if n > 1 then c.count:SetVal( "text", userMods.ToWString( tostring( n ) ) ) end
			c.count:Show( n > 1 )
		end
	end

	-- The icon's tint is the dimmer: a darkened, half-clear icon. The quality
	-- rim darkens with it - a bright rim around a dimmed icon reads as a match.
	function ops.setDim( i, on )
		local c = cells[ i ]
		if not c then return end
		E.Auras.SetBuffTint( c.icon, c.ist, on and COLOR_DIM or COLOR_PLAIN )
		if c.dim ~= on then
			c.dim = on
			applyRim( c )
		end
	end

	function ops.setGlow( i, on )
		local c = cells[ i ]
		if not c or c.glowOn == on then return end
		c.glowOn = on
		c.glow:Show( on )
	end

	-- The shade lies over the icon while the item is on cooldown or its slot
	-- is busy with the server.
	local function applyShade( c )
		local on = c.cdText ~= nil or c.busy == true
		if c.shadeOn ~= on then c.shadeOn = on; c.shade:Show( on ) end
	end

	-- text = the time left on the item's cooldown, nil = none.
	function ops.setCooldown( i, text )
		local c = cells[ i ]
		if not c or c.cdText == text then return end
		local had = c.cdText ~= nil
		c.cdText = text
		if text then c.cd:SetVal( "text", userMods.ToWString( text ) ) end
		if had ~= (text ~= nil) then c.cd:Show( text ~= nil ) end
		applyShade( c )
	end

	function ops.setBusy( i, on )
		local c = cells[ i ]
		if not c or c.busy == on then return end
		c.busy = on
		applyShade( c )
	end

	-- The top-left text: nil = none. `temp` = the time a temporary item has
	-- left: bright on a dark plate as wide as the text; else the item's level.
	function ops.setLevel( i, text, temp )
		local c = cells[ i ]
		if not c or (c.levelText == text and c.levelTemp == temp) then return end
		local lv, tm = (not temp) and text or nil, temp and text or nil
		if lv and c.lvShown ~= lv then c.level:SetVal( "text", userMods.ToWString( lv ) ) end
		if (c.lvShown ~= nil) ~= (lv ~= nil) then c.level:Show( lv ~= nil ) end
		-- The plate is looked up at the first time left: few cells ever show one.
		if tm and not c.temp then
			c.temp = c.w:GetChildChecked( "BagSlotTemp", false )
			c.temp:SetBackgroundColor( COLOR_TEMP )
			c.tempText = c.temp:GetChildChecked( "BagSlotTempText", false )
		end
		if tm and c.tmShown ~= tm then
			c.tempText:SetVal( "text", userMods.ToWString( tm ) )
			local p = c.temp:GetPlacementPlain()
			if type( p ) == "table" then
				p.sizeX = Bags.BagTempWidth( tm )
				c.temp:SetPlacementPlain( p )
			end
		end
		if c.temp and (c.tmShown ~= nil) ~= (tm ~= nil) then c.temp:Show( tm ~= nil ) end
		c.lvShown, c.tmShown = lv, tm
		c.levelText, c.levelTemp = text, temp
	end

	-- The "cursed" corner.
	function ops.setMark( i, on )
		local c = cells[ i ]
		if not c or c.markOn == on then return end
		c.markOn = on
		c.mark:Show( on )
	end

	function ops.setDnd( on )
		dndOn = on
		for i, c in ipairs( cells ) do cellDnd( c, i, on ) end
	end

	return ops
end

-- Bind the bag window and install bagOps. Leaves bagOps false when a template is
-- missing (an older XDB), and the module then stays off.
function Bags.BindBagsView()
	if Bags.bagOps or not mainForm then return end
	local frame = mainForm:GetChildUnchecked( "BagsFrame", false )
	if not frame then return end
	local title    = frame:GetChildUnchecked( "BagsTitle",       false )
	local label    = frame:GetChildUnchecked( "BagsSearchLabel", false )
	local field    = frame:GetChildUnchecked( "BagsSearch",      false )
	local sortBtn  = frame:GetChildUnchecked( "BagsSortBtn",     false )
	local money    = frame:GetChildUnchecked( "BagsMoney",       false )
	local slotTpl  = frame:GetChildUnchecked( "BagSlot",         false )
	local titleTpl = frame:GetChildUnchecked( "BagSectionTitle", false )
	if not (title and label and field and sortBtn and money and slotTpl and titleTpl) then return end

	-- Descs before the first clone (a clone inherits the template's name).
	slotDesc = slotTpl:GetWidgetDesc()
	slotTemplate = slotTpl
	searchField = field
	sectionDesc = titleTpl:GetWidgetDesc()
	slotTpl:Show( false )
	titleTpl:Show( false )

	title:SetVal( "text", userMods.ToWString( L.BAGS_TITLE ) )
	label:SetVal( "text", userMods.ToWString( L.BAGS_SEARCH ) )
	sortBtn:SetVal( "button_label", userMods.ToWString( L.BAGS_SORT ) )
	search = makeSearch( field )

	Bags:Reaction( "mui_bag_hover", Bags.OnReactionMuiBagHover )
	Bags:Reaction( "mui_bag_rmb", Bags.OnReactionMuiBagRmb )
	Bags:Reaction( "mui_bag_lmb", Bags.OnReactionMuiBagLmb )
	Bags:Reaction( "mui_bag_sort", Bags.OnReactionMuiBagSort )

	-- Dragged by its title, position kept by LibDnD. A dialog like Inspect
	-- and the settings form: it is not in the frames lock.
	if DnD and DnD.Init then DnD.Init( frame, title, true, false ) end

	Bags.bagOps = makeOps( { frame = frame, money = money, prefix = BAG_PREFIX, dndKind = DND_INVENTORY,
		stockAddon = "ContextBag", stockChild = "Bag", hasSearch = true, sectionSort = true } )
	-- Without the BagsCount template the question is not asked: one item goes.
	bindCount()
	Bags.bagOps.askCount = function( max, initial, onOk )
		if not ask.frame then onOk( 1 ); return end
		countAsk( max, initial, onOk )
	end
	-- Without the panel there is nobody to ask: the first option, and yes.
	Bags.bagOps.askChoice = function( labels, onPick, gifts )
		if not ask.frame then onPick( 1 ); return end
		choiceAsk( labels, onPick, gifts )
	end
	Bags.bagOps.askConfirm = function( text, onOk )
		if not ask.frame then onOk(); return end
		confirmAsk( text, onOk )
	end
	Bags.bagOps.closeCount = countClose
end

-- Bind the overflow strip of the bag window and install overOps. Runs after
-- bindBagsView; leaves overOps false when the BagsOverflow panel is missing.
function Bags.BindOverView()
	if Bags.overOps or not mainForm or not slotDesc then return end
	local frame = mainForm:GetChildUnchecked( "BagsFrame", false )
	local strip = frame and frame:GetChildUnchecked( "BagsOverflow", false )
	if not strip then return end
	Bags.overOps = makeOps( { frame = strip, money = nil, prefix = OVER_PREFIX, dndKind = DND_INVENTORY_OVERFLOW,
		stockAddon = nil, stockChild = nil, hasSearch = false, noBackground = true } )
end

-- Bind the bank window and install bankOps. Runs after bindBagsView (the cell
-- template is the bag window's); leaves bankOps false when BankFrame is missing.
function Bags.BindBankView()
	if Bags.bankOps or not mainForm or not slotDesc then return end
	local frame = mainForm:GetChildUnchecked( "BankFrame", false )
	if not frame then return end
	local title   = frame:GetChildUnchecked( "BankTitle",   false )
	local sortBtn = frame:GetChildUnchecked( "BankSortBtn", false )
	if not (title and sortBtn) then return end

	title:SetVal( "text", userMods.ToWString( L.BANK_TITLE ) )
	sortBtn:SetVal( "button_label", userMods.ToWString( L.BAGS_SORT ) )
	Bags:Reaction( "mui_bank_sort", Bags.OnReactionMuiBankSort )
	if DnD and DnD.Init then DnD.Init( frame, title, true, false ) end

	Bags.bankOps = makeOps( { frame = frame, money = nil, prefix = BANK_PREFIX, dndKind = DND_DEPOSITE,
		stockAddon = "ContextDepositeBox", stockChild = "MainPanel", hasSearch = false } )
end
