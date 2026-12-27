-- SPDX-License-Identifier: GPL-3.0-or-later

local Group = E.Group
local Roster = E.Roster

local selected, dragging, visibleLimit, sourceGroup, canIsolate
local byId, registered = {}, {}

function Group.RaidMoveActive()
	return selected ~= nil
end

function Group.RaidMoveCancel( repaint )
	if not (selected or dragging or next( registered )) then return end
	local src = dragging and Group.wtRaidSlot[ dragging ]
	selected, dragging, visibleLimit = nil, nil, nil
	if src then src:DNDCancelDrag() end
	for n, id in pairs( registered ) do
		Group.wtRaidSlot[ n ]:DNDUnregister()
		registered[ n ], byId[ id ] = nil, nil
	end
	if repaint then
		Group.RefreshRaid()
		Group.RefreshReadyCheck()
	end
end

local function canMove()
	return not E.Visibility.uiHidden and not E.Config.profile.useStockRaid and Roster.AmRaidAdmin()
end

local function memberCount( members )
	local count = 0
	if members then
		for i = 1, 6 do
			if members[ i ] then count = count + 1 end
		end
	end
	return count
end

local function counts( groups )
	local last = 0
	for i = 1, 4 do
		if memberCount( groups[ i ] ) > 0 then last = i end
	end
	return last, math.min( raid.GetMaxGroupCount() or last, 4 )
end

local function locate( groups, uniqueId )
	for g, members in pairs( groups ) do
		for _, member in pairs( members ) do
			if member.uniqueId == uniqueId then return g end
		end
	end
end

function Group.RaidMoveShowingSlot( n )
	if not visibleLimit or Group.GroupToolsGroupForSlot( n ) > visibleLimit then return false end
	if Roster.raidMembers[ n ] then return true end
	local dest = Group.GroupToolsGroupForSlot( n )
	if dest == sourceGroup then return false end
	if n % 6 == 1 then return canIsolate and dest == visibleLimit end
	return Roster.raidMembers[ n - 1 ] ~= nil
end

function Group.RaidMoveSync()
	if not selected then return end
	if not canMove() then Group.RaidMoveCancel( false ); return end
	local groups = raid.GetMembers()
	sourceGroup = groups and locate( groups, selected )
	if not sourceGroup then Group.RaidMoveCancel( false ); return end
	local last, capacity = counts( groups )
	canIsolate = last < capacity and memberCount( groups[ sourceGroup ] ) > 1
	visibleLimit = canIsolate and last + 1 or last
	for n = 1, Group.RAID_SLOTS do
		local visible = Group.RaidMoveShowingSlot( n )
		local slot = Group.wtRaidSlot[ n ]
		if visible and not slot then slot = Group.EnsureRaidSlot( n ) end
		local id = registered[ n ]
		if slot and visible then
			if not id then
				id = slot:DNDRegisterGeneric( true )
				if id and id ~= DND_INVALID_ID then registered[ n ], byId[ id ] = id, n end
			end
		elseif id then
			slot:DNDUnregister()
			registered[ n ], byId[ id ] = nil, nil
		end
	end
end

function Group.RaidMoveStart( uniqueId )
	if not (uniqueId and canMove()) then return end
	Group.RaidMoveCancel( false )
	selected = uniqueId
	Group.RefreshRaid()
	Group.RefreshReadyCheck()
end

function Group.RaidMoveDestination( n )
	local uid = selected
	if not uid then return end
	local shown = n and Group.RaidMoveShowingSlot( n )
	local displayed = n and Roster.raidMembers[ n ]
	Group.RaidMoveCancel( true )
	if not (shown and canMove()) then return end
	local groups = raid.GetMembers()
	if not groups then return end
	local origin = locate( groups, uid )
	if not origin then return end
	local dest = Group.GroupToolsGroupForSlot( n )
	local last, capacity = counts( groups )
	if dest > capacity or dest > last + 1 then return end
	local members = groups[ dest ]
	local index = (n - 1) % 6 + 1
	local target = members and members[ index ]
	local size = memberCount( members )
	-- A roster event can still be queued while the drop arrives. Confirm
	-- the visible destination still identifies the same member or empty slot.
	if (target ~= nil) ~= (displayed ~= nil) then return end
	if target and displayed and target.uniqueId ~= displayed.uniqueId then return end
	if target then
		if dest ~= origin and target.uniqueId then raid.SwapMembers( uid, target.uniqueId ) end
	elseif origin ~= dest and size > 0 and size < 6 then
		raid.MoveMemberToGroup( uid, dest - 1 )
	elseif dest == last + 1 and memberCount( groups[ origin ] ) > 1 then
		raid.IsolateMember( uid )
	end
end

function Group.OnGroupRaidDndPick( params )
	local n = params and byId[ params.srcId ]
	if not (n and selected and canMove()) then return end
	local member = Roster.raidMembers[ n ]
	if not (member and member.uniqueId) then return end
	if selected ~= member.uniqueId then return end
	dragging = n
	Group.wtRaidSlot[ n ]:DNDConfirmPickAttempt()
end

function Group.OnGroupRaidDndDrop( params )
	local n = params and byId[ params.srcId ]
	if not n or dragging ~= n then return end
	local dest = byId[ params.targetId ]
	local widget = params.targetWidget
	while not dest and widget do
		local name = widget:GetName()
		local index = tonumber( name and name:match( "^RaidSlot(%d+)$" ) )
		if index and Group.RaidMoveShowingSlot( index ) then dest = index; break end
		widget = widget:GetParent()
	end
	dragging = nil
	Group.wtRaidSlot[ n ]:DNDConfirmDropAttempt()
	Group.RaidMoveDestination( dest )
end

function Group.OnGroupRaidDndCancel( params )
	if dragging and (not params or not params.srcId or byId[ params.srcId ] == dragging) then
		dragging = nil
		Group.RaidMoveCancel( true )
	end
end

function Group.RaidMakeAllHelpers()
	if not (raid.IsExist() and raid.IsLeader() and not raid.IsAutomatic()) then return end
	local self = avatar.GetUniqueId()
	for _, members in pairs( raid.GetMembers() or {} ) do
		for _, member in pairs( members ) do
			local id = member.uniqueId
			if id and id ~= self then
				local rights = raid.GetMemberRights( id )
				if not (rights and rights[ RAID_MEMBER_RIGHT_LEADER_HELPER ]) then
					raid.AddRight( id, RAID_MEMBER_RIGHT_LEADER_HELPER )
				end
			end
		end
	end
end
