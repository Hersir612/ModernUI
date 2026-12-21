-- SPDX-License-Identifier: GPL-3.0-or-later

-- Phase B (docs/history/libace-migration.md §4): the 15 EVENT_GROUP_*/EVENT_RAID_* storm
-- events collapse into ONE AceBucket — raid shuffles fire MEMBER_CHANGED many
-- times a second, and previously EVERY event ran TWO
-- registrants (leader-cache refresh + the full party/raid recompute). The
-- bucket coalesces any burst into one sweep per 0.2s. Handlers that NEED
-- params stay direct: OnGroupInvite (inviterName),
-- OnRaidMemberPositionUpdated (positions) — a bucket only delivers counts.
-- The per-event aliases (OnGroupAppeared = OnGroupChanged, ...) are gone with
-- the direct registrations; OnRaidChanged (Raid.lua) is the raid-side twin.
function OnGroupChanged( _params ) recomputePartyRoles(); refreshParty(); enforceStockPlates() end

-- One roster sweep for the bucket and the zone change: both recomputes, each
-- panel once. Running OnGroupChanged and then OnRaidChanged (the raid-side
-- twin, Raid.lua) repainted the party panel twice per sweep.
function OnRosterChanged( _params )
	if muiTest then muiTestRosterChanged() end
	recomputePartyRoles()
	if recomputeRaidRoles then recomputeRaidRoles() end
	refreshParty()
	if refreshRaid then refreshRaid() end
	enforceStockPlates()
end

-- Assistant set changed (rare, not part of the bucket storm): re-snapshot the
-- leader/helper cache and redraw the "+ " prefixes.
function OnRaidLeaderHelperChanged( _params )
	if refreshLeaderCache then refreshLeaderCache() end
	refreshParty()
	refreshRaid()
end

LibStub( "AceBucket-3.0" ):Embed( E.Group )

function registerGroupRaidBucket()
	if E.Group.bucketsRegistered then return end
	E.Group.bucketsRegistered = true
	E.Group:RegisterBucketEvent( {
		"EVENT_GROUP_APPEARED", "EVENT_GROUP_DISAPPEARED", "EVENT_GROUP_CHANGED",
		"EVENT_GROUP_CONVERTED", "EVENT_GROUP_LEADER_CHANGED",
		"EVENT_GROUP_MEMBER_ADDED", "EVENT_GROUP_MEMBER_REMOVED", "EVENT_GROUP_MEMBER_CHANGED",
		"EVENT_RAID_APPEARED", "EVENT_RAID_DISAPPEARED", "EVENT_RAID_CHANGED",
		"EVENT_RAID_LEADER_CHANGED",
		"EVENT_RAID_MEMBER_ADDED", "EVENT_RAID_MEMBER_REMOVED", "EVENT_RAID_MEMBER_CHANGED",
	}, 0.2, function()
		local b = muiPerfB if b then b.bk = b.bk + 1 end
		if refreshLeaderCache then refreshLeaderCache() end
		OnRosterChanged()
		-- The indicators are tied to the newly assigned roster slots.
		if refreshReadyCheck then refreshReadyCheck() end
	end )

	-- Roster data can arrive ahead of the world objects. Re-resolve and paint
	-- the group when an object spawns while a member is still pending.
	E.Group:RegisterBucketEvent( { "EVENT_UNITS_CHANGED" }, 0.3, function()
		if not (raid.IsExist() or group.IsExist()) then return end
		if (not raidRosterResolved or raidRosterResolved())
			and (not partyRosterResolved or partyRosterResolved()) then return end
		local b = muiPerfB if b then b.uc = b.uc + 1 end
		recomputePartyRoles(); recomputeRaidRoles()
		refreshParty(); refreshRaid()
	end )
end

function OnGroupInvite( params )
	if not settings or not settings.autoAcceptInvite then return end
	group.Accept()
	if params and params.inviterName then
		local name = userMods.FromWString(params.inviterName) or "?"
		chatSay( "notice", string.format( L.MSG_AUTO_ACCEPT or "Auto-accepted invite from %s", name ) )
	end
end

function E.Group:Bind()
	wtPartyGroup = mainForm:GetChildChecked( "PartyGroup", false )
	if wtPartyGroup then
		bindPartySlots()
		wtPartyGroup:Show(false)
	end

	wtRaidGroup = mainForm:GetChildChecked( "RaidGroup", false )
	if wtRaidGroup then
		bindRaidSlots()
		wtRaidGroup:Show(false)
	end

	wtPartyMenu = mainForm:GetChildChecked( "PartyMenu", false )
	if wtPartyMenu then
		wtPartyMenuTitle = wtPartyMenu:GetChildChecked( "PartyMenuTitle", false )
		bindMenuButtons()
		wtPartyMenu:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.85 })
		wtPartyMenu:Show(false)
	end
	for n = 1, PARTY_SLOTS do monitor( "party" .. n, refreshPartyN[ n ] ) end
	for n = 1, RAID_SLOTS  do monitor( "raid"  .. n, refreshRaidN[  n ] ) end
	for n = 1, PARTY_SLOTS do monitorHealth( "party" .. n, refreshPartyHealthN[ n ] ) end
	for n = 1, RAID_SLOTS  do monitorHealth( "raid"  .. n, refreshRaidHealthN[  n ] ) end
end

function E.Group:Register()
	self:Listen( "EVENT_GROUP_INVITE", OnGroupInvite )
	self:Listen( "EVENT_RAID_MEMBER_POSITION_UPDATED", OnRaidMemberPositionUpdated )
	self:Listen( "EVENT_READY_CHECK_STARTED", OnReadyCheckStarted )
	self:Listen( "EVENT_READY_CHECK_INFO_CHANGED", OnReadyCheckInfoChanged )
	self:Listen( "EVENT_READY_CHECK_ENDED", OnReadyCheckEnded )
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", OnRosterChanged )
	self:Reaction( "mui_group_tool", OnReactionMuiGroupTool )
	self:Reaction( "mui_group_hover", OnReactionMuiGroupHover )
	self:Reaction( "mui_group_tool_hover", OnReactionMuiGroupToolHover )
	self:Reaction( "mui_group_detail_hover", OnReactionMuiGroupDetailHover )
	self:EngineEvent( "EVENT_DND_PICK_ATTEMPT", OnGroupRaidDndPick )
	self:EngineEvent( "EVENT_DND_DROP_ATTEMPT", OnGroupRaidDndDrop )
	self:EngineEvent( "EVENT_DND_DRAG_CANCELLED", OnGroupRaidDndCancel )
	self:Listen( "EVENT_RAID_LEADER_HELPER_CHANGED", OnRaidLeaderHelperChanged )
	registerGroupRaidBucket()
end

function E.Group:Setup()
	-- The leader cache MUST precede the first refreshParty/refreshRaid: slot
	-- renderers consult isMemberLeader, which stays false until the cache
	-- fills — a player logging in already grouped would miss the "*" prefix.
	if refreshLeaderCache then refreshLeaderCache() end
	recomputePartyRoles()
	refreshParty()
	recomputeRaidRoles()
	refreshRaid()
	if refreshReadyCheck then refreshReadyCheck( true ) end
	-- Logging in already in a group/raid: member objects stream in over the next
	-- few seconds, and an object's INITIAL health load does not fire
	-- EVENT_OBJECT_HEALTH_CHANGED — so the first refresh paints empty/flat bars
	-- that never update (the composition didn't change either). Re-sweep a few
	-- times to catch members as their objects appear; refreshRaidSlot reads live
	-- health each call, and truly far/offline members correctly stay dimmed.
	self:CancelAllTimers()
	for _, delay in ipairs( { 0.3, 1.0, 2.0, 4.0 } ) do
		self:ScheduleTimer( function()
			recomputePartyRoles(); recomputeRaidRoles()
			refreshParty(); refreshRaid()
		end, delay )
	end
end

function E.Group:ApplySettings( flags )
	-- Explicitly changing a module ends its preview. A later manual test
	-- can still show the sample panel while stock frames are selected.
	if flags.partySwitch or flags.raidSwitch then
		hidePartyMenu()
		if flags.partySwitch and muiTest and muiTest.party then muiTestStop( false, "party" ) end
		if flags.raidSwitch and muiTest and muiTest.raid then muiTestStop( false, "raid" ) end
	end
	if (flags.roster or flags.partySwitch) and wtPartyGroup then recomputePartyRoles() end
	if flags.raidSwitch and wtRaidGroup then recomputeRaidRoles() end
	if flags.groupAuras and groupToolsAuraSettingsChanged then groupToolsAuraSettingsChanged() end
	if flags.group or flags.layout or flags.groupVisible or flags.groupAuras or flags.units then
		refreshParty()
		refreshRaid()
	end
	if flags.ready or flags.layout or flags.groupVisible then refreshReadyCheck() end
end

function E.Group:Shutdown()
	self:UnregisterAllBuckets()
	raidMoveCancel( false )
end
