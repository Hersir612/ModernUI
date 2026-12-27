-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group
local UnitEvents = E.UnitEvents

local function rotateArrow( row, there, here, facing )
	local angle
	if there and row.distance and type( facing ) == "number" then
		local dx, dy = there.posX - here.posX, there.posY - here.posY
		if row.arrowX == dx and row.arrowY == dy and row.facing == facing then return end
		row.arrowX, row.arrowY, row.facing = dx, dy, facing
		if dx ~= 0 or dy ~= 0 then angle = math.atan2( dy, dx ) - facing end
	else
		row.arrowX, row.arrowY, row.facing = nil, nil, nil
	end
	Group.Show( row.arrow, angle ~= nil )
	if not angle or not row.arrow then return end
	local previous = row.angle or 0
	angle = previous + (angle - previous + math.pi) % (2 * math.pi) - math.pi
	if not row.angle or math.abs( angle - previous ) > 0.035 then
		row.arrow:PlayRotationEffect( previous, angle, 150, EA_MONOTONOUS_INCREASE )
		row.angle = angle
	end
end

local function sampleMember( row, id, kind, n, slow, here, facing, threshold )
	local own = id == UnitEvents.roleUnit.player
	local details = Config.profile.groupFrameDetails
	local previous = row.distance
	-- Reuse the position needed for the arrow. A stationary relative
	-- position can keep its meter label until the next safety sweep.
	-- Range thresholds and unknown distances always get a fresh reading.
	local there = not own and here and object.GetPos( id )
	if not own and (threshold > 0 or details and (Config.profile.groupFrameDistance or Config.profile.groupFrameArrow)) then
		local dz = there and (there.posZ or 0) - (here.posZ or 0)
		if slow or threshold > 0 or not previous or not there or row.arrowZ ~= dz
			or row.arrowX ~= there.posX - here.posX or row.arrowY ~= there.posY - here.posY then
			row.distance = object.GetDistance( id )
		end
		row.arrowZ = dz
	else
		row.distance = nil
	end
	local far = threshold > 0 and row.distance ~= nil and row.distance > threshold
	if far ~= (threshold > 0 and previous ~= nil and previous > threshold) then
		if kind == "raid" then Group.RefreshRaidSlotHealth( n ) else Group.RefreshPartySlotHealth( n ) end
	end
	if details and slow then
		row.manaValue, row.wounds = nil, nil
		if Config.profile.groupFrameMana and object.GetManaType( id ) == MANA_TYPE_MANA then
			local mana = object.GetManaInfo( id )
			if mana then row.manaValue = Group.Percent( mana.valuePercents, mana.value, mana.limit ) end
		end
		if Config.profile.groupFrameWounds and object.IsPlayer( id ) then row.wounds = unit.GetRuneWoundsComplexity( id ) end
	end
	if row.arrow then rotateArrow( row, there, here, facing ) end
	Group.PaintDetails( row, far )
end

function Group.GroupToolsTick( now )
	if Group.activePanel and Group.activePanel.hideAt and now >= Group.activePanel.hideAt then
		Group.activePanel.hover, Group.activePanel.hideAt = false, nil
		Group.LayoutToolbar( Group.activePanel )
	end
	if E.Visibility.uiHidden or not Group.activePanel or not Group.activePanel.visible or now - Group.lastLayoutTime < 200 then return end
	local details = Config.profile.groupFrameDetails
	local timed = Config.profile.groupAuraTimers
	Group.lastLayoutTime = now
	local threshold = Group.RangeThreshold()
	if not details and threshold == 0 and not timed then return end
	local slow = now - Group.lastSlowTime >= 1000
	if slow then Group.lastSlowTime = now end
	if not slow and not details and threshold == 0 then return end
	local here, facing
	local player = UnitEvents.roleUnit.player
	local playerLive = player and details and Config.profile.groupFrameArrow and object.IsExist( player )
	if playerLive then
		here = avatar.GetPos()
		facing = avatar.GetDir()
	end
	local kind = Group.activePanel == Group.panels.raid and "raid" or "party"
	local collapsed = kind == "raid" and next( Group.hiddenGroups )
	for n, row in pairs( Group.activePanel.rows ) do
		local id = row.id
		if id and (not collapsed or Group.GroupToolsRaidSlotVisible( n )) then
			if UnitEvents.roleUnit[ row.role ] == id and ((id == player and playerLive) or object.IsExist( id )) then
				if details or threshold > 0 then sampleMember( row, id, kind, n, slow, here, facing, threshold ) end
				if slow and timed then E.Auras.TickGroupBuffTimers( row.auras, now ) end
			else
				-- The roster id can outlive its world object. Clear every
				-- indicator through the same placeholder path as a despawn.
				if kind == "raid" then Group.RefreshRaidSlot( n ) else Group.RefreshPartySlot( n ) end
			end
		end
	end
end
