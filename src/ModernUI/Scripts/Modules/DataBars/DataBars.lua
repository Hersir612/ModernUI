-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Config = E.Config
local DataBars = E.DataBars
local TestMode = E.TestMode

--------------------------------------------------------------------------------
-- ModernUI :: DataBars
--
-- ElvUI-style progress bars (Tier 1 port of ElvUI DataBars):
--   * Experience   — avatar.GetExperience()     / EVENT_AVATAR_EXPERIENCE_CHANGED and EVENT_UNIT_LEVEL_CHANGED
--   * Reputation   — avatar.GetReputationsList() / EVENT_REPUTATION_*_CHANGED
--   * Spark (soul) — soulProgressLib.*           / EVENT_SOUL_PROGRESS_EXPERIENCE_CHANGED
--
-- Each bar is an independent draggable holder, shaped like PlayerResolveBar:
-- a trough panel + Common/BarFill + Common/BarText + a pointing reaction that
-- drives the hover tooltip. Geometry (orientation + length + thickness) is
-- read at bindDataBar time from settings and live-reapplied by rebindDataBars
-- when it changes in ConfigForm. Fill colours reuse settings.colors.*.
--
-- Orientation: "horizontal" grows the fill left->right (sizeX); "vertical"
-- grows it bottom->top (sizeY anchored WIDGET_ALIGN_HIGH — the same trick the
-- AuraBars bottom-up stack uses).
--------------------------------------------------------------------------------

-- key ("exp"/"rep"/"spark") -> { holder, fill, text, key }
local _bars = {}
local expTooltipX, expTooltipY
local showExpTooltip

-- Fallback colours if settings.colors.* is somehow missing (deepFillDefaults
-- normally populates them; guard a half-migrated install).
local DEF_EXP_FILL   = { r = 0.00, g = 0.40, b = 1.00, a = 0.90 }
local DEF_REP_FILL   = { r = 0.55, g = 0.35, b = 0.85, a = 0.90 }
local DEF_SPARK_FILL = { r = 0.20, g = 0.80, b = 0.85, a = 0.90 }
local DEF_BAR_BG     = { r = 0.10, g = 0.10, b = 0.10, a = 0.80 }

-- Per-bar setting accessor: settings["<key>Bar<Suffix>"].
local function _get( key, suffix, default )
	if not Config.profile then return default end
	local v = Config.profile[ key .. "Bar" .. suffix ]
	if v ~= nil then return v end
	return default
end

local function _color( name, fallback )
	local c = Config.profile and Config.profile.colors and Config.profile.colors[ name ]
	return c or fallback
end

local function _num( n )
	if E.Units.FormatNumber then
		return E.Units.FormatNumber( n, Config.profile and Config.profile.numberPrefixStyle,
		                        Config.profile and Config.profile.decimalLength )
	end
	return tostring( n or 0 )
end

local function _clampFrac( f )
	if not f or f < 0 then return 0 elseif f > 1 then return 1 end
	return f
end

--------------------------------------------------------------------------------
-- Data fetchers. Each returns nil on any failure (the bar then hides), or a
-- table with at least { frac, pct } plus bar-specific fields for the tooltip.
--------------------------------------------------------------------------------

local function _playerReady()
	local id = E.UnitEvents.roleUnit and E.UnitEvents.roleUnit.player
	return (id and object.IsExist( id )) and id or nil
end

-- A shard may stop progression before the last XP threshold. Ignore the
-- API's fallback value of 1 so new characters keep their XP bar.
function DataBars.AtExperienceCap( span, id )
	if span <= 0 then return true end
	local cap = avatar.GetShardLevelCap()
	if type( cap ) ~= "number" or cap <= 1 then return false end
	id = id or _playerReady()
	local level = id and unit.GetLevel( id )
	return type( level ) == "number" and level >= cap
end

local function _expData( _full, id )
	local x = avatar.GetExperience()
	if type( x ) ~= "table" then return nil end
	local cur  = x.currentExp      or 0
	local base = x.currentLevelExp or 0
	local nxt  = x.nextLevelExp    or 0
	local span = nxt - base
	local atMax = DataBars.AtExperienceCap( span, id )
	local frac  = atMax and 1 or ((cur - base) / span)
	return {
		frac = frac, pct = math.floor( _clampFrac( frac ) * 100 + 0.5 ),
		cur = cur - base, need = atMax and 0 or span,
		rested = x.extraExp or 0, restedCap = x.extraExpCap or 0,
		bonus = x.bonus or 1, pvp = x.pvpExp or 0, atMax = atMax,
	}
end

-- Pick the tracked reputation: the faction whose value last changed
-- (lastRepFactionId), else the entry at the smallest list key.
local function _repEntry()
	local list = avatar.GetReputationsList()
	if type( list ) ~= "table" then return nil end
	local best, bestKey = nil, nil
	for k, e in pairs( list ) do
		if type( e ) == "table" and e.factionId then
			if DataBars.lastRepFactionId and e.factionId == DataBars.lastRepFactionId then return e end
			local nk = (type( k ) == "number") and k or 0
			if bestKey == nil or nk < bestKey then best, bestKey = e, nk end
		end
	end
	return best
end

local function _repData()
	local e = _repEntry()
	if type( e ) ~= "table" then return nil end
	local rep   = e.rep or 0
	local base  = e.repCurrLevel
	local nxt   = e.repNextLevel
	local atMax = (nxt == nil)
	local frac, cur, need
	if atMax or not base then
		frac, cur, need = 1, rep, 0
	else
		local span = nxt - base
		if span <= 0 then frac, cur, need = 1, rep - base, 0
		else                frac, cur, need = (rep - base) / span, rep - base, span end
	end
	return {
		frac = frac, pct = math.floor( _clampFrac( frac ) * 100 + 0.5 ),
		cur = cur, need = need, level = e.level, atMax = atMax,
	}
end

local function _sparkData( full )
	if type( soulProgressLib ) ~= "table" then return nil end
	local v = soulProgressLib.GetCurrentExperience()
	if type( v ) ~= "number" then return nil end
	local lvl = soulProgressLib.GetSoulLevelForExperience(v)
	if type( lvl ) ~= "number" then return nil end
	local base = soulProgressLib.GetExperienceBySoulLevel(lvl)     or 0
	local nxt  = soulProgressLib.GetExperienceBySoulLevel(lvl + 1)
	local maxL = soulProgressLib.GetMaxLevel()
	local atMax = (type( maxL ) == "number" and lvl >= maxL) or (type( nxt ) ~= "number")
	local frac, cur, need
	if atMax then
		frac, cur, need = 1, v - base, 0
	else
		local span = nxt - base
		if span <= 0 then frac, cur, need = 1, 0, 0
		else                frac, cur, need = (v - base) / span, v - base, span end
	end
	local d = {
		frac = frac, pct = math.floor( _clampFrac( frac ) * 100 + 0.5 ),
		level = lvl, maxLevel = maxL, cur = cur, need = need, atMax = atMax,
	}
	-- D6 (conservative): the bar only reads frac/pct/atMax/cur/need. The absolute
	-- totals and especially the XP cap (an extra GetExperienceBySoulLevel call) are
	-- tooltip-only, so compute them lazily — the periodic refresh passes false
	-- and skips the extra lib call; the hover handler passes full=true. Stock spark
	-- tooltip shows the cap best-effort (omitted if the lib can't supply it).
	if full then
		d.total     = v
		d.nextTotal = (type( nxt ) == "number") and nxt or nil
		d.remaining = need - cur
		local limit = (type( maxL ) == "number")
			and soulProgressLib.GetExperienceBySoulLevel(maxL) or nil
		d.limit     = (type( limit ) == "number") and limit or nil
	end
	return d
end

--------------------------------------------------------------------------------
-- Bar text
--------------------------------------------------------------------------------

local function _barText( rec, d )
	if not d then return "" end
	if d.atMax then return (L and L.DB_MAX) or "MAX" end
	if (rec.orient or "horizontal") == "vertical" then
		return string.format( "%d%%", d.pct )   -- compact for the narrow bar
	end
	local fmt = _get( rec.key, "TextFmt", "cur_next_pct" )
	if fmt == "pct" then
		return string.format( "%d%%", d.pct )
	elseif fmt == "cur_next" then
		return _num( d.cur ) .. " / " .. _num( d.need )
	end
	return _num( d.cur ) .. " / " .. _num( d.need ) .. string.format( " (%d%%)", d.pct )
end

--------------------------------------------------------------------------------
-- Bind + render
--------------------------------------------------------------------------------

local function _barBg() return _color( "dataBarBg", DEF_BAR_BG ) end

function DataBars.BindDataBar( holder, key )
	if not holder then return end
	local rec = {
		holder = holder,
		fill   = holder:GetChildChecked( "Fill",    false ),
		text   = holder:GetChildChecked( "BarText", false ),
		key    = key,
	}
	local orient = _get( key, "Orient", "horizontal" )
	local length = _get( key, "Length", 220 )
	local thick  = _get( key, "Thickness", 14 )
	rec.orient, rec.length = orient, length -- geometry is bind-time-fixed (reload to change)
	local hp = holder:GetPlacementPlain()
	if type( hp ) == "table" then
		if orient == "vertical" then hp.sizeX, hp.sizeY = thick, length
		else                          hp.sizeX, hp.sizeY = length, thick end
		holder:SetPlacementPlain(hp)
	end
	holder:SetBackgroundColor(_barBg())
	_bars[ key ] = rec
	rec.lastShown = false
	holder:Show(false)
end

-- Re-assert the DnD lock after every Show(true) — via the mover adapter's
-- assertReactorLocked: locked frames are engine-UNregistered and a raw
-- DNDEnable on them C-errors ("Widget not registered for DnD"), aborting
-- the caller (same bug as AuraBars' _assertAuraDndLocked).
local function _assertDnd( holder )
	if E.Widgets.AssertReactorLocked then E.Widgets.AssertReactorLocked( holder ) end
end

local SMOOTH_FILL_MS = 200  -- same transition length as the Bars.lua smoothbars

local function _applyFill( rec, frac, fillColor )
	if not rec.fill then return end
	frac = _clampFrac( frac )
	if fillColor then rec.fill:SetBackgroundColor(fillColor) end
	local orient = rec.orient or "horizontal"
	local length = rec.length or 220
	local target = math.floor( length * frac )
	-- A value change on an already-visible fill with unchanged orientation hands
	-- the transition to the engine (mirrors Bars.lua setFillPercent; start=nil
	-- continues from the current animated size). Everything else — first paint,
	-- orientation change, smoothbars off, a hide/show edge — snaps below, and
	-- must FinishResizeEffect first or a still-running effect would keep
	-- overwriting the snapped size.
	if Config.profile and Config.profile.smoothbars and rec.fillOrient == orient
			and rec.fillShown and target > 0 then
		local fin = (orient == "vertical") and { sizeY = target } or { sizeX = target }
		rec.fill:PlayResizeEffect(nil, fin, SMOOTH_FILL_MS, EA_MONOTONOUS_INCREASE)
		return
	end
	rec.fill:FinishResizeEffect()
	local fp = rec.fill:GetPlacementPlain()
	if type( fp ) == "table" then
		fp.posX, fp.highPosX = 0, 0
		fp.posY, fp.highPosY = 0, 0
		if orient == "vertical" then
			fp.alignX, fp.alignY = WIDGET_ALIGN_BOTH, WIDGET_ALIGN_HIGH
			fp.sizeX = 0
			fp.sizeY = target
		else
			fp.alignX, fp.alignY = WIDGET_ALIGN_LOW, WIDGET_ALIGN_BOTH
			fp.sizeX = target
			fp.sizeY = 0
		end
		rec.fill:SetPlacementPlain(fp)
	end
	rec.fillOrient, rec.fillShown = orient, frac > 0
	rec.fill:Show(frac > 0)
end

local function _renderBar( key, show, data, fillColor )
	local rec = _bars[ key ]
	if not rec or not rec.holder then return end
	if not show then
		if rec.lastShown ~= false then
			rec.lastShown = false
			rec.holder:Show(false)
			ClassBar.HideClassBarTooltip( rec.holder )
			if key == "rep" then E.Stock.ReputationVisible(false) end
		end
		return
	end
	-- Identical fill can mean different XP totals after a level change, or MAX.
	local prev = rec.lastShown and rec.lastData
	local sameFill = prev and prev.frac == data.frac
	local sameText = sameFill and prev.atMax == data.atMax
		and (data.atMax or (prev.cur == data.cur and prev.need == data.need))
	rec.lastData = data
	if key == "exp" and ClassBar.tooltipOwner == rec.holder then
		if not sameText or prev.rested ~= data.rested or prev.restedCap ~= data.restedCap
				or prev.bonus ~= data.bonus or prev.pvp ~= data.pvp then
			showExpTooltip( data )
		end
	end
	if sameText then
		_assertDnd( rec.holder )
		return
	end
	local txt = _barText( rec, data )
	if not sameFill then _applyFill( rec, data.frac, fillColor ) end
	if rec.text then
		rec.text:SetVal("text", userMods.ToWString( txt ))
	end
	if rec.lastShown ~= true then
		rec.lastShown = true
		rec.holder:Show(true)
		if key == "rep" then E.Stock.ReputationVisible(true) end
	end
	_assertDnd( rec.holder )
end

-- exp/rep/spark refresh differs only by data fetcher, show toggle, fill colour
-- and an optional hide-at-max flag (rep has none) — table-drive it so the three
-- can't drift apart.
local _DESC = {
	exp   = { data = _expData,   show = "showExpBar",   fill = "expFill",   def = DEF_EXP_FILL,   hideAtMax = "expBarHideAtMax"   },
	rep   = { data = _repData,   show = "showRepBar",   fill = "repFill",   def = DEF_REP_FILL                                    },
	spark = { data = _sparkData, show = "showSparkBar", fill = "sparkFill", def = DEF_SPARK_FILL, hideAtMax = "sparkBarHideAtMax" },
}

-- The UI toggle hides the holders directly. Invalidate the shown state
-- even when a test ends before the interface becomes visible again.
function DataBars.DataBarsHidden()
	for _, rec in pairs( _bars ) do rec.lastShown = false end
	E.Stock.ReputationVisible(false)
end

local phases = { exp = 1, rep = 2, spark = 3 }
function DataBars.TestDataBar( key, now, full )
	local rec = _bars[ key ]
	if not rec then return end
	if full then rec.lastShown = nil end
	local d = _DESC[ key ]
	local pct = TestMode.MuiTestPercent( now, phases[ key ] )
	_renderBar( key, true, { cur = pct * 240, need = 24000, pct = pct, frac = pct / 100 }, _color( d.fill, d.def ) )
end

local function _refreshBar( key )
	if TestMode.active and TestMode.active[ key ] then return end
	local D = _DESC[ key ]
	if E.Visibility.uiHidden or not (Config.profile and Config.profile[ D.show ]) then return _renderBar( key, false ) end
	local id = _playerReady()
	if not id then return _renderBar( key, false ) end
	local d = D.data( false, id )
	if not d then return _renderBar( key, false ) end
	if D.hideAtMax and d.atMax and Config.profile[ D.hideAtMax ] then return _renderBar( key, false ) end
	_renderBar( key, true, d, _color( D.fill, D.def ) )
end

function DataBars.RefreshExpBar()   _refreshBar( "exp"   ) end
function DataBars.RefreshRepBar()   _refreshBar( "rep"   ) end
function DataBars.RefreshSparkBar() _refreshBar( "spark" ) end

function DataBars.InitDataBars()
	for _, rec in pairs( _bars ) do rec.lastData = nil end
	DataBars.RefreshExpBar(); DataBars.RefreshRepBar(); DataBars.RefreshSparkBar()
end

-- Live re-apply of bind-time geometry (orientation / length / thickness) to the
-- existing holders, so changing those in ConfigForm no longer needs an addon
-- reload. Holders are static (not clones) — we just re-read settings, resize in
-- place (manual positions stay put, defaults follow the new size) and invalidate the
-- render cache so the next refresh recomputes the fill for the new geometry.
function DataBars.RebindDataBars()
	local resized = false
	for _, key in ipairs( { "exp", "rep", "spark" } ) do
		local rec = _bars[ key ]
		if rec and rec.holder then
			local orient = _get( key, "Orient", "horizontal" )
			local length = _get( key, "Length", 220 )
			local thick  = _get( key, "Thickness", 14 )
			rec.orient, rec.length = orient, length
			local hp = rec.holder:GetPlacementPlain()
			if type( hp ) == "table" then
				local w, h = length, thick
				if orient == "vertical" then w, h = thick, length end
				if hp.sizeX ~= w or hp.sizeY ~= h then
					hp.sizeX, hp.sizeY = w, h
					rec.holder:SetPlacementPlain(hp)
					resized = true
				end
			end
			rec.holder:SetBackgroundColor(_barBg())
		end
	end
	if resized then DataBars:SendMessage( "MUI_DATA_BAR_RESIZED" ) end
	DataBars.InitDataBars()
end

--------------------------------------------------------------------------------
-- Event handlers
--------------------------------------------------------------------------------

function DataBars.OnAvatarExperienceChanged( _params ) DataBars.RefreshExpBar() end

function DataBars.OnReputationChanged( params )
	if params and params.factionId ~= nil
	   and Config.profile and Config.profile.repBarAutoTrack ~= false then
		DataBars.lastRepFactionId = params.factionId
	end
	DataBars.RefreshRepBar()
end

function DataBars.OnSoulProgressChanged( _params ) DataBars.RefreshSparkBar() end

--------------------------------------------------------------------------------
-- Hover tooltips (reactionOnPointing -> mui_{exp,rep,spark}_hover). Reuse the
-- ClassBar tooltip chrome via showStatusTooltip / hideClassBarTooltip.
--------------------------------------------------------------------------------

local function _ttLine( fmtKey, ... )
	local f = (L and L[ fmtKey ]) or fmtKey
	return string.format( f, ... )
end

local function _ttValue( d )
	if d.atMax then return (L and L.DB_MAX) or "MAX" end
	return string.format( "%d%%", d.pct )
end

showExpTooltip = function( d )
	if Config.profile.expBarTooltip == false then ClassBar.HideClassBarTooltip( DataBars.wtExpBar ); return end
	local lines = {}
	-- "Show rested/bonus XP" governs the two bonus lines; the bar itself has
	-- no rested overlay to switch.
	local bonusOn = Config.profile.expBarRested ~= false
	if not d.atMax then lines[ #lines + 1 ] = _ttLine( "DB_TT_PROGRESS", _num( d.cur ), _num( d.need ) ) end
	if bonusOn and d.rested and d.rested > 0 then lines[ #lines + 1 ] = _ttLine( "DB_TT_RESTED", _num( d.rested ), _num( d.restedCap ) ) end
	if bonusOn and d.bonus and d.bonus ~= 1 then lines[ #lines + 1 ] = _ttLine( "DB_TT_BONUS", d.bonus ) end
	if d.pvp and d.pvp > 0 then lines[ #lines + 1 ] = _ttLine( "DB_TT_PVP", _num( d.pvp ) ) end
	local shown = ClassBar.ShowStatusTooltip( (L and L.DB_EXP_NAME) or "Experience", _ttValue( d ),
		"ColorWhite", table.concat( lines, "\n" ), expTooltipX, expTooltipY, DataBars.wtExpBar )
	if not shown then ClassBar.HideClassBarTooltip( DataBars.wtExpBar ) end
end

function DataBars.OnReactionMuiExpHover( params )
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( DataBars.wtExpBar ); return end
	if TestMode.active and TestMode.active.exp then return end
	if _bars.exp and not _bars.exp.lastShown then return end
	if not (Config.profile and Config.profile.expBarTooltip ~= false and ClassBar.ShowStatusTooltip) then return end
	-- The tooltip and label must use the same snapshot even during a level change.
	local d = _bars.exp and _bars.exp.lastData or _expData()
	if not d then return end
	expTooltipX, expTooltipY = params.x or 0, params.y or 0
	showExpTooltip( d )
end

function DataBars.OnReactionMuiRepHover( params )
	if TestMode.active and TestMode.active.rep then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( DataBars.wtRepBar ); return end
	if not (Config.profile and Config.profile.repBarTooltip ~= false and ClassBar.ShowStatusTooltip) then return end
	local d = _repData(); if not d then return end
	local lines = {}
	if not d.atMax then lines[ #lines + 1 ] = _ttLine( "DB_TT_PROGRESS", _num( d.cur ), _num( d.need ) ) end
	ClassBar.ShowStatusTooltip( (L and L.DB_REP_NAME) or "Reputation", _ttValue( d ),
		"ColorWhite", table.concat( lines, "\n" ), params.x or 0, params.y or 0, DataBars.wtRepBar )
end

local function _pct1( num, den )
	if not den or den <= 0 then return "0.0" end
	return string.format( "%.1f", num / den * 100 )
end

function DataBars.OnReactionMuiSparkHover( params )
	if TestMode.active and TestMode.active.spark then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( DataBars.wtSparkBar ); return end
	if not (Config.profile and Config.profile.sparkBarTooltip ~= false and ClassBar.ShowStatusTooltip) then return end
	local d = _sparkData( true ); if not d then return end
	-- Stock-style spark breakdown (see screenshot): current/next absolute XP with
	-- in-level %, remaining-to-next with %, and the XP cap.
	local lines = {}
	if d.atMax then
		lines[ #lines + 1 ] = (L and L.DB_MAX) or "MAX"
	else
		lines[ #lines + 1 ] = _ttLine( "DB_TT_SPARK_XP",
			_num( d.total ), _num( d.nextTotal or 0 ), _pct1( d.cur, d.need ) )
		lines[ #lines + 1 ] = _ttLine( "DB_TT_SPARK_TONEXT",
			_num( d.remaining ), _num( d.need ), _pct1( d.remaining, d.need ) )
	end
	if d.limit then lines[ #lines + 1 ] = _ttLine( "DB_TT_SPARK_LIMIT", _num( d.limit ) ) end
	ClassBar.ShowStatusTooltip( (L and L.DB_SPARK_NAME) or "Spark", _ttValue( d ),
		"ColorWhite", table.concat( lines, "\n" ), params.x or 0, params.y or 0, DataBars.wtSparkBar )
end

-- LMB on the spark bar opens the stock soul-talents window. "SoulTalents" is a
-- state-managed window addon that stays LOADED with its window hidden (verified
-- via /mui dumpstock: state=ADDON_STATE_LOADED). StateLoad only acts on unloaded
-- addons, so for the common (loaded) case we surface the window by Show()-ing the
-- addon main form directly. Ignored while frames are unlocked so the click is
-- free to drag the holder in fixators mode.
function DataBars.OpenSoulTalents()
	local target, state = "SoulTalents", nil
	local list = common.GetStateManagedAddons()
	if type( list ) == "table" then
		for _, a in ipairs( list ) do
			if type( a ) == "table" and a.name == target then state = a.state; break end
		end
	end
	if state == ADDON_STATE_NOT_LOADED or state == ADDON_STATE_NOT_INITED then
		common.StateLoadManagedAddon(target)
	end
	local form = common.GetAddonMainForm(target)
	if form then form:Show(true) end
end

function DataBars.OnReactionMuiSparkLmb( params )
	if TestMode.active and TestMode.active.spark then return end
	if not params or not params.active then return end
	if Config.profile and Config.profile.framesLocked == false then return end
	DataBars.OpenSoulTalents()
end
