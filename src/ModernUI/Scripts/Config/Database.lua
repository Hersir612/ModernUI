-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config

-- AceDB can strip fields equal to defaults. A missing version would rerun
-- migrations with one-time resets, so always store it explicitly.
local ACE_DEFAULTS
local function aceDefaults()
	if not ACE_DEFAULTS then
		local p = E.Formatting.DeepCopy( Config.schema.defaults )
		p.version = nil
		ACE_DEFAULTS = { profile = p }
	end
	return ACE_DEFAULTS
end

-- Convert pre-AceDB storage into the AceDB section layout. Idempotent: an
-- already-converted section only gets pending per-profile migrations.
-- Returns the legacy active-profile name on first conversion (nil otherwise).
function Config.MigrateLegacySettings()
	local raw = userMods.GetGlobalConfigSection(Config.SETTINGS_SECTION)

	if type( raw ) == "table" and type( raw.profiles ) == "table" then
		-- already AceDB-shaped: run pending version migrations per profile
		local changed = false
		for _, prof in pairs( raw.profiles ) do
			if type( prof ) == "table" and type( prof.version ) == "number"
			and prof.version < Config.CURRENT_SETTINGS_VERSION then
				Config.MigrateSettings( prof )
				prof.version = Config.CURRENT_SETTINGS_VERSION
				changed = true
			end
		end
		if changed then
			userMods.SetGlobalConfigSection(Config.SETTINGS_SECTION, raw)
		end
		return nil
	end

	if type( raw ) ~= "table" or raw.version == nil then
		return nil -- fresh install: AceDB creates the defaults itself
	end

	-- Legacy flat section: fold it + the old profile slots into AceDB layout.
	local legacy = userMods.GetGlobalConfigSection(Config.PROFILES_SECTION)
	local active = type( legacy ) == "table" and legacy.active or "Default"
	if type( active ) ~= "string" or active == "" then active = "Default" end

	local profiles = {}
	if type( legacy ) == "table" and type( legacy.slots ) == "table" then
		for name, slot in pairs( legacy.slots ) do
			if type( slot ) == "table" then
				Config.MigrateSettings( slot )
				-- only stamp UP: data written by a NEWER addon keeps its marker,
				-- else a later upgrade re-runs migrations on new-shaped data
				if ( slot.version or 0 ) < Config.CURRENT_SETTINGS_VERSION then
					slot.version = Config.CURRENT_SETTINGS_VERSION
				end
				profiles[ name ] = slot
			end
		end
	end
	-- the live flat section is the freshest copy of the ACTIVE profile
	Config.MigrateSettings( raw )
	if ( raw.version or 0 ) < Config.CURRENT_SETTINGS_VERSION then
		raw.version = Config.CURRENT_SETTINGS_VERSION
	end
	profiles[ active ] = raw

	userMods.SetGlobalConfigSection(Config.SETTINGS_SECTION, {
		profiles = profiles,
		profileKeys = {}, -- this character adopts `active` right after AceDB:New
	})
	return active
end

-- profile-lifecycle listener: rebind `settings`, re-apply the whole UI
local profileListener = {}
local bindingCharacter, provisional
local function onProfileEvent( event )
	if event == "OnProfileChanged" and not bindingCharacter then
		Config.BuildProfiles.Manual()
		-- AceDB writes a selection to its current key before this callback.
		-- Do not let an early choice change the fallback for other characters.
		local db = Config.muiData
		if provisional and db.sv.profileKeys == provisional.keys and db.keys.char == provisional.key then
			local prior = provisional.profile
			provisional.keys[provisional.key] = db.profiles[prior] and prior or nil
		end
	end
	if E.Fixators.BeforeProfileChange then E.Fixators.BeforeProfileChange() end
	Config.NpClearUndo()
	if Config.muiData then Config.profile = Config.muiData.profile end
	if Config.profile and type( Config.profile.version ) ~= "number" then
		Config.profile.version = Config.CURRENT_SETTINGS_VERSION
	end
	if E.Stock.ApplyStockAddons then E.Stock.ApplyStockAddons() end
	if Config.ApplyAllRefresh then Config.ApplyAllRefresh() end
	if E.Fixators.RestoreProfile then E.Fixators.RestoreProfile() end
end

function Config.ReplaceActiveProfile( data )
	Config.BuildProfiles.Manual()
	-- Older exports never contained the live drag coordinates.
	if data.moverLayout == nil then data.moverLayout = Config.profile.moverLayout end
	-- Keep the active profile table and restore fields omitted by older exports.
	for key in pairs( Config.profile ) do Config.profile[ key ] = nil end
	for key, value in pairs( data ) do Config.profile[ key ] = E.Formatting.DeepCopy( value ) end
	if Config.muiData then Config.muiData:RegisterDefaults( aceDefaults() ) end
	Config.SaveSettings( true )
	onProfileEvent()
end

function Config:UnbindProfile()
	provisional = nil
	Config.BuildProfiles.Reset()
	if self.muiData then self.muiData.UnregisterAllCallbacks( profileListener ) end
end

function Config.LoadSettings()
	Config:UnbindProfile()
	local legacyActive = Config.MigrateLegacySettings()

	Config.muiData = LibStub( "AceDB-3.0" ):New( Config.SETTINGS_SECTION, aceDefaults(), true )

	if legacyActive and Config.muiData:GetCurrentProfile() ~= legacyActive then
		Config.muiData:SetProfile( legacyActive ) -- callbacks not registered yet: no premature ApplyAll
	end

	Config.muiData.RegisterCallback( profileListener, "OnProfileChanged", onProfileEvent )
	Config.muiData.RegisterCallback( profileListener, "OnProfileCopied",  onProfileEvent )
	Config.muiData.RegisterCallback( profileListener, "OnProfileReset",   onProfileEvent )
	Config.muiData.RegisterCallback( profileListener, "OnProfileDeleted", Config.BuildProfiles.OnProfileDeleted )

	local s = Config.muiData.profile
	-- stamp the version for the migration chain (kept out of the defaults —
	-- see the header note); fresh profiles get it here, migrated ones have it.
	if type( s.version ) ~= "number" then
		s.version = Config.CURRENT_SETTINGS_VERSION
	end
	return s
end

-- The form may bind before AceDB can identify the character. Keep the
-- initial profile until the first avatar exists, then bind the saved choice.
function Config.BindCharacter()
	local db = Config.muiData
	if not db or not avatar.IsExist() then return end
	local id = avatar.GetId()
	local value = id and object.GetName( id )
	local name = value and userMods.FromWString( value )
	local builds, keys = Config.BuildProfiles, db.sv.profileKeys
	local manual = builds.HasEarlyChoice( id, name )
	-- While the identity is pending the user can already edit the UI.
	-- Retry on the next second instead of closing an editor via SetProfile.
	if not name or name == "" or (db.keys.char ~= name and not manual and builds.IsEditing()) then
		provisional = provisional or { keys = keys, key = db.keys.char, profile = keys[db.keys.char] }
		builds.Bind( id, name, true )
		return id
	end
	provisional = nil
	local selected
	if db.keys.char ~= name or (manual and keys[name] ~= db:GetCurrentProfile()) then
		selected = manual and db:GetCurrentProfile() or keys[name] or keys.Default or "Default"
		db.keys.char = name
		keys[name] = selected
		bindingCharacter = true
		db:SetProfile( selected )
		bindingCharacter = false
	end
	builds.Bind( id, name )
	-- A build switch has already flushed the new character key.
	if selected and selected == db:GetCurrentProfile() then Config.SaveSettings( true ) end
	return id
end

function Config.SaveSettings( immediate )
	if not Config.muiData then return end
	if immediate then Config.muiData:Save() else Config.muiData:MarkDirty() end
end
