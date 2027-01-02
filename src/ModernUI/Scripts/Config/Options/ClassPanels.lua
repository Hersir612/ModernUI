-- SPDX-License-Identifier: GPL-3.0-or-later

local Config, ClassBar, TestMode = E.Config, E.ClassBar, E.TestMode
local function selected()
	return Config.selectedClass or ClassBar._classCache or "BARD"
end

local function edit()
	local panels, class = Config.profile.classPanels, selected()
	panels[ class ] = panels[ class ] or {}
	return panels[ class ]
end

local function commit( mode )
	Config.SaveSettings()
	if mode and selected() == ClassBar._classCache then
		E.Stock.ApplyStockPlates()
		E.Player.RefreshPlayer()
	end
	Config:ApplyChanges( { "classPanels" } )
end

function Config.SelectPanelClass( _, class )
	Config.selectedClass = class
	local preview = TestMode.active and TestMode.active.class
	if preview then
		preview.className = selected()
		ClassBar.RefreshClassBar()
	end
end

local function isStock()
	local panel = Config.ClassPanel( selected() )
	return panel and panel.stock or false
end

local function modeButtons( args, ACH )
	local function modernLabel()
		return isStock() and "ModernUI" or string.format( L.CLASS_CURRENT, "ModernUI" )
	end
	local function stockLabel()
		return isStock() and string.format( L.CLASS_CURRENT, L.CLASS_STOCK ) or L.CLASS_STOCK
	end
	args.modern = ACH:Execute( modernLabel, nil, 3, function()
		local panel = edit()
		panel.stock, panel.stockPlayer = nil, nil
		commit( true )
	end, nil, nil, 0.48, nil, nil, function() return not isStock() end )
	args.modern.refreshPage = true
	-- Ace passes the same control info to confirmation and execution. Do not
	-- apply a stale answer to a newly selected class or profile.
	local function confirm( info )
		info.panelProfile = Config.profile
		return L.CLASS_CONFIRM
	end
	for class in pairs( Config.classResources ) do
		local embedded = Config.playerResources[ class ]
		local node = ACH:Execute( stockLabel, nil, 4, function( info )
			if selected() ~= class or (embedded and info.panelProfile ~= Config.profile) then return end
			local panel = edit()
			panel.stock, panel.stockPlayer = true, embedded and true or nil
			if TestMode.active and TestMode.active.class then TestMode.MuiTestStop( false, "class" ) end
			commit( true )
		end, nil, embedded and confirm, 0.48, nil, nil, isStock, function() return selected() ~= class end )
		node.refreshPage = true
		args[ "stock_" .. class ] = node
	end
end

local function resourceControls( args, ACH, class, name, order, cold )
	local function hidden() return selected() ~= class end
	local label = L[ "RESOURCE_" .. name ]
	if not cold then
		args[ "show_" .. name ] = ACH:Toggle( label, nil, order, nil, nil, 0.48, function()
			local panel = Config.ClassPanel( class )
			return not (panel and panel.hidden and panel.hidden[ name ])
		end, function( _, value )
			if selected() ~= class then return end
			local panel = edit()
			panel.hidden = panel.hidden or {}
			panel.hidden[ name ] = not value or nil
			commit()
		end, nil, hidden )
	end
	if name == "EngineerOverheating" then label = L.CLASS_HEATING end
	args[ "color_" .. name ] = ACH:Color( label, nil, order + 1, false, 0.48, function()
		local c = ClassBar.ResourceColor( class, name )
		return c.r, c.g, c.b, c.a
	end, function( _, r, g, b )
		if selected() ~= class then return end
		local panel = edit()
		panel.colors = panel.colors or {}
		panel.colors[ name ] = { r = r, g = g, b = b, a = ClassBar.ResourceColor( class, name ).a }
		commit()
	end, nil, hidden )
end

local function overrideControls( args, ACH, row, order )
	local key = row.key
	local function inherits()
		local panel = Config.ClassPanel( selected() )
		return not panel or panel[ key ] == nil
	end
	local enable = ACH:Toggle( Config.L( row.label ), nil, order, nil, nil, 0.48,
		function() return not inherits() end, function( _, enabled )
			local panel = edit()
			local value = Config.profile[ key ]
			if enabled and row.kind == "stepper" then
				value = math.max( row.min, math.min( row.max, value ) )
			end
			if enabled then panel[ key ] = value else panel[ key ] = nil end
			commit()
		end )
	enable.refreshPage = true
	args[ "override_" .. key ] = enable
	local function get() return Config.ClassSetting( selected(), key ) end
	local function set( _, value )
		edit()[ key ] = value
		commit()
	end
	if row.kind == "stepper" then
		args[ "own_" .. key ] = ACH:Range( Config.L( row.label ), nil, order + 1,
			{ min = row.min, max = row.max, step = row.step }, 0.48, get, set, inherits )
	else
		args[ "own_" .. key ] = ACH:Toggle( L.CLASS_ENABLED, nil, order + 1, nil, nil, 0.48, get, set, inherits )
	end
end

function Config.BuildClassPanelOptions( page, rows, testButton )
	local args, ACH, labels = page.args, E.Libs.ACH, {}
	for class, names in pairs( Config.classResources ) do
		labels[ class ] = L[ "PANEL_" .. class ]
		for i, name in ipairs( names ) do resourceControls( args, ACH, class, name, 6 + i * 2 ) end
	end
	resourceControls( args, ACH, "ENGINEER", "EngineerCooling", 10, true )
	args.class = ACH:Select( L.CLASS_SELECT, nil, 1, labels, nil, 0.48, selected, Config.SelectPanelClass )
	args.class.refreshPage = true
	testButton( page, "class", "TEST_CLASS", 2 )
	args.test_class.func = function() TestMode.MuiTestCommand( "class", selected() ) end
	modeButtons( args, ACH )
	args.resources = ACH:Header( L.CLASS_RESOURCES, 5 )
	args.overrides = ACH:Header( L.CLASS_OVERRIDES, 20 )
	args.common = ACH:Header( L.CLASS_COMMON, 60 )
	local function notBard() return selected() ~= "BARD" end
	args.tracker = ACH:Header( L.CLASS_TRACKER, 40, nil, nil, notBard )
	testButton( page, "bard", "CFG_CAT_BARD", 41 )
	args.test_bard.hidden = notBard
	for index, row in ipairs( rows ) do
		local node = args[ row.key ]
		node.width = 0.48
		if row.tracker then
			node.order, node.hidden = 41 + index, notBard
		else
			node.order, node.refreshPage = 60 + index, true
			overrideControls( args, ACH, row, 20 + 2 * index )
		end
	end
end
