-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

local function _settingNum( key, default, lo, hi )
	local v = E.Config.profile and E.Config.profile[ key ]
	if type( v ) ~= "number" then return default end
	if lo and v < lo then v = lo end
	if hi and v > hi then v = hi end
	return v
end
function ClassBar._wScale() return _settingNum( "classBarPipWidth",  ClassBar.PIP_W, 8, 400 ) / ClassBar.PIP_W end
function ClassBar._hScale() return _settingNum( "classBarPipHeight", ClassBar.PIP_H, 6, 200 ) / ClassBar.PIP_H end
function ClassBar._fontSize() return math.floor( _settingNum( "classBarFontSize", 11, 6, 32 ) + 0.5 ) end

-- Text format wstring for ClassBarLine clones (pip-count overlay + barrier
-- damage/time text), built from the current font-size setting. Mirrors the
-- baked ClassBarLine.txt body but with a user-driven fontsize. Applied via
-- widget:SetFormat right after a text clone is created.
function ClassBar.ApplyClassBarFont( w )
	if not (w and w.SetFormat) then return end
	local fmt = '<body alignx="center" shadow="1" fontsize="'
		.. tostring( ClassBar._fontSize() ) .. '"><r name="text"/></body>'
	w:SetFormat(userMods.ToWString( fmt ))
end

-- Effective pip width / height for a variable, with the user scale applied.
-- effPipW takes an optional pre-computed override (the dynamic-class shared
-- width, which is already scaled at its source) and passes it through as-is.
function ClassBar.EffPipW( varName, override )
	if override then return override end
	local base = (varName and ClassBar.VAR_PIP_W[ varName ]) or ClassBar.PIP_W
	return math.max( 4, math.floor( base * ClassBar._wScale() + 0.5 ) )
end
function ClassBar.EffPipH( varName )
	local base = (varName and ClassBar.VAR_PIP_H[ varName ]) or ClassBar.PIP_H
	return math.max( 4, math.floor( base * ClassBar._hScale() + 0.5 ) )
end
-- Last dims applied to the live rows; a mismatch in refreshClassBar forces a
-- rebuild so resized pips / re-sized text actually take effect.
ClassBar._lastWScale, ClassBar._lastHScale, ClassBar._lastFontSize = nil, nil, nil

-- Last outer size pushed to wtClassBar. SetPlacementPlain is already size-
-- guarded, but GetPlacementPlain allocates a fresh table every refresh; cache
-- the applied needW/needH so the steady state (no size change) skips that read
-- entirely. Safe as a file-local: wtClassBar is bound once (Init.lua) and its
-- size is written only in refreshClassBar, so the cache can't drift.
ClassBar._lastNeedW, ClassBar._lastNeedH = nil, nil

-- _classCache is the class string ("PALADIN", …) cached at avatar-create time.
ClassBar._classCache = nil

-- _rows[varName] = { pips = { panel, ... }, maxValue = N }. Recreated when
-- maxValue changes so rebuild is amortised across dozens of value updates.
ClassBar._rows = {}

function ClassBar.AvatarClassName()
	if ClassBar._classCache then return ClassBar._classCache end
	local id = avatar.GetId()
	if not id or not object.IsExist( id ) then return nil end
	local info = unit.GetClass(id)
	if type( info ) == "table" and type( info.className ) == "string" then
		ClassBar._classCache = info.className
		return ClassBar._classCache
	end
	return nil
end

function ClassBar.ClassBarVars()
	local cls = ClassBar.AvatarClassName()
	if E.TestMode.active and E.TestMode.active.class and not (ClassBar.CLASS_VARS[ cls ] and ClassBar.CLASS_VARS[ cls ][ 1 ]) then
		return { "Drive" }
	end
	return cls and ClassBar.CLASS_VARS[ cls ] or {}
end

-- Use the same class mapping and synthetic counters as the class bar.
function ClassBar.NpClassResource()
	for _, name in ipairs( ClassBar.ClassBarVars() ) do
		-- Plate repaints can run without a resource event.
		local info = ClassBar.resources[ name ]
		if info and info.value and info.maxValue and info.maxValue > 0 then
			return info.value .. "/" .. info.maxValue
		end
	end
end

function ClassBar.FadedColor( c )
	return { r = c.r, g = c.g, b = c.b, a = ClassBar.EMPTY_ALPHA }
end

-- Tear down a row's pips so we can rebuild after a maxValue change.
