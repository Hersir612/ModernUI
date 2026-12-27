-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Units = E.Units

--------------------------------------------------------------------------------
-- ModernUI :: UnitInfo
--
-- Read-only accessors for unit state (HP, MP, level, class, dead, mana type)
-- and helpers that turn unit class into render colours / CSS names.
--
-- CLASS_CSS is GLOBAL because Party.lua (partyClassCssName) needs to look up
-- styles by className without an ObjectId.
--------------------------------------------------------------------------------


-- Cross-class "aspect" stance buffs (paladin etc.). Party.lua and Raid.lua
-- both surface the active one in a dedicated slot. We match the buff's
-- localized display name: the engine buff groups ("buffsofinterest") tag too
-- narrow / too wide depending on patch, so the name is the reliable signal.
--
-- Matching is by name prefix ("Аспект …" / "Aspect of …"): only these stances
-- are named that way, so the prefix can't false-positive on ordinary buffs,
-- and it tolerates case / spacing / patch variants the exact names would miss.
--
-- CRITICAL: the localized (Cyrillic) prefix must come from the locale file, NOT
-- a literal here. CI re-encodes ONLY Scripts/Locales/rus.lua to Windows-1251 for
-- the cp1251 release zip; every other source file ships as UTF-8. A cp1251
-- client's userMods.FromWString returns CP1251 bytes, so a UTF-8 "Аспект "
-- literal in this file never byte-matches and aspect icons silently vanish on
-- those installs (UI text still works because it lives in the re-encoded
-- rus.lua). L.ASPECT_PREFIX rides the same re-encode, so it matches in both
-- builds. The English prefix is pure ASCII — encoding-invariant — so it stays
-- inline as a cross-locale safety net.
function Units.IsAspectBuffName( nameStr )
	if type( nameStr ) ~= "string" then return false end
	-- strip any markup tags, then trim leading/trailing whitespace.
	local s = nameStr:gsub( "<[^>]+>", "" )
	s = s:match( "^%s*(.-)%s*$" ) or s
	if s:find( "^Aspect of " ) then return true end
	local pfx = L and L.ASPECT_PREFIX
	if type( pfx ) == "string" and #pfx > 0 and s:sub( 1, #pfx ) == pfx then
		return true
	end
	return false
end

-- formatNumber: handle K/M/B (ENGLISH) / k/M/G (METRIC) / NONE big-number prefixes.
-- decimals = 0..3 controls precision when scaling.
-- Suffix tables and format strings are built once: formatNumber runs twice per
-- HP text (value + limit) on every unit frame each tick, and it used to allocate
-- a fresh suffix array plus a concatenated "%." .. decimals .. "f" per call.
-- decimals outside 0..3 (not reachable from the config stepper) still falls back
-- to concatenation rather than silently clamping.
local _SUFFIX_ENGLISH = { "K", "M", "B", "T" }
local _SUFFIX_METRIC  = { "k", "M", "G", "T" }
local _FMT_PLAIN      = { [0] = "%.0f", "%.1f", "%.2f", "%.3f" }
local _FMT_SUFFIXED   = { [0] = "%.0f%s", "%.1f%s", "%.2f%s", "%.3f%s" }

function Units.FormatNumber( n, style, decimals )
	if type( n ) ~= "number" then return tostring( n ) end
	decimals = decimals or 0
	style = style or "METRIC"
	local abs = n < 0 and -n or n
	if style == "NONE" or abs < 1000 then
		if decimals > 0 then
			return string.format( _FMT_PLAIN[ decimals ] or ("%." .. decimals .. "f"), n )
		end
		return string.format( "%d", n )
	end
	local suffixes = (style == "ENGLISH") and _SUFFIX_ENGLISH or _SUFFIX_METRIC
	local scale = 1000
	local idx = 1
	while abs >= scale * 1000 and idx < #suffixes do
		scale = scale * 1000
		idx = idx + 1
	end
	return string.format( _FMT_SUFFIXED[ decimals ] or ("%." .. decimals .. "f%s"),
		n / scale, suffixes[ idx ] )
end

function Units.HpInfo( id )
	if not id or not object.IsExist( id ) then return nil end
	return object.GetHealthInfo(id)
end

-- For an id the caller has JUST seen exist (object.IsExist earlier in the same
-- call): nothing in the engine changes while our Lua runs, so the existence
-- check is not repeated. The paint*Health helpers of the unit frames are the
-- users — hpInfo + isDead used to re-check it twice per health event.
function Units.HpInfoLive( id )
	return object.GetHealthInfo( id )
end

function Units.IsDeadLive( id )
	return object.IsDead( id ) and true or false
end

function Units.MpInfo( id )
	if not id or not object.IsExist( id ) then return nil end
	return object.GetManaInfo(id)
end

function Units.UnitLevel( id )
	if not id then return 0 end
	return unit.GetLevel(id) or 0
end

-- Per-frame memo: within one refresh pass a single unit's class is queried up
-- to 4x (classColor + cssForClass + hasMana + manaColor), each a unit.GetClass
-- C call. A unit's class never changes while it lives, so cache it; unitClassFlush()
-- (called once at the top of OnFrame) clears the memo every frame so it stays
-- bounded and can never outlive an object-id recycle.
local _classMemo = {}
function Units.UnitClassFlush()
	for k in next, _classMemo do _classMemo[ k ] = nil end
end
function Units.UnitClass( id )
	if not id then return nil end
	local cached = _classMemo[ id ]
	if cached ~= nil then
		if cached == false then return nil end
		return cached
	end
	local cls = unit.GetClass(id)
	_classMemo[ id ] = cls or false
	return cls
end

function Units.ClassColor( id )
	if not Config.profile.classColorHP then return Config.profile.colors.hpGeneric end
	local c = Units.UnitClass( id )
	if not c then return Config.profile.colors.hpGeneric end
	return Config.profile.classColors[ c.className ] or Config.profile.colors.hpGeneric
end

function Units.ManaColor( id )
	local c = Units.UnitClass( id )
	if not c then return Config.profile.colors.mpMana end
	if c.manaType == MANA_TYPE_ENERGY then return Config.profile.colors.mpEnergy end
	return Config.profile.colors.mpMana
end

function Units.HasMana( id )
	local c = Units.UnitClass( id )
	if not c then return true end
	return c.manaType ~= MANA_TYPE_NONE
end

function Units.IsDead( id )
	if not id or not object.IsExist( id ) then return false end
	local r = object.IsDead(id)
	return r and true or false
end

-- Allods class → AllDefinedStyles CSS class name for text coloring.
-- Applied via widget:SetClassVal("color", name) on the Name TextView.
Units.CLASS_CSS = {
	BARD        = "ColorCian",          -- 51,230,230 ≈ ColorCian
	DRUID       = "ColorWarmRed",       -- 255,118,60 ≈ warm red/orange
	ENGINEER    = "ColorGray60",        -- 127,128,178 (muted blue-gray)
	MAGE        = "ColorBlue",          -- 126,159,255
	NECROMANCER = "ColorRed",           -- 208,69,75
	PALADIN     = "ColorLightBeige",    -- 207,220,155
	PRIEST      = "ColorWarmYellow",    -- 255,207,123
	PSIONIC     = "ColorMagenta",       -- 221,123,245
	STALKER     = "ColorGreen",         -- 150,204,86
	WARRIOR     = "ColorLightBrown",    -- 143,119,75
	WARLOCK     = "ColorMagenta",
}

-- Group/raid leader detection. `group.GetLeader()` C-side errors with
-- "Avatar is not in group" when called solo (pcall catches the Lua error
-- but the C engine still spams logs every tick). Gate via
-- `group.IsCreatureInGroup(myId)` which is documented safe.
-- Group/raid leader detection — cached lookup.
--
-- `group.IsLeader(id)` with an ObjectId returns false in practice (Allods
-- engine seems to expect UniqueId despite the docs saying it accepts both).
-- Universe addon's pattern (verified): cache `group.GetLeader()` UniqueId
-- and resolve to ObjectId via `group.GetMembers()` member-list, refreshed
-- only on group-change events — never from frame handlers.
--
-- After cache rebuild we have `_leaderObjectId` (ObjectId or nil), and
-- isUnitLeader just compares id to it. ObjectId is a number. UniqueId is
-- userdata in 18.0, and == also works with the planned numeric representation.

local _leaderObjectId = nil
local _leaderUniqueId = nil
local _helperUniqueIds = {} -- raid.GetLeaderHelpers() snapshot (assistants)

function Units.RefreshLeaderCache()
	_leaderObjectId = nil
	_leaderUniqueId = nil
	_helperUniqueIds = {}
	if raid.IsExist() then
		local helpers = raid.GetLeaderHelpers()
		if type( helpers ) == "table" then _helperUniqueIds = helpers end
	end
	-- In a raid, the raid leader is what we want (not the player's sub-group leader).
	if raid.IsExist() then
		local leaderUid = raid.GetLeader()
		if leaderUid then
			_leaderUniqueId = leaderUid
			-- Find ObjectId of leader by iterating raid.GetMembers (nested groups).
			local groups = raid.GetMembers()
			if type( groups ) == "table" then
				for _, grp in pairs( groups ) do
					if type( grp ) == "table" then
						for _, m in pairs( grp ) do
							if type( m ) == "table" and m.id and m.uniqueId == leaderUid then
								_leaderObjectId = m.id; return
							end
						end
					end
				end
			end
			return
		end
	end
	-- Fallback: regular party. group.GetMembers returns nil when solo (per docs).
	local members = group.GetMembers()
	if type( members ) ~= "table" then return end
	local leaderUid = group.GetLeader()
	if not leaderUid then return end
	_leaderUniqueId = leaderUid
	for _, m in pairs( members ) do
		if type( m ) == "table" and m.id and m.uniqueId == leaderUid then
			_leaderObjectId = m.id; break
		end
	end
end

-- Compare a group/raid member object's uniqueId to the cached leader uid.
-- Used by Party.lua / Raid.lua slot renderers (which build names from
-- member.name directly, bypassing Bars.lua nameText() and therefore
-- isUnitLeader).
--
-- Per docs m.uniqueId is nil for mob-mercenaries — but the engine has
-- been observed handing back a non-nil uniqueId on NPC merc entries
-- anyway, and that uid sometimes compares equal to the player-leader's
-- uid (default / unset handle). Belt-and-suspenders gate: a real raid
-- or group LEADER is always a player, and player entries always carry
-- a className string. NPC mercs return nil there. Demand className
-- before trusting the uniqueId compare.
function Units.IsMemberLeader( m )
	if not m or not m.uniqueId or not _leaderUniqueId then return false end
	if type( m.className ) ~= "string" then return false end
	return m.uniqueId == _leaderUniqueId
end

-- Raid leader helper ("assistant") — same uid compare + className gate as
-- isMemberLeader (NPC mercs can carry junk uniqueIds that compare equal).
local function isHelperUid( uid )
	if uid == nil then return false end
	for _, helper in ipairs( _helperUniqueIds ) do
		if uid == helper then return true end
	end
	return false
end

function Units.IsMemberHelper( m )
	return m ~= nil and type( m.className ) == "string" and isHelperUid( m.uniqueId )
end

function Units.IsLocalRaidHelper()
	return #_helperUniqueIds > 0 and isHelperUid( avatar.GetUniqueId() )
end

function Units.IsUnitLeader( id )
	if not id or _leaderObjectId == nil then return false end
	return id == _leaderObjectId
end

function Units.CssForClass( id )
	if not Config.profile.classColorName then return "ColorWhite" end
	local c = Units.UnitClass( id )
	if not c or not c.className then return "ColorWhite" end
	return Units.CLASS_CSS[ c.className ] or "ColorWhite"
end

-- Format remaining time (ms) as short string: "12s", "3m", "1h" (units come
-- from the locale — L.UNIT_*; Russian "с/м/ч" rides rus.lua's CP1251 re-encode).
-- A whole raid shares the same countdown labels. Keep splitTime's
-- within-day behaviour, with a bounded set of 60 + 59 + 23 strings.
local seconds, minutes, hours = {}, {}, {}
function Units.FmtRemainingMs( remMs )
	if not remMs or remMs <= 0 then return "" end
	local s = math.floor( remMs / 1000 ) % 86400
	if s >= 3600 then
		local h = math.floor( s / 3600 )
		if not hours[ h ] then hours[ h ] = h .. L.UNIT_H end
		return hours[ h ]
	elseif s >= 60 then
		local m = math.floor( s / 60 )
		if not minutes[ m ] then minutes[ m ] = m .. L.UNIT_M end
		return minutes[ m ]
	end
	if not seconds[ s ] then seconds[ s ] = s .. L.UNIT_S end
	return seconds[ s ]
end
