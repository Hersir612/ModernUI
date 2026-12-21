-- SPDX-License-Identifier: GPL-3.0-or-later

local TOOLBAR_H, GAP = 24, 2
local TOOL_BG = { r = 0.13, g = 0.16, b = 0.20, a = 0.96 }
local TOOL_ACTIVE = { r = 0.15, g = 0.38, b = 0.43, a = 0.98 }
local TARGET_COLOR = { r = 0.29, g = 0.85, b = 0.90, a = 1 }
local HOVER_COLOR = { r = 1, g = 1, b = 1, a = 0.18 }
local RANGE_COLOR = { r = 0.97, g = 0.65, b = 0.30, a = 1 }
local MANA_COLOR = { r = 0.26, g = 0.56, b = 0.98, a = 0.95 }
local TOOL_NAMES = { "1", "2", "3", "4", "Consumables", "Ready", "Cancel" }
local CLASS_MARKS = {
	BARD = "BD", DRUID = "DR", ENGINEER = "EN", MAGE = "MG", NECROMANCER = "NC",
	PALADIN = "PL", PRIEST = "PR", PSIONIC = "PS", STALKER = "ST", WARRIOR = "WR",
	DEMONOLOGIST = "DM", WARLOCK = "DM",
}

function muiClassMark( name ) return CLASS_MARKS[ name ] end

local panels = { party = { rows = {} }, raid = { rows = {} } }
local hiddenGroups = {}
local consumables = false
local lastLayoutTime, lastSlowTime = 0, 0
local activePanel, tooltipOwner
local preview, autoSamples = false, false
local lastProfile
local present = {}
local placement = setmetatable( {}, { __mode = "k" } )
local shown = setmetatable( {}, { __mode = "k" } )

local function show( widget, on )
	if widget and shown[ widget ] ~= on then
		shown[ widget ] = on
		widget:Show( on )
	end
end

local function place( widget, x, y, w, h, right )
	if not widget then return end
	local p = placement[ widget ]
	if not p then p = {}; placement[ widget ] = p
	elseif p.posX == x and p.posY == y and p.sizeX == w and p.sizeY == h and p.highPosX == right then return end
	-- SetPlacementPlain accepts a partial placement. Leave unspecified axes
	-- intact and reuse this table for the next mana/size update.
	p.posX, p.posY, p.highPosY = x, y, y
	p.sizeX, p.sizeY, p.highPosX = w, h, right
	widget:SetPlacementPlain( p )
end

local function clone( parent, template, name )
	local original = parent:GetChildChecked( template, false )
	if not original then return nil end
	show( original, false )
	local widget = parent:CreateChildByDesc( original:GetWidgetDesc() )
	if not (widget and widget:IsValid()) then return nil end
	widget:SetName( name )
	show( widget, false )
	return widget
end

-- The accent template has TransparentInput. A ring and a separate wash
-- can coexist without intercepting clicks, tooltips or a raid drag.
local function highlightPart( row, name, color )
	local part = clone( row.slot, "GroupFrameAccent", name )
	if part then part:SetBackgroundColor( color ) end
	return part
end

local function sizeHighlights( row )
	local w, h = row.barW, row.highlightH
	if not w or not h then return end
	local ring = row.panel.ring
	if ring and row.panel.owner == row then
		place( ring[ 1 ], 0, 0, w, 2 )
		place( ring[ 2 ], 0, h - 2, w, 2 )
		place( ring[ 3 ], 0, 2, 2, h - 4 )
		place( ring[ 4 ], w - 2, 2, 2, h - 4 )
	end
	place( row.hoverWash, 0, 0, w, h )
end

local function selectRow( row )
	local selected = settings.groupFrameTarget and (row.sampleTarget or row.id and row.id == roleUnit.target) or false
	if row.selected == selected then return end
	row.selected = selected
	local panel = row.panel
	if not panel.ring or (not selected and panel.owner ~= row) then return end
	if selected and panel.owner ~= row then
		panel.owner = row
		for _, edge in ipairs( panel.ring ) do row.slot:AddChild( edge ) end
		sizeHighlights( row )
	end
	for _, edge in ipairs( panel.ring ) do show( edge, selected ) end
end

function groupToolsTargetChanged()
	if not activePanel then return end
	for _, row in ipairs( activePanel.rows ) do selectRow( row ) end
end

local hovered
local function hoverRow( row )
	if hovered == row then return end
	if hovered then show( hovered.hoverWash, false ) end
	hovered = row
	if not row then return end
	if not row.hoverWash then
		row.hoverWash = highlightPart( row, "GroupHover", HOVER_COLOR )
		sizeHighlights( row )
	end
	show( row.hoverWash, true )
end

local function text( row, key, value, css )
	local w = row[ key ]
	if not w then return end
	if row[ key .. "Text" ] ~= value then
		row[ key .. "Text" ] = value
		if value then w:SetVal( "button_label", userMods.ToWString( value ) ) end
	end
	if css and row[ key .. "Css" ] ~= css then
		w:SetClassVal( "color", css )
		row[ key .. "Css" ] = css
	end
	show( w, value ~= nil )
end

local function createRow( kind, n, slot, auras, check )
	local panel = panels[ kind ]
	local row = { index = n, slot = slot, auras = auras, check = check, panel = panel }
	if n then row.role = kind .. n end
	row.detail = clone( slot, "GroupFrameDetail", "GroupDetails" )
	row.class = clone( slot, "GroupFrameDetail", "GroupClass" )
	row.mana = clone( slot, "GroupFrameAccent", "GroupMana" )
	row.accent = clone( slot, "GroupFrameAccent", "GroupSelection" )
	-- Only one target per panel. Move the four input-transparent edges on
	-- selection instead of allocating widgets during combat.
	if not panel.ring then
		panel.ring, panel.owner = {}, row
		for i = 1, 4 do panel.ring[ i ] = highlightPart( row, "GroupTarget" .. i, TARGET_COLOR ) end
	end
	row.arrow = slot:GetChildChecked( "MinimapAvatarArrow", false )
	if kind == "raid" then row.hpFill = slot:GetChildChecked( "RaidHPFill", false ) end
	show( row.arrow, false )
	if row.mana then row.mana:SetBackgroundColor( MANA_COLOR ) end
	return row
end

function groupToolsBindSlot( kind, n, slot, auras, check )
	panels[ kind ].rows[ n ] = createRow( kind, n, slot, auras, check )
end

function groupToolsBindPanel( kind, widget )
	local panel = panels[ kind ]
	panel.widget = widget
	panel.buttons = {}
	for _, key in ipairs( TOOL_NAMES ) do
		local button = clone( widget, "GroupToolButton", "GroupTool" .. kind .. key )
		if button then
			if key == "Ready" or key == "Consumables" then
				local icon = button:GetChildUnchecked( key, false )
				if icon then icon:Show( true ) end
			end
			panel.buttons[ key ] = { widget = button }
		end
	end
end

function groupFrameCoreSize( kind, profile )
	local cfg = profile or settings
	if kind == "raid" then return cfg.groupRaidWidth or RAID_SLOT_W, cfg.groupRaidHeight or 38 end
	return cfg.groupPartyWidth or MINI_BAR_WIDTH, cfg.groupPartyHeight or 36
end

local function rangeThreshold()
	if (settings.groupFrameRange or 0) > 0 then return settings.groupFrameRange end
	if settings.rangeFadeEnabled then
		return settings.rangeFadeDistance or 40
	end
	return 0
end

function groupToolsUsesDistance()
	return rangeThreshold() > 0
end

local function groupAuraSize( isRaid, profile )
	local cfg = profile or settings
	if cfg.groupAuraTimers then return math.max( 16, cfg.groupAuraSize ) end
	if cfg.groupCustomizeAuras then return cfg.groupAuraSize end
	return isRaid and 10 or 14
end

local function layoutRow( kind, row, x, y, width, height )
	local isRaid = kind == "raid"
	local barW, barH = groupFrameCoreSize( kind )
	local auraSize = groupAuraSize( isRaid )
	local auraX = isRaid and 2 or (barW + 2)
	local auraY = isRaid and (height - auraSize - 2) or 3
	local detailY = isRaid and math.max( 22, auraY - 15 ) or barH
	local accentH = barH - 2
	if isRaid then
		local hpEnd = settings.groupFrameDetails and detailY or auraY - 4
		accentH = math.max( 20, hpEnd - 2 )
		place( row.hpFill, 22, 2, nil, accentH )
	end
	place( row.slot, x, y, width, height )
	local wash = row.index and (isRaid and wtRaidDispel or wtPartyDispel)[ row.index ]
	if wash then place( wash.wash, 0, 0, width, height ) end
	if isRaid and row.index then
		local absorb = wtRaidHPAbsorb[ row.index ]
		if absorb and row.absorbH ~= accentH then
			local p = absorb:GetPlacementPlain()
			p.posY, p.highPosY = 2, height - 2 - accentH
			absorb:SetPlacementPlain( p )
			row.absorbH = accentH
		end
	end
	local right = not isRaid and partyPortraitRightInset and partyPortraitRightInset() or 0
	local aspect = row.auras and row.auras[ 0 ]
	if aspect then place( aspect.slot, isRaid and 2 or barW - right - 20, 2, 18, 18 ) end
	if row.check then place( row.check.outer, barW - right - (isRaid and 18 or 38), 2, 16, 16 ) end
	local left = (settings.groupFrameArrow and 16 or 0) + (settings.groupFrameClass and 26 or 0) + 2
	row.detailWidth = barW - left - 2
	place( row.detail, left, detailY, row.detailWidth, 14 )
	place( row.arrow, 3, detailY + 1, 13, 13 )
	place( row.class, settings.groupFrameArrow and 18 or 2, detailY, 22, 14 )
	place( row.accent, 0, 2, 2, accentH )
	if row.auras then
		row.auras.baseX, row.auras.baseY = auraX, auraY
		row.auras.slotSize = auraSize
		local columns = math.max( 1, math.floor( (width - auraX) / (auraSize + GAP) ) )
		row.auras.groupLimit = isRaid and columns or math.min( 6, columns )
		row.auras.groupTimers = settings.groupAuraTimers
		row.auras.groupOpacity = settings.groupAuraOpacity
	end
	row.barW, row.manaY = barW, isRaid and accentH or barH - 2
	row.highlightH = isRaid and height or barH
	sizeHighlights( row )
	if row.sampleTarget then selectRow( row ) end
	row.paintedMana = nil
end

function groupToolsGroupForSlot( n )
	return math.floor( (n - 1) / 6 ) + 1
end

function groupToolsRaidSlotVisible( n )
	return not hiddenGroups[ groupToolsGroupForSlot( n ) ] or raidMoveActive()
end

-- Compute the outer slot once for both the live layout and the import preview.
function groupFrameSize( kind, profile )
	local cfg = profile or settings
	local width, height = groupFrameCoreSize( kind, cfg )
	local isRaid = kind == "raid"
	local auraSize = groupAuraSize( isRaid, cfg )
	if isRaid then
		return width, math.max( height, (cfg.groupFrameDetails and 37 or 24) + auraSize )
	end
	local detailHeight = cfg.groupFrameDetails and 15 or 0
	return width + 140, math.max( height + detailHeight, auraSize * 2 + 7 )
end

function groupToolsCanReady()
	if preview or raidMoveActive() or not avatar.IsExist() then return false end
	if raid.IsExist() then
		if not amRaidAdmin() then return false end
	elseif group.IsExist() then
		local uid = avatar.GetUniqueId()
		if not uid or group.GetLeader() ~= uid then return false end
	else
		return false
	end
	return not isReadyCheckActive()
end

function groupToolsStartReady()
	if not groupToolsCanReady() then return end
	local api = raid.IsExist() and raid or group
	local info = api.GetReadyCheckInfo()
	if not (info and info.isInProgress) then api.StartReadyCheck() end
end

local function clearTooltip( widget )
	if tooltipOwner and (not widget or widget == tooltipOwner) then
		tooltipOwner = nil
		hideClassBarTooltip()
	end
end

local function toolVisible( panel, key, moving )
	if preview then return false end
	if moving then return key == "Cancel" end
	local g = tonumber( key )
	if g then return panel.count > 1 and panel.groups[ g ] or false end
	if key == "Consumables" then return panel.hover or consumables end
	if key == "Ready" then return panel.hover and groupToolsCanReady() end
	return false
end

local function layoutToolbar( panel )
	local x = 0
	local moving = panel == panels.raid and raidMoveActive()
	for _, key in ipairs( TOOL_NAMES ) do
		local rec = panel.buttons[ key ]
		if rec then
			local on = toolVisible( panel, key, moving ) or false
			show( rec.widget, on )
			rec.visible = on
			if on then
				local g = tonumber( key )
				local label = g and key or (key == "Cancel" and L.GROUP_TOOL_CANCEL or "")
				local width = key == "Cancel" and 88 or 22
				local active = (g and not hiddenGroups[ g ]) or (key == "Consumables" and consumables) or key == "Cancel"
				if rec.label ~= label then
					rec.widget:SetVal( "button_label", userMods.ToWString( label ) )
					rec.label = label
				end
				if rec.active ~= active then
					rec.widget:SetBackgroundColor( active and TOOL_ACTIVE or TOOL_BG )
					rec.active = active
				end
				place( rec.widget, x, 0, width, 20 )
				x = x + width + GAP
			else
				clearTooltip( rec.widget )
			end
		end
	end
end

function groupToolsRefreshToolbar()
	if activePanel and activePanel.visible then layoutToolbar( activePanel ) end
end

function OnReactionMuiGroupHover( params )
	local panel = activePanel
	if not panel or uiHidden or preview or not params or params.widget ~= panel.widget then return end
	if params.active then
		panel.hideAt = nil
		if not panel.hover then
			panel.hover = true
			layoutToolbar( panel )
		end
	else
		panel.hideAt = common.GetAbsTimeMs() + 350
	end
end

local function toolFrom( params )
	if not (params and params.sender and activePanel and activePanel.visible) or uiHidden or preview then return end
	local kind, key = params.sender:match( "^GroupTool(%l+)(%w+)$" )
	local rec = kind and panels[ kind ] == activePanel and activePanel.buttons[ key ]
	if rec and rec.visible and (not params.widget or params.widget == rec.widget) then return kind, key end
end

local function toolTip( params, label )
	tooltipOwner = params.widget
	showClassBarTooltip( label, params.x or 0, params.y or 0 )
end

function OnReactionMuiGroupToolHover( params )
	if not params then return end
	if not params.active then clearTooltip( params.widget ); return end
	local kind, key = toolFrom( params )
	if not kind or not key then return end
	local g = tonumber( key )
	local label = g and string.format( hiddenGroups[ g ] and L.GROUP_SHOW or L.GROUP_HIDE, g )
		or L[ "GROUP_TOOL_" .. key:upper() ]
	toolTip( params, label )
end

local function resetSessionTools()
	hiddenGroups, consumables = {}, false
	clearTooltip()
	for _, panel in pairs( panels ) do panel.hover, panel.hideAt = false, nil end
	raidMoveCancel( false )
end

function groupToolsRosterChanged( kind, exists )
	if present[ kind ] ~= exists then
		present[ kind ] = exists
		resetSessionTools()
	end
end

function groupToolsLayout( kind, visible )
	local panel = panels[ kind ]
	panel.visible = visible
	if not panel.widget or not next( panel.buttons ) then return end
	if settings ~= lastProfile then
		lastProfile = settings
		resetSessionTools()
	end
	if not visible then
		if activePanel == panel then activePanel = nil; clearTooltip() end
		panel.hover, panel.hideAt = false, nil
		for _, row in ipairs( panel.rows ) do
			if hovered == row then hoverRow( nil ) end
			row.id, row.distance = nil, nil
			selectRow( row )
		end
		return
	end
	activePanel = panel
	local isRaid = kind == "raid"
	local moving = isRaid and raidMoveActive()
	panel.groups = panel.groups or {}
	panel.count = 0
	for g = 1, 4 do
		local occupied = false
		if isRaid then
			for i = 1, 6 do
				if raidMembers[ (g - 1) * 6 + i ] then occupied = true; break end
			end
			if not occupied then hiddenGroups[ g ] = nil end
		end
		panel.groups[ g ] = occupied
		if occupied then panel.count = panel.count + 1 end
	end
	if isRaid and panel.count == 1 then hiddenGroups = {} end
	local width, height = groupFrameSize( kind )
	layoutToolbar( panel )
	-- Reserve only the height. The action strip never shifts the member grid.
	local toolbarW = moving and 90 or (panel.count > 1 and panel.count * 24 or 0) + 48
	local columns, rows, order = 0, 0, 0
	local horizontal = settings.groupFrameHorizontal
	for g = 1, (isRaid and 4 or 1) do
		if not isRaid or (moving and raidMoveShowingSlot( (g - 1) * 6 + 1 ))
			or (panel.groups[ g ] and not hiddenGroups[ g ]) then
			for i = 1, 6 do
				local n = (g - 1) * 6 + i
				local row = panel.rows[ n ]
				local occupied = isRaid and raidMembers[ n ] or (not isRaid and partyMembers[ n ])
				if row and (occupied or moving and raidMoveShowingSlot( n )) then
					local col = horizontal and (i - 1) or order
					local line = horizontal and order or (i - 1)
					layoutRow( kind, row, col * (width + GAP), TOOLBAR_H + line * (height + GAP), width, height )
					columns, rows = math.max( columns, col + 1 ), math.max( rows, line + 1 )
				end
			end
			order = order + 1
		end
	end
	place( panel.widget, nil, nil, math.max( toolbarW, columns * (width + GAP) ), TOOLBAR_H + rows * (height + GAP) )
end

function OnReactionMuiGroupTool( params )
	if not (params and params.active) then return end
	local kind, key = toolFrom( params )
	if not kind then return end
	if key == "Ready" then groupToolsStartReady()
	elseif key == "Cancel" then raidMoveCancel( true )
	elseif key == "Consumables" then
		consumables = not consumables
		if kind == "raid" then refreshRaid() else refreshParty() end
	elseif kind == "raid" and tonumber( key ) and not raidMoveActive() then
		local g = assert( tonumber( key ) )
		hiddenGroups[ g ] = not hiddenGroups[ g ]
		refreshRaid()
		refreshReadyCheck()
	end
end

function OnReactionMuiGroupDetailHover( params )
	if not params then return end
	if not params.active then
		if hovered and hovered.slot == params.widget then hoverRow( nil ) end
		clearTooltip( params.widget )
		return
	end
	if uiHidden or preview then return end
	for _, panel in pairs( panels ) do
		local rows = panel.previewing and panel.samples or panel.visible and panel.rows
		if rows then
			for _, row in ipairs( rows ) do
				if row.slot == params.widget then
					hoverRow( row )
					if row.overflow then toolTip( params, row.overflow ) end
					return
				end
			end
		end
	end
end

local function clearDetails( row )
	row.lastDetail = nil
	row.paintedMana, row.accentColor = nil, nil
	row.arrowX, row.arrowY, row.facing = nil, nil, nil
	row.overflow = nil
	text( row, "detail", nil )
	text( row, "class", nil )
	show( row.arrow, false )
	show( row.accent, false )
	show( row.mana, false )
end

function groupToolsSetMember( kind, n, id, member )
	local row = panels[ kind ].rows[ n ]
	if not row then return end
	if hovered == row and (not member or row.id ~= id) then hoverRow( nil ) end
	if row.id ~= id then
		row.id, row.distance, row.shard, row.angle = id, nil, nil, nil
		row.filtered, row.auraOrder, row.auraOrderRank = nil, nil, nil
		row.manaValue, row.wounds, row.health, row.dead = nil, nil, nil, nil
		clearDetails( row )
	end
	selectRow( row )
	if not (id and settings.groupFrameDetails) then
		clearDetails( row )
		return
	end
	local cls = member and member.className
	local showClass = settings.groupFrameClass
	text( row, "class", showClass and CLASS_MARKS[ cls ] or nil, CLASS_CSS[ cls ] )
	if settings.groupFrameShard and row.shard == nil then
		local shard = object.IsPlayer( id ) and unit.GetPlayerShardName( id ) or nil
		row.shard = shard and userMods.FromWString( shard ) or ""
	elseif not settings.groupFrameShard then
		row.shard = nil
	end
end

local function percent( percents, value, limit )
	if type( percents ) == "number" then return math.floor( percents + 0.5 ) end
	if value and limit and limit > 0 then return math.floor( value / limit * 100 + 0.5 ) end
end

function groupToolsHealth( kind, n, info, dead )
	local row = panels[ kind ].rows[ n ]
	if not row then return end
	row.health, row.dead = not dead and info or nil, dead
end

function groupToolsRangeDim( kind, n )
	local row = panels[ kind ].rows[ n ]
	if groupToolsUsesDistance() then
		return row and row.distance and row.distance > rangeThreshold() and (settings.rangeFadeAlpha or 0.55) or 1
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
	local distance = settings.groupFrameDistance and row.distance and math.ceil( row.distance )
	local hp = settings.groupFrameHP and info and percent( info.valuePercents, info.value, info.limit )
	local absorb = settings.groupFrameAbsorb and info and percent( info.additionalPercents, info.additionalValue, info.limit )
	local wounds = settings.groupFrameWounds and row.wounds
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
	text( row, "detail", #detail > 0 and label or nil, "ColorWhite" )
end

local function paintDetails( row, isFar )
	if not settings.groupFrameDetails then return end
	paintDetailText( row )
	local accent = isFar and RANGE_COLOR or nil
	if row.accent and row.accentColor ~= accent then
		if accent then row.accent:SetBackgroundColor( accent ) end
		row.accentColor = accent
		show( row.accent, accent ~= nil )
	end
	local mana = settings.groupFrameMana and row.manaValue or 0
	if row.paintedMana ~= mana then
		row.paintedMana = mana
		show( row.mana, mana > 0 )
		if mana > 0 and row.barW then
			place( row.mana, 2, row.manaY, math.floor( (row.barW - 4) * math.min( mana, 100 ) / 100 ), 2 )
		end
	end
end

-- Separate sample widgets have no roster entry, click route or DnD binding.
local sampleClasses = { "WARRIOR", "MAGE", "BARD", "DRUID", "STALKER", "PRIEST",
	"ENGINEER", "NECROMANCER", "PALADIN", "WARLOCK", "PSIONIC" }

local function sampleRow( panel, kind, n )
	local prefix = kind == "raid" and "Raid" or "Party"
	local slot = clone( panel.widget, prefix .. "Slot", "Sample" .. prefix .. n )
	if not slot then return end
	local row = createRow( kind, nil, slot, { preview = true } )
	row.name = slot:GetChildChecked( prefix .. "Name", false )
	if kind == "party" then
		row.bar = slot:GetChildChecked( "PartyHPBar", false )
		row.hpFill = row.bar:GetChildChecked( "Fill", false )
		row.hpText = row.bar:GetChildChecked( "BarText", false )
		row.portrait = slot:GetChildChecked( "Portrait", false )
	end
	row.absorb = (row.bar or slot):GetChildChecked( "Absorb", false )
	row.sampleTarget, row.effects = n == 1, {}
	row.cls = sampleClasses[ (n - 1) % #sampleClasses + 1 ]
	row.sampleHp = { limit = 1000000, additionalValue = 100000, additionalPercents = 10 }
	bindBuffSlots( slot, "Sample" .. prefix .. n .. "BuffSlot", row.auras, 3, kind == "party", 0, 14, GAP )
	bindGroupAspectSlot( slot, "Sample" .. prefix, n, 18, 2, 2, { [ n ] = row.auras } )
	return row
end

local function layoutSample( row, n )
	local w, h = row.barW, row.manaY
	local name = L.TEST_MEMBERS[ n ]
	if row.bar and n == 1 and settings.groupFrameShowSelf then name = L.TEST_NAMES[ 1 ] end
	if settings.showLeaderMarker and n == 1 then name = "* " .. name end
	if row.offline then name = name .. " " .. L.STATE_OFFLINE
	elseif row.dead then name = name .. " " .. L.STATE_DEAD
	elseif settings.showLevel then name = name .. " 115" end
	setFrameName( row.name, name, partyClassCssName( row.cls ) )
	local background = row.bar or row.slot
	background:SetBackgroundColor( settings.colors.barBg )
	if row.bar then
		local inset = settings.showPortraitsParty and 32 or 0
		local right = partyPortraitRightInset()
		local left = inset - right
		place( row.bar, left, 20, w - inset, h - 18 )
		place( row.name, left + 4, 0, nil, 18, 162 + right )
		place( row.portrait, right > 0 and w - 30 or 2, 4, 28, 28 )
		local tex = inset > 0 and muiTestIcon( n )
		if tex then row.portrait:SetBackgroundTexture( tex ) end
		show( row.portrait, tex and true or false )
		row.fillWidth = w - inset
	else
		row.fillWidth = w - 24
		local p = row.absorb:GetPlacementPlain()
		p.posY, p.highPosY = 2, select( 2, groupFrameSize( "raid" ) ) - 2 - h
		row.absorb:SetPlacementPlain( p )
	end
	local aspect = row.auras[ 0 ]
	if aspect then
		local tex = muiTestIcon( n )
		if tex then aspect.slot:SetBackgroundTexture( tex ) end
		show( aspect.slot, tex and not row.offline or false )
	end
	row.effects, row.nextEffect = {}, nil
	row.shard = settings.groupFrameShard and "MUI" or nil
	if not settings.groupFrameDetails then clearDetails( row ); return end
	text( row, "class", settings.groupFrameClass and CLASS_MARKS[ row.cls ] or nil, CLASS_CSS[ row.cls ] )
	show( row.arrow, settings.groupFrameArrow and not row.offline )
	if row.arrow and settings.groupFrameArrow then
		row.arrow:PlayRotationEffect( 0, n * 0.9, 150, EA_MONOTONOUS_INCREASE )
	end
end

local function paintSample( row, kind, n, now )
	local inactive = row.offline or row.dead
	local hp = row.sampleHp
	local pct = inactive and 100 or muiTestPercent( now, n )
	hp.value, hp.valuePercents = pct * 10000, pct
	row.health = not inactive and hp or nil
	row.manaValue = not inactive and muiTestPercent( now, n + 4 ) or nil
	row.wounds = not inactive and n % 5 or nil
	row.distance = not row.offline and (n * 11) % 70 or nil
	local range = rangeThreshold()
	local far = row.distance and range > 0 and row.distance > range
	local fill = row.offline and settings.colors.offlineFill or hpFillColor( hp, row.dead, partyClassColor( row.cls ) )
	local dim = far and (settings.rangeFadeAlpha or 0.55) or groupSlotDimMul( row.offline )
	if dim < 1 then fill = dimColorAlpha( fill, dim ) end
	if row.bar then
		refreshBar( row.bar, row.hpFill, row.hpText, hp, fill, row.fillWidth )
		if inactive then setBarText( row.hpText, row.dead and L.STATE_DEAD or L.STATE_OFFLINE ) end
	else
		setRaidHPFill( row.hpFill, pct, fill, row.fillWidth )
	end
	show( row.hpFill, true )
	refreshAbsorb( row.absorb, row.hpFill, row.health, row.fillWidth )
	paintDetails( row, far )
	-- Icons, ordering and filters only change on layout or expiry. In
	-- between, update the countdown from the slot's absolute deadline.
	if not row.nextEffect or now >= row.nextEffect then
		local effects = inactive and row.effects or muiTestEffects( row.effects, now, n, 6, settings.groupAuraList )
		local filtered = groupToolsAuras( kind, n, effects, row )
		refreshBuffSlots( row.auras, nil, row.bar and BUFF_MODE_SPLIT or nil, nil, nil, filtered, now )
		row.nextEffect = effects.nextExpiry or math.huge
	elseif row.auras.groupTimers then
		tickGroupBuffTimers( row.auras, now )
	end
	show( row.slot, true )
end

local function hideSamples( panel )
	if not panel.previewing then return end
	for _, row in pairs( panel.samples ) do
		if hovered == row then hoverRow( nil ) end
		if row.selected then
			row.selected = false
			if panel.owner == row then
				for _, edge in ipairs( panel.ring ) do show( edge, false ) end
			end
		end
		show( row.slot, false )
	end
	panel.previewing = false
	local before = panel.before
	place( panel.widget, nil, nil, before.sizeX, before.sizeY )
	panel.widget:Show( false )
end

function groupToolsTestEnd()
	for _, panel in pairs( panels ) do hideSamples( panel ) end
end

function groupToolsPreview( kind )
	local panel = panels[ kind ]
	if not panel.widget then return false end
	local isRaid = kind == "raid"
	local manual = muiTest and (muiTest.party or muiTest.raid)
	local auto = autoSamples and not manual and ((isRaid and not settings.useStockRaid)
		or (not isRaid and settings.showParty and not settings.useStockParty))
	if not (manual and muiTest[ kind ] or auto) or uiHidden or group.IsExist() or raid.IsExist() then
		hideSamples( panel )
		return false
	end
	if not panel.previewing then panel.before = panel.widget:GetPlacementPlain() end
	panel.previewing = true
	panel.samples = panel.samples or {}
	groupToolsLayout( kind, false )
	for _, rec in pairs( panel.buttons ) do show( rec.widget, false ); rec.visible = false end
	local w, h = groupFrameSize( kind )
	local horizontal = settings.groupFrameHorizontal
	local count = isRaid and RAID_SLOTS or (settings.groupFrameShowSelf and PARTY_SLOTS or PARTY_SLOTS - 1)
	local perGroup = PARTY_SLOTS
	if not manual then count, perGroup = isRaid and 6 or 3, 3 end
	local cols = horizontal and math.min( count, perGroup ) or math.ceil( count / perGroup )
	local now = common.GetAbsTimeMs()
	for n = 1, count do
		local row = panel.samples[ n ] or sampleRow( panel, kind, n )
		panel.samples[ n ] = row
		if row then
			local i, g = (n - 1) % perGroup, math.floor( (n - 1) / perGroup )
			row.dead, row.offline = n % 12 == 4, n % 12 == 5
			layoutRow( kind, row, (horizontal and i or g) * (w + GAP), TOOLBAR_H + (horizontal and g or i) * (h + GAP), w, h )
			layoutSample( row, n )
			paintSample( row, kind, n, now )
		end
	end
	for n = count + 1, #panel.samples do show( panel.samples[ n ].slot, false ) end
	panel.sampleCount, panel.cursor = count, 0
	place( panel.widget, nil, nil, cols * (w + GAP), TOOLBAR_H + count / cols * (h + GAP) )
	panel.widget:Show( true )
	return true
end

function groupToolsTestTick( kind, now )
	local panel = panels[ kind ]
	if not panel.previewing then return end
	for _ = 1, 2 do
		local n = panel.cursor % panel.sampleCount + 1
		panel.cursor = n
		local row = panel.samples[ n ]
		if row then paintSample( row, kind, n, now ) end
	end
end

-- Keep the movers session open, but do not replace a stopped test with
-- the smaller automatic samples when the player enters combat.
function groupToolsCombatStart()
	if not autoSamples then return end
	autoSamples = false
	groupToolsTestEnd()
end

function groupToolsEditMode( active )
	preview = active
	autoSamples = active and roleUnit.player and not object.IsInCombat( roleUnit.player )
	if active then
		hoverRow( nil )
		clearTooltip()
		for _, panel in pairs( panels ) do panel.hover, panel.hideAt = false, nil end
	end
	refreshParty()
	refreshRaid()
end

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
	show( row.arrow, angle ~= nil )
	if not angle or not row.arrow then return end
	local previous = row.angle or 0
	angle = previous + (angle - previous + math.pi) % (2 * math.pi) - math.pi
	if not row.angle or math.abs( angle - previous ) > 0.035 then
		row.arrow:PlayRotationEffect( previous, angle, 150, EA_MONOTONOUS_INCREASE )
		row.angle = angle
	end
end

local function sampleMember( row, id, kind, n, slow, here, facing, threshold )
	local own = id == roleUnit.player
	local details = settings.groupFrameDetails
	local previous = row.distance
	-- Reuse the position needed for the arrow. A stationary relative
	-- position can keep its meter label until the next safety sweep.
	-- Range thresholds and unknown distances always get a fresh reading.
	local there = not own and here and object.GetPos( id )
	if not own and (threshold > 0 or details and (settings.groupFrameDistance or settings.groupFrameArrow)) then
		local dz = there and (there.posZ or 0) - (here.posZ or 0)
		if slow or threshold > 0 or not previous or not there or row.arrowZ ~= dz
			or row.arrowX ~= there.posX - here.posX or row.arrowY ~= there.posY - here.posY then
			row.distance = object.GetDistance( id, false, true )
		end
		row.arrowZ = dz
	else
		row.distance = nil
	end
	local far = threshold > 0 and row.distance ~= nil and row.distance > threshold
	if far ~= (threshold > 0 and previous ~= nil and previous > threshold) then
		if kind == "raid" then refreshRaidSlotHealth( n ) else refreshPartySlotHealth( n ) end
	end
	if details and slow then
		row.manaValue, row.wounds = nil, nil
		if settings.groupFrameMana and object.GetManaType( id ) == MANA_TYPE_MANA then
			local mana = object.GetManaInfo( id )
			if mana then row.manaValue = percent( mana.valuePercents, mana.value, mana.limit ) end
		end
		if settings.groupFrameWounds and object.IsPlayer( id ) then row.wounds = unit.GetRuneWoundsComplexity( id ) end
	end
	if row.arrow then rotateArrow( row, there, here, facing ) end
	paintDetails( row, far )
end

function groupToolsTick( now )
	if activePanel and activePanel.hideAt and now >= activePanel.hideAt then
		activePanel.hover, activePanel.hideAt = false, nil
		layoutToolbar( activePanel )
	end
	if uiHidden or not activePanel or not activePanel.visible or now - lastLayoutTime < 200 then return end
	local details = settings.groupFrameDetails
	local timed = settings.groupAuraTimers
	lastLayoutTime = now
	local threshold = rangeThreshold()
	if not details and threshold == 0 and not timed then return end
	local slow = now - lastSlowTime >= 1000
	if slow then lastSlowTime = now end
	if not slow and not details and threshold == 0 then return end
	local here, facing
	local player = roleUnit.player
	local playerLive = player and details and settings.groupFrameArrow and object.IsExist( player )
	if playerLive then
		here = avatar.GetPos()
		facing = avatar.GetDir()
	end
	local kind = activePanel == panels.raid and "raid" or "party"
	local collapsed = kind == "raid" and next( hiddenGroups )
	for n, row in ipairs( activePanel.rows ) do
		local id = row.id
		if id and (not collapsed or groupToolsRaidSlotVisible( n )) then
			if roleUnit[ row.role ] == id and ((id == player and playerLive) or object.IsExist( id )) then
				if details or threshold > 0 then sampleMember( row, id, kind, n, slow, here, facing, threshold ) end
				if slow and timed then tickGroupBuffTimers( row.auras, now ) end
			else
				-- The roster id can outlive its world object. Clear every
				-- indicator through the same placeholder path as a despawn.
				if kind == "raid" then refreshRaidSlot( n ) else refreshPartySlot( n ) end
			end
		end
	end
end

local auraRanks, auraColors, consumableMap
local function readAuras()
	local list = settings.groupAuraList
	auraRanks, auraColors = {}, {}
	for i, entry in ipairs( type( list ) == "table" and list or {} ) do
		local name = type( entry ) == "table" and entry.name or entry
		if type( name ) == "string" then
			local key = name:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower()
			if key and not auraRanks[ key ] then
				auraRanks[ key ] = i
				if type( entry ) == "table" and type( entry.color ) == "table" then auraColors[ key ] = entry.color end
			end
		end
	end
end

local function applyOpacity( rows, opacity )
	if not rows then return end
	for _, row in pairs( rows ) do
		local strip = row.auras
		if strip then
			strip.groupOpacity = opacity
			for _, rec in ipairs( strip ) do
				if rec.state.shown and rec.state.opacity ~= opacity then
					rec.state.opacity = opacity
					rec.slot:SetFade( opacity )
				end
			end
		end
	end
end

function groupToolsApplyOpacity()
	for _, panel in pairs( panels ) do
		applyOpacity( panel.rows, settings.groupAuraOpacity )
		applyOpacity( panel.samples, settings.groupAuraOpacity )
	end
end

function groupToolsAuraSettingsChanged()
	auraRanks, auraColors = nil, nil
end

local function classifyAura( groups, isPositive )
	return (settings.groupAuraSystem or groups.buffsofinterest and settings.groupAuraImportant)
		or (not isPositive and (settings.groupAuraAllDebuffs
			or settings.groupAuraDispel and (groups.magics or groups.stackablemagics)
			or settings.groupAuraSlows and groups.movementimpairing))
		or (settings.groupAuraControl and muiControlGroup( groups ))
end

function groupToolsAuras( kind, n, infos, sample )
	local filter = settings.groupCustomizeAuras
	local row = sample or panels[ kind ].rows[ n ]
	if not row or not row.auras then return infos end
	if not (filter or consumables) then
		row.filtered, row.auraOrder, row.auraOrderRank = nil, nil, nil
		row.auras.groupTint = nil
		return infos
	end
	if not auraRanks then readAuras() end
	if consumables and not consumableMap then
		consumableMap = {}
		for _, name in ipairs( L.GROUP_CONSUMABLES ) do consumableMap[ name:lower() ] = true end
	end

	local output = row.filtered or {}
	local order = row.auraOrder or {}
	local ranks = row.auraOrderRank or {}
	row.filtered, row.auraOrder, row.auraOrderRank = output, order, ranks
	local auras = row.auras
	auras.groupTint = auras.groupTint or {}
	for id in pairs( auras.groupTint ) do auras.groupTint[ id ] = nil end
	for i = #order, 1, -1 do ranks[ order[ i ] ], order[ i ], output[ i ] = nil, nil, nil end
	for i, info in ipairs( infos ) do
		local groups = info.groups or {}
		local key = auraBuffNameKey( info )
		local rank = auraRanks[ key ]
		local supply = consumables and (groups.Food or consumableMap[ key ])
		local allow = supply or rank or not filter or classifyAura( groups, info.isPositive )
		if allow then
			order[ #order + 1 ] = i
			ranks[ i ] = supply and 0 or rank or math.huge
			auras.groupTint[ info.id ] = auraColors[ key ]
		end
	end
	table.sort( order, function( a, b ) return ranks[ a ] == ranks[ b ] and a < b or ranks[ a ] < ranks[ b ] end )
	for i, idx in ipairs( order ) do output[ i ] = infos[ idx ] end
	return output
end
