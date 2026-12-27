local ok = ...

------------------------------------------------------- Bags: the controller on a fake bagOps
do
	local savedSettings, savedItemLib = E.Config.profile, itemLib
	local savedAvatar = {}
	E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	ITEM_CONT_INVENTORY, ITEM_CONT_DEPOSITE = 2, 3

	-- The toy bag: 84 base slots and three pockets of 84, as seen in game.
	local inv, engine = {}, {}
	local function hit(k) engine[k] = (engine[k] or 0) + 1 end
	local function item(name, rank, extra)
		local it = { name = name, rank = rank, count = 1, icon = "tex:" .. name }
		for k, v in pairs(extra or {}) do it[k] = v end
		return it
	end
	local QUAL = { ITEM_QUALITY_JUNK, ITEM_QUALITY_GOODS, ITEM_QUALITY_COMMON, ITEM_QUALITY_UNCOMMON,
		ITEM_QUALITY_RARE, ITEM_QUALITY_EPIC }
	containerLib = {
		GetItem = function(_, slot) hit("GetItem"); return inv[slot] end,
		GetItems = function()
			hit("GetItems")
			local t = {}
			for k, v in pairs(inv) do t[k] = v end
			return t
		end,
		GetSize = function() return 336 end,
	}
	itemLib = {
		GetItemInfo = function(id)
			hit("GetItemInfo")
			return { icon = id.icon, name = userMods.ToWString(id.name), level = id.level or 1,
				dressSlot = id.dress, isDressable = id.dress ~= nil, isUsable = id.usable or false }
		end,
		GetQuality = function(id) return { quality = QUAL[id.rank], isNeedVisualize = id.rank >= 4 } end,
		GetStackInfo = function(id) return { count = id.count } end,
		IsQuestRelated = function(id) return id.quest or false end,
		GetResourceId = function(id) return id.name end,
		GetCategory = function() return 1 end,
		GetCategoryInfo = function() return { sysName = "cat" } end,
		GetPriceInfo = function() return { basePrice = 1 } end,
		GetSpell = function(id) return id.spell end,
	}
	local savedSpellLib = spellLib
	spellLib = { GetCooldown = function(spell) hit("GetCooldown"); return { durationMs = 120000, remainingMs = spell.left } end }
	EFFECT_TYPE_COOLDOWN_STARTED, EFFECT_TYPE_COOLDOWN_FINISHED, EFFECT_TYPE_COOLDOWN_CHANGED = 1, 2, 3
	local arranged, used, worn, money = {}, {}, {}, 1230045
	local function av(name, fn) savedAvatar[name] = avatar[name] or false; avatar[name] = fn end
	av("InventoryGetBaseBagSlotCount", function() return 84 end)
	av("InventoryGetPocketsCount", function() return 3 end)
	av("InventoryGetPocketInfo", function(i)
		return { firstIndex = 84 * (i + 1), size = 84, name = userMods.ToWString("Pocket" .. i) }
	end)
	av("GetMoney", function() return money end)
	av("ArrangeContainerItems", function(moves, compact, cont, pocket)
		arranged[#arranged + 1] = { moves = moves, compact = compact, cont = cont, pocket = pocket }
	end)
	av("CheckCanUseItem", function(id) return not id.locked end)
	av("UseItem", function(id) used[#used + 1] = id end)
	av("EquipItemById", function(id) worn[#worn + 1] = id end)

	-- The counting backend.
	local F
	local function newOps(chunk)
		F = { n = {}, cells = 0, chunk = chunk or 1000, paintN = {}, paint = {}, dim = {}, glow = {}, cd = {}, level = {}, mark = {}, busy = {},
			placed = {}, stock = { visible = false, posX = 120, highPosX = 30, posY = 40, highPosY = 50 } }
		local function cnt(k) F.n[k] = (F.n[k] or 0) + 1 end
		E.Bags.bagOps = {
			stockVisible = function() cnt("stockVisible"); return F.stock.visible end,
			stockHide = function()
				cnt("stockHide")
				if F.stock.posX ~= -5000 then
					F.orig = { posX = F.stock.posX, highPosX = F.stock.highPosX }
					F.stock.posX, F.stock.highPosX = -5000, -5000
				end
			end,
			stockRestore = function()
				cnt("stockRestore")
				if F.orig then F.stock.posX, F.stock.highPosX = F.orig.posX, F.orig.highPosX; F.orig = nil end
			end,
			show = function(on) cnt("show"); F.shown = on end,
			setSize = function(w, h) cnt("setSize"); F.w, F.h = w, h end,
			setHeaders = function(list) F.headers = list end,
			setCount = function(n) F.count = n end,
			setColors = function() cnt("setColors") end,
			ensureSlots = function(n)
				local add = math.min(n - F.cells, F.chunk)
				if add > 0 then F.cells = F.cells + add end
				return F.cells
			end,
			placeSlot = function(i, x, y, size) cnt("place"); F.placed[i] = { x = x, y = y, size = size } end,
			paintSlot = function(i, id, icon, count, color)
				cnt("paint")
				F.paintN[i] = (F.paintN[i] or 0) + 1
				F.paint[i] = { id = id, icon = icon, count = count, color = color }
			end,
			setDim = function(i, on) F.dim[i] = on end,
			setGlow = function(i, on) F.glow[i] = on end,
			setDnd = function(on) F.dnd = on end,
			setMoney = function(text) cnt("money"); F.money = text end,
			tooltip = function(i, id) cnt("tooltip"); F.tip = id and { i = i, id = id } or nil end,
			setSearchText = function(text) cnt("searchText"); F.searchText = text end,
			setCooldown = function(i, text) if F.cd[i] ~= text then cnt("cd") end; F.cd[i] = text end,
			setLevel = function(i, text, red) F.level[i] = text and { text = text, red = red } or nil end,
			setMark = function(i, on) F.mark[i] = on end,
			setBusy = function(i, on) F.busy[i] = on end,
			askCount = function(max, initial, onOk) cnt("ask"); F.ask = { max = max, initial = initial, onOk = onOk } end,
			askChoice = function(labels, onPick, gifts) cnt("choice"); F.choice = { labels = labels, onPick = onPick, gifts = gifts } end,
			askConfirm = function(text, onOk) cnt("confirm"); F.confirm = { text = text, onOk = onOk } end,
			closeCount = function() cnt("closeCount"); F.ask, F.choice, F.confirm = nil, nil, nil end,
		}
	end
	local function settle() for _ = 1, 12 do PUMP(1) end end
	local function oncePerCell()
		for i = 1, 336 do if F.paintN[i] ~= 1 then return false, i end end
		return true
	end
	local stat = E.Bags.BagsStat()
	local KNIFE, AXE = "\205\238\230", "\210\238\239\238\240" -- "Нож", "Топор" in cp1251
	inv[0] = item("\194\229\235\232\234\232\233 " .. KNIFE, 5)   -- "Великий Нож", rare
	inv[1] = item(AXE, 2, { count = 20 })
	inv[2] = item("ring", 6, { dress = 7 })
	inv[3] = item("scroll", 3, { usable = true })
	inv[4] = item("sealed", 3, { usable = true, locked = true })
	inv[90] = item("quest note", 1, { quest = true })

	-- 1) off: nothing is registered, nothing polls
	newOps()
	E.Config.profile.bagsEnabled = false
	E.Bags.ApplyBagsSettings()
	PUMP(300)
	ok(HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0 and (F.n.stockVisible or 0) == 0 and F.cells == 0,
		"bags: switched off - no handlers, no poll, no cells")

	-- 2) on, bag closed: the stock window is parked, events paint nothing
	E.Config.profile.bagsEnabled = true
	E.Bags.ApplyBagsSettings()
	ok(F.stock.posX == -5000 and F.stock.highPosX == -5000 and F.dnd == true,
		"bags: switching on parks the stock window off screen")
	ok(HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 1 and HANDLERS("EVENT_CONTAINER_ITEM_REMOVED") == 1
			and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0 and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 0,
		"bags: closed - only ADDED and REMOVED are held")
	PUMP(100); PUMP(100)
	for slot = 10, 59 do
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[0], isNewItem = false })
	end
	settle()
	ok((F.n.stockVisible or 0) >= 3 and (F.n.paint or 0) == 0 and stat.flushes == 0 and E.Bags.BagsIsShown() == false,
		"bags: closed - the poll runs, 50 events paint nothing (paints " .. tostring(F.n.paint) .. ")")

	-- 3) the stock bag opens: ours follows, one full paint, every cell once
	F.stock.visible = true
	PUMP(100)
	ok(E.Bags.BagsIsShown() and F.shown == true, "bags: the window mirrors the stock bag opening")
	settle()
	local once, bad = oncePerCell()
	ok(once and F.n.paint == 336 and stat.fulls == 1 and F.n.place == 336 and F.count == 336,
		"bags: opening paints each of the 336 cells exactly once (paints " .. tostring(F.n.paint)
			.. ", cell " .. tostring(bad) .. ")")
	ok(F.w == E.Config.profile.bagsWidth and #F.headers == 3 and F.headers[1].title.ws == "Pocket0"
			and F.placed[1].y == 30 + 6 and F.placed[1].size == E.Config.profile.bagsSlotSize,
		"bags: the grid sits under the header, pockets get their titles")
	ok(F.paint[1].id == inv[0] and F.paint[1].color == E.Colors.PALETTE_ITEM_QUALITY.Rare
			and F.paint[2].count == 20 and F.paint[2].color == E.Config.profile.colors.bagSlotBorder
			and F.paint[91].color == E.Config.profile.colors.bagQuestItem
			and F.paint[6].id == nil and F.paint[6].color == E.Config.profile.colors.bagSlotBg,
		"bags: rims - quality where the item shows it, quest, plain; an empty cell is the slot colour")
	ok(F.money == "123" .. Locales.rus.BAGS_UNIT_GOLD .. " 0" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 45" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: the footer shows the money (" .. tostring(F.money) .. ")")
	ok(HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 1 and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 1
			and HANDLERS("EVENT_INVENTORY_SIZE_CHANGED") == 1,
		"bags: open - the visible-only events are registered")
	money = 121958732065
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(F.money == "12'195'873" .. Locales.rus.BAGS_UNIT_GOLD .. " 20" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 65" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: the footer groups the digits of the gold (" .. tostring(F.money) .. ")")
	money = 99
	FIRE("EVENT_AVATAR_MONEY_CHANGED", {})
	ok(F.money == "99" .. Locales.rus.BAGS_UNIT_COPPER, "bags: money follows EVENT_AVATAR_MONEY_CHANGED")
	-- the format is a setting of the options page: it repaints an open window
	E.Config.profile.bagsMoneyFormat = "FULL"
	E.Bags.ApplyBagsSettings()
	ok(F.money == "0" .. Locales.rus.BAGS_UNIT_GOLD .. " 0" .. Locales.rus.BAGS_UNIT_SILVER
			.. " 99" .. Locales.rus.BAGS_UNIT_COPPER,
		"bags: a changed money format repaints the footer (" .. tostring(F.money) .. ")")
	E.Config.profile.bagsMoneyFormat = "SMART"
	E.Bags.ApplyBagsSettings()

	-- 4) 50 ADDED in one frame: one flush, 50 paints, nothing painted by the events
	local p0, f0 = F.n.paint, stat.flushes
	for slot = 100, 149 do
		inv[slot] = item("loot" .. slot, 2)
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot], isNewItem = true })
	end
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_DEPOSITE, slot = 7, itemId = inv[0], isNewItem = true })
	ok(F.n.paint == p0, "bags: an event paints nothing by itself")
	PUMP(60); settle()
	ok(stat.flushes == f0 + 1 and F.n.paint == p0 + 50 and F.paint[101].id == inv[100] and F.paintN[8] == 1,
		"bags: 50 ADDED in one frame are one flush of 50 paints (flushes +" .. (stat.flushes - f0)
			.. ", paints +" .. (F.n.paint - p0) .. ")")
	ok(F.glow[101] == true and F.glow[1] == false, "bags: looted items carry the new mark")

	-- the arrange storm: three events per slot of the whole inventory, same instant
	p0, f0 = F.n.paint, stat.flushes
	local g0 = engine.GetItems or 0
	for slot = 0, 335 do
		for _ = 1, 3 do
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot] })
		end
	end
	PUMP(60); settle()
	ok(F.n.paint == p0 + 336 and stat.flushes == f0 + 4 and engine.GetItems == g0 + 4,
		"bags: 1008 events repaint 336 cells once, 96 a flush (paints +" .. (F.n.paint - p0)
			.. ", flushes +" .. (stat.flushes - f0) .. ")")

	-- 5) hover: tooltip for the item, and the new mark is gone
	E.Bags.BagOnSlotHover(100, true)
	ok(F.tip and F.tip.i == 101 and F.tip.id == inv[100] and F.glow[101] == false,
		"bags: hover asks for the item tooltip and clears the new mark")
	E.Bags.BagOnSlotHover(100, false)
	ok(F.tip == nil, "bags: leaving the cell hides the tooltip")
	E.Bags.BagOnSlotHover(7, true)
	ok(F.tip == nil, "bags: an empty cell has no tooltip")

	-- 6) right click: wear, use, and nothing where it cannot be used
	E.Bags.BagOnSlotRmb(2); E.Bags.BagOnSlotRmb(3); E.Bags.BagOnSlotRmb(4); E.Bags.BagOnSlotRmb(7); E.Bags.BagOnSlotRmb(999)
	ok(#worn == 1 and worn[1] == inv[2] and #used == 1 and used[1] == inv[3],
		"bags: RMB wears the wearable, uses the usable, skips the refused and the empty")

	-- 6a) an item used ON another item: RMB picks it, the next click applies it
	do
		local onItem, cursors = {}, {}
		local savedCursor = common.SetCursor
		common.SetCursor = function(name) cursors[#cursors + 1] = name end
		inv[8] = item("rune", 3, { usable = true, useOn = true })
		inv[9] = item("sword", 4)
		inv[10] = item("stone", 2, { refuses = true })
		itemLib.IsUseOnItemAndTakeActions = function(id) return id.useOn or false end
		itemLib.CanActivateForUseOnItem = function(id) return not id.spent end
		itemLib.GetUseOnItemCursor = function() return "use_on_item" end
		itemLib.CanUseOnItem = function(_, target) return not target.refuses end
		itemLib.IsMultipleUse = function(id) return id.multi or false end
		av("UseItemOnItemAndTakeActions", function(src, target) onItem[#onItem + 1] = { src = src, target = target } end)
		local u0 = #used
		E.Bags.BagOnSlotRmb(8)
		ok(#used == u0 and #onItem == 0 and cursors[#cursors] == "use_on_item",
			"bags: RMB on a use-on-item item waits for a target, with its cursor")
		E.Bags.BagOnSlotLmb(10)
		ok(#onItem == 0 and cursors[#cursors] == "use_on_item", "bags: a refused target leaves the item waiting")
		E.Bags.BagOnSlotLmb(9)
		ok(#onItem == 1 and onItem[1].src == inv[8] and onItem[1].target == inv[9] and cursors[#cursors] == "default",
			"bags: the next left click uses the item on that cell's item and ends the wait")
		E.Bags.BagOnSlotLmb(9); E.Bags.BagOnSlotRmb(999)
		ok(#onItem == 1 and #used == u0, "bags: with nothing waiting a left click does nothing")
		-- RMB is a target click as well; a repeatable item keeps waiting
		inv[8].multi = true
		E.Bags.BagOnSlotRmb(8); E.Bags.BagOnSlotRmb(9); E.Bags.BagOnSlotRmb(2)
		ok(#onItem == 3 and onItem[3].target == inv[2] and #worn == 1 and cursors[#cursors] == "use_on_item",
			"bags: RMB picks the target too, a repeatable item stays waiting")
		E.Bags.BagOnSlotRmb(8)
		ok(#onItem == 3 and cursors[#cursors] == "default", "bags: a click on the waiting item itself calls it off")
		E.Bags.BagOnSlotRmb(8); E.Bags.BagOnSlotLmb(7)
		ok(#onItem == 3 and cursors[#cursors] == "default", "bags: so does a click on an empty cell")
		-- a stack that may be spent several at a time asks how many first
		inv[8].multi = nil
		inv[11] = item("dust", 2, { usable = true, useOn = true, count = 30, useStack = true, useAmount = 5 })
		itemLib.GetUsageInfo = function(id) return { useStack = id.useStack or false, useAmount = id.useAmount or -1 } end
		local seenCount = {}
		av("UseItemOnItemAndTakeActions", function(src, target, n)
			onItem[#onItem + 1] = { src = src, target = target }
			seenCount[#seenCount + 1] = n or "none"
		end)
		E.Bags.BagOnSlotRmb(8); E.Bags.BagOnSlotLmb(9)
		ok(#onItem == 4 and seenCount[1] == "none" and F.ask == nil, "bags: a single item is used without a question")
		E.Bags.BagOnSlotRmb(11); E.Bags.BagOnSlotLmb(9)
		ok(#onItem == 4 and F.ask and F.ask.max == 30 and F.ask.initial == 5 and cursors[#cursors] == "default",
			"bags: a stack asks how many - up to the stack, the suggested amount first")
		inv[11].useStack = nil
		local asks = F.n.ask
		E.Bags.BagOnSlotRmb(11); E.Bags.BagOnSlotLmb(9)
		ok(F.n.ask == asks and #onItem == 5 and seenCount[#seenCount] == "none",
			"bags: a stack that is spent one at a time is used without a question")
		table.remove(onItem); table.remove(seenCount)
		inv[11].useStack = true
		F.ask.onOk(12)
		ok(#onItem == 5 and onItem[5].src == inv[11] and onItem[5].target == inv[9] and seenCount[2] == 12,
			"bags: the answer uses that many")
		inv[11].useAmount = nil
		E.Bags.BagOnSlotRmb(11); E.Bags.BagOnSlotLmb(9)
		ok(F.ask.initial == 30, "bags: with no suggested amount the question starts at the whole stack")
		-- the target is gone by the time the answer comes: nothing is used
		local gone = F.ask.onOk
		local savedInfo = itemLib.GetItemInfo
		itemLib.GetItemInfo = function(id) if id == inv[9] then return nil end; return savedInfo(id) end
		gone(3)
		itemLib.GetItemInfo = savedInfo
		ok(#onItem == 5, "bags: an answer about an item that is gone uses nothing")
		inv[11] = nil
		while #onItem > 3 do table.remove(onItem) end
		-- what cannot be activated is used the plain way
		inv[8].spent = true
		E.Bags.BagOnSlotRmb(8)
		ok(#used == u0 + 1 and used[#used] == inv[8] and #onItem == 3, "bags: an item that cannot wait is used plainly")
		inv[8].spent = nil
		-- closing the bag calls the wait off
		E.Bags.BagOnSlotRmb(8)
		F.stock.visible = false
		PUMP(100)
		ok(cursors[#cursors] == "default" and (F.n.closeCount or 0) >= 1,
			"bags: closing the bag calls the wait off and takes the question away")
		E.Bags.BagOnSlotLmb(9)
		F.stock.visible = true
		PUMP(100); settle()
		E.Bags.BagOnSlotLmb(9)
		ok(#onItem == 3, "bags: ...and nothing is used after that")
		inv[8], inv[9], inv[10] = nil, nil, nil
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
		common.SetCursor = savedCursor
	end

	-- 6c) the other ways an item is used: by what it says of itself
	do
		local took, boxes, activated, pointUse, marks = {}, {}, {}, {}, {}
		local savedMission, savedSay = mission, E.Formatting.ChatSay
		mission = { ShowAEMark = function(on) marks[#marks + 1] = on end }
		av("UseItemAndTakeActions", function(id, n, idx) took[#took + 1] = { id = id, n = n, idx = idx } end)
		av("OpenBox", function(id, n) boxes[#boxes + 1] = { id = id, n = n } end)
		av("ActivateItem", function(target, tool) activated[#activated + 1] = { target = target, tool = tool } end)
		av("CanActivateItem", function(target) return not target.active end)
		av("UseItemOnPoint", function(id, pos) pointUse[#pointUse + 1] = { id = id, pos = pos } end)
		av("CheckCanUseItemOnPoint", function(_, pos) return pos.posX ~= 666 end)
		itemLib.IsUsable = function(id) return id.usable or false end
		itemLib.IsPointed = function(id) return id.pointed or false end
		itemLib.IsUseItemAndTakeActions = function(id) return id.actions or false end
		itemLib.IsUserChoice = function(id) return id.choice or false end
		itemLib.GetUsagesItemInfo = function(id) return id.usages or {} end
		itemLib.GetBoxInfo = function(id) return id.box end
		itemLib.GetActivationInfo = function(id) return { isItemActivator = id.activator or false, isInactive = id.inactive or false } end
		local u0 = #used

		-- a plain item with usages of its own: no question, one of it, the default usage
		inv[12] = item("token", 3, { actions = true })
		E.Bags.BagOnSlotRmb(12)
		ok(#took == 1 and took[1].id == inv[12] and took[1].n == 1 and took[1].idx == -1 and #used == u0
				and F.choice == nil and F.ask == nil and F.confirm == nil,
			"use: an item with its own usage goes through UseItemAndTakeActions, unasked")
		-- which usage, how many, and the warning - each asked in turn
		inv[12] = item("chest key", 3, { actions = true, choice = true, count = 40, useStack = true, useAmount = 10,
			usages = { [0] = { sysIndex = 0, usageDesc = userMods.ToWString("gold") },
				[1] = { sysIndex = 1, maxStack = 25 } } })
		local savedUsage = itemLib.GetUsageInfo
		itemLib.GetUsageInfo = function(id)
			return { useStack = id.useStack or false, useAmount = id.useAmount or -1, warningUseText = id.warn }
		end
		inv[12].warn = userMods.ToWString("no way back")
		E.Bags.BagOnSlotRmb(12)
		ok(#took == 1 and F.choice and #F.choice.labels == 2 and F.choice.labels[1] == "gold"
				and F.choice.labels[2] == Locales.rus.BAGS_CHOICE_N .. " 2",
			"use: several usages are offered by their text, a nameless one by its number")
		-- a box of potions: every usage reads "exchange", what it gives tells them apart
		local keep = inv[12].usages
		inv[13], inv[14] = item("red potion", 1), item("blue potion", 1)
		inv[12].usages = { [0] = { sysIndex = 0, usageDesc = userMods.ToWString("swap"), givenItem = inv[13], givenCount = 1 },
			[1] = { sysIndex = 1, usageDesc = userMods.ToWString("swap"), givenItem = inv[14], givenCount = 5 } }
		E.Bags.BagOnSlotRmb(12)
		ok(F.choice and F.choice.labels[1] == "red potion" and F.choice.labels[2] == "blue potion x5",
			"use: usages with the same text are offered by the item they give, and how many")
		ok(F.choice and F.choice.gifts and F.choice.gifts[1] and F.choice.gifts[1].id == inv[13]
				and F.choice.gifts[2] and F.choice.gifts[2].id == inv[14]
				and F.choice.gifts[2].icon == itemLib.GetItemInfo(inv[14]).icon and F.choice.gifts[2].icon ~= nil,
			"use: each option carries the item it gives and its icon - the view shows it with a tooltip")
		inv[12].usages[1].usageDesc = userMods.ToWString("buy")
		E.Bags.BagOnSlotRmb(12)
		ok(F.choice and F.choice.labels[1] == "swap: red potion" and F.choice.labels[2] == "buy: blue potion x5",
			"use: texts that differ stay in front of the given item")
		inv[12].usages, inv[13], inv[14] = keep, nil, nil
		E.Bags.BagOnSlotRmb(12)
		F.choice.onPick(2)
		ok(#took == 1 and F.ask and F.ask.max == 25 and F.ask.initial == 10,
			"use: then how many - capped by the usage's own stack limit, the suggested amount first")
		F.ask.onOk(7)
		ok(#took == 1 and F.confirm and F.confirm.text == "no way back", "use: then the item's own warning")
		F.confirm.onOk()
		ok(#took == 2 and took[2].id == inv[12] and took[2].n == 7 and took[2].idx == 1,
			"use: and only then the item is used - that many, that usage")
		itemLib.GetUsageInfo = savedUsage
		-- a usable item is used the plain way even when it has usages
		inv[12] = item("potion", 3, { usable = true, actions = true })
		E.Bags.BagOnSlotRmb(12)
		ok(#took == 2 and #used == u0 + 1, "use: a usable item is used the plain way")

		-- boxes that open by the stack
		inv[12] = item("box", 3, { usable = true, count = 9, box = { canUseStack = true } })
		E.Bags.BagOnSlotRmb(12)
		ok(#boxes == 0 and F.ask and F.ask.max == 9 and F.ask.initial == 9, "use: a stack of boxes asks how many to open")
		F.ask.onOk(4)
		ok(#boxes == 1 and boxes[1].id == inv[12] and boxes[1].n == 4 and #used == u0 + 1, "use: ...and opens that many")
		inv[12].count = 1
		E.Bags.BagOnSlotRmb(12)
		ok(#boxes == 1 and #used == u0 + 2, "use: a single box is used the plain way")

		-- an activator waits for the item it activates
		local said = {}
		E.Formatting.ChatSay = function(_, msg) said[#said + 1] = msg end
		inv[12] = item("activator", 3, { usable = true, activator = true })
		inv[13] = item("crafted", 4, { inactive = true })
		inv[14] = item("done", 4, { active = true })
		E.Bags.BagOnSlotRmb(12)
		ok(#activated == 0 and #used == u0 + 2 and said[#said] == Locales.rus.MSG_BAGS_PICK_TARGET,
			"use: an activator waits for its target and says so")
		E.Bags.BagOnSlotLmb(14)
		E.Bags.BagOnSlotLmb(13)
		ok(#activated == 1 and activated[1].target == inv[13] and activated[1].tool == inv[12],
			"use: a refused target is skipped, the next click activates")
		E.Bags.BagOnSlotLmb(13)
		ok(#activated == 1, "use: ...once")
		E.Formatting.ChatSay = savedSay

		-- an item used on a point of the ground
		inv[12] = item("trap", 3, { usable = true, pointed = true })
		E.Bags.BagOnSlotRmb(12)
		ok(#used == u0 + 2 and marks[#marks] == true and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 1,
			"use: an item for a point shows the area mark and waits for the click")
		FIRE("EVENT_AEMARK_POINT_CLICKED", { posX = 1, posY = 2, posZ = 3 })
		ok(#pointUse == 1 and pointUse[1].id == inv[12] and pointUse[1].pos.posY == 2 and marks[#marks] == false
				and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0,
			"use: the clicked point uses the item and takes the mark away")
		E.Bags.BagOnSlotRmb(12)
		FIRE("EVENT_AEMARK_POINT_CLICKED", { posX = 666, posY = 0, posZ = 0 })
		ok(#pointUse == 1 and marks[#marks] == false, "use: a point the item cannot be used on uses nothing")
		E.Bags.BagOnSlotRmb(12)
		E.Bags.BagOnSlotRmb(12)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0 and #pointUse == 1,
			"use: a second right click calls the point off")
		E.Bags.BagOnSlotRmb(12)
		PUMP(15000)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0, "use: the wait for a point ends by itself")
		E.Bags.BagOnSlotRmb(12)
		F.stock.visible = false
		PUMP(100)
		ok(marks[#marks] == false and HANDLERS("EVENT_AEMARK_POINT_CLICKED") == 0, "use: closing the bag calls the point off")
		F.stock.visible = true
		PUMP(100); settle()

		inv[12], inv[13], inv[14] = nil, nil, nil
		itemLib.IsUsable, itemLib.IsPointed, itemLib.IsUseItemAndTakeActions = nil, nil, nil
		itemLib.IsUserChoice, itemLib.GetUsagesItemInfo, itemLib.GetBoxInfo, itemLib.GetActivationInfo = nil, nil, nil, nil
		mission = savedMission
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
	end

	-- 6d) Shift + RMB splits a stack into the nearest empty slot of its section
	do
		local secs = { { first = 0, size = 4 }, { first = 4, size = 4 } }
		ok(E.Bags.BagFirstFree({ [0] = 1, [1] = 1, [4] = 1 }, secs, 0) == 2 and E.Bags.BagFirstFree({ [0] = 1, [1] = 1, [4] = 1 }, secs, 4) == 5
				and E.Bags.BagFirstFree({ [0] = 1, [1] = 1, [2] = 1, [3] = 1 }, secs, 1) == 4
				and E.Bags.BagFirstFree({ [0] = 1, [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1 }, secs, 1) == nil,
			"split: the free slot is the first of the stack's own section, then of another, or none")
		local moves, canMove, said = {}, true, {}
		local savedSay = E.Formatting.ChatSay
		E.Formatting.ChatSay = function(_, msg) said[#said + 1] = msg end
		containerLib.CheckMoveSlotItem = function() return canMove end
		containerLib.MoveSlotItem = function(from, slot, to, toSlot, n)
			moves[#moves + 1] = { from = from, slot = slot, to = to, toSlot = toSlot, n = n }
		end
		E.Bags.BagOnSlotSplit(0); E.Bags.BagOnSlotSplit(7); E.Bags.BagOnSlotSplit(999)
		ok(F.ask == nil, "split: a single item and an empty cell ask nothing")
		E.Bags.BagOnSlotSplit(1)   -- the stack of 20
		ok(F.ask and F.ask.max == 19 and F.ask.initial == 10 and #moves == 0, "split: a stack asks how many - half first, never all")
		F.ask.onOk(6)
		ok(#moves == 1 and moves[1].from == ITEM_CONT_INVENTORY and moves[1].slot == 1 and moves[1].to == ITEM_CONT_INVENTORY
				and moves[1].toSlot == 5 and moves[1].n == 6,
			"split: the part goes to the first empty slot of the section (slot " .. tostring(moves[1] and moves[1].toSlot) .. ")")
		-- the stack moved away while the question stood: nothing is moved
		E.Bags.BagOnSlotSplit(1)
		local late = F.ask.onOk
		local stack = inv[1]
		inv[1] = item("other", 2, { count = 20 })
		late(6)
		inv[1] = stack
		ok(#moves == 1, "split: an answer about a stack that moved away moves nothing")
		canMove = false
		E.Bags.BagOnSlotSplit(1); F.ask.onOk(3)
		ok(#moves == 1, "split: a move the client refuses is not sent")
		canMove = true
		-- a full container: said so
		local savedItems = containerLib.GetItems
		containerLib.GetItems = function()
			local full = {}
			for s = 0, 335 do full[s] = inv[1] end
			return full
		end
		E.Bags.BagOnSlotSplit(1); F.ask.onOk(3)
		ok(#moves == 1 and said[#said] == Locales.rus.MSG_BAGS_NO_ROOM, "split: with no empty slot it says so")
		containerLib.GetItems = savedItems
		containerLib.CheckMoveSlotItem, containerLib.MoveSlotItem = nil, nil
		E.Formatting.ChatSay = savedSay
	end

	-- 6e) the marks of a cell: level, charges, a temporary item's time, curse, a busy slot
	do
		local U = { Locales.rus.BAGS_CD_MIN, Locales.rus.BAGS_CD_HOUR, Locales.rus.BAGS_CD_DAY }
		local function repaint() E.Bags.ApplyBagsSettings(); PUMP(60); settle() end
		local function touch(slot)
			FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = slot, itemId = inv[slot] })
			PUMP(60); settle()
		end
		-- level: on what is worn, from the threshold up, and only when switched on
		inv[2].level = 37
		touch(2)
		ok(F.level[3] and F.level[3].text == "37" and F.level[3].red == false and F.level[4] == nil and F.level[1] == nil,
			"marks: the level shows on equipment only")
		E.Config.profile.bagsItemLevelThreshold = 40
		repaint()
		ok(F.level[3] == nil, "marks: no level under the threshold")
		E.Config.profile.bagsItemLevelThreshold, E.Config.profile.bagsItemLevel = 1, false
		repaint()
		ok(F.level[3] == nil, "marks: no level when switched off")
		E.Config.profile.bagsItemLevel = true
		repaint()
		ok(F.level[3] and F.level[3].text == "37", "marks: the level setting applies to an open window")

		-- charges take the count's place on a single item; a stack keeps its count
		itemLib.GetCountInfo = function(id) return id.charges and { count = id.charges, limit = 5 } or nil end
		inv[3].charges, inv[1].charges = 3, 4
		touch(3); touch(1)
		ok(F.paint[4].count == 3 and F.paint[2].count == 20, "marks: charges show on a single item, a stack shows its count")
		inv[3].charges, inv[1].charges = nil, nil

		-- a temporary item: the time it has left, red, counting down; it outranks the level
		itemLib.GetTemporaryInfo = function(id) return id.temp and { durationMs = 9e6, remainingMs = id.temp } or nil end
		inv[2].temp = 3 * 3600000
		touch(2)
		ok(F.level[3] and F.level[3].text == "3" .. U[2] and F.level[3].red == true,
			"marks: a temporary item shows its time left in red instead of the level (" .. tostring(F.level[3] and F.level[3].text) .. ")")
		PUMP(3600000 + 1000)
		ok(F.level[3] and F.level[3].text == "2" .. U[2], "marks: ...and it counts down")
		inv[2].temp = nil
		touch(2)
		ok(F.level[3] and F.level[3].text == "37" and F.level[3].red == false, "marks: no longer temporary - the level is back")

		-- cursed: a corner, repainted by the curse's own event
		local where = {}
		containerLib.GetItemSlot = function(id) return ITEM_CONT_INVENTORY, where[id] end
		itemLib.IsCursed = function(id) return id.cursed or false end
		where[inv[3]] = 3
		ok(F.mark[4] == false, "marks: an ordinary item has no curse corner")
		inv[3].cursed = true
		FIRE("EVENT_GAME_ITEM_CURSED_CHANGED", { itemId = inv[3] })
		PUMP(60); settle()
		ok(F.mark[4] == true and F.mark[3] == false, "marks: a cursed item gets its corner on EVENT_GAME_ITEM_CURSED_CHANGED")
		inv[3].cursed = nil

		-- a slot the server is busy with is shaded until the server is done
		local busySlot = nil
		containerLib.IsItemSlotEnabled = function(_, slot) return slot ~= busySlot end
		busySlot = 3
		touch(3)
		ok(F.busy[4] == true and F.busy[3] == false, "marks: a slot in a transaction is shaded")
		busySlot = nil
		FIRE("EVENT_ITEM_SERVER_CMD_FINISHED", { itemId = inv[3], isSuccess = true })
		PUMP(60); settle()
		ok(F.busy[4] == false, "marks: EVENT_ITEM_SERVER_CMD_FINISHED lifts the shade")

		-- the daily cooldown counts as a cooldown; "no value at all" is no cooldown
		itemLib.GetStateCooldownMs = function(id) if id.daily then return id.daily end end
		inv[3].daily = 7200000
		touch(3)
		ok(F.cd[4] == "2" .. U[2] and F.cd[3] == nil, "marks: the daily cooldown shows as a cooldown (" .. tostring(F.cd[4]) .. ")")
		inv[3].daily = nil
		touch(3)
		ok(F.cd[4] == nil, "marks: ...and goes with it")

		inv[2].level = nil
		itemLib.GetCountInfo, itemLib.GetTemporaryInfo, itemLib.IsCursed, itemLib.GetStateCooldownMs = nil, nil, nil, nil
		containerLib.GetItemSlot, containerLib.IsItemSlotEnabled = nil, nil
		FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
		PUMP(60); settle()
	end

	-- 6b) cooldowns: the time left sits on the cell and counts down
	do
		local U = { Locales.rus.BAGS_CD_MIN, Locales.rus.BAGS_CD_HOUR, Locales.rus.BAGS_CD_DAY }
		ok(E.Formatting.FormatCooldown(400, U) == "1" and E.Formatting.FormatCooldown(59000, U) == "59"
				and E.Formatting.FormatCooldown(60000, U) == "1" .. U[1] and E.Formatting.FormatCooldown(61000, U) == "2" .. U[1]
				and E.Formatting.FormatCooldown(3600000, U) == "1" .. U[2] and E.Formatting.FormatCooldown(90000000, U) == "2" .. U[3],
			"bags: cooldown text - seconds, then minutes, hours and days rounded up")
		ok(F.cd[4] == nil and (engine.GetCooldown or 0) == 0,
			"bags: an item without a spell has no cooldown and costs no spell read")
		inv[3].spell = { left = 90000 }
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY, duration = 120000, remaining = 90000 })
		ok(F.cd[4] == "2" .. U[1], "bags: a started cooldown shows on the cell (" .. tostring(F.cd[4]) .. ")")
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_DEPOSITE, remaining = 5000 })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 9999,
			slotType = ITEM_CONT_INVENTORY, remaining = 5000 })
		PUMP(31000)
		ok(F.cd[4] == "59", "bags: the time left counts down (" .. tostring(F.cd[4]) .. ")")
		-- a changed cooldown is read anew; an item without a spell takes the event's own time
		inv[3].spell.left = 10000
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_CHANGED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[1], slot = 1,
			slotType = ITEM_CONT_INVENTORY, remaining = 7000 })
		ok(F.cd[4] == "10" and F.cd[2] == "7", "bags: a changed cooldown is re-read, a spell-less item takes the event's time")
		-- closed and opened again: the cooldown is read from the item, not remembered
		inv[3].spell.left = 4000
		F.stock.visible = false
		PUMP(100)
		F.stock.visible = true
		PUMP(100); settle()
		ok(F.cd[4] == "4" and F.cd[2] == nil, "bags: a reopened bag reads the cooldowns anew (" .. tostring(F.cd[4]) .. ")")
		inv[3].spell = nil
		PUMP(5000)
		local n = stat.cdTicks
		ok(F.cd[4] == nil and n > 0, "bags: a cooldown that ran out leaves the cell")
		PUMP(5000)
		ok(stat.cdTicks == n, "bags: with no cooldown left the ticker stops (" .. (stat.cdTicks - n) .. " ticks)")
		inv[3].spell = { left = 60000 }
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_STARTED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		FIRE("EVENT_CONTAINER_ITEM_EFFECT", { effect = EFFECT_TYPE_COOLDOWN_FINISHED, itemId = inv[3], slot = 3,
			slotType = ITEM_CONT_INVENTORY })
		ok(F.cd[4] == nil, "bags: a finished cooldown clears the cell at once")
		inv[3].spell = nil
	end

	-- 7) search dims what does not match, in cp1251 across case
	E.Bags.BagSetSearch("\237\238\230") -- "нож"
	ok(F.dim[1] == false and F.dim[2] == true and F.dim[3] == true and F.dim[101] == true
			and F.dim[8] == false,
		"bags: search dims the cells that do not match and leaves empty ones alone")
	local i0 = engine.GetItemInfo
	E.Bags.BagSetSearch("\237\238")
	ok(engine.GetItemInfo == i0 and F.dim[1] == false, "bags: the next keystroke reads no item again")
	-- a slot repainted under a query is matched too
	inv[8] = item(KNIFE .. " 2", 2)
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 8, itemId = inv[8], isNewItem = false })
	inv[9] = item("bread", 2)
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 9, itemId = inv[9], isNewItem = false })
	PUMP(60); settle()
	ok(F.dim[9] == false and F.dim[10] == true, "bags: an item arriving under a query is matched on paint")
	E.Bags.BagSetSearch("")
	ok(F.dim[2] == false and F.dim[10] == false, "bags: an empty query dims nothing")

	-- 8) sort: one arrange per section out of order, trimmed
	for slot = 100, 149 do inv[slot] = nil end
	inv[90] = nil
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	for j = 0, 77 do inv[84 + j] = item("p" .. j, 6) end                      -- pocket 0: in order
	for j = 0, 77 do inv[84 + j].name = string.format("p%02d", j) end
	inv[168 + 3], inv[168 + 1] = item("zz", 1), item("aa", 6)                 -- pocket 1: two, with holes
	local sent = E.Bags.BagSort()
	local function len(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
	-- the client drops an arrange that follows another too soon: one per 2.5 s
	ok(sent == 1 and #arranged == 1 and arranged[1].pocket == -1,
		"bags: a sort click sends one arrange, not all of them (" .. #arranged .. ")")
	FIRE("EVENT_CONTAINER_CHANGED", { slotType = ITEM_CONT_INVENTORY })
	PUMP(2000); PUMP(1)
	ok(#arranged == 1, "bags: the next section waits out the gap, answer or not (" .. #arranged .. ")")
	PUMP(600); PUMP(1)
	ok(#arranged == 2 and arranged[2].pocket == 1
			and arranged[1].cont == ITEM_CONT_INVENTORY and arranged[1].compact == true,
		"bags: after the gap the next section that is out of order goes (" .. #arranged .. ")")
	PUMP(2600); PUMP(1)
	ok(#arranged == 2, "bags: every section is tried once per click (" .. #arranged .. ")")
	-- a click right after an arrange went out: its first list waits too
	E.Bags.BagSort()
	PUMP(2600); PUMP(1)               -- base at once (the last one is 2.6 s old), pocket 1 after the gap
	local n1 = #arranged
	E.Bags.BagSort()
	ok(n1 == 4 and #arranged == 4, "bags: a click too soon after an arrange sends nothing yet (" .. #arranged .. ")")
	PUMP(2600); PUMP(1)
	ok(#arranged == 5 and arranged[5].pocket == -1,
		"bags: ... and sends it when the gap is over (" .. #arranged .. ")")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	arranged = { arranged[1], arranged[2] }
	ok(len(arranged[1].moves) <= 10 and arranged[1].moves[10] == nil
			and len(arranged[2].moves) == 4 and arranged[2].moves[0] == 1 and arranged[2].moves[1] == 3,
		"bags: the move lists stop at the last slot that moves (" .. len(arranged[1].moves) .. ", "
			.. len(arranged[2].moves) .. ")")
	E.Config.profile.bagsSortCompact = false
	arranged = {}
	inv[171], inv[169] = nil, nil
	inv[168], inv[169] = item("aa", 6), item("zz", 1)
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 6, { level = 20 - slot }) end
	ok(E.Bags.BagSort() == 0 and #arranged == 0, "bags: a sorted inventory sends nothing")
	E.Config.profile.bagsSortCompact = true

	-- 8a) a button per section: only that section goes; the top one is the base bag's
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	inv[168], inv[169], inv[170] = item("zz", 1), item("aa", 6), nil          -- pocket 1: out of order
	inv[84], inv[85] = inv[85], inv[84]                                       -- pocket 0: out of order
	ok(F.headers and F.headers[1] and F.headers[1].sec == 2 and F.headers[2] and F.headers[2].sec == 3
			and F.headers[1].width == E.Config.profile.bagsWidth,
		"bags: a pocket's title says which section it is and how wide the window is (its sort button)")
	ok(E.Bags.BagSortSection(3) == 1 and #arranged == 1 and arranged[1].pocket == 1,
		"bags: a section's button sorts that section")
	ok(E.Bags.BagSortSection(2) == 1 and E.Bags.BagSortSection(2) == 1 and #arranged == 1,
		"bags: another section clicked meanwhile waits its turn")
	PUMP(2600); PUMP(1)
	ok(#arranged == 2 and arranged[2].pocket == 0, "bags: ... and goes after the gap, once")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 2, "bags: a section's button leaves the other sections alone (" .. #arranged .. ")")
	arranged = {}
	ok(E.Bags.BagSortTop() == 1 and #arranged == 1 and arranged[1].pocket == -1, "bags: the top button sorts the base bag")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 1, "bags: ... and nothing else while the pockets have buttons of their own")
	for slot = 0, 9 do inv[slot] = item("c" .. slot, 1 + slot % 5) end
	inv[168], inv[169] = item("zz", 1), item("aa", 6)
	inv[84], inv[85] = inv[85], inv[84]                                       -- pocket 0: in order again
	E.Config.profile.bagsSplit = false
	arranged = {}
	E.Bags.BagSortTop()
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)
	ok(#arranged == 2 and arranged[1].pocket == -1 and arranged[2].pocket == 1,
		"bags: with the pockets in one grid the top button sorts everything (" .. #arranged .. ")")
	E.Config.profile.bagsSplit = true
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 6, { level = 20 - slot }) end
	inv[168], inv[169] = item("aa", 6), item("zz", 1)

	-- 9) the stock bag closes: ours hides, lets go of its events, paints nothing more
	E.Bags.BagSetSearch("x")
	E.Config.profile.bagsClearSearchOnClose = true
	F.stock.visible = false
	PUMP(100)
	p0 = F.n.paint
	FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY, slot = 1, itemId = inv[1] })
	FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 1, itemId = inv[1], isNewItem = false })
	PUMP(60); settle()
	ok(not E.Bags.BagsIsShown() and F.shown == false and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0
			and HANDLERS("EVENT_AVATAR_MONEY_CHANGED") == 0 and F.n.paint == p0,
		"bags: closed again - hidden, visible-only events dropped, no paints")
	ok(F.searchText == "", "bags: bagsClearSearchOnClose empties the search box on close")

	-- 10) reopen: one more full paint, no cell moved
	local pl0, fu0 = F.n.place, stat.fulls
	F.paintN = {}
	F.stock.visible = true
	PUMP(100); settle()
	ok(oncePerCell() and stat.fulls == fu0 + 1 and F.n.place == pl0 and F.dim[1] == false,
		"bags: reopening repaints every cell once and places none")

	-- a setting that changes the grid re-lays an open window out
	E.Config.profile.bagsSlotSize = 30
	E.Bags.ApplyBagsSettings(); settle()
	ok(F.placed[1].size == 30 and F.n.place == pl0 + 336, "bags: a new slot size re-places the cells")
	pl0, p0 = F.n.place, F.n.paint
	E.Bags.ApplyBagsSettings(); settle()
	ok(F.n.place == pl0 and F.n.paint == p0, "bags: applying unchanged settings touches nothing")

	-- 11) the kill switch: stock window back exactly, poll and handlers gone
	E.Config.profile.bagsEnabled = false
	E.Bags.ApplyBagsSettings()
	local sv = F.n.stockVisible
	PUMP(100); PUMP(100); PUMP(100)
	ok(F.stock.posX == 120 and F.stock.highPosX == 30 and F.stock.posY == 40 and F.stock.highPosY == 50,
		"bags: switching off puts the stock window back where it stood")
	ok(F.n.stockVisible == sv and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0
			and HANDLERS("EVENT_CONTAINER_ITEM_REMOVED") == 0 and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0
			and F.shown == false and F.dnd == false and not E.Bags.BagsIsShown(),
		"bags: switching off stops the poll and drops every handler")
	-- the stock-shape mode's sort button: our sort, with no window of ours
	PUMP(2600); PUMP(1)
	arranged = {}
	for slot = 0, 9 do inv[slot] = item("b" .. slot, 1 + slot % 5) end       -- base: scrambled
	ok(E.Bags.BagSortSection(1) == 0 and #arranged == 0, "bags: with the window off its own sort buttons do nothing")
	ok(E.Bags.BagSortSection(1, true) == 1 and #arranged == 1 and arranged[1].pocket == -1 and arranged[1].cont == ITEM_CONT_INVENTORY,
		"bags: ... and the sort asked by the stock-shape mode goes through")
	PUMP(2600); PUMP(1); PUMP(2600); PUMP(1)

	-- the addon unloading does the same
	E.Config.profile.bagsEnabled = true
	E.Bags.ApplyBagsSettings()
	ok(F.stock.posX == -5000, "bags: on again - parked again")
	E.Bags.BagsShutdown()
	sv = F.n.stockVisible
	PUMP(100); PUMP(100)
	ok(F.stock.posX == 120 and F.n.stockVisible == sv and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0,
		"bags: the unload finaliser restores the stock window and stops the poll")

	-- 12) cells come in chunks: a first opening still paints each cell once
	newOps(64)
	E.Config.profile.bagsSlotSize = 34
	E.Bags.ApplyBagsSettings()
	F.stock.visible = true
	PUMP(100)
	ok(F.cells == 64 and F.n.paint == 64 and F.shown == true,
		"bags: the first flush of a fresh window paints the first chunk of cells (" .. tostring(F.n.paint) .. ")")
	settle()
	ok(oncePerCell() and F.cells == 336, "bags: the rest follows, each cell once")
	-- a backend that cannot make cells does not spin the flush forever
	newOps(0)
	E.Bags.BagsShutdown(); E.Bags.ApplyBagsSettings()
	F.stock.visible = true
	PUMP(100)
	local fl = stat.flushes
	settle()
	ok(stat.flushes <= fl + 1 and (F.n.paint or 0) == 0, "bags: no cells - the flush gives up")
	E.Bags.BagsShutdown()

	-- /mui bags flips the switch and applies it; status prints the counters
	do
		local savedSave = E.Config.SaveSettings
		local saves = 0
		E.Config.SaveSettings = function() saves = saves + 1 end
		newOps()
		E.Config.profile.bagsEnabled = false
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags") })
		ok(E.Config.profile.bagsEnabled == true and saves == 1 and F.stock.posX == -5000
				and CHAT_TAIL().msg == "[MUI] " .. Locales.rus.MSG_BAGS_ON,
			"bags: /mui bags switches the window on, saves and says so")
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags status") })
		ok(E.Config.profile.bagsEnabled == true and saves == 1 and CHAT_TAIL().msg:find("[bags] on=true", 1, true) ~= nil,
			"bags: /mui bags status only reports (" .. CHAT_TAIL().msg .. ")")
		FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui bags") })
		ok(E.Config.profile.bagsEnabled == false and F.stock.posX == 120 and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 0,
			"bags: /mui bags again switches it off and frees the stock window")
		E.Config.SaveSettings = savedSave
	end

	-- The bank: the same controller over ITEM_CONT_DEPOSITE and its own backend
	do
		local bankInv, bankOpen, closedReads = {}, false, 0
		for slot = 0, 9 do bankInv[slot] = item("ore" .. slot, (slot % 5) + 1) end
		bankInv[179] = item(KNIFE, 5)
		local savedContainer = containerLib
		local function of(cont)
			if cont == ITEM_CONT_DEPOSITE then
				if not bankOpen then closedReads = closedReads + 1 end
				return bankInv, 180
			end
			return inv, 336
		end
		containerLib = {
			IsOpen = function(cont) return cont == ITEM_CONT_DEPOSITE and bankOpen end,
			GetItem = function(cont, slot) return (of(cont))[slot] end,
			GetItems = function(cont)
				local out = {}
				for k, v in pairs((of(cont))) do out[k] = v end
				return out
			end,
			GetSize = function(cont) return select(2, of(cont)) end,
		}
		local B = { n = {}, cells = 0, paint = {}, dim = {}, stock = { visible = false, parked = false } }
		local function cnt(k) B.n[k] = (B.n[k] or 0) + 1 end
		E.Bags.bankOps = {
			stockVisible = function() return B.stock.visible end,
			stockHide = function() B.stock.parked = true end,
			stockRestore = function() B.stock.parked = false end,
			show = function(on) B.shown = on end,
			setSize = function(w, h) B.w, B.h = w, h end,
			setHeaders = function(list) B.headers = list end,
			setCount = function(n) B.count = n end,
			setColors = function() end,
			ensureSlots = function(n) if n > B.cells then B.cells = n end; return B.cells end,
			placeSlot = function(i, x, y, size) cnt("place"); B.first = B.first or { i = i, x = x, y = y, size = size } end,
			paintSlot = function(i, id, _, _, color) cnt("paint"); B.paint[i] = { id = id, color = color } end,
			setDim = function(i, on) B.dim[i] = on end,
			setGlow = function(i, on) if on then cnt("glow") end end,
			setDnd = function(on) B.dnd = on end,
			setCooldown = function(i, text) B.cd = B.cd or {}; B.cd[i] = text end,
			setLevel = function() end, setMark = function() end, setBusy = function() end,
			setMoney = function() cnt("money") end,
			tooltip = function(i, id) B.tip = id and { i = i, id = id } or nil end,
			setSearchText = function() end,
		}
		local bstat = E.Bags.BankStat()
		newOps()
		arranged = {}
		E.Config.profile.bagsEnabled, E.Config.profile.bankEnabled = true, true
		E.Config.profile.bagsClearSearchOnClose = false
		E.Bags.ApplyBagsSettings()
		ok(B.dnd == true and B.stock.parked == true and F.dnd == true,
			"bank: switched on with the bags - its cells take DnD, the stock window is parked")

		-- the stock window is up but the container is not open yet: nothing is read
		B.stock.visible = true
		PUMP(100); settle()
		ok(not E.Bags.BankIsShown() and closedReads == 0 and (B.n.paint or 0) == 0,
			"bank: a closed bank is never read (reads " .. closedReads .. ")")

		bankOpen = true
		PUMP(100); settle()
		ok(E.Bags.BankIsShown() and B.shown == true and B.n.paint == 180 and B.count == 180 and bstat.fulls == 1
				and not E.Bags.BagsIsShown(),
			"bank: the window mirrors the open stock bank, each of the 180 cells painted once (paints "
				.. tostring(B.n.paint) .. ")")
		ok(B.w == E.Config.profile.bankWidth and #B.headers == 0 and B.first.y == 30 + 6
				and B.first.size == E.Config.profile.bankSlotSize
				and B.h == 30 + 6 + 9 * (E.Config.profile.bankSlotSize + E.Config.profile.bankSpacing) - E.Config.profile.bankSpacing + 6,
			"bank: one untitled grid of bankWidth, no footer (h " .. tostring(B.h) .. ")")
		ok(B.paint[180].id == bankInv[179] and B.paint[180].color == E.Colors.PALETTE_ITEM_QUALITY.Rare
				and B.paint[11].id == nil and (B.n.glow or 0) == 0 and (B.n.money or 0) == 0,
			"bank: items and rims as in the bag, no new-item marks, no money")

		-- events go to the window whose container they name
		local bp, fp = B.n.paint, F.n.paint or 0
		bankInv[3] = item("gem", 6)
		FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_DEPOSITE, slot = 3, itemId = bankInv[3] })
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_INVENTORY, slot = 3, itemId = inv[3], isNewItem = true })
		FIRE("EVENT_CONTAINER_ITEM_ADDED", { slotType = ITEM_CONT_DEPOSITE, slot = 3, itemId = bankInv[3], isNewItem = true })
		PUMP(60); settle()
		ok(B.n.paint == bp + 1 and B.paint[4].id == bankInv[3] and (F.n.paint or 0) == fp and (B.n.glow or 0) == 0,
			"bank: a bank event repaints one bank cell, a bag event none of them")

		-- hover shows the tooltip of the bank's item; the search of the bag window dims the bank
		E.Bags.BankOnSlotHover(179, true)
		ok(B.tip and B.tip.i == 180 and B.tip.id == bankInv[179], "bank: hover shows the bank item's tooltip")
		E.Bags.BankOnSlotHover(179, false)
		E.Bags.BagSetSearch(KNIFE)
		ok(B.tip == nil and B.dim[180] == false and B.dim[1] == true, "bank: the search dims the bank's cells too")
		E.Bags.BagSetSearch("")
		ok(B.dim[1] == false, "bank: an empty search lights them again")

		-- an item waiting in the bag is used on a bank cell's item by either click
		do
			local onBank = {}
			av("UseItemOnItemAndTakeActions", function(src, target) onBank[#onBank + 1] = { src = src, target = target } end)
			inv[8] = item("rune", 3, { usable = true, useOn = true })
			F.stock.visible = true
			PUMP(100); settle()
			E.Bags.BankOnSlotClick(179)
			E.Bags.BagOnSlotRmb(8)
			E.Bags.BankOnSlotClick(179)
			ok(#onBank == 1 and onBank[1].src == inv[8] and onBank[1].target == bankInv[179],
				"bank: a click on a bank cell is the target of an item waiting in the bag (" .. #onBank .. ")")
			inv[8] = nil
			F.stock.visible = false
			PUMP(100); settle()
		end

		-- sort: one arrange for the bank, shorter than the container; the bag's waits out the gap
		ok(E.Bags.BankSort() == 1 and #arranged == 1 and arranged[1].cont == ITEM_CONT_DEPOSITE
				and arranged[1].pocket == -1 and arranged[1].moves[179] == nil and bstat.arranges == 1,
			"bank: the sort button arranges the bank, the list shorter than the container")
		inv[5] = item("late", 6)
		ok(E.Bags.BagSort() == 1 and #arranged == 1, "bank: a bag sort right after waits out the bank's arrange")
		PUMP(2500); settle()
		-- which of the two waiting timers fires first is not ours to say: the
		-- bank's second pass may take this gap, then the bag's goes after the next
		if arranged[2] and arranged[2].cont ~= ITEM_CONT_INVENTORY then PUMP(2500); settle() end
		local bagWent = false
		for k = 2, #arranged do if arranged[k].cont == ITEM_CONT_INVENTORY then bagWent = true end end
		ok(#arranged >= 2 and bagWent, "bank: ...and goes after the gap (" .. #arranged .. ")")
		PUMP(12000); settle()

		-- the bank closes: its own event hides the window before the next poll reads it
		bankOpen, closedReads = false, 0
		FIRE("EVENT_DEPOSITE_BOX_CHANGED", {})
		ok(not E.Bags.BankIsShown() and B.shown == false, "bank: EVENT_DEPOSITE_BOX_CHANGED on a closed bank hides the window")
		B.stock.visible = false
		PUMP(300); settle()
		local nArr = #arranged
		local sorting = E.Bags.BankSort()
		PUMP(3000); settle()
		ok(closedReads == 0 and #arranged == nArr,
			"bank: closed - nothing reads it, the sort sends nothing (reads " .. closedReads
				.. ", arranges " .. (#arranged - nArr) .. ", answer " .. tostring(sorting) .. ")")

		-- bankEnabled off: the stock bank comes back, the bag window stays ours
		B.stock.visible, bankOpen = true, true
		PUMP(100); settle()
		E.Config.profile.bankEnabled = false
		E.Bags.ApplyBagsSettings()
		ok(not E.Bags.BankIsShown() and B.shown == false and B.stock.parked == false and B.dnd == false
				and F.dnd == true and HANDLERS("EVENT_CONTAINER_ITEM_ADDED") == 1,
			"bank: bankEnabled off frees the stock bank and leaves the bag window on")
		PUMP(300); settle()
		ok(B.stock.parked == false and not E.Bags.BankIsShown(), "bank: switched off - the poll leaves the stock bank alone")

		-- back on, then the whole module off: both stock windows are freed
		E.Config.profile.bankEnabled = true
		E.Bags.ApplyBagsSettings()
		PUMP(100); settle()
		ok(E.Bags.BankIsShown() and B.stock.parked == true, "bank: bankEnabled on again takes the bank back")
		E.Bags.BagsShutdown()
		ok(not E.Bags.BankIsShown() and B.stock.parked == false and B.dnd == false
				and HANDLERS("EVENT_DEPOSITE_BOX_CHANGED") == 0 and HANDLERS("EVENT_CONTAINER_ITEM_CHANGED") == 0,
			"bank: shutting the module down frees the stock bank and drops every handler")
		E.Bags.bankOps = false
		containerLib = savedContainer
	end

	-- The overflow bag: a strip of the bag window, there while it holds something
	do
		ITEM_CONT_INVENTORY_OVERFLOW = 9
		local overInv, moved, canMove = {}, {}, true
		local savedContainer = containerLib
		local function of(cont)
			if cont == ITEM_CONT_INVENTORY_OVERFLOW then
				local n = 0
				for slot in pairs(overInv) do if slot + 1 > n then n = slot + 1 end end
				return overInv, n
			end
			return inv, 336
		end
		containerLib = {
			IsOpen = function() return true end,
			GetItem = function(cont, slot)
				local items, n = of(cont)
				if slot >= n then error("slot " .. slot .. " of container " .. cont .. " is gone") end
				return items[slot]
			end,
			GetItems = function(cont)
				local out = {}
				for k, v in pairs((of(cont))) do out[k] = v end
				return out
			end,
			GetSize = function(cont) return select(2, of(cont)) end,
			CheckMoveSlotItem = function() return canMove end,
			MoveSlotItem = function(from, slot, to, toSlot) moved[#moved + 1] = { from = from, slot = slot, to = to, toSlot = toSlot } end,
		}
		local O = { n = {}, cells = 0, paint = {}, placed = {} }
		E.Bags.overOps = {
			stockVisible = function() return false end,
			stockHide = function() end, stockRestore = function() end,
			show = function(on) O.shown = on end,
			setSize = function(w, h) O.w, O.h = w, h end,
			setOrigin = function(x, y) O.x, O.y = x, y end,
			setHeaders = function(list) O.headers = list end,
			setCount = function(n) O.count = n end,
			setColors = function() end,
			ensureSlots = function(n) if n > O.cells then O.cells = n end; return O.cells end,
			placeSlot = function(i, x, y, size) O.placed[i] = { x = x, y = y, size = size } end,
			paintSlot = function(i, id) O.n.paint = (O.n.paint or 0) + 1; O.paint[i] = id or false end,
			setDim = function() end, setGlow = function() end, setCooldown = function() end,
			setLevel = function() end, setMark = function() end, setBusy = function() end,
			setDnd = function(on) O.dnd = on end,
			setMoney = function() end,
			tooltip = function(i, id) O.tip = id and { i = i, id = id } or nil end,
			setSearchText = function() end,
		}
		newOps()
		E.Config.profile.bagsEnabled, E.Config.profile.bankEnabled = true, false
		E.Bags.ApplyBagsSettings()
		F.stock.visible = true
		PUMP(100); settle()
		local plainH = F.h
		ok(E.Bags.BagsIsShown() and not E.Bags.BagsOverflowIsShown() and O.dnd == true and not O.shown,
			"overflow: an empty overflow bag shows no strip")

		-- two items do not fit: the strip comes, under the grid, and the window grows by it
		overInv[0], overInv[1] = item("spare", 3), item("extra", 2)
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_ADDED", { slot = 1 })
		settle()
		local strip = 6 + 16 + E.Config.profile.bagsSlotSize + 6   -- pad, title, one row, pad
		ok(E.Bags.BagsOverflowIsShown() and O.shown == true and O.count == 2 and O.h == strip and F.h == plainH + strip
				and O.y == plainH - 24 and O.w == E.Config.profile.bagsWidth,
			"overflow: the strip appears under the grid and the bag window grows by it (strip " .. tostring(O.h)
				.. ", window +" .. tostring(F.h - plainH) .. ")")
		ok(O.paint[1] == overInv[0] and O.paint[2] == overInv[1] and #O.headers == 1
				and O.headers[1].title.ws == Locales.rus.BAGS_OVERFLOW and O.placed[1].y == 6 + 16,
			"overflow: its items sit under the strip's title")

		-- hover, and a right click sends the item to the bag
		E.Bags.OverOnSlotHover(1, true)
		ok(O.tip and O.tip.id == overInv[1], "overflow: hover shows the item's tooltip")
		E.Bags.OverOnSlotClick(1, false)
		ok(#moved == 0, "overflow: a left click moves nothing")
		E.Bags.OverOnSlotClick(1, true)
		ok(#moved == 1 and moved[1].from == ITEM_CONT_INVENTORY_OVERFLOW and moved[1].slot == 1
				and moved[1].to == ITEM_CONT_INVENTORY and moved[1].toSlot == nil,
			"overflow: a right click moves the item to the bag, the client picks the slot")
		canMove = false
		E.Bags.OverOnSlotClick(0, true)
		ok(#moved == 1, "overflow: an item that cannot move stays")

		-- a slot goes: the rest shifts, nothing reads the slot that is gone
		overInv[0], overInv[1] = overInv[1], nil
		-- ...even before the strip hears of it: a late event names the old slot
		FIRE("EVENT_CONTAINER_ITEM_CHANGED", { slotType = ITEM_CONT_INVENTORY_OVERFLOW, slot = 1 })
		PUMP(60); settle()
		E.Bags.OverOnSlotHover(1, true)
		ok(O.tip == nil and O.paint[2] == false, "overflow: a slot that is gone paints empty and has no tooltip")
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_REMOVED", { slot = 1 })
		PUMP(60); settle()
		E.Bags.OverOnSlotHover(1, true)
		E.Bags.OverOnSlotClick(1, true)
		ok(E.Bags.BagsOverflowIsShown() and O.count == 1 and O.paint[1] == overInv[0] and O.tip == nil and #moved == 1,
			"overflow: a removed slot shifts the rest and the gone slot is never read")

		-- empty again: the strip goes and the window shrinks back
		overInv[0] = nil
		FIRE("EVENT_INVENTORY_OVERFLOW_CHANGED", {})
		settle()
		ok(not E.Bags.BagsOverflowIsShown() and O.shown == false and F.h == plainH,
			"overflow: emptied - the strip goes and the window is its own height again")

		-- the strip follows the bag: closed with it, back with it
		overInv[0] = item("spare", 3)
		FIRE("EVENT_INVENTORY_OVERFLOW_SLOT_ADDED", { slot = 0 })
		settle()
		F.stock.visible = false
		PUMP(100); settle()
		ok(not E.Bags.BagsOverflowIsShown() and O.shown == false and HANDLERS("EVENT_INVENTORY_OVERFLOW_CHANGED") == 0,
			"overflow: the strip closes with the bag, the visible-only events are dropped")
		F.stock.visible = true
		PUMP(100); settle()
		ok(E.Bags.BagsOverflowIsShown() and F.h == plainH + strip, "overflow: a reopened bag shows what still does not fit")
		E.Bags.BagsShutdown()
		ok(not E.Bags.BagsOverflowIsShown() and O.dnd == false, "overflow: shutting the module down takes the strip with it")
		E.Bags.overOps = false
		containerLib = savedContainer
		ITEM_CONT_INVENTORY_OVERFLOW = nil
	end

	E.Bags.bagOps = false
	spellLib = savedSpellLib
	E.Config.profile, itemLib = savedSettings, savedItemLib
	for name, fn in pairs(savedAvatar) do avatar[name] = fn or nil end
end
