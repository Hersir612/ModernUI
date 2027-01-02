-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars
local Config = E.Config
local Group = E.Group
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: AuraListEditor
--
-- List editor for the AuraBars whitelist / blacklist and the aura watch list.
-- The settings dialog's "listbtn" kind and the install wizard open it. It is an
-- AceGUI Frame (see AceWin.lua), so it wears the dialog's theme: an entry field
-- with [+] on top, and below it a scrolling list where each entry is a row of
-- [^][v] reorder buttons, a colour picker carrying the spell name, "mine only"
-- (target whitelist), "reset colour" and [X]. The list is positional — position
-- in the table IS the entry priority, so moving an entry up promotes it. ASCII
-- glyphs: the runtime font has no Unicode arrows.
--
-- Setting key is bound at open-time; all mutations write directly to
-- settings[ key ] and call saveSettings.
--
-- Storage shape per row: either a plain "name" string (no colour
-- override, AuraBars picks the POS/NEG default) or a table
-- { name = "...", color = { r, g, b, a }, mineOnly = true } where every
-- table-only field is optional. "Mine only" sets mineOnly = true so the
-- consumer filters that aura down to the casts the avatar produced.
-- _forEachListEntry / _parseList / _parseColors in AuraBars.lua accept both
-- shapes.
--------------------------------------------------------------------------------

local WIN_W, WIN_H = 540, 440
local BTN_W        = 28    -- [^] [v] [X] [+]
local MINE_W       = 120
local RESET_W      = 110
local NAME_MIN_W   = 120

-- The swatch of a row with no colour of its own: half-transparent grey, so it
-- reads as "empty / passthrough". Also where the picker starts from.
local NO_COLOR = { r = 0.25, g = 0.25, b = 0.25, a = 0.90 }

-- Active editor state.
local _key = nil   -- settings key being edited
local _win = nil   -- { frame, input, scroll, canvas, rows = { { cp, mine }, ... } }

function Config.IsAuraListEditorOpen()
	return _win ~= nil
end
-- Where the window stands; kept for the session, like the inspect window.
local _winPos = { x = 620, y = 140 }

local function _list()
	if not (Config.profile and _key) then return nil end
	if type( Config.profile[ _key ] ) ~= "table" then Config.profile[ _key ] = {} end
	return Config.profile[ _key ]
end

-- True only for the Target whitelist. Player auras on the player frame
-- are by definition self-applied (or mob-applied with no useful "mine"
-- distinction), so we don't surface the Mine column there.
local function _showsMineColumn()
	return type( _key ) == "string" and _key:find( "TargetWhitelist", 1, true ) ~= nil
end

-- Decompose a list entry into (name, colour, mineOnly). Both string
-- ("Foo") and table ({ name="Foo", color={...}, mineOnly=true }) forms
-- are accepted; unknown shapes return nil so the caller can skip.
local function _entryFields( e )
	if type( e ) == "string" then return e, nil, false end
	if type( e ) == "table" and type( e.name ) == "string" then
		return e.name,
		       (type( e.color ) == "table" and e.color or nil),
		       (e.mineOnly == true)
	end
	return nil, nil, false
end

-- Write a row back to the list, collapsing to a plain string when no
-- table-only field is set. Keeps storage tidy so a list with no colours
-- or Mine flags stays in the legacy string-array shape.
local function _setEntry( idx, name, color, mineOnly )
	local list = _list(); if not list then return end
	if color or mineOnly then
		list[ idx ] = {
			name     = name,
			color    = color,
			mineOnly = mineOnly and true or nil,
		}
	else
		list[ idx ] = name
	end
end

-- Replace the spell list and persist. saveSettings runs at most once
-- per mutation.
local function _commit()
	-- Lists are mutated in place. Invalidate the parsed maps and rendering.
	if _key == "auraWatchList" or _key == "groupAuraList" then
		if _key == "auraWatchList" then Group.InvalidateAuraWatch() else Group.GroupToolsAuraSettingsChanged() end
		Group.RefreshParty()
		Group.RefreshRaid()
	else
		if AuraBars.BumpAuraListVersion then AuraBars.BumpAuraListVersion() end
		if E.TestMode.active and E.TestMode.active.auras and not E.Visibility.uiHidden then AuraBars.TestAuraBars( common.GetAbsTimeMs(), true ) end
	end
	if Config.SaveSettings then Config.SaveSettings() end
end


local function _setColor( idx, r, g, b, a )
	local list = _list(); if not list then return end
	local name, _, mine = _entryFields( list[ idx ] )
	if not name then return end
	_setEntry( idx, name, { r = r, g = g, b = b, a = a }, mine )
	_commit()
end

-- Persist the row's Mine flag. The checkbox already shows the new value.
local function _setMineOnly( idx, value )
	local list = _list(); if not list then return end
	local name, color, _ = _entryFields( list[ idx ] )
	if not name then return end
	_setEntry( idx, name, color, value and true or false )
	_commit()
end

-- Row `i` shows entry `i`. A picker left open on the row would go on editing
-- whatever entry lands here next, so it is closed first (the widget's release
-- hook is what closes it).
local function _fillRow( i )
	local row = _win and _win.rows[ i ]
	local list = _list()
	if not (row and list) then return end
	local name, col, mine = _entryFields( list[ i ] )
	name = name or tostring( list[ i ] or "" )
	col = col or NO_COLOR
	row.cp:OnRelease()
	row.cp:SetLabel( name )
	row.cp:SetTooltipText( name )  -- the full name: the label ends in an ellipsis
	row.cp:SetColor( col.r, col.g, col.b, col.a )
	if row.mine then row.mine:SetValue( mine ) end
end

local function _clearColor( idx )
	local list = _list(); if not list then return end
	local name, _, mine = _entryFields( list[ idx ] )
	if not name then return end
	_setEntry( idx, name, nil, mine )
	_commit()
	_fillRow( idx )
end

local function _moveEntry( idx, dir )
	local list = _list(); if not list then return end
	local target = idx + dir
	if target < 1 or target > #list then return end
	list[ idx ], list[ target ] = list[ target ], list[ idx ]
	_commit()
	-- The rows stay, their contents swap: a rebuild would throw the list back
	-- to its top after every step of a long way down.
	_fillRow( idx )
	_fillRow( target )
end

local function _deleteEntry( idx )
	local list = _list(); if not list then return end
	table.remove( list, idx )
	_commit()
	Config.RefreshAuraListEditor()
end

local function _addEntry( name )
	if type( name ) ~= "string" then return end
	name = name:gsub( "^%s+", "" ):gsub( "%s+$", "" )
	if name == "" then return end
	local list = _list(); if not list then return end
	-- Skip duplicates (case-insensitive). Position-as-priority would be
	-- nonsense for repeats.
	local lower = name:lower()
	for _, existing in ipairs( list ) do
		local n = _entryFields( existing )
		if type( n ) == "string" and n:lower() == lower then return end
	end
	list[ #list + 1 ] = name
	_commit()
	Config.RefreshAuraListEditor()
end

-- What is left of a row for the name after its fixed-width controls.
local function _nameWidth( canvasW, mineMode )
	local w = canvasW - 3 * BTN_W - RESET_W - (mineMode and MINE_W or 0)
	return math.max( NAME_MIN_W, w )
end

local function _buildRow( AceGUI, canvas, i, nameW, mineMode )
	local group = AceGUI:Create( "SimpleGroup" )
	-- The width now, the mark for later: the canvas is paused and would hand the
	-- row its width only after the row has wrapped its controls at the default.
	group:SetWidth( canvas:GetWidth() )
	group:SetFullWidth( true )
	group:SetLayout( "Flow" )
	canvas:AddChild( group )
	group:PauseLayout()
	Widgets.AceAddButton( group, "^", BTN_W, function() _moveEntry( i, -1 ) end )
	Widgets.AceAddButton( group, "v", BTN_W, function() _moveEntry( i,  1 ) end )
	local cp = AceGUI:Create( "ColorPicker" )
	cp:SetWidth( nameW )
	cp:SetHasAlpha( true )
	group:AddChild( cp )
	cp:SetCallback( "OnValueConfirmed", function( _, _, r, g, b, a ) _setColor( i, r, g, b, a ) end )
	-- "Mine only" appears only on the Target whitelist (see _showsMineColumn).
	local mine = nil
	if mineMode then
		mine = AceGUI:Create( "CheckBox" )
		mine:SetWidth( MINE_W )
		group:AddChild( mine )
		mine:SetLabel( L.CFG_AB_FILTER_MINE )
		mine:SetCallback( "OnValueChanged", function( _, _, v ) _setMineOnly( i, v ) end )
	end
	Widgets.AceAddButton( group, L.AURA_LIST_COLOR_RESET, RESET_W, function() _clearColor( i ) end )
	Widgets.AceAddButton( group, "X", BTN_W, function() _deleteEntry( i ) end )
	group:ResumeLayout()
	group:DoLayout()
	return { group = group, cp = cp, mine = mine }
end

-- Rebuild the list from settings[ _key ]. The scroll pane is released and made
-- anew, not edited: the native container reads an element's height when it is
-- pushed and never again, so a canvas that grew or shrank by a row needs a
-- fresh push — the page-switch path of the settings dialog.
function Config.RefreshAuraListEditor()
	local AceGUI = Widgets.AceToolkit()
	local w = _win
	if not (AceGUI and w) then return end
	local f = w.frame
	if w.scroll then
		f.children[ 2 ] = nil
		AceGUI:Release( w.scroll )
	end
	local scroll = AceGUI:Create( "ScrollFrame" )
	f:AddChild( scroll )   -- HeaderBody: the body takes what the entry row leaves
	local canvas = AceGUI:Create( "SimpleGroup" )
	canvas:SetFullWidth( true )
	canvas:SetLayout( "List" )
	scroll:AddChild( canvas )     -- the Scroll layout gives it the viewport's width
	local canvasW = canvas:GetWidth()
	canvas:PauseLayout()
	w.scroll, w.canvas, w.rows = scroll, canvas, {}
	local list     = _list() or {}
	local mineMode = _showsMineColumn()
	local nameW    = _nameWidth( canvasW, mineMode )
	for i = 1, #list do
		w.rows[ i ] = _buildRow( AceGUI, canvas, i, nameW, mineMode )
		_fillRow( i )
	end
	canvas:ResumeLayout()
	canvas:DoLayout()
	scroll:CommitScroll()
end

-- The grip changed the window: the viewport follows, the name column takes
-- the new width, the rows re-flow.
local function _reflow()
	local w = _win
	if not w then return end
	w.frame:DoLayout()
	w.scroll:DoLayout()
	w.canvas:DoLayout()   -- the rows take the new width before they re-flow
	local nameW = _nameWidth( w.canvas:GetWidth(), _showsMineColumn() )
	for _, row in ipairs( w.rows ) do
		row.cp:SetWidth( nameW )
		row.group:DoLayout()
	end
	w.canvas:DoLayout()
	w.scroll:CommitScroll()
end

local function _submitInput()
	local input = _win and _win.input
	if not input then return end
	_addEntry( input:GetText() )
	-- _addEntry rebuilt the list, not the entry row: the field is still there
	input:SetText( "" )
end

function Config.OpenAuraListEditor( key, titleText )
	local AceGUI, be = Widgets.AceToolkit()
	if not (AceGUI and be) then return end
	if _win then Config.CloseAuraListEditor() end
	_key = key
	local f = AceGUI:Create( "Frame" )
	f:SetTitle( titleText or key or "" )
	f:SetStatusText( "" )
	f:SetWidth( WIN_W ); f:SetHeight( WIN_H ); f:SetLayout( "HeaderBody" )
	f.LayoutAutoHeight = false
	-- the close cross and Esc both come through OnClose
	f:SetCallback( "OnClose", function() Config.CloseAuraListEditor() end )
	f:SetCallback( "OnResize", _reflow )
	f:SetCallback( "OnResizeStop", _reflow )
	-- Materialize the frame BEFORE adding children (see ProfileShare.lua).
	be:Open( f )
	f:SetTopLevel( Widgets.ACE_WIN_LEVEL_ABOVE )
	f:SetPosition( _winPos.x, _winPos.y )
	_win = { frame = f, rows = {} }

	local head = AceGUI:Create( "SimpleGroup" )
	head:SetFullWidth( true )
	head:SetLayout( "Flow" )
	f:AddChild( head )
	local input = AceGUI:Create( "EditBox" )
	input:SetWidth( WIN_W - 20 - BTN_W - 60 )
	head:AddChild( input )
	input:SetLabel( L.AURA_LIST_ADD_LABEL )
	input:SetMaxLetters( 128 )
	input:SetCallback( "OnEnterPressed", _submitInput )
	Widgets.AceAddButton( head, "+", BTN_W, _submitInput )
	_win.input = input

	Config.RefreshAuraListEditor()
end

function Config.CloseAuraListEditor()
	local w = _win
	_key = nil
	if not w then return end
	-- nil first: the close cross and Esc get here through the frame's OnClose
	_win = nil
	local stub = w.frame.frame
	if stub and stub.x then _winPos.x, _winPos.y = stub.x, stub.y end
	local AceGUI = Widgets.AceToolkit()
	if AceGUI then AceGUI:Release( w.frame ) end
end
