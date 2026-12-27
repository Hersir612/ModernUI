-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group

function Group.ClearDetails( row )
	row.lastDetail = nil
	row.paintedMana, row.accentColor = nil, nil
	row.arrowX, row.arrowY, row.facing = nil, nil, nil
	row.overflow = nil
	Group.Text( row, "detail", nil )
	Group.Text( row, "class", nil )
	Group.Show( row.arrow, false )
	Group.Show( row.accent, false )
	Group.Show( row.mana, false )
end

function Group.GroupToolsSetMember( kind, n, id, member )
	local row = Group.panels[ kind ].rows[ n ]
	if not row then return end
	if Group.hovered == row and (not member or row.id ~= id) then Group.HoverRow( nil ) end
	if row.id ~= id then
		row.id, row.distance, row.shard, row.angle = id, nil, nil, nil
		row.filtered, row.auraOrder, row.auraOrderRank = nil, nil, nil
		row.manaValue, row.wounds, row.health, row.dead = nil, nil, nil, nil
		Group.ClearDetails( row )
	end
	Group.SelectRow( row )
	if not (id and Config.profile.groupFrameDetails) then
		Group.ClearDetails( row )
		return
	end
	local cls = member and member.className
	local showClass = Config.profile.groupFrameClass
	Group.Text( row, "class", showClass and Group.CLASS_MARKS[ cls ] or nil, E.Units.CLASS_CSS[ cls ] )
	if Config.profile.groupFrameShard and row.shard == nil then
		local shard = object.IsPlayer( id ) and unit.GetPlayerShardName( id ) or nil
		row.shard = shard and userMods.FromWString( shard ) or ""
	elseif not Config.profile.groupFrameShard then
		row.shard = nil
	end
end

function Group.Percent( percents, value, limit )
	if type( percents ) == "number" then return math.floor( percents + 0.5 ) end
	if value and limit and limit > 0 then return math.floor( value / limit * 100 + 0.5 ) end
end

function Group.GroupToolsHealth( kind, n, info, dead )
	local row = Group.panels[ kind ].rows[ n ]
	if not row then return end
	row.health, row.dead = not dead and info or nil, dead
end

function Group.GroupToolsRangeDim( kind, n )
	local row = Group.panels[ kind ].rows[ n ]
	if Group.GroupToolsUsesDistance() then
		return row and row.distance and row.distance > Group.RangeThreshold() and (Config.profile.rangeFadeAlpha or 0.55) or 1
	end
end

local function fits( value, width )
	if #value * 7 <= width then return true end
	-- Count UTF-8 continuations only after a lead byte (CP1251 is also shipped).
	local _, continuation = value:gsub( "[\194-\223][\128-\191]", "" )
	return (#value - continuation) * 7 <= width
end

-- Compare displayed values, not the identity of the engine health table.
-- The same row can receive fresh snapshots (or mutate its preview HP) without
-- changing a single character. Width matters because it controls truncation.
local function paintDetailText( row )
	local info = row.health
	local distance = Config.profile.groupFrameDistance and row.distance and math.ceil( row.distance )
	local hp = Config.profile.groupFrameHP and info and Group.Percent( info.valuePercents, info.value, info.limit )
	local absorb = Config.profile.groupFrameAbsorb and info and Group.Percent( info.additionalPercents, info.additionalValue, info.limit )
	local wounds = Config.profile.groupFrameWounds and row.wounds
	local c = row.lastDetail
	if not c then c = {}; row.lastDetail = c
	elseif c.distance == distance and c.hp == hp and c.absorb == absorb and c.wounds == wounds
		and c.dead == row.dead and c.shard == row.shard and c.width == row.detailWidth then return end
	c.distance, c.hp, c.absorb, c.wounds = distance, hp, absorb, wounds
	c.dead, c.shard, c.width = row.dead, row.shard, row.detailWidth

	local detail = row.dead and { L.STATE_DEAD } or {}
	if distance then detail[ #detail + 1 ] = string.format( L.GROUP_METERS, distance ) end
	if hp then detail[ #detail + 1 ] = hp .. "%" end
	if absorb and absorb > 0 then detail[ #detail + 1 ] = "+" .. absorb .. "%" end
	if wounds and wounds > 0 then
		detail[ #detail + 1 ] = "-" .. math.floor( wounds * 100 / (10 + wounds) ) .. "%"
	end
	if row.shard and row.shard ~= "" then detail[ #detail + 1 ] = row.shard end
	local label = table.concat( detail, "  " )
	row.overflow = nil
	if row.detailWidth and not fits( label, row.detailWidth ) then
		row.overflow = label
		while #detail > 1 do
			table.remove( detail )
			label = table.concat( detail, "  " )
			if fits( label, row.detailWidth ) then break end
		end
	end
	Group.Text( row, "detail", #detail > 0 and label or nil, "ColorWhite" )
end

function Group.PaintDetails( row, isFar )
	if not Config.profile.groupFrameDetails then return end
	paintDetailText( row )
	local accent = isFar and Group.RANGE_COLOR or nil
	if row.accent and row.accentColor ~= accent then
		if accent then row.accent:SetBackgroundColor( accent ) end
		row.accentColor = accent
		Group.Show( row.accent, accent ~= nil )
	end
	local mana = Config.profile.groupFrameMana and row.manaValue or 0
	if row.paintedMana ~= mana then
		row.paintedMana = mana
		Group.Show( row.mana, mana > 0 )
		if mana > 0 and row.barW then
			Group.Place( row.mana, 2, row.manaY, math.floor( (row.barW - 4) * math.min( mana, 100 ) / 100 ), 2 )
		end
	end
end

-- Separate sample widgets have no roster entry, click route or DnD binding.
