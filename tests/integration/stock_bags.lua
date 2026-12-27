local ok, BASE, inject = ...

------------------------------------------------------- Bags: the stock window in our shape
do
	-- the layout: stock rows of 6 stand side by side, as many as the width holds
	local S = E.Bags.BagStockLayout({ width = 480, size = 36, spacing = 2, lines = 14, perLine = 6 })
	ok(S.across == 2 and S.rows == 7 and S.lineW == 228 and S.step == 38 and S.width == 454 and S.height == 264,
		"bagskin: 14 rows of 6 in a 480 wide area stand two across, seven down ("
			.. S.across .. "x" .. S.rows .. " " .. S.width .. "x" .. S.height .. ")")
	ok(S.line[1].col == 0 and S.line[1].row == 0 and S.line[2].col == 1 and S.line[2].row == 0
			and S.line[3].col == 0 and S.line[3].row == 1 and S.line[14].col == 1 and S.line[14].row == 6,
		"bagskin: the rows fill our grid left to right, top to bottom")
	local S1 = E.Bags.BagStockLayout({ width = 100, size = 36, spacing = 2, lines = 5, perLine = 6 })
	ok(S1.across == 1 and S1.rows == 5, "bagskin: too narrow for two - one across, never none")
	local S2 = E.Bags.BagStockLayout({ width = 5000, size = 36, spacing = 2, lines = 3, perLine = 6 })
	ok(S2.across == 3 and S2.rows == 1 and S2.line[4] == nil, "bagskin: never more across than there are rows shown")
	local S3 = E.Bags.BagStockLayout({ width = 454, size = 36, spacing = 2, lines = 14, perLine = 6 })
	ok(S3.across == 2, "bagskin: the gap after the last slot is not needed to fit")

	-- the controller on a fake stock tree
	local function W(name, place)
		local w = { name = name, kids = {}, place = place or {}, vis = true, valid = true }
		function w:GetName() return self.name end
		function w:SetName(n) self.name = n end
		function w:GetChildUnchecked(n) return self.kids[n] end
		function w:GetNamedChildren() local t = {}; for _, c in pairs(self.kids) do t[#t + 1] = c end; return t end
		function w:GetSmartPlacementPlain() return self:GetPlacementPlain() end
		function w:GetPlacementPlain() local t = {}; for k, v in pairs(self.place) do t[k] = v end; return t end
		function w:SetPlacementPlain(p)
			for k, v in pairs(p) do self.place[k] = v end
			self.placements = (self.placements or 0) + 1
		end
		function w:HasActiveEffects() return self.resize == true end
		function w:FinishResizeEffect() self.resize = false end
		function w:IsVisible() return self.vis end
		function w:IsVisibleEx() return self.vis end
		function w:IsValid() return self.valid end
		function w:IsEqual(other) return self == other end
		function w:Show(v) self.vis = v end
		function w:AddChild(c) c.parent = self end
		function w:SetPriority(n) self.priority = n end
		function w:GetPriority() return self.priority or 0 end
		function w:GetRealRect() return { x1 = 0, y1 = 0, x2 = 0, y2 = 0 } end
		function w:GetVariant() return self.variant or 0 end
		function w:CreateChildByDesc(desc) local c = W(desc); c.vis = false; c.made = desc; return c end
		function w:SetVal(k, v) self.val = userMods.FromWString(v) end
		function w:SetClassVal(k, v) self.class = v end
		function w:DestroyWidget() self.valid = false end
		function w:SetBackgroundColor(c) self.color = c end
		function w:HasBackground() return self.noBack ~= true end
		function w:GetBackgroundColor() return self.color or { r = 1, g = 1, b = 1, a = 1 } end
		function w:GetWidgetDesc() return self.name end
		function w:SetFade(f) self.fade = f end
		function w:GetFade() return self.fade or 1 end
		function w:GetInstanceId() return tostring(self) end
		return w
	end
	local bagWin = W("Bag", { posX = 100, posY = 5, sizeX = 338, sizeY = 863, sizingX = 2, sizingY = 2 })
	local area = W("Area", { posX = 24, posY = 80, highPosX = 20, highPosY = 105, sizeX = 294, sizeY = 678 })
	local art = W("BagFrame")
	art.priority = -3
	bagWin.kids.Area, bagWin.kids.BagFrame = area, art
	for k = 1, 14 do
		local line = W("SlotLine", { posX = 0, highPosX = 0, posY = (k - 1) * 48, sizeY = 54 })
		area.kids[string.format("SlotLine%02d", k)] = line
		for j = 1, 6 do
			local cell = W("Item", { posX = 5 + (j - 1) * 48, posY = 0, sizeX = 44, sizeY = 44 })
			cell.AddChild = function(self, c) c.parent = self; if c.made == "SLOTBG" then self.back = c end end
			line.kids[string.format("Item%02d", j)] = cell
		end
	end
	for k = 11, 14 do area.kids[string.format("SlotLine%02d", k)].vis = false end   -- a bag of 60
	local form = W("ContextBag"); form.kids.Bag = bagWin
	local tabs = W("Tabs"); bagWin.kids.Tabs = tabs
	for t = 1, 4 do
		local tab = W("Tab")
		function tab:GetValuedText()
			if self.plainTabText then return userMods.ToWString(self.plainTabText) end
			return { ToWString = function() return userMods.ToWString(self.tabText or "") end }
		end
		tabs.kids[string.format("Tab%02d", t)] = tab
	end
	tabs.kids.Tab01.variant = 1
	local bg = W("BagsStockBg")
	bg.kids.BagsStockTitle_ElvUI, bg.kids.BagsStockClose_ElvUI, bg.kids.BagsStockClose_Classic = W("TITLE"), W("CLOSE"), W("CLOSE_C")
	bg.kids.BagsStockTitle_Classic, bg.kids.BagsStockSearchLabel_Classic = W("TITLE"), W("LABEL")
	bg.kids.BagsStockSortOpt_ElvUI, bg.kids.BagsStockSortOpt_Classic, bg.kids.BagsStockSlotBg = W("SORTOPT"), W("SORTOPT"), W("SLOTBG")
	bg.kids.BagsStockMenu, bg.kids.BagsStockCheck_ElvUI, bg.kids.BagsStockCheck_Classic = W("MENU"), W("CHECK"), W("CHECK")
	-- the theme of the settings window decides which sort button and tab face are cloned
	local svTheme = E.Config.profile.aceTheme
	E.Config.profile.aceTheme = "ElvUI"
	bg.kids.BagsStockSortBtn_ElvUI, bg.kids.BagsStockSearchLabel_ElvUI, bg.kids.BagsStockTab_ElvUI = W("SORTBTN"), W("LABEL"), W("TAB")
	bg.kids.BagsStockSortBtn_Classic, bg.kids.BagsStockTab_Classic = W("SORTBTN_C"), W("TAB_C")
	for t = 1, 4 do tabs.kids[string.format("Tab%02d", t)].place = { posX = (t - 1) * 75, posY = 0, sizeX = 75, sizeY = 64 } end
	tabs.place = { alignX = 2, posX = 2, highPosY = 0, sizeX = 300, sizeY = 64 }
	local faces = {}
	tabs.AddChild = function(self, c) c.parent = self; faces[#faces + 1] = c end
	local invWas = { avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo }
	avatar.InventoryGetBaseBagSlotCount = function() return 60 end
	avatar.InventoryGetPocketsCount = function() return 2 end
	avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
	local head = W("Header")
	local close = W("Close", { posX = 0, highPosX = 1, posY = 16, sizeX = 52, sizeY = 52 })
	close.priority = 200
	bagWin.kids.Header, bagWin.kids.Close = head, close
	local dressed = {}
	bagWin.AddChild = function(self, c) c.parent = self; dressed[c.made or c.name] = c end
	local savedForm, savedMain = common.GetAddonMainForm, rawget(_G, "mainForm")
	common.GetAddonMainForm = function(name) return name == "ContextBag" and form or nil end
	rawset(_G, "mainForm", W("MainForm"))
	mainForm.kids.BagsStockBg = bg
	do
		local plain = mainForm.CreateChildByDesc
		mainForm.CreateChildByDesc = function(self, desc)
			local c = plain(self, desc)
			if desc == "SORTBTN" or desc == "TAB" or desc == "SORTBTN_C" or desc == "TAB_C" then c.kids.Caption = W("Caption") end
			if desc == "TAB" or desc == "TAB_C" then c.kids.TabCount = W("TabCount") end
			if desc == "CHECK" then c.kids.Label, c.kids.MarkOn = W("Label"), W("MarkOn") end
			if desc == "MENU" then
				c.rows = {}
				c.AddChild = function(me, k) k.parent = me; me.rows[#me.rows + 1] = k end
			end
			return c
		end
	end
	local sv = { E.Config.profile.bagsEnabled, E.Config.profile.bagsStockSkin, E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing }
	E.Config.profile.bagsEnabled, E.Config.profile.bagsStockSkin = false, true
	E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing = 500, 36, 2
	E.Bags.ApplyBagsSettings()
	local l1, l2, l3 = area.kids.SlotLine01, area.kids.SlotLine02, area.kids.SlotLine03
	ok(E.Bags.BagsStockStat().on and E.Bags.BagsStockStat().applies == 1, "bagskin: on with the setting while our own window is off")
	-- its sort buttons work before our own window was ever switched on: the sort names the container itself
	do
		local hadCL, hadInv, hadDep = rawget(_G, "containerLib"), rawget(_G, "ITEM_CONT_INVENTORY"), rawget(_G, "ITEM_CONT_DEPOSITE")
		local asked = {}
		rawset(_G, "ITEM_CONT_INVENTORY", 2); rawset(_G, "ITEM_CONT_DEPOSITE", 3)
		rawset(_G, "containerLib", { GetItems = function(c) asked[#asked + 1] = c == nil and "nil" or c; return {} end,
			GetSize = function(c) asked[#asked + 1] = c == nil and "nil" or c; return 0 end,
			IsOpen = function(c) asked[#asked + 1] = c == nil and "nil" or c; return true end })
		E.Bags.BagSortSection(1, true)
		local bagAsked = table.concat(asked, ",")
		asked = {}
		E.Bags.BankSort(true)
		local bankAsked = table.concat(asked, ",")
		ok(bagAsked ~= "" and not bagAsked:find("nil") and bagAsked:find("2") and bankAsked ~= "" and not bankAsked:find("nil")
				and bankAsked:find("3"),
			"bags: a sort asked without our window names its container (bag: " .. bagAsked .. "; bank: " .. bankAsked .. ")")
		rawset(_G, "containerLib", hadCL); rawset(_G, "ITEM_CONT_INVENTORY", hadInv); rawset(_G, "ITEM_CONT_DEPOSITE", hadDep)
		PUMP(2600); PUMP(1)
	end
	-- 500 - 24 - 20 = 456 of room: two rows of 228 across; 10 visible rows -> 5 down
	ok(l1.place.posX == 0 and l1.place.highPosX == 228 and l1.place.posY == 0
			and l2.place.posX == 228 and l2.place.highPosX == 0 and l2.place.posY == 0
			and l3.place.posX == 0 and l3.place.posY == 38 and l1.place.sizeY == 36,
		"bagskin: the stock rows stand two across by their margins, a step apart")
	local c2 = l1.kids.Item02
	ok(c2.place.posX == 38 and c2.place.sizeX == 36 and c2.place.sizeY == 36 and l1.kids.Item01.place.posX == 0,
		"bagskin: the slots take our size and spacing")
	-- our margins: 8 at the sides, 30 + 26 of header and search line, 8 + 22 + 4 of tabs under the slots
	ok(bagWin.place.sizeX == 8 + 454 + 8 and bagWin.place.sizeY == 56 + (5 * 38 - 2) + 34 and bagWin.place.posX == 100,
		"bagskin: the window is as big as the grid and our margins around it (" .. tostring(bagWin.place.sizeX) .. "x"
			.. tostring(bagWin.place.sizeY) .. ")")
	ok(bg.priority == -4, "bagskin: our background goes under the lowest thing in the window (" .. tostring(bg.priority) .. ")")
	ok(art.vis == false and bg.parent == bagWin and bg.vis == true and bg.color == E.Config.profile.colors.bagFrameBg,
		"bagskin: the stock frame art goes, our background comes")
	ok(head.fade == 0 and dressed.TITLE and dressed.TITLE.vis == true and dressed.TITLE.val == Locales.rus.BAGS_TITLE
			and dressed.TITLE.place.posX == 8 and dressed.TITLE.place.highPosX == 6 + 20 + 6 + 22 + 2 + 110 + 6,
		"bagskin: the stock header fades out, our title stands between the left margin and the buttons")
	ok(dressed.SORTOPT and dressed.SORTOPT.vis == true and dressed.SORTBTN.place.highPosX == 6 + 20 + 6 + 22 + 2,
		"bagskin: the button of the sort's options stands beside the cross, the sort button left of it")
	-- the sort's options: a menu of ours in the stock window, under the button
	do
		local savedSave, saves = E.Config.SaveSettings, 0
		E.Config.SaveSettings = function() saves = saves + 1 end
		local was = { E.Config.profile.bagsSortAscending, E.Config.profile.bagsSortCompact }
		E.Config.profile.bagsSortAscending, E.Config.profile.bagsSortCompact = false, true
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		local m = dressed.MENU
		ok(m and m.parent == bagWin and m.vis == true and m.priority == 300 and m.place.alignX == 1 and m.place.highPosX == 32
				and m.place.posY == 5 + 22 + 2 and m.place.sizeX == 260 and m.place.sizeY == 3 * 24 + 8 and #m.rows == 3,
			"sort menu: the button opens a menu of ours in the stock window, under itself")
		local asc, compact = m.rows[1], m.rows[2]
		ok(asc.color and asc.color.a == 0 and dressed.SORTOPT.color.a == 0 and dressed.SORTBTN.color.a == 0,
			"sort menu: the rows and the buttons are clear - an untouched button layer is white")
		ok(asc.kids.Label.val == Locales.rus.CFG_BG_SORT_ASCENDING and asc.kids.MarkOn.vis == false
				and compact.kids.MarkOn.vis == true and compact.place.posY == 4 + 24 and asc.place.sizeX == 252,
			"sort menu: a check box a setting, one under another, marked as the settings stand")
		REACT("mui_bagstock_sortcheck", { widget = asc })
		REACT("mui_bagstock_sortcheck", { widget = compact })
		ok(E.Config.profile.bagsSortAscending == true and E.Config.profile.bagsSortCompact == false and saves == 2
				and asc.kids.MarkOn.vis == true and compact.kids.MarkOn.vis == false,
			"sort menu: a click turns the setting, saves it and moves the mark")
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		ok(m.valid == false, "sort menu: the button closes an open menu")
		REACT("mui_bagstock_sortopt", { widget = dressed.SORTOPT })
		local m2 = dressed.MENU
		bagWin.vis = false
		PUMP(150)
		ok(m2 ~= m and m2.valid == false, "sort menu: ... and it goes with the window")
		bagWin.vis = true
		PUMP(150)
		E.Config.profile.bagsSortAscending, E.Config.profile.bagsSortCompact = unpack(was)
		E.Config.SaveSettings = savedSave
	end
	-- our background and rim under every slot
	local firstCell = l1.kids.Item01
	local backs = 0
	for _, line in pairs(area.kids) do for _, cell in pairs(line.kids) do if cell.back then backs = backs + 1 end end end
	PUMP(450)
	ok(backs == 84 and firstCell.back.vis == true and firstCell.back.priority == -1
			and firstCell.back.color == E.Config.profile.colors.bagSlotBorder
			and l1.color == nil and firstCell.color == nil,
		"bagskin: every slot gets our rim and background under what it shows; the stock slot itself is not touched (" .. backs .. ")")
	local oldBack = firstCell.back
	E.Config.profile.bagsSlotSkin = false
	PUMP(450)
	ok(oldBack.valid == false and firstCell.color == nil and E.Bags.BagsStockStat().on,
		"bagskin: the slot background setting off - the stock slots are back, the rest of the shape stays")
	E.Config.profile.bagsSlotSkin = true
	PUMP(150); PUMP(150)
	ok(firstCell.back.valid == true and firstCell.back ~= oldBack and firstCell.color == nil and l1.color == nil,
		"bagskin: ... and on again; neither a slot nor a line of slots is ever tinted - they have no back layer")
	ok(close.place.sizeX == 20 and close.place.sizeY == 20 and close.place.highPosX == 6 and close.place.posY == 5
			and dressed.CLOSE and dressed.CLOSE.vis == true and dressed.CLOSE.priority == 201
			and dressed.CLOSE.color.a == 1 and dressed.CLOSE.color.r == E.Config.profile.colors.bagFrameBg.r,
		"bagskin: the stock close button shrinks into the corner under our solid face of it")
	ok(area.place.sizeX == 454 and area.place.sizeY == 5 * 38 - 2 and area.place.posX == 8 and area.place.posY == 56
			and area.place.highPosX == 8 and area.place.highPosY == 34,
		"bagskin: the slot area takes the grid's size - the window is sized by it")
	local ap0 = E.Bags.BagsStockStat().applies
	PUMP(450)
	ok(E.Bags.BagsStockStat().applies == ap0, "bagskin: nothing changed - nothing is applied again")
	c2.place.posX, c2.place.sizeX = 53, 44                    -- the stock script put a slot back
	PUMP(250)
	ok(E.Bags.BagsStockStat().applies == ap0 + 1 and E.Bags.BagsStockStat().resets == 1 and c2.place.posX == 38,
		"bagskin: a slot the stock put back is ours again, and counted")
	ok(bagWin.place.sizingX == 2 and bagWin.place.sizingY == 2,
		"bagskin: the window keeps the resource's sizing - client 18.0 refuses a sizing change from a script")
	area.place.sizeY = 678                                    -- a tab switch: the area is tall again
	PUMP(250)
	ok(E.Bags.BagsStockStat().resets == 2 and area.place.sizeY == 5 * 38 - 2,
		"bagskin: ... so the area stays watched: the stock height it got back is ours again")
	-- client 18.0 refuses any sizing change from a script: the mock counts one instead of applying it
	local setP = bagWin.SetPlacementPlain
	local sizingWrites = 0
	bagWin.SetPlacementPlain = function(self, p)
		if p.sizingX ~= self.place.sizingX or p.sizingY ~= self.place.sizingY then
			sizingWrites = sizingWrites + 1
			p.sizingX, p.sizingY = self.place.sizingX, self.place.sizingY
		end
		setP(self, p)
	end
	E.Config.profile.bagsSpacing = 3; PUMP(250); E.Config.profile.bagsSpacing = 2; PUMP(250)
	ok(sizingWrites == 0, "bagskin: a re-apply asks for no sizing change (" .. sizingWrites .. ")")
	-- a window whose resource already sizes it on its own: the area need not be watched
	bagWin.place.sizingX, bagWin.place.sizingY = 0, 0
	E.Config.profile.bagsSpacing = 3; PUMP(250); E.Config.profile.bagsSpacing = 2; PUMP(250)
	local r0 = E.Bags.BagsStockStat().resets
	area.place.sizeY = 678
	PUMP(250)
	ok(E.Bags.BagsStockStat().resets == r0 and sizingWrites == 0,
		"bagskin: a window sized on its own by its resource - the area's stock height means nothing")
	bagWin.SetPlacementPlain = setP
	bagWin.place.sizingX, bagWin.place.sizingY = 2, 2
	area.kids.SlotLine11.vis = true                           -- a bigger tab
	PUMP(250)
	ok(bagWin.place.sizeY == 56 + (6 * 38 - 2) + 34,
		"bagskin: another number of rows shown - the window grows")
	E.Config.profile.bagsSlotSize = 30
	E.Bags.ApplyBagsSettings(); PUMP(250)
	ok(c2.place.sizeX == 30 and c2.place.posX == 32, "bagskin: a changed setting reshapes the open window")
	bagWin.vis = false
	local n = E.Bags.BagsStockStat().applies
	E.Config.profile.bagsSlotSize = 36
	E.Bags.ApplyBagsSettings(); PUMP(450)
	ok(E.Bags.BagsStockStat().applies == n, "bagskin: a closed window is left alone")
	-- marks on the stock slots: the item level and the search shade
	do
		local moved, blurred = {}, 0
		rawset(E.Bags, "BagsSearchMove", function(parent, x, y) moved[#moved + 1] = { parent = parent, x = x, y = y }; return parent ~= nil end)
		rawset(E.Bags, "BagsSearchBlur", function() blurred = blurred + 1 end)
		rawset(E.Bags, "BagsOverlayDescs", function() return { level = "LEVEL", shade = "SHADE", temp = "TEMP" } end)
		local hadCL, hadIL = rawget(_G, "containerLib"), rawget(_G, "itemLib")
		if not hadCL then rawset(_G, "containerLib", {}) end
		if not hadIL then rawset(_G, "itemLib", {}) end
		local gi, items = itemLib.GetItemInfo, containerLib.GetItems
		local svm = { avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo,
			E.Config.profile.bagsItemLevel, E.Config.profile.bagsItemLevelThreshold }
		avatar.InventoryGetBaseBagSlotCount = function() return 60 end
		avatar.InventoryGetPocketsCount = function() return 2 end
		avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
		local bagItems = { [0] = { name = "Sword", level = 50, isDressable = true }, [1] = { name = "apple", level = 30 },
			[61] = { name = "Ghost", level = 80, isDressable = true },   -- past the base bag's 60 slots
			[7] = { name = "Shield", level = 4, isDressable = true },
			[84 + 84] = { name = "Helm", level = 70, isDressable = true } }
		containerLib.GetItems = function() return bagItems end
		itemLib.GetItemInfo = function(id)
			return { name = userMods.ToWString(id.name), level = id.level, isDressable = id.isDressable }
		end
		E.Config.profile.bagsItemLevel, E.Config.profile.bagsItemLevelThreshold = true, 10
		E.Config.profile.bagsWidth = 500
		bagWin.vis = true
		for _, line in pairs(area.kids) do
			for _, cell in pairs(line.kids) do
				cell.AddChild = function(self, c)
					c.parent = self
					if c.made == "SLOTBG" then self.back = c; return end
					self.added = self.added or {}; self.added[#self.added + 1] = c
				end
			end
		end
		PUMP(250)
		local c1, c2 = l1.kids.Item01, l1.kids.Item02
		local c8 = l2.kids.Item02                                 -- row 2, column 2: slot 7
		local function kid(cell, made) local got; for _, c in pairs(cell.added or {}) do if c.made == made and c.valid then got = c end end; return got end
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(150)
		ok(kid(c1, "LEVEL") == nil and kid(c1, "TEMP") == nil and kid(c8, "LEVEL") == nil,
			"bagskin: no item level is written on a stock slot - the stock slot shows it itself")
		ok(moved[#moved] and moved[#moved].parent == bagWin and moved[#moved].x == 58 and moved[#moved].y == 30
				and E.Bags.BagsStockStat().search == true and dressed.LABEL and dressed.LABEL.vis == true
				and dressed.LABEL.val == Locales.rus.BAGS_SEARCH,
			"bagskin: the search box moves into the stock window, under the header, after its label")
		local r0 = E.Bags.BagsStockStat().refreshes
		PUMP(450)
		ok(E.Bags.BagsStockStat().refreshes == r0, "bagskin: nothing changed in the bag - the slots are not read again")
		E.Bags.BagSetSearch("SHI")
		PUMP(150)
		local sh1, sh8 = kid(c1, "SHADE"), kid(c8, "SHADE")
		ok(sh1 and sh1.vis == true and sh1.priority == 41 and sh8 == nil and kid(c2, "SHADE").vis == true,
			"bagskin: the search shades the stock slots that do not match, any case")
		E.Bags.BagSetSearch("")
		PUMP(150)
		ok(sh1.vis == false, "bagskin: an empty query lifts the shade")
		-- the marks follow the open tab; the shade of a query tells whose item the slot holds
		E.Bags.BagSetSearch("HEL")
		PUMP(150)
		ok(sh1.vis == true, "bagskin: the sword is not what the query asks for")
		tabs.kids.Tab01.variant, tabs.kids.Tab03.variant = 0, 1  -- the second pocket: a helm in its first slot
		PUMP(150)
		ok(sh1.vis == false, "bagskin: another tab - the same stock slot is marked by another item")
		tabs.kids.Tab03.variant, tabs.kids.Tab01.variant = 0, 1
		PUMP(150)
		ok(sh1.vis == true, "bagskin: ... and back")
		bagItems[0] = nil
		FIRE("EVENT_CONTAINER_ITEM_REMOVED", { slotType = ITEM_CONT_INVENTORY, slot = 0 })
		PUMP(150)
		ok(sh1.vis == false, "bagskin: an item gone from the bag - its marks go at the next look")
		bagItems[0] = { name = "Sword", level = 50, isDressable = true }
		E.Bags.BagSetSearch("")
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(150)
		-- the quality rim and the time a temporary item has left
		do
			local rimTpl = W("RIM")
			bg.kids.BagSlotRim = rimTpl
			local make = mainForm.CreateChildByDesc
			mainForm.CreateChildByDesc = function(self, desc)
				local c = make(self, desc)
				if desc == "RIM" then
					for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do c.kids["BagSlotRim" .. side] = W(side) end
				end
				if desc == "TEMP" then c.kids.BagSlotTempText = W("TEMPTEXT") end
				return c
			end
			local gq, gt, svq = itemLib.GetQuality, itemLib.GetTemporaryInfo, E.Config.profile.bagsQualityColors
			itemLib.GetQuality = function(id) return id.q and { quality = id.q, isNeedVisualize = id.plain ~= true } or nil end
			itemLib.GetTemporaryInfo = function(id) return id.left and { remainingMs = id.left() } or nil end
			local t0 = common.GetAbsTimeMs()
			local till = t0 + 3 * 60000 + 1500
			bagItems[0] = { name = "Sword", level = 50, isDressable = true, q = ITEM_QUALITY_EPIC }
			bagItems[1] = { name = "apple", level = 30, q = ITEM_QUALITY_COMMON, plain = true }
			bagItems[7] = { name = "Shield", level = 40, isDressable = true, q = ITEM_QUALITY_RARE,
				left = function() return till - common.GetAbsTimeMs() end }
			E.Config.profile.bagsQualityColors = true
			FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
			PUMP(150)
			local rim = kid(c1, "RIM")
			ok(rim and rim.vis == true and rim.priority == 42
					and rim.kids.BagSlotRimTop.color == E.Colors.PALETTE_ITEM_QUALITY.Epic
					and rim.kids.BagSlotRimRight.color == E.Colors.PALETTE_ITEM_QUALITY.Epic,
				"bagskin: an item of a shown quality gets a rim of its colour on the stock slot")
			ok(kid(c2, "RIM") == nil, "bagskin: no rim on an item whose quality is not to be shown")
			-- the quality of crafted gear in per cent (its stat budgets): bottom left
			local gm, svp = itemLib.GetBudgets, E.Config.profile.bagsQualityPercent
			itemLib.GetBudgets = function(id) return id.meta end
			E.Config.profile.bagsQualityPercent = true
			ok(E.Bags.BagBudgetText({ [0] = 100, [1] = 110, [2] = 110 }) == "110%" and E.Bags.BagBudgetText({ [0] = 100, [1] = 90, [2] = 110 }) == "110/90"
					and E.Bags.BagBudgetText(nil) == nil and E.Bags.BagBudgetText({ [0] = 100 }) == nil,
				"bags: the budgets read as one per cent, or offence / defence when they differ")
			bagItems[1].meta = { [0] = 100, [1] = 110, [2] = 110 }
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1 })
			PUMP(150)
			local pc = kid(c2, "LEVEL")
			local n1 = 0
			for _, c in pairs(c1.added or {}) do if c.made == "LEVEL" and c.valid then n1 = n1 + 1 end end
			ok(pc and pc.vis == true and pc.val == "110%" and pc.place.alignY == 1 and pc.place.highPosY == 1 and n1 == 0,
				"bagskin: an item with stat budgets shows its quality in per cent, bottom left; one without shows nothing")
			E.Config.profile.bagsQualityPercent = false
			PUMP(150)
			ok(pc.vis == false and rim.vis == true, "bagskin: the per cent setting is obeyed, the other marks stay")
			E.Config.profile.bagsQualityPercent = true
			PUMP(150)
			ok(pc.vis == true, "bagskin: ... both ways")
			bagItems[1].meta = nil
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1 })
			PUMP(150)
			ok(pc.vis == false, "bagskin: the per cent goes with the item's budgets")
			itemLib.GetBudgets, E.Config.profile.bagsQualityPercent = gm, svp
			local t8 = kid(c8, "TEMP")
			local t8t = t8 and t8.kids.BagSlotTempText
			ok(E.Bags.BagTempWidth("7") == 14 and E.Bags.BagTempWidth("12" .. L.BAGS_CD_HOUR) == 3 * 8 + 6,
				"bags: the plate of the time left is as wide as its digits and one letter")
			ok(t8 and t8.vis == true and t8.priority == 45 and t8t.val == "4" .. L.BAGS_CD_MIN and t8.color.a == 0.8 and t8.color.r == 0
					and t8.place.sizeX == E.Bags.BagTempWidth(t8t.val)
					and kid(c8, "RIM").kids.BagSlotRimLeft.color == E.Colors.PALETTE_ITEM_QUALITY.Rare,
				"bagskin: a temporary item shows the time it has left on a dark plate as wide as the text (" .. tostring(t8t and t8t.val) .. ")")
			local r1 = E.Bags.BagsStockStat().refreshes
			PUMP(61000)
			ok(t8t.val == "2" .. L.BAGS_CD_MIN and E.Bags.BagsStockStat().refreshes == r1,
				"bagskin: the time left ticks down without reading the bag again (" .. tostring(t8t.val) .. ")")
			E.Bags.BagSetSearch("SHI"); PUMP(150)
			ok(rim.vis == false and kid(c8, "RIM").vis == true, "bagskin: a slot the search shades loses its rim, a match keeps it")
			E.Bags.BagSetSearch(""); PUMP(150)
			E.Config.profile.bagsTempTime = false
			PUMP(150)
			ok(t8.vis == false and kid(c8, "RIM").vis == true,
				"bagskin: with the time left switched off the plate goes, the other marks stay")
			E.Config.profile.bagsTempTime = true
			PUMP(150)
			ok(t8.vis == true, "bagskin: ... and on again")
			E.Config.profile.bagsQualityColors = false
			PUMP(150)
			ok(rim.vis == false and t8.vis == true, "bagskin: the quality rim setting is obeyed, the time left stays")
			E.Config.profile.bagsQualityColors = true
			PUMP(150)
			ok(rim.vis == true, "bagskin: ... both ways")
			bagItems[7].left = nil                                -- ran out: the item is plain gear again
			till = common.GetAbsTimeMs() - 1
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 7 })
			PUMP(150)
			ok(t8.vis == false, "bagskin: no time left - the plate goes")
			bagItems[0] = { name = "Sword", level = 50, isDressable = true }
			bagItems[1] = { name = "apple", level = 30 }
			bagItems[7] = { name = "Shield", level = 4, isDressable = true }
			FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
			PUMP(150)
			ok(rim.vis == false and t8.vis == false, "bagskin: the marks go with what they marked")
			itemLib.GetQuality, itemLib.GetTemporaryInfo, E.Config.profile.bagsQualityColors = gq, gt, svq
			mainForm.CreateChildByDesc = make
			bg.kids.BagSlotRim = nil
		end
		-- too narrow for the label and the search box (one row of six 24 px slots): no box, no query
		E.Bags.BagSetSearch("shi"); PUMP(150)
		local wasSize, wasGap = E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing
		E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing = 100, 24, 0
		PUMP(250)
		ok(moved[#moved].parent == nil and E.Bags.BagsStockStat().search == false and sh1.vis == false,
			"bagskin: a window too narrow for the search box goes without it - and without its shade")
		ok(dressed.LABEL.vis == false, "bagskin: ... and without the box's label")
		E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing = 500, wasSize, wasGap
		PUMP(250)
		bagWin.vis = false
		PUMP(150)
		PUMP(450)
		ok(blurred == 1, "bagskin: a closed window takes the keyboard off the search box, once")
		bagWin.vis = true
		E.Bags.BagSetSearch("shi"); PUMP(250)
		E.Config.profile.bagsStockSkin = false
		E.Bags.ApplyBagsSettings()
		ok(sh1.valid == false and moved[#moved].parent == nil and E.Bags.BagsStat and true,
			"bagskin: off - our marks are destroyed, the search box goes home")
		local n0 = #moved
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(250)
		ok(#moved == n0 and kid(c1, "LEVEL") == nil, "bagskin: ... and the bag's changes are no longer listened to")
		E.Config.profile.bagsStockSkin = true
		E.Bags.ApplyBagsSettings(); PUMP(150)
		itemLib.GetItemInfo, containerLib.GetItems = gi, items
		if not hadCL then rawset(_G, "containerLib", nil) end
		if not hadIL then rawset(_G, "itemLib", nil) end
		avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo,
			E.Config.profile.bagsItemLevel, E.Config.profile.bagsItemLevelThreshold = unpack(svm)
		rawset(E.Bags, "BagsSearchMove", nil); rawset(E.Bags, "BagsSearchBlur", nil); rawset(E.Bags, "BagsOverlayDescs", nil)
		E.Config.profile.bagsSlotSize = 30
		for _, line in pairs(area.kids) do
			for _, cell in pairs(line.kids) do
				cell.AddChild = function(self, c) c.parent = self; if c.made == "SLOTBG" then self.back = c end end
			end
		end
	end
	E.Config.profile.bagsEnabled = true                               -- our own window wins
	E.Bags.ApplyBagsSettings()
	ok(not E.Bags.BagsStockStat().on and c2.place.sizeX == 44, "bagskin: with our own window on the stock one is left as it is")
	E.Config.profile.bagsEnabled = false
	E.Bags.ApplyBagsSettings()
	ok(E.Bags.BagsStockStat().on, "bagskin: ... and reshaped again when ours goes")
	-- the sort button is ours, with our sort; the stock one and its menu's arrow are taken out
	ok(dressed.SORTBTN and dressed.SORTBTN.vis == true and dressed.SORTBTN.kids.Caption.val == Locales.rus.BAGS_SORT
			and dressed.SORTBTN.parent == bagWin,
		"bagskin: a sort button of ours stands in the stock window")
	local row = W("Buttons", { alignX = 2, posX = 1, posY = 44, sizeX = 192, sizeY = 30 })
	local sortBtn = W("Sort", { posX = 24, posY = 0, sizeX = 144, sizeY = 24 })
	local arrow = W("DropDown", { posX = 0, posY = 0, sizeX = 24, sizeY = 24 })
	local lock = W("Lock", { posX = 0, posY = 0, sizeX = 24, sizeY = 24 })
	local money = W("Money", { alignX = 2, posX = 0, highPosY = 73, sizeX = 250, sizeY = 30 })
	row.kids.Sort, row.kids.DropDown, row.kids.Lock = sortBtn, arrow, lock
	bagWin.kids.Buttons, bagWin.kids.Money = row, money
	E.Config.profile.bagsWidth, E.Config.profile.bagsSpacing = 600, 3
	bagWin.vis = true
	PUMP(250)
	-- 600 - 16 = 584 of room: two rows of 6 * 39 = 234 across
	ok(row.place.alignX == 1 and row.place.highPosX == 6 + 20 + 6 + 22 + 2 + 110 + 6 and row.place.posY == 3 and row.place.sizeX == 24
			and sortBtn.fade == 0 and sortBtn.place.sizeX == 0 and arrow.fade == 0 and arrow.place.sizeY == 0
			and lock.fade == nil and lock.place.sizeX == 24,
		"bagskin: the stock sort button and its menu's arrow are taken out, the lock stands left of our button")
	ok(tabs.place.alignX == 0 and tabs.place.posX == 8 and tabs.place.sizeX == 4 * 72 and tabs.place.sizeY == 22
			and tabs.kids.Tab03.place.posX == 144 and tabs.kids.Tab03.place.sizeX == 72 and tabs.kids.Tab03.place.sizeY == 22
			and money.place.alignX == 1 and money.place.highPosX == 8 and money.place.highPosY == 8 + 22 + 2
			and tabs.place.highPosY == 8
			and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 30 + 4),
		"bagskin: the tabs shrink to our size at the left, the money has a line of its own over them (" .. tostring(bagWin.place.sizeY) .. ")")
	local live = {}
	for _, f in ipairs(faces) do if f.valid then live[#live + 1] = f end end
	faces = live
	local sel, plain = 0, 0
	for _, f in ipairs(faces) do
		if f.vis and f.color and f.color.a == 1 then
			if f.color.b == 0.82 then sel = sel + 1 elseif f.color.r == 0.10 then plain = plain + 1 end
		end
	end
	ok(#faces == 4 and sel == 1 and plain == 3 and faces[1].priority == 10 and faces[1].made == "TAB"
			and faces[2].kids.Caption.val == "p0",
		"bagskin: every tab is under a face of ours in the theme's tab colours, named after its pocket (" .. #faces .. "/" .. sel .. ")")
	local face, tab = faces[2], tabs.kids.Tab02
	tab.tabText = " 12 "
	PUMP(150)
	ok(tab.fade == 0 and face.kids.TabCount.vis and face.kids.TabCount.val == "12" and face.kids.Caption.place.highPosX == 26,
		"bagskin: the native unread count is visible beside the themed caption")
	tab.plainTabText = "103"
	PUMP(150)
	ok(face.kids.TabCount.val == "103", "bagskin: the native count also updates from plain text")
	tab.tabText, tab.plainTabText = "", nil
	PUMP(150)
	ok(not face.kids.TabCount.vis and face.kids.Caption.place.highPosX == 0,
		"bagskin: clearing the native count gives the whole tab back to the caption")
	local laidOut, writes = E.Bags.BagsStockStat().applies, bagWin.placements
	tabs.kids.Tab01.variant, tabs.kids.Tab02.variant = 0, 1
	area.resize, bagWin.resize = true, true
	PUMP(16)
	ok(not area.resize and not bagWin.resize and E.Bags.BagsStockStat().applies == laidOut and bagWin.placements == writes,
		"bagskin: a same-size tab switch stops both resize effects before the next layout poll")
	PUMP(150)
	local lit
	for _, f in ipairs(faces) do if f.color.b == 0.82 then lit = f end end
	ok(lit and lit.place.posX == 72, "bagskin: another tab opened - its face lights up")
	local areaHeight, windowHeight = area.place.sizeY, bagWin.place.sizeY
	tabs.kids.Tab02.variant, tabs.kids.Tab01.variant = 0, 1
	area.kids.SlotLine09.vis, area.kids.SlotLine10.vis = false, false
	area.resize, bagWin.resize = true, true
	area.place.sizeY, bagWin.place.sizeY = areaHeight - 10, windowHeight - 10
	PUMP(16)
	ok(not area.resize and not bagWin.resize and area.place.sizeY == areaHeight and bagWin.place.sizeY == windowHeight
			and E.Bags.BagsStockStat().applies == laidOut,
		"bagskin: a resize stopped mid-effect restores the themed sizes on the same frame")
	PUMP(150)
	local step = E.Config.profile.bagsSlotSize + E.Config.profile.bagsSpacing
	ok(area.place.sizeY == areaHeight - step and bagWin.place.sizeY == windowHeight - step,
		"bagskin: the layout adopts the new height after switching to a smaller pocket")
	area.kids.SlotLine09.vis, area.kids.SlotLine10.vis = true, true
	PUMP(150)
	laidOut, writes = E.Bags.BagsStockStat().applies, bagWin.placements
	bagWin.vis, area.resize, bagWin.resize = false, true, true
	PUMP(150)
	ok(area.resize and bagWin.resize, "bagskin: resize effects on a closed bag are left alone")
	area.resize, bagWin.resize, bagWin.vis = true, true, true
	PUMP(25)
	ok(not area.resize and not bagWin.resize and E.Bags.BagsStockStat().applies == laidOut and bagWin.placements == writes,
		"bagskin: reopening retained geometry ends the stock resize without rewriting the layout")
	-- the stock script lays its widgets out anew on opening: ours come back, and the reset is counted
	local rs = E.Bags.BagsStockStat().resets
	tabs.place.sizeY, tabs.place.alignX = 64, 2
	tabs.kids.Tab02.place.sizeX, tabs.kids.Tab02.place.sizeY = 75, 64
	PUMP(250)
	ok(tabs.place.sizeY == 22 and tabs.place.alignX == 0 and tabs.kids.Tab02.place.sizeY == 22
			and E.Bags.BagsStockStat().resets == rs + 1,
		"bagskin: the tabs the stock put back are ours again, and counted")
	area.place.highPosY = 105                                 -- the strip over the lower rows, in game
	PUMP(250)
	ok(area.place.highPosY == 8 + 22 + 2 + 30 + 4 and E.Bags.BagsStockStat().resets == rs + 2,
		"bagskin: the slot area's margin the stock put back is ours again")
	rs = rs + 1
	close.place.sizeX = 52
	PUMP(250)
	ok(close.place.sizeX == 20 and E.Bags.BagsStockStat().resets == rs + 2, "bagskin: ... the close button too")
	local ap = E.Bags.BagsStockStat().applies
	bagWin.vis = false
	PUMP(250)
	bagWin.vis = true
	PUMP(250)
	ok(E.Bags.BagsStockStat().applies == ap and E.Bags.BagsStockStat().resets == rs + 2,
		"bagskin: reopening keeps the layout if the stock widgets retained their geometry")
	-- a stock strip that shows under the slots gets room of its own
	local strip = W("Bottom", { alignX = 2, posX = 2, highPosY = 73, sizeX = 294, sizeY = 54 })
	strip.vis = false
	bagWin.kids.Bottom = strip
	PUMP(250)
	local h0 = bagWin.place.sizeY
	strip.vis = true
	PUMP(250)
	ok(strip.place.highPosY == 8 + 22 + 2 + 30 + 4 and area.place.highPosY == strip.place.highPosY + 54 + 2
			and bagWin.place.sizeY == h0 + 54 + 2,
		"bagskin: a stock strip shown under the slots stands over the money, and the slots make room for it")
	strip.vis = false
	PUMP(250)
	ok(bagWin.place.sizeY == h0, "bagskin: ... and give the room back when it goes")
	bagWin.kids.Bottom = nil
	PUMP(250)
	-- the Deposit: the stock bank window in the same shape
	do
		-- Reflect the real AddChild contract: the previous parent loses the
		-- slot. Destroying a wrapper before returning it would destroy the slot.
		local function attach(self, c)
			if c.parent and c.parent.kids[c.name] == c then c.parent.kids[c.name] = nil end
			c.parent = self
			self.kids[c.name] = c
		end
		local function panel(name, fields)
			local w = W(name, fields)
			w.AddChild = attach
			function w:GetParent() return self.parent end
			function w:CreateChildByDesc(desc)
				local child = panel(desc)
				self.kids[#self.kids+1] = child
				child.parent = self
				return child
			end
			function w:DestroyWidget()
				for _, c in pairs(self.kids) do c:DestroyWidget() end
				self.valid = false
			end
			return w
		end
		local originalMake, originalScreen = mainForm.CreateChildByDesc, common.GetPosConverterParams
		local sw, sh, rw, rh = 1920, 1080, 2560, 1440
		common.GetPosConverterParams = function() return {fullVirtualSizeX=sw, fullVirtualSizeY=sh, realSizeX=rw, realSizeY=rh} end
		mainForm.kids.MuiDepositGrid = W("Grid")
		function mainForm:CreateChildByDesc(desc)
			if desc == "Grid" then return panel(desc) end
			return originalMake(self, desc)
		end
		local scroll = W("MuiDepositScroll_ElvUI")
		scroll.vis = false
		function scroll:GetContainerOffset() return self.offset or 0 end
		function scroll:SetContainerOffset(value) self.offset = value end
		function scroll:GetElementCount() return self.element and 1 or 0 end
		function scroll:RemoveItems() self.element = nil end
		function scroll:PushBack(grid) assert(not self.element); self.element = grid end
		function scroll:ForceReposition() self.max = self.element.place.sizeY - self.place.sizeY end
		function scroll:GetMaxContainerOffset() return self.max end
		mainForm.kids[scroll.name] = scroll
		local bwin = W("MainPanel", { alignX = 3, alignY = 1, sizeX = 416, sizeY = 537 })
		local bform = panel("ContextDepositeBox", { alignX = 2, sizeX = 416, sizeY = 537 })
		bform.kids.MainPanel = bwin
		local box = W("DepositeBoxContainer", { posX = 95, posY = 93, sizeX = 298, sizeY = 384 })
		local border = W("__Border", { highPosX = 21 })
		local content = W("__Content", { sizeY = 1920 })
		local inner = W("DepositeBoxContentInner", { sizeX = 275, sizeY = 1920 })
		function box:GetElementCount() return 1 end
		function box:At(i) assert(i == 1); return inner end
		function box:GetMaxContainerOffset() return self.maxOffset or 0 end
		local bar = W("__ScrollBar", { sizeX = 24 })
		box.kids.__Border, box.kids.__ScrollBar, border.kids.__Content, content.kids.DepositeBoxContentInner = border, bar, content, inner
		for k = 1, 15 do
			local plate = panel("SlotsPlate", { posX = 0, posY = (k - 1) * 128, sizeX = 275, sizeY = 128 })
			inner.kids[string.format("SlotsPlate%02d", k)] = plate
			for j = 1, 12 do
				-- the second row hangs on the plate's bottom edge, as in the game
				local low = j <= 6
				local name = string.format("Slot%02d", j)
				plate.kids[name] = panel(name, { alignX = 0, alignY = low and 0 or 1, posX = 12 + ((j - 1) % 6) * 43,
					posY = low and 19 or 0, highPosY = low and 0 or 26, sizeX = 40, sizeY = 40 })
				plate.kids[name].parent = plate
			end
		end
		local bhead, corner, cornerCross, closeText = W("HeaderText"), W("GoldenCorner", { highPosX = 2, posY = 16, sizeX = 52, sizeY = 52 }),
			W("CornerCross", { sizeX = 32, sizeY = 32 }), W("ButtonClose", { posX = 192, sizeX = 105, sizeY = 30 })
		corner.priority = 200
		corner.kids.CornerCross = cornerCross
		bwin.kids.DepositeBoxContainer, bwin.kids.HeaderText, bwin.kids.GoldenCorner, bwin.kids.ButtonClose = box, bhead, corner, closeText
		local put = {}
		bwin.AddChild = function(self, c)
			c.parent = self
			if c.made == "BANKBG" and put.BANKBG and put.BANKBG.valid then put.HEAD = c
			else put[c.made or c.name] = c end
		end
		bg.kids.BagsStockBankBg, bg.kids.BagsStockDrag = W("BANKBG"), W("DRAG")
		local slotBgs = 0
		for _, plate in pairs(inner.kids) do
			for _, slot in pairs(plate.kids) do
				slot.AddChild = function(self, c)
					c.parent = self
					if c.made == "SLOTBG" then slotBgs = slotBgs + 1; self.bg = c else self.added = self.added or {}; self.added[#self.added + 1] = c end
				end
			end
		end
		local formWas = common.GetAddonMainForm
		common.GetAddonMainForm = function(name) if name == "ContextDepositeBox" then return bform end; return formWas(name) end
		local hadCL = rawget(_G, "containerLib")
		if not hadCL then rawset(_G, "containerLib", {}) end
		local isOpen, getItems, getSize = containerLib.IsOpen, containerLib.GetItems, containerLib.GetSize
		local contInv, contDep = rawget(_G, "ITEM_CONT_INVENTORY"), rawget(_G, "ITEM_CONT_DEPOSITE")
		rawset(_G, "ITEM_CONT_INVENTORY", 2); rawset(_G, "ITEM_CONT_DEPOSITE", 3)
		local bankItems = {}
		containerLib.IsOpen = function() return true end
		containerLib.GetSize = function() return 180 end
		containerLib.GetItems = function(cont) return cont == ITEM_CONT_DEPOSITE and bankItems or {} end
		local svb = { E.Config.profile.bagsStockBank, E.Config.profile.bankWidth, E.Config.profile.bankSlotSize, E.Config.profile.bankSpacing }
		E.Config.profile.bagsStockBank, E.Config.profile.bankWidth, E.Config.profile.bankSlotSize, E.Config.profile.bankSpacing = true, 800, 34, 1
		local p1, p2 = inner.kids.SlotsPlate01, inner.kids.SlotsPlate02
		local slot1, slot2, slot7, cell = p1.kids.Slot01, p1.kids.Slot02, p1.kids.Slot07, p2.kids.Slot02
		bwin.vis = true
		PUMP(250)
		ok(E.Bags.BagsStockStat().bank.shaped and not p1.kids.Slot01 and slot1.parent.name == "MuiDepositPlate1"
				and slot2.place.posX == 35 and slot7.place.posX == 210 and slot7.place.posY == 0
				and slot7.place.alignY == 0 and slot7.place.highPosY == 0 and slot1.place.sizeX == 34
				and cell.place.posX == 455 and cell.place.posY == 0,
			"bank skin: continuous grid crosses the first plate boundary without wrapping at 6 or 12")
		local canvas = put.MuiBankCanvas
		ok(not box.vis and not box.placements and not bar.placements and not content.placements
				and canvas.place.posX == 15 and canvas.place.sizeX == 769 and canvas.place.sizeY == 314
				and bform.place.sizeX == 800 and bwin.place.sizeY == 30 + 314 + 8 and not scroll.vis,
			"bank skin: preserve native scrolling state and grow the window to the whole grid")
		ok(put.HEAD.vis and put.HEAD.place.sizeY == 30 and put.HEAD.color.a == 1 and not bhead.vis and bhead.fade == 0,
			"bank skin: opaque header above the hidden and faded original")
		ok(put.BANKBG.vis and put.BANKBG.priority == -1 and put.BANKBG.color == E.Config.profile.colors.bagFrameBg
				and put.TITLE.vis and put.TITLE.val == Locales.rus.BANK_TITLE and not closeText.vis
				and corner.place.sizeX == 20 and corner.place.highPosX == 6 and cornerCross.place.sizeX == 20
				and put.CLOSE.priority > put.HEAD.priority and put.SORTBTN.kids.Caption.val == Locales.rus.BAGS_SORT
				and bwin.color.a == 0 and not p1.color,
			"bank skin: our background, the stock corner cross under our face and the same sort button as the bag")
		local originalTitle, applies = put.TITLE, E.Bags.BagsStockStat().bank.applies
		bhead:Show(true)
		bhead:SetFade(1)
		box.maxOffset = 5
		PUMP(150)
		ok(not bhead.vis and put.TITLE == originalTitle and put.TITLE.vis and E.Bags.BagsStockStat().bank.applies == applies,
			"bank skin: the client restoring the header does not duplicate the title or rebuild the layout")
		ok(not box.vis and bhead.fade == 0, "bank skin: native scroll state cannot bring back the stock track or title")
		sh = 720
		E.Config.profile.bankWidth = 300
		PUMP(150)
		ok(scroll.vis and scroll.element == canvas and scroll.place.sizeY == 682 and canvas.place.sizeY == 909
				and scroll.max == 227 and bwin.place.sizeY == sh, "bank skin: virtual height limits a narrow deposit")
		scroll:SetContainerOffset(scroll.max)
		sh = 1080
		PUMP(150)
		ok(not scroll.vis and not scroll.element and canvas.place.sizeY == 804 and bwin.place.sizeY == 842,
			"bank skin: a taller screen removes the scrollbar and reclaims its column")
		E.Config.profile.bankWidth = 800
		PUMP(150)
		ok(not scroll.vis and canvas.place.sizeY == 314 and put.SORTBTN.place.highPosX == 56
				and put.SORTBTN.priority > put.HEAD.priority and put.SORTOPT.vis
				and put.TITLE.place.posX == 8 and put.TITLE.place.highPosX == 172,
			"bank skin: sort controls share the header without overlapping its title")
		REACT("mui_bagstock_sortopt", { widget = put.SORTOPT })
		ok(put.MENU and put.MENU.parent == bwin and put.MENU.place.alignX == 1
				and put.MENU.place.highPosX == 32 and put.MENU.place.posY == 29,
			"sort menu: deposit and bag use the same menu position")
		REACT("mui_bagstock_sortopt", { widget = put.SORTOPT })
		ok(put.MENU.valid == false, "sort menu: ... and closes it")
		local dragged = {}
		ok(put.DRAG == nil, "bank skin: without the drag library there is no handle (and no error)")
		-- the marks: slot = (plate - 1) * 12 + (number - 1)
		rawset(E.Bags, "BagsOverlayDescs", function() return { level = "LEVEL", shade = "SHADE", temp = "TEMP" } end)
		local hadIL = rawget(_G, "itemLib")
		if not hadIL then rawset(_G, "itemLib", {}) end
		local gi = itemLib.GetItemInfo
		itemLib.GetItemInfo = function(id) return { name = userMods.ToWString(id.name), level = id.level, isDressable = true } end
		bankItems[13] = { name = "Armor", level = 77 }            -- plate 2, slot 2
		local gtB, makeB = itemLib.GetTemporaryInfo, mainForm.CreateChildByDesc
		itemLib.GetTemporaryInfo = function(id) return id.level == 77 and { remainingMs = 2 * 3600000 } or nil end
		mainForm.CreateChildByDesc = function(self, desc)
			local c = makeB(self, desc)
			if desc == "TEMP" then c.kids.BagSlotTempText = W("TEMPTEXT") end
			return c
		end
		ok(slotBgs == 180 and cell.bg.vis == true and cell.bg.priority == -1 and cell.bg.color == E.Config.profile.colors.bagSlotBorder,
			"bank skin: every slot gets a background of ours, under what the slot shows")
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_DEPOSITE })
		PUMP(150)
		local lv = cell.added and cell.added[1]
		ok(lv and lv.made == "TEMP" and lv.vis == true and lv.kids.BagSlotTempText.val == "2" .. Locales.rus.BAGS_CD_HOUR,
			"bank skin: the items of the bank get the marks of the bag's - the time left on its slot, no level")
		itemLib.GetItemInfo = gi
		itemLib.GetTemporaryInfo, mainForm.CreateChildByDesc = gtB, makeB
		if not hadIL then rawset(_G, "itemLib", nil) end
		rawset(E.Bags, "BagsOverlayDescs", nil)
		-- our sort button sorts the bank
		local sortedBank, savedBankSort = 0, E.Bags.BankSort
		E.Bags.BankSort = function(loose) if loose then sortedBank = sortedBank + 1 end end
		REACT("mui_bagstock_sort", { widget = put.SORTBTN })
		ok(sortedBank == 1, "bank skin: its sort button sorts the bank, not the bag")
		E.Bags.BankSort = savedBankSort
		-- the stock put something back; a reopening; the switch
		local br = E.Bags.BagsStockStat().bank.resets
		bwin.place.sizeX = 455
		PUMP(250)
		ok(bwin.place.sizeX == 800 and E.Bags.BagsStockStat().bank.resets == br + 1, "bank skin: what the stock put back is ours again, and counted")
		E.Config.profile.bagsStockBank = false
		PUMP(250)
		ok(not E.Bags.BagsStockStat().bank.shaped and box.place.posX == 95 and box.place.sizeX == 298 and p2.place.posX == 0
				and p2.place.posY == 128 and p1.kids.Slot02.place.posX == 55 and bform.place.sizeX == 416 and bwin.place.sizeY == 537
				and box.vis and bar.vis and bhead.vis and bhead:GetFade() == 1 and corner.place.sizeX == 52 and put.BANKBG.valid == false
				and put.SORTBTN.valid == false and lv.valid == false and bwin.color.a == 1 and not p1.color and slot1.parent == p1 and cell.parent == p2 and slot1.valid and canvas.valid == false
				and cell.bg.valid == false and p1.kids.Slot07.place.alignY == 1 and p1.kids.Slot07.place.highPosY == 26,
			"bank skin: the switch off - the Deposit is the stock one again")
		-- with the drag library: a handle of ours moves the stock form
		local hadDnD = rawget(_G, "DnD")
		rawset(_G, "DnD", { Init = function(movable, handle) dragged[#dragged + 1] = { movable = movable, handle = handle } end,
			SetLayoutCallbacks = function(handle, _, stop) assert(handle == put.DRAG and stop) end,
			Remove = function(handle) dragged.removed = handle end })
		-- The static client form exposes the named inner panel before it
		-- appears in the list of scrollable elements.
		function box:GetElementCount() return 0 end
		E.Config.profile.bagsStockBank = true
		PUMP(250)
		ok(#dragged == 1 and dragged[1].movable == bform and dragged[1].handle == put.DRAG and put.DRAG.vis == true
				and put.DRAG.color.a == 0 and put.DRAG.place.highPosX == 172,
			"bank skin: the Deposit is dragged by a handle of ours over its header")
		E.Config.profile.bagsStockBank = false
		PUMP(250)
		ok(dragged.removed == put.DRAG and put.DRAG.valid == false, "bank skin: ... and the handle goes with the shape")
		rawset(_G, "DnD", hadDnD)

		local function testWidths(separate, capacity)
			local oldSize = containerLib.GetSize
			containerLib.GetSize = function() return capacity end
			local list, blocks, slots = W("Container"), {}, {}
			for k = 1, capacity / 12 do
				local block = panel("Plate" .. k)
				blocks[k] = block
				for j = 1, 12 do
					local name = string.format("Slot%02d", j)
					if separate then block:AddChild(panel(name, {sizeX=40, sizeY=40})) end
					local parent = separate and block or inner.kids[string.format("SlotsPlate%02d", k)]
					slots[#slots + 1] = parent.kids[name]
				end
			end
			function list:GetElementCount() return #blocks end
			function list:At(i) return blocks[i] end
			bwin.kids.DepositeBoxContainer = separate and list or box
			E.Config.profile.bagsStockBank = true
			sh = 900
			for _, width in ipairs({300, 310, 430, 440, 450, 460, 600, 800, 1400}) do
				for _, size in ipairs({24, 33, 34, 48}) do
					for _, gap in ipairs({0, 1, 6}) do
						E.Config.profile.bankWidth, E.Config.profile.bankSlotSize, E.Config.profile.bankSpacing = width, size, gap
						PUMP(150)
						local function cols(rail) return math.min(capacity, math.floor((width-16-rail+gap)/(size+gap))) end
						local function height(columns) return math.ceil(capacity/columns)*(size+gap)-gap end
						local overflow = height(cols(0)) + 38 > sh
						local rail = overflow and 24 or 0
						local columns = cols(rail)
						local grid = overflow and scroll.element or put.MuiBankCanvas
						local x = (overflow and scroll or grid).place.posX
						local valid = bwin.place.sizeX == width and bform.place.sizeX == width and grid and grid.valid
							and bwin.place.sizeY == math.min(sh, height(columns)+38) and scroll.vis == overflow
							and x >= 8 and math.abs(width-rail-grid.place.sizeX-2*x) <= 1
						for i, slot in ipairs(slots) do
							local q = slot.place
							valid = valid and slot.valid and q.sizeX == size and q.sizeY == size
								and q.posX == (i-1)%columns*(size+gap) and q.posY == math.floor((i-1)/columns)*(size+gap)
								and x + q.posX + size + rail <= width-8
						end
						local bottom = slots[capacity].place.posY + size - (overflow and scroll.max or 0)
						ok(valid and bottom == bwin.place.sizeY-38,
							string.format("deposit %s capacity=%d width=%d cell=%d gap=%d", separate and "list" or "inner", capacity, width, size, gap))
					end
				end
			end
			E.Config.profile.bagsStockBank = false
			PUMP(150)
			ok(slots[capacity].valid and slots[capacity].place.sizeX == 40 and not scroll.vis
				and (not separate or blocks[#blocks].kids.Slot12 == slots[capacity]), "deposit matrix: restore the final client slot")
			bwin.kids.DepositeBoxContainer = box
			containerLib.GetSize = oldSize
			sh = 1080
			E.Config.profile.bankWidth, E.Config.profile.bankSlotSize, E.Config.profile.bankSpacing = 800, 34, 1
		end
		for _, size in ipairs({12, 48, 144, 180}) do
			testWidths(false, size)
			testWidths(true, size)
		end

		-- QA15i, issue 19: the form fills the screen. MainPanel has a
		-- bottom anchor and is sized by its hidden child even after a write
		-- to sizeY. The tester's 2560x1440 screen spans 2347x1320.1875.
		local function testClientWindow(separate)
			local oldWin, oldForm, oldBox = bwin.place, bform.place, box.place
			local oldSmart, oldRect, oldParent = bwin.GetSmartPlacementPlain, bwin.GetRealRect, bwin.GetParent
			local oldSize, oldOpen = containerLib.GetSize, containerLib.IsOpen
			local opened, profile = true, E.Config.profile
			local list = separate and W("Container") or box
			local plates, slots = {}, {}
			for k = 1, 12 do
				local block = inner.kids[string.format("SlotsPlate%02d", k)]
				plates[k] = block
				for j = 1, 12 do slots[#slots+1] = block.kids[string.format("Slot%02d", j)] end
			end
			if separate then
				bwin.kids.DepositeBoxContainer, bwin.kids.Container = nil, list
				function list:GetElementCount() return #plates end
				function list:At(i) return plates[i] end
			end
			containerLib.GetSize = function() return 144 end
			containerLib.IsOpen = function() return opened end
			rawset(E.Bags, "SetDepositSearch", function(host) return host ~= nil end)
			sw, sh = 2347, 1320.1875
			list.place = {posX=95, posY=93, highPosY=60, sizeX=298, sizeY=384}
			bform.place = {alignX=3, alignY=3, sizeX=0, sizeY=0}
			bwin.place = {alignX=2, alignY=1, posX=129, posY=-260, highPosX=-131, highPosY=508,
				sizeX=416, sizeY=537, sizingY=2}
			function bwin:GetParent() return bform end
			function bwin:GetSmartPlacementPlain()
				local p, c = self:GetPlacementPlain(), list.place
				assert(p.sizingY == 2, "the client prohibits changing sizing")
				p.sizeY = c.posY + c.sizeY + c.highPosY
				return p
			end
			local formRect = bform.GetRealRect
			function bform:GetRealRect() return {x1=0, y1=0, x2=rw, y2=rh} end
			function bwin:GetRealRect()
				local p = self:GetSmartPlacementPlain()
				local x = p.posX + (p.alignX == 2 and (sw-p.sizeX)/2 or 0)
				local y = p.alignY == 1 and sh-p.highPosY-p.sizeY or p.posY
				return {x1=x*rw/sw, y1=y*rh/sh, x2=(x+p.sizeX)*rw/sw, y2=(y+p.sizeY)*rh/sh}
			end
			-- Run the bundled library's pick, drag and drop with simulated engine events.
			local env = {WIDGET_ALIGN_LOW=0, WIDGET_ALIGN_HIGH=1, WIDGET_ALIGN_CENTER=2, WIDGET_ALIGN_BOTH=3,
				common=setmetatable({SetCursor=function() end}, {__index=common})}
			env.Global = function(k, v) env[k] = v end
			setfenv(assert(loadfile(BASE .. "Libs/LibDnD.lua")), setmetatable(env, {__index=_G}))()
			local drag = env.DnD
			drag.Widgets = {}
			function drag.Init(movable, handle, _, locked)
				assert(movable == bwin and not drag.Widgets[1])
				function handle:DNDConfirmPickAttempt() end
				function handle:DNDConfirmDropAttempt() end
				drag.Widgets[1] = {wtMovable=movable, wtReacting=handle, Enabled=true,
					fLockedToParentArea=locked, Padding={0,0,0,0}}
			end
			function drag.Remove(handle)
				assert(handle == drag.Widgets[1].wtReacting)
				drag.Widgets[1] = nil
			end
			rawset(_G, "DnD", drag)
			local function move(dx, dy)
				drag.OnPickAttempt({srcId=1, posX=0, posY=0})
				FIRE("EVENT_DND_DRAG_TO", {posX=dx, posY=dy})
				FIRE("EVENT_DND_DROP_ATTEMPT", {})
				return bwin:GetRealRect()
			end
			profile.bagsStockBank, profile.bankSlotSize, profile.bankSpacing = true, 34, 1
			for _, sample in ipairs({{300,8,18,693},{430,11,14,553},{440,12,12,483},{800,22,7,308},{1400,39,4,203}}) do
				local width, columns, rows, height = unpack(sample)
				profile.bankWidth = width
				PUMP(150)
				local p, r = bwin:GetSmartPlacementPlain(), bwin:GetRealRect()
				local grid = put.MuiBankCanvas.place
				ok(p.sizeY == height and math.abs(r.y2-r.y1-height*1440/sh) < .01
					and list.place.posY == 56 and list.place.highPosY == 8 and list.place.sizeY == height-64
					and grid.sizeX == columns*35-1 and grid.sizeY == rows*35-1,
					"deposit client: width "..width.." expected height "..height.." got "..p.sizeY)
			end
			-- At 144 slots one more column removes two rows. Test each axis
			-- separately, measuring the result in virtual units after a drop.
			local function position(ax, ay)
				move(-3000, -2000)
				local x = 32 + ax * (sw-430-64)
				local y = 28 + ay * (sh-553-56)
				return move(x*2560/sw, y*1440/sh)
			end
			for _, ax in ipairs({0, .5, 1}) do
				for _, ay in ipairs({0, .5, 1}) do
					profile.bankWidth = 430
					PUMP(150)
					local start = position(ax, ay)
					profile.bankWidth = 440
					PUMP(150)
					local finish = bwin:GetRealRect()
					local dx, dy = (finish.x1-start.x1)*sw/2560, (finish.y1-start.y1)*sh/1440
					ok(math.abs(dx+10*ax) < .01 and math.abs(dy-70*ay) < .01,
						string.format("deposit %s anchor %.1f/%.1f: 430 -> 440 moved %.2f/%.2f, expected %.2f/%.2f",
							separate and "list" or "inner", ax, ay, dx, dy, -10*ax, 70*ay))
				end
			end
			-- Start with a short window so all nine placements fit even at
			-- 1080p. Change the theme without dropping again. Check the same
			-- point through clipping, half-unit resizes and the return trip.
			local function matrix(ax, ay)
				profile.bankWidth, profile.bankSlotSize, profile.bankSpacing = 300, 24, 0
				PUMP(150)
				-- At 1920 a 1400-wide bank cannot keep either of these
				-- off-centre margins. Shrinking it must restore the margin.
				move(-3000, -2000)
				local x = ax == .5 and (sw-300)/2+37 or ax == 0 and 600 or sw-900
				local y = ay == .5 and (sh-400)/2-19 or ay == 0 and 28 or sh-428
				local start = move(x*rw/sw, y*rh/sh)
				local function verify(width, size, gap)
					profile.bankWidth, profile.bankSlotSize, profile.bankSpacing = width, size, gap
					PUMP(150)
					local p, rect = bwin:GetSmartPlacementPlain(), bwin:GetRealRect()
					local wantX = start.x1*sw/rw + ax*(300-width)
					local wantY = start.y1*sh/rh + ay*(400-p.sizeY)
					local left = math.max(0, math.min(sw-width, wantX))
					local top = math.max(0, math.min(sh-p.sizeY, wantY))
					local bottom = slots[144].place.posY + size - (scroll.vis and scroll.max or 0)
					ok(p.sizeX == width and math.abs(rect.x1*sw/rw-left) < .01 and math.abs(rect.y1*sh/rh-top) < .01
						and rect.x2 <= rw+.01 and rect.y2 <= rh+.01 and bottom == p.sizeY-64,
						string.format("deposit %s %dx%d %s anchor %.1f/%.1f width=%d size=%d gap=%d",
							separate and "list" or "inner", rw, rh, profile.aceTheme, ax, ay, width, size, gap))
				end
				for _, theme in ipairs({"ElvUI", "Classic", "Tetra"}) do
					profile.aceTheme = theme
					for _, width in ipairs({300, 430, 440, 600, 800, 1400}) do
						for _, size in ipairs({24, 33, 34, 48}) do
							for _, gap in ipairs({0, 1, 6}) do verify(width, size, gap) end
						end
					end
					verify(300, 24, 0)
				end
			end
			local templates = {"Title", "SortBtn", "SortOpt", "Close", "SearchLabel"}
			for _, name in ipairs(templates) do
				bg.kids["BagsStock"..name] = bg.kids["BagsStock"..name.."_ElvUI"]
			end
			mainForm.kids.MuiDepositScroll_Classic, mainForm.kids.MuiDepositScroll = scroll, scroll
			bagWin.vis = false
			for _, screen in ipairs({{1920,1080,1920,1080}, {2560,1440,2347,1320.1875}}) do
				rw, rh, sw, sh = unpack(screen)
				for _, ax in ipairs({0, .5, 1}) do
					for _, ay in ipairs({0, .5, 1}) do matrix(ax, ay) end
				end
			end
			profile.aceTheme, bagWin.vis = "ElvUI", true
			profile.bankWidth, profile.bankSlotSize, profile.bankSpacing = 440, 34, 1
			PUMP(150)
			for _, name in ipairs(templates) do
				bg.kids["BagsStock"..name] = nil
			end
			mainForm.kids.MuiDepositScroll_Classic, mainForm.kids.MuiDepositScroll = nil, nil

			-- Cancel while a resize is pending. LibDnD must restore its pick
			-- before the next poll fits the still bottom-right anchored window.
			local dropped = move(3000, 2000)
			drag.OnPickAttempt({srcId=1, posX=0, posY=0})
			FIRE("EVENT_DND_DRAG_TO", {posX=-3000, posY=-2000})
			profile.bankWidth = 430
			PUMP(150)
			FIRE("EVENT_DND_DRAG_CANCELLED", {})
			PUMP(150)
			local after = bwin:GetRealRect()
			ok(bwin.place.sizeX == 430 and math.abs(after.x2-dropped.x2) < .01 and math.abs(after.y2-dropped.y2) < .01,
				"deposit client: cancelled drag keeps the last successful drop")

			-- LibDnD restores the last drop's native offsets on converter
			-- changes. They may describe a different window size by now.
			local function changeScreen(w, h, vw, vh)
				rw, rh, sw, sh = w, h, vw, vh
				drag.OnResolutionChanged()
				FIRE("EVENT_POS_CONVERTER_CHANGED", {})
				PUMP(150)
				local rect = bwin:GetRealRect()
				ok(math.abs(rect.x2-w) < .01 and math.abs(rect.y2-h) < .01, "deposit client: preserve right and bottom on resolution change")
			end
			changeScreen(1920, 1080, 1920, 1080)
			changeScreen(2560, 1440, 1920, 1080)
			changeScreen(2560, 1440, 2347, 1320.1875)
			profile.bankWidth = 1400
			PUMP(150)
			move(3000, 2000)
			profile.bankWidth = 440
			PUMP(150)
			ok(math.abs(bwin:GetRealRect().x2-2560) < .01, "deposit client: right edge wins over crossing the midpoint")
			profile.bankWidth, profile.bankSlotSize, profile.bankSpacing = 430, 48, 6
			PUMP(150)
			local r = move(-3000, -2000)
			ok(math.abs(r.y1) < .01 and math.abs(r.x1) < .01 and math.abs(r.y2-1192*1440/sh) < .01,
				"deposit client: drag to top left at 48, actual top "..r.y1)
			r = move(3000, 2000)
			ok(math.abs(r.x2-2560) < .01 and math.abs(r.y2-1440) < .01, "deposit client: drag to bottom right")
			move(-3000, -2000)
			profile.bankWidth = 800
			PUMP(150)
			ok(math.abs(bwin:GetRealRect().y1) < .01, "deposit client: top wins over crossing the midpoint")
			profile.bankWidth = 430
			PUMP(150)
			local before = move(300, 65)
			profile.bankWidth = 800
			PUMP(150)
			r = bwin:GetRealRect()
			ok(math.abs(r.x1-before.x1) < .01 and math.abs(r.y1+r.y2-before.y1-before.y2) < .01,
				"deposit client: keep the left edge and vertical centre after resizing")
			profile.bankWidth = 300
			PUMP(150)
			r = bwin:GetRealRect()
			ok(scroll.vis and list.place.sizeY == math.floor(sh)-64 and r.y1 >= -.01 and r.y2 <= 1440.01
				and slots[144].place.posY+48-scroll.max == scroll.place.sizeY, "deposit client: clipped viewport reaches slot 144")
			list.place.posY, list.place.sizeY, list.place.highPosY = 93, 384, 60
			PUMP(150)
			local applied = E.Bags.BagsStockStat().bank.applies
			PUMP(150)
			ok(bwin:GetSmartPlacementPlain().sizeY == 1320 and applied == E.Bags.BagsStockStat().bank.applies,
				"deposit client: repair a stock reset exactly once")
			profile.bankWidth = 800
			PUMP(150)
			r = bwin:GetRealRect()
			ok(math.abs(r.x1-before.x1) < .01 and math.abs(r.y1+r.y2-before.y1-before.y2) < .01,
				"deposit client: restore the chosen position when the clamp is released")
			profile.bankWidth = 300
			PUMP(150)
			local handlers = HANDLERS("EVENT_DEPOSITE_BOX_CHANGED")
			local cache = panel("__WidgetCache")
			function cache:IsEqual() error("expected FactoryCache") end
			for i = 1, 6 do
				local oldCanvas, handle = scroll.element, put.DRAG
				-- The game can reclaim some cells before the close event.
				cache:AddChild(slots[1])
				slots[13].parent.GetInstanceId = function() return nil end
				slots[25].parent.GetInstanceId = function() return 0 end
				opened = false
				FIRE("EVENT_DEPOSITE_BOX_CHANGED", {})
				ok(slots[1].valid and slots[1].parent == cache, "deposit client: leave the cached slot with the game")
				plates[1]:AddChild(slots[1])
				local restored = not oldCanvas.valid and not handle.valid and not drag.Widgets[1] and not scroll.element
					and list.vis and list.place.posY == 93 and list.place.sizeY == 384 and list.place.highPosY == 60
					and bwin.place.highPosY == 508 and bwin.place.alignY == 1 and bwin:GetSmartPlacementPlain().sizeY == 537
				for index, slot in ipairs(slots) do
					restored = restored and slot.valid and slot.parent == plates[math.ceil(index/12)] and slot.place.sizeX == 40
				end
				ok(restored and HANDLERS("EVENT_DEPOSITE_BOX_CHANGED") == handlers, "deposit client: close cycle "..i)
				opened = true
				PUMP(150)
			end
			profile.bagsStockBank = false
			PUMP(150)
			local getId = plates[1].GetInstanceId
			for _, invalid in ipairs({false, 0}) do
				plates[1].GetInstanceId = function() return invalid or nil end
				profile.bagsStockBank = true
				PUMP(150)
				ok(not E.Bags.BagsStockStat().bank.shaped and slots[1].parent == plates[1],
					"deposit client: missing instance IDs never identify a parent")
				profile.bagsStockBank = false
				PUMP(150)
			end
			plates[1].GetInstanceId = getId
			rawset(_G, "DnD", hadDnD)
			rawset(E.Bags, "SetDepositSearch", nil)
			bwin.kids.Container, bwin.kids.DepositeBoxContainer = nil, box
			bwin.GetSmartPlacementPlain, bwin.GetRealRect, bwin.GetParent = oldSmart, oldRect, oldParent
			bwin.place, bform.place, box.place, bform.GetRealRect = oldWin, oldForm, oldBox, formRect
			containerLib.GetSize, containerLib.IsOpen = oldSize, oldOpen
			sw, sh = 1920, 1080
			profile.bankWidth, profile.bankSlotSize, profile.bankSpacing = 800, 34, 1
		end
		testClientWindow(true)
		testClientWindow(false)

		local function testDynamicDeposit()
			local list = W("DepositeBoxContainer", { sizeX = 290, sizeY = 142, posX = 90, posY = 90 })
			local rail, search, sort = W("__ScrollBar", { sizeX = 24 }), W("Search"), W("SortPanel")
			list.kids.__ScrollBar = rail
			bwin.kids.DepositeBoxContainer = list
			bwin.kids.GoldenCorner = nil
			bwin.kids.Search, bwin.kids.SortPanel = search, sort
			local originalColour = { r = .8, g = .7, b = .6, a = .9 }
			bwin.color, bhead.fade = originalColour, 0.6
			local function plate(k, first, nested)
				local block = panel(string.format("Plate%02d", k), {sizeX = 272, sizeY = 128, posY = (k - 1) * 128})
				if nested then block.kids.Deposite = panel("Deposite") end
				local holder = block.kids.Deposite or block
				for j = first, first + 11 do
					local name = string.format("Slot%02d", j)
					local slot = panel(name, {sizeX = 40, sizeY = 40})
					slot.parent = holder
					slot.AddChild = function(self, c) self[c.made] = c; c.parent = self end
					holder.kids[name] = slot
				end
				block.noBack = true
				return block
			end
			local plates = {plate(1, 0), plate(2, 1, true), plate(3, 24), plate(4, 37)}
			function list:GetElementCount() return #plates end
			function list:At(i) assert(i > 0 and i <= #plates); return plates[i] end
			function list:GetContainerOffset() return 41 end
			function list:GetMaxContainerOffset() return 138 end
			local opened, reads, closedReads = true, 0, 0
			containerLib.IsOpen = function() return opened end
			containerLib.GetSize = function()
				if not opened then closedReads = closedReads + 1 end
				return 48
			end
			containerLib.GetItems = function(cont)
				if cont ~= ITEM_CONT_DEPOSITE then return {} end
				if not opened then closedReads = closedReads + 1 end
				reads = reads + 1
				return bankItems
			end
			local previousMark, previousFacts = E.Bags.BagReadMark, E.Bags.BagReadFacts
			local previousArrange, sent = avatar.ArrangeContainerItems, {}
			local previousArranges, previousTime = E.Bags.BankStat().arranges, E.Bags.state.sortSentAt
			E.Bags.BagReadMark = function(item) return { name = item.name, tempLeft = item.duration } end
			E.Bags.BagReadFacts = function(item) return { name = item.name } end
			avatar.ArrangeContainerItems = function(moves, compact, cont, pocket)
				sent[#sent + 1] = { moves = moves, compact = compact, cont = cont, pocket = pocket }
			end
			mainForm.CreateChildByDesc = function(self, desc)
				local c = makeB(self, desc)
				if desc == "TEMP" then c.kids.BagSlotTempText = W("TEMPTEXT") end
				return c
			end
			rawset(E.Bags, "BagsOverlayDescs", function() return { shade = "SHADE", temp = "TEMP" } end)
			local searchHost, searchY, bankHost, bankY
			rawset(E.Bags, "SetDepositSearch", function(parent, _, y)
				bankHost, bankY = parent, y
				return parent ~= nil
			end)
			rawset(E.Bags, "BagsSearchMove", function(parent, _, y)
				searchHost, searchY = parent, y
				return parent ~= nil
			end)
			local bagWidth = E.Config.profile.bagsWidth
			E.Config.profile.bagsWidth = bagWidth + 10
			bankItems = { [0] = {name = "zinc"}, [12] = {name = "armor", duration = 2000},
				[24] = {name = "amber"}, [47] = {name = "axe", duration = 3600000} }
			E.Config.profile.bagsStockBank = true
			E.Bags.BagSetSearch("ARM")
			local first, second = plates[1].kids.Slot00, plates[2].kids.Deposite.kids.Slot01
			local third, last = plates[3].kids.Slot24, plates[4].kids.Slot48
			PUMP(150)
			ok(E.Bags.BagsStockStat().bank.shaped and not list.vis and not rail.placements and rail.vis
					and plates[4].place.posY == 384 and plates[4].place.sizeY == 128 and not plates[4].color
					and last.place.posX == 105 and last.place.posY == 70 and second.place.posX == 420
					and not search.vis and not sort.vis,
				"bank 18: the list keeps its ordering while slots flow in a single grid")
			ok(first.SHADE and first.SHADE.vis and not second.SHADE and second.TEMP and second.TEMP.vis
					and third.SHADE and third.SHADE.vis and last.TEMP and last.TEMP.vis and last.SHADE.vis,
				"bank 18: bag query and timers map zero-based, one-based and absolute slot names to sparse items")
			local count = reads
			PUMP(1100)
			ok(reads == count and second.TEMP.vis, "bank 18: idle timer ticks reuse the existing item snapshot")
			bankItems[12] = nil
			PUMP(1100); PUMP(150)
			ok(not second.TEMP.vis, "bank 18: expired item clears its mark even without a container event")
			ok(searchHost == bagWin and bankHost == bwin and bankY == 30 and put.LABEL.vis and put.MuiBankCanvas.place.posY == 56
					and closeText.vis and closeText.place.sizeX == 20 and closeText.place.highPosX == 6 and closeText.place.posY == 5,
				"bank 18: both fields are present and the text close button remains clickable under the cross")
			search:Show(true)
			sort:Show(true)
			bagWin.vis = false
			PUMP(250)
			ok(bankHost == bwin and not search.vis and not sort.vis and put.LABEL.vis and put.MuiBankCanvas.place.posY == 56 and last.SHADE.vis,
				"bank 18: closing the bag preserves the deposit filter and suppresses reappearing stock controls")
			bagWin.vis = true
			PUMP(250)
			ok(searchHost == bagWin and searchY == 30 and bankHost == bwin and put.LABEL.vis and put.MuiBankCanvas.place.posY == 56 and last.SHADE.vis,
				"bank 18: reopening the bag keeps both fields and the query")
			local slotSize = E.Config.profile.bagsSlotSize
			E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize = 100, 24
			E.Config.profile.bankWidth, E.Config.profile.bankSlotSize = 300, 48
			PUMP(250)
			ok(not searchHost and bankHost == bwin and put.LABEL.vis and last.SHADE.vis and bwin.place.sizeX <= 300
					and last.place.sizeX == 48 and last.place.posX == 98 and last.place.posY == 441 and not scroll.vis,
				"bank 18: a narrow bag drops its field while the deposit keeps the query and wraps to five columns")
			E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize = bagWidth, slotSize
			E.Config.profile.bankWidth, E.Config.profile.bankSlotSize = 800, 34
			PUMP(250)
			E.Bags.BagSetSearch("")
			PUMP(150)
			ok(not first.SHADE.vis and not last.SHADE.vis, "bank 18: clearing the bag query removes all search shades")
			plates[2].vis = false
			E.Bags.BagSetSearch("AMBER")
			PUMP(150)
			ok((not third.SHADE or not third.SHADE.valid or not third.SHADE.vis) and last.SHADE.vis and last.TEMP.vis,
				"bank 18: a hidden block never shifts the following item indices")
			local oldTimer = last.TEMP
			plates[4] = plate(4, 1)
			last = plates[4].kids.Slot12
			PUMP(150)
			ok(not oldTimer.valid and last.TEMP and last.TEMP.vis, "bank 18: replacing a plate rebinds its marks at equal capacity")
			oldTimer = last.TEMP
			local retired = last
			last = plate(4, 1).kids.Slot12
			plates[4]:AddChild(last)
			FIRE("EVENT_DEPOSITE_BOX_CHANGED", {})
			PUMP(150)
			ok(not oldTimer.valid and last.TEMP and last.TEMP.vis and retired.valid and not retired.vis and retired.parent == bform,
				"bank 18: a live replacement takes precedence over the retired cell without destroying it")
			last.valid, last.TEMP.valid = false, false
			last = plate(4, 1).kids.Slot12
			plates[4]:AddChild(last)
			PUMP(1100); PUMP(150)
			ok(last.TEMP and last.TEMP.vis, "bank 18: a timer on an invalidated cell triggers a rebind even without an event")

			-- The diagnostic inspects the dynamic list directly, without
			-- assuming that the list's elements are its named children.
			local logs = {}
			local env = setmetatable({E = {Bags = E.Bags, Diagnostics = {}, Formatting = {ChatSay = function() end}},
				common = setmetatable({LogInfo = function(_, msg) logs[#logs + 1] = msg end}, {__index = common})}, {__index = _G})
			function mainForm:GetAddonType() return 2 end
			function bwin:GetActiveChildrenRects(skip) assert(skip == 2); return {} end
			setfenv(assert(loadfile(BASE .. "Diagnostics/BagsProbe.lua")), env)()
			bwin.kids.MuiBankCanvas = put.MuiBankCanvas
			env.E.Diagnostics.DiagBagProbe("bank", "tree")
			bwin.kids.MuiBankCanvas = nil
			local report = table.concat(logs, "\n")
			ok(report:find("window=800x133 slots=36 cols=22 grid=15,56-784,125 view=15,56-784,125 offset=0/0", 1, true),
				"bank 18: probe distinguishes the visible grid from the parked stock list")
			ok(report:find("elements: 4 offset=41/138", 1, true) and report:find("[e4] Plate04", 1, true),
				"bank 18: tree probe reports the scroll offset and the last dynamic plate")
			E.Bags.BagSetSearch("")
			REACT("mui_bagstock_sort", {widget = put.SORTBTN})
			ok(#sent == 1 and sent[1].cont == ITEM_CONT_DEPOSITE and sent[1].pocket == -1 and sent[1].moves[0] == 24,
				"bank 18: a single sort includes inventory beyond the first visible block")
			opened = false
			FIRE("EVENT_DEPOSITE_BOX_CHANGED", {})
			PUMP(150)
			ok(not E.Bags.BagsStockStat().bank.shaped and not E.Bags.bank.sortQueue and not last.TEMP.valid
					and not bankHost and sort.vis and search.vis and bwin.color == originalColour and bhead.vis and bhead.fade == 0.6 and list.place.posX == 90,
				"bank 18: closing the deposit cancels pending sorting and restores the original window and colours")
			opened = true
			bwin.kids.DepositeBoxContainer, bwin.kids.Container = nil, list
			bankItems[47] = nil
			PUMP(150); PUMP(2600)
			ok(E.Bags.BagsStockStat().bank.shaped and not last.TEMP.valid and #sent == 1 and closedReads == 0,
				"bank 18: reopening uses fresh contents and never runs a previous sort or reads closed storage")
			local compact = E.Config.profile.bagsSortCompact
			E.Config.profile.bagsSortCompact = true
			bankItems = { [0] = {name = "zinc"}, [47] = {name = "amber"} }
			REACT("mui_bagstock_sort", {widget = put.SORTBTN})
			ok(#sent == 2 and sent[2].compact and sent[2].moves[0] == 0 and sent[2].moves[1] == 1,
				"bank 18: an otherwise sorted prefix still requests compaction of an occupied final slot")
			bankItems[1], bankItems[47] = bankItems[47], nil
			PUMP(2600)
			ok(#sent == 3 and sent[3].moves[0] == 1 and sent[3].moves[1] == 0,
				"bank 18: the second pass sorts the compacted last item using a fresh snapshot")
			E.Config.profile.bagsSortCompact = compact
			REACT("mui_bagstock_sort", {widget = put.SORTBTN})
			local saved = plates
			plates = {plates[1], plates[2], plates[3], plate(4, 1)}
			plates[4].kids.Slot12 = nil
			PUMP(150)
			ok(not E.Bags.BagsStockStat().bank.shaped and first.parent == plates[1] and list.vis and search.vis and bhead.vis,
				"bank 18: incomplete structure restores all original controls and slots")
			plates = { W("Plate01", {}) }
			PUMP(150)
			ok(not E.Bags.bank.sortQueue and not E.Bags.BagsStockStat().bank.shaped,
				"bank 18: losing all cells immediately cancels a queued sort")
			plates = saved
			PUMP(150)
			bwin.vis = false
			PUMP(150)
			ok(not E.Bags.BagsStockStat().bank.shaped and not last.SLOTBG.valid and sort.vis,
				"bank 18: a hidden window releases its overlays even while the container is still open")
			E.Config.profile.bagsStockBank = false
			E.Bags.BagReadMark, E.Bags.BagReadFacts = previousMark, previousFacts
			E.Bags.BankStat().arranges, E.Bags.state.sortSentAt = previousArranges, previousTime
			avatar.ArrangeContainerItems, mainForm.CreateChildByDesc = previousArrange, makeB
			rawset(E.Bags, "BagsSearchMove", nil)
			rawset(E.Bags, "SetDepositSearch", nil)
			rawset(E.Bags, "BagsOverlayDescs", nil)
		end
		testDynamicDeposit()
		E.Config.profile.bagsStockBank, E.Config.profile.bankWidth, E.Config.profile.bankSlotSize, E.Config.profile.bankSpacing = unpack(svb)
		bwin.vis = false
		PUMP(250)
		containerLib.IsOpen, containerLib.GetItems, containerLib.GetSize = isOpen, getItems, getSize
		rawset(_G, "ITEM_CONT_INVENTORY", contInv); rawset(_G, "ITEM_CONT_DEPOSITE", contDep)
		if not hadCL then rawset(_G, "containerLib", nil) end
		common.GetAddonMainForm = formWas
		bg.kids.BagsStockBankBg = nil
		mainForm.CreateChildByDesc, common.GetPosConverterParams = originalMake, originalScreen
	end
	-- another theme: the button and the faces are made anew from that theme's templates
	local oldBtn = dressed.SORTBTN
	E.Config.profile.aceTheme = "Classic"
	PUMP(250)
	local cFaces = 0
	for _, f in ipairs(faces) do if f.valid and f.made == "TAB_C" and (f.color.r == 0.48 or f.color.r == 0.12) then cFaces = cFaces + 1 end end
	ok(oldBtn.valid == false and dressed.SORTBTN_C and dressed.SORTBTN_C.vis == true and cFaces == 4
			and dressed.CLOSE_C and dressed.CLOSE_C.vis == true and dressed.CLOSE_C.priority == 201,
		"bagskin: another theme of the settings window - the sort button, the tab faces and the close face follow it")
	E.Config.profile.aceTheme = "ElvUI"
	PUMP(250)
	ok(dressed.SORTBTN_C.valid == false and dressed.SORTBTN.valid == true and dressed.CLOSE_C.valid == false
			and dressed.CLOSE.valid == true, "bagskin: ... and back")
	E.Config.profile.bagsWidth = 400
	PUMP(250)
	-- our button sorts the open tab's section with our own sort
	local sorted, savedSort = {}, E.Bags.BagSortSection
	E.Bags.BagSortSection = function(k, loose) sorted[#sorted + 1] = { k = k, loose = loose } end
	local hadSlots, hadPockets, hadPocket = avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo
	avatar.InventoryGetBaseBagSlotCount = function() return 60 end
	avatar.InventoryGetPocketsCount = function() return 2 end
	avatar.InventoryGetPocketInfo = function(i) return { firstIndex = 84 + 84 * i, size = 12, name = userMods.ToWString("p" .. i) } end
	ok(REACT("mui_bagstock_sort") and #sorted == 1 and sorted[1].k == 1 and sorted[1].loose == true,
		"bagskin: our sort button sorts the base bag while its tab is open")
	tabs.kids.Tab01.variant, tabs.kids.Tab03.variant = 0, 1
	REACT("mui_bagstock_sort")
	ok(#sorted == 2 and sorted[2].k == 3, "bagskin: ... and the pocket whose tab is open")
	tabs.kids.Tab03.variant, tabs.kids.Tab01.variant = 0, 1
	bagWin.vis = false
	REACT("mui_bagstock_sort")
	ok(#sorted == 2, "bagskin: a closed window sorts nothing")
	bagWin.vis = true
	E.Bags.BagSortSection = savedSort
	-- our money line in the stock one's place
	local gotMoney, coins, svMoney = avatar.GetMoney, 1234567, { E.Config.profile.bagsMoneyText, E.Config.profile.bagsMoneyFormat }
	avatar.GetMoney = function() return coins end
	local units = { Locales.rus.BAGS_UNIT_GOLD, Locales.rus.BAGS_UNIT_SILVER, Locales.rus.BAGS_UNIT_COPPER }
	bg.kids.BagsStockMoney_ElvUI = W("MONEY")
	local makeLine = mainForm.CreateChildByDesc
	mainForm.CreateChildByDesc = function(self, desc)
		local c = makeLine(self, desc)
		if desc == "MONEY" then
			c.kids.BagsStockMoneyText, c.kids.BagsStockMoneyNum, c.kids.BagsStockCoin = W("Letters"), W("NUM"), W("COIN")
			c.parts = {}
			c.AddChild = function(me, k) k.parent = me; me.parts[#me.parts + 1] = k end
		end
		return c
	end
	local svIcons = E.Config.profile.bagsMoneyIcons
	E.Config.profile.bagsMoneyText, E.Config.profile.bagsMoneyFormat, E.Config.profile.bagsMoneyIcons = true, "SMART", false
	PUMP(250)
	local line = dressed.MONEY
	local letters = line and line.kids.BagsStockMoneyText
	ok(money.fade == 0 and money.place.sizeX == 0 and line and line.parent == bagWin and line.vis == true
			and letters.vis == true and letters.val == E.Bags.BagFormatMoney(coins, "SMART", units) and line.place.highPosY == 8 + 22 + 2
			and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 18 + 4),
		"bagskin: our money line takes the stock one's place, on its own line over the tabs")
	E.Config.profile.bagsWidth = 600
	PUMP(250)
	ok(line.place.highPosY == 8 + 22 + 2 and bagWin.place.sizeY == 56 + area.place.sizeY + (8 + 22 + 2 + 18 + 4),
		"bagskin: ... in a wide window too - the tabs never share a line with the money")
	coins = 99
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(letters.val == E.Bags.BagFormatMoney(99, "SMART", units), "bagskin: the money line follows the money")
	coins = 1234567
	E.Config.profile.bagsMoneyFormat = "SHORT"
	PUMP(250)
	ok(letters.val == E.Bags.BagFormatMoney(coins, "SHORT", units), "bagskin: ... and the money format setting")
	-- the coins as icons: a number and a tinted coin per coin, from the right edge
	E.Config.profile.bagsMoneyFormat, E.Config.profile.bagsMoneyIcons = "FULL", true
	PUMP(250)
	local want = E.Bags.BagMoneyParts(coins, "FULL")
	local nums, icons = {}, {}
	for _, k in ipairs(line.parts) do
		if k.made == "NUM" then nums[#nums + 1] = k elseif k.made == "COIN" then icons[#icons + 1] = k end
	end
	-- made right to left: the copper first
	ok(letters.vis == false and #nums == 3 and #icons == 3 and nums[1].vis and icons[1].vis
			and nums[1].val == tostring(want[3].value) and nums[3].val == tostring(want[1].value)
			and icons[1].place.posX == 200 - 14 and nums[1].place.posX + nums[1].place.sizeX == icons[1].place.posX - 1
			and icons[2].place.posX < nums[1].place.posX and icons[3].place.posX < nums[2].place.posX
			and icons[1].color.r == 0.85 and icons[3].color.g == 0.82,
		"bagskin: with the coins as icons each coin is a number and a tinted icon, laid from the right")
	-- a long sum of gold: the digits grouped, an apostrophe narrower than a digit
	coins = 121958732065
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(nums[3].val == "12'195'873" and nums[3].place.sizeX == 8 * 7 + 2 * 3 + 4
			and nums[3].place.posX + nums[3].place.sizeX == icons[3].place.posX - 1 and nums[3].place.posX >= 0,
		"bagskin: the gold with its digits grouped, the number as wide as its digits and apostrophes")
	E.Config.profile.bagsMoneyIcons = false
	PUMP(250)
	ok(letters.val == "12'195'873" .. units[1] .. " 20" .. units[2] .. " 65" .. units[3],
		"bagskin: ... and in the line with letters (" .. tostring(letters.val) .. ")")
	E.Config.profile.bagsMoneyIcons = true
	PUMP(250)
	coins = 5
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	E.Config.profile.bagsMoneyFormat = "SMART"
	PUMP(250)
	ok(nums[1].vis == true and nums[1].val == "5" and nums[2].vis == false and icons[3].vis == false and #line.parts == 6,
		"bagskin: a coin the sum has none of is hidden, and no widget is made twice")
	coins = 1234567
	E.Config.profile.bagsMoneyIcons = false
	PUMP(250)
	ok(letters.vis == true and nums[1].vis == false and icons[1].vis == false,
		"bagskin: the icons setting off - the letters are back")
	E.Config.profile.bagsMoneyText = false
	PUMP(250)
	ok(line.valid == false and money.fade == 1 and money.place.sizeX == 250 and money.place.alignX == 1
			and money.place.highPosX == 8,
		"bagskin: the money setting off - the stock money is back in the foot, ours is gone")
	E.Config.profile.bagsMoneyText, E.Config.profile.bagsMoneyFormat = unpack(svMoney)
	E.Config.profile.bagsMoneyIcons = svIcons
	mainForm.CreateChildByDesc = makeLine
	bg.kids.BagsStockMoney_ElvUI = nil
	avatar.GetMoney = gotMoney
	PUMP(250)
	avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo = hadSlots, hadPockets, hadPocket
	E.Config.profile.bagsStockSkin = false
	E.Bags.ApplyBagsSettings()
	ok(row.place.alignX == 2 and row.place.posY == 44 and row.place.sizeX == 192 and sortBtn.place.sizeX == 144
			and sortBtn.fade == 1 and arrow.fade == 1 and arrow.place.sizeX == 24
			and tabs.place.alignX == 2 and tabs.place.sizeY == 64 and tabs.kids.Tab03.place.posX == 150 and tab.fade == 1
			and money.place.alignX == 2 and money.place.highPosY == 73
			and faces[1].valid == false and faces[4].valid == false and not REACT("mui_bagstock_sort"),
		"bagskin: off - the buttons' row, the tabs and the money are back, our faces and our button are gone ("
			.. table.concat({ tostring(row.place.alignX), tostring(row.place.posY), tostring(row.place.sizeX), tostring(sortBtn.place.sizeX),
				tostring(sortBtn.fade), tostring(arrow.fade), tostring(arrow.place.sizeX), tostring(tabs.place.alignX), tostring(tabs.place.sizeY),
				tostring(tabs.kids.Tab03.place.posX), tostring(money.place.alignX), tostring(money.place.highPosY),
				tostring(faces[1].valid), tostring(faces[4].valid) }, " ") .. ")")
	ok(not E.Bags.BagsStockStat().on and c2.place.posX == 53 and c2.place.sizeX == 44 and l2.place.posY == 48
			and l2.place.highPosX == 0 and area.place.sizeX == 294 and area.place.sizeY == 678 and bagWin.place.sizeX == 338 and bagWin.place.sizeY == 863 and bagWin.place.sizingY == 2
			and art.vis == true and bg.vis == false and bg.parent == mainForm
			and head.fade == 1 and close.place.sizeX == 52 and close.place.highPosX == 1
			and dressed.TITLE.valid == false and dressed.CLOSE.valid == false
			and dressed.SORTBTN.valid == false and dressed.LABEL.valid == false and dressed.SORTOPT.valid == false
			and l1.kids.Item01.back.valid == false and l1.kids.Item01.color == nil,
		"bagskin: off - every placement, the frame art and our background are back where they were")
	bagWin.vis, area.resize, bagWin.resize = true, true, true
	n = E.Bags.BagsStockStat().applies
	PUMP(450)
	ok(E.Bags.BagsStockStat().applies == n and area.resize and bagWin.resize, "bagskin: disabling the skin stops its polls and resize guard")
	E.Config.profile.bagsEnabled, E.Config.profile.bagsStockSkin, E.Config.profile.bagsWidth, E.Config.profile.bagsSlotSize, E.Config.profile.bagsSpacing = unpack(sv)
	E.Config.profile.aceTheme = svTheme
	common.GetAddonMainForm = savedForm
	rawset(_G, "mainForm", savedMain)
	E.Bags.ApplyBagsSettings()
	avatar.InventoryGetBaseBagSlotCount, avatar.InventoryGetPocketsCount, avatar.InventoryGetPocketInfo = unpack(invWas)

	-- Bind the real question view with private widget/reaction stubs.
	do
		local form, frame, question = W("MainForm"), W("BagsFrame"), W("BagsCount")
		form.kids.BagsFrame, form.kids.BagsCount = frame, question
		question.kids.BagsCountTitle = W("BagsCountTitle")
		for _, name in ipairs({ "BagsTitle", "BagsSearchLabel", "BagsSearch", "BagsSortBtn", "BagsMoney",
				"BagSlot", "BagSectionTitle" }) do frame.kids[name] = W(name) end
		local icon
		function question:CreateChildByDesc()
			icon = W("BagSlot")
			function icon:SetName(name) self.name = name end
			function icon:GetChildChecked(name) return self.kids[name] end
			icon.kids.BagSlotIcon = W("BagSlotIcon")
			function icon.kids.BagSlotIcon:SetBackgroundTexture() end
			return icon
		end
		local buttons, onClick, slider = {}, {}, nil
		local env = setmetatable({
			mainForm = form, bagOps = false, DnD = false,
			common = setmetatable({ RegisterReactionHandler = function() end }, { __index = common }),
			uiInput = function(widget) return { widget = widget } end,
			uiButton = function(_, opts)
				local widget = W("Button")
				buttons[#buttons + 1], onClick[widget] = widget, opts.onClick
				return { widget = widget }
			end,
			uiSlider = function()
				slider = W("Slider")
				return { widget = slider, setValue = function() end }
			end,
			uiClearByWidget = function(widget) onClick[widget] = nil end,
		}, { __index = _G })
		inject(env, E)
		setfenv(assert(loadfile(BASE .. "Modules/Bags/BagsView.lua")), env)()
		env.bindBagsView()
		local used, picked = 0, nil
		env.bagOps.askChoice({ "one", "two" }, function(k)
			picked = k
			env.bagOps.askCount(5, 3, function(amount)
				env.bagOps.askConfirm("Confirm", function() used = amount end)
			end)
		end, { { id = 1, icon = "item" } })
		local choice = buttons[5]
		env.OnReactionMuiBagLmb({ active = true, sender = icon.name })
		ok(picked == 1 and not choice.vis and not icon.vis and choice.valid and icon.valid and onClick[choice] == nil,
			"bag dialog: picking on the icon hides and detaches the old controls before destroying them")
		PUMP(1)
		ok(not choice.valid and not icon.valid and slider.valid and question.vis,
			"bag dialog: deferred cleanup leaves the new count dialog intact")
		onClick[buttons[3]]()
		ok(not slider.vis and slider.valid and question.vis and used == 0,
			"bag dialog: confirming the count opens the warning without using the item")
		PUMP(1)
		onClick[buttons[3]]()
		ok(not slider.valid and used == 3 and not question.vis,
			"bag dialog: the warning button confirms the amount in its reaction")
		env.bagOps.askConfirm("Confirm", function() used = -1 end)
		onClick[buttons[4]]()
		ok(used == 3 and not question.vis, "bag dialog: cancel closes the dialog without using the item")
	end
end
