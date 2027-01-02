local ok, delayRef, applyConfiguredRefresh = ...

------------------------------------------------------- Phase E: options table + ACD
do
	E.Config.ApplyAllRefresh = function() end

	local opts = E.Config.BuildOptionsFromContent()
	ok(type(opts) == "table" and opts.type == "group", "buildOptionsFromContent returns a group tree")

	-- registry validation (throws on malformed nodes)
	local AceConfig = LibStub("AceConfig-3.0")
	local regOk, regErr = pcall(function() AceConfig:RegisterOptionsTable("ModernUI", opts) end)
	ok(regOk, "AceConfigRegistry accepts the generated table (" .. tostring(regErr) .. ")")

	-- structure (ElvUI page anatomy): ROOT is a tree of categories; a multi-tab
	-- category has childGroups="tab" with each tab a leaf page; a leaf page flows
	-- its controls and nests per-unit entries as inline boxes; profiles via AceDBOptions
	ok(opts.args.general and opts.args.unitframes and opts.args.maps,
		"category groups present in canonical order source")
	ok(opts.args.general.childGroups == "tab"
		and opts.args.general.args.tab_general and opts.args.general.args.tab_general.type == "group"
		and not opts.args.general.args.tab_general.inline
		and opts.args.general.args.tab_fonts,
		"multi-tab category becomes a tab strip of leaf pages")
	local single = opts.args.unitframes.args.tab_single
	ok(opts.args.unitframes.childGroups == "tab" and single and single.type == "group"
		and single.childGroups == "tab"
		and single.args.unit_player and single.args.unit_player.type == "group",
		"per-unit entries form a 2nd-level tab strip (player/target/pet/tot)")
	-- 3rd level: each unit is a tree of sub-sections (Общие/Портрет/Ауры/Текст)
	local pl = single.args.unit_player
	ok(pl.childGroups == "tree"
		and pl.args.sec_general and pl.args.sec_general.type == "group"
		and pl.args.sec_auras and next(pl.args.sec_auras.args) ~= nil,
		"player unit splits into a sub-section tree (general/portrait/auras/text)")
	-- the aura-bar controls landed in the auras section, not general
	ok(pl.args.sec_auras.args.showPlayerAuraBars and pl.args.sec_auras.args.auraBarPlayerMax,
		"aura controls route to the auras sub-section")
	do
		local frames = opts.args.unitframes.args
		local layout = frames.tab_group.args.layout.args
		local res = frames.tab_group.args.smartRes.args
		ok(res.groupSmartResCombat.type == "toggle" and res.groupSmartResOutOfCombat.type == "toggle"
			and res.groupSmartResCombat.get() == false and res.groupSmartResOutOfCombat.get() == false,
			"combat and out-of-combat resurrection start disabled and separate from bindings")
		res.groupSmartResCombat.set(nil, true)
		ok(res.groupSmartResCombat.get() and not res.groupSmartResOutOfCombat.get(),
			"the combat switch leaves the out-of-combat setting unchanged")
		res.groupSmartResCombat.set(nil, false)
		res.groupSmartResOutOfCombat.set(nil, true)
		ok(res.groupSmartResOutOfCombat.get() and not res.groupSmartResCombat.get() and res.hint2,
			"out-of-combat resurrection is independent and the hint wraps across rows")
		res.groupSmartResOutOfCombat.set(nil, false)
		PUMP(1)
		FIRE("EVENT_SECOND_TIMER")
		FIRE("EVENT_SECOND_TIMER")
		ok(layout.test_party.type == "execute" and layout.test_raid.type == "execute"
			and layout.test_raid.name():find(L.TEST_SHOW, 1, true), "group layout has both test buttons")
		ok(pl.args.sec_general.args.test_player and pl.args.sec_auras.args.test_buffs
			and pl.args.sec_auras.args.test_auras and frames.tab_cast.args.test_cast
			and opts.args.classPanels.args.test_class and not frames.tab_general.args.test_class, "unit tests are accessible on the relevant pages")
		ok(opts.args.classPanels.args.test_bard and opts.args.databars.args.tab_spark.args.test_spark,
			"bard and progress bars have test buttons")
	end
	do
		local page = opts.args.classPanels.args
		local function translated(key) return Locales.rus[key] and Locales.eng[key] end
		local count = 0
		for class, names in pairs(E.Config.classResources) do
			count = count + 1
			page.class.set(nil, class)
			ok(translated("PANEL_" .. class) and not page["stock_" .. class].hidden()
				and page.tracker.hidden() == (class ~= "BARD"), "class selection and tracker " .. class)
			for _, name in ipairs(names) do
				local toggle, picker = page["show_" .. name], page["color_" .. name]
				local r, g, b, a = picker.get()
				ok(translated("RESOURCE_" .. name) and not toggle.hidden() and toggle.get() and not picker.hidden()
					and r and g and b and a, "class row has a default color and two labels " .. name)
			end
		end
		ok(count == 11 and translated("RESOURCE_EngineerCooling") and translated("CLASS_HEATING")
			and translated("CLASS_CURRENT"), "all classes, temperature and panel labels")
		local original, prompt = E.Config.profile, {}
		page.class.set(nil, "DRUID")
		ok(page.stock_DRUID.confirm(prompt) == L.CLASS_CONFIRM, "embedded stock frame asks for confirmation")
		E.Config.profile = E.Formatting.DeepCopy(original)
		E.Config.profile.classPanels.DRUID = nil
		page.stock_DRUID.func(prompt)
		ok(not E.Config.ClassPanel("DRUID"), "an answer cannot switch the player frame on a different profile")
		E.Config.profile.classBarPipWidth = 204
		page.override_classBarPipWidth.set(nil, true)
		ok(E.Config.ClassSetting("DRUID", "classBarPipWidth") == 200 and E.Config.ValidClassPanels(E.Config.profile.classPanels),
			"an override copied from a legacy profile is valid for export")
		E.Config:CancelChanges()
		E.Config.profile, E.Config.selectedClass = original, nil
	end
	-- a tabless category (info: entries all tab=default) is itself the leaf page
	ok(opts.args.info and opts.args.info.childGroups == nil and next(opts.args.info.args) ~= nil,
		"tabless category is a single flowing leaf page")
	-- label rows resolve their text from e.text (a function on the Info page), not
	-- e.label — else they render as "?nil?"
	local infoTitle = opts.args.info.args.info_title
	ok(infoTitle and infoTitle.type == "header" and type(infoTitle.name) == "string"
		and infoTitle.name ~= "" and not infoTitle.name:match("^%?"),
		"label rows resolve e.text (not ?nil?)")
	-- stub (not-yet-implemented) categories with no content are omitted, not shown
	-- as "В разработке" placeholder pages
	ok(not opts.args.cooldown and not opts.args.skins
		and not opts.args.chat and not opts.args.filters,
		"empty stub categories are dropped from the menu")
	-- bags graduated from stub: the ElvUI Bags page, minus the tabs nothing fills
	do
		local bags = opts.args.bags
		local a = bags and bags.args or {}
		local function kind(tab, key)
			local node = a[tab] and a[tab].args[key]
			return node and node.type
		end
		ok(kind("tab_general", "bagsStockSkin") == "toggle" and kind("tab_general", "bagsWidth") == "range"
			and kind("tab_general", "bagsSlotSize") == "range" and kind("tab_general", "bagsSpacing") == "range"
			and kind("tab_general", "bagsItemLevel") == nil and kind("tab_general", "bagsItemLevelThreshold") == nil and kind("tab_general", "bagsQualityColors") == "toggle" and kind("tab_general", "bagsTempTime") == "toggle" and kind("tab_general", "bagsQualityPercent") == "toggle"
			and kind("tab_general", "bagsMoneyText") == "toggle" and kind("tab_general", "bagsMoneyIcons") == "toggle" and kind("tab_general", "bagsStockBank") == "toggle"
			and kind("tab_general", "bankWidth") == "range" and kind("tab_general", "bankSlotSize") == "range"
			and kind("tab_general", "bankSpacing") == "range" and kind("tab_general", "bagsMoneyFormat") == "select"
			and kind("tab_colors", "bagFrameBg") == "color" and kind("tab_colors", "bagSlotBg") == "color" and kind("tab_colors", "bagSlotBorder") == "color"
			and kind("tab_general", "bagsSlotSkin") == "toggle" and kind("tab_sort", "bagsSortAscending") == "toggle",
			"bags category is live with its general and colors tabs: the stock bag in our shape")
		-- our own bag and bank windows are experimental: /mui bags only, no row anywhere on the page
		local shown = nil
		for _, key in ipairs({ "bagsEnabled", "bagsSplit", "bagsSplitSpacing", "bagsReverseSlots",
			"bagsQuestColors", "bagsNewItemGlow", "bagsClearSearchOnClose", "bankEnabled",
			"bagQuestItem", "bagNewGlow",
			}) do
			if a[key] then shown = key end
			for _, tab in pairs(a) do
				if tab.args and tab.args[key] then shown = key end
			end
		end
		ok(bags and shown == nil and kind("tab_sort", "bagsSortInverted") == "toggle"
				and kind("tab_sort", "bagsSortCompact") == "toggle",
			"bags: the experimental own window has no settings row (" .. tostring(shown) .. ")")
		-- every label of the page is in both languages (eng is what a non-Russian client shows)
		local src = io.open("src/ModernUI/Scripts/Config/Options/Controls.lua"):read("*a")
		local labels, missing = 0, nil
		for key in src:gmatch('"(CFG_BG_[%u_]+)"') do
			labels = labels + 1
			if not Locales.rus[key] or not Locales.eng[key] then missing = key end
		end
		ok(labels >= 24 and missing == nil, "bags: every label of the page is in rus and eng (" .. tostring(missing) .. ")")
		ok(bags and not a.tab_bagbar and not a.tab_vendor,
			"bags: the bag bar and vendor tabs have no rows and are not shown")
		local savedApply, savedSize, applies = E.Bags.ApplyBagsSettings, E.Config.profile.bagsSlotSize, 0
		local originalWrite, writes = userMods.SetGlobalConfigSection, 0
		local originalFull, full = E.Config.ApplyAllRefresh, 0
		E.Config.ApplyAllRefresh = function() full = full + 1 end
		E.Bags.ApplyBagsSettings = function() applies = applies + 1 end
		userMods.SetGlobalConfigSection = function(section, data)
			if section == E.Config.SETTINGS_SECTION then writes = writes + 1 end
			originalWrite(section, data)
		end
		local size = a.tab_general and a.tab_general.args.bagsSlotSize
		local unrelated, saved = 0, {}
		for _, module in ipairs({ E.Group, E.Player, E.Target, E.Minimap, E.DataBars, E.Nameplates }) do
			saved[module] = module.ApplySettings
			module.ApplySettings = function() unrelated = unrelated + 1 end
		end
		local previous = delayRef()
		for i = 31, 40 do size.set(nil, i) end
		ok(writes == 0 and applies == 0 and delayRef() == previous + 1, "ten edits queue one apply without writing")
		PUMP(1)
		FIRE("EVENT_SECOND_TIMER")
		FIRE("EVENT_SECOND_TIMER")
		ok(writes == 1 and full == 0, "AceDB flushes the burst once without a full refresh")
		userMods.SetGlobalConfigSection = originalWrite
		for module, method in pairs(saved) do module.ApplySettings = method end
		ok(unrelated == 0, "bag size edits leave unrelated modules alone")
		ok(size and size.min == 24 and size.max == 48 and E.Config.profile.bagsSlotSize == 40 and applies == 1,
			"bags: the slot size stepper writes the setting and applies it")
		local c = E.Config.profile.colors.bagFrameBg
		local r0, g0, b0, a0 = c.r, c.g, c.b, c.a
		local frameBg = a.tab_colors and a.tab_colors.args.bagFrameBg
		if frameBg then frameBg.set(nil, 0.2, 0.3, 0.4) end
		PUMP(1)
		c = E.Config.profile.colors.bagFrameBg
		ok(frameBg and math.abs(c.r - 0.2) < 1e-9 and math.abs(c.b - 0.4) < 1e-9
			and c.a == a0 and applies == 2,
			"bags: a colour row writes settings.colors, keeps the alpha and applies it")
		c.r, c.g, c.b = r0, g0, b0
		E.Config:ApplyChanges({ "unknown-option" })
		PUMP(1)
		ok(full == 1, "unknown keys retain the full refresh fallback")
		E.Config.ApplyAllRefresh = originalFull
		E.Bags.ApplyBagsSettings, E.Config.profile.bagsSlotSize = savedApply, savedSize
	end
	-- nameplates graduated from stub to a live category (nameplates v1)
	ok(opts.args.nameplates and opts.args.nameplates.args.tab_general
		and opts.args.nameplates.args.tab_colors
		and opts.args.nameplates.args.tab_target
		and opts.args.nameplates.args.tab_general.args.nameplatesEnabled,
		"nameplates category is live with its three tabs")
	ok(opts.args.profiles and opts.args.profiles.type == "group"
		and opts.args.profiles.args and next(opts.args.profiles.args) ~= nil,
		"profiles group comes from AceDBOptions over the AceDB store")
	ok(opts.args.general.args.tab_general.args.loginMessage
		and opts.args.general.args.tab_general.args.loginMessage.type == "toggle",
		"a known toggle landed on its tab page")
	-- top toolbar: Install/Status/Anchors are root-level execute nodes (the
	-- tree's only non-group args -> the dialog header strip), NOT category content
	ok(opts.args._hdr_install and opts.args._hdr_install.type == "execute"
		and opts.args._hdr_install.customWidth == 130
		and opts.args._hdr_status and opts.args._hdr_anchors,
		"header toolbar buttons are root-level execute nodes, not under a category")
	-- What's New pointed at a developer file the player does not have; it is
	-- gone rather than kept as a second changelog to drift
	ok(opts.args._hdr_whatsnew == nil, "header: no What's New button")
	-- Status prints the support line: build, settings version, profile, language
	do
		local savedVersion = E.VERSION
		E.VERSION = "v9.9.9 (abcdef12)"
		opts.args._hdr_status.func()
		local m = CHAT_TAIL()
		local msg = m and m.msg or ""
		ok(msg:find("v9.9.9 (abcdef12)", 1, true)
			and msg:find("v" .. tostring(E.Config.profile.version), 1, true)
			and msg:find(E.Config.ProfileActive(), 1, true)
			and msg:find("rus", 1, true),
			"header: Status prints build, settings version, profile and language (" .. msg .. ")")
		E.VERSION = savedVersion
	end

	-- coverage: every translatable CONTENT kind appears in the tree
	local counts = {}
	local function walk(node)
		for _, child in pairs(node.args or {}) do
			counts[child.type] = (counts[child.type] or 0) + 1
			if child.args then walk(child) end
		end
	end
	walk(opts)
	ok((counts.toggle or 0) >= 60, "toggles translated (" .. tostring(counts.toggle) .. ")")
	ok((counts.range or 0) >= 30, "steppers translated (" .. tostring(counts.range) .. ")")
	ok((counts.select or 0) >= 10, "dropdowns translated (" .. tostring(counts.select) .. ")")
	ok((counts.color or 0) >= 14, "colors translated (" .. tostring(counts.color) .. ")")
	ok((counts.execute or 0) >= 4, "actions + listbtns translated (" .. tostring(counts.execute) .. ")")

	do
		local option = opts.args.modulectrl.args.useStockMinimap
		local old = E.Config.profile.useStockMinimap
		E.Config.profile.useStockMinimap = E.Config.schema.defaults.useStockMinimap
		ok(not option.get() and not E.Config.schema.defaults.minimapStockSkin, "experimental maps default off")
		option.set(nil, true)
		ok(option.get() and not E.Config.profile.useStockMinimap, "enabling the MUI map switches off stock")
		option.set(nil, false)
		ok(not option.get() and E.Config.profile.useStockMinimap, "disabling the MUI map restores stock")
		E.Config.profile.useStockMinimap = old
	end
	-- get/set through the real Ace plumbing (AceConfigCmd drives info paths)
	local AceConfigCmd = LibStub("AceConfigCmd-3.0")
	E.Config.profile.loginMessage = true
	AceConfigCmd:HandleCommand("mui", "ModernUI", "general tab_general loginMessage off")
	ok(E.Config.profile.loginMessage == false, "toggle set() writes through to settings")
	AceConfigCmd:HandleCommand("mui", "ModernUI", "general tab_general loginMessage on")
	ok(E.Config.profile.loginMessage == true, "toggle round-trips")

	-- alpha-percent stepper transform (display 0..100 <-> stored 0..1)
	local dim = opts.args.unitframes.args.tab_general.args.dimUnavailableAlpha
	ok(dim and dim.type == "range" and dim.min == 20 and dim.max == 100,
		"alpha stepper kept its display range")
	dim.set(nil, 60)
	ok(math.abs(E.Config.profile.dimUnavailableAlpha - 0.6) < 1e-9, "alpha stepper stores /100")
	ok(dim.get() == 60, "alpha stepper displays *100")

	-- color set preserves the stored alpha channel
	local colorNode = opts.args.unitframes.args.tab_colors.args.mpMana
	ok(colorNode ~= nil, "a color node exists in the tree")
	if colorNode then
		E.Config.profile.colors = E.Config.profile.colors or {}
		local before
		local _, _, _, a0 = colorNode.get()
		before = a0
		colorNode.set(nil, 0.25, 0.5, 0.75)
		local r1, _, b1, a1 = colorNode.get()
		ok(math.abs(r1 - 0.25) < 1e-9 and math.abs(b1 - 0.75) < 1e-9, "color set() writes rgb")
		ok(a1 == before, "color set() preserves the stored alpha")
	end

	E.Config:CancelChanges()
	do
		local dialog = E.Libs.ACD
		local original = dialog.OpenFrames.ModernUI
		local labels = 0
		local button = { type = "Button", _acdReload = function() labels = labels + 1 end }
		local page = { children = { button, { type = "Slider", _acdReload = function() error("slider rebuilt") end } } }
		dialog.OpenFrames.ModernUI = page
		E.Config.MuiTestOptionsChanged()
		ok(labels == 1 and dialog.OpenFrames.ModernUI == page, "test captions update in the existing dialog")
		dialog.OpenFrames.ModernUI = original
	end
	-- the dialog renders end-to-end through a mock provider (the AceGUI
	-- provider is engine-facing)
	local ACD = LibStub("AceConfigDialog-Allods")
	local rendered, navs = {}, 0
	local mock = {
		CreateWindow = function() return { "win" } end,
		CreateGroup = function(_, parent) return parent end,
		CreateDropdownGroup = function(_, parent, groups, onSelect, status)
			navs = navs + 1
			local pick = status and status.selected or (groups[1] and groups[1].value)
			if pick and onSelect then onSelect(pick, parent) end
			return parent
		end,
		AddToggle = function(_, _, o) rendered[#rendered + 1] = "toggle:" .. tostring(o.name) end,
		AddRange = function(_, _, o) rendered[#rendered + 1] = "range:" .. tostring(o.name) end,
		AddSelect = function(_, _, o) rendered[#rendered + 1] = "select:" .. tostring(o.name) end,
		AddInput = function(_, _, o) rendered[#rendered + 1] = "input" end,
		AddColor = function(_, _, o) rendered[#rendered + 1] = "color:" .. tostring(o.name) end,
		AddExecute = function(_, _, o) rendered[#rendered + 1] = "execute:" .. tostring(o.name) end,
		AddLabel = function(_, _, t) rendered[#rendered + 1] = "label" end,
		Finish = function() end,
		Close = function() end,
	}
	ACD:SetWidgetProvider(mock)
	local openOk, openErr = pcall(function() ACD:Open("ModernUI") end)
	ok(openOk, "ACD renders the tree through a provider (" .. tostring(openErr) .. ")")
	ok(navs >= 1, "category nav rendered (tree falls back to dropdown nav in the mock)")
	ok(#rendered > 0, "flat controls rendered for the default category")
	ACD:Close("ModernUI")

	-- E.Config wiring: registration; an unregistered dialog says so in chat
	E.Config.optionsRegistered = nil
	E.Config:OnEnable()
	ok(E.Config.optionsRegistered == true, "E.Config:OnEnable registers the options")
	E.Config.optionsRegistered = false
	local opened = E.Config:OpenDialog()
	local notice = CHAT_TAIL()
	ok(opened == false and ACD.OpenFrames["ModernUI"] == nil
			and notice and notice.msg:find(L.MSG_CFG_UNAVAILABLE, 1, true) ~= nil,
		"OpenDialog: unregistered, it opens nothing and says so in chat")

	-- E.Config prefers ACD's default AceGUI provider when toolkit + host exist
	local fakeGUI = LibStub:NewLibrary("AceGUI-Allods", 1)
	local hostStub = {}
	local guiCalls = { host = 0, reactions = 0, override = 0, firstRun = 0 }
	E.Config.InstallWizardFirstRun = function()
		if guiCalls.host == 1 then guiCalls.firstRun = guiCalls.firstRun + 1 end
	end
	fakeGUI.AllodsBackend = {
		SetHost = function(_, h)
			guiCalls.host = guiCalls.host + 1
			if h ~= hostStub then error("wrong host") end
		end,
		RegisterReactions = function() guiCalls.reactions = guiCalls.reactions + 1 end,
	}
	mainForm = { GetChildChecked = function(_, name)
		if name == "AceGUIHost" then return hostStub end
	end }
	local realSetProvider = ACD.SetWidgetProvider
	ACD.SetWidgetProvider = function() guiCalls.override = guiCalls.override + 1 end
	E.Config.optionsRegistered = nil
	E.Config:OnEnable()
	ok(E.Config.optionsRegistered == true, "OnEnable registers with the AceGUI toolkit present")
	ok(guiCalls.host == 1 and guiCalls.reactions == 1, "OnEnable binds the AceGUI backend to AceGUIHost")
	ok(guiCalls.override == 0, "OnEnable leaves ACD's default AceGUI provider in charge")
	ok(guiCalls.firstRun == 1, "OnEnable opens the first-run wizard only after the host is bound")
	local defW, defH = ACD:GetDefaultSize("ModernUI")
	ok(defW == 700 and defH == 600, "OnEnable registers the 700x600 dialog size")
	ACD.SetWidgetProvider = realSetProvider
	mainForm = nil
	E.Config.InstallWizardFirstRun = nil

	dofile("tests/unit/universe.lua")(ok)
	dofile("tests/unit/plate_auras.lua")(ok)
	-- ProfileShare: serializer round-trip through the real import path
	E.Config.profile.tickMs = 123
	local exported = E.Config.MuiProfileExportString()
	ok(type(exported) == "string" and #exported > 0, "profile export yields a string")
	E.Config.profile.tickMs = 500
	local okImp = E.Config.MuiProfileImportString(exported)
	ok(okImp == true and E.Config.profile.tickMs == 123, "profile import restores exported values")
	ok(E.Config.profile.version == E.Config.CURRENT_SETTINGS_VERSION, "import stamps the current settings version")
	do
		local serialize = LibStub("AceSerializer-3.0")
		local profile = E.Config.profile
		local bad = serialize:Serialize({ version = 77, showPlayer = "yes", tickMs = 999 })
		ok(not E.Config.MuiProfileImportString(bad) and profile.tickMs == 123 and profile == E.Config.profile,
			"schema rejects malformed full profiles without changing the active table")
		local data = E.Config:ExportProfile({ classicPositions = {}, groupClickLeft = "select", ignored = 7 })
		ok(data.classicPositions and data.groupClickLeft == "select" and not data.ignored,
			"schema includes optional v77 layout and click fields")
		ok(E.Config:View("nameplates").npCutawayEnabled == profile.npCutaway,
			"schema view distinguishes the cutaway toggle and colour")
	end
	-- forge a newer-version payload
	E.Config.profile.tickMs = 500
	do
		local Ser = LibStub("AceSerializer-3.0")
		local t = { version = E.Config.CURRENT_SETTINGS_VERSION + 5, tickMs = 1 }
		local refused = E.Config.MuiProfileImportString(Ser:Serialize(t))
		ok(refused == false and E.Config.profile.tickMs == 500, "newer-version import is refused (only-up rule)")
	end
	do
		local Ser = LibStub("AceSerializer-3.0")
		local previous = E.Config.MuiProfileExportString()
		local profile = E.Config.profile
		local savedStock, savedApply = E.Stock.ApplyStockAddons, E.Config.ApplyAllRefresh
		local calls = {}
		E.Stock.ApplyStockAddons = function() calls[#calls + 1] = "stock:" .. tostring(E.Config.profile.useStockRaid) end
		E.Config.ApplyAllRefresh = function() calls[#calls + 1] = "paint:" .. tostring(E.Config.profile.useStockRaid) end

		local imported = E.Config.MuiProfileImportString(Ser:Serialize({
			version = E.Config.CURRENT_SETTINGS_VERSION, useStockRaid = true, tickMs = 321,
		}))
		ok(imported and E.Config.profile == profile and E.Config.profile.tickMs == 321
			and E.Config.profile.groupPartyWidth == 200 and E.Config.profile.groupRaidHeight == 38
			and E.Config.profile.groupRaidWidth == 130 and type(E.Config.profile.groupAuraList) == "table",
			"older profile imports restore new AceDB defaults in the active table")
		ok(table.concat(calls, ",") == "stock:true,paint:true", "stock raid loads before import repaints")

		calls = {}
		E.Config.MuiProfileImportString(Ser:Serialize({ version = E.Config.CURRENT_SETTINGS_VERSION, useStockRaid = false }))
		ok(table.concat(calls, ",") == "stock:false,paint:false", "stock raid unloads before import repaints")
		E.Stock.ApplyStockAddons, E.Config.ApplyAllRefresh = savedStock, savedApply
		E.Config.MuiProfileImportString(previous)
	end
	do
		local playerSlot = E.Config.profile.groupFrameShowSelf
		local savedParty, savedRaid, savedReady = E.Group.RefreshParty, E.Group.RefreshRaid, E.Group.RefreshReadyCheck
		local calls = {}
		E.Group.RefreshParty = function() calls[#calls + 1] = "party" end
		E.Group.RefreshRaid = function() calls[#calls + 1] = "raid" end
		E.Group.RefreshReadyCheck = function() calls[#calls + 1] = "ready" end
		E.Config.profile.groupFrameShowSelf = not playerSlot
		applyConfiguredRefresh()
		ok(table.concat(calls, ","):find("party,raid,ready", 1, true) ~= nil,
			"showing self repaints the ready check after the new slot layout")
		E.Config.profile.groupFrameShowSelf = playerSlot
		E.Group.RefreshParty, E.Group.RefreshRaid, E.Group.RefreshReadyCheck = savedParty, savedRaid, savedReady
	end
end
