-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Formatting = E.Formatting

--------------------------------------------------------------------------------
-- ModernUI :: Utils
--
-- Tiny shared helpers used by every other module. Functions are GLOBAL
-- (no `local`) because Allods loads each ScriptFileRef in its own chunk —
-- locals defined here are NOT visible from other modules. Universe addon
-- uses the same pattern in Scripts/common/Utils.lua.
--------------------------------------------------------------------------------

local AceCore = LibStub( "AceCore-3.0" )

function Formatting.Log( msg )
	-- Filter name must match what the user enables in -DebugGame
	-- (`LuaLogInfo ModernUI 1`). README and diagListAddons already use
	-- "ModernUI"; a separate "mui" channel silently drops everything.
	common.LogInfo("ModernUI", tostring( msg ))
end

function Formatting.ChatSay( level, msg )
	AceCore.Print( level or "message", "[MUI] " .. tostring( msg ) )
end

function Formatting.DeepCopy( t )
	return AceCore.deepcopy( t )
end

function Formatting.DeepFillDefaults( overlay, base )
	if type( base ) ~= "table" then return end
	for k, v in pairs( base ) do
		if type( v ) == "table" then
			if type( overlay[ k ] ) ~= "table" then overlay[ k ] = {} end
			Formatting.DeepFillDefaults( overlay[ k ], v )
		else
			if overlay[ k ] == nil then overlay[ k ] = v end
		end
	end
end

-- Type guards for the Allods text-related userdata kinds. Source:
-- SampleCommon/CoreScripts/AddonBase.lua. apitype() returns a string for
-- userdata; checking it explicitly is more readable than ad-hoc duck-typing
-- (.IsEmpty, .ToWString, etc.) we used to do at every callsite.
function Formatting.IsWs( v ) return AceCore.IsWS( v ) end
function Formatting.IsVt( v ) return apitype and apitype( v ) == "ValuedText" end
function Formatting.IsVo( v ) return apitype and apitype( v ) == "ValuedObjectLua" end

-- Native engine APIs that take a WIDGET argument accept only a RawWidget --
-- WidgetScrollableContainer:PushBack and WidgetControl3d:AddWidget3D are the two
-- the client's own core scripts call out by name (SampleCommon/CoreScripts/
-- WidgetCoreUserMods.lua). Under WidgetCore a widget handle is a TWidget table
-- whose __index forwards SELF to the raw widget but leaves ARGUMENTS alone, so a
-- TWidget passed as an argument reaches the engine as a plain Lua table. Without
-- the core scripts loaded the handle is already raw and there is nothing to
-- unwrap. This feature-detects instead of assuming either world.
function Formatting.RawWidget( w )
	if w and w.GetRaw then return w:GetRaw() end
	return w
end

-- string.format-style error/assert that substitutes through advtostring,
-- so passing a table or wstring as a %s arg doesn't blow up. Doesn't
-- shadow Lua's global error/assert — too aggressive a change for an
-- existing codebase. Use these explicitly when you want the formatting.
-- Source: SampleCommon/CoreScripts/AddonBase.lua (adapted).
function Formatting.ErrorFmt( template, ... )
	local args = { ... }
	local tpl  = type( template ) == "string" and template or Formatting.Advtostring( template )
	local n    = select( 2, string.gsub( tpl, "%%s", "" ) )
	local subs = {}
	for i = 1, n do
		local a = args[ i ]
		subs[ i ] = type( a ) == "string" and a or Formatting.Advtostring( a )
	end
	error( string.format( tpl, unpack( subs ) ), 2 )
end

function Formatting.AssertFmt( check, template, ... )
	if not check then Formatting.ErrorFmt( template, ... ) end
	return check
end

--------------------------------------------------------------------------------
-- Stock-Lua-script helpers, ported from Interface/Common/Script/.
-- These aren't engine API — they live in stock-addon-side Lua scripts
-- (ScriptPlatesExtension.lua, ScriptCommonUtility.lua, ScriptMathExtension.lua,
-- ScriptColorManipulation.lua) which user addons don't inherit, so we mirror
-- them here. Source paths in comments next to each function.
--------------------------------------------------------------------------------

-- Math --------------------------------------------------------------

-- clamp lived as a local in Controls.lua; promote to a shared global.
function Formatting.Clamp( v, lo, hi )
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

-- ScriptMathExtension.Interpolate({min,max}, t).
function Formatting.Interpolate( minV, maxV, t )
	return (maxV - minV) * t + minV
end

-- ScriptMathExtension.RollNumberToRange — wrap value into [min,max).
function Formatting.RollToRange( v, lo, hi )
	local hi2 = math.max( lo, hi )
	local lo2 = math.min( lo, hi )
	local span = hi2 - lo2
	if span == 0 then return lo2 end
	local r = math.fmod( v - lo2, span )
	if r < 0 then r = r + span end
	return lo2 + r
end

-- Round n to `digits` decimal places (digits=0 → integer).
function Formatting.Round( n, digits )
	local m = 10 ^ (digits or 0)
	return math.floor( n * m + 0.5 ) / m
end

-- Color -------------------------------------------------------------

-- ScriptMathExtension.GetInterpolatedColor — blend two {a,r,g,b} colors.
function Formatting.InterpColor( c0, c1, t )
	return {
		a = Formatting.Interpolate( c0.a or 1, c1.a or 1, t ),
		r = Formatting.Interpolate( c0.r or 0, c1.r or 0, t ),
		g = Formatting.Interpolate( c0.g or 0, c1.g or 0, t ),
		b = Formatting.Interpolate( c0.b or 0, c1.b or 0, t ),
	}
end

-- ScriptColorManipulation.ConvertRGBToHSB — useful when you want a hue-shift
-- (rotate h on the result, convert back) rather than a linear RGB blend.
-- Returns { a, h (0..6), s (0..1), b (0..1) }. Mirrors stock's hue space
-- (0..6 rather than 0..360 / 0..1) so values translate one-to-one with
-- anything cribbed from stock scripts.
function Formatting.RgbToHsb( c )
	local out = { a = c.a }
	local mx  = math.max( c.r, c.g, c.b )
	local mn  = math.min( c.r, c.g, c.b )
	local d   = mx - mn
	if d == 0 then
		out.h = 0
	elseif mx == c.r then
		out.h = (c.g - c.b) / d
	elseif mx == c.g then
		out.h = (c.b - c.r) / d + 2
	else
		out.h = (c.r - c.g) / d + 4
	end
	out.h = Formatting.RollToRange( out.h, 0, 6 )
	out.s = mx ~= 0 and (1 - mn / mx) or 0
	out.b = mx
	return out
end

-- ScriptColorManipulation.ConvertHSBToRGB.
function Formatting.HsbToRgb( c )
	local h = Formatting.RollToRange( c.h, 0, 6 )
	local i = math.floor( h )
	local f = h - i
	local v = c.b
	local p = c.b * (1 - c.s)
	local q = c.b * (1 - f * c.s)
	local t = c.b * (1 - (1 - f) * c.s)
	if     i == 0 or i == 6 then return { a = c.a, r = v, g = t, b = p }
	elseif i == 1 then           return { a = c.a, r = q, g = v, b = p }
	elseif i == 2 then           return { a = c.a, r = p, g = v, b = t }
	elseif i == 3 then           return { a = c.a, r = p, g = q, b = v }
	elseif i == 4 then           return { a = c.a, r = t, g = p, b = v }
	elseif i == 5 then           return { a = c.a, r = v, g = p, b = q } end
end

-- ScriptColorManipulation.ConvertHexToRGB — "0xAARRGGBB" → table.
function Formatting.HexToRgb( s )
	local a = tonumber( string.sub( s, -8, -7 ), 16 )
	return {
		a = a and a / 255,
		r = tonumber( string.sub( s, -6, -5 ), 16 ) / 255,
		g = tonumber( string.sub( s, -4, -3 ), 16 ) / 255,
		b = tonumber( string.sub( s, -2     ), 16 ) / 255,
	}
end

-- ScriptColorManipulation.ConvertRGBToHex — table → "0xAARRGGBB".
function Formatting.RgbToHex( c )
	return string.format( "0x%02x%02x%02x%02x",
		(c.a or 1) * 255, (c.r or 1) * 255, (c.g or 1) * 255, (c.b or 1) * 255 )
end

-- ScriptColorManipulation.GetTableColorInterpolated — pick the colour for v
-- across a sorted `values` array (e.g. {0, 0.5, 1}) with matching `colors`
-- (e.g. {red, yellow, green}). Smoothly blends between stops.
function Formatting.InterpColorTable( values, colors, v )
	if not values or not colors or #values == 0 then return nil end
	if v <= values[ 1 ] then return Formatting.DeepCopy( colors[ 1 ] ) end
	local n = #values
	if v >= values[ n ] then return Formatting.DeepCopy( colors[ n ] ) end
	for i = 1, n - 1 do
		if v >= values[ i ] and v <= values[ i + 1 ] then
			local span = values[ i + 1 ] - values[ i ]
			local t = span == 0 and 0 or (v - values[ i ]) / span
			return Formatting.InterpColor( colors[ i ], colors[ i + 1 ], t )
		end
	end
	return Formatting.DeepCopy( colors[ n ] )
end

-- Unit / avatar wrappers --------------------------------------------

-- ScriptPlatesExtension.unit.GetHealth — returns {value, limit, ratio, percents}.
-- Stock addons get this via the extension script; user addons don't, so we
-- mirror it here under a different name to avoid shadowing.
-- The caster of a buff instance. Client 18.0 keeps casterId in BuffInfo and drops the producer
-- table. On 17.x a stack refresh left the caster out; until 18.0 is seen not to, a missing
-- casterId asks object.GetBuffProducer (a separate, costlier call - only then).
function Formatting.BuffCasterId( info, buffId )
	local caster = info and info.casterId
	if caster ~= nil or buffId == nil then return caster end
	local prod = object.GetBuffProducer( buffId )
	return prod and prod.casterId
end

function Formatting.UnitHealth( id )
	local info = id and object.IsExist( id ) and not object.IsDead( id )
		and object.GetHealthInfo(id) or {}
	local pct = info.valuePercents or 0
	return {
		value    = info.value,
		limit    = info.limit,
		ratio    = (info.value and info.limit and info.limit > 0) and (info.value / info.limit) or (pct / 100),
		percents = pct,
		raw      = info,
	}
end

-- ScriptCommonUtility.GetCompareItemId — given an item, return the equipped
-- item(s) that should be shown as a comparison. Handles dual-wield /
-- two-handed (returns both hands), rings (returns both ring slots) and
-- earrings; everything else returns just the matching dress slot.
-- Return signature: equippedA, equippedB, isDualWieldOrTwoHanded.
function Formatting.CompareItemId( itemId )
	if not (itemId and itemLib.IsItem(itemId)) then return nil end
	local info = itemLib.GetItemInfo(itemId)
	if not (info and info.dressSlot) then return nil end
	if info.dressSlot == DRESS_SLOT_UNDRESSABLE
	or info.dressSlot == DRESS_SLOT_RUNE
	or info.dressSlot == DRESS_SLOT_ARTIFACT then return nil end

	local slotA, slotB = info.dressSlot, nil
	local dualOrTwo   = false
	if info.dressSlot == DRESS_SLOT_TWOHANDED or info.dressSlot == DRESS_SLOT_DUALWIELD then
		slotA, slotB, dualOrTwo = DRESS_SLOT_MAINHAND, DRESS_SLOT_OFFHAND, true
	elseif info.dressSlot == DRESS_SLOT_RING then
		slotA, slotB = DRESS_SLOT_RING1, DRESS_SLOT_RING2
	elseif info.dressSlot == DRESS_SLOT_EARRINGS then
		slotA, slotB = DRESS_SLOT_EARRING2, DRESS_SLOT_EARRING1
	end

	local me  = avatar.GetId()
	local box = info.isRitual and ITEM_CONT_EQUIPMENT_RITUAL or ITEM_CONT_EQUIPMENT
	-- An empty slot answers nil, though the card promises an ObjectId.
	---@type ObjectId?
	local a   = me and unit.GetEquipmentItemId(me, slotA, box)
	---@type ObjectId?
	local b   = me and slotB and unit.GetEquipmentItemId(me, slotB, box)
	-- Strip the item itself if it's already equipped in one of the slots.
	local hit = a == itemId or b == itemId
	if hit or not a then a = nil end
	if hit or not b then b = nil end
	-- Compact: if A is nil but B is set, swap.
	a, b = a or b, a and b or nil
	return a, b, dualOrTwo
end

-- (ScriptPlatesExtension also has unit.IsGroupLeader / IsRaidLeader /
-- avatar.GetTargetsTarget — they rely on `protectedMission.UnitGetUniqueId`
-- which isn't reachable from user addons. For group-leader checks use
-- `group.IsLeader(id)` directly per the reference memory; raid-leader
-- needs a different path entirely.)

-- Not ported from system Lua, intentionally:
--   * GetDurationShortValuedText / GetDurationComplexValuedText /
--     GetMoneyComplexValuedText (ScriptCommonUtility.lua) — they pull
--     localised format strings via `common.GetStateRelatedText` keyed on
--     "DurationDays" / "DurationHours" / "MoneyComplex" etc., which only
--     resolve against the stock addon's StateInfoset. We'd ship empty
--     output. Use fmtRemainingMs + splitTime + splitMoney instead.
--   * CallMessageBox / CallMessageBoxWarning / CallMessageBoxRequest —
--     they dispatch through `protectedCommon.SendEvent('SCRIPT_REQUEST_
--     MESSAGE_BOX', ...)`. The protectedCommon namespace isn't reachable
--     from user addons, and the system message-box listener wouldn't
--     trust events from a regular `common.SendEvent` sender anyway.
--     Use chatSay for confirmations until we find a workable channel.

-- Time / Money ------------------------------------------------------

-- ScriptCommonUtility.SplitTime — break ms into named units.
function Formatting.SplitTime( ms )
	local t = {}
	t.days         = ms / 86400000
	ms = ms - math.floor( t.days ) * 86400000
	t.hours        = ms / 3600000
	ms = ms - math.floor( t.hours ) * 3600000
	t.minutes      = ms / 60000
	ms = ms - math.floor( t.minutes ) * 60000
	t.seconds      = ms / 1000
	t.milliseconds = ms - math.floor( t.seconds ) * 1000
	return t
end

-- ScriptCommonUtility.SplitMoney — break coppers into {gold, silver, copper}.
function Formatting.SplitMoney( coppers )
	local gold   = math.floor( coppers / 10000 )
	local rem    = coppers - gold * 10000
	local silver = math.floor( rem / 100 )
	local copper = rem - silver * 100
	return { gold = gold, silver = silver, copper = copper }
end

--------------------------------------------------------------------------------

-- Table/userdata-aware tostring for debug logs. flat=true keeps tables on
-- one line; brief is a max-recursion depth (nil = unlimited). Simplified
-- port of AddonBase.lua's advtostring — drops TextureId / widget special
-- cases we don't need but keeps the WString / ValuedText / table support.
function Formatting.Advtostring( val, flat, brief )
	local t = type( val )
	if t == "nil" then return "nil" end
	if t == "number" or t == "boolean" or t == "function" then return tostring( val ) end
	if t == "string" then return string.format( "%q", val ) end
	if t == "userdata" then
		local at = apitype and apitype( val ) or "userdata"
		if at == "WString" then
			local s = userMods.FromWString(val)
			return string.format( "WString<%s>", type( s ) == "string" and s or "?" )
		elseif at == "ValuedText" then
			return "ValuedText<...>"
		end
		return tostring( val )
	end
	if t == "table" then
		if brief and brief <= 0 then return tostring( val ) end
		local parts = {}
		local next_brief = brief and (brief - 1) or nil
		-- Stable-ish output for short tables; bail early on huge ones.
		local count = 0
		for k, v in pairs( val ) do
			count = count + 1
			if count > 16 then parts[ #parts + 1 ] = "..."; break end
			local keyStr
			if type( k ) == "string" then keyStr = k
			else                          keyStr = "[" .. Formatting.Advtostring( k, true, 0 ) .. "]" end
			parts[ #parts + 1 ] = keyStr .. "=" .. Formatting.Advtostring( v, flat, next_brief )
		end
		local sep = ", "
		return "{" .. table.concat( parts, sep ) .. "}"
	end
	return tostring( val )
end

function Auras.IsControl( g )
	return g.controls or g.stuns or g.Disarms or g.fears
end

-- cp1251-aware lowercase. Names (userMods.FromWString) and chat/input text
-- arrive as cp1251 bytes and string.lower folds ASCII only: А-Я is 0xC0-0xDF,
-- Ё is 0xA8 (its lowercase 0xB8).
function Formatting.LowerCp1251( s )
	s = string.lower( tostring( s ) )
	-- The client hands some text over in UTF-8 (in game, 2026-10-10: the
	-- search told capitals from small letters). A string that is valid UTF-8
	-- with Cyrillic in it is folded as such: U+0410-042F and U+0401.
	if string.find( s, "[\208\209][\128-\191]" ) then
		local rest = string.gsub( s, "[\194-\223][\128-\191]", "" )
		rest = string.gsub( rest, "[\224-\239][\128-\191][\128-\191]", "" )
		if not string.find( rest, "[\128-\255]" ) then
			return (string.gsub( s, "\208([\129\144-\175])", function( ch )
				local b = string.byte( ch )
				if b == 129 then return "\209\145" end
				if b < 160 then return "\208" .. string.char( b + 32 ) end
				return "\209" .. string.char( b - 32 )
			end ))
		end
	end
	return (string.gsub( s, "[\168\192-\223]", function( ch )
		local b = string.byte( ch )
		return string.char( b == 168 and 184 or b + 32 )
	end ))
end

-- Time left as the few characters a cell has room for: seconds as a bare
-- number, then minutes, hours and days rounded up, with the unit's suffix.
-- units = { m, h, d }.
function Formatting.FormatCooldown( ms, units )
	local s = math.ceil( ms / 1000 )
	if s < 60 then return tostring( s ) end
	if s < 3600 then return math.ceil( s / 60 ) .. units[ 1 ] end
	if s < 86400 then return math.ceil( s / 3600 ) .. units[ 2 ] end
	return math.ceil( s / 86400 ) .. units[ 3 ]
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
function Auras.ParseList( raw )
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
function Auras.ParseRanks( raw )
	local out, n = {}, 0
	_forEachListEntry( raw, function( name, idx )
		if not out[ name ] then out[ name ] = idx; n = n + 1 end
	end )
	return n > 0 and out or nil
end
