-- SPDX-License-Identifier: GPL-3.0-or-later

local Inspect = E.Inspect

--------------------------------------------------------------------------------
-- ModernUI :: Inspect popup
--
-- Compares player vs target as a side-by-side table. The window is an AceGUI
-- Frame (title, status line, close button, drag bar, Esc) with a ScrollFrame
-- inside; the rows are our own clones pushed into the ScrollFrame's container,
-- because an AceGUI Label carries neither a colour nor an icon: stat lines are
-- clones of InspectStatRow (4 column TextViews), item headers of InspectItemRow,
-- section headers of InspectHeadRow (the AceGUI Heading text format).
--------------------------------------------------------------------------------

-- The data side (equipment snapshot, comparison rows) lives in InspectModel.lua;
-- this file owns the popup's state and its widgets.

-- LibGS event-cache: the last LIBGS_GEARSCORE_AVAILABLE params per unit, so the
-- target frame line (TargetInfoLine) can read a target's GS/patron/runes/artifact
-- after auto-inspection even when the inspect window is closed. Wiped wholesale
-- past 64 entries — inspect data is transient, precision eviction isn't worth it.
local libgsCache  = {}
local libgsCacheN = 0

function Inspect.CacheLibGSParams( params )
	Inspect:SendMessage( "MUI_GEAR_UPDATED", params )
	if not params or not params.unitId then return end
	if not libgsCache[ params.unitId ] then
		libgsCacheN = libgsCacheN + 1
		if libgsCacheN > 64 then libgsCache = {}; libgsCacheN = 1 end
	end
	libgsCache[ params.unitId ] = params
end

function Inspect.GetLibGSParams( unitId )
	return unitId and libgsCache[ unitId ] or nil
end

-- The inspect lock is on this unit right now, so its equipment can be read.
-- Reading a foreign unit's equipment outside the lock makes the client log
-- "equipment not found for unit ...", and the inspect calls themselves log on
-- maps where inspect is forbidden — hence the quiet predicates first.
local function isEquipReadable( unitId )
	if not unitId or not avatar.IsInspectAllowed() then return false end
	if not avatar.IsTargetInspected() then return false end
	local info = avatar.GetInspectInfo()
	local who = type( info ) == "table" and info.playerId or nil
	-- playerId may be missing from the info; the inspect is always on the target
	if who == nil then who = avatar.GetTarget() end
	return who == unitId
end

-- The open window: { frame = AceGUI Frame, scroll = AceGUI ScrollFrame }, nil
-- while closed. Its position is remembered for the next open.
local win = nil
local winPos = { x = 500, y = 120 }
local WIN_W, WIN_H = 466, 600
local ROW_H = { stat = 18, item = 38, head = 24 }

-- Only this adapter knows AceGUI's native scroll fields. A pooled
-- container can return to a different owner between two opens.
local function scrollHost( window, contentH )
	local stub = window and window.scroll and window.scroll.frame
	local host = stub and stub.real
	if not host or stub._parked or (host.IsValid and not host:IsValid()) then return nil end
	if window.host and window.host ~= host then return nil end
	window.host = host
	local bar = stub._scrollBar
	if contentH and bar and (not bar.IsValid or bar:IsValid()) then
		bar:Show( contentH > (stub.h or 0) + 1 )
	end
	return host
end

-- Row clones are kept and reused: a full list is two hundred rows, and it is
-- rebuilt on every target change while the popup is open. One grow-only pool
-- per template; a row lives on mainForm and is an element of the container
-- only while shown (T2B keeps a slot for a hidden element).
local pools = { stat = {}, item = {}, head = {} }
local descs = {}

local function clearInspectRows()
	local c = scrollHost( win, 0 )
	if c then c:RemoveItems() end
	for _, pool in pairs( pools ) do
		for _, row in ipairs( pool ) do row:Show( false ) end
	end
	return c
end

local function fmtNum( n )
	if not n then return "" end
	if type( n ) == "string" then return n end  -- ready text (rune ranks, patron rank)
	if n == math.floor( n ) then return tostring( math.floor( n ) ) end
	return string.format( "%.1f", n )
end

local function setText( w, text, class )
	if not w then return end
	w:SetVal( "text", userMods.ToWString( text ) )
	w:SetClassVal( "color", class )
end

-- A reused row keeps what the previous use left, so every field is set every time.
local function fillStatRow( row, r )
	setText( row:GetChildChecked( "InspectStatName", false ), tostring( r.label or "" ),
		r.hl and "ColorWarmYellow" or "ColorWhite" )
	local tW = row:GetChildChecked( "InspectStatT", false )
	local dW = row:GetChildChecked( "InspectStatD", false )
	setText( row:GetChildChecked( "InspectStatP", false ), fmtNum( r.p ), "ColorWhite" )
	if r.t == nil then
		setText( tW, "—", "ColorGray60" )
	else
		setText( tW, fmtNum( r.t ), r.tClass or "ColorWhite" )
	end
	local d = r.d
	if d and d > 0 then
		setText( dW, "+" .. fmtNum( d ), "ColorGreen" )
	elseif d and d < 0 then
		setText( dW, fmtNum( d ), "ColorRed" )
	else
		setText( dW, "", "ColorWhite" )
	end
end

local function fillHeadRow( row, r )
	local w = row:GetChildChecked( "InspectHeadText", false )
	if w then w:SetVal( "text", userMods.ToWString( tostring( r.label or "" ) ) ) end
end

local function fillItemRow( row, r )
	local function side( iconName, textName, name, icon, style )
		local iconW = row:GetChildChecked( iconName, false )
		-- nil clears the icon the previous use left
		if iconW then iconW:SetBackgroundTexture( icon ) end
		-- 'Goods' is the white of the quality palette
		setText( row:GetChildChecked( textName, false ), name or "—", name and style or "Goods" )
	end
	side( "InspectItemIconP", "InspectItemNameP", r.pName, r.pIcon, r.pStyle )
	side( "InspectItemIconT", "InspectItemNameT", r.tName, r.tIcon, r.tStyle )
end

-- InspectForm is never shown: it only holds the row templates.
function Inspect.BindInspectStats()
	if not Inspect.wtInspectForm then return end
	for kind, name in pairs( { stat = "InspectStatRow", item = "InspectItemRow", head = "InspectHeadRow" } ) do
		local proto = Inspect.wtInspectForm:GetChildChecked( name, false )
		if proto then descs[ kind ] = proto:GetWidgetDesc() end
	end
	Inspect.wtInspectForm:Show( false )
end

local function acquireRow( kind, n )
	local row = pools[ kind ][ n ]
	if not row and descs[ kind ] and mainForm then
		-- created on mainForm, not on the container: a child of the container is
		-- not one of its elements, and only elements scroll (PushBack below).
		-- The AceGUI backend uses CreateWidgetByDesc here, which the client has
		-- deprecated.
		row = mainForm:CreateChildByDesc( descs[ kind ] )
		pools[ kind ][ n ] = row
	end
	return row
end


local function renderStats( rows )
	local c = clearInspectRows()
	if not c then return end
	local FILL = { stat = fillStatRow, item = fillItemRow, head = fillHeadRow }
	local used = { stat = 0, item = 0, head = 0 }
	local height = 0
	for _, r in ipairs( rows ) do
		local kind = r.item and "item" or r.sep and "head" or "stat"
		used[ kind ] = used[ kind ] + 1
		local row = acquireRow( kind, used[ kind ] )
		if row then
			FILL[ kind ]( row, r )
			row:Show( true )
			c:PushBack( E.Formatting.RawWidget( row ) )
			height = height + ROW_H[ kind ]
		end
	end
	c:ForceReposition()
	scrollHost( win, height )
end

-- The unit the popup's own (fallback) inspect was started on, until the engine
-- reports it finished. Outlives the popup: an inspect started by us has to be
-- ended by us, or LibGS waits for EVENT_INSPECT_FINISHED forever.
local ownInspect = nil

function Inspect.HideInspect()
	Inspect.InspectAcquire( Inspect.inspectState.acq, "close" )
	Inspect.inspectState.active   = false
	Inspect.inspectState.targetId = nil
	Inspect.inspectState.mine, Inspect.inspectState.theirs = nil, nil
	Inspect.inspectState.dirty    = false
	clearInspectRows()
	E.Auras.HideBuffTooltip()
	local w = win
	if not w then return end
	-- nil first: releasing the frame fires nothing, but the close button and Esc
	-- get here through the frame's OnClose
	win = nil
	local stub = w.frame.frame
	if stub and stub.x then winPos.x, winPos.y = stub.x, stub.y end
	local AceGUI = LibStub( "AceGUI-Allods", true )
	if AceGUI then AceGUI:Release( w.frame ) end
end

-- The AceGUI window; false when the toolkit has no host (nothing to draw on).
local function openWindow()
	if win then
		if scrollHost( win ) then return true end
		Inspect.HideInspect()
	end
	local AceGUI = LibStub and LibStub( "AceGUI-Allods", true )
	local be = AceGUI and AceGUI.AllodsBackend
	if not (AceGUI and be) then return false end
	local f = AceGUI:Create( "Frame" )
	f:SetWidth( WIN_W ); f:SetHeight( WIN_H ); f:SetLayout( "Fill" )
	f.LayoutAutoHeight = false
	local window = { frame = f }
	f:SetCallback( "OnClose", function() if win == window then Inspect.HideInspect() end end )
	-- Materialize the frame BEFORE adding children (see ProfileShare.lua).
	be:Open( f )
	f:SetPosition( winPos.x, winPos.y )
	local s = AceGUI:Create( "ScrollFrame" )
	f:AddChild( s )
	f:DoLayout()
	window.scroll = s
	if not scrollHost( window ) then
		AceGUI:Release( f )
		return false
	end
	win = window
	-- the size grip: the list keeps its width, the viewport follows the window
	f:SetCallback( "OnResizeStop", function()
		if win ~= window or not scrollHost( window ) then return end
		f:DoLayout()
		Inspect.inspectState.dirty = Inspect.inspectState.theirs ~= nil
		Inspect.RefreshInspectStats()
	end )
	return true
end

-- Data only, no widgets: LibGS calls this from inside its inspect cycle, where
-- an error would leave the inspect open (see GS.OnInspectData in LibGS.lua).
local function takeSnapshot()
	local id = Inspect.inspectState.targetId
	Inspect.inspectState.mine   = Inspect.InspectSnapshot( avatar.GetId() )
	Inspect.inspectState.theirs = Inspect.InspectSnapshot( id )
	Inspect.inspectState.dirty  = true
	Inspect.InspectAcquire( Inspect.inspectState.acq, "have" )
end

local function statusLine()
	if not win then return end
	local id = Inspect.inspectState.targetId
	if not avatar.IsInspectAllowed() then return end
	local myGS = 0
	local info = avatar.GetGearScoreInfo()
	if type( info ) == "table" then myGS = info.currentValue or 0 end
	local tgtGS = unit.GetGearScore(id) or 0
	local acq = Inspect.inspectState.acq
	local suffix = ""
	if acq.enemy then suffix = L.INSPECT_GS_SUFFIX_ENEMY
	elseif acq.nodata then suffix = L.INSPECT_GS_SUFFIX_NODATA
	elseif not acq.have then suffix = L.INSPECT_GS_SUFFIX_LOADING
	end
	win.frame:SetStatusText( string.format( L.INSPECT_GS_FMT .. suffix, tgtGS, myGS, tgtGS - myGS ) )
end

local function act( action )
	local id = Inspect.inspectState.targetId
	if action == "request" then
		-- LibGS inspects a new target by itself; the request covers a popup
		-- opened on a target it has already been through
		if GS and GS.RequestInfo and avatar.GetTarget() == id then GS.RequestInfo( id ) end
	elseif action == "snapshot" then
		takeSnapshot()
	elseif action == "ownStart" then
		ownInspect = id
		avatar.StartInspect( id )
	end
end

function Inspect.OpenInspect( targetId )
	if not targetId or not object.IsExist( targetId ) then return false end
	if not avatar.IsInspectAllowed() then
		E.Formatting.ChatSay( "notice", L.MSG_INSPECT_BLOCKED )
		return false
	end
	if not openWindow() then return false end
	local again = Inspect.inspectState.active and Inspect.inspectState.targetId == targetId
	Inspect.inspectState.active   = true
	Inspect.inspectState.targetId = targetId
	if not again then
		Inspect.inspectState.mine, Inspect.inspectState.theirs = nil, nil
		Inspect.inspectState.dirty = false
		clearInspectRows()
	end
	-- DO NOT call avatar.SelectTarget here — per docs it only works inside
	-- mouse-action reactions; from event/timer context it silently no-ops.
	-- For OnTargetChanged path the target IS already current.
	-- For menu-button path the click handler set it up.
	act( Inspect.InspectAcquire( Inspect.inspectState.acq, "open",
		{ unit = targetId, enemy = object.IsEnemy( targetId ) and true or false } ) )
	-- somebody may be holding the inspect on this unit already (the stock window)
	if not Inspect.inspectState.acq.have and not Inspect.inspectState.acq.enemy and isEquipReadable( targetId ) then
		takeSnapshot()
	end

	local nameW = object.GetName(targetId) or userMods.ToWString( "?" )
	local nameStr = userMods.FromWString( nameW ) or "?"
	local w = win
	if w then w.frame:SetTitle( string.format( L.INSPECT_TITLE_FMT, nameStr, E.Units.UnitLevel( targetId ) ) ) end
	Inspect.RefreshInspectStats()
	return true
end

-- Draws what the state holds: the rows once a snapshot is there, the status
-- line always. Called from the 1 Hz timer, OnInspectStarted, OnGearScoreAvailable.
function Inspect.RefreshInspectStats()
	if not Inspect.inspectState.active or not Inspect.inspectState.targetId then return end
	if Inspect.inspectState.dirty then
		Inspect.inspectState.dirty = false
		renderStats( Inspect.InspectCompare( Inspect.inspectState.mine, Inspect.inspectState.theirs,
			Inspect.GetLibGSParams( Inspect.inspectState.targetId ) ) )
	end
	if object.IsExist( Inspect.inspectState.targetId ) then statusLine() end
end

-- Once a second while the popup is open (Init.lua OnSecondTimer).
function Inspect.InspectTick()
	if not Inspect.inspectState.active or not Inspect.inspectState.targetId then return end
	local id = Inspect.inspectState.targetId
	local exists = object.IsExist( id ) and true or false
	local allowed = avatar.IsInspectAllowed() and true or false
	act( Inspect.InspectAcquire( Inspect.inspectState.acq, "tick", {
		exists   = exists,
		readable = exists and isEquipReadable( id ),
		isTarget = allowed and avatar.GetTarget() == id,
		busy     = not allowed or avatar.IsTargetInspected() and true or false,
	} ) )
	Inspect.RefreshInspectStats()
end

-- LibGS holds the inspect on `unitId` and is about to end it (GS.OnInspectData).
-- Data only — see takeSnapshot.
function Inspect.InspectOnLibGSData( unitId )
	if not Inspect.inspectState.active or unitId ~= Inspect.inspectState.targetId then return end
	if Inspect.InspectAcquire( Inspect.inspectState.acq, "started", { readable = true } ) == "snapshot" then
		takeSnapshot()
	end
end

function Inspect.OnInspectStarted( _params )
	if not avatar.IsInspectAllowed() then return end
	if Inspect.inspectState.active and Inspect.inspectState.targetId then
		act( Inspect.InspectAcquire( Inspect.inspectState.acq, "started",
			{ readable = isEquipReadable( Inspect.inspectState.targetId ) } ) )
	end
	-- our own inspect did its job (or the popup is gone): close it. Never close
	-- an inspect somebody else started.
	if ownInspect and isEquipReadable( ownInspect ) then
		avatar.EndInspect()
	end
	Inspect.RefreshInspectStats()
end

function Inspect.OnInspectFinished( _params )
	ownInspect = nil
end

function Inspect.OnGearScoreAvailable( params )
	Inspect.CacheLibGSParams( params )
	Inspect:SendMessage( "MUI_GEAR_UPDATED", params )
	if not params or not Inspect.inspectState.active or params.unitId ~= Inspect.inspectState.targetId then return end
	-- the payload carries the colours of the rows already drawn
	if Inspect.inspectState.theirs then Inspect.inspectState.dirty = true end
	Inspect.RefreshInspectStats()
end
