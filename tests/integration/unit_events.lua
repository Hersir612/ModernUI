local ok = ...

------------------------------------------------------- unit-event coalescing (PE.lua)
-- The first event of a kind for a role in a frame window repaints at once, the
-- rest wait for a delayed call a frame later, which repaints each waiting role
-- once — a waiting full refresh covering a waiting health one — six per call.
do
	-- the next frame: a new window (OnFrame -> peNewFrame), then the engine
	-- runs the delayed calls that came due
	local function NEXT() E.UnitEvents.PeNewFrame(); PUMP(2) end
	local HP, BUFF = "EVENT_OBJECT_HEALTH_CHANGED", "EVENT_OBJECT_BUFF_CHANGED"
	local full, hp = {}, {}
	local saved, order = {}, nil
	for n = 1, E.Group.RAID_SLOTS do
		local role = E.Group.RAID_ROLE_KEYS[n]
		saved[role] = { E.UnitEvents.roleRefresh[role], E.UnitEvents.roleHealth[role] }
		full[role], hp[role] = 0, 0
		E.UnitEvents.roleRefresh[role] = function() full[role] = full[role] + 1 end
		E.UnitEvents.roleHealth[role] = function()
			hp[role] = hp[role] + 1
			if order then order[#order + 1] = n end
		end
		E.UnitEvents.SetRoleUnit(role, 9000 + n)
	end
	local r1 = E.Group.RAID_ROLE_KEYS[1]
	NEXT()
	full[r1], hp[r1] = 0, 0
	FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 })
	ok(hp[r1] == 1, "coalescing: three health events in a window, one repaint now (" .. hp[r1] .. ")")
	FIRE(BUFF, { objectId = 9001 }); FIRE(BUFF, { objectId = 9001 })
	ok(full[r1] == 1, "coalescing: two buff events, one full refresh now")
	E.UnitEvents.PeNewFrame()
	ok(full[r1] == 1, "coalescing: nothing is repainted inside the frame handler")
	PUMP(2)
	ok(full[r1] == 2 and hp[r1] == 1,
		"coalescing: the delayed call repaints once, the full refresh covering the health one (full "
			.. full[r1] .. ", hp " .. hp[r1] .. ")")
	NEXT()
	ok(full[r1] == 2 and hp[r1] == 1, "coalescing: nothing left after it")

	-- eight roles waiting: six per call, oldest first, and another call after
	NEXT()
	for n = 1, 8 do FIRE(HP, { id = 9000 + n }); FIRE(HP, { id = 9000 + n }) end
	local function sumHp() local s = 0; for n = 1, 8 do s = s + hp[E.Group.RAID_ROLE_KEYS[n]] end; return s end
	local before = sumHp()
	NEXT()
	ok(sumHp() == before + 6, "coalescing: at most six waiting roles per call (" .. (sumHp() - before) .. ")")
	-- raid7 repaints at once in this window: that settles what it had waiting
	local r7 = E.Group.RAID_ROLE_KEYS[7]
	local h7 = hp[r7]
	FIRE(HP, { id = 9007 })
	ok(hp[r7] == h7 + 1, "coalescing: a fresh event repaints at once")
	NEXT()
	ok(sumHp() == before + 8 and hp[r7] == h7 + 1,
		"coalescing: the next call takes the rest, and an immediate repaint settled raid7's (again: "
			.. (hp[r7] - h7 - 1) .. ")")

	for _, size in ipairs({ 3, 5, E.Group.RAID_SLOTS }) do
		NEXT()
		for n = 1, size do FIRE(HP, { id = 9000 + n }); FIRE(HP, { id = 9000 + n }) end
		order = {}
		for batch = 1, math.ceil(size / 6) do
			NEXT()
			ok(#order == math.min(size, batch * 6), "coalescing: bounded drain for " .. size .. " roles")
		end
		for n = 1, size do ok(order[n] == n, "coalescing: FIFO position " .. n .. " of " .. size) end
		order = nil
	end

	NEXT()
	FIRE(HP, { id = 9001 }); FIRE(HP, { id = 9001 })
	E.UnitEvents.SetRoleUnit(r1, 9101)
	local beforeRebindFlush = hp[r1]
	NEXT()
	ok(hp[r1] == beforeRebindFlush, "coalescing: a rebound role drops work for its old object")
	FIRE(HP, { id = 9101 })
	ok(hp[r1] == beforeRebindFlush + 1, "coalescing: the rebound role receives its new object's events")
	E.UnitEvents.SetRoleUnit(r1, 9001)

	-- hidden UI: whatever waited is dropped (un-hiding repaints everything)
	FIRE(HP, { id = 9002 }); FIRE(HP, { id = 9002 })
	before = sumHp()
	E.Visibility.uiHidden = true
	NEXT()
	E.Visibility.uiHidden = false
	NEXT()
	ok(sumHp() == before, "coalescing: waiting repaints are dropped while the UI is hidden")

	for n = 1, E.Group.RAID_SLOTS do
		local role = E.Group.RAID_ROLE_KEYS[n]
		E.UnitEvents.SetRoleUnit(role, nil)
		E.UnitEvents.roleRefresh[role], E.UnitEvents.roleHealth[role] = saved[role][1], saved[role][2]
	end
end
