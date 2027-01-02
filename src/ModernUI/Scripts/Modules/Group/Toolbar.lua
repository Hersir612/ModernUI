-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group
local Roster = E.Roster
local Visibility = E.Visibility

function Group.GroupToolsCanReady()
	if Group.preview or Group.RaidMoveActive() or not avatar.IsExist() then return false end
	if raid.IsExist() then
		if not Roster.AmRaidAdmin() then return false end
	elseif group.IsExist() then
		local uid = avatar.GetUniqueId()
		if not uid or group.GetLeader() ~= uid then return false end
	else
		return false
	end
	return not Group.IsReadyCheckActive()
end

function Group.GroupToolsStartReady()
	if not Group.GroupToolsCanReady() then return end
	local api = raid.IsExist() and raid or group
	local info = api.GetReadyCheckInfo()
	if not (info and info.isInProgress) then api.StartReadyCheck() end
end

function Group.ClearTooltip( widget )
	if Group.tooltipOwner and (not widget or widget == Group.tooltipOwner) then
		E.ClassBar.HideClassBarTooltip( Group.tooltipOwner )
		Group.tooltipOwner = nil
	end
end

local function toolVisible( panel, key, moving )
	if Group.preview then return false end
	if moving then return key == "Cancel" end
	local g = tonumber( key )
	if g then return panel.count > 1 and panel.groups[ g ] or false end
	if key == "Consumables" then return panel.hover or Group.consumables end
	if key == "Ready" then return panel.hover and Group.GroupToolsCanReady() end
	return false
end

function Group.LayoutToolbar( panel )
	local x = 0
	local moving = panel == Group.panels.raid and Group.RaidMoveActive()
	for _, key in ipairs( Group.TOOL_NAMES ) do
		local rec = panel.buttons[ key ]
		if rec then
			local on = toolVisible( panel, key, moving ) or false
			Group.Show( rec.widget, on )
			rec.visible = on
			if on then
				local g = tonumber( key )
				local label = g and key or (key == "Cancel" and L.GROUP_TOOL_CANCEL or "")
				local width = key == "Cancel" and 88 or 22
				local active = (g and not Group.hiddenGroups[ g ]) or (key == "Consumables" and Group.consumables) or key == "Cancel"
				if rec.label ~= label then
					rec.widget:SetVal( "button_label", userMods.ToWString( label ) )
					rec.label = label
				end
				if rec.active ~= active then
					rec.widget:SetBackgroundColor( active and Group.TOOL_ACTIVE or Group.TOOL_BG )
					rec.active = active
				end
				Group.Place( rec.widget, x, 0, width, 20 )
				x = x + width + Group.GAP
			else
				Group.ClearTooltip( rec.widget )
			end
		end
	end
end

function Group.GroupToolsRefreshToolbar()
	if Group.activePanel and Group.activePanel.visible then Group.LayoutToolbar( Group.activePanel ) end
end

function Group.OnReactionMuiGroupHover( params )
	local panel = Group.activePanel
	if not panel or Visibility.uiHidden or Group.preview or not params or params.widget ~= panel.widget then return end
	if params.active then
		panel.hideAt = nil
		if not panel.hover then
			panel.hover = true
			Group.LayoutToolbar( panel )
		end
	else
		panel.hideAt = common.GetAbsTimeMs() + 350
	end
end

local function toolFrom( params )
	if not (params and params.sender and Group.activePanel and Group.activePanel.visible) or Visibility.uiHidden or Group.preview then return end
	local kind, key = params.sender:match( "^GroupTool(%l+)(%w+)$" )
	local rec = kind and Group.panels[ kind ] == Group.activePanel and Group.activePanel.buttons[ key ]
	if rec and rec.visible and (not params.widget or params.widget == rec.widget) then return kind, key end
end

local function toolTip( params, label )
	Group.tooltipOwner = params.widget
	E.ClassBar.ShowClassBarTooltip( label, params.x or 0, params.y or 0, nil, params.widget )
end

function Group.OnReactionMuiGroupToolHover( params )
	if not params then return end
	if not params.active then Group.ClearTooltip( params.widget ); return end
	local kind, key = toolFrom( params )
	if not kind or not key then return end
	local g = tonumber( key )
	local label = g and string.format( Group.hiddenGroups[ g ] and L.GROUP_SHOW or L.GROUP_HIDE, g )
		or L[ "GROUP_TOOL_" .. key:upper() ]
	toolTip( params, label )
end

local function resetSessionTools()
	Group.hiddenGroups, Group.consumables = {}, false
	Group.ClearTooltip()
	for _, panel in pairs( Group.panels ) do panel.hover, panel.hideAt = false, nil end
	Group.RaidMoveCancel( false )
end

function Group.GroupToolsRosterChanged( kind, exists )
	if Group.present[ kind ] ~= exists then
		Group.present[ kind ] = exists
		resetSessionTools()
	end
end

function Group.GroupToolsLayout( kind, visible )
	local panel = Group.panels[ kind ]
	panel.visible = visible
	if not panel.widget or not next( panel.buttons ) then return end
	if Config.profile ~= Group.lastProfile then
		Group.lastProfile = Config.profile
		resetSessionTools()
	end
	if not visible then
		if Group.activePanel == panel then Group.activePanel = nil; Group.ClearTooltip() end
		panel.hover, panel.hideAt = false, nil
		for _, row in pairs( panel.rows ) do
			if Group.hovered == row then Group.HoverRow( nil ) end
			row.id, row.distance = nil, nil
			Group.SelectRow( row )
		end
		return
	end
	Group.activePanel = panel
	local isRaid = kind == "raid"
	local moving = isRaid and Group.RaidMoveActive()
	panel.groups = panel.groups or {}
	panel.count = 0
	for g = 1, 4 do
		local occupied = false
		if isRaid then
			for i = 1, 6 do
				if Roster.raidMembers[ (g - 1) * 6 + i ] then occupied = true; break end
			end
			if not occupied then Group.hiddenGroups[ g ] = nil end
		end
		panel.groups[ g ] = occupied
		if occupied then panel.count = panel.count + 1 end
	end
	if isRaid and panel.count == 1 then Group.hiddenGroups = {} end
	local width, height = Group.GroupFrameSize( kind )
	Group.LayoutToolbar( panel )
	-- Reserve only the height. The action strip never shifts the member grid.
	local toolbarW = moving and 90 or (panel.count > 1 and panel.count * 24 or 0) + 48
	local columns, rows, order = 0, 0, 0
	local horizontal = Config.profile.groupFrameHorizontal
	for g = 1, (isRaid and 4 or 1) do
		if not isRaid or (moving and Group.RaidMoveShowingSlot( (g - 1) * 6 + 1 ))
			or (panel.groups[ g ] and not Group.hiddenGroups[ g ]) then
			for i = 1, 6 do
				local n = (g - 1) * 6 + i
				local row = panel.rows[ n ]
				local occupied = isRaid and Roster.raidMembers[ n ] or (not isRaid and Roster.partyMembers[ n ])
				if row and (occupied or moving and Group.RaidMoveShowingSlot( n )) then
					local col = horizontal and (i - 1) or order
					local line = horizontal and order or (i - 1)
					Group.LayoutRow( kind, row, col * (width + Group.GAP), Group.TOOLBAR_H + line * (height + Group.GAP), width, height )
					columns, rows = math.max( columns, col + 1 ), math.max( rows, line + 1 )
				end
			end
			order = order + 1
		end
	end
	Group.Place( panel.widget, nil, nil, math.max( toolbarW, columns * (width + Group.GAP) ), Group.TOOLBAR_H + rows * (height + Group.GAP) )
end

function Group.OnReactionMuiGroupTool( params )
	if not (params and params.active) then return end
	local kind, key = toolFrom( params )
	if not kind then return end
	if key == "Ready" then Group.GroupToolsStartReady()
	elseif key == "Cancel" then Group.RaidMoveCancel( true )
	elseif key == "Consumables" then
		Group.consumables = not Group.consumables
		if kind == "raid" then Group.RefreshRaid() else Group.RefreshParty() end
	elseif kind == "raid" and tonumber( key ) and not Group.RaidMoveActive() then
		local g = assert( tonumber( key ) )
		Group.hiddenGroups[ g ] = not Group.hiddenGroups[ g ]
		Group.RefreshRaid()
		Group.RefreshReadyCheck()
	end
end

function Group.OnReactionMuiGroupDetailHover( params )
	if not params then return end
	if not params.active then
		if Group.hovered and Group.hovered.slot == params.widget then Group.HoverRow( nil ) end
		Group.ClearTooltip( params.widget )
		return
	end
	if Visibility.uiHidden or Group.preview then return end
	for _, panel in pairs( Group.panels ) do
		local rows = panel.previewing and panel.samples or panel.visible and panel.rows
		if rows then
			for _, row in pairs( rows ) do
				if row.slot == params.widget then
					Group.HoverRow( row )
					if row.overflow then toolTip( params, row.overflow ) end
					return
				end
			end
		end
	end
end
