-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

function ClassBar.Setting( key )
	return E.Config.ClassSetting( ClassBar.displayClass, key )
end

local function _settingNum( key, default, lo, hi )
	local v = ClassBar.Setting( key )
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
function ClassBar.EffPipW()
	return math.max( 4, math.floor( ClassBar.PIP_W * ClassBar._wScale() + 0.5 ) )
end

function ClassBar.EffPipH()
	return math.max( 4, math.floor( ClassBar.PIP_H * ClassBar._hScale() + 0.5 ) )
end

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
	return ClassBar.CLASS_VARS[ ClassBar.AvatarClassName() ] or {}
end

function ClassBar.NpClassResource()
	-- Preserve the existing combined priest counter on target plates.
	local faith, zeal = ClassBar.resources.PriestFaith, ClassBar.resources.PriestZeal
	if zeal then
		local step = faith and faith.maxValue or 3
		local limit = zeal.maxValue * step
		return math.min( limit, zeal.value * step + (faith and faith.value or 0) ) .. "/" .. limit
	end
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
