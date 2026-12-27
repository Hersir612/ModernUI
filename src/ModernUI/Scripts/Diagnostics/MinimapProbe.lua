-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: MinimapProbe — /mui mapprobe, phase 0 of the stock minimap in
-- our shape.
--
-- The way the bags went (BagsStock.lua): the stock window stays and does all
-- the work, and we only reshape it - the frame art goes, our background
-- comes, the parts take our sizes. The probe settles whether the stock
-- minimap (the managed addon "Minimap") lets itself be reshaped the same way:
--   * tree            - its widgets as they stand on the live client; all
--                       there is offline is the folder skeleton of an old
--                       client (/stockaddons/xdb/Minimap: Square and Circle
--                       forms, Map/MapEngine/Markers, Clock, Controls, Title);
--   * hide / show     - does a hidden part stay hidden;
--   * size / move     - does SetPlacementPlain hold, does the map scale with
--                       its panel;
--   * art / clip      - what cuts the map round: a layer of some widget (its
--                       colour goes clear) or the clipping of its content;
--   * attach          - can a widget of ours be a child of it, do its clicks
--                       reach us;
--   * status          - what the stock script has put back since (run it
--                       after a zone change, a zoom, Alt+Z, opening the menu);
--   * off             - everything back as it was.
-- A widget is named by its path from the form, "Square/Map"; the first name
-- may stand at any depth. One step per call: a step that throws must not hide
-- the others.
--
-- What the first tree told (2026-10-11, docs/stock-widget-trees.md): the form
-- holds two maps, Circle (shown) and Square (hidden, 300 x 300, with resize
-- grips and an opacity slider), each with its own Map/MapEngine, Controls and
-- Clock; the BtnMode of Circle's Controls is hidden. The stock script fills
-- only the shown one. Title (the zone, BtnMinimap, the channel) is apart.
--
-- The second and third runs (2026-10-11): Circle/Map stretched to 240 x 160
-- shows an oval - the round shape is the texture mask of that widget, and the
-- API has no call to change a mask; BtnMode, shown by hand, is not seen. The
-- stock MapEngine moved (AddChild) into a clipping panel of ours keeps being
-- driven by the stock script - MinimapStock.lua is built on that. A click on
-- a button of ours in the stock Circle reaches us.
--
-- Chat and mods.txt text here stays ASCII (mods.txt writes Cyrillic as '?').
--------------------------------------------------------------------------------

local STOCK_ADDON = "Minimap"
local TREE_BUDGET = 400
local TREE_DEPTH  = 6

local function say( msg )
	E.Formatting.ChatSay( "notice", "[map] " .. msg )
	common.LogInfo( "ModernUI", "[map] " .. msg )
end

local function log( msg )
	common.LogInfo( "ModernUI", "[map] " .. msg )
end

local function managedState()
	local addons = common.GetStateManagedAddons()
	if type( addons ) ~= "table" then return "?" end
	for _, a in ipairs( addons ) do
		if a and a.name == STOCK_ADDON then return tostring( a.state ) end
	end
	return "absent"
end

local function stockForm()
	return common.GetAddonMainForm( STOCK_ADDON )
end

local function visTag( w )
	return tostring( w:IsVisible() ) .. "/" .. tostring( w:IsVisibleEx() )
end

local function rectTag( w )
	local r = w:GetRealRect()
	if type( r ) ~= "table" then return "rect=?" end
	return string.format( "rect=%s,%s-%s,%s", tostring( r.x1 ), tostring( r.y1 ), tostring( r.x2 ), tostring( r.y2 ) )
end

local PLACE_FIELDS = { "posX", "posY", "highPosX", "highPosY", "sizeX", "sizeY",
	"alignX", "alignY", "sizingX", "sizingY" }

local function placeTag( w )
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return "placement=?" end
	return string.format( "pos=%s,%s high=%s,%s size=%sx%s align=%s,%s sizing=%s,%s",
		tostring( p.posX ), tostring( p.posY ), tostring( p.highPosX ), tostring( p.highPosY ),
		tostring( p.sizeX ), tostring( p.sizeY ), tostring( p.alignX ), tostring( p.alignY ),
		tostring( p.sizingX ), tostring( p.sizingY ) )
end

-- A layer: "-" none, "tex" a plain texture, "layer" one without (animated,
-- tiled, a colour only); with its alpha.
local function layerTag( has, tex, color )
	if not has then return "-" end
	local a = type( color ) == "table" and color.a
	return ( tex and "tex" or "layer" ) .. ( a and ( "@" .. tostring( a ) ) or "" )
end

local function widgetFacts( w )
	local out = { "vis=" .. visTag( w ), "prio=" .. tostring( w:GetPriority() ) }
	local hasBg, hasFg = w:HasBackground(), w:HasForeground()
	out[ #out + 1 ] = "bg=" .. layerTag( hasBg, hasBg and w:GetBackgroundTexture(), hasBg and w:GetBackgroundColor() )
	out[ #out + 1 ] = "fg=" .. layerTag( hasFg, hasFg and w:GetForegroundTexture(), hasFg and w:GetForegroundColor() )
	out[ #out + 1 ] = "clip=" .. tostring( w:IsClipContent() )
	if w.GetClassName then out[ #out + 1 ] = "class=" .. tostring( w:GetClassName() ) end
	if w.GetVariant then
		out[ #out + 1 ] = "variant=" .. tostring( w:GetVariant() ) .. "/" .. tostring( w:GetVariantCount() )
	end
	if w.GetFade then out[ #out + 1 ] = "fade=" .. tostring( w:GetFade() ) end
	out[ #out + 1 ] = placeTag( w )
	out[ #out + 1 ] = rectTag( w )
	return table.concat( out, " " )
end

-- "Square/Map": the first name at any depth, the rest child by child.
local function findWidget( path )
	local form = stockForm()
	if not form then say( "the stock minimap is not loaded (state " .. managedState() .. ")" ); return nil end
	if not path or path == "" or path == "." then return form end
	local w = form ---@type any
	local first = true
	for name in string.gmatch( path, "[^/]+" ) do
		w = w:GetChildUnchecked( name, first )
		first = false
		if not w then say( "no widget '" .. name .. "' on the way '" .. path .. "'" ); return nil end
	end
	return w
end

--------------------------------------------------------------------------------
-- tree [path] [depth]
--------------------------------------------------------------------------------

local function dumpTree( path, depthArg )
	local root = findWidget( path )
	if not root then return end
	local maxDepth = tonumber( depthArg ) or TREE_DEPTH
	log( "tree " .. ( path or "." ) .. " state=" .. managedState() .. " " .. widgetFacts( root ) )
	local budget = TREE_BUDGET
	local function walk( w, prefix, depth )
		if depth > maxDepth then return end
		local kids = w:GetNamedChildren()
		if type( kids ) ~= "table" then return end
		for _, c in ipairs( kids ) do
			if budget <= 0 then return end
			budget = budget - 1
			local name = tostring( c:GetName() )
			log( "tree " .. prefix .. name .. " " .. widgetFacts( c ) )
			-- the marks and the labels of the map are many and all alike
			if name == "Markers" or name == "Texts" then
				local n = c:GetNamedChildren()
				log( "tree " .. prefix .. "  (" .. ( type( n ) == "table" and #n or 0 ) .. " children, folded: tree " .. name .. ")" )
			else
				walk( c, prefix .. "  ", depth + 1 )
			end
		end
	end
	walk( root, "  ", 1 )
	if budget <= 0 then log( "tree TRUNCATED at " .. TREE_BUDGET .. " - dump a part: tree <path>" ) end
	say( "tree -> mods.txt (" .. ( TREE_BUDGET - budget ) .. " widgets)" )
end

--------------------------------------------------------------------------------
-- hide / show / size / move: what was changed is remembered, `status` compares
-- it with what stands now, `off` puts everything back.
--------------------------------------------------------------------------------

local changed = {}   -- [n] = { path, w, vis0, vis, orig = placement, set = { field = value }, bg0, fg0, clip0 }

local function record( path, w )
	for _, r in ipairs( changed ) do if r.path == path then r.w = w; return r end end
	local rec = { path = path, w = w, set = {} }
	changed[ #changed + 1 ] = rec
	return rec
end

local function probeShow( path, on )
	local w = findWidget( path )
	if not w then return end
	local rec = record( path, w )
	if rec.vis0 == nil then rec.vis0 = w:IsVisible() end
	rec.vis = on
	w:Show( on )
	say( ( on and "show " or "hide " ) .. path .. ": vis=" .. visTag( w ) )
end

local function probePlace( path, fields )
	local w = findWidget( path )
	if not w then return end
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then say( path .. " has no placement" ); return end
	local rec = record( path, w )
	if not rec.orig then
		rec.orig = {}
		for k, v in pairs( p ) do rec.orig[ k ] = v end
	end
	log( "place " .. path .. " was " .. placeTag( w ) )
	for k, v in pairs( fields ) do p[ k ] = v; rec.set[ k ] = v end
	w:SetPlacementPlain( p )
	say( "place " .. path .. ": " .. placeTag( w ) .. " " .. rectTag( w ) )
end

local CLEAR = { r = 1, g = 1, b = 1, a = 0 }

-- art <path>: the layers of a widget go clear (its children stay).
local function probeArt( path )
	local w = findWidget( path )
	if not w then return end
	local rec = record( path, w )
	local did = {}
	if w:HasBackground() then
		if not rec.bg0 then rec.bg0 = w:GetBackgroundColor() end
		w:SetBackgroundColor( CLEAR )
		did[ #did + 1 ] = "bg"
	end
	if w:HasForeground() then
		if not rec.fg0 then rec.fg0 = w:GetForegroundColor() end
		w:SetForegroundColor( CLEAR )
		did[ #did + 1 ] = "fg"
	end
	say( "art " .. path .. ": cleared " .. ( #did > 0 and table.concat( did, "+" ) or "nothing - it has no layers" ) )
end

local function probeClip( path, how )
	local w = findWidget( path )
	if not w then return end
	local rec = record( path, w )
	if rec.clip0 == nil then rec.clip0 = w:IsClipContent() end
	w:SetClipContent( how ~= "off" )
	say( "clip " .. path .. ": was " .. tostring( rec.clip0 ) .. " now " .. tostring( w:IsClipContent() ) )
end

-- "200x150" -> 200, 150
local function pair( s )
	local a, b = string.match( s or "", "^(-?%d+)[x,](-?%d+)$" )
	return tonumber( a ), tonumber( b )
end

local function probeStatus()
	local form = stockForm()
	say( "status: state=" .. managedState() .. " form " .. ( form and widgetFacts( form ) or "nil" )
		.. " useStockMinimap=" .. tostring( E.Config.profile and E.Config.profile.useStockMinimap ) )
	local st = E.Minimap.MinimapStockStat and E.Minimap.MinimapStockStat()
	if st then
		say( "status: skin on=" .. tostring( st.on ) .. " key=" .. tostring( st.key ) .. " applies=" .. st.applies
			.. " resets=" .. st.resets .. " shows=" .. st.shows .. " changed=" .. st.changed )
	end
	for _, r in ipairs( changed ) do
		if not r.w:IsValid() then
			say( "status: " .. r.path .. " - widget is gone" )
		else
			local diff = {}
			if r.vis ~= nil and r.w:IsVisible() ~= r.vis then
				diff[ #diff + 1 ] = "vis " .. tostring( r.vis ) .. "->" .. tostring( r.w:IsVisible() )
			end
			local p = r.w:GetPlacementPlain()
			for _, k in ipairs( PLACE_FIELDS ) do
				if r.set[ k ] ~= nil and type( p ) == "table" and p[ k ] ~= r.set[ k ] then
					diff[ #diff + 1 ] = k .. " " .. tostring( r.set[ k ] ) .. "->" .. tostring( p[ k ] )
				end
			end
			say( "status: " .. r.path .. ( #diff == 0 and " holds" or ( " PUT BACK: " .. table.concat( diff, ", " ) ) )
				.. " " .. rectTag( r.w ) )
		end
	end
end

--------------------------------------------------------------------------------
-- attach <path>: a button of ours as a child of a stock widget.
--------------------------------------------------------------------------------

local attached = nil   ---@type table?  uiButton state

local function attachDrop()
	if not attached then return end
	E.Widgets.UiClearByWidget( attached.widget )
	if attached.widget:IsValid() then attached.widget:DestroyWidget() end
	attached = nil
end

local function probeAttach( path )
	if path == "status" then
		if not attached then
			say( "attach: nothing attached" )
		elseif not attached.widget:IsValid() then
			say( "attach: the widget is gone (destroyed by the stock addon?)" )
		else
			say( "attach: valid vis=" .. visTag( attached.widget ) .. " " .. rectTag( attached.widget ) )
		end
		return
	end
	local parent = findWidget( path )
	if not parent then return end
	attachDrop()
	local clicks = 0
	local st = E.Widgets.UiButton( mainForm, { x = 4, y = 4, w = 60, h = 20, label = "MUI", onClick = function()
		clicks = clicks + 1
		say( "attach: click " .. clicks .. " reached the addon" )
	end } )
	if not st then say( "attach: no button template" ); return end
	attached = st
	log( "attach: made, AddChild next" )
	parent:AddChild( st.widget )
	st.widget:Show( true )
	say( "attach: AddChild done vis=" .. visTag( st.widget ) .. " " .. rectTag( st.widget )
		.. " parent " .. rectTag( parent ) )
end

local function probeOff()
	attachDrop()
	for _, r in ipairs( changed ) do
		if r.w:IsValid() then
			if r.orig then r.w:SetPlacementPlain( r.orig ) end
			if r.vis0 ~= nil then r.w:Show( r.vis0 ) end
			if r.bg0 then r.w:SetBackgroundColor( r.bg0 ) end
			if r.fg0 then r.w:SetForegroundColor( r.fg0 ) end
			if r.clip0 ~= nil then r.w:SetClipContent( r.clip0 ) end
		end
	end
	say( "off: " .. #changed .. " widget(s) put back" )
	changed = {}
end

function E.Diagnostics.DiagMapProbe( sub, a, b )
	if sub == "" or sub == nil or sub == "status" then
		probeStatus()
	elseif sub == "tree" then
		dumpTree( a, b )
	elseif sub == "hide" or sub == "show" then
		probeShow( a or "", sub == "show" )
	elseif sub == "size" then
		local x, y = pair( b )
		if not x then say( "size <path> <W>x<H>" ); return end
		probePlace( a, { sizeX = x, sizeY = y } )
	elseif sub == "move" then
		local x, y = pair( b )
		if not x then say( "move <path> <X>x<Y>" ); return end
		probePlace( a, { posX = x, posY = y } )
	elseif sub == "art" then
		probeArt( a or "" )
	elseif sub == "clip" then
		probeClip( a or "", b )
	elseif sub == "attach" then
		probeAttach( a )
	elseif sub == "off" then
		probeOff()
	else
		say( "subs: status | tree [path] [depth] | hide <path> | show <path> | size <path> <W>x<H> | "
			.. "move <path> <X>x<Y> | art <path> | clip <path> on|off | attach <path>|status | off   (path: Square/Map, '.' = the form)" )
	end
end
