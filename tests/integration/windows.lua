local ok, BASE, load, doubles = ...

------------------------------------------------------- own AceGUI windows
-- The aura list editor, the fixators HUD and the install wizard are built from
-- the vendored AceGUI toolkit. Here the REAL toolkit runs headless (no backend:
-- widgets, layouts and callbacks are pure Lua), so the tests press the same
-- callbacks the engine's reactions fire.
do
	local savedLib, savedMinor = LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ]
	LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ] = nil, nil
	load( BASE .. "Libs/Ace/AceGUI-Allods/AceGUI-Allods.lua" )
	load( BASE .. "Libs/Ace/AceGUI-Allods/AceGUI-Allods-Widgets.lua" )
	local AceGUI = LibStub( "AceGUI-Allods" )
	local opened = {}
	AceGUI.AllodsBackend = { Open = function( _, f ) opened[ #opened + 1 ] = f end }
	local savedGPCP = common.GetPosConverterParams
	common.GetPosConverterParams = function()
		return { realSizeX = 1920, realSizeY = 1080, fullVirtualSizeX = 1280, fullVirtualSizeY = 720 }
	end
	load(BASE .. "Shared/AceWin.lua")

	-- Class colours require the dynamic class tag even after changing fonts.
	load(BASE .. "Shared/Fonts.lua")
	local format
	local nameWidget = { SetFormat = function(_, text) format = userMods.FromWString(text) end }
	E.Fonts.ApplyFontTo(nameWidget, {baseSize=16, classColor=true})
	ok(format:find("<rs class='color'><r name='text'/></rs>", 1, true), "class colour placeholder survives a font update")
	E.Fonts.ApplyFontTo(nameWidget, {baseSize=12})
	ok(not format:find("<rs", 1, true), "ordinary labels retain their original format")

	-- AceWin: text wrap by the glyph estimate, units
	local lines = E.Widgets.AceWrapText( "one two three four", 80 )   -- 10 glyphs a line
	ok( #lines == 2 and lines[ 1 ] == "one two" and lines[ 2 ] == "three four",
		"aceWrapText: breaks at spaces by the 8 px glyph estimate" )
	lines = E.Widgets.AceWrapText( "первая строка\nвторая", 800 )
	ok( #lines == 2 and lines[ 1 ] == "первая строка" and lines[ 2 ] == "вторая",
		"aceWrapText: a newline always breaks" )
	lines = E.Widgets.AceWrapText( "привет мир привет", 88 )           -- 11 glyphs: Cyrillic counts by glyph, not by byte
	ok( #lines == 2 and lines[ 1 ] == "привет мир", "aceWrapText: counts UTF-8 glyphs, not bytes" )
	lines = E.Widgets.AceWrapText( "a\n\nb", 800 )
	ok( #lines == 3 and lines[ 2 ] == "", "aceWrapText: an empty line stays" )
	local sw, sh = E.Widgets.AceScreenSize()
	ok( sw == 1280 and sh == 720 and E.Widgets.RealToVirtualSize( 960 ) == 640 and E.Bars.VirtualToRealSize( 640 ) == 960,
		"AceWin: a Frame is placed in virtual units; real pixels convert both ways" )

	-- the tree of an open window, by the texts the user sees
	local function find( w, kind, text )
		if w.type == kind and (text == nil or w._text == text or w._label == text) then return w end
		for _, c in ipairs( w.children or {} ) do
			local hit = find( c, kind, text )
			if hit then return hit end
		end
	end
	local function count( w, kind )
		local n = (w.type == kind) and 1 or 0
		for _, c in ipairs( w.children or {} ) do n = n + count( c, kind ) end
		return n
	end

	---------------------------------------------------------- aura list editor
	local savedSave, savedBump = E.Config.SaveSettings, E.AuraBars.BumpAuraListVersion
	local saves, bumps = 0, 0
	E.Config.SaveSettings = function() saves = saves + 1 end
	E.AuraBars.BumpAuraListVersion = function() bumps = bumps + 1 end
	load(BASE .. "Config/AuraListEditor.lua")
	local function entries( key )
		local t = {}
		for i, e in ipairs( E.Config.profile[ key ] ) do
			if type( e ) == "table" then
				t[ i ] = e.name .. (e.color and "#" or "") .. (e.mineOnly and "!" or "")
			else
				t[ i ] = e
			end
		end
		return table.concat( t, "," )
	end
	local KEY = "auraBarTargetWhitelist"
	local savedList = E.Config.profile[ KEY ]
	E.Config.profile[ KEY ] = { "Alpha", { name = "Beta", color = { r = 1, g = 0, b = 0, a = 0.9 }, mineOnly = true }, "Gamma" }
	E.Config.OpenAuraListEditor( KEY, "List" )
	local win = opened[ #opened ]
	ok( win and win.type == "Frame" and win._title == "List" and win._layoutName == "HeaderBody",
		"aura list: opens an AceGUI frame titled by the caller" )
	local function rows() return win.children[ 2 ].children[ 1 ].children end
	ok( win.children[ 2 ].type == "ScrollFrame" and #rows() == 3 and count( rows()[ 1 ], "Button" ) == 4
			and count( rows()[ 1 ], "ColorPicker" ) == 1 and count( rows()[ 1 ], "CheckBox" ) == 1,
		"aura list: a row per entry — two arrows, colour, mine, reset colour, delete" )
	local cp2, mine2 = find( rows()[ 2 ], "ColorPicker" ), find( rows()[ 2 ], "CheckBox" )
	local r2, g2 = cp2:GetColor()
	ok( cp2._label == "Beta" and r2 == 1 and g2 == 0 and mine2:GetValue() == true
			and find( rows()[ 1 ], "CheckBox" ):GetValue() == false,
		"aura list: a row shows its entry's name, colour and mine flag" )
	local rowW = 0
	for _, c in ipairs( rows()[ 1 ].children ) do rowW = rowW + c:GetWidth() end
	ok( rowW == rows()[ 1 ]:GetWidth() and rows()[ 1 ]:GetHeight() < 40,
		"aura list: the controls of a row fill exactly one line (" .. rowW .. " px)" )

	find( rows()[ 1 ], "Button", "v" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#!,Alpha,Gamma" and find( rows()[ 1 ], "ColorPicker" )._label == "Beta"
			and find( rows()[ 1 ], "CheckBox" ):GetValue() == true and #rows() == 3,
		"aura list: [v] moves the entry down and the two rows swap in place" )
	find( rows()[ 1 ], "Button", "^" ):Fire( "OnClick" )
	find( rows()[ 3 ], "Button", "v" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#!,Alpha,Gamma", "aura list: the ends of the list do not move further" )
	saves, bumps = 0, 0
	find( rows()[ 1 ], "CheckBox" ):Toggle()
	ok( entries( KEY ) == "Beta#,Alpha,Gamma" and saves == 1 and bumps == 1,
		"aura list: the mine flag is stored, saved and the parse cache is bumped" )
	find( rows()[ 2 ], "ColorPicker" ):Fire( "OnValueConfirmed", 0.1, 0.2, 0.3, 0.9 )
	ok( entries( KEY ) == "Beta#,Alpha#,Gamma" and E.Config.profile[ KEY ][ 2 ].color.b == 0.3,
		"aura list: a picked colour turns the entry into a record" )
	find( rows()[ 2 ], "ColorPicker" ):OpenPicker()
	local pickers = #opened
	find( rows()[ 2 ], "Button", L.AURA_LIST_COLOR_RESET ):Fire( "OnClick" )
	ok( E.Config.profile[ KEY ][ 2 ] == "Alpha" and find( rows()[ 2 ], "ColorPicker" )._picker == nil and pickers == #opened,
		"aura list: reset colour folds the entry back to a plain name and closes its picker" )
	find( rows()[ 2 ], "Button", "X" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#,Gamma" and #rows() == 2, "aura list: [X] deletes the entry and its row" )
	local input = find( win, "EditBox" )
	input:SetText( "  Delta  " )
	find( win.children[ 1 ], "Button", "+" ):Fire( "OnClick" )
	ok( entries( KEY ) == "Beta#,Gamma,Delta" and #rows() == 3 and input:GetText() == "",
		"aura list: [+] adds the trimmed name and clears the field" )
	input:SetText( "delta" ); input:Fire( "OnEnterPressed", "delta" )
	input:SetText( "   " );   input:Fire( "OnEnterPressed", "   " )
	ok( entries( KEY ) == "Beta#,Gamma,Delta", "aura list: a duplicate (any case) and a blank name are not added" )
	input:SetText( "Eps" ); input:Fire( "OnEnterPressed", "Eps" )
	ok( entries( KEY ) == "Beta#,Gamma,Delta,Eps" and #rows() == 4, "aura list: Enter in the field adds too" )
	win:SetWidth( 700 ); win:Fire( "OnResizeStop", 700, 440 )
	rowW = 0
	for _, c in ipairs( rows()[ 1 ].children ) do rowW = rowW + c:GetWidth() end
	ok( rowW == rows()[ 1 ]:GetWidth() and rows()[ 1 ]:GetWidth() > 600,
		"aura list: a resized window gives the new width to the name column" )
	win:Fire( "OnClose" )
	ok( win._released == true, "aura list: the close cross / Esc release the window" )
	-- a list without the mine column, and a re-open replaces the open window
	E.Config.profile.auraBarPlayerBlacklist = { "One" }
	E.Config.OpenAuraListEditor( "auraBarPlayerBlacklist", "Black" )
	local first = opened[ #opened ]
	ok( count( first, "CheckBox" ) == 0 and count( first, "ColorPicker" ) == 1,
		"aura list: no mine column outside the target whitelist" )
	local nOpened = #opened
	E.Config.OpenAuraListEditor( KEY, "List" )
	-- (the widget pool hands the released Frame object out again)
	ok( #opened == nOpened + 1 and opened[ #opened ]._title == "List" and opened[ #opened ]._released == false
			and count( opened[ #opened ], "ColorPicker" ) == 4,
		"aura list: opening another list replaces the open window" )
	E.Config.CloseAuraListEditor()
	E.Config.CloseAuraListEditor()   -- closing a closed editor is a no-op
	ok( opened[ #opened ]._released == true, "aura list: closeAuraListEditor releases the window" )
	E.Config.profile[ KEY ], E.Config.profile.auraBarPlayerBlacklist = savedList, nil
	do
		local original = E.Config.profile.auraWatchList
		local previous, repaint, changes = E.Group.InvalidateAuraWatch, E.Group.RefreshParty, 0
		E.Config.profile.auraWatchList = { "Beacon" }
		E.Group.InvalidateAuraWatch = function() changes = changes + 1 end
		E.Group.RefreshParty = function() if changes == 1 then changes = 2 end end
		E.Config.OpenAuraListEditor( "auraWatchList", "Watch" )
		win = opened[ #opened ]
		find( rows()[ 1 ], "Button", "X" ):Fire( "OnClick" )
		ok( #E.Config.profile.auraWatchList == 0 and changes == 2, "AuraWatch editing invalidates before repaint" )
		E.Config.CloseAuraListEditor()
		E.Group.InvalidateAuraWatch, E.Group.RefreshParty, E.Config.profile.auraWatchList = previous, repaint, original
	end
	E.Config.SaveSettings, E.AuraBars.BumpAuraListVersion = savedSave, savedBump

	---------------------------------------------------------- fixators HUD and layout store
	do
		local saved = { GetConfig = GetConfig, SetConfig = SetConfig, setFramesLocked = E.Fixators.SetFramesLocked,
			assertReactorLocked = E.Widgets.AssertReactorLocked, DnD = DnD, mainForm = mainForm,
			wtPlayerGroup = E.Player.wtPlayerGroup, wtPlayerName = E.Player.wtPlayerName, GetAddonName = common.GetAddonName,
			wtTargetName = E.Target.wtTargetName, refreshFixatorAnchors = E.Fixators.RefreshFixatorAnchors,
			applyFixatorPresetLinks = E.Fixators.ApplyFixatorPresetLinks, resetFixatorLayout = E.Fixators.ResetFixatorLayout,
			enterFixators = E.Fixators.EnterFixators, exitFixators = E.Fixators.ExitFixators, bindFixators = E.Fixators.BindFixators,
			toggleFramesLocked = E.Fixators.ToggleFramesLocked, SetGlobalConfigSection = userMods.SetGlobalConfigSection,
			SetCursor = common.SetCursor, store = _G.__store, saveSettings = E.Config.SaveSettings,
			grid = E.Config.profile.fixGridSize, line = E.Config.profile.fixLineWidth, sticky = E.Config.profile.fixSticky,
			locked = E.Config.profile.framesLocked }
		local otherFrames = {}
		for _, name in ipairs({ "wtTargetGroup", "wtPetGroup", "wtToTGroup", "wtPartyGroup", "wtRaidGroup",
			"wtMinimap", "wtPlayerBuffsFrame", "wtTargetBuffsFrame", "wtPlayerCastBar", "wtTargetCastBar",
			"wtClassBar", "wtPlayerAuraBars", "wtTargetAuraBars", "wtBardBuffsFrame", "wtExpBar", "wtRepBar",
			"wtSparkBar", "wtDataTexts" }) do
			otherFrames[name], doubles[name] = doubles[name], nil
		end
		local key, other = "DnD:ModernUI.PlayerGroup", "DnD:ModernUI.InspectForm"
		local hudKey = "DnD:ModernUI.FixatorsHud"
		common.GetAddonName = function() return "ModernUI" end
		common.SetCursor = function() end
		_G.__store = { ModernUI = { [other] = { posX = 1 }, [hudKey] = { posX = 300, posY = 150 } } }
		GetConfig = function(name)
			local cfg = userMods.GetGlobalConfigSection("ModernUI")
			if name then return cfg[name] end
			return cfg
		end
		SetConfig = function(name, value) GetConfig()[name] = value end
		local direct, writes, raw = nil, 0, {}
		local db, layout = E.Config.muiData, E.Config.profile.moverLayout
		local oldRestore, oldBefore = E.Fixators.RestoreProfile, E.Fixators.BeforeProfileChange
		local second = {}
		E.Config.muiData = {global={},profiles={Default=E.Config.profile, Second=second}}
		local function live(field) return E.Config.profile.moverLayout[field] end
		userMods.SetGlobalConfigSection = function(name, store)
			writes = writes + 1
			saved.SetGlobalConfigSection(name, E.Formatting.DeepCopy(store))
		end
		DnD = {
			Init = function(widget, _, persist)
				if not persist then return end
				local p = GetConfig("DnD:ModernUI." .. widget:GetName())
				if p then
					local placed = widget:GetPlacementPlain()
					for k, v in pairs(p) do placed[k] = v end
					widget:SetPlacementPlain(placed)
				end
			end,
			Enable = function(reactor, enabled) if reactor == E.Player.wtPlayerName then direct = enabled end end,
			GetWidgetTreePath = function(widget) return "ModernUI." .. widget:GetName() end,
			SetLayoutCallbacks = function(reactor, move, stop) raw[reactor] = { move = move, stop = stop } end,
		}
		E.Config.SaveSettings = function(immediate) if immediate then writes = writes + 1 end end
		local placement = { posX = 50, posY = 50, highPosX = 50, highPosY = 50, sizeX = 300, sizeY = 60 }
		E.Player.wtPlayerGroup = { IsValid = function() return true end, GetName = function() return "PlayerGroup" end,
			GetPlacementPlain = function() return E.Formatting.DeepCopy(placement) end,
			SetPlacementPlain = function(_, p) placement = p end }
		local function frame(name, x, y, w, h)
			local p = { posX = x, posY = y, highPosX = 0, highPosY = 0, sizeX = w, sizeY = h }
			return { IsValid = function() return true end, GetName = function() return name end,
				GetPlacementPlain = function() return E.Formatting.DeepCopy(p) end,
				SetPlacementPlain = function(_, value) p = value end }
		end
		E.Player.wtPlayerName, E.Target.wtTargetName = {}, {}
		E.Target.wtTargetGroup = frame("TargetGroup", 420, 90, 200, 40)
		E.Target.wtTargetCastBar = frame("TargetCastBar", 420, 145, 120, 18)
		local draggable, cloneCount, handleRect = false, 0, nil
		E.Player.wtPlayerGroup.GetRealRect = function()
			return { x1 = placement.posX, y1 = placement.posY, x2 = placement.posX + 450, y2 = placement.posY + 90 }
		end
		mainForm = {
			GetChildChecked = function(_, name)
				if name == "MoverHandle" then
					return { IsValid = function() return true end, GetWidgetDesc = function() return {} end }
				end
			end,
			CreateChildByDesc = function()
				local id = 100 + cloneCount
				cloneCount = cloneCount + 1
				return {
					IsValid = function() return true end, SetName = function(w, name) w.name = name end, GetName = function(w) return w.name end, SetBackgroundColor = function() end,
					GetPlacementPlain = function() return {} end, SetPlacementPlain = function(_, rect)
						if id == 100 then handleRect = rect end
					end,
					GetChildChecked = function() return nil end, Show = function() end,
					DNDRegisterGeneric = function() if id == 100 then draggable = true end; return id end,
					DNDConfirmPickAttempt = function() end, DNDConfirmDropAttempt = function() end,
					DNDCancelDrag = function() end, DNDGetState = function() return 1 end,
					DNDUnregister = function() if id == 100 then draggable = false end end,
				}
			end,
		}
		load(BASE .. "Libs/LibMovers/LibMovers-Allods.lua")
		load(BASE .. "Libs/LibMovers/AceView.lua")
		load(BASE .. "Modules/Fixators/Fixators.lua")
		E.Config.profile.fixGridSize, E.Config.profile.fixLineWidth, E.Config.profile.fixSticky = 64, 1, true
		E.Fixators.BindFixators()
		ok(writes == 1 and second.moverLayout[hudKey].posX == 300 and second.moverLayout ~= E.Config.profile.moverLayout,
			"existing profiles inherit separate copies of the previous layout")
		writes = 0
		ok(not direct and E.Config.profile.framesLocked, "fixators: direct drag starts locked")
		E.Fixators.ToggleFramesLocked()
		ok(direct and not E.Config.profile.framesLocked, "fixators: the plain lock toggle enables direct drag")
		E.Fixators.EnterFixators()
		local hud = opened[#opened]
		ok(handleRect.sizeX == 300 and handleRect.sizeY == 60, "movers: convert measured physical bounds only once")
		E.Player.wtPlayerGroup.GetRealRect = nil
		ok(draggable and not direct and hud._title == L.CFG_HDR_ANCHORS,
			"fixators: the mode gives the drag to the overlay and opens the HUD")
		ok(hud._x == 200 and hud._y == 100, "fixators: the legacy HUD key is read in real pixels")
		ok(find(hud, "Label", string.format(L.MSG_FIX_GRID_LABEL, 64))
			and find(hud, "Label", string.format(L.MSG_FIX_LINE_LABEL, 1))
			and find(hud, "CheckBox", L.MSG_FIX_STICKY):GetValue(),
			"fixators: the shared HUD uses ModernUI preferences")

		local function stepper(index)
			local seen = 0
			for _, child in ipairs(hud.children) do
				if child.type == "Button" and child._text == "+" then
					seen = seen + 1
					if seen == index then return child end
				end
			end
		end
		stepper(1):Fire("OnClick")
		stepper(2):Fire("OnClick")
		ok(E.Config.profile.fixGridSize == 72 and E.Config.profile.fixLineWidth == 2,
			"fixators: shared steppers update the saved grid preferences")
		E.Config.profile.fixGridSize = 64
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()
		ok(E.Config.profile.fixSticky == false, "fixators: shared checkbox saves the snap preference")
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()

		local function click(id) REACT("lib_mover_select", {active=true, sender="LibMoverHandle" .. (id-99)}) end
		click(100)
		local pop = opened[#opened]
		ok(pop._title == "Player" and pop._status == "X: 50   Y: 50",
			"fixators: clicking a handle opens its coordinate panel")
		FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = 100, posX = 50, posY = 50 })
		FIRE("EVENT_DND_DRAG_TO", { srcId = 100, posX = 63, posY = 65 })
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		ok(placement.posX == 64 and placement.posY == 64 and live(key) == nil,
			"fixators: drop previews the snapped position")
		find(pop, "Button", ">"):Fire("OnClick")
		ok(placement.posX == 65 and live(key) == nil and pop._status == "X: 65   Y: 64",
			"fixators: an arrow previews a one-pixel move")
		find(hud, "Button", L.CFG_FIXATORS_APPLY):Fire("OnClick")
		ok(writes == 1 and live(key).posX == 65 and GetConfig(other).posX == 1,
			"fixators: apply writes the profile position and preserves neighboring settings")
		E.Fixators.EnterFixators()
		hud = opened[#opened]
		click(100)
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		pop = opened[#opened]
		find(pop, "Button", L.CFG_FIXATORS_RESET):Fire("OnClick")
		ok(placement.posX == 50 and live(key).posX == 65,
			"fixators: resetting one frame previews its default position")
		find(pop, "Button", ">"):Fire("OnClick")
		pop:Fire("OnClose")
		ok(pop._released and not hud._released, "fixators: closing the popup keeps the layout open")
		find(hud, "Button", L.CFG_FIXATORS_RESET):Fire("OnClick")
		ok(placement.posX == 50 and live(key).posX == 65 and live(hudKey).posX == 300,
			"fixators: reset previews managed positions and the HUD")
		hud:SetPosition(250, 150)
		hud:Fire("OnClose")
		ok(hud._released and not draggable and not direct and E.Config.profile.framesLocked and placement.posX == 65
			and writes == 1 and live(hudKey).posX == 300,
			"fixators: closing the HUD rolls back the layout and writes nothing")

		local function pick(id)
			click(id)
			FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = id })
			return opened[#opened]
		end
		local function anchor(popup) return find(popup, "Dropdown", L.CFG_FIXATORS_ANCHOR) end
		local function x(widget) return widget:GetPlacementPlain().posX end
		E.Fixators.EnterFixators()
		hud = opened[#opened]
		find(hud, "CheckBox", L.MSG_FIX_STICKY):Toggle()
		anchor(pick(101)):Fire("OnValueChanged", "PlayerName")
		anchor(pick(102)):Fire("OnValueChanged", "TargetName")
		local parent = anchor(pick(100))
		parent:Fire("OnValueChanged", "TargetCastBar")
		FIRE("EVENT_DND_PICK_ATTEMPT", { srcId = 100, posX = 0, posY = 0 })
		FIRE("EVENT_DND_DRAG_TO", { srcId = 100, posX = 40, posY = 20 })
		ok(x(E.Target.wtTargetGroup) == 460 and x(E.Target.wtTargetCastBar) == 460,
			"fixators: both descendants follow the drag preview")
		FIRE("EVENT_DND_DROP_ATTEMPT", { srcId = 100 })
		find(hud, "Button", L.CFG_FIXATORS_APPLY):Fire("OnClick")
		local graph = live("MoverAnchors")
		ok(graph.TargetName.parent == "PlayerName" and graph.TargetCastBar.parent == "TargetName"
			and graph.PlayerName == nil and live(key).posX == 105 and writes == 2,
			"fixators: applying a chain rejects a cycle and writes the layout once")
		placement.sizeX = placement.sizeX + 40
		E.Fixators.RefreshFixatorAnchors(100)
		ok(x(E.Target.wtTargetGroup) == 480 and x(E.Target.wtTargetCastBar) == 480,
			"fixators: both descendants follow a change in the width of the root")
		local p = E.Target.wtTargetCastBar:GetPlacementPlain()
		p.posX = p.posX + 7
		E.Target.wtTargetCastBar:SetPlacementPlain(p)
		raw[E.Target.wtTargetCastBar].move()
		E.Fixators.RefreshFixatorAnchors(200)
		raw[E.Target.wtTargetCastBar].stop(true)
		ok(x(E.Target.wtTargetCastBar) == 487 and live("MoverAnchors").TargetCastBar.x == graph.TargetCastBar.x + 7,
			"fixators: a direct drag of a dependent preserves the link and saves its new offset")
		E.Fixators.EnterFixators()
		hud = opened[#opened]
		anchor(pick(102)):Fire("OnValueChanged", "")
		find(hud, "Button", L.CFG_FIXATORS_CANCEL):Fire("OnClick")
		ok(x(E.Target.wtTargetCastBar) == 487 and live("MoverAnchors").TargetCastBar.parent == "TargetName",
			"fixators: cancel restores a link removed in the draft")

		p.posX = 1000
		E.Target.wtTargetCastBar:SetPlacementPlain(p)
		load(BASE .. "Modules/Fixators/Fixators.lua")
		E.Fixators.BindFixators()
		ok(x(E.Target.wtTargetCastBar) == 487, "fixators: binding restores the saved chain")
		load(BASE .. "Config/Install.lua")
		local classic, completed, refresh = E.Config.profile.classicPositions, E.Config.profile.installCompleted, E.Config.ApplyAllRefresh
		E.Config.profile.classicPositions = { TargetGroup = { posX = 800, posY = 110 } }
		E.Config.ApplyAllRefresh = function() end
		DnD.Widgets = { { wtMovable = E.Target.wtTargetGroup } }
		E.Config.ShowInstallWizard()
		for _ = 1, 3 do E.Config.NextInstallPage() end
		find(opened[#opened], "Button", L.INSTALL_LAYOUT_CLASSIC):Fire("OnClick")
		E.Config.HideInstallWizard()
		E.Config.profile.classicPositions, E.Config.profile.installCompleted, E.Config.ApplyAllRefresh = classic, completed, refresh
		ok(live("MoverAnchors").TargetName == nil and x(E.Target.wtTargetCastBar) == 807,
			"fixators: a preset detaches the frames it moves, and other dependents follow")

		local screen = common.GetPosConverterParams
		common.GetPosConverterParams = function() return { realSizeX = 1280, realSizeY = 720 } end
		placement.posX, placement.posY = -12, 180
		local out = E.Target.wtTargetGroup:GetPlacementPlain()
		out.posX = 1280
		E.Target.wtTargetGroup:SetPlacementPlain(out)
		E.Fixators:Setup()
		ok(placement.posX == -12 and placement.posY == 180, "recovery: leave partially visible frames intact")
		ok(x(E.Target.wtTargetGroup) >= 0 and x(E.Target.wtTargetGroup) < 1280 and x(E.Target.wtTargetCastBar) == x(E.Target.wtTargetGroup) + 7,
			"recovery: a lost parent returns with its linked child")
		placement.posY = 850
		local resize
		E.Fixators.Register({ RegisterMessage = function() end, Listen = function(_, event, fn)
			if event == "EVENT_POS_CONVERTER_CHANGED" then resize = fn end
		end })
		resize()
		ok(placement.posY >= 0 and placement.posY < 720, "recovery: resize returns a lost frame")
		E.Config.ApplyAllRefresh = function() end
		local modern = E.Config.profile.modernPositions
		E.Config.profile.modernPositions, E.Config.profile.classicPositions = nil, nil
		E.Config.ApplyInstallLayout(true)
		ok(placement.posY > 360 and placement.posY < 720, "built-in Modern: lower screen")
		E.Config.ApplyInstallLayout(false)
		ok(placement.posY < 360, "built-in Classic: upper screen")
		local snapshot = { TargetGroup = { posX = 4000, posY = -500 }, PlayerGroup = { posX = 68, posY = 81 } }
		E.Config.profile.modernPositions = snapshot
		DnD.Widgets[2] = { wtMovable = E.Player.wtPlayerGroup }
		E.Config.ApplyInstallLayout(true)
		ok(placement.posX == 68 and placement.posY == 81 and x(E.Target.wtTargetGroup) < 1280,
			"snapshot wins and lost preset coordinates are recovered")
		common.GetPosConverterParams = screen
		resize()
		ok(placement.posX == 102 and placement.posY == 122, "resize: scale from saved resolution")
		common.GetPosConverterParams = function() return { realSizeX = 1280, realSizeY = 720 } end
		resize()
		ok(placement.posX == 68 and placement.posY == 81, "resize: return without rounding drift")
		ok(E.Config.profile.modernPositions == snapshot and snapshot.TargetGroup.posX == 4000,
			"recovery never overwrites the user's preset")
		E.Config.profile.modernPositions, E.Config.profile.classicPositions, E.Config.ApplyAllRefresh = modern, classic, refresh
		common.GetPosConverterParams = screen

		E.Config.muiData, E.Config.profile.moverLayout = db, layout
		E.Fixators.RestoreProfile, E.Fixators.BeforeProfileChange = oldRestore, oldBefore
		for name, frame in pairs(otherFrames) do doubles[name] = frame end
		E.Target.wtTargetGroup, E.Target.wtTargetCastBar = otherFrames.wtTargetGroup, otherFrames.wtTargetCastBar
		GetConfig, SetConfig, E.Fixators.SetFramesLocked = saved.GetConfig, saved.SetConfig, saved.setFramesLocked
		E.Widgets.AssertReactorLocked, DnD, mainForm = saved.assertReactorLocked, saved.DnD, saved.mainForm
		E.Player.wtPlayerGroup, E.Player.wtPlayerName, common.GetAddonName = saved.wtPlayerGroup, saved.wtPlayerName, saved.GetAddonName
		common.SetCursor, _G.__store, E.Config.SaveSettings = saved.SetCursor, saved.store, saved.saveSettings
		E.Target.wtTargetName, E.Fixators.RefreshFixatorAnchors = saved.wtTargetName, saved.refreshFixatorAnchors
		E.Fixators.ApplyFixatorPresetLinks, E.Fixators.ResetFixatorLayout = saved.applyFixatorPresetLinks, saved.resetFixatorLayout
		E.Fixators.EnterFixators, E.Fixators.ExitFixators, E.Fixators.BindFixators = saved.enterFixators, saved.exitFixators, saved.bindFixators
		E.Fixators.ToggleFramesLocked, userMods.SetGlobalConfigSection = saved.toggleFramesLocked, saved.SetGlobalConfigSection
		E.Config.profile.fixGridSize, E.Config.profile.fixLineWidth, E.Config.profile.fixSticky = saved.grid, saved.line, saved.sticky
		E.Config.profile.framesLocked = saved.locked
	end

	---------------------------------------------------------- install wizard
	do
		local saved = { profileActivate = E.Config.ProfileActivate, applyAllRefresh = E.Config.ApplyAllRefresh,
			saveSettings = E.Config.SaveSettings, GetAddonName = common.GetAddonName, store = _G.__store,
			completed = E.Config.profile.installCompleted, showLevel = E.Config.profile.showLevel,
			chatSay = E.Formatting.ChatSay, DnD = DnD }
		local activated, refreshes, saves = {}, 0, 0
		E.Config.ProfileActivate = function( name ) activated[ #activated + 1 ] = name end
		E.Config.ApplyAllRefresh = function() refreshes = refreshes + 1 end
		E.Config.SaveSettings = function() saves = saves + 1 end
		common.GetAddonName = function() return "ModernUI" end
		load(BASE .. "Config/Install.lua")
		local function texts( w, kind )
			local t = {}
			for _, c in ipairs( w.children ) do
				if c.type == kind then t[ #t + 1 ] = tostring( c._text or c._label ) end
			end
			return table.concat( t, "|" )
		end

		-- first run: opens only while installCompleted is false
		local n0 = #opened
		E.Config.profile.installCompleted = true
		E.Config.InstallWizardFirstRun()
		ok( #opened == n0, "install: a configured player gets no wizard on login" )
		E.Config.profile.installCompleted = false
		E.Config.InstallWizardFirstRun()
		local wiz = opened[ #opened ]
		ok( #opened == n0 + 1 and wiz._title == L.INSTALL_TITLE_WELCOME and wiz._status == "1 / 6",
			"install: the first run opens the wizard on page 1 of 6" )
		ok( wiz._x == math.floor( (1280 - 640) / 2 ) and wiz._y == math.floor( 720 * 0.15 ),
			"install: the wizard opens centred, 15% from the top" )
		local page, footer = wiz.children[ 1 ], wiz.children[ 2 ]
		local footY = footer._y
		ok( #E.Widgets.AceWrapText( L.INSTALL_DESC_WELCOME, 620 ) == count( page, "Label" ) and count( page, "Button" ) == 0
				and texts( footer, "Button" ) == L.INSTALL_SKIP .. "|" .. L.INSTALL_NEXT,
			"install: page 1 is the wrapped description; the footer has Skip and Next, no Back" )

		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_PROFILE and wiz._status == "2 / 6"
				and texts( page, "Button" ) == "Default|PVP|Raid|Leveling|Alt"
				and texts( footer, "Button" ) == L.INSTALL_SKIP .. "|" .. L.INSTALL_PREV .. "|" .. L.INSTALL_NEXT,
			"install: page 2 offers the five profiles; the footer gains Back" )
		local y = find( page, "Button", "Default" )._y
		ok( find( page, "Button", "Alt" )._y == y, "install: the five profile buttons share one row" )
		find( page, "Button", "Raid" ):Fire( "OnClick" )
		ok( activated[ 1 ] == "Raid" and wiz._status == "3 / 6", "install: a profile button activates it and moves on" )
		ok( count( page, "CheckBox" ) == 6 and find( page, "Button", L.INSTALL_RESET_POSITIONS ),
			"install: page 3 has the six display toggles and the position reset" )
		local player3D = find( page, "CheckBox", L.CFG_UNIT_PLAYER .. " - " .. L.CFG_PORTRAITS_3D )
		local target3D = find( page, "CheckBox", L.CFG_UNIT_TARGET .. " - " .. L.CFG_PORTRAITS_3D )
		local before = player3D:GetValue()
		target3D:Toggle()
		ok( player3D:GetValue() == before and E.Config.profile.portraits3DTarget == target3D:GetValue(),
			"installer identifies and toggles the target portrait independently" )
		target3D:Toggle()
		local level = find( page, "CheckBox", L.CFG_SHOW_LEVEL )
		local shown = level:GetValue()
		saves, refreshes = 0, 0
		level:Toggle()
		ok( shown == (saved.showLevel and true or false) and E.Config.profile.showLevel == not shown
				and saves == 1 and refreshes == 1,
			"install: a display toggle writes its setting, saves and refreshes" )
		_G.__store = { ModernUI = { ["DnD:X"] = { posX = 1 } } }
		local reset = E.Fixators.ResetFixatorLayout
		E.Fixators.ResetFixatorLayout = function() _G.__store.ModernUI["DnD:X"] = nil end
		find( page, "Button", L.INSTALL_RESET_POSITIONS ):Fire( "OnClick" )
		E.Fixators.ResetFixatorLayout = reset
		ok( next( _G.__store.ModernUI ) == nil, "install: the position reset delegates to the layout adapter" )
		find( footer, "Button", L.INSTALL_PREV ):Fire( "OnClick" )
		ok( wiz._status == "2 / 6", "install: Back returns to the previous page" )
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_LAYOUT
				and texts( page, "Button" ) == L.INSTALL_LAYOUT_CLASSIC .. "|" .. L.INSTALL_LAYOUT_MODERN,
			"install: page 4 has the two layout presets" )
		-- no DnD frames in the harness: a preset has nothing to apply and says so
		DnD = nil
		local said = {}
		E.Formatting.ChatSay = function( _, msg ) said[ #said + 1 ] = msg end
		find( page, "Button", L.INSTALL_LAYOUT_CLASSIC ):Fire( "OnClick" )
		find( page, "Button", L.INSTALL_LAYOUT_MODERN ):Fire( "OnClick" )
		ok( said[ 1 ] == L.INSTALL_CLASSIC_EMPTY and said[ 2 ] == L.INSTALL_MODERN_EMPTY and wiz._status == "4 / 6",
			"install: a layout button applies its preset and stays on the page" )
		E.Formatting.ChatSay, DnD = saved.chatSay, saved.DnD

		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( texts( page, "Button" ) == L.INSTALL_AURA_PLAYER_WL .. "|" .. L.INSTALL_AURA_PLAYER_BL .. "|"
				.. L.INSTALL_AURA_TARGET_WL .. "|" .. L.INSTALL_AURA_TARGET_BL,
			"install: page 5 has the four aura lists" )
		local nBefore = #opened
		find( page, "Button", L.INSTALL_AURA_TARGET_WL ):Fire( "OnClick" )
		ok( #opened == nBefore + 1 and opened[ #opened ]._title == L.INSTALL_AURA_TARGET_WL and wiz._released == false,
			"install: an aura list button opens the list editor over the wizard" )
		E.Config.CloseAuraListEditor()
		find( footer, "Button", L.INSTALL_NEXT ):Fire( "OnClick" )
		ok( wiz._title == L.INSTALL_TITLE_DONE and wiz._status == "6 / 6"
				and texts( footer, "Button" ) == L.INSTALL_PREV .. "|" .. L.INSTALL_FINISH,
			"install: the last page ends with Back and Finish, no Skip" )
		ok( footer._y == footY and footer.children[ 3 ]._x == find( footer, "Button", L.INSTALL_FINISH )._x
				and find( footer, "Button", L.INSTALL_FINISH )._x > 400,
			"install: the footer and its right-hand button stand in the same place on every page" )
		E.Config.NextInstallPage()
		ok( wiz._status == "6 / 6", "install: there is no page after the last" )
		saves = 0
		find( footer, "Button", L.INSTALL_FINISH ):Fire( "OnClick" )
		ok( wiz._released == true and E.Config.profile.installCompleted == true and saves == 1,
			"install: Finish closes the wizard and marks the install as done" )

		-- reopening starts over; Skip, the close cross and Esc close it too
		E.Config.ShowInstallWizard()
		E.Config.NextInstallPage()
		local n1 = #opened
		E.Config.ShowInstallWizard()
		ok( #opened == n1 + 1 and opened[ #opened ]._status == "1 / 6" and opened[ #opened ]._released == false,
			"install: opening the wizard again starts from page 1 in a fresh window" )
		E.Config.PreviousInstallPage()
		ok( opened[ #opened ]._status == "1 / 6", "install: there is no page before the first" )
		find( opened[ #opened ], "Button", L.INSTALL_SKIP ):Fire( "OnClick" )
		ok( opened[ #opened ]._released == true, "install: Skip closes the wizard" )
		E.Config.ToggleInstallWizard()
		wiz = opened[ #opened ]
		ok( wiz._released == false, "install: toggle opens a closed wizard" )
		wiz:Fire( "OnClose" )
		ok( wiz._released == true, "install: the close cross / Esc close the wizard" )
		E.Config.ToggleInstallWizard(); E.Config.ToggleInstallWizard()
		ok( opened[ #opened ]._released == true, "install: toggle closes an open wizard" )
		E.Config.HideInstallWizard()   -- hiding a hidden wizard is harmless

		E.Config.profile.installCompleted, saves = false, 0
		E.Config.InstallWizardFirstRun()
		wiz = opened[ #opened ]
		E.Config.ReleaseInstallWizard()
		E.Config.ReleaseInstallWizard()
		ok( wiz._released and not E.Config.profile.installCompleted and saves == 0,
			"install: releasing the wizard on unload is idempotent and leaves first run pending" )
		E.Config.InstallWizardFirstRun()
		wiz = opened[ #opened ]
		ok( not wiz._released, "install: unfinished wizard opens on the next first run" )
		wiz:Fire( "OnClose" )
		ok( wiz._released and E.Config.profile.installCompleted and saves == 1,
			"install: closing the reopened wizard still saves completion once" )

		E.Config.ProfileActivate, E.Config.ApplyAllRefresh, E.Config.SaveSettings = saved.profileActivate, saved.applyAllRefresh, saved.saveSettings
		common.GetAddonName, _G.__store = saved.GetAddonName, saved.store
		E.Config.profile.installCompleted, E.Config.profile.showLevel = saved.completed, saved.showLevel
	end

	common.GetPosConverterParams = savedGPCP
	LibStub.libs[ "AceGUI-Allods" ], LibStub.minors[ "AceGUI-Allods" ] = savedLib, savedMinor
end
