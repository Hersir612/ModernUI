-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

local function fmtDamage( n )
	if n >= 1000000 then return string.format( "%.1fM", n / 1000000 ) end
	if n >= 1000    then return string.format( "%.1fK", n / 1000   ) end
	return tostring( n or 0 )
end

-- Convert the two different time formats into absolute deadlines once.
-- Contacts with zero duration are permanent. Barrier capacity includes empty slots.
function ClassBar.ReadTimers( name, preview )
	local now = preview and preview.now or common.GetAbsTimeMs()
	local list, capacity = {}, 0
	local function add( label, remaining, duration )
		if not remaining or (remaining <= 0 and duration ~= 0) then return end
		list[ #list + 1 ] = { label = label, duration = duration or remaining,
			expiresAt = duration ~= 0 and now + remaining or 0 }
	end
	if preview then
		local contact = name == "PsionicContacts"
		add( contact and L.CLASS_CONTACT or "1.8K", 6000 - now % 6000, 6000 )
		add( contact and L.CLASS_CRUDE or "920", 9000 - now % 9000, 9000 )
		if name == "Barriers" then capacity = 3 end
	elseif name == "PsionicContacts" then
		for kind, contact in pairs( avatar.GetPsionicContacts() or {} ) do
			local label = kind == PSIONIC_CONTACT_CRUDE and L.CLASS_CRUDE or L.CLASS_CONTACT
			if contact.unitId and object.IsExist( contact.unitId ) then
				local target = userMods.FromWString( object.GetName( contact.unitId ) )
				if target ~= "" then label = target end
			end
			add( label, contact.remainingMs or 0, contact.durationMs )
		end
	else
		local entries = avatar.GetBarriersInfo()
		local delay = entries and avatar.GetBarriersDelay()
		for _, entry in pairs( entries or {} ) do
			capacity = capacity + 1
			local damage = tonumber( entry.damage )
			if damage and damage > 0 then
				add( fmtDamage( damage ), tonumber( entry.remainingTimeMs ),
					delay and delay > 0 and delay or nil )
			end
		end
	end
	if #list == 0 then return end
	table.sort( list, function( a, b )
		if a.expiresAt == b.expiresAt then return a.label < b.label end
		return a.expiresAt < b.expiresAt
	end )
	return { slots = list, capacity = capacity }
end

function ClassBar.DestroyBarrierSlots()
	for _, s in ipairs( ClassBar._barrierSlots ) do
		if s.timeText and s.timeText.IsValid and s.timeText:IsValid() then s.timeText:DestroyWidget() end
		if s.text     and s.text.IsValid     and s.text:IsValid()     then s.text:DestroyWidget() end
		if s.fill     and s.fill.IsValid     and s.fill:IsValid()     then s.fill:DestroyWidget() end
		if s.bar      and s.bar.IsValid      and s.bar:IsValid()      then s.bar:DestroyWidget() end
	end
	ClassBar._barrierSlots = {}
end

local function ensureBarrierSlots( count )
	if #ClassBar._barrierSlots >= count then return end
	if not ClassBar.wtClassBar then return end
	local pipTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarPip",  false )
	local txtTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarLine", false )
	if not pipTpl or not txtTpl then return end
	local pipDesc = pipTpl:GetWidgetDesc()
	local txtDesc = txtTpl:GetWidgetDesc()
	if not pipDesc or not txtDesc then return end
	while #ClassBar._barrierSlots < count do
		local i   = #ClassBar._barrierSlots + 1
		local bar = ClassBar.wtClassBar:CreateChildByDesc( pipDesc )
		if not (bar and bar.IsValid and bar:IsValid()) then break end
		bar:SetName("ClassBarBarrierSlot_" .. i)
		bar:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.55 })
		bar:Show(false)
		local fill = bar:CreateChildByDesc( pipDesc )
		if fill and fill.IsValid and fill:IsValid() then
			fill:SetName("ClassBarBarrierFill_" .. i)
		end
		local text = bar:CreateChildByDesc( txtDesc )
		if text and text.IsValid and text:IsValid() then
			text:SetName("ClassBarBarrierText_" .. i)
			text:SetPriority(30)  -- above the fill panel
			ClassBar.ApplyClassBarFont( text )
		end
		local timeText = bar:CreateChildByDesc( txtDesc )
		if timeText and timeText.IsValid and timeText:IsValid() then
			timeText:SetName("ClassBarBarrierTime_" .. i)
			timeText:SetPriority(30)
			ClassBar.ApplyClassBarFont( timeText )
		end
		ClassBar._barrierSlots[ i ] = {
			bar = bar, fill = fill, text = text, timeText = timeText, slotW = 0,
		}
	end
end

local function place( widget, x, y, w, h )
	local p = widget:GetPlacementPlain()
	p.posX, p.highPosX, p.posY, p.highPosY = x, x, y, y
	p.sizeX, p.sizeY = w, h
	widget:SetPlacementPlain( p )
end

local function countdown( slot, remaining )
	local key = math.ceil( remaining / 100 )
	if slot.lastTimeKey == key then return end
	slot.lastTimeKey = key
	slot.timeText:SetVal( "text", userMods.ToWString( string.format( "%.1f", key / 10 ) ) )
end

-- Reuse the same template and native resize animation for every timed resource.
function ClassBar.RefreshBarriers( width, startY, name, info )
	if not info then
		if ClassBar._barrierSlots[ 1 ] then ClassBar.DestroyBarrierSlots() end
		return 0
	end
	local count = math.max( info.capacity, #info.slots )
	ensureBarrierSlots( count )
	local gap = ClassBar.SLOT_GAP
	local columns = math.min( count, math.max( 1, math.floor( width / 52 ) ) )
	local slotW = math.floor( (width - (columns - 1) * gap) / columns )
	local textH = math.max( ClassBar._fontSize() + 2, math.floor( ClassBar.BARRIER_TEXT_H * ClassBar._hScale() + 0.5 ) )
	local slotH = textH * 2
	local color = ClassBar.ResourceColor( ClassBar.displayClass, name )
	local now = common.GetAbsTimeMs()
	for i, slot in ipairs( ClassBar._barrierSlots ) do
		local timer = info.slots[ i ]
		slot.lastTimeKey, slot.expiresAt = nil, timer and timer.expiresAt or 0
		slot.bar:Show( i <= count )
		if slot.fill then slot.fill:FinishResizeEffect(); slot.fill:Show( timer ~= nil ) end
		if slot.text then slot.text:Show( timer ~= nil ) end
		if slot.timeText then slot.timeText:Show( slot.expiresAt > 0 ) end
		if i <= count then
			place( slot.bar, ClassBar.PADDING + (i - 1) % columns * (slotW + gap),
				startY + math.floor( (i - 1) / columns ) * (slotH + gap), slotW, slotH )
		end
		if timer then
			local remaining = math.max( 0, timer.expiresAt - now )
			local frac = timer.duration > 0 and math.min( 1, remaining / timer.duration ) or 1
			local startW = math.max( 1, math.floor( slotW * frac ) )
			if slot.fill then
				slot.fill:SetBackgroundColor( color )
				place( slot.fill, 0, 0, startW, slotH )
				if remaining > 0 then
					slot.fill:PlayResizeEffect({ sizeX = startW }, { sizeX = 0 }, remaining, EA_MONOTONOUS_INCREASE)
				end
			end
			if slot.text then
				place( slot.text, 0, 0, slotW, textH )
				slot.text:SetVal( "text", userMods.ToWString( timer.label ) )
			end
			if slot.timeText and timer.expiresAt > 0 then
				place( slot.timeText, 0, textH, slotW, textH )
				countdown( slot, remaining )
			end
		end
	end
	return math.ceil( count / columns ) * (slotH + gap) - gap
end

function ClassBar.TickBarriers( now )
	for _, slot in ipairs( ClassBar._barrierSlots ) do
		if slot.expiresAt > 0 then
			if slot.expiresAt <= now then
				ClassBar.ExpireTimers( now )
				return
			end
			if slot.timeText then countdown( slot, slot.expiresAt - now ) end
		end
	end
end

ClassBar.TOOLTIP_TEXT_KEY = {
	StalkerWounds       = "WOUND_TOOLTIP",
	DruidMana           = "MSG_CLASSBAR_MANA_TOOLTIP",
	StressManaType      = "MSG_CLASSBAR_STRESS_TOOLTIP",
	DemonRage           = "MSG_CLASSBAR_DEMON_RAGE_TOOLTIP",
	MaterielEnergyType  = "MSG_CLASSBAR_STALKER_TOOLTIP",
	EngineerOverheating = "MSG_CLASSBAR_HEAT_TOOLTIP",
	PriestZeal          = "MSG_CLASSBAR_FANATICISM_TOOLTIP",
	BloodPool           = "MSG_CLASSBAR_BLOOD_TOOLTIP",
}
