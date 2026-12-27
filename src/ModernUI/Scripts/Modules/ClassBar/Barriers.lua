-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

local function fmtDamage( n )
	if n >= 1000000 then return string.format( "%.1fM", n / 1000000 ) end
	if n >= 1000    then return string.format( "%.1fK", n / 1000   ) end
	return tostring( n or 0 )
end

-- avatar.GetBarriersInfo returns a 0..BarriersCount-1 table where
-- BarriersCount IS the maximum number of barriers the avatar can hold
-- right now (engine reports inactive slots as entries with damage=0).
-- Normalise to a 1-indexed Lua list and return it alongside the slot
-- count so callers can use #list as the layout cap.
function ClassBar.ReadBarriersList()
	local arr = avatar.GetBarriersInfo()
	if type( arr ) ~= "table" then return {} end
	local list = {}
	-- Engine indexes from 0; walk that range explicitly because ipairs
	-- starts at 1 and would skip arr[0].
	local i = 0
	while type( arr[ i ] ) == "table" do
		list[ i + 1 ] = arr[ i ]
		i = i + 1
	end
	-- Some engine builds use 1-indexed instead — fall back to ipairs if
	-- nothing was found at index 0.
	if #list == 0 then
		for _, e in ipairs( arr ) do
			if type( e ) == "table" then list[ #list + 1 ] = e end
		end
	end
	return list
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

local function ensureBarrierSlots()
	if #ClassBar._barrierSlots >= ClassBar.N_BARRIER_SLOTS then return end
	if not ClassBar.wtClassBar then return end
	local pipTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarPip",  false )
	local txtTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarLine", false )
	if not pipTpl or not txtTpl then return end
	local pipDesc = pipTpl:GetWidgetDesc()
	local txtDesc = txtTpl:GetWidgetDesc()
	if not pipDesc or not txtDesc then return end
	while #ClassBar._barrierSlots < ClassBar.N_BARRIER_SLOTS do
		local i   = #ClassBar._barrierSlots + 1
		local bar = ClassBar.wtClassBar:CreateChildByDesc( pipDesc )
		if not (bar and bar.IsValid and bar:IsValid()) then break end
		bar:SetName("ClassBarBarrierSlot_" .. i)
		bar:SetBackgroundColor(ClassBar.BARRIERS_BG)
		bar:Show(false)
		local fill = bar:CreateChildByDesc( pipDesc )
		if fill and fill.IsValid and fill:IsValid() then
			fill:SetName("ClassBarBarrierFill_" .. i)
			fill:SetBackgroundColor(ClassBar.BARRIERS_FG)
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

-- Lay out the per-barrier row at posY=startY with the given width.
-- Returns vertical pixels consumed (0 if hidden).
--
-- Behaviour:
--   * Slot count = #avatar.GetBarriersInfo(), which the engine reports as
--     "max barriers the avatar can hold right now" (inactive slots come
--     back with damage=0 / remainingTimeMs=0).
--   * Active barriers are sorted ASC by remainingTimeMs and packed into
--     the leftmost slots — leftmost expires soonest. Reserved-but-empty
--     trailing slots show only the dim background so the row width is
--     stable regardless of how many barriers are currently up.
--   * Each slot's width = (full width - gaps) / slotCount, so the row
--     stretches to fill the bar.
--   * Fill fraction = remainingTimeMs / avatar.GetBarriersDelay() — the
--     engine reports the initial duration directly, so no per-slot peak
--     tracking is needed and "damage absorbed" updates that leave
--     remainingTimeMs unchanged just keep the bar shrinking smoothly.
function ClassBar.RefreshBarriers( barW, startY, rawList )
	if ClassBar.AvatarClassName() ~= "PALADIN" then
		ClassBar.DestroyBarrierSlots()
		return 0
	end
	-- rawList is the snapshot refreshClassBar already read for its hasBarriers
	-- probe; reuse it so avatar.GetBarriersInfo() (a C hop + list alloc) runs
	-- once per refresh, not twice. Direct callers pass nothing -> read our own.
	local raw = rawList or ClassBar.ReadBarriersList()
	local slotCount = math.min( #raw, ClassBar.N_BARRIER_SLOTS )
	if slotCount == 0 then
		for _, s in ipairs( ClassBar._barrierSlots ) do
			if s.bar then s.bar:Show(false) end
		end
		return 0
	end

	-- Active list: only entries with damage > 0, sorted soonest-to-expire.
	local active = {}
	for _, e in ipairs( raw ) do
		if (e.damage or 0) > 0 then active[ #active + 1 ] = e end
	end
	if #active == 0 then
		for _, s in ipairs( ClassBar._barrierSlots ) do
			if s.bar then s.bar:Show(false) end
		end
		return 0
	end
	table.sort( active, function( a, b )
		return (a.remainingTimeMs or 0) < (b.remainingTimeMs or 0)
	end )

	ensureBarrierSlots()
	local fullW = barW - ClassBar.PADDING * 2
	local slotW = math.floor( (fullW - (slotCount - 1) * ClassBar.SLOT_GAP) / slotCount )
	if slotW < 1 then slotW = 1 end
	local delay = ClassBar.BarriersDelay()
	local now   = common.GetAbsTimeMs()  -- stamp slot.expiresAt for the native drain countdown
	-- Scale the barrier slot + text heights with the ClassBar height scale
	-- so the paladin barrier row grows in step with the pip rows above it.
	local slotH = math.max( 8, math.floor( ClassBar.BARRIER_SLOT_H * ClassBar._hScale() + 0.5 ) )
	local textH = math.max( 6, math.floor( ClassBar.BARRIER_TEXT_H * ClassBar._hScale() + 0.5 ) )

	for i = 1, ClassBar.N_BARRIER_SLOTS do
		local slot    = ClassBar._barrierSlots[ i ]
		if not slot then break end
		local barrier = (i <= slotCount) and active[ i ] or nil
		if barrier and (barrier.damage or 0) > 0 then
			local cur = barrier.remainingTimeMs or 0
			slot.slotW = slotW
			local p = slot.bar:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = ClassBar.PADDING + (i - 1) * (slotW + ClassBar.SLOT_GAP), ClassBar.PADDING + (i - 1) * (slotW + ClassBar.SLOT_GAP)
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = slotW,  slotH
				slot.bar:SetPlacementPlain(p)
			end
			slot.bar:Show(true)
			local frac   = math.max( 0, math.min( 1, cur / delay ) )
			local startW = math.floor( slotW * frac )
			if slot.fill then
				-- Native drain (pilot): seed the fill, then hand the shrink
				-- (current → 0 over the remaining time) to the engine instead of
				-- resizing it every 10Hz tick. refreshBarriers runs only on
				-- barriers events, so relaunching here re-syncs after an
				-- absorb/re-sort; a fresh ET_RESIZE auto-interrupts the prior one.
				local fp = slot.fill:GetPlacementPlain()
				if type( fp ) == "table" then
					fp.posX, fp.highPosX = 0, 0
					fp.posY, fp.highPosY = 0, 0
					fp.sizeX, fp.sizeY   = startW, slotH
					slot.fill:SetPlacementPlain(fp)
				end
				if cur > 0 and startW > 0 then
					slot.fill:PlayResizeEffect({ sizeX = startW }, { sizeX = 0 }, cur, EA_MONOTONOUS_INCREASE)
				else
					slot.fill:FinishResizeEffect()  -- stop; seeded startW holds
				end
				slot.fill:Show(frac > 0)
			end
			slot.expiresAt = (cur > 0) and (now + cur) or 0
			if slot.text then
				local tp = slot.text:GetPlacementPlain()
				if type( tp ) == "table" then
					tp.posX, tp.highPosX = 0, 0
					tp.posY, tp.highPosY = 0, 0
					tp.sizeX, tp.sizeY   = slotW, textH
					slot.text:SetPlacementPlain(tp)
				end
				slot.text:SetVal("text", userMods.ToWString( fmtDamage( barrier.damage ) ))
				slot.text:Show(true)
			end
			if slot.timeText then
				local tp = slot.timeText:GetPlacementPlain()
				if type( tp ) == "table" then
					tp.posX, tp.highPosX = 0, 0
					tp.posY, tp.highPosY = textH, textH
					tp.sizeX, tp.sizeY   = slotW, textH
					slot.timeText:SetPlacementPlain(tp)
				end
				local tts = string.format( "%.1f", math.max( 0, cur / 1000 ) )
				slot.lastTimeKey = math.floor( cur / 100 ) -- sync classBarOnFrameTick's countdown cache
				slot.timeText:SetVal("text", userMods.ToWString( tts ))
				slot.timeText:Show(true)
			end
		elseif i <= slotCount then
			-- Reserved layout slot but no active barrier — keep the dim
			-- background visible so the row width is stable.
			slot.slotW = slotW
			local p = slot.bar:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = ClassBar.PADDING + (i - 1) * (slotW + ClassBar.SLOT_GAP), ClassBar.PADDING + (i - 1) * (slotW + ClassBar.SLOT_GAP)
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = slotW,  slotH
				slot.bar:SetPlacementPlain(p)
			end
			slot.bar:Show(true)
			if slot.fill then slot.fill:FinishResizeEffect(); slot.fill:Show(false) end
			if slot.text     then slot.text:Show(false) end
			if slot.timeText then slot.timeText:Show(false) end
			slot.expiresAt, slot.lastTimeKey = 0, nil -- slot hidden; reset countdown cache
		else
			if slot.bar  then slot.bar:Show(false) end
			if slot.fill then slot.fill:FinishResizeEffect() end
			slot.expiresAt, slot.lastTimeKey = 0, nil
		end
	end
	return slotH + ClassBar.ROW_GAP
end

-- Static tooltip text per resource — shown on hover when the active class
-- has that resource's bar active. Falls back silently when the locale
-- string is missing (older clients).
ClassBar.TOOLTIP_TEXT_KEY = {
	DruidMana           = "MSG_CLASSBAR_MANA_TOOLTIP",
	StressManaType      = "MSG_CLASSBAR_STRESS_TOOLTIP",
	DemonRage           = "MSG_CLASSBAR_DEMON_RAGE_TOOLTIP",
	MaterielEnergyType  = "MSG_CLASSBAR_STALKER_TOOLTIP",
	EngineerOverheating = "MSG_CLASSBAR_HEAT_TOOLTIP",
	PriestFanaticism    = "MSG_CLASSBAR_FANATICISM_TOOLTIP",
	BloodPool           = "MSG_CLASSBAR_BLOOD_TOOLTIP",
}
