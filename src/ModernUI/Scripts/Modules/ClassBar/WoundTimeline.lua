-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local floor, ceil = math.floor, math.ceil
local URGENT = { r = 1, g = 0.95, b = 0.69, a = 1 }
local PROTECTED = { r = 0.44, g = 1, b = 0.75, a = 1 }

local function place( widget, x, y, w, h )
	widget:SetPlacementPlain( { posX = x, posY = y, sizeX = w, sizeY = h } )
end

local function clone( parent, desc, name )
	local widget = parent:CreateChildByDesc( desc )
	widget:SetName( name )
	return widget
end

-- The game can display numeric character references literally. Put the
-- complete label in the value, including any prefix.
local function format( widget, font, align, color )
	widget:SetFormat( userMods.ToWString( string.format(
		'<body alignx="%s" shadow="1" fontsize="%d" color="%s"><r name="text"/></body>',
		align, font, color or "0xffffffff" ) ) )
end

local function label( parent, desc, name )
	local w = clone( parent, desc, name )
	w:SetPriority( 30 )
	w:Show( false )
	return w
end

local function create( preview )
	local bar = ClassBar.wtClassBar
	local pip = bar:GetChildChecked( "ClassBarPip", false ):GetWidgetDesc()
	local line = bar:GetChildChecked( "ClassBarLine", false ):GetWidgetDesc()
	local panel = clone( bar, pip, "ClassBarBarBg_StalkerWounds" )
	local function layer( name, priority, color )
		local w = clone( panel, pip, name )
		w:SetTransparentInput( true )
		w:SetPriority( priority )
		w:SetBackgroundColor( color )
		return w
	end
	local row = {
		panel = panel, preview = preview, profile = E.Config.profile,
		marker = bar:GetChildChecked( "WoundMarker", false ):GetWidgetDesc(),
		line = line, active = {}, free = {}, created = 0,
		danger = layer( "FinalFifth", 12, { r = 0.75, g = 0.08, b = 0.05, a = 0.30 } ),
		track = layer( "Track", 13, { r = 1, g = 1, b = 1, a = 0.35 } ),
		cover = layer( "Protection", 14, { r = 0.3, g = 1, b = 0.67, a = 0.88 } ),
		incoming = label( panel, line, "Incoming" ),
		total = label( panel, line, "Total" ),
		reduction = label( panel, line, "Reduction" ),
	}
	row.cover:Show( false )
	panel:SetBackgroundColor( { r = 0, g = 0, b = 0, a = 0.50 } )
	panel:Show( true )
	ClassBar.timeline = row
	return row
end

local function acquire( row )
	local slot = table.remove( row.free )
	if slot then return slot end
	row.created = row.created + 1
	local root = clone( row.panel, row.marker, "Wound_" .. row.created )
	local gem = root:GetChildChecked( "ClassBarPip", false )
	gem:SetTransparentInput( true )
	gem:Rotate( math.pi / 4 )
	return { root = root, gem = gem, count = label( root, row.line, "Count" ) }
end

local function release( row, id )
	local slot = row.active[ id ]
	row.active[ id ] = nil
	slot.root:FinishMoveEffect()
	slot.root:Show( false )
	slot.expiresAt, slot.style = nil, nil
	row.free[ #row.free + 1 ] = slot
end

function ClassBar.ResetWoundTimeline()
	local row = ClassBar.timeline
	if not row then return end
	ClassBar.ClearClassBarHover( "StalkerWounds" )
	for id in pairs( row.active ) do release( row, id ) end
	row.cover:FinishResizeEffect()
	row.panel:DestroyWidget()
	ClassBar.timeline = nil
end

local function layout( row, width, startY, font, height )
	-- Leave space for the count even at the rightmost deadline. The scale
	-- stays fixed when a single hit turns into a group, or the pool empties.
	row.width, row.font, row.height = width, font, height
	row.head = font + 5
	row.lane = math.max( height, font + 7 )
	row.size = row.head + row.lane
	row.diameter = math.min( font + 5, ceil( width / 4 ) )
	row.badge = math.min( ceil( font * 2.3 ) + 2, floor( width * 0.45 ) )
	row.span = width - row.diameter - row.badge
	row.origin = floor( row.diameter / 2 )
	place( row.panel, ClassBar.PADDING, startY, width, row.size )
	place( row.danger, row.origin, row.head, ceil( row.span / 5 ), row.lane )
	place( row.track, row.origin, row.head + floor( row.lane / 2 ) - 1, row.span, 2 )
end

local function number( value )
	if value >= 999950 then return string.format( "%.1fM", value / 1000000 ) end
	if value >= 10000 then return string.format( "%.1fK", value / 1000 ) end
	if value >= 1000 then return string.format( "%d %03d", floor( value / 1000 ), value % 1000 ) end
	return tostring( value )
end

local function countdown( row, remaining )
	local key = ceil( remaining / 100 )
	if row.timeKey == key then return end
	row.timeKey = key
	local time = string.format( L.WOUND_SECONDS, floor( key / 10 ), key % 10 )
	row.incoming:SetVal( "text", userMods.ToWString( row.prefix .. time ) )
end

local function header( row, now )
	local info = row.info
	local first, will = info.entries[ 1 ], info.protection
	local nextDamage, total, saved = ClassBar.WoundForecast( info )
	local damage, sum = number( nextDamage ), number( total )
	local percent = will and saved > 0 and ("-" .. will.percent .. "%")
	local font, width = row.font, row.width - 4
	-- Estimate only ASCII digits here. Spaces, the slash and decimal
	-- separator are narrower. Reserve the longest timer for this hit.
	local seconds = first and ceil( (first.expiresAt - now) / 1000 ) or 0
	local em = #tostring( seconds ) * 0.65 + 1.95
	local prefix = row.counters and (damage .. L.WOUND_SEPARATOR) or ""
	if row.counters then em = em + #damage * 0.65 + 0.95 end
	-- Keep the total alongside the protection percentage when a small
	-- adjustment fits all three labels without changing the row height.
	if row.counters and percent then
		local all = em + #percent * 0.65 + #sum * 0.62
		local compactFont = floor( (width - 10) / all )
		if compactFont >= math.max( 8, font - 2 ) then font = math.min( font, compactFont ) end
	end
	if row.headerFont ~= font then
		format( row.total, font, "right" )
		format( row.reduction, font, "center", "0xff70ffbe" )
		row.headerFont = font
	end
	if row.counters and ceil( em * font ) + 3 > width then
		local compact = damage:gsub( " ", "" )
		prefix = compact .. " "
		em = em - (#damage - #compact) * 0.65 - 0.60
	end
	local fit = floor( (width - 3) / em )
	if fit < 6 then
		prefix, em = "", #tostring( seconds ) * 0.65 + 1.95
		fit = floor( (width - 3) / em )
	end
	local small = math.max( 6, math.min( font, fit ) )
	local left = first and math.min( width, ceil( em * small ) + 3 ) or 0
	local mid = percent and ceil( #percent * font * 0.65 ) + 2 or 0
	local right = ceil( #sum * 0.62 * font ) + 3
	local showPercent = row.counters and percent and left + mid <= width
	if not showPercent then mid = 0 end
	local showTotal = row.counters and first and left + mid + right <= width
	row.total:Show( showTotal or false )
	row.reduction:Show( showPercent or false )
	row.incoming:Show( first ~= nil )
	row.timeKey = nil
	if first then
		if small ~= row.incomingFont then
			format( row.incoming, small, "left" )
			row.incomingFont = small
		end
		row.prefix = prefix
		place( row.incoming, 2, 0, left, row.head )
		countdown( row, first.expiresAt - now )
	end
	if showTotal then
		-- Both localized labels have five letters. Keep just the number on
		-- narrow bars, without counting the bytes of a Russian Lua string.
		local title = ceil( 3.5 * font )
		if left + mid + right + title <= width then
			sum, right = L.WOUND_TOTAL .. " " .. sum, right + title
		end
		place( row.total, width + 2 - right, 0, right, row.head )
		row.total:SetVal( "text", userMods.ToWString( sum ) )
	end
	if showPercent and percent then
		local available = width - left - (showTotal and right or 0)
		local amount = " (-" .. number( saved ) .. ")"
		if mid + ceil( #amount * font * 0.65 ) <= available then percent = percent .. amount end
		place( row.reduction, left + 2, 0, available, row.head )
		row.reduction:SetVal( "text", userMods.ToWString( percent ) )
	end
	row.nextDamage, row.totalDamage, row.saved = nextDamage, total, saved
end

local function distance( row, remaining )
	return math.min( row.span, floor( remaining * row.span / row.info.duration + 0.5 ) )
end

local function cover( row, now )
	local will = row.info.protection
	row.cover:FinishResizeEffect()
	row.coverAt = nil
	row.cover:Show( will ~= nil )
	if not will then return end
	local remaining = will.expiresAt - now
	local size = math.max( 1, distance( row, remaining ) )
	place( row.cover, row.origin, row.head + floor( row.lane / 2 ) - 2, size, 4 )
	if remaining > row.duration then row.coverAt = will.expiresAt - row.duration
	else row.cover:PlayResizeEffect( nil, { sizeX = 0 }, remaining, EA_MONOTONOUS_INCREASE ) end
end

-- The gaps between deadlines are constant while the markers travel. Compare
-- against each group's first hit, reserving room for a badge once it forms.
local function regroup( row, now, rescale )
	local info, groups, used = row.info, {}, {}
	-- After a duration cut, old wounds may still be beyond the new scale.
	-- Keep them together on the right until they can enter or separate.
	local group, edge = nil, now + info.duration
	row.regroupAt = nil
	for _, entry in ipairs( info.entries ) do
		local spacing = group and (row.diameter + (group.n > 1 and row.badge or 0))
		local gap = group and (math.min( edge, entry.expiresAt ) - group.first.expiresAt) * row.span / info.duration
		if group and gap < spacing then
			if entry.expiresAt > edge and not row.regroupAt then
				row.regroupAt = group.first.expiresAt - info.duration + ceil( spacing * info.duration / row.span )
			end
			group.n, group.last = group.n + 1, entry.expiresAt
		else
			group = { first = entry, last = entry.expiresAt, n = 1 }
			groups[ #groups + 1 ] = group
			used[ entry.internalId ] = true
			if entry.expiresAt > edge then row.regroupAt = entry.expiresAt - info.duration end
		end
	end
	for id in pairs( row.active ) do
		if not used[ id ] then release( row, id ) end
	end
	for _, g in ipairs( groups ) do
		local id, deadline = g.first.internalId, g.first.expiresAt
		local slot = row.active[ id ] or acquire( row )
		row.active[ id ] = slot
		local remaining = deadline - now
		local waiting = remaining > info.duration
		if rescale or slot.expiresAt ~= deadline or slot.waiting ~= waiting then
			local x = distance( row, remaining )
			slot.root:FinishMoveEffect()
			place( slot.root, x, row.head, row.diameter + row.badge, row.lane )
			slot.size = nil
			place( slot.count, row.diameter, 0, row.badge, row.lane )
			slot.badgeTint = nil
			slot.root:Show( true )
			if not waiting then
				slot.root:PlayMoveEffect( { posX = x }, { posX = 0 }, remaining, EA_MONOTONOUS_INCREASE )
			end
			slot.expiresAt, slot.waiting = deadline, waiting
		end
		slot.count:Show( g.n > 1 )
		slot.n, slot.last = g.n, g.last
	end
	row.entries = info.entries
end

local function style( row, slot, first, now )
	local will = row.info.protection
	local urgent = first and slot.expiresAt - now < 1000
	local tint = urgent and URGENT or (will and slot.expiresAt < will.expiresAt and PROTECTED or row.tint)
	-- Allow room for the diagonal of the rotated square.
	local size = floor( row.diameter * (first and 0.62 or 0.42) )
	if slot.n > 1 then
		local mixed = will and slot.expiresAt < will.expiresAt and slot.last >= will.expiresAt
		local badgeTint = mixed and "0xffffcc66" or "0xffffffff"
		if slot.badgeTint ~= badgeTint then
			format( slot.count, math.min( row.font, floor( row.badge / 2.2 ) ), "left", badgeTint )
			slot.badgeTint, slot.badgeNumber = badgeTint, nil
		end
		if slot.badgeNumber ~= slot.n then
			slot.count:SetVal( "text", userMods.ToWString( "x" .. slot.n ) )
			slot.badgeNumber = slot.n
		end
	end
	if slot.size ~= size then
		place( slot.gem, floor( (row.diameter - size) / 2 ), floor( (row.lane - size) / 2 ), size, size )
		slot.size = size
	end
	if slot.style ~= tint then
		slot.gem:SetBackgroundColor( tint )
		slot.style = tint
	end
end

function ClassBar.UpdateWoundTimeline( info, now, rescale )
	local row = ClassBar.timeline
	if not row or row.info ~= info then return end
	if rescale or row.entries ~= info.entries or (row.regroupAt and row.regroupAt <= now) then
		regroup( row, now, rescale )
	end
	local first = info.entries[ 1 ]
	for id, slot in pairs( row.active ) do style( row, slot, id == first.internalId, now ) end
	local deadline = info.protection and info.protection.expiresAt
	if rescale or row.protectedUntil ~= deadline or (row.coverAt and row.coverAt <= now) then
		cover( row, now )
		row.protectedUntil = deadline
	end
	header( row, now )
end

function ClassBar.RefreshWoundTimeline( width, startY, info, preview )
	local row = ClassBar.timeline
	if row and (not info or row.preview ~= preview or row.profile ~= E.Config.profile) then
		ClassBar.ResetWoundTimeline()
		row = nil
	end
	if not info then return 0 end
	row = row or create( preview )
	local now = common.GetAbsTimeMs()
	local expired = ClassBar.ExpireWounds( info, now )
	local font, height = ClassBar._fontSize(), ClassBar.EffPipH()
	local resize = width ~= row.width or height ~= row.height or font ~= row.font
	local rescale = resize or row.duration ~= info.duration
	if resize then layout( row, width, startY, font, height )
	elseif row.startY ~= startY then row.panel:SetPlacementPlain( { posY = startY } ) end
	row.startY = startY
	local c = ClassBar.ResourceColor( "STALKER", "StalkerWounds" )
	local tint = row.tint
	if not tint or tint.r ~= c.r or tint.g ~= c.g or tint.b ~= c.b or tint.a ~= c.a then
		tint = E.Formatting.DeepCopy( c )
	end
	local counters = ClassBar.Setting( "classBarShowCount" ) ~= false
	if rescale or expired or row.info ~= info or counters ~= row.counters or tint ~= row.tint then
		row.info, row.duration, row.counters, row.tint = info, info.duration, counters, tint
		ClassBar.UpdateWoundTimeline( info, now, rescale )
	end
	return row.size
end

function ClassBar.TickWounds( now )
	local row, live = ClassBar.timeline, ClassBar.resources.StalkerWounds
	if live and (not row or row.info ~= live) then ClassBar.ExpireWounds( live, now ) end
	if not row then return end
	local info = row.info
	if ClassBar.ExpireWounds( info, now ) or (row.regroupAt and row.regroupAt <= now)
		or (row.coverAt and row.coverAt <= now) then
		ClassBar.UpdateWoundTimeline( info, now )
		return
	end
	local first = info.entries[ 1 ]
	if first then
		countdown( row, first.expiresAt - now )
		style( row, row.active[ first.internalId ], true, now )
	end
end
