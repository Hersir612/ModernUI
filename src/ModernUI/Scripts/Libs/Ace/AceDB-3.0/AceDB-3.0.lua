--------------------------------------------------------------------------------
-- AceDB-3.0 (Allods port)
--
-- SavedVariables manager: profiles, smart `*`/`**` defaults, module namespaces.
-- One config section per root DB. Save writes immediately. MarkDirty and
-- profile operations coalesce writes on EVENT_SECOND_TIMER or addon state change.
--
-- Scope identity (char/realm/class/...) comes from avatar info, only valid after
-- EVENT_AVATAR_CREATED — create the DB in OnEnable, not OnInitialize. Identity
-- API beyond avatar name is best-effort (open question D2).
--------------------------------------------------------------------------------

local MAJOR, MINOR = "AceDB-3.0", 3
local AceDB = LibStub:NewLibrary(MAJOR, MINOR)
if not AceDB then return end

local CallbackHandler = LibStub("CallbackHandler-1.0")
local AceCore = LibStub("AceCore-3.0")

local type, pairs, next, rawget, rawset, setmetatable, error =
      type, pairs, next, rawget, rawset, setmetatable, error
local tostring = tostring

-- A consumer can reopen a section after changing characters. Keep dirty
-- handles alive through the write, without retaining every old profile tree.
AceDB.db_registry = AceDB.db_registry or {}
local pending = AceDB._pending or {}
AceDB._pending = pending
AceDB.frame_hooked = AceDB.frame_hooked or false

----------------------------------------------------------------- defaults engine
-- Explicit defaults take precedence over ** at any depth. Use the same
-- effective defaults for filling and stripping, independent of pairs order.
local function overlay(base, explicit)
	local result = AceCore.tcopy(base)
	for key, value in pairs(explicit) do
		if type(value) == "table" and type(base[key]) == "table" then
			value = overlay(base[key], value)
		end
		result[key] = value
	end
	return result
end

local function defaultFor(src, key)
	local explicit = src[key]
	local all = src["**"]
	if explicit == nil then
		if src["*"] ~= nil then return src["*"] end
		return all
	end
	if type(explicit) == "table" and type(all) == "table" then
		return overlay(all, explicit)
	end
	return explicit
end

local function copyDefaults(dest, src)
	-- Fill named fields first, then include existing (saved) wildcard children.
	for key, value in pairs(src) do
		if key ~= "*" and key ~= "**" and rawget(dest, key) == nil then
			rawset(dest, key, type(value) == "table" and {} or value)
		end
	end
	for key, value in pairs(dest) do
		if type(value) == "table" and key ~= "*" and key ~= "**" then
			local defaults = defaultFor(src, key)
			if type(defaults) == "table" then copyDefaults(value, defaults) end
		end
	end
	local wildcard = src["*"]
	if wildcard == nil then wildcard = src["**"] end
	if wildcard ~= nil then
		setmetatable(dest, { __index = function(t, key)
			if key == nil then return end
			if type(wildcard) ~= "table" then return wildcard end
			local child = {}
			copyDefaults(child, wildcard)
			rawset(t, key, child)
			return child
		end })
	end
end

local function removeDefaults(db, defaults)
	setmetatable(db, nil)
	for key, value in pairs(db) do
		if key ~= "*" and key ~= "**" then
			local default = defaultFor(defaults, key)
			if type(value) == "table" and type(default) == "table" then
				if removeDefaults(value, default) then db[key] = nil end
			elseif value == default then
				db[key] = nil
			end
		end
	end
	return next(db) == nil
end

----------------------------------------------------------------- scope identity
local SECTIONS = {  -- keyed sections (value = true); global handled separately
	char = true, realm = true, class = true, race = true,
	faction = true, factionrealm = true, locale = true,
}

local function identity()
	-- best-effort; falls back to safe constants when API is unavailable (D2).
	-- IsExist (non-throwing) gates GetId: pre-avatar GetId throws AND C-logs
	-- "GMUIHelper::IMainPlayer not found" (consumers legitimately call New
	-- before OnEnable) — so gate explicitly, never pcall.
	local charKey = "Default"
	local id = avatar.IsExist() and avatar.GetId() or nil
	if id then
		local nm = AceCore.FromWS(object.GetName(id))
		if type(nm) == "string" and nm ~= "" then charKey = nm end
	end
	local localeKey = common.GetLocalization() or "eng"
	-- realm/class/race/faction: not reliably exposed yet -> shared fallbacks (D2)
	return {
		char = charKey,
		realm = "Realm",
		class = "Class",
		race = "Race",
		faction = "Faction",
		factionrealm = "Faction - Realm",
		locale = localeKey,
	}
end

------------------------------------------------------------------- section metatable
-- Only repair structural containers. A saved user field may legitimately be
-- false even when its default is a table.
local function ensureTable(parent, key)
	local value = rawget(parent, key)
	if type(value) ~= "table" then value = {}; rawset(parent, key, value) end
	return value
end

local function getSection(db, section)
	local keys, sv, defaults = rawget(db, "keys"), rawget(db, "sv"), rawget(db, "defaults")
	local rv
	if section == "profile" then
		rv = ensureTable(ensureTable(sv, "profiles"), keys.profile)
	elseif section == "profiles" or section == "global" then
		rv = ensureTable(sv, section)
	elseif SECTIONS[section] then
		rv = ensureTable(ensureTable(sv, section), keys[section])
	else
		return nil
	end
	if section ~= "profiles" and defaults and defaults[section] then copyDefaults(rv, defaults[section]) end
	rawset(db, section, rv)
	return rv
end

local dbmt = { __index = function(t, section) return getSection(t, section) end }

------------------------------------------------------------------- DBObject methods
local DBObjectLib = {}

function DBObjectLib:RegisterDefaults(defaults)
	if defaults and type(defaults) ~= "table" then
		error("Usage: RegisterDefaults(defaults): 'defaults' must be a table.", 2)
	end

	-- strip old defaults from already-materialised sections
	if self.defaults then
		for section in pairs(SECTIONS) do
			if self.defaults[section] and rawget(self, section) then
				removeDefaults(self[section], self.defaults[section])
			end
		end
		if self.defaults.profile and rawget(self, "profile") then
			removeDefaults(self.profile, self.defaults.profile)
		end
		if self.defaults.global and rawget(self, "global") then
			removeDefaults(self.global, self.defaults.global)
		end
	end

	self.defaults = defaults

	-- apply new defaults to already-materialised sections
	if defaults then
		for section in pairs(SECTIONS) do
			if defaults[section] and rawget(self, section) then
				copyDefaults(self[section], defaults[section])
			end
		end
		if defaults.profile and rawget(self, "profile") then
			copyDefaults(self.profile, defaults.profile)
		end
		if defaults.global and rawget(self, "global") then
			copyDefaults(self.global, defaults.global)
		end
	end
end

function DBObjectLib:GetCurrentProfile()
	return self.keys.profile
end

function DBObjectLib:GetProfiles(tbl)
	tbl = tbl or {}
	ensureTable(self.profiles, self.keys.profile)
	local i = 0
	for name in pairs(self.profiles) do
		i = i + 1
		tbl[i] = name
	end
	for j = #tbl, i + 1, -1 do tbl[j] = nil end
	return tbl, i
end

local function cascadeProfile(self, name)
	-- materialise-or-invalidate the profile section and cascade to namespaces
	local defaults = self.defaults and self.defaults.profile
	local old = rawget(self, "profile")
	if old and defaults then removeDefaults(old, defaults) end
	rawset(self, "profile", nil)
	self.keys.profile = name
	if self.children then
		for _, ns in pairs(self.children) do
			cascadeProfile(ns, name)
		end
	end
end

function DBObjectLib:SetProfile(name)
	if type(name) ~= "string" then
		error("Usage: SetProfile(name): 'name' must be a string.", 2)
	end
	if name == self.keys.profile then return end

	if self.callbacks then self.callbacks:Fire("OnProfileShutdown", self) end

	cascadeProfile(self, name)
	-- A profile can be selected and saved before any module reads db.profile.
	ensureTable(self.profiles, name)

	if not self.parent then
		local sv = rawget(self, "sv")
		sv.profileKeys = sv.profileKeys or {}
		sv.profileKeys[self.keys.char] = name
	end

	AceDB._scheduleFlush(self)
	if self.callbacks then self.callbacks:Fire("OnProfileChanged", self, name) end
end

-- Traverse storage, including namespaces whose modules have not loaded yet.
-- Keep materialised destination tables live for modules holding references.
local function updateProfile(sv, db, destName, sourceName, delete)
	local profiles = sv.profiles
	if type(profiles) == "table" then
		if delete then
			profiles[destName] = nil
		else
			local source = sourceName and profiles[sourceName]
			local dest = profiles[destName]
			if type(dest) == "table" or type(source) == "table" then
				dest = ensureTable(profiles, destName)
				AceCore.twipe(dest)
				if type(source) == "table" then
					for k, v in pairs(source) do dest[k] = AceCore.deepcopy(v) end
				end
				local defaults = db and db.defaults and db.defaults.profile
				if defaults and rawget(db, "profile") == dest then copyDefaults(dest, defaults) end
			end
		end
	end
	if type(sv.namespaces) == "table" then
		for key, child in pairs(sv.namespaces) do
			if type(child) == "table" then
				local ns = db and db.children and db.children[key]
				updateProfile(child, ns, destName, sourceName, delete)
			end
		end
	end
end

function DBObjectLib:CopyProfile(name, silent)
	if type(name) ~= "string" then
		error("Usage: CopyProfile(name): 'name' must be a string.", 2)
	end
	if name == self.keys.profile then
		if not silent then error("CopyProfile: cannot copy a profile into itself.", 2) end
		return
	end
	local profiles = self.profiles
	if type(profiles[name]) ~= "table" then
		if not silent then error("CopyProfile: source profile does not exist.", 2) end
		return
	end

	updateProfile(self.sv, self, self.keys.profile, name)
	AceDB._scheduleFlush(self)
	if self.callbacks then self.callbacks:Fire("OnProfileCopied", self, name) end
end

function DBObjectLib:DeleteProfile(name, silent)
	if type(name) ~= "string" then
		error("Usage: DeleteProfile(name): 'name' must be a string.", 2)
	end
	if self.keys.profile == name then
		if not silent then error("DeleteProfile: cannot delete the active profile.", 2) end
		return
	end
	if not self.profiles[name] then
		if not silent then error("DeleteProfile: profile does not exist.", 2) end
		return
	end
	updateProfile(self.sv, self, name, nil, true)
	-- repoint any char keys that referenced it
	local sv = rawget(self, "sv")
	if sv.profileKeys then
		for k, v in pairs(sv.profileKeys) do
			if v == name then sv.profileKeys[k] = nil end
		end
	end
	AceDB._scheduleFlush(self)
	if self.callbacks then self.callbacks:Fire("OnProfileDeleted", self, name) end
end

function DBObjectLib:ResetProfile(noChildren, noCallbacks)
	if noChildren then
		local profile = self.profile
		AceCore.twipe(profile)
		local defaults = self.defaults and self.defaults.profile
		if defaults then copyDefaults(profile, defaults) end
	else
		updateProfile(self.sv, self, self.keys.profile)
	end
	AceDB._scheduleFlush(self)
	if self.callbacks and not noCallbacks then
		self.callbacks:Fire("OnProfileReset", self)
	end
end

function DBObjectLib:ResetDB(defaultProfile)
	local sv = rawget(self, "sv")
	for k in pairs(sv) do sv[k] = nil end
	if defaultProfile == true then defaultProfile = "Default" end
	-- re-init in place
	local newdb = AceDB._initdb(sv, self.defaults, defaultProfile or self.keys.profile, self, rawget(self, "parent"))
	AceDB._scheduleFlush(self)
	if self.callbacks then self.callbacks:Fire("OnDatabaseReset", self) end
	if self.callbacks then self.callbacks:Fire("OnProfileChanged", self, self.keys.profile) end
	return newdb
end

------------------------------------------------------------------- namespaces
function DBObjectLib:RegisterNamespace(name, defaults)
	if type(name) ~= "string" then
		error("Usage: RegisterNamespace(name, defaults): 'name' must be a string.", 2)
	end
	local sv = rawget(self, "sv")
	self.children = self.children or {}
	if self.children[name] then
		error("RegisterNamespace: namespace '" .. name .. "' already exists.", 2)
	end
	local storage = ensureTable(ensureTable(sv, "namespaces"), name)
	local ns = AceDB._initdb(storage, defaults, self.keys.profile, nil, self)
	self.children[name] = ns
	return ns
end

function DBObjectLib:GetNamespace(name, silent)
	if type(name) ~= "string" then
		error("Usage: GetNamespace(name): 'name' must be a string.", 2)
	end
	if not self.children or not self.children[name] then
		if not silent then error("GetNamespace: namespace '" .. tostring(name) .. "' does not exist.", 2) end
		return nil
	end
	return self.children[name]
end

------------------------------------------------------------------- persistence
function DBObjectLib:Save()
	local root = self
	while root.parent do root = root.parent end
	local name = rawget(root, "name")
	if not name then return end
	-- Write the existing section unchanged, including materialised defaults.
	userMods.SetGlobalConfigSection(name, rawget(root, "sv"))
	root._dirty = false
	pending[root] = nil
end

-- Mark dirty; the actual flush runs on EVENT_SECOND_TIMER. It MUST NOT use a
-- frame-driven timer: SetGlobalConfigSection is prohibited inside frame handlers.
-- EVENT_SECOND_TIMER is an event handler (config ops permitted) and coalesces a
-- burst of writes into one flush per second.
function DBObjectLib:MarkDirty()
	AceDB._scheduleFlush(self)
end

function AceDB._scheduleFlush(db)
	local root = db
	while root.parent do root = root.parent end
	root._dirty = true
	pending[root] = true
	AceDB._ensureFlusher()
end

function AceDB._flushPending()
	for db in pairs(pending) do db:Save() end
end

function AceDB._ensureFlusher()
	if AceDB._flusher then return end
	AceDB._flusher = true
	common.RegisterEventHandler(AceDB._flushPending, "EVENT_SECOND_TIMER")
end

------------------------------------------------------------------- constructor core
local function bindMethods(db)
	setmetatable(db, dbmt)
	for name, fn in pairs(DBObjectLib) do rawset(db, name, fn) end
end

function AceDB._initdb(sv, defaults, defaultProfile, olddb, parent)
	local keys
	if parent then
		keys = AceCore.tcopy(parent.keys)
		keys.profile = parent.keys.profile
	else
		keys = identity()
		local profileKey = ensureTable(sv, "profileKeys")[keys.char]
		if type(profileKey) ~= "string" then profileKey = defaultProfile or keys.char end
		sv.profileKeys[keys.char] = profileKey
		keys.profile = profileKey
	end

	local db = olddb or {}

	-- clear any stale materialised sections (ResetDB path)
	for section in pairs(SECTIONS) do rawset(db, section, nil) end
	rawset(db, "profile", nil)
	rawset(db, "global", nil)
	rawset(db, "profiles", nil)

	rawset(db, "sv", sv)
	rawset(db, "keys", keys)
	rawset(db, "defaults", nil)
	rawset(db, "parent", parent)

	bindMethods(db)

	-- callbacks (root only; namespaces inherit via cascade)
	if not parent and not rawget(db, "callbacks") then
		rawset(db, "callbacks", CallbackHandler:New(db))
	end

	if defaults then db:RegisterDefaults(defaults) end
	-- ResetDB replaces the storage tree. Preserve consumers' namespace
	-- handles, but detach all cached sections before firing root callbacks.
	if olddb and db.children then
		sv.namespaces = {}
		for name, child in pairs(db.children) do
			local storage = {}
			sv.namespaces[name] = storage
			AceDB._initdb(storage, child.defaults, keys.profile, child, db)
		end
	end
	return db
end

-- AceDB:New(name, defaults, defaultProfile)
function AceDB:New(name, defaults, defaultProfile)
	if type(name) ~= "string" then
		error("Usage: AceDB:New(name[, defaults[, defaultProfile]]): 'name' must be a string.", 2)
	end
	if type(defaultProfile) == "boolean" then
		defaultProfile = defaultProfile and "Default" or nil
	end

	local sv = userMods.GetGlobalConfigSection(name)
	if type(sv) ~= "table" then sv = {} end

	local db = AceDB._initdb(sv, defaults, defaultProfile)
	rawset(db, "name", name)

	AceDB.db_registry[db] = true
	AceDB._ensureFinalizer()
	return db
end

-- flush all DBs on addon unload (EVENT_ADDON_LOAD_STATE_CHANGED finalize)
function AceDB._ensureFinalizer()
	if AceDB._finalizer then return end
	AceDB._finalizer = true
	common.RegisterEventHandler(AceDB._flushPending, "EVENT_ADDON_LOAD_STATE_CHANGED")
end

-- Upgrade existing handles in place without touching their data or callbacks.
local function upgrade(db)
	bindMethods(db)
	if db.children then
		for _, child in pairs(db.children) do upgrade(child) end
	end
end
for db in pairs(AceDB.db_registry) do
	upgrade(db)
	if rawget(db, "_dirty") then pending[db] = true end
end
setmetatable(AceDB.db_registry, { __mode = "k" })

return AceDB
