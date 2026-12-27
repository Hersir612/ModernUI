-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Bars = E.Bars
local Config = E.Config
local Group = E.Group
local Roster = E.Roster
local TestMode = E.TestMode

local sampleClasses = { "WARRIOR", "MAGE", "BARD", "DRUID", "STALKER", "PRIEST",
	"ENGINEER", "NECROMANCER", "PALADIN", "WARLOCK", "PSIONIC" }

local function sampleRow( panel, kind, n )
	local prefix = kind == "raid" and "Raid" or "Party"
	local slot = Group.Clone( panel.widget, prefix .. "Slot", "Sample" .. prefix .. n )
	if not slot then return end
	local row = Group.CreateRow( kind, nil, slot, { preview = true } )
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
	Auras.BindBuffSlots( slot, "Sample" .. prefix .. n .. "BuffSlot", row.auras, 3, kind == "party", 0, 14, Group.GAP )
	Group.BindGroupAspectSlot( slot, "Sample" .. prefix, n, 18, 2, 2, { [ n ] = row.auras } )
	return row
end

local function layoutSample( row, n )
	local w, h = row.barW, row.manaY
	local name = L.TEST_MEMBERS[ n ]
	if row.bar and n == 1 and Config.profile.groupFrameShowSelf then name = L.TEST_NAMES[ 1 ] end
	if Config.profile.showLeaderMarker and n == 1 then name = "* " .. name end
	if row.offline then name = name .. " " .. L.STATE_OFFLINE
	elseif row.dead then name = name .. " " .. L.STATE_DEAD
	elseif Config.profile.showLevel then name = name .. " 115" end
	Bars.SetFrameName( row.name, name, Group.PartyClassCssName( row.cls ) )
	local background = row.bar or row.slot
	background:SetBackgroundColor( Config.profile.colors.barBg )
	if row.bar then
		local inset = Config.profile.showPortraitsParty and 32 or 0
		local right = E.Portraits.PartyPortraitRightInset()
		local left = inset - right
		Group.Place( row.bar, left, 20, w - inset, h - 18 )
		Group.Place( row.name, left + 4, 0, nil, 18, 162 + right )
		Group.Place( row.portrait, right > 0 and w - 30 or 2, 4, 28, 28 )
		local tex = inset > 0 and TestMode.MuiTestIcon( n )
		if tex then row.portrait:SetBackgroundTexture( tex ) end
		Group.Show( row.portrait, tex and true or false )
		row.fillWidth = w - inset
	else
		row.fillWidth = w - 24
		local p = row.absorb:GetPlacementPlain()
		p.posY, p.highPosY = 2, select( 2, Group.GroupFrameSize( "raid" ) ) - 2 - h
		row.absorb:SetPlacementPlain( p )
	end
	local aspect = row.auras[ 0 ]
	if aspect then
		local tex = TestMode.MuiTestIcon( n )
		if tex then aspect.slot:SetBackgroundTexture( tex ) end
		Group.Show( aspect.slot, tex and not row.offline or false )
	end
	row.effects, row.nextEffect = {}, nil
	row.shard = Config.profile.groupFrameShard and "MUI" or nil
	if not Config.profile.groupFrameDetails then Group.ClearDetails( row ); return end
	Group.Text( row, "class", Config.profile.groupFrameClass and Group.CLASS_MARKS[ row.cls ] or nil, E.Units.CLASS_CSS[ row.cls ] )
	Group.Show( row.arrow, Config.profile.groupFrameArrow and not row.offline )
	if row.arrow and Config.profile.groupFrameArrow then
		row.arrow:PlayRotationEffect( 0, n * 0.9, 150, EA_MONOTONOUS_INCREASE )
	end
end

local function paintSample( row, kind, n, now )
	local inactive = row.offline or row.dead
	local hp = row.sampleHp
	local pct = inactive and 100 or TestMode.MuiTestPercent( now, n )
	hp.value, hp.valuePercents = pct * 10000, pct
	row.health = not inactive and hp or nil
	row.manaValue = not inactive and TestMode.MuiTestPercent( now, n + 4 ) or nil
	row.wounds = not inactive and n % 5 or nil
	row.distance = not row.offline and (n * 11) % 70 or nil
	local range = Group.RangeThreshold()
	local far = row.distance and range > 0 and row.distance > range
	local fill = row.offline and Config.profile.colors.offlineFill or Bars.HpFillColor( hp, row.dead, Group.PartyClassColor( row.cls ) )
	local dim = far and (Config.profile.rangeFadeAlpha or 0.55) or Bars.GroupSlotDimMul( row.offline )
	if dim < 1 then fill = Bars.DimColorAlpha( fill, dim ) end
	if row.bar then
		Bars.RefreshBar( row.bar, row.hpFill, row.hpText, hp, fill, row.fillWidth )
		if inactive then Bars.SetBarText( row.hpText, row.dead and L.STATE_DEAD or L.STATE_OFFLINE ) end
	else
		Group.SetRaidHPFill( row.hpFill, pct, fill, row.fillWidth )
	end
	Group.Show( row.hpFill, true )
	Bars.RefreshAbsorb( row.absorb, row.hpFill, row.health, row.fillWidth )
	Group.PaintDetails( row, far )
	-- Icons, ordering and filters only change on layout or expiry. In
	-- between, update the countdown from the slot's absolute deadline.
	if not row.nextEffect or now >= row.nextEffect then
		local effects = inactive and row.effects or TestMode.MuiTestEffects( row.effects, now, n, 6, Config.profile.groupAuraList )
		local filtered = Group.GroupToolsAuras( kind, n, effects, row )
		Auras.RefreshBuffSlots( row.auras, nil, row.bar and Auras.BUFF_MODE_SPLIT or nil, nil, nil, filtered, now )
		row.nextEffect = effects.nextExpiry or math.huge
	elseif row.auras.groupTimers then
		Auras.TickGroupBuffTimers( row.auras, now )
	end
	Group.Show( row.slot, true )
end

local function hideSamples( panel )
	if not panel.previewing then return end
	for _, row in pairs( panel.samples ) do
		if Group.hovered == row then Group.HoverRow( nil ) end
		if row.selected then
			row.selected = false
			if panel.owner == row then
				for _, edge in ipairs( panel.ring ) do Group.Show( edge, false ) end
			end
		end
		Group.Show( row.slot, false )
	end
	panel.previewing = false
	local before = panel.before
	Group.Place( panel.widget, nil, nil, before.sizeX, before.sizeY )
	panel.widget:Show( false )
end

function Group.GroupToolsTestEnd()
	for _, panel in pairs( Group.panels ) do hideSamples( panel ) end
end

function Group.GroupToolsPreview( kind )
	local panel = Group.panels[ kind ]
	if not panel.widget then return false end
	local isRaid = kind == "raid"
	local manual = TestMode.active and (TestMode.active.party or TestMode.active.raid)
	local auto = Group.autoSamples and not manual and ((isRaid and not Config.profile.useStockRaid)
		or (not isRaid and Config.profile.showParty and not Config.profile.useStockParty))
	if not (manual and TestMode.active[ kind ] or auto) or E.Visibility.uiHidden or group.IsExist() or raid.IsExist() then
		hideSamples( panel )
		return false
	end
	if not panel.previewing then panel.before = panel.widget:GetPlacementPlain() end
	panel.previewing = true
	panel.samples = panel.samples or {}
	Group.GroupToolsLayout( kind, false )
	for _, rec in pairs( panel.buttons ) do Group.Show( rec.widget, false ); rec.visible = false end
	local w, h = Group.GroupFrameSize( kind )
	local horizontal = Config.profile.groupFrameHorizontal
	local count = isRaid and Group.RAID_SLOTS or (Config.profile.groupFrameShowSelf and Roster.PARTY_SLOTS or Roster.PARTY_SLOTS - 1)
	local perGroup = Roster.PARTY_SLOTS
	if not manual then count, perGroup = isRaid and 6 or 3, 3 end
	local cols = horizontal and math.min( count, perGroup ) or math.ceil( count / perGroup )
	local now = common.GetAbsTimeMs()
	for n = 1, count do
		local row = panel.samples[ n ] or sampleRow( panel, kind, n )
		panel.samples[ n ] = row
		if row then
			local i, g = (n - 1) % perGroup, math.floor( (n - 1) / perGroup )
			row.dead, row.offline = n % 12 == 4, n % 12 == 5
			Group.LayoutRow( kind, row, (horizontal and i or g) * (w + Group.GAP), Group.TOOLBAR_H + (horizontal and g or i) * (h + Group.GAP), w, h )
			layoutSample( row, n )
			paintSample( row, kind, n, now )
		end
	end
	for n = count + 1, #panel.samples do Group.Show( panel.samples[ n ].slot, false ) end
	panel.sampleCount, panel.cursor = count, 0
	Group.Place( panel.widget, nil, nil, cols * (w + Group.GAP), Group.TOOLBAR_H + count / cols * (h + Group.GAP) )
	panel.widget:Show( true )
	return true
end

function Group.GroupToolsTestTick( kind, now )
	local panel = Group.panels[ kind ]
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
function Group.GroupToolsCombatStart()
	if not Group.autoSamples then return end
	Group.autoSamples = false
	Group.GroupToolsTestEnd()
end

function Group.GroupToolsEditMode( active )
	Group.preview = active
	Group.autoSamples = active and E.UnitEvents.roleUnit.player and not object.IsInCombat( E.UnitEvents.roleUnit.player )
	if active then
		Group.HoverRow( nil )
		Group.ClearTooltip()
		for _, panel in pairs( Group.panels ) do panel.hover, panel.hideAt = false, nil end
	end
	Group.RefreshParty()
	Group.RefreshRaid()
end
