-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Profiles (ElvUI-style) — on AceDB profiles (Phase C, §5)
--
-- 5 fixed named slots: Default, PVP, Raid, Leveling, Alt — now AceDB profiles
-- inside the "ModernUI_Settings" store. The active profile is AceDB's
-- per-character profileKeys entry; switching no longer hand-snapshots the
-- current table (AceDB keeps every profile's table live in the store).
--
-- The legacy "ModernUI_Profiles" section is read ONCE by
-- migrateLegacySettings() (Settings.lua) and then left untouched as a
-- rollback safety net. "Saved at" timestamps move into the store's global
-- scope (muiData.global.profileSavedAt).
--
-- The function names/signatures below are unchanged — the Install wizard
-- keeps calling them as before (the settings dialog's Profiles page is
-- AceDBOptions and talks to the store directly). Profile switches
-- re-apply the UI through AceDB's OnProfileChanged callback (Settings.lua),
-- not through the callers.
--------------------------------------------------------------------------------

Global( "PROFILE_NAMES",     { "Default", "PVP", "Raid", "Leveling", "Alt" } )
Global( "PROFILES_SECTION",  "ModernUI_Profiles" )

local function nowStamp()
	-- The Allods Lua sandbox has no `os` library — reading `os.date` raises
	-- "undeclared global variable: os". Use the engine clock instead:
	-- mission.GetGlobalDateTime() returns a LuaFullDateTime (server time in
	-- the client's timezone) with y/m/d/h/min fields.
	local dt = mission.GetGlobalDateTime()
	if type( dt ) == "table" and dt.y then
		return string.format( "%04d-%02d-%02d %02d:%02d",
			dt.y, dt.m or 1, dt.d or 1, dt.h or 0, dt.min or 0 )
	end
	return "saved"
end

local function stamps()
	if not muiData then return nil end
	muiData.global.profileSavedAt = muiData.global.profileSavedAt or {}
	return muiData.global.profileSavedAt
end

local function stamp( name )
	local t = stamps()
	if t and name then t[ name ] = nowStamp() end
end

function profileActive()
	return muiData and muiData:GetCurrentProfile() or "Default"
end

function profileSlotEmpty( name )
	if not muiData then return true end
	for _, n in ipairs( muiData:GetProfiles() ) do
		if n == name then return false end
	end
	return true
end

function profileSlotSavedAt( name )
	local t = muiData and muiData.global.profileSavedAt
	return t and t[ name ]
end

-- Snapshot current `settings` into named slot (without switching to it).
function profileSnapshot( name )
	if not muiData or not settings then return false end
	if name ~= muiData:GetCurrentProfile() then
		local sv = rawget( muiData, "sv" )
		if not sv then return false end
		sv.profiles = sv.profiles or {}
		sv.profiles[ name ] = deepCopy( settings )
	end
	stamp( name )
	saveSettings( true )
	return true
end

-- Activate named slot. AceDB keeps the outgoing profile's table in the store
-- automatically; OnProfileChanged (Settings.lua) rebinds `settings` and runs
-- applyAllRefresh.
function profileActivate( name )
	if not muiData then return false end
	if muiData:GetCurrentProfile() ~= name then
		muiData:SetProfile( name )
	end
	stamp( name )
	saveSettings( true )
	return true
end

function profileClear( name )
	if not muiData then return end
	if name == muiData:GetCurrentProfile() then
		muiData:ResetProfile() -- can't delete the active profile; reset it
	else
		muiData:DeleteProfile(name, true)
	end
	local t = stamps()
	if t then t[ name ] = nil end
	saveSettings( true )
end

-- Copy slot src -> dst (overwrite dst's data).
function profileCopyFrom( src, dst )
	if not muiData or profileSlotEmpty( src ) then return false end
	if dst == muiData:GetCurrentProfile() then
		muiData:CopyProfile( src ) -- fires OnProfileCopied -> rebind + ApplyAll
	else
		local sv = rawget( muiData, "sv" )
		if not (sv and sv.profiles and sv.profiles[ src ]) then return false end
		sv.profiles[ dst ] = deepCopy( sv.profiles[ src ] )
	end
	stamp( dst )
	saveSettings( true )
	return true
end

-- Reset CURRENT (active) profile's settings to addon defaults.
function profileResetActive()
	if not muiData then return end
	muiData:ResetProfile() -- fires OnProfileReset -> rebind + ApplyAll
	-- the version stamp is not part of the AceDB defaults — restore it
	if settings then settings.version = CURRENT_SETTINGS_VERSION end
	stamp( muiData:GetCurrentProfile() )
	saveSettings( true )
end

-- Hard reset: every profile of every character back to the defaults, this
-- character on "Default". ResetDB re-inits the store in place and fires
-- OnProfileChanged, so onProfileEvent (Settings.lua) rebinds `settings` and
-- re-applies the UI. The legacy sections are not read again: the store keeps
-- its AceDB layout, which migrateLegacySettings takes as already converted.
function profileResetToDefaults()
	if not muiData then return end
	muiData:ResetDB( "Default" )
	settings = muiData.profile
	settings.version = CURRENT_SETTINGS_VERSION
	saveSettings( true )
end

-- "Reset all" for a caller that has no modal dialog to confirm in: the
-- first press only arms and says so in chat, a second press within the window
-- resets. Returns true when it did reset.
local RESET_ALL_WINDOW_MS = 5000
local resetAllArmedAt
function profileResetAllPress()
	local now = common.GetAbsTimeMs()
	if resetAllArmedAt and now - resetAllArmedAt <= RESET_ALL_WINDOW_MS then
		resetAllArmedAt = nil
		profileResetToDefaults()
		if chatSay and L then chatSay( "notice", L.MSG_PROF_RESET_ALL_DONE ) end
		return true
	end
	resetAllArmedAt = now
	if chatSay and L then chatSay( "notice", L.MSG_PROF_RESET_ALL_ARM ) end
	return false
end
