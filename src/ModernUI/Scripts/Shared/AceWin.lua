-- SPDX-License-Identifier: GPL-3.0-or-later

local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: AceWin — what the addon's own AceGUI windows share.
--
-- The aura list editor, the fixators HUD with its nudge popup and the install
-- wizard are AceGUI Frames, like the settings dialog, so that they wear the
-- theme the user picked (settings.aceTheme). The toolkit positions absolutely
-- and measures nothing (see the header of Libs/Ace/AceGUI-Allods/AceGUI-Allods.lua),
-- so the pieces every such window needs live here: the toolkit handle, text
-- that has to wrap, and the screen in the units a Frame is placed in.
--------------------------------------------------------------------------------

-- Top-level layers (Frame:SetTopLevel): all of these float above the settings
-- dialog and its scroll container. The aura list opens from the wizard, and the
-- nudge popup sits on the HUD's side of the screen, so each of the two stands
-- one step above the window it can meet.
Widgets.ACE_WIN_LEVEL = 9000
Widgets.ACE_WIN_LEVEL_ABOVE = 9100

-- AceGUI and its Allods backend; nil, nil when the toolkit is not loaded.
function Widgets.AceToolkit()
	local AceGUI = LibStub and LibStub( "AceGUI-Allods", true )
	local be = AceGUI and AceGUI.AllodsBackend
	if not (AceGUI and be) then return nil, nil end
	return AceGUI, be
end

-- SetHost and RegisterReactions are safe to call again when Config enables.
function Widgets.BindAceWindowHost()
	local _, backend = Widgets.AceToolkit()
	local host = backend and mainForm and mainForm:GetChildChecked("AceGUIHost", false)
	if not (backend and host) then return nil end
	backend:SetHost(host)
	backend:RegisterReactions()
	return backend
end

-- The screen in VIRTUAL units — what Frame:SetPosition takes (the AceGUI host
-- is a full-screen WIDGET_ALIGN_LOW parent). Real pixels differ from these on
-- a scaled client; see virtualToRealSize in Bars.lua.
function Widgets.AceScreenSize()
	local s = common.GetPosConverterParams()
	if type( s ) ~= "table" then return 1920, 1080 end
	return s.fullVirtualSizeX or s.realSizeX or 1920, s.fullVirtualSizeY or s.realSizeY or 1080
end

-- Real pixels -> virtual units, the inverse of virtualToRealSize.
function Widgets.RealToVirtualSize( v )
	local s = common.GetPosConverterParams()
	if type( s ) ~= "table" or not s.realSizeX or s.realSizeX <= 0 or not s.fullVirtualSizeX then return v end
	return v * s.fullVirtualSizeX / s.realSizeX
end

local function utf8len( s )
	local n = 0
	for i = 1, #s do
		local b = string.byte( s, i )
		if b < 128 or b >= 192 then n = n + 1 end
	end
	return n
end

-- Break `text` into lines that fit `widthPx`. An AceGUI Label is one line with
-- an ellipsis, and the client has no call that measures text, so the width of
-- a line is an estimate: 8 px a glyph, the figure the toolkit itself uses for
-- its tooltip and tabs. It errs on the short side — a line that fits is the
-- point, an even right edge is not. "\n" in the text always breaks.
local GLYPH_W = 8
function Widgets.AceWrapText( text, widthPx )
	local limit = math.max( 8, math.floor( (widthPx or 0) / GLYPH_W ) )
	local lines = {}
	for para in (tostring( text or "" ) .. "\n"):gmatch( "([^\n]*)\n" ) do
		local line, len = nil, 0
		for word in para:gmatch( "%S+" ) do
			local wl = utf8len( word )
			if line and len + 1 + wl <= limit then
				line, len = line .. " " .. word, len + 1 + wl
			else
				if line then lines[ #lines + 1 ] = line end
				line, len = word, wl
			end
		end
		lines[ #lines + 1 ] = line or ""
	end
	return lines
end

-- Wrapped text as a column of full-width Labels in `parent`.
function Widgets.AceAddText( parent, text, widthPx )
	local AceGUI = Widgets.AceToolkit()
	if not AceGUI then return end
	for _, line in ipairs( Widgets.AceWrapText( text, widthPx ) ) do
		local l = AceGUI:Create( "Label" )
		l:SetFullWidth( true )
		parent:AddChild( l )
		l:SetText( line )
	end
end

-- A Button in `parent`. `width` is pixels, or a 0..1 share of the parent's row.
function Widgets.AceAddButton( parent, text, width, onClick )
	local AceGUI = Widgets.AceToolkit()
	if not AceGUI then return nil end
	local b = AceGUI:Create( "Button" )
	if width <= 1 then b:SetRelativeWidth( width ) else b:SetWidth( width ) end
	parent:AddChild( b )
	b:SetText( text )
	b:SetCallback( "OnClick", onClick )
	return b
end

-- An empty cell of a Flow row: keeps the buttons after it in their columns.
function Widgets.AceAddSpacer( parent, width )
	local AceGUI = Widgets.AceToolkit()
	if not AceGUI then return end
	local l = AceGUI:Create( "Label" )
	if width <= 1 then l:SetRelativeWidth( width ) else l:SetWidth( width ) end
	parent:AddChild( l )
end
