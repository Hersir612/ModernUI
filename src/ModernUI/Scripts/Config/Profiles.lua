-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Formatting = E.Formatting

--------------------------------------------------------------------------------
--
-- 5 fixed named slots: Default, PVP, Raid, Leveling, Alt — now AceDB profiles
-- inside the "ModernUI_Settings" store. The active profile is AceDB's
-- per-character profileKeys entry; switching no longer hand-snapshots the
-- current table (AceDB keeps every profile's table live in the store).
--
-- The legacy "ModernUI_Profiles" section is read ONCE by
-- migrateLegacySettings() (Defaults.lua) and then left untouched as a
-- rollback safety net. "Saved at" timestamps move into the store's global
-- scope (muiData.global.profileSavedAt).
--
-- The function names/signatures below are unchanged — the Install wizard
-- keeps calling them as before (the settings dialog's Profiles page is
-- AceDBOptions and talks to the store directly). Profile switches
-- re-apply the UI through AceDB's OnProfileChanged callback (Defaults.lua),
-- not through the callers.
--------------------------------------------------------------------------------

Config.PROFILE_NAMES = { "Default", "PVP", "Raid", "Leveling", "Alt" }
Config.PROFILES_SECTION = "ModernUI_Profiles"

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
	if not Config.muiData then return nil end
	Config.muiData.global.profileSavedAt = Config.muiData.global.profileSavedAt or {}
	return Config.muiData.global.profileSavedAt
end

local function stamp( name )
	local t = stamps()
	if t and name then t[ name ] = nowStamp() end
end

function Config.ProfileActive()
	return Config.muiData and Config.muiData:GetCurrentProfile() or "Default"
end

function Config.ProfileSlotEmpty( name )
	if not Config.muiData then return true end
	for _, n in ipairs( Config.muiData:GetProfiles() ) do
		if n == name then return false end
	end
	return true
end

function Config.ProfileSlotSavedAt( name )
	local t = Config.muiData and Config.muiData.global.profileSavedAt
	return t and t[ name ]
end

-- Snapshot current `settings` into named slot (without switching to it).
function Config.ProfileSnapshot( name )
	if not Config.muiData or not Config.profile then return false end
	if name ~= Config.muiData:GetCurrentProfile() then
		local sv = rawget( Config.muiData, "sv" )
		if not sv then return false end
		sv.profiles = sv.profiles or {}
		sv.profiles[ name ] = Formatting.DeepCopy( Config.profile )
	end
	stamp( name )
	Config.SaveSettings( true )
	return true
end

-- Activate named slot. AceDB keeps the outgoing profile's table in the store
-- automatically; OnProfileChanged (Defaults.lua) rebinds `settings` and runs
-- applyAllRefresh.
function Config.ProfileActivate( name )
	if not Config.muiData then return false end
	if Config.muiData:GetCurrentProfile() ~= name then
		Config.muiData:SetProfile( name )
	else
		Config.BuildProfiles.Manual()
	end
	stamp( name )
	Config.SaveSettings( true )
	return true
end

-- Populate the slot before SetProfile fires OnProfileChanged. Observers
-- should see the imported layout on the very first refresh.
function Config.CreateImportedProfile( name, data )
	if not Config.muiData or not Config.ProfileSlotEmpty( name ) then return false end
	local slot = Formatting.DeepCopy( data )
	if slot.moverLayout == nil then slot.moverLayout = Formatting.DeepCopy( Config.profile.moverLayout ) end
	Config.muiData.profiles[ name ] = slot
	return Config.ProfileActivate( name )
end

function Config.ProfileClear( name )
	if not Config.muiData then return end
	if name == Config.muiData:GetCurrentProfile() then
		Config.muiData:ResetProfile() -- can't delete the active profile; reset it
	else
		Config.muiData:DeleteProfile(name, true)
	end
	local t = stamps()
	if t then t[ name ] = nil end
	Config.SaveSettings( true )
end

-- Copy slot src -> dst (overwrite dst's data).
function Config.ProfileCopyFrom( src, dst )
	if not Config.muiData or Config.ProfileSlotEmpty( src ) then return false end
	if dst == Config.muiData:GetCurrentProfile() then
		Config.muiData:CopyProfile( src ) -- fires OnProfileCopied -> rebind + ApplyAll
	else
		local sv = rawget( Config.muiData, "sv" )
		if not (sv and sv.profiles and sv.profiles[ src ]) then return false end
		sv.profiles[ dst ] = Formatting.DeepCopy( sv.profiles[ src ] )
	end
	stamp( dst )
	Config.SaveSettings( true )
	return true
end

-- Reset CURRENT (active) profile's settings to addon defaults.
function Config.ProfileResetActive()
	if not Config.muiData then return end
	Config.muiData:ResetProfile() -- fires OnProfileReset -> rebind + ApplyAll
	-- the version stamp is not part of the AceDB defaults — restore it
	if Config.profile then Config.profile.version = Config.CURRENT_SETTINGS_VERSION end
	stamp( Config.muiData:GetCurrentProfile() )
	Config.SaveSettings( true )
end

-- Hard reset: every profile of every character back to the defaults, this
-- character on "Default". ResetDB re-inits the store in place and fires
-- OnProfileChanged, so onProfileEvent (Defaults.lua) rebinds `settings` and
-- re-applies the UI. The legacy sections are not read again: the store keeps
-- its AceDB layout, which migrateLegacySettings takes as already converted.
function Config.ProfileResetToDefaults()
	if not Config.muiData then return end
	Config.muiData:ResetDB( "Default" )
	Config.muiData.global.migratedMovers = true -- never restore pre-reset DnD keys
	Config.profile = Config.muiData.profile
	Config.profile.version = Config.CURRENT_SETTINGS_VERSION
	Config.SaveSettings( true )
end

-- "Reset all" for a caller that has no modal dialog to confirm in: the
-- first press only arms and says so in chat, a second press within the window
-- resets. Returns true when it did reset.
local RESET_ALL_WINDOW_MS = 5000
local resetAllArmedAt
function Config.ProfileResetAllPress()
	local now = common.GetAbsTimeMs()
	if resetAllArmedAt and now - resetAllArmedAt <= RESET_ALL_WINDOW_MS then
		resetAllArmedAt = nil
		Config.ProfileResetToDefaults()
		if Formatting.ChatSay and L then Formatting.ChatSay( "notice", L.MSG_PROF_RESET_ALL_DONE ) end
		return true
	end
	resetAllArmedAt = now
	if Formatting.ChatSay and L then Formatting.ChatSay( "notice", L.MSG_PROF_RESET_ALL_ARM ) end
	return false
end
