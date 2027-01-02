-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local DataBars = E.DataBars

--------------------------------------------------------------------------------
-- ModernUI :: DataTexts — lean port of the ElvUI DataTexts panel: one strip,
-- three configurable slots joined into a single BarText line. Sources are
-- deliberately cheap reads (each result is cached and re-rendered only when
-- the composed string changes); the strip refreshes at most twice a second.
--------------------------------------------------------------------------------

local REFRESH_MS = 500
local _lastMs, _lastTxt = 0, nil

local function srcNone() return "" end

local function srcFps()
	local d = common.GetFPSData()
	local v = d and d.instant
	return v and string.format( "FPS:%d", math.floor( v + 0.5 ) ) or ""
end

local function srcTime()
	-- mission.GetGlobalDateTimeMs does NOT exist on the live client (it was in
	-- the corpus this file was written against and vanished in the HF rebuild);
	-- calling it threw from inside OnFrame and killed everything after the
	-- minimap tick. GetGlobalDateTime returns LuaFullDateTime (server time in
	-- the client's timezone) with ready h/min/s fields.
	local dt = mission.GetGlobalDateTime()
	if type( dt ) ~= "table" then return "" end
	return string.format( "%02d:%02d:%02d", dt.h or 0, dt.min or 0, dt.s or 0 )
end

local function srcCoords()
	local p = avatar.GetPos()
	if type( p ) ~= "table" then return "" end
	return string.format( "%d, %d", math.floor( p.posX or 0 ), math.floor( p.posY or 0 ) )
end

local function srcExp()
	local x = avatar.GetExperience()
	if type( x ) ~= "table" then return "" end
	local base = x.currentLevelExp or 0
	local span = (x.nextLevelExp or 0) - base
	if DataBars.AtExperienceCap( span ) then return (L.DT_EXP_MAX or "XP: max") end
	local frac = ((x.currentExp or 0) - base) / span
	if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
	return string.format( "%s %d%%", L.DT_EXP or "XP:", math.floor( frac * 100 + 0.5 ) )
end

local function srcSpark()
	if type( soulProgressLib ) ~= "table" then return "" end
	local v = soulProgressLib.GetCurrentExperience()
	if type( v ) ~= "number" then return "" end
	local lvl = soulProgressLib.GetSoulLevelForExperience(v)
	if type( lvl ) ~= "number" then return "" end
	local base = soulProgressLib.GetExperienceBySoulLevel(lvl) or 0
	local nxt  = soulProgressLib.GetExperienceBySoulLevel(lvl + 1)
	if type( nxt ) ~= "number" or nxt <= base then return (L.DT_SPARK_MAX or "Spark: max") end
	local frac = (v - base) / (nxt - base)
	if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
	return string.format( "%s %d%%", L.DT_SPARK or "Spark:", math.floor( frac * 100 + 0.5 ) )
end

local DATA_TEXT_SOURCES = {
	none = srcNone, fps = srcFps, time = srcTime,
	coords = srcCoords, exp = srcExp, spark = srcSpark,
}

-- Slot setting names + the parts buffer live outside composed(): it runs twice a
-- second and used to allocate two tables per call — the parts list and the
-- literal { slot1, slot2, slot3 } array it iterated over.
local _SLOT_SETTINGS = { "dataTextSlot1", "dataTextSlot2", "dataTextSlot3" }
local _parts = {}

local function composed()
	local n = 0
	for i = 1, #_SLOT_SETTINGS do
		local fn = DATA_TEXT_SOURCES[ Config.profile[ _SLOT_SETTINGS[ i ] ] or "none" ]
		local s = fn and fn() or ""
		if s ~= "" then n = n + 1; _parts[ n ] = s end
	end
	return table.concat( _parts, "  |  ", 1, n )
end

function DataBars.RefreshDataTexts( nowMs )
	if not (Config.profile and DataBars.wtDataTexts) then return end
	if E.Visibility.uiHidden or not Config.profile.showDataTexts then
		if _lastTxt ~= false then
			_lastTxt = false
			DataBars.wtDataTexts:Show(false)
		end
		return
	end
	nowMs = nowMs or common.GetAbsTimeMs() or 0
	if (nowMs - _lastMs) < REFRESH_MS then return end
	_lastMs = nowMs
	local txt = composed()
	if txt == _lastTxt then return end
	_lastTxt = txt
	DataBars.wtDataTexts:Show(true)
	if DataBars.wtDataTextsText then
		DataBars.wtDataTextsText:SetVal("text", userMods.ToWString( txt ))
	end
end

-- Avatar (re)created: drop caches so the first tick repaints.
function DataBars.InitDataTexts()
	_lastMs, _lastTxt = 0, nil
	DataBars.RefreshDataTexts()
end
