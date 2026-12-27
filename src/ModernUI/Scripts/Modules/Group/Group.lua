-- SPDX-License-Identifier: GPL-3.0-or-later

local Group = E.Group
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Units = E.Units

function Group.OnGroupChanged( _params ) Group.RecomputePartyRoles(); Group.RefreshParty(); E.Stock.EnforceStockPlates() end

-- One roster sweep for the bucket and the zone change: both recomputes, each
-- panel once. Running OnGroupChanged and then OnRaidChanged (the raid-side
-- twin, Raid.lua) repainted the party panel twice per sweep.
function Group.OnRosterChanged( _params )
	if TestMode.active then TestMode.MuiTestRosterChanged() end
	Group.RecomputePartyRoles()
	if Group.RecomputeRaidRoles then Group.RecomputeRaidRoles() end
	Group.RefreshParty()
	if Group.RefreshRaid then Group.RefreshRaid() end
	E.Stock.EnforceStockPlates()
end

-- Assistant set changed (rare, not part of the bucket storm): re-snapshot the
-- leader/helper cache and redraw the "+ " prefixes.
function Group.OnRaidLeaderHelperChanged( _params )
	if Units.RefreshLeaderCache then Units.RefreshLeaderCache() end
	Group.RefreshParty()
	Group.RefreshRaid()
end

LibStub( "AceBucket-3.0" ):Embed( E.Group )

function Group.RegisterGroupRaidBucket()
	if Group.bucketsRegistered then return end
	Group.bucketsRegistered = true
	Group:RegisterBucketEvent( {
		"EVENT_GROUP_APPEARED", "EVENT_GROUP_DISAPPEARED", "EVENT_GROUP_CHANGED",
		"EVENT_GROUP_CONVERTED", "EVENT_GROUP_LEADER_CHANGED",
		"EVENT_GROUP_MEMBER_ADDED", "EVENT_GROUP_MEMBER_REMOVED", "EVENT_GROUP_MEMBER_CHANGED",
		"EVENT_RAID_APPEARED", "EVENT_RAID_DISAPPEARED", "EVENT_RAID_CHANGED",
		"EVENT_RAID_LEADER_CHANGED",
		"EVENT_RAID_MEMBER_ADDED", "EVENT_RAID_MEMBER_REMOVED", "EVENT_RAID_MEMBER_CHANGED",
	}, 0.2, function()
		local b = E.Diagnostics.muiPerfB if b then b.bk = b.bk + 1 end
		if Units.RefreshLeaderCache then Units.RefreshLeaderCache() end
		Group.OnRosterChanged()
		-- The indicators are tied to the newly assigned roster slots.
		if Group.RefreshReadyCheck then Group.RefreshReadyCheck() end
	end )

	-- Roster data can arrive ahead of the world objects. Re-resolve and paint
	-- the group when an object spawns while a member is still pending.
	Group:RegisterBucketEvent( { "EVENT_UNITS_CHANGED" }, 0.3, function()
		if not (raid.IsExist() or group.IsExist()) then return end
		if (not Group.RaidRosterResolved or Group.RaidRosterResolved())
			and (not Group.PartyRosterResolved or Group.PartyRosterResolved()) then return end
		local b = E.Diagnostics.muiPerfB if b then b.uc = b.uc + 1 end
		Group.RecomputePartyRoles(); Group.RecomputeRaidRoles()
		Group.RefreshParty(); Group.RefreshRaid()
	end )
end

function Group.OnGroupInvite( params )
	if not E.Config.profile or not E.Config.profile.autoAcceptInvite then return end
	group.Accept()
	if params and params.inviterName then
		local name = userMods.FromWString(params.inviterName) or "?"
		E.Formatting.ChatSay( "notice", string.format( L.MSG_AUTO_ACCEPT or "Auto-accepted invite from %s", name ) )
	end
end

function Group:Bind()
	Group.wtPartyGroup = mainForm:GetChildChecked( "PartyGroup", false )
	if Group.wtPartyGroup then
		Group.BindPartySlots()
		Group.wtPartyGroup:Show(false)
	end

	Group.wtRaidGroup = mainForm:GetChildChecked( "RaidGroup", false )
	if Group.wtRaidGroup then
		Group.BindRaidSlots()
		Group.wtRaidGroup:Show(false)
	end

	for n = 1, E.Roster.PARTY_SLOTS do UnitEvents.Monitor( "party" .. n, Group.refreshPartyN[ n ] ) end
	for n = 1, Group.RAID_SLOTS  do UnitEvents.Monitor( "raid"  .. n, Group.refreshRaidN[  n ] ) end
	for n = 1, E.Roster.PARTY_SLOTS do UnitEvents.MonitorHealth( "party" .. n, Group.refreshPartyHealthN[ n ] ) end
	for n = 1, Group.RAID_SLOTS  do UnitEvents.MonitorHealth( "raid"  .. n, Group.refreshRaidHealthN[  n ] ) end
end

function Group:Register()
	self:Listen( "EVENT_GROUP_INVITE", function( owner, params ) owner.OnGroupInvite( params ) end )
	self:Listen( "EVENT_RAID_MEMBER_POSITION_UPDATED", function( owner, params ) owner.OnRaidMemberPositionUpdated( params ) end )
	self:Listen( "EVENT_READY_CHECK_STARTED", function( owner, params ) owner.OnReadyCheckStarted( params ) end )
	self:Listen( "EVENT_READY_CHECK_INFO_CHANGED", function( owner, params ) owner.OnReadyCheckInfoChanged( params ) end )
	self:Listen( "EVENT_READY_CHECK_ENDED", function( owner, params ) owner.OnReadyCheckEnded( params ) end )
	self:Listen( "EVENT_AVATAR_ZONE_CHANGED", function( owner, params ) owner.OnRosterChanged( params ) end )
	self:Reaction( "mui_group_tool", Group.OnReactionMuiGroupTool )
	self:Reaction( "mui_group_hover", Group.OnReactionMuiGroupHover )
	self:Reaction( "mui_group_tool_hover", Group.OnReactionMuiGroupToolHover )
	self:Reaction( "mui_group_detail_hover", Group.OnReactionMuiGroupDetailHover )
	self:EngineEvent( "EVENT_DND_PICK_ATTEMPT", Group.OnGroupRaidDndPick )
	self:EngineEvent( "EVENT_DND_DROP_ATTEMPT", Group.OnGroupRaidDndDrop )
	self:EngineEvent( "EVENT_DND_DRAG_CANCELLED", Group.OnGroupRaidDndCancel )
	self:Listen( "EVENT_RAID_LEADER_HELPER_CHANGED", function( owner, params ) owner.OnRaidLeaderHelperChanged( params ) end )
	Group.RegisterGroupRaidBucket()
end

function Group:Setup()
	-- The leader cache MUST precede the first refreshParty/refreshRaid: slot
	-- renderers consult isMemberLeader, which stays false until the cache
	-- fills — a player logging in already grouped would miss the "*" prefix.
	if Units.RefreshLeaderCache then Units.RefreshLeaderCache() end
	Group.RecomputePartyRoles()
	Group.RefreshParty()
	Group.RecomputeRaidRoles()
	Group.RefreshRaid()
	if Group.RefreshReadyCheck then Group.RefreshReadyCheck( true ) end
	-- Logging in already in a group/raid: member objects stream in over the next
	-- few seconds, and an object's INITIAL health load does not fire
	-- EVENT_OBJECT_HEALTH_CHANGED — so the first refresh paints empty/flat bars
	-- that never update (the composition didn't change either). Re-sweep a few
	-- times to catch members as their objects appear; refreshRaidSlot reads live
	-- health each call, and truly far/offline members correctly stay dimmed.
	self:CancelAllTimers()
	for _, delay in ipairs( { 0.3, 1.0, 2.0, 4.0 } ) do
		self:ScheduleTimer( function()
			Group.RecomputePartyRoles(); Group.RecomputeRaidRoles()
			Group.RefreshParty(); Group.RefreshRaid()
		end, delay )
	end
end

function Group:ApplySettings( flags )
	-- Explicitly changing a module ends its preview. A later manual test
	-- can still show the sample panel while stock frames are selected.
	if flags.partySwitch or flags.raidSwitch then
		self:SendMessage( "MUI_GROUP_FRAME_SWITCH" )
		if flags.partySwitch and TestMode.active and TestMode.active.party then TestMode.MuiTestStop( false, "party" ) end
		if flags.raidSwitch and TestMode.active and TestMode.active.raid then TestMode.MuiTestStop( false, "raid" ) end
	end
	if (flags.roster or flags.partySwitch) and Group.wtPartyGroup then Group.RecomputePartyRoles() end
	if flags.raidSwitch and Group.wtRaidGroup then Group.RecomputeRaidRoles() end
	if flags.groupAuras and Group.GroupToolsAuraSettingsChanged then Group.GroupToolsAuraSettingsChanged() end
	if flags.group or flags.layout or flags.groupVisible or flags.groupAuras or flags.units then
		Group.RefreshParty()
		Group.RefreshRaid()
	end
	if flags.ready or flags.layout or flags.groupVisible then Group.RefreshReadyCheck() end
end

function Group:Shutdown()
	self:UnregisterAllBuckets()
	Group.RaidMoveCancel( false )
end

function Group:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		if self.GroupToolsTick then self.GroupToolsTick( now ) end
	end )
end
