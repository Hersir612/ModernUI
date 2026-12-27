-- SPDX-License-Identifier: GPL-3.0-or-later

local Bags = E.Bags
local Config = E.Config
local bag, bank, mod = Bags.inventory, Bags.bank, Bags.state
local BAG_SORT_GAP_MS = 2500

-- Sort buttons. The client drops an avatar.ArrangeContainerItems that comes
-- too soon after the one before it, silently: sent 0.1-0.4 s apart every second
-- one was lost, 2.4 s apart all went through (in game, 2026-10-08). So the
-- sections go one by one, BAG_SORT_GAP_MS apart, on a timer - the answer to an
-- arrange (EVENT_CONTAINER_CHANGED) comes sooner than the next may be sent, and
-- a refused list brings no answer at all. A whole bag takes a few seconds. The
-- gap is kept between the two windows as well: an arrange of one waits out the
-- other's.

-- Send the arrange of the first queued section that is out of order. Returns
-- true when one was sent; ends the run otherwise.
local function sortSendNext( b )
	local items = containerLib.GetItems( b.cont ) or {}
	local sections = Bags.BagReadSections( b.cont )
	local queue = b.sortQueue or {}
	while queue[ 1 ] do
		local k = queue[ 1 ]
		local sec = sections[ k ]
		local entries = {}
		for j = 0, (sec and sec.size or 0) - 1 do
			local id = items[ sec.first + j ]
			if id then entries[ j ] = Bags.BagReadFacts( id, true ) end
		end
		-- A list as long as the section is refused ("Invalid Moves size"), so
		-- the last slot is left out. When it holds an item, compacting pulls
		-- that item forward and a second pass over the same section puts it
		-- in its place; a section is never tried more than twice a click.
		local again = b.sortAgain
		local moves = sec and Bags.BagBuildMoves( entries, sec.size, Config.profile.bagsSortInverted, sec.size - 1,
			Config.profile.bagsSortAscending )
		local tail = sec and entries[ sec.size - 1 ]
		-- The sorted prefix may already end in empty slots. Request compaction
		-- with an identity permutation so the final deposit item can join it.
		if b == bank and not moves and not again and tail and Config.profile.bagsSortCompact
			and sec.size > 2 and not entries[ sec.size - 2 ] then
			moves = { [ 0 ] = 0, [ 1 ] = 1 }
		end
		if moves and not again and tail then
			b.sortAgain = true
		else
			table.remove( queue, 1 )
			b.sortAgain = false
		end
		if moves then
			b.stat.arranges = b.stat.arranges + 1
			avatar.ArrangeContainerItems( moves, Config.profile.bagsSortCompact and true or false,
				b.cont, sec.pocket )
			return true
		end
	end
	b.sortQueue, b.sortAgain = nil, false
	return false
end

function Bags.SortStep( b, gen )
	if gen ~= b.sortGen or not (mod.on or b.sortLoose) or not b.sortQueue then return end
	local now = common.GetAbsTimeMs() or 0
	local wait = BAG_SORT_GAP_MS - (now - (mod.sortSentAt or -BAG_SORT_GAP_MS))
	if wait > 0 then
		Bags:Delay( wait, b.sortFn, gen )
		return
	end
	if not avatar.IsExist() or not Bags.Readable( b ) or not sortSendNext( b ) then b.sortQueue = nil; return end
	mod.sortSentAt = now
	b.sortGen = b.sortGen + 1
	Bags:Delay( BAG_SORT_GAP_MS, b.sortFn, b.sortGen )
end

-- Start a sort. `only` = the index of one section (its own button), nil = all
-- of them. A click for everything while a sort runs starts over; a click for
-- one section joins the running sort's queue. The first arrange goes at once
-- unless the previous one is too fresh. Returns 1 when there is something to
-- sort, 0 when everything is in order already.
-- `loose` = asked by the stock-shape mode (BagsStock.lua): the sort runs
-- without our window.
local function sortStart( b, only, loose )
	-- A box learns its container when our window is switched on; a sort asked
	-- without the window (in game, 2026-10-11: both sort buttons of the
	-- stock-shape mode did nothing, the client refused a nil container) must
	-- name it itself.
	if loose and not b.cont then b.cont = b == bank and ITEM_CONT_DEPOSITE or ITEM_CONT_INVENTORY end
	if not (loose or (mod.on and b.ops)) or not avatar.IsExist() or not Bags.Readable( b ) then return 0 end
	b.sortLoose = loose and true or false
	if only and b.sortQueue then
		for _, k in ipairs( b.sortQueue ) do if k == only then return 1 end end
		b.sortQueue[ #b.sortQueue + 1 ] = only
		return 1
	end
	local queue = {}
	if only then
		queue[ 1 ] = only
	else
		for k = 1, #Bags.BagReadSections( b.cont ) do queue[ k ] = k end
	end
	b.sortQueue, b.sortAgain = queue, false
	b.sortGen = b.sortGen + 1
	Bags.SortStep( b, b.sortGen )
	return b.sortQueue and 1 or 0
end

-- The button of one section (pocket headers carry it): its index in
-- bagReadSections order.
function Bags.BagSortSection( k, loose )
	return sortStart( bag, k, loose )
end

-- The button at the top of the bag window. With the pockets apart each has a
-- button of its own, so this one is the base bag's; otherwise it sorts all.
function Bags.BagSortTop()
	if Config.profile.bagsSplit and #Bags.BagReadSections( bag.cont ) > 1 then return sortStart( bag, 1 ) end
	return sortStart( bag )
end

function Bags.BagSort()
	return sortStart( bag )
end

function Bags.BankSort( loose )
	return sortStart( bank, nil, loose )
end

-- A delayed pass must never apply to a later visit to the banker.
function Bags.CancelBankSort()
	bank.sortGen = bank.sortGen + 1
	bank.sortQueue, bank.sortAgain, bank.sortLoose = nil, false, false
end
