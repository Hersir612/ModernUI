-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group

Group.TOOLBAR_H, Group.GAP = 24, 2
Group.TOOL_BG = { r = 0.13, g = 0.16, b = 0.20, a = 0.96 }
Group.TOOL_ACTIVE = { r = 0.15, g = 0.38, b = 0.43, a = 0.98 }
local TARGET_COLOR = { r = 0.29, g = 0.85, b = 0.90, a = 1 }
local HOVER_COLOR = { r = 1, g = 1, b = 1, a = 0.18 }
Group.RANGE_COLOR = { r = 0.97, g = 0.65, b = 0.30, a = 1 }
local MANA_COLOR = { r = 0.26, g = 0.56, b = 0.98, a = 0.95 }
Group.TOOL_NAMES = { "1", "2", "3", "4", "Consumables", "Ready", "Cancel" }
Group.CLASS_MARKS = {
	BARD = "BD", DRUID = "DR", ENGINEER = "EN", MAGE = "MG", NECROMANCER = "NC",
	PALADIN = "PL", PRIEST = "PR", PSIONIC = "PS", STALKER = "ST", WARRIOR = "WR",
	DEMONOLOGIST = "DM", WARLOCK = "DM",
}

function Group.MuiClassMark( name ) return Group.CLASS_MARKS[ name ] end

Group.panels = { party = { rows = {} }, raid = { rows = {} } }
Group.hiddenGroups = {}
Group.consumables = false
Group.lastLayoutTime, Group.lastSlowTime = 0, 0

Group.preview, Group.autoSamples = false, false

Group.present = {}
local placement = setmetatable( {}, { __mode = "k" } )
local shown = setmetatable( {}, { __mode = "k" } )

function Group.Show( widget, on )
	if widget and shown[ widget ] ~= on then
		shown[ widget ] = on
		widget:Show( on )
	end
end

function Group.Place( widget, x, y, w, h, right )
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

function Group.Clone( parent, template, name )
	local original = parent:GetChildChecked( template, false )
	if not original then return nil end
	Group.Show( original, false )
	local widget = parent:CreateChildByDesc( original:GetWidgetDesc() )
	if not (widget and widget:IsValid()) then return nil end
	widget:SetName( name )
	Group.Show( widget, false )
	return widget
end

-- The accent template has TransparentInput. A ring and a separate wash
-- can coexist without intercepting clicks, tooltips or a raid drag.
local function highlightPart( row, name, color )
	local part = Group.Clone( row.slot, "GroupFrameAccent", name )
	if part then part:SetBackgroundColor( color ) end
	return part
end

local function sizeHighlights( row )
	local w, h = row.barW, row.highlightH
	if not w or not h then return end
	local ring = row.panel.ring
	if ring and row.panel.owner == row then
		Group.Place( ring[ 1 ], 0, 0, w, 2 )
		Group.Place( ring[ 2 ], 0, h - 2, w, 2 )
		Group.Place( ring[ 3 ], 0, 2, 2, h - 4 )
		Group.Place( ring[ 4 ], w - 2, 2, 2, h - 4 )
	end
	Group.Place( row.hoverWash, 0, 0, w, h )
end

function Group.SelectRow( row )
	local selected = Config.profile.groupFrameTarget and (row.sampleTarget or row.id and row.id == E.UnitEvents.roleUnit.target) or false
	if row.selected == selected then return end
	row.selected = selected
	local panel = row.panel
	if not panel.ring or (not selected and panel.owner ~= row) then return end
	if selected and panel.owner ~= row then
		panel.owner = row
		for _, edge in ipairs( panel.ring ) do row.slot:AddChild( edge ) end
		sizeHighlights( row )
	end
	for _, edge in ipairs( panel.ring ) do Group.Show( edge, selected ) end
end

function Group.GroupToolsTargetChanged()
	if not Group.activePanel then return end
	for _, row in pairs( Group.activePanel.rows ) do Group.SelectRow( row ) end
end


function Group.HoverRow( row )
	if Group.hovered == row then return end
	if Group.hovered then Group.Show( Group.hovered.hoverWash, false ) end
	Group.hovered = row
	if not row then return end
	if not row.hoverWash then
		row.hoverWash = highlightPart( row, "GroupHover", HOVER_COLOR )
		sizeHighlights( row )
	end
	Group.Show( row.hoverWash, true )
end

function Group.Text( row, key, value, css )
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
	Group.Show( w, value ~= nil )
end

function Group.CreateRow( kind, n, slot, auras, check )
	local panel = Group.panels[ kind ]
	local row = { index = n, slot = slot, auras = auras, check = check, panel = panel }
	if n then row.role = kind .. n end
	row.detail = Group.Clone( slot, "GroupFrameDetail", "GroupDetails" )
	row.class = Group.Clone( slot, "GroupFrameDetail", "GroupClass" )
	row.mana = Group.Clone( slot, "GroupFrameAccent", "GroupMana" )
	row.accent = Group.Clone( slot, "GroupFrameAccent", "GroupSelection" )
	-- Only one target per panel. Move the four input-transparent edges on
	-- selection instead of allocating widgets during combat.
	if not panel.ring then
		panel.ring, panel.owner = {}, row
		for i = 1, 4 do panel.ring[ i ] = highlightPart( row, "GroupTarget" .. i, TARGET_COLOR ) end
	end
	row.arrow = slot:GetChildChecked( "MinimapAvatarArrow", false )
	if kind == "raid" then row.hpFill = slot:GetChildChecked( "RaidHPFill", false ) end
	Group.Show( row.arrow, false )
	if row.mana then row.mana:SetBackgroundColor( MANA_COLOR ) end
	return row
end

function Group.GroupToolsBindSlot( kind, n, slot, auras, check )
	Group.panels[ kind ].rows[ n ] = Group.CreateRow( kind, n, slot, auras, check )
end

function Group.GroupToolsBindPanel( kind, widget )
	local panel = Group.panels[ kind ]
	panel.widget = widget
	panel.buttons = {}
	for _, key in ipairs( Group.TOOL_NAMES ) do
		local button = Group.Clone( widget, "GroupToolButton", "GroupTool" .. kind .. key )
		if button then
			if key == "Ready" or key == "Consumables" then
				local icon = button:GetChildUnchecked( key, false )
				if icon then icon:Show( true ) end
			end
			panel.buttons[ key ] = { widget = button }
		end
	end
end

function Group.GroupFrameCoreSize( kind, profile )
	local cfg = profile or Config.profile
	if kind == "raid" then return cfg.groupRaidWidth or Group.RAID_SLOT_W, cfg.groupRaidHeight or 38 end
	return cfg.groupPartyWidth or E.Constants.MINI_BAR_WIDTH, cfg.groupPartyHeight or 36
end

function Group.RangeThreshold()
	if (Config.profile.groupFrameRange or 0) > 0 then return Config.profile.groupFrameRange end
	if Config.profile.rangeFadeEnabled then
		return Config.profile.rangeFadeDistance or 40
	end
	return 0
end

function Group.GroupToolsUsesDistance()
	return Group.RangeThreshold() > 0
end

local function groupAuraSize( isRaid, profile )
	local cfg = profile or Config.profile
	if cfg.groupAuraTimers then return math.max( 16, cfg.groupAuraSize ) end
	if cfg.groupCustomizeAuras then return cfg.groupAuraSize end
	return isRaid and 10 or 14
end

function Group.LayoutRow( kind, row, x, y, width, height )
	local isRaid = kind == "raid"
	local barW, barH = Group.GroupFrameCoreSize( kind )
	local auraSize = groupAuraSize( isRaid )
	local auraX = isRaid and 2 or (barW + 2)
	local auraY = isRaid and (height - auraSize - 2) or 3
	local detailY = isRaid and math.max( 22, auraY - 15 ) or barH
	local accentH = barH - 2
	if isRaid then
		local hpEnd = Config.profile.groupFrameDetails and detailY or auraY - 4
		accentH = math.max( 20, hpEnd - 2 )
		Group.Place( row.hpFill, 22, 2, nil, accentH )
	end
	Group.Place( row.slot, x, y, width, height )
	local wash = row.index and (isRaid and Group.wtRaidDispel or Group.wtPartyDispel)[ row.index ]
	if wash then Group.Place( wash.wash, 0, 0, width, height ) end
	if isRaid and row.index then
		local absorb = Group.wtRaidHPAbsorb[ row.index ]
		if absorb and row.absorbH ~= accentH then
			local p = absorb:GetPlacementPlain()
			p.posY, p.highPosY = 2, height - 2 - accentH
			absorb:SetPlacementPlain( p )
			row.absorbH = accentH
		end
	end
	local right = not isRaid and E.Portraits.PartyPortraitRightInset and E.Portraits.PartyPortraitRightInset() or 0
	local aspect = row.auras and row.auras[ 0 ]
	if aspect then Group.Place( aspect.slot, isRaid and 2 or barW - right - 20, 2, 18, 18 ) end
	if row.check then Group.Place( row.check.outer, barW - right - (isRaid and 18 or 38), 2, 16, 16 ) end
	local left = (Config.profile.groupFrameArrow and 16 or 0) + (Config.profile.groupFrameClass and 26 or 0) + 2
	row.detailWidth = barW - left - 2
	Group.Place( row.detail, left, detailY, row.detailWidth, 14 )
	Group.Place( row.arrow, 3, detailY + 1, 13, 13 )
	Group.Place( row.class, Config.profile.groupFrameArrow and 18 or 2, detailY, 22, 14 )
	Group.Place( row.accent, 0, 2, 2, accentH )
	if row.auras then
		row.auras.baseX, row.auras.baseY = auraX, auraY
		row.auras.slotSize = auraSize
		local columns = math.max( 1, math.floor( (width - auraX) / (auraSize + Group.GAP) ) )
		row.auras.groupLimit = isRaid and columns or math.min( 6, columns )
		row.auras.groupTimers = Config.profile.groupAuraTimers
		row.auras.groupOpacity = Config.profile.groupAuraOpacity
	end
	row.barW, row.manaY = barW, isRaid and accentH or barH - 2
	row.highlightH = isRaid and height or barH
	sizeHighlights( row )
	if row.sampleTarget then Group.SelectRow( row ) end
	row.paintedMana = nil
end

function Group.GroupToolsGroupForSlot( n )
	return math.floor( (n - 1) / 6 ) + 1
end

function Group.GroupToolsRaidSlotVisible( n )
	return not Group.hiddenGroups[ Group.GroupToolsGroupForSlot( n ) ] or Group.RaidMoveActive()
end

-- Compute the outer slot once for both the live layout and the import preview.
function Group.GroupFrameSize( kind, profile )
	local cfg = profile or Config.profile
	local width, height = Group.GroupFrameCoreSize( kind, cfg )
	local isRaid = kind == "raid"
	local auraSize = groupAuraSize( isRaid, cfg )
	if isRaid then
		return width, math.max( height, (cfg.groupFrameDetails and 37 or 24) + auraSize )
	end
	local detailHeight = cfg.groupFrameDetails and 15 or 0
	return width + 140, math.max( height + detailHeight, auraSize * 2 + 7 )
end
