-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local TestMode = E.TestMode

local function optCommit( e )
	Config.SaveSettings()
	Config:ApplyChanges( { e.key } )
end

local function optNode( ACH, e, order )
	local function storage()
		if e.tracker then return Config.profile.classPanels.BARD.tracker end
		return Config.profile
	end
	local name = Config.L( e.label ) .. (e.suffix or "")
	if e.buttonLabel then name = Config.L( e.label ) .. " (" .. Config.L( e.buttonLabel ) .. e.suffix .. ")" end
	if e.kind == "toggle" then
		-- Keep the stored stock preference compatible with existing profiles.
		if e.inverted then
			return ACH:Toggle( name, nil, order, nil, nil, "full",
				function() return not storage()[ e.key ] end,
				function( _, v ) storage()[ e.key ] = not v; optCommit( e ) end )
		end
		-- no width: ACD's default 170px unit, so toggles pack 2-3 per flow row
		return ACH:Toggle( name, nil, order, nil, nil, nil,
			function() return storage()[ e.key ] and true or false end,
			function( _, v ) storage()[ e.key ] = v and true or false; optCommit( e ) end )
	elseif e.kind == "stepper" then
		local isAlpha = Config.ALPHA_PERCENT_KEYS[ e.key ]
		local step = e.step or 1
		-- alpha sliders display 0..100 and store /100 -> they ARE percentages, so the
		-- slider shows "%" on its value + min/max (ElvUI style); the "(%)" hint in the
		-- label is then redundant and dropped from the locale strings.
		return ACH:Range( name, nil, order,
			{ min = e.min, max = e.max, step = step, isPercent = isAlpha }, nil,
			function()
				if isAlpha then return math.floor( ((storage()[ e.key ] or 1) * 100) + 0.5 ) end
				return storage()[ e.key ] or e.min
			end,
			function( _, v )
				local q = math.floor( (v - e.min) / step + 0.5 ) * step + e.min
				if q < e.min then q = e.min elseif q > e.max then q = e.max end
				if isAlpha then storage()[ e.key ] = q / 100 else storage()[ e.key ] = q end
				optCommit( e )
			end )
	elseif e.kind == "dropdown" then
		local values = {}
		for _, o in ipairs( e.options or {} ) do values[ o.value ] = Config.L( o.label ) end
		return ACH:Select( name, nil, order, values, nil, nil,
			function() return storage()[ e.key ] or e.default end,
			function( _, v ) storage()[ e.key ] = v; optCommit( e ) end )
	elseif e.kind == "color" then
		return ACH:Color( name, nil, order, false, nil,
			function()
				local c = Config.profile.colors and Config.profile.colors[ e.key ] or {}
				return c.r or 1, c.g or 1, c.b or 1, c.a or 1
			end,
			function( _, r, g, b )
				Config.profile.colors = Config.profile.colors or {}
				local c = Config.profile.colors[ e.key ] or { a = 1 }
				c.r, c.g, c.b = r, g, b -- the stored alpha is preserved
				Config.profile.colors[ e.key ] = c
				optCommit( e )
			end )
	elseif e.kind == "input" then
		return ACH:Input( name, nil, order, nil, "full",
			function() return tostring( storage()[ e.key ] or "" ) end,
			function( _, v ) storage()[ e.key ] = v; optCommit( e ) end )
	elseif e.kind == "action" then
		return ACH:Execute( name, nil, order, function()
			if e.handler then e.handler() end
		end )
	elseif e.kind == "listbtn" then
		return ACH:Execute( name, nil, order, function()
			if Config.OpenAuraListEditor then Config.OpenAuraListEditor( e.key, Config.L( e.label ) ) end
		end )
	elseif e.kind == "label" then
		-- label rows carry their display text in e.text (often a function, e.g. the
		-- Info page), not e.label — read it from there or the row shows "?nil?".
		local raw = e.text or Config.L( e.label )
		if type( raw ) == "function" then raw = raw() end
		return ACH:Header( tostring( raw or "" ), order )
	end
	return nil
end

-- Execute nodes bypass optCommit: toggling a test is not a profile edit.
function Config.MuiTestOptionsChanged()
	E.Libs.ACD:RefreshButtons( "ModernUI" )
end

local function testButton( page, key, label, order )
	if not page then return end
	page.args[ "test_" .. key ] = {
		type = "execute", order = order or -2, width = order and 0.48 or "full",
		name = function()
			local action = TestMode.active and TestMode.active[ key ] and L.TEST_HIDE or L.TEST_SHOW
			return action .. "  /  " .. Config.L( label )
		end,
		func = function() TestMode.MuiTestCommand( key ) end,
	}
end

local function addTestButtons( root )
	local frames = root.args.unitframes.args
	for _, part in pairs( frames.tab_group.args ) do
		testButton( part, "party", "TEST_PARTY", -2 )
		testButton( part, "raid", "TEST_RAID", -1 )
	end
	testButton( frames.tab_cast, "cast", "CFG_TAB_UF_CAST" )
	for id, unit in pairs( frames.tab_single.args ) do
		local key = id:sub( 6 )
		testButton( unit.args.sec_general or unit, key, "CFG_UNIT_" .. key:upper() )
		testButton( unit.args.sec_auras, "buffs", "TEST_BUFFS", -2 )
		testButton( unit.args.sec_auras, "auras", "TEST_AURAS", -1 )
	end
	for _, key in ipairs( { "exp", "rep", "spark" } ) do
		testButton( root.args.databars.args[ "tab_" .. key ], key, "CFG_TAB_DB_" .. key:upper() )
	end
	for _, tab in pairs( root.args.nameplates.args ) do
		testButton( tab, "nameplates", "CFG_CAT_NAMEPLATES" )
	end
end

local Builds = Config.BuildProfiles
local profileArgs, rowCount, activeLabel

local function buildCaption()
	return string.format( L.BUILD_ACTIVE, Builds.active or "?" )
end

local function buildChoices()
	local choices = { [""] = L.BUILD_NONE }
	for _, name in ipairs( Config.muiData:GetProfiles() ) do choices[name] = name end
	return choices
end

local function updateBuildRows()
	for i = Builds.count + 1, rowCount do profileArgs["build" .. i] = nil end
	for i = 1, Builds.count do
		profileArgs["build" .. i] = E.Libs.ACH:Select( string.format( L.BUILD_NUMBER, i ),
			L.BUILD_SELECT_HINT, 73 + i / (Builds.count + 1), buildChoices, nil, "full",
			function() return Builds.Assigned( i ) or "" end,
			function( _, value ) Builds.Assign( i, value ) end,
			function() return not Builds.Enabled() end )
	end
	rowCount = Builds.count
end

-- The Allods provider records SetDisabled on a dropdown but its native
-- trigger still accepts clicks. Disable the trigger once it is materialized.
local function bindBuildControls( node, info )
	if node.type == "Label" and node._text == buildCaption() then
		activeLabel = node
		node.userdata.refreshBuilds = info.refreshPage
		local window = E.Libs.ACD.OpenFrames.ModernUI.userdata
		for _, field in ipairs( node.parent.children ) do
			if field.type == "Dropdown" and field._disabled then
				local dd = field.frame and field.frame.dd
				if dd and dd.trigger then dd.trigger:Enable( false ) end
			elseif field.type == "EditBox" and field._label == L.ADBO_NEW then
				node.userdata.newProfile = field
				if window.buildDraft then field:SetText( window.buildDraft ); window.buildDraft = nil end
			end
		end
		return true
	end
	for _, child in ipairs( node.children or {} ) do
		if bindBuildControls( child, info ) then return true end
	end
end

function Config.UpdateBuildOptions( resized )
	if not profileArgs then return end
	if resized then updateBuildRows() end
	-- AceGUI clears userdata when a page is released. Keep an unfinished
	-- profile name intact on talent events by updating just the caption.
	local refresh = activeLabel and activeLabel.userdata.refreshBuilds
	if not refresh then return end
	if not resized then activeLabel:SetText( buildCaption() ); return end
	local input = activeLabel.userdata.newProfile
	if input then E.Libs.ACD.OpenFrames.ModernUI.userdata.buildDraft = input:GetText() end
	refresh()
end

local function addBuildOptions( args, ACH )
	profileArgs, rowCount = args, 0
	args.buildHeader = ACH:Header( L.BUILD_TITLE, 70 )
	args.buildEnabled = ACH:Toggle( L.BUILD_ENABLE, L.BUILD_ENABLE_HINT, 71, nil, nil, "full",
		Builds.Enabled, function( _, value ) Builds.SetEnabled( value ) end, function() return not Builds.Ready() end )
	args.buildEnabled.refreshPage = true
	args.buildActive = ACH:Description( buildCaption, 72 )
	updateBuildRows()
	args.buildHint = ACH:Description( function( info )
		local frame = E.Libs.ACD.OpenFrames.ModernUI
		if frame and info then bindBuildControls( frame, info ) end
		return L.BUILD_HINT
	end, 80 )
	args.buildHint.refreshPage = true
end

function Config.BuildOptionsFromContent()
	local ACH = E and E.Libs and E.Libs.ACH
	if not ACH then return nil end

	-- The ElvUI page anatomy, three nesting levels:
	--   * ROOT childGroups="tree"  -> the left category sidebar
	--   * a category with >1 tab   -> childGroups="tab" -> a top TAB STRIP, each
	--                                 tab a leaf page; a single-tab/tabless
	--                                 category is itself the leaf page
	--   * a leaf page flows its controls (several per row) and nests per-unit
	--     entries as inline boxes (Player / Target / ...).
	-- The provider gives each leaf its own scroll viewport, so the sidebar and
	-- tab strip stay put while only the content scrolls.
	local root = ACH:Group( Config.L( "CFG_TITLE" ), nil, nil, "tree" )

	-- Top toolbar (ElvUI window chrome): Установка / Статус / Расстановка.
	-- These are NOT category content — as root-level execute nodes (the
	-- tree's only non-group args) they render in the dialog's fixed header strip
	-- ABOVE the category sidebar, the way ElvUI puts them next to its logo.
	for hi, hb in ipairs( Config.HEADER_BUTTONS ) do
		root.args[ "_hdr_" .. hb.key ] = ACH:Execute( Config.L( hb.label ), hb.desc and Config.L( hb.desc ) or nil, hi,
			function() if hb.handler then hb.handler() end end,
			nil, nil, 130 )  -- narrow + explicit so they sit in one row, not full-width
	end

	local function unitLabel( unitKey )
		for _, t in ipairs( Config.UNIT_TABS or {} ) do
			if t.key == unitKey then return Config.L( t.label ) end
		end
		return unitKey
	end

	-- index schema.rows by category -> tabKey -> { plain = {entries}, units = { [unitKey] = {entries} }, unitOrder = {} }
	local byCat = {}
	for _, e in ipairs( Config.schema.rows ) do
		if e.category ~= "profiles" then
			local tabKey = e.tab or "general"
			local cat = byCat[ e.category ]; if not cat then cat = { tabs = {}, tabOrder = {} }; byCat[ e.category ] = cat end
			local tab = cat.tabs[ tabKey ]
			if not tab then tab = { plain = {}, units = {}, unitOrder = {} }; cat.tabs[ tabKey ] = tab; cat.tabOrder[ #cat.tabOrder + 1 ] = tabKey end
			if e.unit then
				local u = tab.units[ e.unit ]
				if not u then u = {}; tab.units[ e.unit ] = u; tab.unitOrder[ #tab.unitOrder + 1 ] = e.unit end
				u[ #u + 1 ] = e
			else
				tab.plain[ #tab.plain + 1 ] = e
			end
		end
	end

	-- order is per-leaf-page (each tab / single category page restarts it), so a
	-- shared upvalue counter is wrong; pass a small mutable counter per page.
	local function emit( into, e, oc )
		oc.n = oc.n + 1
		local node = optNode( ACH, e, oc.n )
		if node then
			local key = e.key or (e.kind .. oc.n)
			if into.args[ key ] then key = key .. "_" .. oc.n end
			if e.category == "nameplates" then
				-- Inline dropdown pages have no scroll pane. Keep two
				-- columns, reserving a full line for text and long buttons.
				local full = e.kind == "input" or (e.kind == "action" and not e.half)
				node.width, node.customWidth = full and "full" or 0.49, nil
			end
			if key == "minimapStockSkin" then node.width = "full" end
			if e.tab == "groupclicks" then
				node.width = 0.48
				if e.kind == "input" then
					node.width, node.customWidth = "full", nil
					local action = key:sub( 1, -5 )
					node.hidden = function()
						local v = Config.profile[ action ]
						return v ~= "spell" and v ~= "item" and v ~= "resurrect"
					end
				else
					node.refreshPage = true
				end
			end
			into.args[ key ] = node
			return node
		end
	end
	local function groupPages( page, td )
		local sections = {
			{ "layout", "GROUP_LAYOUT", "groupPartyWidth", "groupPartyHeight", "groupRaidWidth", "groupRaidHeight",
				"groupFrameShowSelf", "groupFrameHorizontal", "showPortraitsParty", "portraitSideParty" },
			{ "indicators", "GROUP_INDICATORS", "groupFrameDetails", "groupFrameClass", "groupFrameShard",
				"groupFrameMana", "groupFrameHP", "groupFrameAbsorb", "groupFrameWounds", "groupFrameTarget" },
			{ "auras", "GROUP_AURAS", "groupCustomizeAuras", "groupAuraImportant", "groupAuraDispel",
				"groupAuraAllDebuffs", "groupAuraSystem", "groupAuraControl", "groupAuraSlows", "groupAuraSize",
				"groupAuraList", "groupAuraTimers", "groupAuraOpacity", "dispelHighlight" },
			{ "distance", "GROUP_DISTANCE", "groupFrameRange", "groupFrameDistance", "groupFrameArrow" },
			{ "smartRes", "GROUP_SMART_RES", "groupSmartResOutOfCombat", "groupSmartResCombat" },
		}
		local entries = {}
		for _, e in ipairs( td.plain ) do entries[ e.key ] = e end
		page.childGroups = "tab"
		for index, section in ipairs( sections ) do
			local key = section[ 1 ]
			local part = ACH:Group( Config.L( section[ 2 ] ), nil, index )
			page.args[ key ] = part
			local oc = { n = 0 }
			for n = 3, #section do
				local id = section[ n ]
				local node = emit( part, entries[ id ], oc )
				node.width = 0.48
				if id == "groupFrameDetails" or id == "groupCustomizeAuras" or id == "showPortraitsParty" then
					node.refreshPage = true
					if id ~= "showPortraitsParty" then node.width, node.customWidth = "full", nil end
				elseif id == "portraitSideParty" then
					node.hidden = function() return not Config.profile.showPortraitsParty end
				elseif key == "indicators" and id ~= "groupFrameTarget" then
					node.hidden = function() return not Config.profile.groupFrameDetails end
				elseif id == "groupAuraSize" then
					node.hidden = function() return not (Config.profile.groupCustomizeAuras or Config.profile.groupAuraTimers) end
				elseif id == "groupAuraTimers" then
					node.refreshPage = true
				elseif id:match( "^groupAura" ) and id ~= "groupAuraOpacity" then
					node.hidden = function() return not Config.profile.groupCustomizeAuras end
				elseif id == "groupFrameRange" then
					node.width, node.customWidth = "full", nil
				end
			end
			if key == "distance" then
				part.args.hint = { type = "description", name = Config.L( "GROUP_DISTANCE_HINT" ), order = 4, width = "full" }
			elseif key == "smartRes" then
				for n, line in ipairs( E.Widgets.AceWrapText( Config.L( "GROUP_SMART_RES_HINT" ), 400 ) ) do
					part.args[ "hint" .. n ] = { type = "description", name = line, order = 2+n, width = "full" }
				end
			end
		end
	end
	-- A unit's controls split into ElvUI-style sub-sections (the THIRD nav level:
	-- a per-unit tree Общие / Портрет / Ауры / Текст). There is no per-option
	-- section field, so derive it from the key — they are regular enough
	-- (portraitSide*/portraits3D*, auraBar*/…Buffs/…PvpFlag, customText*).
	local SECTION_ORDER = { "general", "portrait", "auras", "text" }
	local SECTION_LABEL = {
		general = "CFG_SEC_GENERAL", portrait = "CFG_SEC_PORTRAIT",
		auras = "CFG_SEC_AURAS", text = "CFG_SEC_TEXT",
	}
	local function sectionOf( e )
		if e.category == "nameplates" then return "general" end
		local k = ( e.key or "" ):lower()  -- case-insensitive: showPlayerAuraBars vs auraBarPlayerMax
		if k:find( "portrait" ) then return "portrait"
		elseif k:find( "aura" ) or k:find( "buff" ) or k:find( "pvpflag" ) then return "auras"
		elseif k:find( "customtext" ) then return "text"
		else return "general" end
	end

	-- Fill a tab page. Plain controls flow on the page; if the tab carries per-unit
	-- entries, nameplates use a dropdown for long type names, individual units a strip
	-- (Игрок / Питомец / Цель / ToT) — the ElvUI "individualUnits" level — and each
	-- unit is a TREE of sub-sections (Общие / Портрет / Ауры / Текст), the third
	-- ElvUI level, with that section's controls flowing on its own leaf. A unit with
	-- a single section skips the tree and flows directly.
	local function fillLeaf( page, td, category )
		local oc = { n = 0 }
		for _, e in ipairs( td.plain ) do emit( page, e, oc ) end
		if #td.unitOrder > 0 then
			page.childGroups = category == "nameplates" and "select" or "tab"
			for ui, uk in ipairs( td.unitOrder ) do
				local ug = ACH:Group( unitLabel( uk ), nil, ui )
				page.args[ "unit_" .. uk ] = ug
				local buckets = {}   -- section key -> {entries} (CONTENT order preserved)
				for _, e in ipairs( td.units[ uk ] ) do
					local s = sectionOf( e )
					local b = buckets[ s ]; if not b then b = {}; buckets[ s ] = b end
					b[ #b + 1 ] = e
				end
				local present = {}
				for _, s in ipairs( SECTION_ORDER ) do if buckets[ s ] then present[ #present + 1 ] = s end end
				if #present <= 1 then
					local uoc = { n = 0 }
					for _, e in ipairs( td.units[ uk ] ) do emit( ug, e, uoc ) end
				else
					ug.childGroups = "tree"
					for si, s in ipairs( present ) do
						local sg = ACH:Group( Config.L( SECTION_LABEL[ s ] ), nil, si )
						ug.args[ "sec_" .. s ] = sg
						local soc = { n = 0 }
						for _, e in ipairs( buckets[ s ] ) do emit( sg, e, soc ) end
					end
				end
			end
		end
	end

	for ci, cat in ipairs( Config.CATEGORIES ) do
		if cat.key and cat.key ~= "profiles" then
			local data = byCat[ cat.key ]
			-- declared tab order first, then any tabs only present in schema.rows
			local seen, tabKeys = {}, {}
			for _, tab in ipairs( cat.tabs or {} ) do tabKeys[ #tabKeys + 1 ] = tab.key; seen[ tab.key ] = true end
			if data then for _, tk in ipairs( data.tabOrder ) do if not seen[ tk ] then tabKeys[ #tabKeys + 1 ] = tk; seen[ tk ] = true end end end
			-- only tabs that actually carry content become pages
			local withData = {}
			for _, tk in ipairs( tabKeys ) do if data and data.tabs[ tk ] then withData[ #withData + 1 ] = tk end end

			if #withData > 1 then
				-- The nameplate page names exceed the width of a tab strip.
				local cg = ACH:Group( Config.L( cat.label ), nil, ci, cat.key == "nameplates" and "select" or "tab" )
				root.args[ cat.key ] = cg
				for ti, tk in ipairs( withData ) do
					local tabLabel
					for _, tab in ipairs( cat.tabs or {} ) do if tab.key == tk then tabLabel = Config.L( tab.label ) end end
					local page = ACH:Group( tabLabel or tk, nil, ti )
					cg.args[ "tab_" .. tk ] = page
					if cat.key == "unitframes" and tk == "group" then
						groupPages( page, data.tabs[ tk ] )
					else
						fillLeaf( page, data.tabs[ tk ], cat.key )
					end
				end
			elseif #withData == 1 then
				-- single-tab / tabless category: the category IS the leaf page
				local cg = ACH:Group( Config.L( cat.label ), nil, ci )
				root.args[ cat.key ] = cg
				local td = data.tabs[ withData[1] ]
				fillLeaf( cg, td, cat.key )
				if cat.key == "classPanels" then Config.BuildClassPanelOptions( cg, td.plain, testButton ) end
			end
			-- #withData == 0: a not-yet-implemented (stub) category — omit it from
			-- the menu entirely rather than show a "В разработке" placeholder page.
		end
	end

	addTestButtons( root )

	-- profiles: the ready-made AceDBOptions group over the AceDB store
	if Config.muiData and E.Libs.AceDBOptions then
		local prof = E.Libs.AceDBOptions:GetOptionsTable( Config.muiData, {
			title          = Config.L( "ADBO_TITLE" ),
			desc           = Config.L( "ADBO_DESC" ),
			current        = Config.L( "ADBO_CURRENT" ),
			choose         = Config.L( "ADBO_CHOOSE" ),
			new            = Config.L( "ADBO_NEW" ),
			new_desc       = Config.L( "ADBO_NEW_DESC" ),
			copy           = Config.L( "ADBO_COPY" ),
			delete         = Config.L( "ADBO_DELETE" ),
			delete_confirm = Config.L( "ADBO_DELETE_CONFIRM" ),
			reset          = Config.L( "ADBO_RESET" ),
			reset_confirm  = Config.L( "ADBO_RESET_CONFIRM" ),
		} )
		-- AceDBOptions caches this table. Install each save wrapper once.
		if not prof.muiSaves then
			for _, name in ipairs( { "choose", "new", "copy", "delete", "reset" } ) do
				local option = prof.args[ name ]
				option.refreshPage = true
				local field = option.set and "set" or "func"
				local edit = option[ field ]
				option[ field ] = function( info, value )
					if (name == "choose" or name == "new") and value == Config.ProfileActive() then
						Config.BuildProfiles.Manual()
					end
					edit( info, value )
					Config.SaveSettings( true )
				end
			end
			prof.muiSaves = true
		end
		prof.order = #Config.CATEGORIES + 1
		prof.name = Config.L( "CFG_CAT_PROFILES" )
		addBuildOptions( prof.args, ACH )
		-- Distributor-lite: export/import the active profile as a string
		prof.args.muiExport = ACH:Execute( Config.L( "CFG_PROF_EXPORT" ), nil, 90,
			function() if Config.MuiProfileShareExport then Config.MuiProfileShareExport() end end )
		prof.args.muiImport = ACH:Execute( Config.L( "CFG_PROF_IMPORT" ), nil, 91,
			function() if Config.MuiProfileShareImport then Config.MuiProfileShareImport() end end )
		root.args.profiles = prof
	end

	return root
end

function Config:Register()
	self:Listen( "EVENT_TALENTS_CHANGED", Config.BuildProfiles.Check )
	self:Listen( "EVENT_AVATAR_UNLOCKS_CHANGED", Config.BuildProfiles.Check )
	self:EngineEvent( "AOPANEL_START", Config.OnAOPanelStart )
	self:EngineEvent( "AOPANEL_BUTTON_LEFT_CLICK", Config.OnAOPanelLeftClick )
	self:EngineEvent( "AOPANEL_BUTTON_RIGHT_CLICK", Config.OnAOPanelRightClick )
	self:Listen( "EVENT_CHAT_MESSAGE", function( owner, params ) owner.OnChatMessage( params ) end )
	self:RegisterCommand()
	Config.OnAOPanelStart( nil )
end

-- Hand the chosen dialog theme to AceGUI. Cheap and idempotent: the library
-- ignores a repeat of the current key. Called from
-- applyAllRefresh (profile changes) and once at config enable below.
function Config.ApplyAceTheme()
	local AceGUI = LibStub( "AceGUI-Allods", true )
	if AceGUI and AceGUI.SetTheme then
		AceGUI:SetTheme( Config.profile.aceTheme or Config.schema.defaults.aceTheme )
	end
end

function Config:Setup()
	if Config.optionsRegistered then return end
	local opts = Config.BuildOptionsFromContent and Config.BuildOptionsFromContent()
	if opts and E.Libs.AceConfig then
		E.Libs.AceConfig:RegisterOptionsTable( "ModernUI", opts )
		-- Dialog size: 700 wide keeps three 170px control units per flow row;
		-- 600 tall so the 18-entry category sidebar (two labels wrap to two
		-- lines) fits without the bottom categories clipping. The resize grip
		-- overwrites this for the session on drag.
		if E.Libs.ACD and E.Libs.ACD.SetDefaultSize then
			E.Libs.ACD:SetDefaultSize( "ModernUI", 700, 600 )
		end
		-- Prefer ACD's default AceGUI provider (Frame + tree/tab nav, the
		-- ElvUI-like dialog): bind the backend to the AceGUIHost panel.
		local backend = mainForm and E.Widgets.BindAceWindowHost()
		if backend then
			-- lib diagnostics land in the game log under our own category,
			-- next to ModernUI's LogInfo lines (chat truncates + scrolls away)
			if backend.SetLogCategory then backend:SetLogCategory( "ModernUI" ) end
			if Config.ApplyAceTheme then Config.ApplyAceTheme() end  -- the saved dialog theme
			-- the first-run wizard is an AceGUI window: it waited for the host
			if Config.InstallWizardFirstRun then Config.InstallWizardFirstRun() end
		elseif mainForm then
			common.LogInfo( "ModernUI", "[config] no AceGUI toolkit or AceGUIHost panel: the settings windows cannot be drawn" )
		end
		Config.optionsRegistered = true
	end
end

-- Open the Ace dialog. When the options never registered there is nothing to
-- open, and a command that does nothing looks like a dead addon: say so in chat.
function Config:OpenDialog( class )
	Config.SelectPanelClass( nil, class or E.ClassBar._classCache or "BARD" )
	if Config.optionsRegistered and E.Libs.ACD then
		Config.BuildProfiles.Check()
		E.Libs.ACD:Open( "ModernUI" )
		return true
	end
	if E.Formatting.ChatSay then E.Formatting.ChatSay( "notice", L.MSG_CFG_UNAVAILABLE ) end
	return false
end

function Config:OnEnable()
	if E.entered then self:Setup() end
end

function Config:Shutdown()
	self:CancelChanges()
	self:UnbindProfile()
	profileArgs, activeLabel = nil, nil
	Config.muiConsole:UnregisterChatCommand( "mui" )
	Config.CloseAuraListEditor()
	Config.CloseProfileShare()
	Config.ReleaseInstallWizard()
	E.Libs.ACD:Close( "ModernUI" )
end
