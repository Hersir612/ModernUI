-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Config = E.Config
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents

local function classBarBg()
	if Config.profile and Config.profile.colors and Config.profile.colors.groupBg then
		return Config.profile.colors.groupBg
	end
	return { r = 0, g = 0, b = 0, a = 0.30 }
end

function ClassBar.BindClassBar()
	if not ClassBar.wtClassBar then return end
	-- Hide the XDB-declared template children — Lua-built clones will replace
	-- them at refresh time.
	local pipTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarPip", false )
	if pipTpl then pipTpl:Show(false) end
	local lineTpl = ClassBar.wtClassBar:GetChildChecked( "ClassBarLine", false )
	if lineTpl then lineTpl:Show(false) end
	-- Optional MainFrame 9-slice chrome behind the bar contents (default off).
	ClassBar.wtClassBarChrome = ClassBar.wtClassBar:GetChildChecked( "ClassBarChrome", false )
	ClassBar.wtClassBar:SetBackgroundColor(classBarBg())
	ClassBar.wtClassBar:Show(false)
end

local liveSize
local function resizeBar( w, needW, needH )
	if ClassBar._lastNeedW ~= needW or ClassBar._lastNeedH ~= needH then
		local p = w:GetPlacementPlain()
		p.sizeX, p.sizeY = needW, needH
		w:SetPlacementPlain( p )
		ClassBar._lastNeedW, ClassBar._lastNeedH = needW, needH
	end
end

local function paintRows( infos, timerName, timers, wounds, preview )
	local width, height = 0, 0
	for _, row in pairs( ClassBar._rows ) do
		local n = row.pips and #row.pips or 0
		if n > 0 then width = math.max( width, n * row.pipW + (n - 1) * ClassBar.PIP_GAP ) end
		height = height + row.pipH + ClassBar.ROW_GAP
	end
	if width == 0 then width = 3 * ClassBar.EffPipW() + 2 * ClassBar.PIP_GAP end
	for name, row in pairs( ClassBar._rows ) do
		local cold = name == "EngineerOverheating" and infos[ name ].value < 0
		local color = ClassBar.ResourceColor( ClassBar.displayClass, cold and "EngineerCooling" or name )
		local old = row.color
		if old.r ~= color.r or old.g ~= color.g or old.b ~= color.b or old.a ~= color.a then
			row.color = E.Formatting.DeepCopy( color )
			row.lastVal, row.lastPaintedValue = nil, nil
			if row.barBg then row.barBg:SetBackgroundColor( ClassBar.FadedColor( color ) ) end
		end
		if row.kind == "bar" then ClassBar.PaintBarRow( row, infos[ name ], width )
		else ClassBar.PaintRow( row, infos[ name ].value ) end
	end
	local startY = ClassBar.PADDING + height
	local extra = ClassBar.RefreshBarriers( width, startY, timerName, timers )
	extra = extra + ClassBar.RefreshWoundTimeline( width, startY, wounds, preview )
	if extra > 0 then height = height + extra else height = height - ClassBar.ROW_GAP end
	local w = ClassBar.wtClassBar
	if height <= 0 then
		ClassBar.HideClassBarTooltip( ClassBar )
		w:Show( false )
		return
	end
	local needW, needH = width + 2 * ClassBar.PADDING, height + 2 * ClassBar.PADDING
	resizeBar( w, needW, needH )
	local chrome = ClassBar.Setting( "classBarChrome" )
	if ClassBar.wtClassBarChrome then ClassBar.wtClassBarChrome:Show( chrome == true ) end
	w:SetBackgroundColor( chrome and { r = 0, g = 0, b = 0, a = 0 } or classBarBg() )
	w:Show( true )
	if E.Widgets.AssertReactorLocked then E.Widgets.AssertReactorLocked( w ) end
end

local function render( class, snapshot, preview )
	if E.Visibility.uiHidden then ClassBar.wtClassBar:Show( false ); return end
	local panel = Config.ClassPanel( class )
	local vars = ClassBar.CLASS_VARS[ class ] or {}
	local infos, timerName, timers, wounds = {}, ClassBar.timed[ class ], nil, nil
	if preview or not (panel and panel.stock) then
		for _, name in ipairs( vars ) do
			if not (panel and panel.hidden and panel.hidden[ name ]) then
				if name == timerName then timers = snapshot[ name ]
				elseif ClassBar.RenderKind( name ) == "timeline" then wounds = snapshot[ name ]
				else infos[ name ] = snapshot[ name ] end
			end
		end
	end
	local rebuild = ClassBar.displayClass ~= class
	ClassBar.displayClass = class
	local w, h, font = ClassBar._wScale(), ClassBar._hScale(), ClassBar._fontSize()
	if ClassBar._lastWScale ~= w or ClassBar._lastHScale ~= h or ClassBar._lastFontSize ~= font then
		rebuild = true
		ClassBar.DestroyBarrierSlots()
		ClassBar._lastWScale, ClassBar._lastHScale, ClassBar._lastFontSize = w, h, font
	end
	-- Compare identities as well as counts: a spec can exchange two equal-sized rows.
	for name, row in pairs( ClassBar._rows ) do
		local info = infos[ name ]
		if not info or (info.maxValue ~= row.maxValue and (row.kind ~= "bar"
			or name == "MaterielEnergyType" or ClassBar.RenderKind( name, info.maxValue ) ~= "bar")) then
			rebuild = true
		end
	end
	for name in pairs( infos ) do
		if not ClassBar._rows[ name ] then rebuild = true end
	end
	if rebuild then ClassBar.RebuildAllRows( vars, infos ) end
	paintRows( infos, timerName, timers, wounds, preview )
end

local function refreshLive( class, keepWounds )
	local previous = ClassBar.resources
	ClassBar.resources = ClassBar.ReadResources( class, nil, keepWounds and ClassBar.liveClass == class )
	local changed = ClassBar.liveClass ~= class
	ClassBar.liveClass = class
	for _, name in ipairs( ClassBar.CLASS_VARS[ class ] or {} ) do
		if (previous[ name ] == nil) ~= (ClassBar.resources[ name ] == nil) then changed = true end
	end
	if changed then E:SendMessage( "MUI_CLASS_AVAILABILITY" ) end
end

function ClassBar.RefreshClassBar( liveEvent, keepWounds )
	if not ClassBar.wtClassBar then return end
	local class = ClassBar.AvatarClassName()
	local preview = TestMode.active and TestMode.active.class
	-- A hidden live panel still participates in mover anchors. Preserve its
	-- dimensions even if there are no live rows to measure after the sample.
	if preview and not liveSize then
		liveSize = ClassBar.wtClassBar:GetPlacementPlain()
	elseif not preview and liveSize then
		resizeBar( ClassBar.wtClassBar, liveSize.sizeX, liveSize.sizeY )
		liveSize = nil
	end
	if not preview or liveEvent then refreshLive( class, keepWounds ) end
	if preview then
		local selected = preview.className or class or "BARD"
		preview.now = common.GetAbsTimeMs()
		render( selected, ClassBar.ReadResources( selected, preview ), preview )
	else
		render( class, ClassBar.resources, false )
	end
end

-- Pool changes can arrive in bursts. Other resources, the target plate and
-- the protection buff have independent event sources.
function ClassBar.OnWoundsChanged()
	if ClassBar.liveClass ~= "STALKER" then return end
	local previous = ClassBar.resources.StalkerWounds
	local info = ClassBar.ReadWounds( nil, previous )
	ClassBar.resources.StalkerWounds = info
	local changed = (previous == nil) ~= (info == nil)
	if changed then E:SendMessage( "MUI_CLASS_AVAILABILITY" ) end
	if E.Visibility.uiHidden or (TestMode.active and TestMode.active.class) then return end
	if changed then
		render( "STALKER", ClassBar.resources, false )
	elseif ClassBar.timeline then
		local row = ClassBar.timeline
		ClassBar.RefreshWoundTimeline( row.width, row.startY, info, false )
	end
end

local lastTick = 0
function ClassBar.ClassBarOnFrameTick( timeMs )
	local wounds = ClassBar.timeline or ClassBar.resources.StalkerWounds
	if not (wounds or ClassBar._barrierSlots[ 1 ]) or timeMs - lastTick < 100 or E.Visibility.uiHidden then return end
	lastTick = timeMs
	if wounds then ClassBar.TickWounds( timeMs ) end
	if ClassBar._barrierSlots[ 1 ] then ClassBar.TickBarriers( timeMs ) end
end

function ClassBar.ExpireTimers( now )
	if TestMode.active and TestMode.active.class then ClassBar.RefreshClassBar(); return end
	local class = ClassBar.liveClass
	local key = ClassBar.timed[ class ]
	local info = ClassBar.resources[ key ]
	if not info then return end
	for i = #info.slots, 1, -1 do
		local deadline = info.slots[ i ].expiresAt
		if deadline > 0 and deadline <= now then table.remove( info.slots, i ) end
	end
	if #info.slots == 0 then
		ClassBar.resources[ key ] = nil
		E:SendMessage( "MUI_CLASS_AVAILABILITY" )
	end
	render( class, ClassBar.resources, false )
end

local owners = {}
for class, names in pairs( ClassBar.CLASS_VARS ) do
	for _, name in ipairs( names ) do owners[ name ] = class end
end

function ClassBar.OnVariableValueChanged( params )
	local name = params and params.sysName
	if name and (not owners[ name ] or owners[ name ] ~= ClassBar.AvatarClassName()) then return end
	ClassBar.RefreshClassBar( true, name ~= nil )
	if Config.profile and Config.profile.npClassResources then E:SendMessage( "MUI_RESOURCES_CHANGED" ) end
end

function ClassBar.OnVariableRemoved( params )
	if not params or not params.id then return end
	for name, id in pairs( ClassBar.variableIds ) do
		if id == params.id then
			ClassBar.variableIds[ name ] = nil
			ClassBar.OnVariableValueChanged()
			return
		end
	end
end

function ClassBar.RefreshClassBarOnAvatarCreated()
	ClassBar.ResetWoundTimeline()
	lastTick = 0
	ClassBar._classCache, ClassBar.variableIds = nil, {}
	UnitEvents.SyncPlayerManaEvent( UnitEvents.RoleFrame( "player" ), ClassBar.AvatarClassName() )
	ClassBar.RefreshClassBar( true )
end
