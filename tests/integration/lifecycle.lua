local ok = ...

------------------------------------------------------- Phase D: AceAddon lifecycle
do
	local order = {}
	E.Player.RefreshPlayer = function() order[#order + 1] = "player" end
	E.Target.RefreshTarget = function() order[#order + 1] = "target" end
	E.Units.RefreshLeaderCache = function() order[#order + 1] = "leader" end
	E.Group.RecomputePartyRoles = function() end
	E.Group.RefreshParty = function() order[#order + 1] = "party" end
	E.Group.RecomputeRaidRoles = function() end
	E.Group.RefreshRaid = function() end
	E.Minimap.RecomputeMinimapZone = function() end
	E.Minimap.RefreshMinimap = function() order[#order + 1] = "minimap" end
	E.Stock.EnforceStockPlates = function() end
	E.Cast.CastIconRebuild = function() end

	ok(E ~= nil and E.Player ~= nil and E:GetModule("Group") == E.Group,
		"E + feature modules exist (AceAddon shell)")
	-- the lifecycle drains on EVENT_AVATAR_CREATED OR the first SECOND_TIMER
	-- (mid-session reload); Phase C's flush FIREs already drained it here
	ok(E:IsEnabled(), "lifecycle drained by the first event after load")

	-- re-run the avatar-time stage under fresh stubs via a clean enable cycle
	E:Disable()
	ok(not E:IsEnabled(), "addon disables")
	E:Enable()
	ok(E:IsEnabled(), "addon re-enables")
	ok(E.UnitEvents.roleUnit.player == 42, "Player:Setup bound the avatar role")
	local idx = {}
	for i, step in ipairs(order) do idx[step] = idx[step] or i end
	ok(idx.player and idx.target and idx.leader and idx.party and idx.minimap,
		"all Setup stages ran")
	ok(idx.leader < idx.party, "leader cache precedes the first refreshParty (load-bearing order)")

	-- module gate: Target can be disabled/re-enabled independently
	WORLDTARGET = nil
	E.Target:Disable()
	ok(E.UnitEvents.roleUnit.target == nil, "Target:OnDisable released the role claim")
	E.Target:Enable()
	ok(E.Target:IsEnabled(), "module re-enables")

	-- world re-enter: a repeated avatar-created re-runs the setups even though
	-- the addon is already enabled (the avatar id changes across zones)
	local before = #order
	FIRE("EVENT_AVATAR_CREATED", { id = 42 })
	ok(#order > before, "repeated EVENT_AVATAR_CREATED re-ran the avatar-time setup")

	-- login-while-grouped catch-up: Group:Setup re-paints a few times on a delay,
	-- so raid/party members whose objects stream in after setup get their bars
	-- (an object's initial health load fires no HEALTH_CHANGED, and the roster
	-- didn't "change" either, so the one immediate refresh would stay empty)
	local sweeps = 0
	E.Group.RefreshRaid = function() sweeps = sweeps + 1 end
	E.Group:Setup()              -- 1 immediate refreshRaid + schedules the delayed ones
	local immediate = sweeps
	PUMP(5000)
	ok(sweeps >= immediate + 4, "Group:Setup schedules delayed raid re-sweeps after login")
end
