-- SPDX-License-Identifier: GPL-3.0-or-later
local ok = ...
local c, builds, frames = E.Config, E.Config.BuildProfiles, E.Libs.ACD.OpenFrames
local section, apply, save = c.SETTINGS_SECTION, c.ApplyAllRefresh, userMods.SetGlobalConfigSection
local getShard, getName, getId = unit.GetPlayerShardName, object.GetName, avatar.GetId
local getActive, getCount = avatar.GetActiveBuild, avatar.GetBuildsUnlockedCount
local id, name, shard = 42, "First", "One"
local active, count, reads, writes, applies = 0, 3, 0, 0, 0

avatar.GetId = function() return id end
unit.GetPlayerShardName = function(player) assert(player == id); return {ws=shard} end
object.GetName = function() return {ws=name} end
avatar.GetActiveBuild = function() reads = reads + 1; return active end
avatar.GetBuildsUnlockedCount = function() reads = reads + 1; return count end
userMods.SetGlobalConfigSection = function(...)
	writes = writes + 1
	return save(...)
end
c.ApplyAllRefresh = function()
	applies = applies + 1
	FIRE("EVENT_TALENTS_CHANGED")
end
local send = common.SendUserModsEvent
common.SendUserModsEvent = function() end
c:Register()
common.SendUserModsEvent = send
local function login()
	c.profile = c.LoadSettings()
	c.BindCharacter()
end
local function switch(index)
	active = index - 1
	FIRE("EVENT_TALENTS_CHANGED")
end
local function expect(profile, reason)
	ok(c.ProfileActive() == profile and c.profile == c.muiData.profile, reason .. " (" .. c.ProfileActive() .. ")")
end

c.SETTINGS_SECTION = "MUI_T_Builds"
login()
ok(not builds.Enabled() and not c.muiData.global.buildProfiles, "fresh install has no build settings")
__store[c.SETTINGS_SECTION] = {
	profileKeys={ First="Manual" }, global={ migratedMovers=true },
	profiles={ Manual={ version=78, barWidth=245 }, PvE={ version=78 }, PvP={ version=78 }, Heal={ version=78 } },
}
login()
local db = c.muiData
ok(not builds.Enabled() and not db.global.buildProfiles and c.profile.barWidth == 245
	and c.profile.version == 80 and c.ProfileActive() == "Manual" and db.global.migratedMovers, "3.23 upgrade preserves settings and opt-out")
local args = c.BuildOptionsFromContent().args.profiles.args
ok(args.build1.disabled() and args.build3.get() == "" and not args.build4
	and args.build1.values()[""] == L.BUILD_NONE, "one disabled control per unlocked build")
reads, writes = 0, 0
args.build1.set(nil, "PvE")
builds.Tick()
builds.Tick()
ok(reads == 0 and writes == 0 and not db.global.buildProfiles, "no polling, saves or edits while disabled")

frames.ModernUI = {}
args.buildEnabled.set(nil, true)
args.build1.set(nil, "PvE")
args.build2.set(nil, "PvP")
args.build3.set(nil, "Heal")
expect("Manual", "opt-in waits for settings to close")
frames.ModernUI = nil
builds.Tick()
expect("PvE", "active assignment applied")
writes, applies = 0, 0
switch(2)
expect("PvP", "second build")
switch(3)
expect("Heal", "third build")
switch(1)
expect("PvE", "return to first build")
ok(applies == 3 and writes == 3, "one refresh and save per switch even on recursive talent events")
args.build2.set(nil, "PvE")
writes, applies = 0, 0
switch(2)
switch(2)
builds.Tick()
ok(writes == 0 and applies == 0, "shared profile and repeated events have no cost")
args.build2.set(nil, "")
switch(3)
switch(2)
expect("Heal", "unassigned build preserves profile")
args.build2.set(nil, "PvP")
expect("PvP", "editing the current build applies it")
c.ProfileActivate("Manual")
switch(2)
builds.Tick()
id = 84
FIRE("EVENT_AVATAR_CREATED", {id=id})
expect("Manual", "redistribution, viewing talents and zone transfer preserve manual choice")
active = nil
FIRE("EVENT_TALENTS_CHANGED")
builds.Tick()
expect("Manual", "missing active build does not lose the last confirmed index")
active = 1
builds.Tick()
expect("Manual", "recovered build is still unchanged")
active = 2
builds.Tick()
expect("Heal", "timer catches a missed change")
switch(3)
active = 0
builds.Tick()
expect("PvE", "timer catches data arriving after the event")

frames.ModernUI = {}
applies = 0
switch(2)
switch(1)
switch(3)
ok(applies == 0, "never apply an intermediate profile while editing")
frames.ModernUI = nil
builds.Tick()
ok(applies == 1 and c.ProfileActive() == "Heal", "only the latest assignment is applied")
frames.ModernUI = {}
switch(2)
args.choose.set(nil, "Manual")
frames.ModernUI = nil
builds.Tick()
expect("Manual", "explicit AceDB selection wins over a pending switch")
frames.ModernUI = {}
switch(1)
args.choose.set(nil, "Manual")
frames.ModernUI = nil
builds.Tick()
expect("Manual", "reselecting the current profile also cancels a pending switch")
frames.ModernUI = {}
switch(3)
ok(c.CreateImportedProfile("Imported", {version=78, tickMs=337}), "import into a new profile")
frames.ModernUI = nil
builds.Tick()
expect("Imported", "import wins over a pending switch")
local ser = LibStub("AceSerializer-3.0")
frames.ModernUI = {}
switch(2)
ok(c.MuiProfileImportString(ser:Serialize({version=78, barWidth=312, buildProfiles={bad=true}})), "replace profile")
frames.ModernUI = nil
builds.Tick()
ok(c.ProfileActive() == "Imported" and c.profile.barWidth == 312 and not c.profile.buildProfiles
	and builds.Assigned(2) == "PvP", "in-place import wins without importing mappings")
local success, exported = ser:Deserialize(c.MuiProfileExportString())
ok(success and not exported.buildProfiles and not exported.global, "portable profiles exclude character bindings")
c.ProfileCopyFrom("PvE", "Imported")
c.ProfileResetActive()
ok(builds.Assigned(2) == "PvP" and builds.Enabled() and not c.profile.buildProfiles, "copy and reset keep assignments")
for _, guard in ipairs({"IsInstallWizardOpen", "IsProfileShareOpen", "IsAuraListEditorOpen"}) do
	local original = c[guard]
	c[guard] = function() return true end
	switch(1)
	builds.Tick()
	expect("Imported", guard)
	c[guard] = original
	builds.Tick()
	expect("PvE", "after " .. guard)
	c.ProfileActivate("Imported")
	switch(2)
	c.ProfileActivate("Imported")
end
E.Nameplates.editor = {}
switch(3)
expect("Imported", "nameplate editor protects pending edits")
E.Nameplates.editor = nil
local editing = E.Fixators.IsEditing
E.Fixators.IsEditing = function() return true end
builds.Tick()
expect("Imported", "movers still active after another editor closes")
E.Fixators.IsEditing = editing
builds.Tick()
expect("Heal", "after movers close")
args.buildEnabled.set(nil, false)
reads, writes = 0, 0
active = 0
builds.Tick()
ok(reads == 0 and writes == 0 and args.build1.disabled() and args.build1.get() == "PvE"
	and c.ProfileActive() == "Heal", "turning off keeps all assignments and current profile")
args.buildEnabled.set(nil, true)
expect("PvE", "re-enabling checks the current build")
count = 2
FIRE("EVENT_AVATAR_UNLOCKS_CHANGED")
ok(not args.build3 and builds.Assigned(3) == "Heal", "locked build is hidden without losing its assignment")
count = 3
FIRE("EVENT_AVATAR_UNLOCKS_CHANGED")
ok(args.build3 and args.build3.get() == "Heal", "unlock restores assignment")

name = "Second"
c.BindCharacter()
ok(not builds.Enabled() and not builds.Assigned(1), "different character starts without bindings")
builds.SetEnabled(true)
builds.Assign(1, "PvP")
builds.Assign(3, "Heal")
shard = "Two"
c.BindCharacter()
ok(not builds.Enabled() and not builds.Assigned(1), "same name on another server is independent")
builds.SetEnabled(true)
builds.Assign(1, "Heal")
shard = "One"
c.BindCharacter()
expect("PvP", "restore second character")
name = "First"
c.BindCharacter()
expect("PvE", "restore first character")
count = 2
FIRE("EVENT_AVATAR_UNLOCKS_CHANGED")
args.delete.set(nil, "Heal")
local all = db.global.buildProfiles
ok(not all.One.First.profiles["3"] and not all.One.Second.profiles["3"] and not all.Two.Second.profiles["1"],
	"deletion covers locked builds, other characters and other servers")
count = 3
switch(3)
ok(c.ProfileSlotEmpty("Heal") and c.ProfileActive() == "PvE", "no implicit profile creation")
c.ProfileSnapshot("Heal")
switch(2)
switch(3)
expect("PvP", "recreating a name does not restore bindings")
all.One.First.profiles["1"] = "Missing"
switch(1)
ok(c.ProfileSlotEmpty("Missing") and c.ProfileActive() == "PvP", "a stale reference cannot create a profile")
builds.Assign(1, "PvE")
c.ProfileActivate("Manual")
shard = ""
login()
ok(not builds.Ready() and c.ProfileActive() == "Manual", "wait for the server identity")
shard, active = "One", nil
builds.Tick()
expect("Manual", "wait for the initial build")
active = 0
builds.Tick()
expect("PvE", "late server and build data restore the assignment on login")

-- A saved choice must not end an edit started before the character was known.
local function lateLogin(earlyName, earlyShard, enabled)
	name, shard, active = earlyName, earlyShard, 0
	local assignments = { One={ First={ enabled=true, profiles={ ["1"]="PvE", ["2"]="PvP" } } } }
	__store[c.SETTINGS_SECTION] = {
		profileKeys={ Default="Default", First="Saved", Second="PvP" },
		profiles={ Default={version=80}, Saved={version=80}, Manual={version=80}, PvE={version=80}, PvP={version=80} },
		global={ buildProfiles=enabled and assignments or nil },
	}
	login()
end
lateLogin("", "One", false)
E.Fixators.IsEditing = function() return true end
name = "First"
builds.Tick()
expect("Default", "defer late character restore until movers close without build profiles")
E.Fixators.IsEditing = editing
builds.Tick()
expect("Saved", "restore the saved character profile after closing movers")
lateLogin("", "One", false)
frames.ModernUI = {}
c.ProfileActivate("Manual")
name = "First"
builds.Tick()
expect("Manual", "late name cannot undo a manual choice in the editor")
frames.ModernUI = nil
builds.Tick()
expect("Manual", "late name keeps manual profile after closing the editor")
local keys = __store[c.SETTINGS_SECTION].profileKeys
ok(keys.First == "Manual" and keys.Default == "Default" and keys.Second == "PvP",
	"transfer the choice only to the actual character")
login()
expect("Manual", "manual choice survives reloading without automation")

lateLogin("", "One", false)
c.ProfileActivate("Manual")
c.ProfileClear("Default")
c.ProfileActivate("PvE")
name = "First"
builds.Tick()
keys = __store[c.SETTINGS_SECTION].profileKeys
ok(keys.First == "PvE" and not keys.Default, "do not restore a deleted fallback after a second choice")

lateLogin("", "One", false)
frames.ModernUI = {}
name = "First"
builds.Tick()
c.ProfileActivate("Manual")
name = "Second"
frames.ModernUI = nil
builds.Tick()
expect("PvP", "a choice made during editing belongs to the known character even if its ID is reused")

for _, action in ipairs({"manual", "new", "replace"}) do
	lateLogin("First", "", true)
	frames.ModernUI = {}
	if action == "new" then
		ok(c.CreateImportedProfile("Imported", {version=80, tickMs=337}), "import while waiting for shard")
	elseif action == "replace" then
		c.ReplaceActiveProfile({version=80, tickMs=337})
	else
		c.ProfileActivate("Manual")
	end
	local chosen = c.ProfileActive()
	shard = "One"
	builds.Tick()
	frames.ModernUI = nil
	builds.Tick()
	expect(chosen, "late shard preserves " .. action)
	switch(2)
	expect("PvP", "a real build switch supersedes " .. action)
end
lateLogin("", "One", true)
c.ProfileActivate("Manual")
name, active = "First", 1
builds.Tick()
expect("PvP", "notice a change of build during delayed binding")
lateLogin("", "One", true)
c.ProfileActivate("Manual")
id, name = id + 1, "Second"
builds.Tick()
expect("PvP", "a different avatar must not inherit the pending choice")

name, shard = "\193\229\240\184\231\224", "\210\229\237\241\229\241"
c.BindCharacter()
builds.SetEnabled(true)
builds.Assign(1, "PvP")
name, shard = "Берёза", "Тенсес"
login()
ok(builds.Enabled() and builds.Assigned(1) == "PvP", "CP1251 and UTF-8 resolve to the same Cyrillic keys")
c.ProfileResetToDefaults()
ok(not c.muiData.global.buildProfiles and not builds.Enabled(), "full reset clears every mapping")
c:Release()
ok(HANDLERS("EVENT_TALENTS_CHANGED") == 0 and HANDLERS("EVENT_AVATAR_UNLOCKS_CHANGED") == 0,
	"module release detaches both listeners")
c.SETTINGS_SECTION, c.ApplyAllRefresh, userMods.SetGlobalConfigSection = section, apply, save
unit.GetPlayerShardName, object.GetName, avatar.GetId = getShard, getName, getId
avatar.GetActiveBuild, avatar.GetBuildsUnlockedCount = getActive, getCount
login()
FIRE("EVENT_AVATAR_CREATED", {id=avatar.GetId()})
