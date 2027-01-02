-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Builds = { count = 0 }
Config.BuildProfiles = Builds

-- A new avatar ID may just be a zone transfer. Only the shard and character
-- identify a new session here. Never persist an object ID or a pending switch.
local shard, character, boundId, rawName
local pending, manualBeforeReady, applying
local waiting

-- FromWString follows the client encoding. Keep the two identity keys in
-- UTF-8 across package changes, including in the emulator's JSON store.
-- The Windows-1251 range 0x80..0xBF precedes the contiguous Russian alphabet.
local cp1251Extra = {
	0x402, 0x403, 0x201A, 0x453, 0x201E, 0x2026, 0x2020, 0x2021,
	0x20AC, 0x2030, 0x409, 0x2039, 0x40A, 0x40C, 0x40B, 0x40F,
	0x452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
	0xFFFD, 0x2122, 0x459, 0x203A, 0x45A, 0x45C, 0x45B, 0x45F,
	0xA0, 0x40E, 0x45E, 0x408, 0xA4, 0x490, 0xA6, 0xA7,
	0x401, 0xA9, 0x404, 0xAB, 0xAC, 0xAD, 0xAE, 0x407,
	0xB0, 0xB1, 0x406, 0x456, 0x491, 0xB5, 0xB6, 0xB7,
	0x451, 0x2116, 0x454, 0xBB, 0x458, 0x405, 0x455, 0x457,
}

local function convertByte( ch )
	local b = ch:byte()
	local cp = cp1251Extra[b - 127] or (0x410 + b - 192)
	if cp < 2048 then return string.char( 192 + math.floor( cp / 64 ), 128 + cp % 64 ) end
	return string.char( 224 + math.floor( cp / 4096 ), 128 + math.floor( cp / 64 ) % 64, 128 + cp % 64 )
end

local function identityKey( value )
	if not value:find( "[\128-\255]" ) then return value end
	local rest = value:gsub( "[\194-\223][\128-\191]", "" )
		:gsub( "[\224-\239][\128-\191][\128-\191]", "" )
		:gsub( "[\240-\244][\128-\191][\128-\191][\128-\191]", "" )
	if not rest:find( "[\128-\255]" ) then return value end
	return (value:gsub( "[\128-\255]", convertByte ))
end

function Builds.Reset()
	shard, character, boundId, rawName = nil, nil, nil, nil
	waiting = nil
	Builds.count, Builds.active = 0, nil
	pending, manualBeforeReady, applying = false, false, false
end

local function settings()
	if not boundId then return end
	local all = Config.muiData.global.buildProfiles
	local server = all and all[shard]
	return server and server[character]
end

function Builds.Ready()
	return boundId ~= nil
end

function Builds.Enabled()
	local entry = settings()
	return entry ~= nil and entry.enabled == true
end

function Builds.Assigned( index )
	local entry = settings()
	return entry and entry.profiles and entry.profiles[tostring( index )]
end

function Builds.OnProfileDeleted( _, db, name )
	for _, server in pairs( db.global.buildProfiles or {} ) do
		for _, entry in pairs( server ) do
			for index, profile in pairs( entry.profiles or {} ) do
				if profile == name then entry.profiles[index] = nil end
			end
		end
	end
end

function Builds.IsEditing()
	return E.Libs.ACD.OpenFrames.ModernUI or Config.pendingRef or Config.IsInstallWizardOpen()
		or Config.IsProfileShareOpen() or Config.IsAuraListEditorOpen() or E.Nameplates.editor
		or E.Fixators.IsEditing()
end

local function readActive( count )
	local index = avatar.GetActiveBuild()
	if index and index >= 0 and index < count then return index + 1 end
end

function Builds.HasEarlyChoice( id, name )
	return waiting and waiting.manual and waiting.id == id and (not waiting.name or waiting.name == name)
end

-- A successful explicit choice supersedes any switch waiting for the UI.
-- Sample again in case the talent event has not arrived yet.
function Builds.Manual()
	if applying then return end
	if not boundId then
		if waiting and avatar.IsExist() and avatar.GetId() == waiting.id then
			waiting.manual = true
			waiting.active = readActive( avatar.GetBuildsUnlockedCount() or 0 )
		end
		return
	end
	if not Builds.Enabled() or Config.muiData.keys.char ~= rawName then return end
	local active = avatar.IsExist() and readActive( Builds.count )
	manualBeforeReady = not active
	pending = false
	if active and active ~= Builds.active then
		Builds.active = active
		Config.UpdateBuildOptions( false )
	end
end

function Builds.Check()
	if applying or not boundId or not avatar.IsExist() or avatar.GetId() ~= boundId then return end
	local count = avatar.GetBuildsUnlockedCount()
	if not count then return end
	local active = readActive( count )
	local changed = active and active ~= Builds.active
	local resized = count ~= Builds.count
	Builds.count = count
	if active then
		Builds.active = active
		if manualBeforeReady then
			manualBeforeReady = false
		elseif changed then
			pending = Builds.Enabled()
		end
	end
	if resized or changed then Config.UpdateBuildOptions( resized ) end
	if not active or not pending or not Builds.Enabled() or Builds.IsEditing() then return end

	-- Consume the transition even for an unassigned build. Do not retry on
	-- unrelated talent edits or create a missing profile via SetProfile.
	pending = false
	local target = Builds.Assigned( active )
	if not target or target == Config.ProfileActive() or Config.ProfileSlotEmpty( target ) then return end
	applying = true
	Config.ProfileActivate( target )
	applying = false
end

function Builds.Bind( id, name, deferred )
	boundId = nil
	if not id then waiting = nil; return end
	if name == "" then name = nil end
	if waiting and (id ~= waiting.id or (name and waiting.name and name ~= waiting.name)) then waiting = nil end
	local value = not deferred and name and unit.GetPlayerShardName( id )
	local server = value and userMods.FromWString( value )
	if not server or server == "" then
		waiting = waiting or { id = id }
		if name then waiting.name = name end
		return
	end
	local choice = waiting
	waiting = nil
	local key = identityKey( name )
	server = identityKey( server )
	if server ~= shard or key ~= character then
		Builds.Reset()
		shard, character = server, key
	end
	boundId, rawName = id, name
	-- The first readable build is not a transition. A different build
	-- observed since the explicit choice really is one.
	if choice and choice.manual then
		Builds.active = choice.active
		manualBeforeReady, pending = not choice.active, false
	end
	Builds.Check()
end

function Builds.Tick()
	if not boundId then
		Config.BindCharacter()
	elseif Builds.Enabled() then
		Builds.Check()
	end
end

function Builds.SetEnabled( enabled )
	if not boundId or enabled == Builds.Enabled() then return end
	local global = Config.muiData.global
	global.buildProfiles = global.buildProfiles or {}
	local all = global.buildProfiles
	all[shard] = all[shard] or {}
	local server = all[shard]
	server[character] = server[character] or { profiles = {} }
	server[character].enabled = enabled
	pending, manualBeforeReady = enabled, false
	Config.SaveSettings( true )
	if enabled then Builds.Check() end
end

function Builds.Assign( index, name )
	local entry = settings()
	if not entry or not entry.enabled or index < 1 or index > Builds.count then return end
	if name == "" then name = nil end
	if name == Builds.Assigned( index ) or (name and Config.ProfileSlotEmpty( name )) then return end
	-- Decimal keys also round-trip sparse assignments through JSON configs.
	entry.profiles = entry.profiles or {}
	entry.profiles[tostring( index )] = name
	Config.SaveSettings( true )
	if index == Builds.active then pending, manualBeforeReady = true, false end
	Builds.Check()
end
