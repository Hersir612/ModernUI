-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Config = E.Config
local Formatting = E.Formatting
local Group = E.Group
local UnitEvents = E.UnitEvents
local Units = E.Units

--------------------------------------------------------------------------------
-- ModernUI :: Bars
--
-- Bar rendering helpers (HP/MP/Cast). Used by Target.lua and Party.lua.
--------------------------------------------------------------------------------

-- Every bar-text writer (HP/MP/Cast/dead state) funnels through here, so this
-- is the one place to skip the ToWString alloc + SetVal C-crossing when the
-- rendered string is unchanged — HP/MP bars repaint at the unit tick even
-- while a unit holds a stable value. Keyed weakly on the widget so recycled
-- widgets GC out.
local _lastBarText = setmetatable( {}, { __mode = "k" } )
-- applyFontSettings() calls SetFormat, which clears each target widget's slot
-- value — it must flush this cache afterwards (Fonts.lua), else a cached-equal
-- string is skipped and the slot stays blank until the value next changes.
function Bars.TextCacheFlush() for k in next, _lastBarText do _lastBarText[ k ] = nil end end
function Bars.SetBarText( textWidget, s )
	if not textWidget then return end
	if _lastBarText[ textWidget ] == s then return end
	_lastBarText[ textWidget ] = s
	textWidget:SetVal( "text", userMods.ToWString( s ) )
end

-- File-local (not re-created per setBarInfo call). It captures no locals and
-- reads settings live at call time, so hoisting it out of setBarInfo allocates
-- no closure on the hot bar-text path.
local function fmtNum( n ) return Units.FormatNumber( n, Config.profile.numberPrefixStyle, Config.profile.decimalLength ) end

function Bars.SetBarInfo( textWidget, info, withAbsorbAmount )
	if not textWidget then return end
	if not info then
		Bars.SetBarText( textWidget, "--" )
		return
	end
	local fmt = Config.profile.textFormat or "current_max"
	local s
	if fmt == "percent" or not (info.value and info.limit) then
		s = string.format( "%d%%", info.valuePercents or 0 )
	elseif fmt == "current_only" then
		s = fmtNum( info.value )
	else -- current_max
		s = fmtNum( info.value ) .. " / " .. fmtNum( info.limit ) ..
			string.format( " (%d%%)", info.valuePercents or 0 )
	end
	-- Append absorb amount " +N (+M%)" when requested and a shield is active.
	-- N uses the same number-prefix style as HP; M is integer percent of limit.
	if withAbsorbAmount and Config.profile.showAbsorb ~= false
		and info.additionalValue and info.additionalValue > 0
		and info.limit and info.limit > 0 then
		local absPct = math.floor( (info.additionalValue * 100) / info.limit + 0.5 )
		s = s .. " +" .. fmtNum( info.additionalValue ) .. string.format( " (+%d%%)", absPct )
	end
	Bars.SetBarText( textWidget, s )
end

-- "Name Level" — plain format for Player/Target/Pet/ToT name labels.
-- Class name is intentionally NOT in the string; class is conveyed by colour
-- (cssForClass on the TextView). Compact format avoids the long
-- "Имя [Lvl 120 PRIEST]" that crowded the frame.
-- Lua-string form of a unit's frame label (leader marker + name + level).
-- Kept separate from nameText so callers can compare it by value — a WString
-- hashes by pointer, so a freshly-allocated ToWString never compares equal and
-- can't drive a skip cache.
function Bars.NameTextStr( id )
	if not id or not object.IsExist( id ) then return "" end
	local nameW = object.GetName( id )
	local nameStr = nameW and userMods.FromWString( nameW ) or ""
	local prefix = ""
	if Config.profile.showLeaderMarker and Units.IsUnitLeader and Units.IsUnitLeader( id ) then
		prefix = "* "
	end
	local levelSuffix = ""
	if Config.profile.showLevel then
		levelSuffix = " " .. tostring( Units.UnitLevel( id ) )
	end
	return prefix .. nameStr .. levelSuffix
end

function Bars.NameText( id )
	return userMods.ToWString( Bars.NameTextStr( id ) )
end

-- Set a unit-frame name widget's text + class colour, skipping the SetVal /
-- SetClassVal C-crossings (and the ToWString alloc) when neither changed since
-- last tick. Name/level/class change rarely, but refreshPlayer/Target/Mini
-- rewrote both every unit tick. Keyed weakly on the name widget.
local _lastName = setmetatable( {}, { __mode = "k" } )
local _lastCss  = setmetatable( {}, { __mode = "k" } )
-- Same SetFormat-clears-the-slot invalidation as textCacheFlush (Fonts.lua).
function Bars.NameCacheFlush()
	for k in next, _lastName do _lastName[ k ] = nil end
	for k in next, _lastCss  do _lastCss[ k ]  = nil end
end
function Bars.SetFrameName( nameW, s, css )
	if not nameW then return end
	if _lastName[ nameW ] ~= s then
		_lastName[ nameW ] = s
		nameW:SetVal( "text", userMods.ToWString( s ) )
	end
	if _lastCss[ nameW ] ~= css then
		_lastCss[ nameW ] = css
		nameW:SetClassVal("color", css)
	end
end

function Bars.SetUnitName( nameW, id )
	if nameW then Bars.SetFrameName( nameW, Bars.NameTextStr( id ), Units.CssForClass( id ) ) end
end

-- ElvUI smoothbars port. When enabled, setFillPercent hands the width
-- transition to the engine (PlayResizeEffect, ET_RESIZE) over SMOOTH_FILL_MS
-- instead of lerping in Lua every frame. _smoothTargets is now just a per-fill
-- "last target" memo (weak-keyed) so a re-call with an unchanged target doesn't
-- restart the animation — otherwise the per-tick refresh would keep the bar
-- perpetually mid-transition. It also lets smoothBarsOnFrameTick snap on toggle-off.
local _smoothTargets  = setmetatable( {}, { __mode = "k" } )
local SMOOTH_FILL_MS  = 200
-- Last width SNAPPED onto each fill while smoothbars is off. Separate from
-- _smoothTargets on purpose: that table doubles as the "needs cleanup" set for
-- smoothBarsOnFrameTick, so parking non-smooth widths in it would make the tick
-- Finish+snap every frame. Weak-keyed like its sibling.
local _plateSmooth = setmetatable( {}, { __mode = "k" } )
local _snapTargets    = setmetatable( {}, { __mode = "k" } )

-- Width override: setFillPercent uses settings.barWidth (300) by default. For
-- frames whose underlying bar is narrower (Pet/ToT/Party = 200px), pass barW
-- explicitly so the fill caps at the bar's visual width instead of overflowing
-- (which is hidden by clipContent=true but still wrong proportions).
function Bars.SetFillPercent( fill, pct, barW, smooth )
	if not fill then return end
	if pct == nil then pct = 0 end
	if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
	local target = (pct / 100) * (barW or Config.profile.barWidth)
	if smooth and Config.profile and not Config.profile.smoothbars then
		if _plateSmooth[ fill ] ~= target then
			_plateSmooth[ fill ], _snapTargets[ fill ], _smoothTargets[ fill ] = target, nil, nil
			fill:PlayResizeEffect( nil, { sizeX=target }, SMOOTH_FILL_MS, EA_MONOTONOUS_INCREASE )
		end
		return
	end
	if _plateSmooth[ fill ] then
		_plateSmooth[ fill ] = nil
		fill:FinishResizeEffect()
	end
	if Config.profile and Config.profile.smoothbars then
		-- Native smooth transition: animate the fill width toward the new target
		-- in the engine (start=nil → continue from the current animated width).
		-- Relaunch only when the target actually changed, else the per-tick
		-- re-call would restart the 200ms animation every frame and it would
		-- never settle.
		local last = _smoothTargets[ fill ]
		if last and last.target == target then return end
		if not last then last = {}; _smoothTargets[ fill ] = last end
		last.target = target
		fill:PlayResizeEffect(nil, { sizeX = target }, SMOOTH_FILL_MS, EA_MONOTONOUS_INCREASE)
		return
	end
	-- Setting off (or hasn't loaded yet): stop any running effect + clear the
	-- memo, then snap.
	if _smoothTargets[ fill ] then
		_smoothTargets[ fill ] = nil
		fill:FinishResizeEffect()
		_snapTargets[ fill ] = nil   -- effect may have left it mid-animation
	end
	-- The unit tick re-renders bars that mostly hold a stable value, so skip the
	-- SetPlacementPlain call when the width we would
	-- write is the width we last wrote (the smooth branch above has had this
	-- guard all along).
	if _snapTargets[ fill ] == target then return end
	_snapTargets[ fill ] = target
	fill:SetPlacementPlain( { sizeX = target } )
end

-- The per-frame Lua lerp is gone — smooth fills now animate in the engine
-- (PlayResizeEffect in setFillPercent). Called from OnFrame; the only remaining
-- job is a one-shot cleanup when smoothbars is toggled OFF: stop any running
-- effects and snap each tracked fill to its target, then drop the memo. While
-- smoothbars is ON this returns immediately.
function Bars.SmoothBarsOnFrameTick( _elapsedMs )
	if not Config.profile or Config.profile.smoothbars then return end
	if not next( _smoothTargets ) then return end
	for fill, rec in pairs( _smoothTargets ) do
		fill:FinishResizeEffect()  -- 2nd arg is a bool, not a size table
		fill:SetPlacementPlain( { sizeX = rec.target } )
		_smoothTargets[ fill ] = nil
		-- Record what we just snapped so setFillPercent's skip-guard starts from
		-- the truth, not from whatever width predated the smooth animation.
		_snapTargets[ fill ] = rec.target
	end
end

-- Settings and gradient colours can be edited in place. Compare components.
local fillColors = setmetatable( {}, { __mode = "k" } )
function Bars.SetFillColor( fill, color )
	if not fill or not color then return end
	local c = fillColors[ fill ]
	if not c then c = {}; fillColors[ fill ] = c
	elseif c.r == color.r and c.g == color.g and c.b == color.b and c.a == color.a then return end
	c.r, c.g, c.b, c.a = color.r, color.g, color.b, color.a
	fill:SetBackgroundColor( color )
end

-- Return `c` with alpha multiplied by `mul`, WITHOUT mutating the cached
-- settings.colors.* tables (that contract is why this exists at all).
-- The result goes into a reusable buffer rather than a fresh table: every caller
-- (Raid/Party/Frames) hands it straight to setRaidHPFill / setFillColor, which
-- read the components synchronously — nobody keeps the reference. A full raid of
-- OFFLINE/FAR members used to allocate one table per slot per tick here.
local _dimBuf = { r = 0, g = 0, b = 0, a = 1 }
function Bars.DimColorAlpha( c, mul )
	if not c or not mul or mul >= 1 then return c end
	_dimBuf.r, _dimBuf.g, _dimBuf.b = c.r, c.g, c.b
	_dimBuf.a = (c.a or 1) * mul
	return _dimBuf
end

-- Range tab, party/raid half: a live member farther than rangeFadeDistance.
-- Detectability also applies to group members. An unknown distance
-- alone should never dim anyone.
function Bars.GroupSlotOutOfRange( id )
	if not (Config.profile and Config.profile.rangeFadeEnabled) then return false end
	if not id or not object.IsExist( id ) then return false end
	local d = object.GetDistance( id )
	return d ~= nil and d > (Config.profile.rangeFadeDistance or 40)
end

-- id -> out-of-range flag. Every measurement lands here; the 1 Hz sweep
-- rebuilds it (members who left drop out). The health path reads it instead of
-- asking the engine for a distance on every health change of every member.
local _farById = {}

local function groupSlotFar( id, cached )
	if cached then
		local f = _farById[ id ]
		if f ~= nil then return f end
	end
	local f = Bars.GroupSlotOutOfRange( id )
	_farById[ id ] = f
	return f
end

-- Fill dim factor for a party/raid slot. Unreachable members (engine OFFLINE
-- / FAR, or no id) dim by dimUnavailableAlpha and nothing else; a reachable,
-- living member out of range dims by rangeFadeAlpha. Never both: a member the
-- engine already calls FAR is not dimmed twice for the same distance.
-- cached: the health path — use the last measurement (at most a second old,
-- the sweep below keeps it fresh) rather than a new GetDistance. A full
-- repaint measures.
function Bars.GroupSlotDimMul( unavail, id, dead, cached )
	if unavail then
		return Config.profile.dimUnavailable and (Config.profile.dimUnavailableAlpha or 1) or 1
	end
	if id and not dead and Config.profile.rangeFadeEnabled and groupSlotFar( id, cached ) then
		return Config.profile.rangeFadeAlpha or 0.55
	end
	return 1
end

-- Distance changes without an event, and party/raid slots repaint only on
-- events, so the range fade needs a poll. Once a second (OnSecondTimer) each
-- slot's out-of-range flag is re-read and only a slot whose flag flipped is
-- repainted — at most one GetDistance per member per second, and no repaint
-- at all while nobody crosses the line. The repaint computes its own dim, so
-- a stale flag after a roster change costs one extra repaint, never a wrong one.
local _partyFar, _raidFar = {}, {}
local function sweepSlots( keys, flags, refresh )
	for n, key in ipairs( keys ) do
		local id = UnitEvents.roleUnit[ key ]
		-- measured once per id per sweep (a member can sit in a party and a
		-- raid slot), and stored before the repaint below reads it
		local far = false
		local raidIndex = key:match( "^raid(%d+)$" )
		local visible = not raidIndex or not Group.GroupToolsRaidSlotVisible or Group.GroupToolsRaidSlotVisible( tonumber( raidIndex ) )
		if visible and id ~= nil then far = groupSlotFar( id, true ) end
		if far ~= (flags[ n ] or false) then
			flags[ n ] = far
			if refresh then refresh( n ) end
		end
	end
end

function Bars.GroupRangeSweep()
	if not (Config.profile and Config.profile.rangeFadeEnabled) or (Group.GroupToolsUsesDistance and Group.GroupToolsUsesDistance()) then
		-- switching it off repaints through applyAllRefresh; forget the flags
		-- so switching it back on starts clean
		if next( _partyFar ) then _partyFar = {} end
		if next( _raidFar )  then _raidFar  = {} end
		if next( _farById )  then _farById  = {} end
		return
	end
	if E.Visibility.uiHidden then return end
	_farById = {}  -- this pass measures every member again
	if Config.profile.showParty ~= false and not Config.profile.useStockParty then sweepSlots( Group.PARTY_ROLE_KEYS, _partyFar, Group.RefreshPartySlot ) end
	if not Config.profile.useStockRaid then sweepSlots( Group.RAID_ROLE_KEYS, _raidFar, Group.RefreshRaidSlot ) end
end

-- Pick the HP fill colour for a unit. Priority:
--   dead > invulnerable > gradient (if settings.hpGradient) > normal.
-- info.isInvulnerable comes from object.GetHealthInfo and flags units that
-- can't take damage right now — e.g. immune-phase bosses or a paladin's
-- divine-shield-style buff. Surfacing that as a distinct fill colour saves
-- the user from blowing big cooldowns into a wall.
--
-- Gradient mode (opt-in via settings.hpGradient): blend red→yellow→
-- normalColor as HP ratio rises through 0 / 0.5 / 1. At full HP the bar
-- still wears the class colour; at low HP it shifts to red so the user
-- sees danger without reading the percent.
local _GRADIENT_LOW = { r = 0.85, g = 0.15, b = 0.15, a = 1 }
local _GRADIENT_MID = { r = 0.95, g = 0.80, b = 0.10, a = 1 }

-- Blend c0→c1 into a reusable buffer. The gradient path used to call
-- interpColorTable, which meant three fresh tables per call (a stops array, a
-- colours array, and interpColor's result) for every unit frame and every
-- party/raid slot on every tick. Same two-segment blend as before — stops
-- 0 / 0.5 / 1 over LOW / MID / normalColor — just without the garbage.
-- interpColorTable itself stays as is: it is a public util used elsewhere.
local _gradientBuf = { r = 0, g = 0, b = 0, a = 1 }
local function blendInto( out, c0, c1, t )
	out.r = Formatting.Interpolate( c0.r or 0, c1.r or 0, t )
	out.g = Formatting.Interpolate( c0.g or 0, c1.g or 0, t )
	out.b = Formatting.Interpolate( c0.b or 0, c1.b or 0, t )
	out.a = Formatting.Interpolate( c0.a or 1, c1.a or 1, t )
	return out
end

function Bars.HpFillColor( info, dead, normalColor )
	if dead then return Config.profile.colors.deadFill end
	if info and info.isInvulnerable and Config.profile.colors and Config.profile.colors.invulnerable then
		return Config.profile.colors.invulnerable
	end
	if Config.profile and Config.profile.hpGradient and info and normalColor then
		local pct = info.valuePercents
		if info.value and info.limit and info.limit > 0 then
			pct = (info.value / info.limit) * 100
		end
		if pct then
			local f = Formatting.Clamp( pct / 100, 0, 1 )
			if f <= 0.5 then
				return blendInto( _gradientBuf, _GRADIENT_LOW, _GRADIENT_MID, f / 0.5 )
			end
			return blendInto( _gradientBuf, _GRADIENT_MID, normalColor, (f - 0.5) / 0.5 )
		end
	end
	return normalColor
end

-- Read the bar widget's CURRENT sizeX so fill width tracks the live bar
-- (which shrinks when applyPortraitLayout makes room for a portrait).
-- Falls back to the caller's hint, then settings.barWidth.
--
-- The width is near-static: a bar widget is resized ONLY by Portrait.lua's
-- applyPlain (the sole SetPlacementPlain path for these widgets — portrait /
-- pvp-flag layout shifts). So cache sizeX weakly by widget and skip the
-- per-tick GetPlacementPlain alloc on every bar; applyPlain calls
-- invalidateBarW(w) right after each resize to drop the stale entry.
local _barWCache = setmetatable( {}, { __mode = "k" } )
function Bars.InvalidateBarW( w )
	if w then _barWCache[ w ] = nil end
end
function Bars.LiveBarW( barWidget, fallback )
	if barWidget then
		local cached = _barWCache[ barWidget ]
		if cached then return cached end
		local p = barWidget:GetPlacementPlain()
		if type( p ) == "table" and type( p.sizeX ) == "number" and p.sizeX > 0 then
			_barWCache[ barWidget ] = p.sizeX
			return p.sizeX
		end
	end
	return fallback or (Config.profile and Config.profile.barWidth) or 300
end

function Bars.RefreshBar( bar, fill, txt, info, color, barW, withAbsorbAmount )
	if not bar then return end
	-- Auto-derive when caller didn't pass an explicit width — fixes HP bars
	-- starting to shrink "late" when their parent widget was shifted to make
	-- room for the portrait. The previous fallback (settings.barWidth=300)
	-- was wider than the actual HPBar after the shift, so fills overflowed.
	if not barW then barW = Bars.LiveBarW( bar ) end
	if not info then
		Bars.SetFillPercent( fill, 0, barW )
		Bars.SetBarInfo( txt, nil, withAbsorbAmount )
		return
	end
	local pct = info.valuePercents
	if info.value and info.limit and info.limit > 0 then
		pct = (info.value / info.limit) * 100
	end
	Bars.SetFillPercent( fill, pct, barW )
	Bars.SetFillColor( fill, color )
	Bars.SetBarInfo( txt, info, withAbsorbAmount )
end

-- Absorb (additionalValue from object.GetHealthInfo) drawn as a translucent
-- segment immediately to the right of the HP fill — ElvUI-style. Absorb
-- and HP fill share a parent, so we anchor absorb relative to the fill's
-- current placement (after refreshBar has just sized it). Overshield (absorb
-- exceeding remaining HP capacity) is clipped at the bar's right edge.
-- ElvUI-style network latency overlay on the right edge of the player cast
-- bar (mirrors ElvUI Elements/CastBar.lua's LatencyTexture / SafeZone). Width
-- is the lag fraction of the cast — params.progress at EVENT_ACTION_PROGRESS_
-- START is the time elapsed since the server-side cast start, which equals
-- the one-way latency for the player's own cast. Visualizes "this trailing
-- portion of the cast already finished server-side".
-- Per-castState last-applied latency-overlay state (mirrors _absorbCache):
-- latencyMs/duration are fixed for the life of a cast, so the overlay width and
-- colour are constant once resolved. refreshCastLatency runs every frame (30-60
-- Hz) for the whole cast, so cache the applied width + colour + shown flag on
-- the castState and skip GetPlacementPlain + SetPlacementPlain + SetBackground
-- Color + Show while they're unchanged. Fields (_lastLatWidth / _lastLatShown /
-- _lastLatColored) are reset in castStart (Cast.lua) so a fresh cast whose
-- overlay width coincidentally equals the previous one's still redraws — the
-- same guard the other _last* draw caches on castState use.
--
-- File-local (not a per-call closure) so the hot path allocates nothing; keeps
-- castState._lastLatShown in sync on every hide path (mirrors _absorbHide).
local function _latencyHide( castState, latencyW )
	if not castState then latencyW:Show(false); return end
	if castState._lastLatShown ~= false then
		castState._lastLatShown = false
		latencyW:Show(false)
	end
end

function Bars.RefreshCastLatency( latencyW, castState, barW )
	if not latencyW then return end
	if not castState or not castState.active or not Config.profile or Config.profile.castLatency == false then
		_latencyHide( castState, latencyW ); return
	end
	local lag = castState.latencyMs or 0
	local dur = castState.duration  or 0
	if lag <= 0 or dur <= 0 then
		_latencyHide( castState, latencyW ); return
	end
	local total      = barW or Config.profile.barWidth or 300
	-- Match the cast fill's visible area: when an icon is shown the fill is
	-- offset by CASTBAR_ICON_W, so the latency overlay (a fraction of cast
	-- progress) is computed against the same reduced width and stays within
	-- the visible fill region.
	local iconOffset = (castState.iconTexture ~= nil) and E.Cast.CASTBAR_ICON_W or 0
	local available  = total - iconOffset
	local width = (lag / dur) * available
	if width > available then width = available end
	if width <= 0 then
		_latencyHide( castState, latencyW ); return
	end
	-- Width is constant per cast → only cross the Lua→C placement bridge when it
	-- actually changes (e.g. a mid-cast icon appears and shifts the offset).
	if castState._lastLatWidth ~= width then
		castState._lastLatWidth = width
		local p = latencyW:GetPlacementPlain()
		p.posX  = total - width
		p.sizeX = width
		-- posY/sizeY come from the XDB (WIDGET_ALIGN_BOTH spans bar height); keep.
		latencyW:SetPlacementPlain( p )
	end
	-- Colour is a constant; apply it once per cast.
	if not castState._lastLatColored then
		local c = Config.profile.colors and Config.profile.colors.castLatency
		if c then
			castState._lastLatColored = true
			latencyW:SetBackgroundColor(c)
		end
	end
	if castState._lastLatShown ~= true then
		castState._lastLatShown = true
		latencyW:Show(true)
	end
end

-- Per-widget last-applied absorb state so a steady absorb (or none at all)
-- costs one comparison per tick instead of GetPlacementPlain + SetPlacementPlain
-- + SetBackgroundColor + Show every tick — this runs on player/target at 10 Hz
-- plus every party/raid slot on health events. Weak-keyed by the absorb widget
-- so a destroyed frame's state is collectable (mirrors setRaidHPFill, 838e3ae).
local _absorbCache = setmetatable( {}, { __mode = "k" } )

-- File-local (not a per-call closure) so the hot path allocates nothing.
local function _absorbHide( c, absorbW )
	if c.shown ~= false then c.shown = false; absorbW:Show(false) end
end

-- Cache-aware hide for call sites OUTSIDE refreshAbsorb (Party/Raid slots hide
-- the bar directly when a member goes offline/far). Routing through the cache
-- keeps c.shown in sync — a raw absorbW:Show(false) would leave c.shown=true and
-- make the next refreshAbsorb skip its Show(true), stranding the bar hidden.
function Bars.HideAbsorb( absorbW )
	if not absorbW then return end
	local c = _absorbCache[ absorbW ]
	if not c then c = {}; _absorbCache[ absorbW ] = c end
	_absorbHide( c, absorbW )
end

function Bars.RefreshAbsorb( absorbW, fillW, info, barW )
	if not absorbW then return end
	local c = _absorbCache[ absorbW ]
	if not c then c = {}; _absorbCache[ absorbW ] = c end
	if not info or not Config.profile or Config.profile.showAbsorb == false then
		_absorbHide( c, absorbW ); return
	end
	local absorb = info.additionalValue or 0
	if absorb <= 0 or not info.limit or info.limit <= 0 then
		_absorbHide( c, absorbW ); return
	end
	local total = barW or Config.profile.barWidth or 300
	-- fillW's right edge tracks the live HP fill, so this one read stays per
	-- tick; only the absorb widget's changed axes are written.
	local fp = fillW and fillW:GetPlacementPlain()
	if not fp then _absorbHide( c, absorbW ); return end
	local startX  = fp.posX + fp.sizeX
	local barEnd  = fp.posX + total
	local absFrac = absorb / info.limit
	local width   = absFrac * total
	if startX + width > barEnd then width = barEnd - startX end
	if width <= 0 then _absorbHide( c, absorbW ); return end
	if c.startX ~= startX or c.width ~= width or c.posY ~= fp.posY or c.sizeY ~= fp.sizeY then
		c.startX, c.width, c.posY, c.sizeY = startX, width, fp.posY, fp.sizeY
		absorbW:SetPlacementPlain( { posX = startX, sizeX = width, posY = fp.posY, sizeY = fp.sizeY } )
	end
	local col = Config.profile.colors and Config.profile.colors.absorb
	if col and (c.r ~= col.r or c.g ~= col.g or c.b ~= col.b or c.a ~= col.a) then
		c.r, c.g, c.b, c.a = col.r, col.g, col.b, col.a
		absorbW:SetBackgroundColor(col)
	end
	if c.shown ~= true then c.shown = true; absorbW:Show(true) end
end

-- ElvUI-port toggle: when settings.tooltipHideInCombat is on, show*Tooltip
-- helpers early-return on hover if the player unit is currently flagged as
-- in combat (object.IsInCombat). Cheap enough to check per-hover; we don't
-- bother hiding an already-open tooltip when combat starts mid-hover (it
-- naturally clears on next mouseleave).
function Bars.ShouldShowTooltip()
	if not Config.profile or Config.profile.tooltipHideInCombat ~= true then return true end
	local id = UnitEvents.roleUnit and UnitEvents.roleUnit.player
	if not id then return true end
	return object.IsInCombat(id) ~= true
end

-- Shared tooltip-text size estimator. Allods exposes TextView:GetTextRect()
-- but it's frame-delayed (the value is only valid after one rendered frame),
-- and we want sizing on the first show. Both showClassBarTooltip and
-- showBuffTooltip used to roll their own heuristics with different constants;
-- this unifies them.
--
-- Count UTF-8 CHARACTERS, not bytes — Cyrillic = 2 bytes/char but renders at
-- roughly the same width as a Latin glyph at the in-game font. Pattern
-- `[\1-\127\194-\244]` matches UTF-8 lead bytes (ASCII 0x01-0x7F or 2-4 byte
-- starts 0xC2-0xF4), so gsub-and-count returns the codepoint count.
--
-- Coefficient 0.70: initial 0.54 was calibrated against fontsize=13 Resolve
-- text rendering at ~7px/char and underestimated. Buff descriptions at
-- fontsize=11 (~7.5-8px/char in practice) hit the worst case — tooltips
-- came out too narrow, so the engine wrapped short trailing tokens onto
-- their own line ("Повышает решимость на 50" / "ед.", "30%." orphan etc).
-- 0.70 calibrates to ~9px/char at fontsize=13 and ~7.7px/char at fontsize=11,
-- which matches observed wrap points so the engine and our height estimate
-- agree. Line height = fontsize + 5 (~28% leading).
--
-- Returns (widthPx, lineCount, lineHeightPx). Width is the *unwrapped* width
-- of the longest line — callers decide whether to clamp and whether to wrap.
function Bars.EstimateTextBlock( text, fontsize )
	local pxPerChar = fontsize * 0.70
	local maxChars, lineCount = 0, 0
	for line in string.gmatch( (text or "") .. "\n", "([^\n]*)\n" ) do
		lineCount = lineCount + 1
		local n = select( 2, line:gsub( "[\1-\127\194-\244]", "" ) )
		if n > maxChars then maxChars = n end
	end
	return math.floor( maxChars * pxPerChar ), lineCount, fontsize + 5
end

-- Wrap-aware line counter. Walks each \n-separated paragraph and adds
-- ceil(rawW / wrapWidth) if it would wrap, else 1. Needed for the buff
-- tooltip description where multiple paragraphs may each exceed the
-- column width — using only the longest paragraph's wrap count
-- (as the previous heuristic did) under-counts when several wrap.
function Bars.CountWrappedLines( text, fontsize, wrapWidth )
	local pxPerChar = fontsize * 0.70
	local total = 0
	for line in string.gmatch( (text or "") .. "\n", "([^\n]*)\n" ) do
		local n = select( 2, line:gsub( "[\1-\127\194-\244]", "" ) )
		local rawW = n * pxPerChar
		if wrapWidth and wrapWidth > 0 and rawW > wrapWidth then
			total = total + math.ceil( rawW / wrapWidth )
		else
			total = total + 1
		end
	end
	return math.max( 1, total )
end

-- Convert a VIRTUAL widget dimension to REAL pixels. Widget sizes (XDB <Size>,
-- estimated text width) are virtual units; _ABS placement posX/posY and
-- GetRealRect are real pixels. ratio = fullVirtual/real, so real = virtual/ratio
-- (the official SetRealRect formula, SampleCommon/WidgetCoreUserMods.lua).
function Bars.VirtualToRealSize( v )
	local s = common.GetPosConverterParams()
	if type( s ) ~= "table" or not s.fullVirtualSizeX or s.fullVirtualSizeX <= 0 then return v end
	return v * s.realSizeX / s.fullVirtualSizeX
end

-- Place a tooltip/menu of VIRTUAL size (tw,th) near cursor (x,y) and keep it
-- on-screen. Offset 16px right/down of the cursor; if that pushes it past the
-- right/bottom edge, flip to the cursor's left/up, then clamp to [margin..edge].
-- The cursor x/y and the screen size are REAL px, but an _ABS widget renders
-- tw/ratio wide — so convert tw/th to real BEFORE clamping, else a panel near
-- the edge overflows by tw*(1/ratio-1) on a scaled client (the 4K menu bug).
function Bars.ClampTooltipOnScreen( x, y, tw, th, margin )
	margin = margin or 4
	local screen = common.GetPosConverterParams()
	local sw = (type( screen ) == "table" and screen.realSizeX) or 1920
	local sh = (type( screen ) == "table" and screen.realSizeY) or 1080
	tw = Bars.VirtualToRealSize( tw )
	th = Bars.VirtualToRealSize( th )
	local cx, cy = x or 0, y or 0
	local nx = cx + 16
	local ny = cy + 16
	if nx + tw > sw - margin then nx = cx - tw - 16 end
	if ny + th > sh - margin then ny = cy - th - 16 end
	if nx + tw > sw - margin then nx = sw - margin - tw end
	if ny + th > sh - margin then ny = sh - margin - th end
	if nx < margin then nx = margin end
	if ny < margin then ny = margin end
	return math.floor( nx ), math.floor( ny )
end

function Bars:Schedule( scheduler )
	scheduler:EveryFrame( function( _, elapsed )
		if self.SmoothBarsOnFrameTick then self.SmoothBarsOnFrameTick( elapsed ) end
	end )
end
