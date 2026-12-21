-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: AuraBars
--
-- ElvUI-style horizontal aura bars: each active buff/debuff renders as a
-- short row with a square icon on the left, a coloured fill that shrinks
-- to mirror remaining duration, the spell name overlaid on the fill, and
-- a remaining-time tail on the right. Stacks of bars hang off the
-- PlayerAuraBars / TargetAuraBars draggable holders (LibDnD wired in
-- Init.lua).
--
-- Shape lifted from ElvUI UnitFrames/Elements/AuraBars.lua. Tooltip + RMB
-- routing reuses mui_buff_hover / mui_buff_rmb via the existing handlers
-- in BuffSlots.lua (the regex there matches Player<NN>AuraBar… senders
-- and dispatches into wtPlayerAuraBarList / wtTargetAuraBarList).
--
-- Settings the user can tune (Settings.lua + ConfigForm aurabars tab):
--   show{Player,Target}AuraBars   — enable each stack
--   auraBarMax/Height/Width/Spacing — geometry reapplied by resizeAuraBars
--   auraBarMinDuration/MaxDuration — duration filter (0 = no bound)
--   auraBarAbbrev/AbbrevLen        — truncate long names
--   auraBarReverseFill             — fill grows right→left
--   auraBarSortMethod              — TIME_DESC|TIME_ASC|NAME|INDEX
--   auraBar{Player,Target}Filter   — POSITIVE|NEGATIVE|ALL|MINE|NOT_MINE
--------------------------------------------------------------------------------

-- AuraBarFill XDB declares the inner fill width 180 (X=20..200). Bar
-- sizing is now settings-driven, so we derive the fill inner width as
-- (barWidth - iconArea - margins).
local AURA_BAR_ICON_W = 18
local AURA_BAR_GUTTER = 2   -- gap between icon and fill area
local AURA_RECHECK_MS = 2000

local playerStack = { side = "Player", defaultFilter = "POSITIVE" }
local targetStack = { side = "Target", defaultFilter = "NEGATIVE" }
local snapshots = {} -- ObjectId -> ordered buff infos shared by the active stacks

-- Default fill colours. Green for positive buffs, red for negative
-- debuffs. settings.colors.* could override later; hardcoded for MVP.
local POS_COLOR = { r = 0.20, g = 0.65, b = 0.20, a = 0.90 }
local NEG_COLOR = { r = 0.80, g = 0.20, b = 0.20, a = 0.90 }

-- Hidden scratch TextView used to resolve buff names that arrive as a WString
-- of <t href="..."/> reference tags (relic/guild proc names). FromWString
-- returns that raw markup, so stripping tags collapses the name to "". Like
-- BuffSlots' tooltip, SetVal-ing the WString onto a TextView and reading
-- GetWString back returns the engine-resolved displayed glyphs. Dedicated
-- widget (not the tooltip's) so name resolution can't clobber a live tooltip.
local _nameScratch = nil

-- Per-stack setting accessor — `side` is "Player" or "Target". Falls back
-- to the legacy unprefixed key (pre-v42 settings) and finally to the
-- supplied default so a half-migrated install still renders.
local function _stackGet( side, suffix, default )
	if not settings then return default end
	local v = settings[ "auraBar" .. side .. suffix ]
	if v ~= nil then return v end
	v = settings[ "auraBar" .. suffix ]
	if v ~= nil then return v end
	return default
end

local function _fillInnerW( side )
	local w = _stackGet( side, "Width", 200 )
	return w - AURA_BAR_ICON_W - AURA_BAR_GUTTER
end

local function _abbrev( s, maxLen )
	if type( s ) ~= "string" or #s <= maxLen then return s end
	return s:sub( 1, maxLen - 1 ) .. "…"
end

-- Sub-second remaining time gets a one-decimal readout ("0.7") instead of
-- fmtRemainingMs's "0s" so the last second of cast / debuff has visible
-- ticking. Falls through to the shared formatter for ≥ 1s.
local function _fmtAuraTime( remMs )
	if not remMs or remMs <= 0 then return "" end
	if remMs < 1000 then
		return string.format( "%.1f", remMs / 1000 )
	end
	return fmtRemainingMs( remMs )
end

-- Cache key that flips only when _fmtAuraTime's output changes:
--   * remMs ≤ 0   → -1   (force the boundary recompute → "")
--   * remMs < 1s  → math.floor(remMs / 100)  (0..9, 100ms granularity)
--   * remMs ≥ 1s  → 10 + math.floor(remMs / 1000)  (≥11, 1s granularity)
-- The two non-negative ranges don't overlap so flipping between them
-- always misses the cache exactly when display changes.
local function _auraTimeTickKey( remMs )
	if remMs <= 0   then return -1 end
	if remMs < 1000 then return math.floor( remMs / 100 ) end
	return 10 + math.floor( remMs / 1000 )
end

-- Resolved DISPLAYED buff name (proper case, markup stripped, trimmed).
-- Single source of truth for both the bar's name label and the whitelist
-- match key. Names that arrive as a WString of <t href="..."/> reference
-- tags (relic/guild procs) only resolve when assigned to a TextView, so
-- SetVal onto the hidden scratch and read GetWString back; plain names fall
-- through to FromWString. Cached per buff resource id (value-indexed) so the
-- scratch round-trip happens once per distinct buff. Empty results aren't
-- cached (scratch may not be bound on the very first refresh).
local _dispNameByBuffId = setmetatable( {}, { __mode = "k" } )
local function _resolveName( info )
	if not info then return "" end
	local rid = info.buffId
	if rid ~= nil then
		local c = _dispNameByBuffId[ rid ]
		if c ~= nil then return c end
	end
	if not info.name then return "" end
	local raw = info.name
	local s
	if _nameScratch then
		_nameScratch:SetVal("text", raw)
		local rendered = _nameScratch:GetWString()
		if rendered then s = userMods.FromWString(rendered) end
	end
	if type( s ) ~= "string" or s == "" then
		s = userMods.FromWString(raw)
	end
	if type( s ) ~= "string" then return "" end
	s = s:gsub( "<[^>]+>", "" ):gsub( "^%s+", "" ):gsub( "%s+$", "" )
	if s ~= "" and rid ~= nil then _dispNameByBuffId[ rid ] = s end
	return s
end

local function _remaining( info, nowMs )
	return math.max( 0, tonumber( info._expiresAt - nowMs ) or 0 )
end

local function _applyAura( rec, info, nowMs, side, overrideColor, innerW, reverseFill, abbrev, abbrevLen )
	if rec.state.buffId ~= info.id then
		if tooltipActiveRec == rec then hideBuffTooltipInstant() end
		rec.icon:SetBackgroundTexture(info.texture)
	end
	setBuffTint( rec.icon, rec.state, settings.colors.buffPositive )
	-- B4: the fill tint is constant for a given buff/override, so gate the
	-- Lua->C SetBackgroundColor on an r/g/b/a change (mirrors refreshAbsorb's
	-- colour guard in Bars.lua). Like absorb, these cache fields are deliberately
	-- NOT cleared in _hideAura: Show(false) keeps the widget's colour, so a slot
	-- re-showing the same tint stays a pure comparison.
	local fillColor = overrideColor or (info.isPositive and POS_COLOR or NEG_COLOR)
	if fillColor and (rec.state.fillR ~= fillColor.r or rec.state.fillG ~= fillColor.g
	   or rec.state.fillB ~= fillColor.b or rec.state.fillA ~= fillColor.a) then
		rec.state.fillR, rec.state.fillG, rec.state.fillB, rec.state.fillA =
			fillColor.r, fillColor.g, fillColor.b, fillColor.a
		rec.fill:SetBackgroundColor(fillColor)
	end
	local rem = _remaining( info, nowMs )
	local dur = info.durationMs  or 0
	local frac = (dur > 0) and math.max( 0, math.min( 1, rem / dur ) ) or 1
	local sizeX     = math.floor( innerW * frac )
	local leftX     = AURA_BAR_ICON_W + AURA_BAR_GUTTER
	local startPosX = reverseFill and (leftX + (innerW - sizeX)) or leftX
	-- NATIVE drain animation (pilot): hand the shrink (current width → 0 over the
	-- remaining time) to the engine via PlayResizeEffect. A parallel PlayMoveEffect keeps a reverse
	-- bar's right edge pinned while the width drops. (Re)launch only when the
	-- slot's buff, its expiry (refresh/extend), or the bar geometry changes — a
	-- steady buff drains in one uninterrupted effect; seeding the placement only
	-- on relaunch avoids fighting the running effect on each snapshot.
	local newExpiresAt = info._expiresAt
	local animChanged = (rec.state.buffId ~= info.id)
		or (math.abs( tonumber( (rec.state.fillAnimExpiresAt or -1) - newExpiresAt ) or 0 ) > 750)
		or (rec.state.durationMs ~= dur)
		or (rec.state.fillAnimInnerW  ~= innerW)
		or (rec.state.fillAnimReverse ~= reverseFill)
	if animChanged then
		rec.state.fillAnimExpiresAt = newExpiresAt
		rec.state.fillAnimInnerW    = innerW
		rec.state.fillAnimReverse   = reverseFill
		local fp = rec.fill:GetPlacementPlain()
		if type( fp ) == "table" then
			fp.sizeX = sizeX
			fp.posX, fp.highPosX = startPosX, startPosX
			rec.fill:SetPlacementPlain(fp)
		end
		if dur > 0 and rem > 0 then
			rec.fill:PlayResizeEffect({ sizeX = sizeX }, { sizeX = 0 }, rem, EA_MONOTONOUS_INCREASE)
			if reverseFill then
				rec.fill:PlayMoveEffect({ posX = startPosX }, { posX = leftX + innerW }, rem, EA_MONOTONOUS_INCREASE)
			else
				rec.fill:FinishMoveEffect()
			end
		else
			-- Permanent / expired buff: hold static, stop any running effect.
			rec.fill:FinishResizeEffect()  -- stop; seeded sizeX holds
			rec.fill:FinishMoveEffect()
		end
	end
	-- Name + stack count. _resolveName handles both plain WString names and
	-- the <t href>/<rs> reference forms that only resolve through a TextView.
	local nameStr = _resolveName( info )
	if abbrev then
		nameStr = _abbrev( nameStr, abbrevLen )
	end
	if (info.stackCount or 0) > 1 then
		nameStr = "[" .. tostring( info.stackCount ) .. "] " .. nameStr
	end
	if rec.state.nameText ~= nameStr then
		rec.state.nameText = nameStr
		rec.name:SetVal("text", userMods.ToWString( nameStr ))
	end
	-- Sync the per-frame skip cache to the value we computed here, so the
	-- first frame after refresh doesn't re-do the work _tickList just did.
	local tickKey = _auraTimeTickKey( rem )
	if rec.state.lastTimeTick ~= tickKey then
		rec.state.lastTimeTick = tickKey
		local timeStr = _fmtAuraTime( rem )
		if rec.state.timeText ~= timeStr then
			rec.state.timeText = timeStr
			rec.time:SetVal("text", userMods.ToWString( timeStr ))
		end
	end
	rec.state.buffId     = info.id
	rec.state.durationMs = dur
	rec.state.expiresAt  = newExpiresAt
	rec.state.side       = side
	rec.state.stackCount = info.stackCount or 0
	if rec.state.shown ~= true then rec.state.shown = true; rec.bar:Show(true) end
end

local function _hideAura( rec )
	-- B7: a slot that's already empty stays hidden every tick — skip the
	-- Show(false) + both Finish*Effect bridges (and the state reset) once hidden.
	-- The shown flag mirrors refreshAbsorb's c.shown; the reset only needs to run
	-- on the show->hide edge since a hidden slot's state is already cleared.
	if rec.state.shown == false then return end
	if tooltipActiveRec == rec then hideBuffTooltipInstant() end
	rec.state.shown = false
	rec.bar:Show(false)
	-- Stop the native drain effects so a recycled slot doesn't inherit a running
	-- animation from the buff that just left it.
	rec.fill:FinishResizeEffect()
	rec.fill:FinishMoveEffect()
	rec.state.buffId            = nil
	rec.state.durationMs        = 0
	rec.state.expiresAt         = 0
	rec.state.stackCount        = 0
	rec.state.nameText          = nil
	rec.state.timeText          = nil
	rec.state.lastSizeX         = nil
	rec.state.lastTimeTick      = nil
	rec.state.fillAnimExpiresAt = nil
	rec.state.fillAnimInnerW    = nil
	rec.state.fillAnimReverse   = nil
end

function bindAuraBars( group, prefix, outList, side )
	if not group then return end
	local template = group:GetChildChecked( "AuraBar", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	-- One-time scratch TextView for name-reference resolution (see _buffNameKey).
	-- Cloned from the bar's own name widget so it shares font/format.
	if not _nameScratch then
		local nt = template:GetChildChecked( "AuraBarName", false )
		local nd = nt and nt:GetWidgetDesc() or nil
		if nd then
			local sc = group:CreateChildByDesc( nd )
			if sc and sc.IsValid and sc:IsValid() then
				sc:Show(false)
				_nameScratch = sc
			end
		end
	end

	side = side or "Player"
	local stack = side == "Player" and playerStack or targetStack
	stack.holder, stack.slots = group, outList
	local n       = _stackGet( side, "Max",     8   )
	local barH    = _stackGet( side, "Height",  18  )
	local barW    = _stackGet( side, "Width",   200 )
	local spacing = _stackGet( side, "Spacing", 2   )
	if stack.count == n and stack.barH == barH and stack.barW == barW and stack.spacing == spacing then return end
	stack.count, stack.barH, stack.barW, stack.spacing = n, barH, barW, spacing
	stack.revision = nil
	local holder = group:GetPlacementPlain()
	holder.sizeX = barW
	holder.sizeY = math.max( 200, n * (barH + spacing) - spacing )
	group:SetPlacementPlain( holder )
	for i = #outList, n + 1, -1 do
		local rec = outList[ i ]
		_hideAura( rec )
		rec.bar:DestroyWidget()
		outList[ i ] = nil
	end
	local bg      = (settings and settings.colors and settings.colors.auraBarBg) or
	                (settings and settings.colors and settings.colors.barBg) or
	                { r = 0, g = 0, b = 0, a = 0.15 }
	for i = 1, n do
		local previous = outList[ i ]
		if previous then _hideAura( previous ) end
		local clone = previous and previous.bar or group:CreateChildByDesc( desc )
		if clone and clone.IsValid and clone:IsValid() then
			clone:SetName(prefix .. i)
			-- Bottom-up growth: anchor each bar to the HOLDER's bottom edge
			-- via WIDGET_ALIGN_HIGH. Slot 1 sits flush at the bottom, each
			-- following slot stacks one bar-pitch upward.
			local p = clone:GetPlacementPlain()
			if type( p ) == "table" then
				p.alignX, p.alignY  = WIDGET_ALIGN_LOW, WIDGET_ALIGN_HIGH
				p.posX,   p.highPosX = 0, 0
				p.posY              = 0
				p.highPosY          = (i - 1) * (barH + spacing)
				p.sizeX, p.sizeY    = barW, barH
				clone:SetPlacementPlain(p)
			end
			outList[ i ] = {
				bar   = clone,
				icon  = clone:GetChildChecked( "AuraBarIcon", false ),
				fill  = clone:GetChildChecked( "AuraBarFill", false ),
				name  = clone:GetChildChecked( "AuraBarName", false ),
				time  = clone:GetChildChecked( "AuraBarTime", false ),
				state = { buffId = nil, expiresAt = 0, stackCount = 0, shown = false,
				          nameText = nil, timeText = nil, lastSizeX = nil },
			}
			-- Lighter backdrop than the unit-frame barBg so the floating
			-- stack reads as semi-transparent against the world.
			clone:SetBackgroundColor(bg)
			local rec = outList[ i ]
			if rec.icon then
				rec.icon:SetBackgroundColor(bg)
				-- Resize icon to match the chosen bar height (icon is square).
				local ip = rec.icon:GetPlacementPlain()
				if type( ip ) == "table" then
					ip.sizeX, ip.sizeY = AURA_BAR_ICON_W, barH
					rec.icon:SetPlacementPlain(ip)
				end
			end
			clone:Show(false)
		end
	end
end

-- A settings change can filter a previously read snapshot. Check a buff
-- before the fallback query and share the answer between both stacks.
local function _casterId( info )
	if info.casterId ~= nil then return info.casterId end
	if info._caster == nil then
		info._caster = object.IsValidBuff( info.id ) and buffCasterId( info, info.id ) or false
	end
	return info._caster
end

-- Filter a buff against the per-stack mode + the unit's own id.
local function _passFilter( info, mode, myId )
	if mode == "ALL" then return true end
	if mode == "POSITIVE" then return info.isPositive == true end
	if mode == "NEGATIVE" then return info.isPositive == false end
	if mode == "MINE" then
		return myId and _casterId( info ) == myId or false
	end
	if mode == "NOT_MINE" then
		return not (myId and _casterId( info ) == myId)
	end
	-- Unknown mode: accept everything to avoid silent empty UI.
	return true
end

-- Iterate the comma-string or array form of a list setting, calling
-- handler(trimmedLowerName, index1Based, colorOrNil, mineOnly) for each
-- entry. Array entries can be either a plain string ("Foo") or a record
-- { name = "Foo", color = { r, g, b, a }, mineOnly = true }; every
-- table-only field is optional. The AuraListEditor popup writes the
-- table form when the user picks a palette colour or ticks the row's
-- Mine checkbox.
local function _forEachListEntry( raw, handler )
	if type( raw ) == "table" then
		local idx = 0
		for _, entry in ipairs( raw ) do
			local nm, col, mine
			if type( entry ) == "string" then
				nm = entry
			elseif type( entry ) == "table" and type( entry.name ) == "string" then
				nm   = entry.name
				col  = (type( entry.color ) == "table") and entry.color or nil
				mine = entry.mineOnly == true
			end
			if type( nm ) == "string" then
				local t = nm:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower()
				if t ~= "" then idx = idx + 1; handler( t, idx, col, mine ) end
			end
		end
	elseif type( raw ) == "string" and raw ~= "" then
		-- Legacy comma-separated form, preserved so a half-migrated install
		-- (or settings still loaded from the old shape) still parses.
		local idx = 0
		for entry in string.gmatch( raw, "[^,]+" ) do
			local t = entry:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower()
			if t ~= "" then idx = idx + 1; handler( t, idx, nil, false ) end
		end
	end
end

-- Single-pass parse of a whitelist / blacklist raw value. Returns two
-- maps: `members` (name → { mineOnly = bool }) used by the filter and
-- `colors` (name → { r, g, b, a }) used by _applyAura's tint override.
local function _parseListAndColors( raw )
	local members, any      = {}, false
	local colors,  anyColor = {}, false
	_forEachListEntry( raw, function( name, _, col, mine )
		if not members[ name ] then
			members[ name ] = { mineOnly = mine and true or false }
			any = true
		end
		if col and not colors[ name ] then
			colors[ name ] = col
			anyColor = true
		end
	end )
	return (any and members or nil), (anyColor and colors or nil)
end

-- Same input, but returns name → 1-based rank so the priority list also
-- encodes display order: earlier names sort first.
local function _parseRanks( raw )
	local out, n = {}, 0
	_forEachListEntry( raw, function( name, idx )
		if not out[ name ] then out[ name ] = idx; n = n + 1 end
	end )
	return n > 0 and out or nil
end

-- The editor mutates list tables in place. Its version bump invalidates both
-- the parsed lists and the rendered stacks. A profile can replace the lists.
local _settingsVersion = 0
function auraBarsSettingsChanged() _settingsVersion = _settingsVersion + 1 end
function bumpAuraListVersion() auraBarsSettingsChanged() end

local _listCache = {}  -- side -> { ver, wl, bl, pr, whitelist, colorMap, blacklist, ranks }

local function _resolveLists( side, wlRaw, blRaw, prRaw )
	local c = _listCache[ side ]
	if c and c.ver == _settingsVersion and c.wl == wlRaw and c.bl == blRaw and c.pr == prRaw then
		return c.whitelist, c.colorMap, c.blacklist, c.ranks
	end
	local whitelist, wlColors = _parseListAndColors( wlRaw )
	local blacklist, blColors = _parseListAndColors( blRaw )
	-- Whitelist colours win on conflict with the same name in the blacklist
	-- (which also wins as the filter precedence in the buff loop).
	local colorMap = wlColors
	if blColors then
		colorMap = colorMap or {}
		for k, v in pairs( blColors ) do
			if not colorMap[ k ] then colorMap[ k ] = v end
		end
	end
	local ranks = _parseRanks( prRaw )
	if not c then c = {}; _listCache[ side ] = c end
	c.ver, c.wl, c.bl, c.pr = _settingsVersion, wlRaw, blRaw, prRaw
	c.whitelist, c.colorMap, c.blacklist, c.ranks = whitelist, colorMap, blacklist, ranks
	return whitelist, colorMap, blacklist, ranks
end

-- Whitelist/blacklist match key = the resolved displayed name, lowercased.
-- Note Lua's string.lower only touches ASCII; Cyrillic case is preserved on
-- both sides (the stored list entry is lowered the same way in
-- _forEachListEntry), so matching stays case-consistent.
local function _buffNameKey( info )
	local s = _resolveName( info )
	return (s ~= "") and s:lower() or ""
end

local function _sortEntries( entries, method, priorityRanks, nowMs )
	-- Priority rank promotes listed names to the top; ties (and non-listed
	-- entries) fall through to the active sort method. INDEX mode still
	-- honours priority since pinning the top is the whole point.
	local hasPriority = priorityRanks ~= nil
	if not hasPriority and method == "INDEX" then return end
	local desc = (method == "TIME_DESC")
	-- B6 Schwartzian pre-pass: resolve each entry's sort inputs ONCE (O(n)) rather
	-- than inside the comparator, where FromWString / :lower ran on every one of
	-- the O(n log n) comparisons. NAME reuses the memoised displayed name
	-- (_resolveName, cached per buff id) instead of a raw per-compare FromWString;
	-- the priority key is that same lowered display name. Each stack sorts its
	-- own array and prepares the keys it needs on the shared info records.
	local isName = (method == "NAME")
	local isTime = (method == "TIME_ASC" or method == "TIME_DESC")
	local indexOnly = not (isName or isTime)
	for i = 1, #entries do
		local info = entries[ i ]
		if hasPriority then info._prKey = _buffNameKey( info ) end
		if isName then
			info._sortKey = _resolveName( info )
		elseif isTime then
			info._sortKey = _remaining( info, nowMs )
		end
	end
	table.sort( entries, function( a, b )
		if hasPriority then
			local ra = priorityRanks[ a._prKey ] or math.huge
			local rb = priorityRanks[ b._prKey ] or math.huge
			if ra ~= rb then return ra < rb end
		end
		if indexOnly then return a._index < b._index end
		local ka, kb = a._sortKey, b._sortKey
		if desc then return ka > kb end
		return ka < kb
	end )
end

local function _renderStack( slotList, infos, mode, side, nowMs )
	-- Hoist every per-stack setting we use in this call into a local up
	-- front so the underlying `settings[ "auraBar"..side..suffix ]` table
	-- lookups happen once instead of being repeated in the buff loop and
	-- the slot loop. JIT keeps these in registers across the body.
	local minDurMs    = (_stackGet( side, "MinDuration", 0 )) * 1000
	local maxDurMs    = (_stackGet( side, "MaxDuration", 0 )) * 1000
	local sortMethod  = _stackGet( side, "SortMethod", "TIME_DESC" )
	local wlRaw       = _stackGet( side, "Whitelist", "" )
	local blRaw       = _stackGet( side, "Blacklist", "" )
	local priorityRaw = _stackGet( side, "Priority",  "" )
	-- B5: per-stack geometry/label settings are constant across this refresh's
	-- auras — resolve them once here (like the filter settings above) and pass
	-- them into _applyAura instead of recomputing _fillInnerW / _stackGet (which
	-- allocates the "auraBar"..side..suffix key string) per aura.
	local innerW      = _fillInnerW( side )
	local reverseFill = _stackGet( side, "ReverseFill", false )
	local abbrev      = _stackGet( side, "Abbrev", false )
	local abbrevLen   = _stackGet( side, "AbbrevLen", 18 )
	-- Filter/colour/priority maps are cached per side and only rebuilt when the
	-- settings or list references change.
	local whitelist, colorMap, blacklist, priorityRanks =
		_resolveLists( side, wlRaw, blRaw, priorityRaw )
	local myId = roleUnit and roleUnit.player or nil
	-- Reuse the slot list's entry bucket instead of allocating a fresh table
	-- each refresh (mirrors BuffSlots' slotList._entries). #slotList counts the
	-- numeric slot array; the _entries field doesn't disturb it.
	local entries = slotList._entries
	if not entries then entries = {}; slotList._entries = entries end
	for i = #entries, 1, -1 do entries[ i ] = nil end
	for i = 1, #infos do
		local info = infos[ i ]
		if info.texture then
			local show
			if whitelist then
				-- Whitelist mode: ONLY listed names show, and they show
				-- regardless of the polarity (POSITIVE/NEGATIVE/…) mode
				-- AND the duration bounds. The whole point of a whitelist
				-- is "always surface exactly these" — running it after
				-- _passFilter (as before) silently hid whitelisted auras
				-- whose polarity didn't match the stack's filter (e.g. a
				-- whitelisted debuff on the POSITIVE-filtered player stack).
				local wlEntry = whitelist[ _buffNameKey( info ) ]
				show = wlEntry and true or false
				if show and side == "Target" and wlEntry.mineOnly then
					-- Per-row Mine flag (Target-only UI feature): require
					-- the aura's caster to match the avatar. Player side
					-- ignores the flag even when stored.
					if not myId or _casterId( info ) ~= myId then show = false end
				end
			elseif _passFilter( info, mode, myId ) then
				-- No whitelist: apply the polarity/ownership mode, then
				-- the duration bounds, then the blacklist.
				local dur = info.durationMs or 0
				show = true
				-- Min duration: skip very-short auras; 0 disables.
				-- Max duration: skip "permanent"-feeling auras (food/raid).
				-- dur == 0 means no duration — keep iff no min bound.
				if minDurMs > 0 and (dur == 0 or dur < minDurMs) then show = false end
				if maxDurMs > 0 and dur > maxDurMs then show = false end
				if show and blacklist and blacklist[ _buffNameKey( info ) ] then
					show = false
				end
			end
			if show then entries[ #entries + 1 ] = info end
		end
	end
	_sortEntries( entries, sortMethod, priorityRanks, nowMs )
	for i = 1, #slotList do
		local rec = slotList[ i ]
		if rec and rec.bar then
			local info = entries[ i ]
			if info then
				local override = colorMap and colorMap[ _buffNameKey( info ) ] or nil
				_applyAura( rec, info, nowMs, side, override, innerW, reverseFill, abbrev, abbrevLen )
			else
				_hideAura( rec )
			end
		end
	end
end

local function _clearStack( stack )
	local id = stack.id
	if not id then return end
	stack.id, stack.revision = nil, nil
	if playerStack.id ~= id and targetStack.id ~= id then snapshots[ id ] = nil end
	if stack.shown then
		stack.shown = false
		stack.holder:Show(false)
		for i = 1, #stack.slots do
			local rec = stack.slots[ i ]
			if rec then
				if tooltipActiveRec == rec then hideBuffTooltipInstant() end
				-- The holder already hides every child. Leave widget work to
				-- the next paint and force any reused slot to bind its buff.
				rec.state.buffId = nil
			end
		end
		stack.slots._entries = nil
	end
end

function resizeAuraBars()
	for _, stack in ipairs( { playerStack, targetStack } ) do
		if stack.holder then
			bindAuraBars( stack.holder, stack.side .. "AuraBar", stack.slots, stack.side )
		end
	end
end

function auraBarsRoleChanged( role )
	if role == "player" then _clearStack( playerStack )
	elseif role == "target" then _clearStack( targetStack ) end
end

function resetAuraBars()
	_clearStack( playerStack )
	_clearStack( targetStack )
end

function auraBarsBuffChanged( id )
	local snapshot = snapshots[ id ]
	if snapshot then snapshot.dirty = true end
end

local function _readSnapshot( id, snapshot, nowMs )
	if not object.IsExist( id ) then return false end
	local b = muiPerfB
	if b then b.auraReads = b.auraReads + 1 end
	local buffs = object.GetBuffs( id, true )
	if type( buffs ) ~= "table" then return false end
	local infos = decodeBuffInfos( buffs, snapshot.infos )
	for i = 1, #infos do
		local info = infos[ i ]
		local remainingMs = info.remainingMs or 0
		info._expiresAt = remainingMs > 0 and nowMs + remainingMs or 0
		info._index = i
	end
	snapshot.infos = infos
	snapshot.revision = snapshot.revision + 1
	snapshot.dirty, snapshot.readAt = false, nowMs
	return true
end

local function _refreshStack( stack, id, enabled, nowMs )
	if muiTest and muiTest.auras then return end
	if not stack.holder then return end
	if uiHidden or not enabled then id = nil end
	if id ~= stack.id then _clearStack( stack ) end
	if not id then return end

	local snapshot = snapshots[ id ]
	if not snapshot then
		snapshot = { revision = 0, dirty = true }
		snapshots[ id ] = snapshot
	end
	stack.id = id
	-- When both stacks watch one object, their slices can run a frame apart.
	-- Keep the same per-object limit even if an event arrives between them.
	nowMs = nowMs or common.GetAbsTimeMs()
	local sinceRead = snapshot.readAt and nowMs - snapshot.readAt
	if not sinceRead or sinceRead >= AURA_RECHECK_MS
		or (snapshot.dirty and sinceRead >= (settings.tickMs or 500)) then
		if not _readSnapshot( id, snapshot, nowMs ) then
			snapshot.readAt = nil
			_clearStack( stack )
			return
		end
	end

	local myId = roleUnit.player
	if stack.revision == snapshot.revision and stack.settings == settings
		and stack.settingsVersion == _settingsVersion and stack.myId == myId then return end
	local b = muiPerfB
	if b then b.auraPaints = b.auraPaints + 1 end
	local side = stack.side
	_renderStack( stack.slots, snapshot.infos, _stackGet( side, "Filter", stack.defaultFilter ), side, nowMs )
	stack.nextTick = nowMs
	stack.revision, stack.settings = snapshot.revision, settings
	stack.settingsVersion, stack.myId = _settingsVersion, myId
	if not stack.shown then
		stack.shown = true
		stack.holder:Show(true)
		-- Showing a pickable holder can re-enable input. Use the existing
		-- registration guard before reasserting its drag lock.
		if assertReactorLocked then assertReactorLocked( stack.holder ) end
	end
end

function refreshPlayerAuraBars( nowMs )
	_refreshStack( playerStack, roleUnit.player, settings and settings.showPlayerAuraBars, nowMs )
end

function refreshTargetAuraBars( nowMs )
	_refreshStack( targetStack, roleUnit.target, settings and settings.showTargetAuraBars, nowMs )
end

function testAuraEnd( resetting )
	for _, stack in ipairs( { playerStack, targetStack } ) do
		stack.holder:Show( false )
		stack.slots.preview, stack.slots._entries = nil, nil
		for _, rec in ipairs( stack.slots ) do _hideAura( rec ) end
	end
	if not resetting and not uiHidden then refreshPlayerAuraBars(); refreshTargetAuraBars() end
end

-- The engine animates fill width. The frame tick advances only the labels
-- of displayed effects, using the same clock as the snapshots.
local function _tickStack( stack, nowMs )
	if not stack.nextTick or nowMs < stack.nextTick then return end
	local list = stack.slots
	local nextTick
	for i = 1, #list do
		local rec = list[ i ]
		if rec and rec.bar and rec.state.buffId and rec.state.durationMs > 0
		   and rec.state.expiresAt > 0 then
			local rem = math.max( 0, tonumber( rec.state.expiresAt - nowMs ) or 0 )
			-- The fill width is animated by the engine (PlayResizeEffect set up
			-- in _applyAura), so this per-frame tick only advances the right-side
			-- time label. Skip _fmtAuraTime (string alloc) when the tick key
			-- hasn't crossed a display boundary.
			local tickKey = _auraTimeTickKey( rem )
			-- The labels use whole seconds, then tenths in the last second.
			-- Wake on the first millisecond below a boundary, or at expiry.
			if rem > 0 then
				local step = rem < 1000 and 100 or 1000
				local due = nowMs + math.min( rem, rem % step + 1 )
				if not nextTick or due < nextTick then nextTick = due end
			end
			if rec.state.lastTimeTick ~= tickKey then
				if tickKey == -1 and stack.id then auraBarsBuffChanged( stack.id ) end
				rec.state.lastTimeTick = tickKey
				local timeStr = _fmtAuraTime( rem )
				if rec.state.timeText ~= timeStr then
					rec.state.timeText = timeStr
					rec.time:SetVal("text", userMods.ToWString( timeStr ))
				end
			end
		end
	end
	stack.nextTick = nextTick
end

-- Samples keep their own deadlines and never enter the ObjectId index.
-- Re-sort only at rollover or after a setting change. The fill is native.
function testAuraBars( now, full )
	for i, stack in ipairs( { playerStack, targetStack } ) do
		local side, slots = stack.side, stack.slots
		if full then
			_clearStack( stack )
			muiTest.auras[ i ] = {}
			slots.preview = true
			stack.holder:Show( true )
			assertReactorLocked( stack.holder )
		end
		local infos = muiTest.auras[ i ]
		if full or now >= infos.nextExpiry then
			muiTestEffects( infos, now, i, #slots * 2, _stackGet( side, "Whitelist", {} ) )
			_renderStack( slots, infos, _stackGet( side, "Filter", stack.defaultFilter ), side, now )
			stack.nextTick = now
		else
			_tickStack( stack, now )
		end
	end
end

-- nowMs: OnFrame's clock for this frame (read once there for everyone).
function aurasOnFrameTick( nowMs )
	if uiHidden then return end
	nowMs = nowMs or common.GetAbsTimeMs()
	if playerStack.shown then _tickStack( playerStack, nowMs ) end
	if targetStack.shown then _tickStack( targetStack, nowMs ) end
end

-- Thin exports for AuraWatch (the parser/name-key stay local; the watch
-- beacon shares the list string format and the editor palette).
function auraWatchParse( raw ) return _parseListAndColors( raw ) end
function auraBuffNameKey( info ) return _buffNameKey( info ) end
