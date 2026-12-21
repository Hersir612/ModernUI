-- SPDX-License-Identifier: GPL-3.0-or-later

local selected, dragging, visibleLimit, sourceGroup, canIsolate
local byId, registered = {}, {}

function raidMoveActive()
	return selected ~= nil
end

function raidMoveCancel( repaint )
	if not (selected or dragging or next( registered )) then return end
	local src = dragging and wtRaidSlot[ dragging ]
	selected, dragging, visibleLimit = nil, nil, nil
	if src then src:DNDCancelDrag() end
	for n, id in pairs( registered ) do
		wtRaidSlot[ n ]:DNDUnregister()
		registered[ n ], byId[ id ] = nil, nil
	end
	if repaint then
		refreshRaid()
		refreshReadyCheck()
	end
end

local function canMove()
	return not uiHidden and not settings.useStockRaid and amRaidAdmin()
end

local function counts( groups )
	local last = 0
	for i = 1, 4 do
		if groups[ i ] and #groups[ i ] > 0 then last = i end
	end
	return last, math.min( raid.GetMaxGroupCount() or last, 4 )
end

local function locate( groups, uniqueId )
	for g, members in ipairs( groups ) do
		for _, member in ipairs( members ) do
			if member.uniqueId == uniqueId then return g end
		end
	end
end

function raidMoveShowingSlot( n )
	if not visibleLimit or groupToolsGroupForSlot( n ) > visibleLimit then return false end
	if raidMembers[ n ] then return true end
	local dest = groupToolsGroupForSlot( n )
	if dest == sourceGroup then return false end
	if n % 6 == 1 then return canIsolate and dest == visibleLimit end
	return raidMembers[ n - 1 ] ~= nil
end

function raidMoveSync()
	if not selected then return end
	if not canMove() then raidMoveCancel( false ); return end
	local groups = raid.GetMembers()
	sourceGroup = groups and locate( groups, selected )
	if not sourceGroup then raidMoveCancel( false ); return end
	local last, capacity = counts( groups )
	canIsolate = last < capacity and #groups[ sourceGroup ] > 1
	visibleLimit = canIsolate and last + 1 or last
	for n = 1, RAID_SLOTS do
		local slot = wtRaidSlot[ n ]
		local id = registered[ n ]
		if slot and raidMoveShowingSlot( n ) then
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

function raidMoveStart( uniqueId )
	if not (uniqueId and canMove()) then return end
	raidMoveCancel( false )
	selected = uniqueId
	refreshRaid()
	refreshReadyCheck()
end

function raidMoveDestination( n )
	local uid = selected
	if not uid then return end
	local shown = n and raidMoveShowingSlot( n )
	local displayed = n and raidMembers[ n ]
	raidMoveCancel( true )
	if not (shown and canMove()) then return end
	local groups = raid.GetMembers()
	if not groups then return end
	local origin = locate( groups, uid )
	if not origin then return end
	local dest = groupToolsGroupForSlot( n )
	local last, capacity = counts( groups )
	if dest > capacity or dest > last + 1 then return end
	local members = groups[ dest ]
	local index = (n - 1) % 6 + 1
	local target = members and members[ index ]
	-- A roster event can still be queued while the drop arrives. Confirm
	-- the visible destination still identifies the same member or empty slot.
	if (target ~= nil) ~= (displayed ~= nil) then return end
	if target and displayed and target.uniqueId ~= displayed.uniqueId then return end
	if target then
		if dest ~= origin and target.uniqueId then raid.SwapMembers( uid, target.uniqueId ) end
	elseif origin ~= dest and members and #members > 0 and #members < 6 then
		raid.MoveMemberToGroup( uid, dest - 1 )
	elseif dest == last + 1 and #groups[ origin ] > 1 then
		raid.IsolateMember( uid )
	end
end

function OnGroupRaidDndPick( params )
	local n = params and byId[ params.srcId ]
	if not (n and selected and canMove()) then return end
	local member = raidMembers[ n ]
	if not (member and member.uniqueId) then return end
	if selected ~= member.uniqueId then return end
	dragging = n
	wtRaidSlot[ n ]:DNDConfirmPickAttempt()
end

function OnGroupRaidDndDrop( params )
	local n = params and byId[ params.srcId ]
	if not n or dragging ~= n then return end
	local dest = byId[ params.targetId ]
	local widget = params.targetWidget
	while not dest and widget do
		local name = widget:GetName()
		local index = tonumber( name and name:match( "^RaidSlot(%d+)$" ) )
		if index and raidMoveShowingSlot( index ) then dest = index; break end
		widget = widget:GetParent()
	end
	dragging = nil
	wtRaidSlot[ n ]:DNDConfirmDropAttempt()
	raidMoveDestination( dest )
end

function OnGroupRaidDndCancel( params )
	if dragging and (not params or not params.srcId or byId[ params.srcId ] == dragging) then
		dragging = nil
		raidMoveCancel( true )
	end
end

function raidMakeAllHelpers()
	if not (raid.IsExist() and raid.IsLeader() and not raid.IsAutomatic()) then return end
	local self = avatar.GetUniqueId()
	for _, members in ipairs( raid.GetMembers() or {} ) do
		for _, member in ipairs( members ) do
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
