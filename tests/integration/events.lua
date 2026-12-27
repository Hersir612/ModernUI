local ok = ...

------------------------------------------------------- PE bridge: roles on oUF-Allods
do
	local HP = "EVENT_OBJECT_HEALTH_CHANGED"
	-- one unit event in its own frame window (the routing checks below are not
	-- about coalescing, which has its own section at the end)
	local function EV(e, p) E.UnitEvents.PeNewFrame(); FIRE(e, p) end
	local refreshes = { player = 0, target = 0, pet = 0 }
	E.UnitEvents.roleRefresh.player = function() refreshes.player = refreshes.player + 1 end
	E.UnitEvents.roleRefresh.target = function() refreshes.target = refreshes.target + 1 end
	E.UnitEvents.roleRefresh.pet    = function() refreshes.pet    = refreshes.pet    + 1 end
	local bard = 0
	local savedBardAR, savedBardCh = E.ClassBar.OnBardBuffAddedOrRemoved, E.ClassBar.OnBardBuffChanged
	E.ClassBar.OnBardBuffAddedOrRemoved = function() bard = bard + 1 end
	E.ClassBar.OnBardBuffChanged = function() bard = bard + 100 end

	-- frames spawned at load (oUF:Factory ran immediately: avatar exists in
	-- the harness); the player resolver bound 42 and claimed its PE events
	ok(E.UnitEvents.RoleFrame("player") ~= nil and E.UnitEvents.RoleFrame("raid24") ~= nil, "bridge spawned all role frames")
	ok(E.UnitEvents.roleUnit.player == 42, "roleUnit mirror bound by PostUnitChanged")
	ok(PE_ON(HP, 42) and PE_ON("EVENT_OBJECT_BUFF_CHANGED", 42), "player claims enabled via oUF")

	-- target acquisition through the lib resolver
	__targetId = 42
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(E.UnitEvents.roleUnit.target == 42 and refreshes.target >= 1, "target mirror + refresh on acquisition")
	ok(PE_EN(HP, 42) == 1, "two roles, one unit: a single engine enable")
	-- two roles, one unit: each frame refreshes its own role, once
	local sp, st = refreshes.player, refreshes.target
	EV(HP, { id = 42 })
	ok(refreshes.player == sp + 1 and refreshes.target == st + 1,
		"shared unit: one event, one refresh per role (player +" .. (refreshes.player - sp)
			.. ", target +" .. (refreshes.target - st) .. ")")
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42 })
	ok(bard == 1, "shared unit: the bard hook runs once per buff event (" .. bard .. ")")
	bard = 0
	-- a buff the client does not visualize cannot change a GetBuffs(id, true) display
	sp, st = refreshes.player, refreshes.target
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42, isNeedVisualize = false })
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42, isNeedVisualize = false })
	ok(refreshes.player == sp and refreshes.target == st and bard == 0,
		"invisible buff events refresh nothing")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42, isNeedVisualize = true })
	ok(refreshes.player == sp + 1 and bard == 100, "a visible one still refreshes")
	bard = 0
	-- mana: only the target shows it, so only the target's MP bar repaints
	local mana = 0
	local savedTM = E.Target.RefreshTargetMana
	E.Target.RefreshTargetMana = function() mana = mana + 1 end
	sp, st = refreshes.player, refreshes.target
	E.Target.OnManaChanged({ id = 42 })   -- 42 is player AND target here
	E.Target.OnManaChanged({ id = 999 })
	ok(mana == 1 and refreshes.player == sp and refreshes.target == st,
		"mana: the target's MP bar only, no full refresh (mp " .. mana .. ")")
	E.Target.RefreshTargetMana = savedTM
	__targetId = 77
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(E.UnitEvents.roleUnit.target == 77 and PE_ON(HP, 77), "claims moved with the target")
	-- client 18.0: mana is formed only for enrolled objects; the target frame alone claims it
	local MANA = "EVENT_OBJECT_MANA_CHANGED"
	ok(PE_EN(MANA, 42) == 1 and PE_DIS(MANA, 42) == 1 and PE_ON(MANA, 77) and PE_EN(MANA, 77) == 1,
		"mana: claimed for the target only, released when the target moves")
	local mana77 = 0
	E.Target.RefreshTargetMana = function() mana77 = mana77 + 1 end
	EV(MANA, { id = 77 })
	EV(MANA, { id = 42 })
	ok(mana77 == 1, "mana: the claimed stream repaints the target's bar, a foreign id nothing (" .. mana77 .. ")")
	E.Target.RefreshTargetMana = savedTM
	ok(PE_ON(HP, 42) and PE_DIS(HP, 42) == 0, "player kept the shared unit enabled")

	-- event routing through the same Init.lua handlers
	local t0 = refreshes.target
	EV(HP, { id = 77 })
	ok(refreshes.target == t0 + 1, "health event routed to the right role")
	EV(HP, { id = 999 })
	ok(refreshes.target == t0 + 1, "foreign-id event filtered by the mirror index")
	local p0 = refreshes.player
	EV("EVENT_OBJECT_BUFF_ADDED", { objectId = 42 })
	ok(refreshes.player == p0 + 1 and bard == 1, "buff dispatch + BardBuffs hook preserved")

	-- pet rides the lib poller
	__petId = 55
	PUMP(600)
	ok(E.UnitEvents.roleUnit.pet == 55 and PE_ON(HP, 55) and refreshes.pet >= 1, "pet poller resolved + claimed + refreshed")
	__petId = nil
	PUMP(600)
	ok(E.UnitEvents.roleUnit.pet == nil and not PE_ON(HP, 55), "pet release on poll")

	-- manual roster slots keep the setRoleUnit API
	local party3 = 0
	E.UnitEvents.roleRefresh.party3 = function() party3 = party3 + 1 end
	E.UnitEvents.SetRoleUnit("party3", 501)
	ok(E.UnitEvents.roleUnit.party3 == 501 and PE_ON(HP, 501) and party3 == 1,
		"manual slot: claims + mirror + one refresh")
	E.UnitEvents.SetRoleUnit("party3", nil)
	ok(E.UnitEvents.roleUnit.party3 == nil and not PE_ON(HP, 501), "manual slot release")

	-- fixed roles ignore manual assignment (resolver-owned)
	E.UnitEvents.SetRoleUnit("player", 999)
	ok(E.UnitEvents.roleUnit.player == 42, "setRoleUnit is a no-op for resolver-owned roles")

	-- target loss
	__targetId = nil
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(E.UnitEvents.roleUnit.target == nil and not PE_ON(HP, 77), "target loss releases claims + mirror")

	E.Visibility.uiHidden = true
	EV(HP, { id = 42 })
	ok(refreshes.player == p0 + 1, "uiHidden gates the role refresh")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42 })
	ok(bard == 101, "the bard hook still runs with the UI hidden, as before (" .. bard .. ")")
	E.Visibility.uiHidden = false

	-- A druid and the target can share the same engine claim.
	local frame, enables = E.UnitEvents.RoleFrame("player"), PE_EN(MANA, 42)
	local oldRefresh, oldSettings, paints = E.ClassBar.RefreshClassBar, E.Config.profile, 0
	E.Config.profile = {}
	E.ClassBar.RefreshClassBar = function() paints = paints + 1 end
	E.UnitEvents.SyncPlayerManaEvent(frame, "DRUID")
	E.UnitEvents.SyncPlayerManaEvent(frame, "DRUID")
	__targetId = 42
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(PE_EN(MANA, 42) == enables + 1, "druid: repeated setup and self-target use one claim")
	EV(MANA, { id = 42 })
	EV(MANA, { id = 321 })
	ok(paints == 1, "druid: one class refresh per matching event")
	__targetId = nil
	FIRE("EVENT_AVATAR_TARGET_CHANGED", {})
	ok(PE_ON(MANA, 42), "druid: target loss leaves the player's claim")
	E.UnitEvents.SyncPlayerManaEvent(frame, "MAGE")
	ok(not PE_ON(MANA, 42), "druid: a new class releases the last claim")
	E.ClassBar.RefreshClassBar, E.Config.profile = oldRefresh, oldSettings

	-- a role with a health path gets it for health events, the full refresh
	-- for everything else
	local hp = 0
	E.UnitEvents.roleHealth.player = function() hp = hp + 1 end
	p0 = refreshes.player
	EV(HP, { id = 42 })
	ok(hp == 1 and refreshes.player == p0, "health event -> roleHealth, not the full refresh")
	EV("EVENT_OBJECT_BUFF_CHANGED", { objectId = 42 })
	ok(hp == 1 and refreshes.player == p0 + 1, "buff event -> the full refresh")
	E.UnitEvents.roleHealth.player = nil
	E.ClassBar.OnBardBuffAddedOrRemoved, E.ClassBar.OnBardBuffChanged = savedBardAR, savedBardCh
end

------------------------------------------------------- /mui via AceConsole
do
	local locks, shows = 0, 0
	E.Fixators.ToggleFramesLocked = function() locks = locks + 1 end
	-- every way into the settings goes through E.Config:OpenDialog
	local savedOpenDialog = E.Config.OpenDialog
	E.Config.OpenDialog = function() shows = shows + 1 end

	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui lock") })
	ok(locks == 1, "/mui lock dispatched through AceConsole")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui") })
	ok(shows == 1, "bare /mui opens the settings dialog")
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/other lock") })
	ok(locks == 1 and shows == 1, "foreign slash commands ignored")

	-- "mui" typed in chat: yours opens the settings, someone else's does not
	local savedPlayer = E.UnitEvents.roleUnit.player
	E.UnitEvents.roleUnit.player = 42
	local s0 = shows
	E.Config.OnChatMessage({ msg = userMods.ToWString("mui"), senderId = 42 })
	E.Config.OnChatMessage({ msg = userMods.ToWString("mui"), senderId = 777 })
	ok(shows == s0 + 1, "chat 'mui': your own line opens the settings, a stranger's does not ("
		.. (shows - s0) .. ")")
	E.Config.OnChatMessage({ msg = userMods.ToWString(" mui ") })
	ok(shows == s0 + 2, "chat 'mui': a line without a known sender still counts")
	E.UnitEvents.roleUnit.player = savedPlayer
	E.Config.OpenDialog = savedOpenDialog
end

------------------------------------------------------- group/raid storm via AceBucket
do
	local sweeps, leaderRefreshes, partyPaints, raidPaints = 0, 0, 0, 0
	E.Group.RecomputePartyRoles = function() end
	E.Group.RefreshParty = function() partyPaints = partyPaints + 1 end
	E.Stock.EnforceStockPlates = function() end
	E.Group.RecomputeRaidRoles = function() end
	E.Group.RefreshRaid = function() raidPaints = raidPaints + 1 end
	E.Units.RefreshLeaderCache = function() leaderRefreshes = leaderRefreshes + 1 end
	E.Group.RefreshReadyCheck = function() end
	local realOnRosterChanged = E.Group.OnRosterChanged
	E.Group.OnRosterChanged = function() sweeps = sweeps + 1; realOnRosterChanged() end

	E.Group.RegisterGroupRaidBucket()
	FIRE("EVENT_RAID_MEMBER_CHANGED", {})
	FIRE("EVENT_RAID_MEMBER_CHANGED", {})
	FIRE("EVENT_GROUP_MEMBER_CHANGED", {})
	FIRE("EVENT_GROUP_LEADER_CHANGED", {})
	FIRE("EVENT_RAID_CHANGED", {})
	ok(sweeps == 0, "bucket holds the burst (no synchronous sweep)")
	PUMP(250)
	ok(sweeps == 1 and leaderRefreshes == 1, "five storm events -> ONE coalesced sweep")
	ok(partyPaints == 1 and raidPaints == 1,
		"one sweep paints each panel once (party " .. partyPaints .. ", raid " .. raidPaints .. ")")
	PUMP(250)
	ok(sweeps == 1, "no extra sweep without new events")
	FIRE("EVENT_GROUP_APPEARED", {})
	PUMP(250)
	ok(sweeps == 2, "next event opens a new bucket window")
	E.Group.OnRosterChanged = realOnRosterChanged
end

------------------------------------------------------- frame driver via AceTimer
do
	-- OnFrame dependencies (the real refresh* live in widget-bound modules)
	E.Config.profile = { tickMs = 500, minimapTickMs = 100 }
	E.Visibility.uiHidden = false
	E.UnitEvents.roleUnit.player = 42
	-- align the slice cadence with the shared test clock (earlier sections PUMP)
	E.Scheduler.PeriodicAlign(common.GetAbsTimeMs())
	local perFrame, mainTicks, minimapTicks, targetTicks, petTicks = 0, 0, 0, 0, 0
	E.Cast.CastOnFrameTick = function() perFrame = perFrame + 1 end
	E.Minimap.RefreshMinimap = function() minimapTicks = minimapTicks + 1 end
	E.Player.RefreshPlayer = function() mainTicks = mainTicks + 1 end
	E.Target.RefreshTarget = function() targetTicks = targetTicks + 1 end
	E.Target.RefreshPet = function() petTicks = petTicks + 1 end
	E.Target.RefreshToT = function() end

	E.Scheduler.StartFrameTicker()
	PUMP(20)
	ok(perFrame == 1, "AceTimer drives the per-frame work (single engine frame handler)")
	PUMP(20)
	ok(perFrame == 2 and mainTicks == 0, "main 500ms tick correctly gated")
	PUMP(120)
	ok(minimapTicks >= 1, "minimap cadence fires on its own clock")
	-- 600 ms on: the player, target and rest slices and the minimap are all
	-- due, and a frame runs one of them — the most overdue first
	PUMP(600)
	local slicesRun = minimapTicks + mainTicks + targetTicks + petTicks
	PUMP(16)
	ok(minimapTicks + mainTicks + targetTicks + petTicks == slicesRun + 1,
		"one periodic slice per frame")
	PUMP(16); PUMP(16); PUMP(16)
	ok(mainTicks == 1 and targetTicks == 1 and petTicks == 1,
		"the 500 ms slices each ran once, on frames of their own (player " .. mainTicks
			.. ", target " .. targetTicks .. ", rest " .. petTicks .. ")")
	E.Visibility.uiHidden = true
	local pf = perFrame
	PUMP(20)
	ok(perFrame == pf, "uiHidden gates the whole frame path")
	E.Visibility.uiHidden = false
end
