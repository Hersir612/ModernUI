-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Config = E.Config

function ClassBar.DestroyRow( row )
	if not row then return end
	for _, t in ipairs( row.pipTexts or {} ) do
		if t and t.IsValid and t:IsValid() then t:DestroyWidget() end
	end
	for _, pip in ipairs( row.pips or {} ) do
		if pip and pip.IsValid and pip:IsValid() then
			pip:Show(false)
			pip:DestroyWidget()
		end
	end
	-- Continuous-bar widgets, if any.
	for _, d in ipairs( row.barDividers or {} ) do
		if d and d.IsValid and d:IsValid() then d:DestroyWidget() end
	end
	if row.barText and row.barText.IsValid and row.barText:IsValid() then row.barText:DestroyWidget() end
	if row.barFill and row.barFill.IsValid and row.barFill:IsValid() then row.barFill:DestroyWidget() end
	if row.barBg   and row.barBg.IsValid   and row.barBg:IsValid()   then row.barBg:DestroyWidget() end
end

-- Continuous-bar row: one wide BG panel + a fill panel whose width tracks
-- value/maxValue + a centred numeric overlay. Used for stress-style
-- resources where the value is a smooth scale, not discrete stacks.
local function makeBarRow( varName, startY, pipH )
	if not ClassBar.wtClassBar then return nil end
	local pipTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarPip",  false )
	local txtTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarLine", false )
	if not pipTpl or not txtTpl then return nil end
	local pipDesc = pipTpl:GetWidgetDesc()
	local txtDesc = txtTpl:GetWidgetDesc()
	if not pipDesc or not txtDesc then return nil end
	local color = ClassBar.VAR_COLOR[ varName ] or { r = 0.7, g = 0.7, b = 0.7, a = 0.95 }
	local row   = { kind = "bar", color = color, colorNeg = ClassBar.VAR_COLOR_NEG[ varName ],
	                startY = startY, pipH = pipH }
	row.barBg = ClassBar.wtClassBar:CreateChildByDesc( pipDesc )
	if row.barBg then
		row.barBg:SetName("ClassBarBarBg_" .. varName)
		row.barBg:SetBackgroundColor(ClassBar.FadedColor( color ))
		row.barBg:Show(true)
		row.barFill = row.barBg:CreateChildByDesc( pipDesc )
		if row.barFill then
			row.barFill:SetName("ClassBarBarFill_" .. varName)
			row.barFill:SetBackgroundColor(color)
		end
		-- Optional segment dividers. Spec is either a number N (N-1 equal
		-- splits) or a list of explicit fractions, e.g. {0.5, 0.8}.
		local segSpec   = ClassBar.VAR_BAR_SEGMENTS[ varName ]
		local fractions = {}
		if type( segSpec ) == "number" then
			for k = 1, segSpec - 1 do fractions[ k ] = k / segSpec end
		elseif type( segSpec ) == "table" then
			for k, f in ipairs( segSpec ) do fractions[ k ] = f end
		end
		row.barDividerFractions = fractions
		row.barDividers = {}
		for k, _f in ipairs( fractions ) do
			local d = row.barBg:CreateChildByDesc( pipDesc )
			if d and d.IsValid and d:IsValid() then
				d:SetName("ClassBarBarDivider_" .. varName .. "_" .. k)
				d:SetPriority(25)
				d:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.55 })
				row.barDividers[ k ] = d
			end
		end
		row.barText = row.barBg:CreateChildByDesc( txtDesc )
		if row.barText then
			row.barText:SetName("ClassBarBarText_" .. varName)
			row.barText:SetPriority(30)
			ClassBar.ApplyClassBarFont( row.barText )
		end
	end
	return row
end

function ClassBar.PaintBarRow( row, info, fullW )
	if not row or not row.barBg then return end
	local val = (type( info ) == "table" and info.value)    or 0
	local max = (type( info ) == "table" and info.maxValue) or 1
	local min = (type( info ) == "table" and info.minValue) or 0
	-- Dirty-check (mirrors _absorbCache): a steady bar costs one comparison
	-- per tick instead of re-placing the bg, every divider and the text. The
	-- bg/divider/text placement depends only on fullW (re-layout); the fill
	-- width/colour and numeric text depend on val/max/min. Caches live on the
	-- row, so a rebuild (fresh row table) auto-invalidates. Matters for the
	-- stalker cartridge belt: 24 dividers repainted on every shot.
	local layoutChanged = (row.lastFullW ~= fullW)
	local valueChanged  = (row.lastVal ~= val or row.lastMax ~= max or row.lastMin ~= min)
	if not layoutChanged and not valueChanged then return end
	-- Range-aware fill: (val - min) / (max - min). Handles bipolar
	-- variables like engineer heat where minValue can be negative
	-- (val=min → empty, val=0 → ~50%, val=max → full).
	local span = max - min
	if span <= 0 then span = 1 end
	local frac = math.max( 0, math.min( 1, (val - min) / span ) )
	local rowY = row.startY or ClassBar.PADDING
	local pipH = row.pipH   or ClassBar.PIP_H
	if layoutChanged then
		local p = row.barBg:GetPlacementPlain()
		if type( p ) == "table" then
			p.posX, p.highPosX = ClassBar.PADDING, ClassBar.PADDING
			p.posY, p.highPosY = rowY,    rowY
			p.sizeX, p.sizeY   = fullW,   pipH
			row.barBg:SetPlacementPlain(p)
		end
	end
	if row.barFill then
		local targetW = math.floor( fullW * frac )
		-- A value change on an already-visible fill with unchanged layout hands
		-- the width transition to the engine (mirrors Bars.lua setFillPercent;
		-- start=nil continues from the current animated width). First paint,
		-- re-layout, smoothbars off or a hide/show edge snap instead — after
		-- FinishResizeEffect, or a still-running effect would keep overwriting
		-- the snapped size.
		if Config.profile and Config.profile.smoothbars and not layoutChanged
				and row.fillShown and targetW > 0 then
			row.barFill:PlayResizeEffect(nil, { sizeX = targetW }, ClassBar.SMOOTH_FILL_MS, EA_MONOTONOUS_INCREASE)
		else
			row.barFill:FinishResizeEffect()
			local fp = row.barFill:GetPlacementPlain()
			if type( fp ) == "table" then
				fp.posX, fp.highPosX = 0, 0
				fp.posY, fp.highPosY = 0, 0
				fp.sizeX, fp.sizeY   = targetW, pipH
				row.barFill:SetPlacementPlain(fp)
			end
		end
		-- Swap to the cold colour when val is negative (engineer heat).
		local fillColor = (val < 0 and row.colorNeg) or row.color
		row.barFill:SetBackgroundColor(fillColor)
		row.barFill:Show(frac > 0)
		row.fillShown = frac > 0
	end
	if layoutChanged and row.barDividers then
		local fractions = row.barDividerFractions or {}
		for k, d in ipairs( row.barDividers ) do
			if d and d.IsValid and d:IsValid() then
				local frac_k = fractions[ k ] or (k / (#row.barDividers + 1))
				local x = math.floor( fullW * frac_k ) - 1
				local dp = d:GetPlacementPlain()
				if type( dp ) == "table" then
					dp.posX, dp.highPosX = x, x
					dp.posY, dp.highPosY = 0, 0
					dp.sizeX, dp.sizeY   = 2, pipH
					d:SetPlacementPlain(dp)
				end
				d:Show(true)
			end
		end
	end
	if row.barText then
		if layoutChanged then
			local tp = row.barText:GetPlacementPlain()
			if type( tp ) == "table" then
				tp.posX, tp.highPosX = 0, 0
				tp.posY, tp.highPosY = 0, 0
				tp.sizeX, tp.sizeY   = fullW, pipH
				row.barText:SetPlacementPlain(tp)
			end
		end
		row.barText:SetVal("text", userMods.ToWString( string.format( "%d / %d", val, max ) ))
		row.barText:Show(true)
	end
	row.lastVal, row.lastMax, row.lastMin, row.lastFullW = val, max, min, fullW
end

local function makeRow( varName, startY, maxPips, pipWOverride )
	if not ClassBar.wtClassBar then return nil end
	local pipH = ClassBar.EffPipH( varName )
	if ClassBar.RenderKind( varName ) == "bar" then
		return makeBarRow( varName, startY, pipH )
	end
	local pipTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarPip", false )
	if not pipTpl then return nil end
	local pipDesc = pipTpl:GetWidgetDesc()
	if not pipDesc then return nil end
	-- Optional stack-number text overlay per pip (toggled by
	-- settings.classBarShowCount). Use the same WidgetTextView template the
	-- barrier slots use; clone one per pip.
	local txtTpl  = ClassBar.wtClassBar:GetChildChecked( "ClassBarLine", false )
	local txtDesc = txtTpl and txtTpl:GetWidgetDesc() or nil
	local color   = ClassBar.VAR_COLOR[ varName ] or { r = 0.7, g = 0.7, b = 0.7, a = 0.95 }
	local pipW    = ClassBar.EffPipW( varName, pipWOverride )
	local groupSz = ClassBar.VAR_PIP_GROUP_SIZE[ varName ] or 0
	local groupG  = ClassBar.VAR_PIP_GROUP_GAP[ varName ]  or 0
	local row     = { pips = {}, pipTexts = {}, maxValue = maxPips, color = color,
	                  pipW = pipW, pipH = pipH, startY = startY,
	                  groupSize = groupSz, groupGap = groupG }
	-- Narrow pips (≲30px) can't host a 2-digit numeric overlay legibly;
	-- skip the count badge there. The user reads the value from the bar.
	local wantCountOverlay = pipW >= 30
	for j = 1, math.min( maxPips, ClassBar.MAX_PIPS ) do
		local pip = ClassBar.wtClassBar:CreateChildByDesc( pipDesc )
		if pip and pip.IsValid and pip:IsValid() then
			pip:SetName("ClassBarPip_" .. varName .. "_" .. j)
			-- Extra gap at each completed group boundary.
			local extraGap = 0
			if groupSz > 0 then
				extraGap = math.floor( (j - 1) / groupSz ) * groupG
			end
			local px = ClassBar.PADDING + (j - 1) * (pipW + ClassBar.PIP_GAP) + extraGap
			local p = pip:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = px, px
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = pipW, pipH
				pip:SetPlacementPlain(p)
			end
			pip:SetBackgroundColor(ClassBar.FadedColor( color ))
			pip:Show(true)
			row.pips[ j ] = pip

			-- Only the leftmost pip gets a count-text overlay (when wide
			-- enough). The row already conveys the stack count via filled
			-- pips, so show one running total here.
			if j == 1 and wantCountOverlay and txtDesc then
				local txt = pip:CreateChildByDesc( txtDesc )
				if txt and txt.IsValid and txt:IsValid() then
					txt:SetName("ClassBarPipText_" .. varName)
					txt:SetPriority(30)
					ClassBar.ApplyClassBarFont( txt )
					local tp = txt:GetPlacementPlain()
					if type( tp ) == "table" then
						tp.posX, tp.highPosX = 0, 0
						tp.posY, tp.highPosY = 0, 0
						tp.sizeX, tp.sizeY   = pipW, pipH
						txt:SetPlacementPlain(tp)
					end
					row.pipTexts[ 1 ] = txt
				end
			end
		end
	end
	return row
end

function ClassBar.PaintRow( row, value )
	if not row or not row.pips then return end
	-- Dirty-check (mirrors _absorbCache): one comparison per tick instead of a
	-- SetBackgroundColor on every pip + a text SetVal/Show, on classes where a
	-- single event repaints a whole row (priest: up to 15 faith pips on each
	-- Faith/Zeal tick). Keyed on (value, showCount): value drives the pip fill
	-- and the count text, classBarShowCount drives the overlay visibility.
	-- row.color is a VAR_COLOR constant fixed at makeRow with no runtime mutation
	-- site, so a colour change can only arrive via a rebuild -- which hands back
	-- a fresh row table (lastPaintedValue = nil), re-running the full paint.
	local v         = value or 0
	local showCount = Config.profile and Config.profile.classBarShowCount ~= false
	if row.lastPaintedValue == v and row.lastShowCount == showCount then return end
	for j, pip in ipairs( row.pips ) do
		if pip and pip.IsValid and pip:IsValid() then
			local color = (j <= v) and row.color or ClassBar.FadedColor( row.color )
			pip:SetBackgroundColor(color)
		end
	end
	-- Single count overlay on the leftmost pip.
	local txt = row.pipTexts and row.pipTexts[ 1 ]
	if txt and txt.IsValid and txt:IsValid() then
		if showCount then
			txt:SetVal("text", userMods.ToWString( tostring( v ) ))
			txt:Show(true)
		else
			txt:Show(false)
		end
	end
	row.lastPaintedValue, row.lastShowCount = v, showCount
end

function ClassBar.RebuildAllRows( vars, infos )
	-- Destroy any old rows the previous spec/character had.
	for varName, row in pairs( ClassBar._rows ) do
		ClassBar.DestroyRow( row )
		ClassBar._rows[ varName ] = nil
	end
	-- For classes opted into dynamic pip width (mage, necromancer), compute
	-- one shared pip width across all pip-kind rows: take the widest pip
	-- count, fit it into the per-class target inner width from
	-- DYNAMIC_PIP_CLASSES. Rows with smaller counts stay proportionally
	-- shorter but share the same pip size, keeping the bar compact.
	local pipWOverride = nil
	local targetInnerW = ClassBar.DYNAMIC_PIP_CLASSES[ ClassBar.AvatarClassName() ]
	if targetInnerW then targetInnerW = math.floor( targetInnerW * ClassBar._wScale() + 0.5 ) end
	if targetInnerW then
		local maxN = 0
		for _, varName in ipairs( vars ) do
			local info = infos[ varName ]
			if type( info ) == "table" and ClassBar.RenderKind( varName ) ~= "bar" then
				local mv = (info.maxValue and info.maxValue > 0) and info.maxValue
				if mv and mv > maxN then maxN = mv end
			end
		end
		if maxN > 0 then
			local avail = targetInnerW - math.max( 0, maxN - 1 ) * ClassBar.PIP_GAP
			pipWOverride = math.max( 8, math.floor( avail / maxN ) )
		end
	end
	-- Filter out resources whose reader currently has no data — e.g.
	-- stalker arrows are absent until the player charges some — and
	-- accumulate Y so rows with different heights stack correctly.
	local nextY = ClassBar.PADDING
	for _, varName in ipairs( vars ) do
		local info = infos[ varName ]
		if type( info ) == "table" then
			local maxV = (info.maxValue and info.maxValue > 0) and info.maxValue
			if ClassBar.RenderKind( varName ) == "bar" or maxV then
				local pipH = ClassBar.EffPipH( varName )
				ClassBar._rows[ varName ] = makeRow( varName, nextY, maxV or 5, pipWOverride )
				nextY = nextY + pipH + ClassBar.ROW_GAP
			end
		end
	end
end
