-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Minimap = E.Minimap

--------------------------------------------------------------------------------
-- MinimapStock.lua — the stock minimap in our shape.
--
-- The way the bags went (BagsStock.lua): the stock addon stays and does all
-- the work - the map, the marks, the zoom, the detectors, the clock - and this
-- file only reshapes it: the round map becomes a rectangle on our background,
-- the zone line stands over it, the buttons and the clock under it.
--
-- What the probes settled (/mui mapprobe, 2026-10-11; the tree is in
-- docs/stock-widget-trees.md):
--   * the stock form holds two maps, Circle (the one shown) and Square
--     (hidden; its mode button is not to be had), each with its own
--     Map -> MapEngine, Controls and Clock; Title - the zone line - is a child
--     of the form beside them;
--   * the round shape is the texture mask of Circle/Map: it cuts that widget
--     and all its children, and no call changes a mask. So the stock MapEngine
--     is moved (AddChild) out of Map into a clipping panel of ours, a child of
--     Circle; the stock script goes on moving and filling it there - it keeps
--     the avatar in the middle of the engine's parent, whatever its size;
--   * SetPlacementPlain on the stock widgets holds, a widget of ours can be a
--     child of the stock form and its clicks reach us.
--   * in game, 2026-10-11: the stock script shows Map again on its own, and
--     Map without its engine is its bare round backdrop - over our rectangle
--     it reads as a round frame with a map that no longer redraws inside. So
--     Map's back layer is cleared too, and the poll hides Map again;
--   * the clock stands between the two groups of buttons, not in the middle
--     of the map: at 200 wide the middle is under the pin button.
-- Not known yet: what a zone change, a reload of the stock addon or its
-- Square mode put back - so a poll looks, puts ours back and counts how often
-- (/mui mapprobe status).
--
-- On with settings.minimapStockSkin while the stock minimap is in use
-- (settings.useStockMinimap).
--------------------------------------------------------------------------------

local STOCK_ADDON = "Minimap"
local POLL_MS     = 500
local TEMPLATE    = "MinimapStockClip"
-- The rim around the map; the zone line over it; the buttons and the clock
-- under it.
local PAD, HEAD_H, FOOT_H = 4, 28, 28
-- A stock button of Controls and the gap between two.
local BTN, BTN_GAP = 25, 2
-- The stock clock (Clock: 60 x 20).
local CLOCK_H = 20
-- Title keeps its zone text (Location) 64 short of its own right edge - room
-- for the round map it used to stand beside - and 6 under its top.
local TITLE_TEXT_RIGHT, TITLE_TEXT_TOP, TITLE_TEXT_H = 64, 6, 28
local COLOR_FRAME = { r = 0.06, g = 0.06, b = 0.06, a = 0.90 }
local COLOR_MAP   = { r = 0.00, g = 0.00, b = 0.00, a = 0.60 }
local CLEAR       = { r = 1, g = 1, b = 1, a = 0 }
local ALIGN_LOW   = rawget( _G, "WIDGET_ALIGN_LOW" ) or 0
local ALIGN_HIGH  = rawget( _G, "WIDGET_ALIGN_HIGH" ) or 1
local ALIGN_BOTH  = rawget( _G, "WIDGET_ALIGN_BOTH" ) or 3

local skin = {
	on = false, gen = 0,
	saved = {},        -- [name] = { w, orig = placement, want = { field = value } }
	frame = nil,       -- our background, a child of the stock Circle
	clip = nil,        -- our clipping panel with the stock MapEngine in it
	engine = nil, map = nil, mapBg = nil,
	title = nil, titleBg = nil, titlePrio = nil,
	key = nil,
	applies = 0, resets = 0, shows = 0,
}

local function valid( w )
	return w and w:IsValid()
end

-- A stock widget takes our placement; what it had is kept for restore().
local function put( name, w, fields )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local rec = skin.saved[ name ]
	if not rec then
		local orig = {}
		for k, v in pairs( p ) do orig[ k ] = v end
		rec = { orig = orig }
		skin.saved[ name ] = rec
	end
	rec.w, rec.want = w, fields
	for k, v in pairs( fields ) do p[ k ] = v end
	w:SetPlacementPlain( p )
end

-- Has the stock script put a placement of its own back?
local function moved()
	for _, rec in pairs( skin.saved ) do
		if not valid( rec.w ) then return true end
		local p = rec.w:GetPlacementPlain()
		if type( p ) ~= "table" then return true end
		for k, v in pairs( rec.want ) do
			if p[ k ] ~= v then return true end
		end
	end
	return false
end

local function makePanel( parent, prio, color )
	local tpl = mainForm:GetChildUnchecked( TEMPLATE, false )
	if not tpl then return nil end
	local w = mainForm:CreateChildByDesc( tpl:GetWidgetDesc() )
	parent:AddChild( w )
	w:SetPriority( prio )
	w:SetBackgroundColor( color )
	w:Show( true )
	return w
end

local function restore()
	-- The engine goes home first: the panel it sits in is destroyed below.
	if valid( skin.engine ) and valid( skin.map ) then
		skin.map:AddChild( skin.engine )
		if skin.mapBg then skin.map:SetBackgroundColor( skin.mapBg ) end
		skin.map:Show( true )
	end
	skin.engine, skin.map, skin.mapBg = nil, nil, nil
	for _, rec in pairs( skin.saved ) do
		if valid( rec.w ) then rec.w:SetPlacementPlain( rec.orig ) end
	end
	skin.saved = {}
	if valid( skin.title ) then
		if skin.titleBg then skin.title:SetBackgroundColor( skin.titleBg ) end
		if skin.titlePrio then skin.title:SetPriority( skin.titlePrio ) end
	end
	skin.title, skin.titleBg, skin.titlePrio = nil, nil, nil
	if valid( skin.clip ) then skin.clip:DestroyWidget() end
	if valid( skin.frame ) then skin.frame:DestroyWidget() end
	skin.clip, skin.frame, skin.key = nil, nil, nil
end

local function apply( form, circle, mapW, mapH )
	local map      = circle:GetChildUnchecked( "Map", false )
	local controls = circle:GetChildUnchecked( "Controls", false )
	local clock    = circle:GetChildUnchecked( "Clock", false )
	local title    = form:GetChildUnchecked( "Title", false )
	if not map then return end
	skin.applies = skin.applies + 1
	local fullW, fullH = mapW + 2 * PAD, HEAD_H + mapH + FOOT_H

	put( "Circle", circle, { sizeX = fullW, sizeY = fullH } )

	-- Our background under everything in Circle, the clipping panel over it.
	if not valid( skin.frame ) then
		skin.frame = makePanel( circle, -2, COLOR_FRAME )
		if not skin.frame then return end
	end
	local p = skin.frame:GetPlacementPlain()
	p.alignX, p.alignY = ALIGN_BOTH, ALIGN_BOTH
	p.posX, p.highPosX, p.posY, p.highPosY, p.sizeX, p.sizeY = 0, 0, 0, 0, 0, 0
	skin.frame:SetPlacementPlain( p )
	if not valid( skin.clip ) then
		skin.clip = makePanel( circle, -1, COLOR_MAP )
		if not skin.clip then return end
		skin.clip:SetClipContent( true )
	end
	p = skin.clip:GetPlacementPlain()
	p.alignX, p.alignY = ALIGN_LOW, ALIGN_LOW
	p.posX, p.highPosX, p.posY, p.highPosY, p.sizeX, p.sizeY = PAD, 0, HEAD_H, 0, mapW, mapH
	skin.clip:SetPlacementPlain( p )

	-- The stock engine out from under the round mask. Found in Map: the
	-- first time, or the stock addon has made a new one.
	local engine = map:GetChildUnchecked( "MapEngine", false )
	if engine then
		skin.engine, skin.map = engine, map
		skin.clip:AddChild( engine )
		-- Map without its engine is a bare round backdrop.
		if not skin.mapBg and map:HasBackground() then
			skin.mapBg = map:GetBackgroundColor()
			map:SetBackgroundColor( CLEAR )
		end
	end
	map:Show( false )

	-- The buttons: the map and the detectors left under the map, the pin
	-- and the zoom right; the clock between them.
	if controls then
		put( "Controls", controls, { sizeX = fullW, sizeY = fullH } )
		local y = HEAD_H + mapH + math.floor( (FOOT_H - BTN) / 2 )
		local step = BTN + BTN_GAP
		local at = {
			BtnShowMap = PAD, BtnDetectors = PAD + step,
			BtnZoomIn = fullW - PAD - BTN, BtnZoomOut = fullW - PAD - BTN - step,
			BtnPin = fullW - PAD - BTN - 2 * step,
		}
		for name, x in pairs( at ) do
			local btn = controls:GetChildUnchecked( name, false )
			if btn then put( name, btn, { alignX = ALIGN_LOW, alignY = ALIGN_LOW, posX = x, posY = y } ) end
		end
	end
	if clock then
		-- Centred by its own alignment, so posX is the way from the middle
		-- of Circle to the middle of the gap between the button groups.
		local gapLeft  = PAD + 2 * BTN + BTN_GAP
		local gapRight = fullW - PAD - 3 * BTN - 2 * BTN_GAP
		put( "Clock", clock, { posX = math.floor( (gapLeft + gapRight - fullW) / 2 ),
			highPosY = math.floor( (FOOT_H - CLOCK_H) / 2 ) } )
	end

	-- The zone line into the head: its text ends at the map's right edge.
	if title then
		local at = skin.saved.Circle.want and circle:GetPlacementPlain()
		if type( at ) == "table" then
			put( "Title", title, {
				alignX = ALIGN_HIGH, alignY = ALIGN_LOW,
				highPosX = (at.highPosX or 0) + PAD - TITLE_TEXT_RIGHT,
				posY = (at.posY or 0) + math.floor( (HEAD_H - TITLE_TEXT_H) / 2 ) - TITLE_TEXT_TOP,
			} )
		end
		if not skin.title then
			skin.title = title
			if title:HasBackground() then
				skin.titleBg = title:GetBackgroundColor()
				title:SetBackgroundColor( CLEAR )
			end
			-- Over Circle and our background in it: the two were side by
			-- side and shared a priority.
			skin.titlePrio = title:GetPriority()
			title:SetPriority( skin.titlePrio + 1 )
		end
	end
end

local function poll( gen )
	if gen ~= skin.gen then return end
	-- The next look is booked first: an error below must not stop the poll.
	Minimap:Delay( POLL_MS, poll, gen )
	local form = common.GetAddonMainForm( STOCK_ADDON )
	local circle = form and form:GetChildUnchecked( "Circle", false )
	if not circle then
		-- The stock addon is not loaded (or was reloaded): what we held
		-- went with it.
		if skin.key then skin.saved, skin.key = {}, nil end
		return
	end
	-- The stock Square mode: not ours to shape.
	if not circle:IsVisible() then return end
	local mapW = tonumber( Config.profile.minimapStockWidth ) or 220
	local mapH = tonumber( Config.profile.minimapStockHeight ) or 160
	local key = mapW .. "x" .. mapH
	local engineOut = valid( skin.engine ) and valid( skin.clip )
	if key ~= skin.key then
		skin.key = key
		apply( form, circle, mapW, mapH )
	elseif not engineOut or moved() then
		skin.resets = skin.resets + 1
		apply( form, circle, mapW, mapH )
	elseif valid( skin.map ) and skin.map:IsVisible() then
		-- The stock script shows its Map again (a zoom, a zone).
		skin.shows = skin.shows + 1
		skin.map:Show( false )
	end
end

-- Follow the settings: E:AvatarSetup, applyAllRefresh, a profile switch.
function Minimap.ApplyMinimapStockSettings()
	local want = Config.profile and Config.profile.useStockMinimap and Config.profile.minimapStockSkin
		and avatar.IsExist() and true or false
	if want == skin.on then return end
	skin.on = want
	skin.gen = skin.gen + 1
	if want then poll( skin.gen ) else restore() end
end

-- The addon is unloading (Init.lua's finaliser).
function Minimap.MinimapStockShutdown()
	if not skin.on then return end
	skin.on = false
	skin.gen = skin.gen + 1
	restore()
end

function Minimap.MinimapStockStat()
	local n = 0
	for _ in pairs( skin.saved ) do n = n + 1 end
	return { on = skin.on, applies = skin.applies, resets = skin.resets, shows = skin.shows, changed = n, key = skin.key }
end
