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

local function paintRows( vars, infos, hasBarriers, barriersList )
	-- Resize the bar to fit the widest row (+ padding + barriers row).
	-- Each pip row computes its own width from row.pipW × pip count, since
	-- some classes (stalker) override pipW for narrow strip-style segments.
	local maxRowW = 0
	for _, row in pairs( ClassBar._rows ) do
		if row and row.pips and #row.pips > 0 then
			local pipW = row.pipW or ClassBar.EffPipW( nil )
			local rowW = #row.pips * pipW + math.max( 0, #row.pips - 1 ) * ClassBar.PIP_GAP
			-- Account for group gaps if the row has them.
			if (row.groupSize or 0) > 0 and (row.groupGap or 0) > 0 then
				local groupBoundaries = math.max( 0, math.floor( (#row.pips - 1) / row.groupSize ) )
				rowW = rowW + groupBoundaries * row.groupGap
			end
			if rowW > maxRowW then maxRowW = rowW end
		end
	end
	-- Bar-kind rows + barriers each occupy a full row width; reserve at
	-- least 3 default-width cells of pip-space if no pip row exists.
	local hasBarRow = false
	for _, row in pairs( ClassBar._rows ) do
		if row and row.kind == "bar" then hasBarRow = true; break end
	end
	if (hasBarriers or hasBarRow) and maxRowW == 0 then
		maxRowW = 3 * ClassBar.EffPipW( nil ) + 2 * ClassBar.PIP_GAP
	end
	local needW    = ClassBar.PADDING * 2 + maxRowW
	-- Sum each rendered row's actual pipH so heterogeneous-height rows
	-- (e.g. stalker's 10px arrow strip alongside a 18px materiel row)
	-- get correct vertical reservation.
	local rowCount, pipsH = 0, 0
	for _, row in pairs( ClassBar._rows ) do
		if row then
			rowCount = rowCount + 1
			pipsH    = pipsH + (row.pipH or ClassBar.EffPipH( nil ))
		end
	end
	if rowCount > 0 then pipsH = pipsH + (rowCount - 1) * ClassBar.ROW_GAP end
	local needH    = ClassBar.PADDING * 2 + pipsH
	local fullW    = needW - ClassBar.PADDING * 2

	-- Paint each row from its current value.
	for _, varName in ipairs( vars ) do
		local row  = ClassBar._rows[ varName ]
		local info = infos[ varName ]
		if row and row.kind == "bar" then
			if varName == "DruidMana" then
				-- The colour picker edits its table in place.
				local c = Config.profile.colors.mpMana
				local old = row.color
				if old.r ~= c.r or old.g ~= c.g or old.b ~= c.b or old.a ~= c.a then
					row.color = { r = c.r, g = c.g, b = c.b, a = c.a }
					row.barBg:SetBackgroundColor(ClassBar.FadedColor( c ))
					if row.barFill then row.barFill:SetBackgroundColor(c) end
				end
			end
			ClassBar.PaintBarRow( row, info, fullW )
		else
			local val = (type( info ) == "table" and info.value) or 0
			ClassBar.PaintRow( row, val )
		end
	end

	-- Barriers row goes below the last pip row; grow bar height to fit it.
	local barriersStartY = ClassBar.PADDING + pipsH + (rowCount > 0 and ClassBar.ROW_GAP or 0)
	local barriersH      = ClassBar.RefreshBarriers( needW, barriersStartY, barriersList )
	needH = needH + barriersH

	if ClassBar._lastNeedW ~= needW or ClassBar._lastNeedH ~= needH then
		local p = ClassBar.wtClassBar:GetPlacementPlain()
		if type( p ) == "table" and (p.sizeX ~= needW or p.sizeY ~= needH) then
			p.sizeX, p.sizeY = needW, needH
			ClassBar.wtClassBar:SetPlacementPlain(p)
		end
		ClassBar._lastNeedW, ClassBar._lastNeedH = needW, needH
	end

	-- Toggle chrome layer + adjust the bar's flat backdrop so they don't
	-- both render at full alpha.
	if ClassBar.wtClassBarChrome and ClassBar.wtClassBarChrome.IsValid and ClassBar.wtClassBarChrome:IsValid() then
		local chromeOn = Config.profile and Config.profile.classBarChrome
		ClassBar.wtClassBarChrome:Show(chromeOn and true or false)
		local bg = chromeOn and { r = 0, g = 0, b = 0, a = 0 } or classBarBg()
		ClassBar.wtClassBar:SetBackgroundColor(bg)
	end

	ClassBar.wtClassBar:Show(true)
	if E.Widgets.AssertReactorLocked then E.Widgets.AssertReactorLocked( ClassBar.wtClassBar ) end
end

function ClassBar.RefreshClassBar()
	if TestMode.active and TestMode.active.class then TestMode.active.class.now = common.GetAbsTimeMs() end
	if not ClassBar.wtClassBar then return end
	-- Respect the all-UI hide (cinematics / EVENT_INTERFACE_TOGGLE). Class
	-- resource events keep firing during a cutscene; without this guard they'd
	-- re-show the bar that OnInterfaceToggle just hid.
	if E.Visibility.uiHidden then ClassBar.wtClassBar:Show(false); return end
	local vars  = ClassBar.ClassBarVars()
	local cls   = ClassBar.AvatarClassName()
	-- hasBarriers needs at least one ACTIVE entry (damage > 0). The raw
	-- list always reports max-slot count even when nothing's up.
	local hasBarriers  = false
	local barriersList = nil
	if cls == "PALADIN" then
		barriersList = ClassBar.ReadBarriersList()
		for _, e in ipairs( barriersList ) do
			if (e.damage or 0) > 0 then hasBarriers = true; break end
		end
	end
	-- Decide whether to rebuild rows. We rebuild on count change (spec swap
	-- or a previously-empty resource gaining data) or maxValue change
	-- (talent boost) for pip rows. Bar rows are singletons whose layout
	-- doesn't depend on maxValue.
	local needsRebuild = false
	-- A pip-size or font-size change (settings stepper) resizes every pip /
	-- text widget, so the existing widgets must be recreated — refresh alone
	-- keeps their old dimensions. Track the last-applied dims and force a
	-- rebuild on change; also drop the barrier slots so their text re-formats.
	local wS, hS, fS = ClassBar._wScale(), ClassBar._hScale(), ClassBar._fontSize()
	if ClassBar._lastWScale ~= wS or ClassBar._lastHScale ~= hS or ClassBar._lastFontSize ~= fS then
		needsRebuild = true
		ClassBar.DestroyBarrierSlots()
		ClassBar._lastWScale, ClassBar._lastHScale, ClassBar._lastFontSize = wS, hS, fS
	end
	local existing = 0
	for _ in pairs( ClassBar._rows ) do existing = existing + 1 end
	-- Read each active var's resource info exactly once per refresh. Was 2-3x:
	-- the active-count scan, the maxValue-change check and the paint pass each
	-- called readResource. The synthetic readers are the costly ones
	-- (PriestFanaticism = 2x GetVariableInfo, StalkerArrows = GetStalkerCartridge),
	-- so caching their result -- not the raw C call -- is what pays off.
	local infos = {}
	for _, varName in ipairs( vars ) do
		infos[ varName ] = ClassBar.ReadResource( varName )
	end
	ClassBar.resources = infos
	-- Active count = vars that currently produce data. Filtered-out vars
	-- (e.g. stalker cartridges before any charge) shouldn't be counted.
	local activeCount = 0
	for _, varName in ipairs( vars ) do
		local info = infos[ varName ]
		if type( info ) == "table" then
			if ClassBar.RenderKind( varName ) == "bar" or (info.maxValue and info.maxValue > 0) then
				activeCount = activeCount + 1
			end
		end
	end
	if activeCount == 0 and not hasBarriers then
		ClassBar.DestroyBarrierSlots()
		for varName, row in pairs( ClassBar._rows ) do
			ClassBar.DestroyRow( row )
			ClassBar._rows[ varName ] = nil
		end
		ClassBar.wtClassBar:Show(false)
		return
	end
	if existing ~= activeCount then
		needsRebuild = true
	else
		for _, varName in ipairs( vars ) do
			local row = ClassBar._rows[ varName ]
			if row and ClassBar.RenderKind( varName ) == "pips" then
				local info = infos[ varName ]
				local maxV = (type( info ) == "table" and info.maxValue) or 0
				if row.maxValue ~= maxV then needsRebuild = true; break end
			end
		end
	end
	if needsRebuild then ClassBar.RebuildAllRows( vars, infos ) end

	paintRows( vars, infos, hasBarriers, barriersList )
end

-- The avatar variables any class bar reads: every CLASS_VARS name, plus the
-- two the priest's synthetic fanaticism is built from. Built once.
local _barVars = { PriestFaith = "PRIEST", PriestZeal = "PRIEST" }
for class, names in pairs( ClassBar.CLASS_VARS ) do
	for _, name in ipairs( names ) do _barVars[ name ] = class end
end

-- ADDED and VALUE_CHANGED both carry sysName. They fire for
-- every game-design variable of the avatar, not only the class resources; a
-- change of one no bar reads repaints nothing (a full refreshClassBar re-read
-- and re-laid out the whole bar for it). Without a sysName, refresh anyway.
function ClassBar.OnVariableValueChanged( params )
	if ClassBar._classCache == "DRUID" then return end
	local name = params and params.sysName
	if name ~= nil then
		local class = _barVars[ name ]
		if not class or (ClassBar._classCache and ClassBar._classCache ~= class) then return end
	end
	ClassBar.RefreshClassBar()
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

-- EVENT_AVATAR_BARRIERS_CHANGED has no params; just re-read GetBarriersInfo
-- and let refreshClassBar re-layout. Cheap enough to do every barriers tick.
function ClassBar.OnAvatarBarriersChanged( _params )
	ClassBar.RefreshClassBar()
end

-- EVENT_TALENTS_CHANGED: spec changed — variable set + maxValues may shift.
-- Force a full rebuild on next refresh.
function ClassBar.OnTalentsChanged( _params )
	for varName, row in pairs( ClassBar._rows ) do
		ClassBar.DestroyRow( row )
		ClassBar._rows[ varName ] = nil
	end
	ClassBar.RefreshClassBar()
end

-- Lightweight tick called from Init.lua's OnFrame: only updates each visible
-- slot's fill width based on remainingTimeMs / avatar.GetBarriersDelay().
-- Skips full bar layout. Throttled to ~10Hz, which is smooth enough for the
-- shrinking-bar visual without being expensive.
local _classBarTickMs = 0
local CLASSBAR_TICK_MS = 100
function ClassBar.ClassBarOnFrameTick( timeMs )
	if not ClassBar._barrierSlots[ 1 ] then return end
	if ClassBar.AvatarClassName() ~= "PALADIN" then return end
	if (timeMs - _classBarTickMs) < CLASSBAR_TICK_MS then return end
	_classBarTickMs = timeMs
	-- The fill width now drains in the engine (PlayResizeEffect set up in
	-- refreshBarriers); this tick only advances each active slot's "%.1f"
	-- countdown from the stored expiresAt — no engine reads, no fill writes,
	-- no per-tick sort (barrier order is stable between barriers events).
	local now = common.GetAbsTimeMs()
	for i = 1, #ClassBar._barrierSlots do
		local slot = ClassBar._barrierSlots[ i ]
		if slot and (slot.expiresAt or 0) > 0
		and slot.timeText and slot.timeText.IsValid and slot.timeText:IsValid() then
			local rem = slot.expiresAt - now
			if rem < 0 then rem = 0 end
			local key = math.floor( rem / 100 )
			if slot.lastTimeKey ~= key then
				slot.lastTimeKey = key
				slot.timeText:SetVal("text", userMods.ToWString( string.format( "%.1f", rem / 1000 ) ))
			end
		end
	end
end

-- Called from OnAvatarCreated in Init.lua so the cache and the bar pick up
-- the freshly-loaded character.
function ClassBar.RefreshClassBarOnAvatarCreated()
	ClassBar._classCache, ClassBar.resources, ClassBar.variableIds = nil, {}, {}
	if UnitEvents.SyncPlayerManaEvent then UnitEvents.SyncPlayerManaEvent( UnitEvents.RoleFrame( "player" ), ClassBar.AvatarClassName() ) end
	for varName, row in pairs( ClassBar._rows ) do
		ClassBar.DestroyRow( row )
		ClassBar._rows[ varName ] = nil
	end
	ClassBar.DestroyBarrierSlots()
	ClassBar.RefreshClassBar()
end
