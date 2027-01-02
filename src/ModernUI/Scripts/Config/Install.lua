-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Fixators = E.Fixators
local Formatting = E.Formatting
local Player = E.Player
local Target = E.Target
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: Install wizard
--
-- Port of ElvUI's installer (Install.lua) — multi-page first-run setup
-- modal. Allods has no CVars / WoW chat windows / action bars to set up,
-- so the wizard collapses to six pages (PAGES):
--   1. Welcome — what is ModernUI, how to reopen via /mui
--   2. Profile — pick from Default / PVP / Raid / Leveling / Alt
--   3. Display — toggle key visuals (portraits 2D/3D, class colours, level)
--                plus a "reset frame positions" button
--   4. Layout  — the Classic / Modern frame layout presets
--   5. Auras   — the aura lists
--   6. Done    — close
--
-- The window is an AceGUI Frame in the settings dialog's theme (see
-- AceWin.lua): the page's title in the title bar, "N / 6" in the status line,
-- inside — a page group of a fixed height (so the footer stays where it is)
-- and the footer row. Both are emptied and filled again on every page change.
--------------------------------------------------------------------------------

local WIN_W  = 640
local PAGE_W = WIN_W - 20    -- the Frame's content width
local PAGE_H = 250           -- the tallest page (Display) with room to spare
local WIN_H  = 28 + PAGE_H + 30 + 28   -- title bar, page, footer row, status line

local _currentPage = 1
local _win         = nil   -- { frame, page, footer } while the wizard is open

function Config.IsInstallWizardOpen()
	return _win ~= nil
end

-- Helper: read the live screen size; falls back to 1920x1080 if the engine
-- doesn't return params (very early init).
local function _screenSize()
	local s = common.GetPosConverterParams()
	local sw = (type( s ) == "table" and s.realSizeX) or 1920
	local sh = (type( s ) == "table" and s.realSizeY) or 1080
	return sw, sh
end

local function finishClassPreview()
	if E.TestMode.active and E.TestMode.active.class then
		E.TestMode.MuiTestStop( false, "class" )
		Fixators.RefreshFixatorAnchors()
	end
end

-- Walk DnD.Widgets and snapshot each managed widget's current placement
-- into settings[settingsKey], keyed by widget name. Captured positions
-- are stored as ABSOLUTE pixels; the active screen size is also stored
-- under settings[settingsKey]._captureSize so applyInstallLayout can scale
-- the preset to the user's current resolution.
local function _captureLayout( settingsKey )
	if not DnD or not DnD.Widgets or not Config.profile then return 0 end
	finishClassPreview()
	local previous = Config.profile[ settingsKey ] or {}
	Config.profile[ settingsKey ] = {}
	local sw, sh = _screenSize()
	-- Preserve captures from other classes at their original screen sizes.
	for class in pairs( Config.classResources ) do
		local key = Config.ClassLayoutKey( "ClassBar", class )
		local old = previous[ key ] or previous.ClassBar
		if old then
			local saved = Formatting.DeepCopy( old )
			local size = previous._captureSize or {}
			saved.sw, saved.sh = old.sw or size.sw, old.sh or size.sh
			Config.profile[ settingsKey ][ key ] = saved
		end
	end
	Config.profile[ settingsKey ]._captureSize = { sw = sw, sh = sh }
	local n = 0
	for _, info in pairs( DnD.Widgets ) do
		if info.wtMovable and info.wtMovable.GetName then
			local name = info.wtMovable:GetName()
			local p    = info.wtMovable:GetPlacementPlain()
			if type( name ) == "string" and type( p ) == "table" then
				if name == "ClassBar" then name = Config.ClassLayoutKey( name, E.ClassBar._classCache ) end
				Config.profile[ settingsKey ][ name ] = {
					posX     = p.posX,     posY     = p.posY,
					highPosX = p.highPosX, highPosY = p.highPosY,
					cfgKey   = info.CfgName,
				}
				n = n + 1
			end
		end
	end
	if Config.SaveSettings then Config.SaveSettings( true ) end
	return n
end

-- A user snapshot, including a partial one, takes precedence over the
-- generated layout. Only write the active profile layout, never the snapshot.
function Config.ApplyInstallLayout( modern )
	local settingsKey = modern and "modernPositions" or "classicPositions"
	if not DnD or not DnD.Widgets then return false end
	if Fixators.ExitFixators then Fixators.ExitFixators() end
	finishClassPreview()
	if Config.ApplyAllRefresh then Config.ApplyAllRefresh() end
	local saved = Config.profile and Config.profile[ settingsKey ]
	if type( saved ) ~= "table" or not next( saved ) then
		Fixators.ApplyFixatorPresetLinks( Fixators.ApplyBuiltInLayout( modern ) )
		return true
	end
	local sw, sh = _screenSize()
	local cap    = saved._captureSize
	local rx     = (type( cap ) == "table" and cap.sw and cap.sw > 0) and (sw / cap.sw) or 1
	local ry     = (type( cap ) == "table" and cap.sh and cap.sh > 0) and (sh / cap.sh) or 1
	local function scale( v, ratio ) return v and math.floor( v * ratio + 0.5 ) or v end

	local moved = {}
	for _, info in pairs( DnD.Widgets ) do
		if info.wtMovable and info.wtMovable.GetName then
			local name = info.wtMovable:GetName()
			local rec  = type( name ) == "string" and saved[ name ] or nil
			local x, y = rx, ry
			if name == "ClassBar" then
				rec = saved[ Config.ClassLayoutKey( name, E.ClassBar._classCache ) ] or rec
				if rec and rec.sw and rec.sh and rec.sw > 0 and rec.sh > 0 then x, y = sw / rec.sw, sh / rec.sh end
			end
			if rec then
				local scaled = {
					posX     = scale( rec.posX, x ),
					posY     = scale( rec.posY, y ),
					highPosX = scale( rec.highPosX or rec.posX, x ),
					highPosY = scale( rec.highPosY or rec.posY, y ),
				}
				local p = info.wtMovable:GetPlacementPlain()
				if type( p ) == "table" then
					p.posX, p.highPosX = scaled.posX, scaled.highPosX
					p.posY, p.highPosY = scaled.posY, scaled.highPosY
					info.wtMovable:SetPlacementPlain(p)
					moved[name] = true
				end
			end
		end
	end
	Fixators.ApplyFixatorPresetLinks(moved)
	return true
end

function Config.CaptureModernLayout()  return _captureLayout( "modernPositions"  ) end
function Config.CaptureClassicLayout() return _captureLayout( "classicPositions" ) end

-- Both buttons allow repeated previews. Factory reset lives on Display.
local function _applyClassicLayout()
	if Config.ApplyInstallLayout( false ) then return end
	if Formatting.ChatSay then
		Formatting.ChatSay( "notice", L.INSTALL_CLASSIC_EMPTY or
			"Classic preset is empty — arrange frames how you like and run /mui saveclassic" )
	end
end

local function _applyModernLayout()
	if Config.ApplyInstallLayout( true ) then return end
	if Formatting.ChatSay then
		Formatting.ChatSay( "notice", L.INSTALL_MODERN_EMPTY or
			"Modern preset is empty — arrange frames how you like and run /mui savemodern" )
	end
end

-- Find unexpectedly visible widgets, including XDB defaults.
-- Triggered by /mui dumpvis.
function Config.DumpVisibleAddonWidgets()
	-- Top-level widgets first.
	local cands = {
		{ "PlayerGroup",       Player.wtPlayerGroup       },
		{ "PlayerCastBar",     Player.wtPlayerCastBar     },
		{ "PlayerBuffsFrame",  Player.wtPlayerBuffsFrame  },
		{ "TargetGroup",       Target.wtTargetGroup       },
		{ "TargetCastBar",     Target.wtTargetCastBar     },
		{ "TargetBuffsFrame",  Target.wtTargetBuffsFrame  },
		{ "PetGroup",          Target.wtPetGroup          },
		{ "ToTGroup",          Target.wtToTGroup          },
		{ "PartyGroup",        E.Group.wtPartyGroup        },
		{ "RaidGroup",         E.Group.wtRaidGroup         },
		{ "Minimap",           E.Minimap.wtMinimap           },
		{ "ClassBar",          E.ClassBar.wtClassBar          },
		{ "ClassBarTooltip",   E.ClassBar.wtClassBarTooltip   },
		{ "BuffTooltip",       E.Auras.wtBuffTooltip       },
		{ "PartyMenu",         E.UnitMenu.wtPartyMenu         },
		{ "MoverGrid",        mainForm and mainForm:GetChildChecked( "MoverGrid", false ) },
		{ "InspectForm",       E.Inspect.wtInspectForm       },
	}
	-- Walk every direct child of mainForm via GetChildChecked for the names
	-- listed in MainForm.xdb. Catches anything we forgot to alias to a wt*
	-- global (the MoverHandle prototype, etc.).
	local mainFormChildren = {
		"PlayerGroup", "PlayerCastBar", "PlayerBuffsFrame",
		"TargetGroup", "TargetCastBar", "TargetBuffsFrame",
		"BuffTooltip", "PetGroup", "ToTGroup", "PartyGroup", "RaidGroup",
		"PartyMenu", "Minimap", "InspectForm",
		"MoverGrid", "MoverHandle",
		"ClassBar", "ClassBarTooltip",
	}
	if mainForm then
		for _, name in ipairs( mainFormChildren ) do
			local w = mainForm:GetChildChecked( name, false )
			if w then table.insert( cands, { "mf:" .. name, w } ) end
		end
	end
	common.LogInfo("ModernUI", "[dump] --- visible addon widgets ---")
	for _, pair in ipairs( cands ) do
		local name, w = pair[ 1 ], pair[ 2 ]
		if w then
			local vis = w:IsVisible()
			if vis then
				local p = w:GetPlacementPlain()
				if type( p ) == "table" then
					common.LogInfo("ModernUI", string.format(
						"[dump] %s @ (%d,%d) size (%d,%d) high (%d,%d)",
						name,
						math.floor( p.posX     or 0 ), math.floor( p.posY     or 0 ),
						math.floor( p.sizeX    or 0 ), math.floor( p.sizeY    or 0 ),
						math.floor( p.highPosX or 0 ), math.floor( p.highPosY or 0 ) ))
				end
			end
		end
	end
end

function Config.DumpLayoutPositions( settingsKey, label )
	local saved = Config.profile and Config.profile[ settingsKey ]
	if type( saved ) ~= "table" or not next( saved ) then
		if Formatting.ChatSay then Formatting.ChatSay( "notice", string.format( "[install] %s preset is empty", label ) ) end
		return
	end
	local names = {}
	for n in pairs( saved ) do
		if n ~= "_captureSize" then names[ #names + 1 ] = n end
	end
	table.sort( names )
	common.LogInfo("ModernUI", string.format(
		"[install] --- %s preset dump (%d entries) ---", label, #names ))
	common.LogInfo("ModernUI", string.format(
		"INSTALL_%s_DEFAULTS = {", string.upper( label ) ))
	local cap = saved._captureSize
	if type( cap ) == "table" then
		common.LogInfo("ModernUI", string.format(
			"\t_captureSize = { sw = %d, sh = %d },",
			math.floor( cap.sw or 0 ), math.floor( cap.sh or 0 ) ))
	end
	for _, n in ipairs( names ) do
		local r = saved[ n ]
		common.LogInfo("ModernUI", string.format(
			"\t[%q] = { posX = %d, posY = %d, highPosX = %d, highPosY = %d },",
			n,
			math.floor( r.posX     or 0 ),
			math.floor( r.posY     or 0 ),
			math.floor( r.highPosX or r.posX or 0 ),
			math.floor( r.highPosY or r.posY or 0 ) ))
	end
	common.LogInfo("ModernUI", "}")
end

-- Page builders: the controls under a page's description ------------------------

local function _checkbox( page, label, key )
	local AceGUI = Widgets.AceToolkit()
	if not AceGUI then return end
	local cb = AceGUI:Create( "CheckBox" )
	cb:SetWidth( PAGE_W / 2 )
	page:AddChild( cb )
	cb:SetLabel( label )
	cb:SetValue( Config.profile and Config.profile[ key ] and true or false )
	cb:SetCallback( "OnValueChanged", function( _, _, v )
		if Config.profile then Config.profile[ key ] = v and true or false end
		if Config.SaveSettings then Config.SaveSettings( true ) end
		if Config.ApplyAllRefresh then Config.ApplyAllRefresh() end
	end )
end

local function _buildProfile( page )
	local profiles = { "Default", "PVP", "Raid", "Leveling", "Alt" }
	for _, name in ipairs( profiles ) do
		Widgets.AceAddButton( page, name, PAGE_W / #profiles, function()
			if Config.ProfileActivate then Config.ProfileActivate(name) end
			Config.NextInstallPage()
		end )
	end
end

local function _buildDisplay( page )
	-- Two columns: a Flow row holds two half-width checkboxes.
	_checkbox( page, L.CFG_PORTRAITS,    "showPortraits"     )
	_checkbox( page, L.CFG_HP_CLASS,     "classColorHP"      )
	_checkbox( page, L.CFG_UNIT_PLAYER .. " - " .. L.CFG_PORTRAITS_3D, "portraits3DPlayer" )
	_checkbox( page, L.CFG_NAME_CLASS,   "classColorName"    )
	_checkbox( page, L.CFG_UNIT_TARGET .. " - " .. L.CFG_PORTRAITS_3D, "portraits3DTarget" )
	_checkbox( page, L.CFG_SHOW_LEVEL,   "showLevel"         )
	-- Reset positions
	Widgets.AceAddButton( page, L.INSTALL_RESET_POSITIONS, 340, function()
		if Fixators.ResetFixatorLayout then Fixators.ResetFixatorLayout() end
		if Config.ApplyAllRefresh then Config.ApplyAllRefresh() end
	end )
end

-- Pure apply, no auto-advance: user can try Classic then Modern (or vice
-- versa) and keep tweaking before pressing Next.
local function _buildLayout( page )
	Widgets.AceAddButton( page, L.INSTALL_LAYOUT_CLASSIC, PAGE_W / 2, _applyClassicLayout )
	Widgets.AceAddButton( page, L.INSTALL_LAYOUT_MODERN,  PAGE_W / 2, _applyModernLayout )
end

-- Shortcuts into the aura list editor for each of the four AuraBars list
-- settings, two to a row, so the page also reads as a summary of "what lists
-- exist". The editor stands a layer above the wizard, so Esc closes the
-- editor first and the wizard afterwards.
local function _buildAuras( page )
	local function open( key, labelKey )
		Widgets.AceAddButton( page, L[ labelKey ], PAGE_W / 2, function()
			if Config.OpenAuraListEditor then Config.OpenAuraListEditor( key, L[ labelKey ] ) end
		end )
	end
	open( "auraBarPlayerWhitelist", "INSTALL_AURA_PLAYER_WL" )
	open( "auraBarPlayerBlacklist", "INSTALL_AURA_PLAYER_BL" )
	open( "auraBarTargetWhitelist", "INSTALL_AURA_TARGET_WL" )
	open( "auraBarTargetBlacklist", "INSTALL_AURA_TARGET_BL" )
end

local PAGES = {
	{ title = "INSTALL_TITLE_WELCOME", desc = "INSTALL_DESC_WELCOME" },
	{ title = "INSTALL_TITLE_PROFILE", desc = "INSTALL_DESC_PROFILE", build = _buildProfile },
	{ title = "INSTALL_TITLE_DISPLAY", desc = "INSTALL_DESC_DISPLAY", build = _buildDisplay },
	{ title = "INSTALL_TITLE_LAYOUT",  desc = "INSTALL_DESC_LAYOUT",  build = _buildLayout  },
	{ title = "INSTALL_TITLE_AURAS",   desc = "INSTALL_DESC_AURAS",   build = _buildAuras   },
	{ title = "INSTALL_TITLE_DONE",    desc = "INSTALL_DESC_DONE" },
}
local INSTALL_MAX_PAGE = #PAGES

-- Skip-or-nothing / Prev-or-nothing / Next-or-Finish: three equal cells, an
-- absent button leaves its cell empty, so no button moves between pages.
local function _renderFooter( footer )
	local cell = math.floor( PAGE_W / 3 )
	if _currentPage ~= INSTALL_MAX_PAGE then
		Widgets.AceAddButton( footer, L.INSTALL_SKIP, cell, function() Config.HideInstallWizard() end )
	else
		Widgets.AceAddSpacer( footer, cell )
	end
	if _currentPage > 1 then
		Widgets.AceAddButton( footer, L.INSTALL_PREV, cell, function() Config.PreviousInstallPage() end )
	else
		Widgets.AceAddSpacer( footer, cell )
	end
	if _currentPage == INSTALL_MAX_PAGE then
		Widgets.AceAddButton( footer, L.INSTALL_FINISH, cell, function() Config.HideInstallWizard() end )
	else
		Widgets.AceAddButton( footer, L.INSTALL_NEXT, cell, function() Config.NextInstallPage() end )
	end
end

local function _renderPage()
	local w = _win
	local AceGUI = Widgets.AceToolkit()
	if not (w and AceGUI) then return end
	local def = PAGES[ _currentPage ]
	w.frame:SetTitle( L[ def.title ] )
	w.frame:SetStatusText( string.format( "%d / %d", _currentPage, INSTALL_MAX_PAGE ) )
	w.page:ReleaseChildren()
	w.footer:ReleaseChildren()
	w.page:PauseLayout()
	Widgets.AceAddText( w.page, L[ def.desc ], PAGE_W )
	if def.build then
		-- a rule between the description and the page's controls
		w.page:AddChild( AceGUI:Create( "Heading" ) )
		def.build( w.page )
	end
	w.page:ResumeLayout()
	w.page:DoLayout()
	w.footer:PauseLayout()
	_renderFooter( w.footer )
	w.footer:ResumeLayout()
	w.footer:DoLayout()
end

-- Public API ------------------------------------------------------------------

-- Reopening the window and unloading the addon must leave the wizard
-- unfinished. Only a user action acknowledges the installation.
function Config.ReleaseInstallWizard()
	if not _win then return end
	local frame = _win.frame
	_win = nil
	local gui = Widgets.AceToolkit()
	if gui then gui:Release( frame ) end
end

function Config.ShowInstallWizard()
	local AceGUI, be = Widgets.AceToolkit()
	if not (AceGUI and be) then return end
	-- An open wizard starts over: page 1, centred again.
	Config.ReleaseInstallWizard()
	local f = AceGUI:Create( "Frame" )
	f:SetWidth( WIN_W ); f:SetHeight( WIN_H ); f:SetLayout( "List" )
	f.LayoutAutoHeight = false
	f:EnableResize( false )
	-- the close cross and Esc skip the rest, like "Skip"
	f:SetCallback( "OnClose", function() Config.HideInstallWizard() end )
	-- Materialize the frame BEFORE adding children (see ProfileShare.lua).
	be:Open( f )
	-- above the settings dialog: its header button opens the wizard over it
	f:SetTopLevel( Widgets.ACE_WIN_LEVEL )
	-- Horizontally centred, top of the window ~15% from the top of the screen
	-- (the user-preferred placement). Re-centred on every open so a stale
	-- dragged position doesn't carry over; within one open the user can drag.
	local sw, sh = Widgets.AceScreenSize()
	f:SetPosition( math.floor( (sw - WIN_W) / 2 ), math.max( 20, math.floor( sh * 0.15 ) ) )

	local page = AceGUI:Create( "SimpleGroup" )
	page:SetFullWidth( true )
	page:SetLayout( "Flow" )
	-- a fixed height: the footer must not jump with the length of a page
	page.LayoutAutoHeight = false
	page:SetHeight( PAGE_H )
	f:AddChild( page )
	local footer = AceGUI:Create( "SimpleGroup" )
	footer:SetFullWidth( true )
	footer:SetLayout( "Flow" )
	f:AddChild( footer )

	_win = { frame = f, page = page, footer = footer }
	_currentPage = 1
	_renderPage()
end

function Config.HideInstallWizard()
	if not _win then return end
	Config.ReleaseInstallWizard()
	-- Any close (Finish / Skip / Escape) marks the wizard as seen so it
	-- doesn't auto-open on every login. The user can still reopen via the
	-- settings dialog's header "Установка" button.
	if Config.profile and Config.profile.installCompleted ~= true then
		Config.profile.installCompleted = true
		if Config.SaveSettings then Config.SaveSettings( true ) end
	end
end

-- First run: the wizard opens by itself only while settings.installCompleted
-- is false — the Settings migration sets it to true for existing users on
-- their first load of v41, so it never pops up for someone who already had
-- ModernUI configured. Called once the AceGUI backend has its host (Engine.lua):
-- the window cannot be built before that.
function Config.InstallWizardFirstRun()
	if Config.profile and Config.profile.installCompleted == false then Config.ShowInstallWizard() end
end

function Config.NextInstallPage()
	if _currentPage < INSTALL_MAX_PAGE then
		_currentPage = _currentPage + 1
		_renderPage()
	end
end

function Config.PreviousInstallPage()
	if _currentPage > 1 then
		_currentPage = _currentPage - 1
		_renderPage()
	end
end

function Config.ToggleInstallWizard()
	if _win then
		Config.HideInstallWizard()
	else
		Config.ShowInstallWizard()
	end
end
