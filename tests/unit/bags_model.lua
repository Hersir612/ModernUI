local ok = ...

------------------------------------------------------- BagsModel (bags and bank)
do
	-- Layout: columns from the width, ElvUI's formula
	local secs = { { first = 0, size = 10 }, { first = 10, size = 5, title = "P" } }
	local L1 = E.Bags.BagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 4 })
	ok(L1.cols == 4 and #L1.cells == 15, "bags: 4 columns of 22 fit 110-2*4 (" .. L1.cols .. ")")
	-- without split the pocket flows on in the same row
	ok(L1.cells[11].slot == 10 and L1.cells[11].x == 4 + 2 * 22 and L1.cells[11].y == 4 + 2 * 22,
		"bags: no split - slot 10 continues row 3 col 3")
	ok(L1.height == 4 + 3 * 22 + 20 + 4, "bags: height = rows * step - spacing + pads (" .. L1.height .. ")")
	local L2 = E.Bags.BagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 4,
		split = true, splitSpacing = 5, headerH = 12 })
	ok(L2.cells[11].x == 4 and L2.cells[11].y == 4 + 3 * 22 + 5 + 12,
		"bags: split - pocket starts a new row below its header (" .. L2.cells[11].y .. ")")
	ok(#L2.headers == 1 and L2.headers[1].sec == 2 and L2.headers[1].y == 4 + 3 * 22 + 5,
		"bags: split - one header, for the titled section")
	local L3 = E.Bags.BagLayout(secs, { width = 110, size = 20, spacing = 2, pad = 0, reverse = true })
	ok(L3.cells[1].slot == 14 and L3.cells[15].slot == 0, "bags: reverse fills from the last slot")
	ok(E.Bags.BagLayout({ { first = 0, size = 3 } }, { width = 5, size = 20 }).cols == 1,
		"bags: a narrow window still has one column")

	-- Sort: the comparator's keys in order, and strictness
	local function F(t) return t end
	local emptySlot = { empty = true }
	local rare = F{ res = 1, count = 1, rank = 5, cat = "b", level = 1, price = 1 }
	local junk = F{ res = 2, count = 1, rank = 1, cat = "a", level = 9, price = 9 }
	local potFull = F{ res = 3, count = 10, rank = 3, cat = "c", level = 1, price = 1 }
	local potPart = F{ res = 3, count = 4, rank = 3, cat = "c", level = 1, price = 1 }
	local m = E.Bags.BagBuildMoves({ [0] = emptySlot, [1] = junk, [2] = potPart, [3] = rare, [4] = potFull }, 5)
	ok(m and m[0] == 3 and m[1] == 4 and m[2] == 2 and m[3] == 1 and m[4] == 0,
		"bags: sort = quality down, full stack first, empty last")
	ok(E.Bags.BagBuildMoves({ [0] = rare, [1] = junk, [2] = emptySlot }, 3) == nil,
		"bags: an ordered section sends no move list")
	-- the tail that stays put is cut off: the client refuses a list as long as
	-- the whole 84-slot bag ("Invalid Moves size", Allods Lua API errata)
	do
		local function item(rank) return { res = 100 + rank, count = 1, rank = rank, cat = "c", level = 1, price = 1 } end
		-- 78 items in slots 0..77 in rising quality (so every one moves), 6 empty at the tail
		local bag = {}
		for i = 0, 77 do bag[i] = item(i + 1) end
		local mv, len = E.Bags.BagBuildMoves(bag, 84)
		local perm, seen = mv ~= nil and len == 78, {}
		for to = 0, (len or 0) - 1 do
			local from = mv[to]
			if from == nil or from < 0 or from >= len or seen[from] then perm = false else seen[from] = true end
		end
		ok(perm and mv[0] == 77 and mv[77] == 0 and mv[78] == nil and mv[83] == nil,
			"bags: 78 items in 84 slots - the list is a permutation of the first 78 (len " .. tostring(len) .. ")")
		-- a hole at slot 5, items up to slot 78: the hole travels to 78, 79..83 stay
		local holed = {}
		for i = 0, 78 do if i ~= 5 then holed[i] = item(100 - i) end end
		local mv2, len2 = E.Bags.BagBuildMoves(holed, 84)
		ok(mv2 and len2 == 79 and mv2[78] == 5 and mv2[5] == 6 and mv2[79] == nil,
			"bags: a hole inside moves to the first free tail slot, the rest of the tail is cut (len "
				.. tostring(len2) .. ")")
		-- sorted already, empties at the tail: nothing to send
		local sorted = {}
		for i = 0, 77 do sorted[i] = item(100 - i) end
		ok(E.Bags.BagBuildMoves(sorted, 84) == nil, "bags: a sorted bag with an empty tail sends nothing")
		-- ascending: the same items the other way round, the empty slots still last
		local asc, ascLen = E.Bags.BagBuildMoves(sorted, 84, false, nil, true)
		local desc = E.Bags.BagBuildMoves(bag, 84)
		local items = 0
		for i = 0, 83 do if sorted[i] then items = items + 1 end end
		ok(asc and ascLen == items and asc[0] == items - 1 and asc[items - 1] == 0 and desc ~= nil,
			"bags: an ascending sort turns the items round and leaves the empty slots at the end (" .. tostring(ascLen) .. "/" .. items .. ")")
		-- one swap near the front of a full section: two entries, not 84
		local full = {}
		for i = 0, 83 do full[i] = item(100 - i) end
		full[0], full[1] = full[1], full[0]
		local mv3, len3 = E.Bags.BagBuildMoves(full, 84)
		ok(mv3 and len3 == 2 and mv3[0] == 1 and mv3[1] == 0 and mv3[2] == nil,
			"bags: a swap of the first two slots is a list of two (len " .. tostring(len3) .. ")")
	end
	-- the client refuses a list as long as the section: with a cap of n - 1 the
	-- last slot is left alone and the rest is sorted among itself
	do
		local function item(rank) return { res = 100 + rank, count = 1, rank = rank, cat = "c", level = 1, price = 1 } end
		local full = {}
		for i = 0, 83 do full[i] = item(i + 1) end       -- rising: every slot moves
		local _, lenAll = E.Bags.BagBuildMoves(full, 84)
		local mv, len = E.Bags.BagBuildMoves(full, 84, false, 83)
		ok(lenAll == 84 and mv and len == 83 and mv[0] == 82 and mv[82] == 0 and mv[83] == nil,
			"bags: a capped list leaves the last slot out (len " .. tostring(len) .. ")")
	end
	local inv = E.Bags.BagBuildMoves({ [0] = rare, [1] = junk, [2] = emptySlot }, 3, true)
	ok(inv and inv[0] == 2 and inv[2] == 0, "bags: inverted packs the items at the end")
	local sameA = F{ res = 7, count = 1, rank = 2, cat = "x", level = 5, price = 3, name = "b" }
	local sameB = F{ res = 8, count = 1, rank = 2, cat = "x", level = 5, price = 3, name = "a" }
	local byName = E.Bags.BagBuildMoves({ [0] = sameA, [1] = sameB }, 2)
	ok(byName and byName[0] == 1, "bags: equal keys fall back to the name")
	local byDress = E.Bags.BagBuildMoves({
		[0] = F{ res = 9, count = 1, rank = 2, cat = "x", dress = 5, level = 1, price = 1 },
		[1] = F{ res = 10, count = 1, rank = 2, cat = "x", dress = 2, level = 1, price = 1 },
	}, 2)
	ok(byDress and byDress[0] == 1, "bags: equipment slot orders within a category")
	-- strict weak order over random entries: sort never raises, and a < b
	-- excludes b < a
	math.randomseed(7)
	local strict = true
	for _ = 1, 50 do
		local list = {}
		for i = 1, 12 do
			if math.random() < 0.2 then list[i] = { empty = true, idx = i }
			else
				list[i] = { res = math.random(4), count = math.random(3), rank = math.random(3),
					cat = ("ab"):sub(math.random(2), math.random(2)), level = math.random(2),
					price = math.random(2), idx = i }
			end
		end
		for i = 1, 12 do for j = 1, 12 do
			if E.Bags.BagCompare(list[i], list[j]) and E.Bags.BagCompare(list[j], list[i]) then strict = false end
		end end
		table.sort(list, E.Bags.BagCompare)
	end
	ok(strict, "bags: the comparator is a strict order")

	-- Quality ranks come from the engine constants, not their numbers
	ITEM_QUALITY_JUNK, ITEM_QUALITY_GOODS, ITEM_QUALITY_COMMON = 30, 20, 10
	ITEM_QUALITY_UNCOMMON, ITEM_QUALITY_RARE, ITEM_QUALITY_EPIC = 5, 4, 3
	ITEM_QUALITY_LEGENDARY, ITEM_QUALITY_RELIC, ITEM_QUALITY_DRAGON = 2, 1, 0
	ok(E.Bags.BagQualityRank(ITEM_QUALITY_EPIC) > E.Bags.BagQualityRank(ITEM_QUALITY_JUNK)
			and E.Bags.BagQualityRank(nil) == 0 and E.Bags.BagQualityClass(ITEM_QUALITY_DRAGON) == "Dragon",
		"bags: quality rank follows the enum names")

	-- Search: cp1251 case folding ("\205\238\230" = "Нож", "\237\238\230" = "нож")
	ok(E.Bags.BagMatch("\205\238\230", E.Formatting.LowerCp1251("\194\229\235\232\234\232\233 \205\238\230")),
		"bags: a Cyrillic query matches across case")
	ok(E.Bags.BagMatch("", nil) and not E.Bags.BagMatch("x", nil) and E.Bags.BagMatch("A.B", "xa.by"),
		"bags: empty query matches all, the query is plain text")
	ok(E.Formatting.LowerCp1251("\168") == "\184", "bags: \\168 (YO) folds to \\184")
	-- the same text in UTF-8, as the client hands some of it over
	ok(E.Formatting.LowerCp1251("Большой МЕЧ Ёжика, 5 шт.") == "большой меч ёжика, 5 шт.", "bags: UTF-8 Cyrillic folds too")
	ok(E.Bags.BagMatch("МЕЧ", E.Formatting.LowerCp1251("Большой Меч")) and E.Bags.BagMatch("меч", E.Formatting.LowerCp1251("БОЛЬШОЙ МЕЧ"))
			and not E.Bags.BagMatch("щит", E.Formatting.LowerCp1251("Большой Меч")),
		"bags: the search does not tell capitals from small letters in UTF-8 either")
	ok(E.Formatting.LowerCp1251("\208\254\234\231\224\234") == "\240\254\234\231\224\234",
		"bags: a cp1251 word that starts with \\208 is not taken for UTF-8")

	do
		local savedItems, reads = itemLib, 0
		local snapshot = {
			id = 17, texture = "native", quality = { quality = ITEM_QUALITY_RARE, isNeedVisualize = true },
			level = 42, stackCount = 8, chargesCount = 4,
		}
		itemLib = {
			GetSlotFullInfo = function() return snapshot end,
			GetName = function() reads = reads + 1; return userMods.ToWString("NATIVE") end,
			GetItemInfo = function() return { icon = "old", level = 35, isDressable = true } end,
			GetQuality = function() return { quality = ITEM_QUALITY_COMMON, isNeedVisualize = false } end,
			GetStackInfo = function() return { count = 3 } end,
			GetCountInfo = function() return { count = 4, limit = 5 } end,
		}
		local look = E.Bags.BagReadLook(17, false)
		ok(look.icon == "native" and look.quality == ITEM_QUALITY_RARE and look.border
				and look.level == 42 and look.showLevel and look.count == 8 and look.charges == 4 and reads == 0,
			"bags: a full native slot snapshot supplies the visual fields without a name lookup")
		ok(E.Bags.BagReadLook(17, true).name == "native" and reads == 1, "bags: the search reads the item name")
		snapshot = { id = 17, texture = "native" }
		look = E.Bags.BagReadLook(17, false)
		ok(look.icon == "native" and look.quality == ITEM_QUALITY_COMMON and not look.border
				and look.level == 35 and look.showLevel and look.count == 1 and look.charges == nil,
			"bags: optional snapshot fields keep the legacy level and quality rules")
		snapshot = { isEmpty = true, enabled = true }
		look = E.Bags.BagReadLook(17, false)
		ok(look.icon == "old" and look.count == 3 and look.charges == 4,
			"bags: an empty snapshot for a known item falls back to the old slot reads")
		itemLib = savedItems
	end

	-- Money
	local U = { "g", "s", "c" }
	ok(E.Bags.BagFormatMoney(1230045, "SMART", U) == "123g 0s 45c", "bags: SMART from gold down")
	ok(E.Bags.BagFormatMoney(4501, "SMART", U) == "45s 1c", "bags: SMART skips zero gold")
	ok(E.Bags.BagFormatMoney(0, "SMART", U) == "0c", "bags: SMART zero is 0c")
	ok(E.Bags.BagFormatMoney(45, "FULL", U) == "0g 0s 45c", "bags: FULL shows every unit")
	ok(E.Bags.BagFormatMoney(1230045, "SHORT", U) == "123g", "bags: SHORT only the top unit")
	ok(E.Bags.BagGroupDigits(0) == "0" and E.Bags.BagGroupDigits(999) == "999" and E.Bags.BagGroupDigits(1000) == "1'000"
			and E.Bags.BagGroupDigits(1234567) == "1'234'567" and E.Bags.BagGroupDigits(12195873) == "12'195'873",
		"bags: an apostrophe between every three digits, none under a thousand")
	ok(E.Bags.BagFormatMoney(121958732065, "SMART", U) == "12'195'873g 20s 65c"
			and E.Bags.BagFormatMoney(121958732065, "SHORT", U) == "12'195'873g",
		"bags: the gold is written with its digits grouped")

	-- New-item marks follow a move (REMOVED, then ADDED with isNewItem=false)
	local t = E.Bags.BagNewMarks()
	local idA, idB = { "A" }, { "B" }
	E.Bags.BagNewOnAdded(t, 1, 5, idA, true)
	ok(E.Bags.BagNewIs(t, 1, 5), "bags: a looted item is marked")
	E.Bags.BagNewOnRemoved(t, 1, 5)
	E.Bags.BagNewOnAdded(t, 1, 9, idA, false)
	ok(not E.Bags.BagNewIs(t, 1, 5) and E.Bags.BagNewIs(t, 1, 9), "bags: the mark follows a move")
	E.Bags.BagNewOnAdded(t, 1, 3, idB, false)
	ok(not E.Bags.BagNewIs(t, 1, 3), "bags: a plain move of an unmarked item stays unmarked")
	E.Bags.BagNewClear(t, 1, 9)
	ok(not E.Bags.BagNewIs(t, 1, 9), "bags: hover clears one mark")
end
