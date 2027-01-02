local ok, _stockLoaded = ...

------------------------------------------------------- Phase C: Settings/Profiles on AceDB
do
	local function deepEquals(a, b, path)
		path = path or ""
		if type(a) ~= type(b) then return false, path .. " type" end
		if type(a) ~= "table" then return a == b, path end
		for k, v in pairs(a) do
			local okk, p = deepEquals(v, b[k], path .. "." .. tostring(k))
			if not okk then return false, p end
		end
		for k in pairs(b) do
			if a[k] == nil then return false, path .. "." .. tostring(k) .. " extra" end
		end
		return true
	end
	local function legacyGolden(seed)
		local s = E.Formatting.DeepCopy(seed)
		E.Config.MigrateSettings(s)
		E.Formatting.DeepFillDefaults(s, E.Config.schema.defaults)
		s.version = E.Config.CURRENT_SETTINGS_VERSION
		return s
	end
	do
		local key = "DnD:ModernUI.ClassBar"
		local profile = legacyGolden({
			version = 79, classBarShowCount = false, classBarPipWidth = 120,
			showBardBuffs = true, showBardBuffsAttack = false, showBardBuffsDefense = true,
			showBardBuffsGain = false, bardBuffsShowTimer = false, bardBuffsAlpha = 0, bardBuffsIconSize = 48,
			moverLayout = { [key] = {posX=2,posY=5}, MoverAnchors = {
				ClassBar = {parent="PlayerName",side="bottom",x=5,y=12},
			} },
		})
		local t, m = profile.classPanels.BARD.tracker, profile.moverLayout
		ok(profile.version == 80 and profile.classBarPipWidth == 120 and profile.classBarShowCount == false
			and t.showBardBuffs and not t.showBardBuffsAttack and t.showBardBuffsDefense
			and not t.showBardBuffsGain and not t.bardBuffsShowTimer and t.bardBuffsAlpha == 0
			and t.bardBuffsIconSize == 48 and profile.bardBuffsAlpha == nil and profile.showBardBuffs == nil,
			"v79 preserves common settings and all seven bard fields, including false and zero")
		m[key..".BARD"].posX = 77
		m.MoverAnchors["ClassBar.BARD"].x = 0
		ok(not m[key] and not m.MoverAnchors.ClassBar and m[key..".DRUID"].posX == 2
			and m.MoverAnchors["ClassBar.DRUID"].x == 5, "distinct copies of the old class position and anchor")
	end
	local applies = 0
	E.Config.ApplyAllRefresh = function() applies = applies + 1 end

	-- 1) fresh install
	E.Config.SETTINGS_SECTION = "MUI_T_Fresh"
	E.Config.PROFILES_SECTION = "MUI_T_FreshProf"
	E.Config.profile = E.Config.LoadSettings()
	ok(E.Config.profile.barWidth == 300 and E.Config.profile.version == E.Config.CURRENT_SETTINGS_VERSION,
		"fresh install: defaults + version stamp")
	ok(E.Config.profile.groupSmartResCombat == false and E.Config.profile.groupSmartResOutOfCombat == false,
		"fresh profiles never cast on click without opt-in")
	E.Config.SaveSettings(); FIRE("EVENT_SECOND_TIMER")
	local stored = __store["MUI_T_Fresh"]
	ok(type(stored) == "table" and type(stored.profiles) == "table"
		and type(stored.profiles.Default) == "table",
		"fresh store flushed in AceDB layout")
	ok(stored.profiles.Default.version == E.Config.CURRENT_SETTINGS_VERSION,
		"version stamp persisted (excluded from defaults)")

	local exists, name = avatar.IsExist, object.GetName
	avatar.IsExist = function() return false end
	E.Config.profile = E.Config.LoadSettings()
	avatar.IsExist = exists
	object.GetName = function() return {ws="First"} end
	E.Config.BindCharacter()
	E.Config.ProfileActivate("FirstLayout")
	object.GetName = function() return {ws="Second"} end
	E.Config.BindCharacter()
	ok(E.Config.ProfileActive() == "Default", "early load does not leak selection to second character")
	E.Config.ProfileActivate("SecondLayout")
	object.GetName = function() return {ws="First"} end
	E.Config.BindCharacter()
	ok(E.Config.ProfileActive() == "FirstLayout", "avatar switch restores previously selected profile")
	object.GetName = name

	local old = { version = 77, groupClickLeft = "item", groupClickLeftName = "Potion",
		groupClickRightShift = "target", bagsStockSkin = true, bagsStockBank = false }
	__store["MUI_T_Fresh"] = { profiles = { Default = old, Second = { version = 77, groupClickLeft = "disabled" } },
		profileKeys = { Other = "Second" } }
	E.Config.MigrateLegacySettings()
	local upgraded = __store["MUI_T_Fresh"]
	local active, other = upgraded.profiles.Default, upgraded.profiles.Second
	ok(active.version == 80 and active.groupClickLeftName == "Potion" and active.groupClickLeft == "item"
		and active.groupClickRightShift == "target" and active.bagsStockBank == false and active.bagsStockSkin
		and active.groupSmartResCombat == false and active.groupSmartResOutOfCombat == false,
		"v77 upgrade preserves mouse bindings and the bank opt-out")
	ok(upgraded.profileKeys.Other == "Second" and other.version == 80 and other.groupClickLeft == "disabled"
		and other.groupSmartResOutOfCombat == false and other.groupSmartResCombat == false,
		"inactive v77 profiles upgrade without changing the character mapping")

	for _, prior in ipairs({"left", "right", "center", "absent"}) do
		local data = {version=78, npNameAlign=prior ~= "absent" and prior or nil}
		E.Config.MigrateSettings(data)
		ok(data.version == 80 and data.npNameAlign == (prior == "right" and "right" or "center"),
			"v78 name alignment: "..prior)
		data.npNameAlign = "left"
		E.Config.MigrateSettings(data)
		ok(data.npNameAlign == "left", "v79 keeps a manual selection")
	end

	-- 2) legacy upgrade: flat v5 section + old profile slots
	local legacySeed = {
		version = 5, barWidth = 123,
		colors = { hpGeneric = { r = 0.1, g = 0.2, b = 0.3, a = 1.0 } },
	}
	E.Config.SETTINGS_SECTION = "MUI_T_Legacy"
	E.Config.PROFILES_SECTION = "MUI_T_LegacyProf"
	__store["MUI_T_Legacy"] = E.Formatting.DeepCopy(legacySeed)
	__store["MUI_T_LegacyProf"] = {
		active = "PVP",
		slots = { PVP = E.Formatting.DeepCopy(legacySeed), Raid = { version = 5, barWidth = 77 } },
		savedAt = {},
	}
	E.Config.profile = E.Config.LoadSettings()
	ok(E.Config.ProfileActive() == "PVP", "legacy active profile adopted")
	ok(E.Config.profile.barWidth == 123, "live flat section won as the freshest active copy")
	ok(E.Config.profile.colors.hpGeneric.r == 0.1, "custom colors survived the conversion")
	ok(E.Config.profile.useStockPlayer == false and E.Config.profile.installCompleted == true,
		"v5->current migrations ran (v6 stock flags, v40 install flag)")
	ok(E.Config.profile.auraBarPlayerMax == 8, "defaults deep-filled via AceDB")
	ok(E.Config.profile.version == E.Config.CURRENT_SETTINGS_VERSION, "version bumped to current")
	local sv = rawget(E.Config.muiData, "sv")
	ok(sv.profiles.Raid and sv.profiles.Raid.barWidth == 77
		and sv.profiles.Raid.version == E.Config.CURRENT_SETTINGS_VERSION,
		"legacy non-active slots migrated into AceDB profiles")

	-- 3) golden equivalence with the old loader
	local golden = legacyGolden(legacySeed)
	local same, where = deepEquals(golden, E.Config.profile)
	ok(same, "AceDB profile content == legacy loader output (" .. tostring(where) .. ")")

	-- 4) re-login idempotence: one-shot migrations must NOT re-run
	E.Config.profile.classColors.MAGE.r = 0.123
	E.Config.SaveSettings(); FIRE("EVENT_SECOND_TIMER")
	E.Config.profile = E.Config.LoadSettings() -- second boot on the converted store
	ok(E.Config.ProfileActive() == "PVP", "re-login keeps the active profile")
	ok(math.abs(E.Config.profile.classColors.MAGE.r - 0.123) < 1e-9,
		"re-login did not re-run one-shot migrations (custom class color intact)")

	-- 5) profile operations
	applies = 0
	sv.profiles.Raid.useStockRaid = true
	E.Config.ProfileActivate("Raid")
	ok(E.Config.profile.barWidth == 77, "profileActivate rebound `settings` to the new profile")
	ok(applies >= 1, "profile switch triggered applyAllRefresh via OnProfileChanged")
	ok(_stockLoaded.Raid == true, "profile switch to stock raid loads Raid")
	ok(E.Config.ProfileActive() == "Raid" and not E.Config.ProfileSlotEmpty("PVP"), "switch bookkeeping consistent")
	E.Config.profile.barWidth = 555
	E.Config.ProfileActivate("PVP")
	ok(E.Config.profile.barWidth == 123, "switch back loads the other profile")
	ok(_stockLoaded.Raid == false, "profile switch to ModernUI raid unloads Raid")
	E.Config.ProfileActivate("Raid")
	ok(E.Config.profile.barWidth == 555, "edits survive round-trip without manual snapshots")

	E.Config.ProfileSnapshot("Alt")
	ok(not E.Config.ProfileSlotEmpty("Alt") and rawget(E.Config.muiData, "sv").profiles.Alt.barWidth == 555,
		"profileSnapshot saves current settings into a named slot")
	ok(type(E.Config.ProfileSlotSavedAt("Alt")) == "string", "snapshot stamps savedAt (AceDB global scope)")

	E.Config.ProfileCopyFrom("PVP", "Raid") -- copy INTO current
	ok(E.Config.profile.barWidth == 123, "profileCopyFrom(src, current) reloads via OnProfileCopied")
	ok(E.Config.profile.colors and E.Config.profile.colors.farFill
		and E.Config.profile.colors.hpGeneric.r == 0.1 and E.Config.profile.useStockMount == true,
		"copying a saved profile preserves custom colors and restores defaults")
	ok(_stockLoaded.Raid == false, "copying a ModernUI raid profile unloads Raid")
	E.Config.ProfileCopyFrom("Alt", "Raid")
	ok(_stockLoaded.Raid == true, "copying a stock raid profile loads Raid")

	E.Config.ProfileResetActive()
	ok(E.Config.profile.barWidth == 300 and E.Config.profile.version == E.Config.CURRENT_SETTINGS_VERSION,
		"profileResetActive restores defaults + version stamp")
	ok(_stockLoaded.Raid == false, "resetting to the default ModernUI raid unloads Raid")

	E.Config.ProfileClear("Alt")
	ok(E.Config.ProfileSlotEmpty("Alt"), "profileClear deletes a non-active profile")

	-- 6) "reset all": every profile of every character back to Default. It used
	-- to reset the active profile only, exactly like the button above it.
	sv = rawget(E.Config.muiData, "sv")
	sv.profileKeys["Other - Realm"] = "PVP"
	E.Config.profile.barWidth = 444
	ok(E.Config.ProfileResetAllPress() == false and E.Config.ProfileActive() == "Raid" and E.Config.profile.barWidth == 444,
		"reset all: the first press only arms")
	PUMP(6000)
	ok(E.Config.ProfileResetAllPress() == false and E.Config.profile.barWidth == 444,
		"reset all: a second press after the 5 s window arms again")
	applies = 0
	ok(E.Config.ProfileResetAllPress() == true, "reset all: a second press within the window resets")
	sv = rawget(E.Config.muiData, "sv")
	local names, chars = {}, 0
	for k in pairs(sv.profiles or {}) do names[#names + 1] = k end
	for _ in pairs(sv.profileKeys or {}) do chars = chars + 1 end
	ok(E.Config.ProfileActive() == "Default" and #names == 1 and names[1] == "Default",
		"reset all: one profile is left, Default, and it is active (" .. table.concat(names, ",") .. ")")
	ok(sv.global.migratedMovers, "reset all: do not reimport global frame positions on restart")
	ok(chars == 1 and sv.profileKeys["Other - Realm"] == nil, "reset all: other characters' choice is gone")
	ok(E.Config.profile == E.Config.muiData.profile and E.Config.profile.barWidth == 300
			and E.Config.profile.version == E.Config.CURRENT_SETTINGS_VERSION and applies >= 1,
		"reset all: defaults, version stamp, UI re-applied")
	E.Config.SaveSettings(); FIRE("EVENT_SECOND_TIMER")
	E.Config.profile = E.Config.LoadSettings()
	ok(E.Config.ProfileActive() == "Default" and E.Config.profile.barWidth == 300 and E.Config.ProfileSlotEmpty("PVP"),
		"reset all: the next boot keeps it (legacy sections are not adopted again)")

	-- 7) Full imports must identify a profile before migrations add defaults.
	local config, ser = E.Config, LibStub("AceSerializer-3.0")
	local previous, profile = config.MuiProfileExportString(), config.profile
	local function import(data)
		return config.MuiProfileImportString(ser:Serialize(data))
	end
	profile.tickMs = 338
	config.SaveSettings(true)
	local before = E.Formatting.DeepCopy(profile)
	local storedBefore = E.Formatting.DeepCopy(__store[config.SETTINGS_SECTION])
	local writes, migrations, initialApplies = 0, 0, applies
	local save, migrate = userMods.SetGlobalConfigSection, config.MigrateSettings
	userMods.SetGlobalConfigSection = function(...)
		writes = writes + 1
		return save(...)
	end
	config.MigrateSettings = function(...)
		migrations = migrations + 1
		return migrate(...)
	end
	local function refused(data, label)
		local accepted, reason = import(data)
		ok(not accepted and reason == "bad string" and config.profile == profile
			and deepEquals(profile, before) and deepEquals(__store[config.SETTINGS_SECTION], storedBefore)
			and writes == 0 and applies == initialApplies, "profile import preserves active and saved data: " .. label)
	end
	refused({}, "empty table")
	refused({ unrelated = true }, "unknown key")
	refused({ version = 77 }, "only a version")
	refused({ version = 78, tickMs = 338, groupSmartResCombat = "true" }, "non-boolean combat resurrection")
	refused({ version = 77, groupSmartResOutOfCombat = 1 }, "malformed value before opt-in migration")
	refused({ version = 77, npWidth = 94 }, "retired key after its migration")
	refused({ version = 7, useStockTargetSel = "false" }, "legacy target flag with the wrong type")
	refused({ version = 41, auraBarWhitelist = false }, "legacy aura list with the wrong type")
	refused({ version = 41, auraBarWhitelist = " , ," }, "legacy aura list with no names")
	refused({ version = 42, auraBarPlayerPriority = "   " }, "per-unit aura list with no names")
	refused({ version = 59, npShowNeutral = 1 }, "legacy nameplate flag with the wrong type")
	refused({ version = 67, npWidth = false }, "legacy plate width with the wrong type")
	refused({ version = 74, groupUniverseWidth = {} }, "discarded malformed preset width")
	refused({ version = 74, groupUniverseWidth = 201 }, "discarded preset width")
	refused({ version = 74, groupUseUniverseSize = false, groupUniverseHeight = 49 }, "inactive preset")
	refused({ version = 74, groupUseUniverseSize = "true" }, "non-boolean preset flag")
	refused({ version = 74, groupUseUniverseSize = true, groupUniverseWidth = {} }, "malformed active preset width")
	refused({ version = 74, groupUseUniverseSize = true, groupUniverseHeight = "bad" }, "malformed active preset height")
	-- A valid field must not let a migration silently coerce a malformed sibling.
	refused({ version = 7, tickMs = 123, useStockTargetSel = "false" }, "mixed legacy target flag")
	refused({ version = 41, tickMs = 123, auraBarWhitelist = false }, "mixed legacy aura list")
	refused({ version = 42, tickMs = 123, auraBarTargetPriority = 4 }, "mixed per-unit aura list")
	refused({ version = 59, tickMs = 123, npShowFriendly = "false" }, "mixed legacy nameplate flag")
	refused({ version = 67, tickMs = 123, npWidth = false }, "mixed legacy plate width")
	refused({ version = 67, tickMs = 123, groupUseUniverseSize = true, npBarHeight = false },
		"active preset alongside an invalid legacy plate height")
	refused({ version = 74, tickMs = 123, groupUseUniverseSize = "false", groupUniverseWidth = 201 },
		"mixed non-boolean preset flag")
	refused({ version = 74, tickMs = 123, groupUseUniverseSize = false, groupUniverseHeight = {} },
		"mixed malformed inactive preset height")
	refused({ version = 77, groupAuraList = { "" } }, "empty aura name")
	refused({ version = 77, groupAuraList = { "  " } }, "blank aura name")
	refused({ version = 77, auraWatchList = { { name = "  " } } }, "blank aura name in a record")
	refused({ version = 0, tickMs = 123 }, "zero version")
	refused({ version = 5.5, tickMs = 123 }, "fractional version")
	refused({ version = "bad", tickMs = 123 }, "malformed version")
	refused({ colors = {} }, "empty palette")
	refused({ colors = { unknown = { r = 1 } } }, "unknown colour")
	refused({ colors = { hpGeneric = {} } }, "empty colour")
	refused({ classColors = { BARD = { unknown = 1 } } }, "unknown colour component")
	refused({ auraWatchList = {} }, "empty list")
	refused({ auraWatchList = { unknown = true } }, "unknown list entry")
	refused({ portraits3DTune = { unknown = {} } }, "empty portrait override")
	refused({ npStockBarsPrev = { unknown = true } }, "retired stash")
	refused({ modernPositions = { _captureSize = { sw = 1920, sh = 1080 } } }, "only capture metadata")
	refused({ version = 79, showBardBuffs = 0 }, "invalid old tracker type")
	refused({ version = 80, classPanels = { BARD = { tracker = {} } } }, "empty class settings")
	ok(migrations == 0, "profile import rejects unrecognisable tables before running any migration")
	local function badPanel(class, panel)
		refused({ version = 80, tickMs = 123, classPanels = { [class] = panel } }, "invalid class panel " .. class)
	end
	badPanel("UNKNOWN", {stock=true})
	badPanel("DRUID", {stock=true})
	badPanel("MAGE", {stockPlayer=true})
	badPanel("BARD", {tracker={bardBuffsAlpha=2}})
	badPanel("BARD", {hidden={PriestFaith=true}})
	badPanel("WARRIOR", {classBarPipWidth=-1})
	badPanel("ENGINEER", {colors={EngineerCooling={r=1,g=0,b=2,a=1}}})
	refused({ version = 54, colors = { npBarBg = 4 } }, "v54 malformed colour")
	refused({ version = 54, tickMs = 123, colors = { npBarBg = 4 } }, "v54 malformed colour alongside valid fields")
	refused({ version = 54, tickMs = 123, colors = false }, "v54 malformed palette")
	refused({ version = 77, showPortraits = true, portraits3DTarget = true, portraits3DTune = { Elf = 8 } },
		"non-table portrait override alongside valid settings")
	refused({ version = 77, portraits3DTune = { Elf = { scale = 3, posZ = -4 }, Orc = { scale = 2 } } },
		"missing posZ on the second portrait override")
	refused({ version = 77, tickMs = 123, portraits3DTune = { Elf = { scale = false, posZ = 1 } } }, "invalid scale")
	refused({ version = 77, tickMs = 123, portraits3DTune = { Elf = { scale = 2, posZ = "3" } } }, "invalid posZ")
	refused({ version = 77, tickMs = 123, portraits3DTune = { [1] = { scale = 2, posZ = 1 } } }, "invalid race key")
	for _, key in ipairs({ "modernPositions", "classicPositions" }) do
		local function badLayout(layout, label)
			refused({ version = 77, tickMs = 123, [key] = layout }, key .. " " .. label)
		end
		badLayout({ PlayerGroup = 8 }, "non-table entry")
		badLayout({ PlayerGroup = { posX = 12 } }, "missing posY")
		badLayout({ PlayerGroup = { posX = false, posY = 12 } }, "invalid posX")
		badLayout({ PlayerGroup = { posX = 12, posY = "34" } }, "invalid posY")
		badLayout({ PlayerGroup = { posX = 12, posY = 34, highPosX = {} } }, "invalid highPosX")
		badLayout({ PlayerGroup = { posX = 12, posY = 34, highPosY = false } }, "invalid highPosY")
		badLayout({ _captureSize = 8 }, "non-table capture size")
		badLayout({ _captureSize = { sw = 0, sh = 1080 } }, "zero capture width")
		badLayout({ _captureSize = { sw = 1920, sh = "1080" } }, "invalid capture height")
	end
	userMods.SetGlobalConfigSection, config.MigrateSettings = save, migrate

	ok(import({ barWidth = 244 }) and profile.barWidth == 244, "profile import accepts unversioned settings")
	ok(import({ version = 7, useStockTargetSel = true }) and profile.useStockToT and profile.useStockTarget,
		"profile import migrates the former shared target flag")
	ok(import({ version = 7, useStockTargetSel = false }) and not profile.useStockToT and not profile.useStockTarget,
		"profile import preserves a valid false flag")
	ok(import({ version = 41, auraBarMax = 9 }) and profile.auraBarPlayerMax == 9 and profile.auraBarTargetMax == 9,
		"profile import migrates a numeric shared aura setting")
	ok(import({ version = 41, auraBarWhitelist = "Fire, Ice" }) and profile.auraBarPlayerWhitelist[1] == "Fire"
		and profile.auraBarTargetWhitelist[2] == "Ice", "profile import migrates the shared aura string into both lists")
	ok(import({ version = 42, auraBarPlayerPriority = "Fire, Ice" }) and profile.auraBarPlayerPriority[2] == "Ice",
		"profile import migrates a per-unit aura list string")
	ok(import({ version = 41, tickMs = 338, auraBarWhitelist = "" }) and profile.tickMs == 338
		and #profile.auraBarPlayerWhitelist == 0 and #profile.auraBarTargetWhitelist == 0,
		"profile import accepts an empty shared aura list alongside real settings")
	ok(import({ version = 42, tickMs = 338, auraBarTargetPriority = "" }) and profile.tickMs == 338
		and #profile.auraBarTargetPriority == 0, "profile import accepts an empty per-unit aura list")
	ok(import({ version = 54, colors = { npBarBg = { r = 0, g = 0, b = 0, a = 0.6 } } })
		and deepEquals(profile.colors.npBarBg, config.schema.defaults.colors.npBarBg),
		"profile import upgrades the v54 nameplate background default")
	ok(import({ version = 54, colors = { npBarBg = { r = 0.3, g = 0, b = 0, a = 0.6 } } })
		and profile.colors.npBarBg.r == 0.3, "profile import preserves a custom v54 nameplate background")
	ok(import({ version = 59, npShowFriendly = true }) and profile.npFriendlyNpcEnabled and profile.npFriendlyPlayerEnabled,
		"profile import migrates friendly nameplate flags")
	ok(import({ version = 67, npWidth = 144, npBarHeight = 14 }) and profile.npEnemyNpcWidth == 144
		and profile.npFriendlyPlayerBarHeight == 14, "profile import migrates shared nameplate dimensions")
	ok(import({ version = 74, groupUseUniverseSize = true, groupUniverseWidth = 206, groupUniverseHeight = 48 })
		and profile.groupPartyWidth == 206 and profile.groupRaidHeight == 48, "profile import migrates legacy group sizes")
	ok(import({ version = 74, groupUseUniverseSize = true }) and profile.groupPartyWidth == 160 and profile.groupRaidHeight == 50,
		"profile import restores omitted v74 preset dimensions")
	ok(import({ version = 74, groupUniverseWidth = 201, groupPartyWidth = 207 }) and profile.groupPartyWidth == 207,
		"profile import ignores inactive preset sizes alongside real settings")
	ok(import({ version = 77, classColors = { BARD = { r = 0.1 } } }) and profile.classColors.BARD.r == 0.1,
		"profile import accepts a partial class colour")
	ok(import({ version = 77, groupAuraList = { { name = "Fire" } } }) and profile.groupAuraList[1].name == "Fire",
		"profile import accepts a named list entry")
	ok(import({ version = 77, portraits3DTune = { Elf = { scale = 3, posZ = -4 }, ["Elf:1"] = { scale = 2, posZ = 0 } } })
		and profile.portraits3DTune.Elf.scale == 3 and profile.portraits3DTune["Elf:1"].posZ == 0,
		"profile import accepts a portrait override")
	local modern = { PlayerGroup = { posX = -32, posY = 30, highPosX = -48, highPosY = 12 },
		_captureSize = { sw = 1920, sh = 1080 } }
	local classic = { TargetGroup = { posX = 123, posY = -40 } }
	ok(import({ version = 77, modernPositions = modern, classicPositions = classic })
		and deepEquals(profile.modernPositions, modern) and deepEquals(profile.classicPositions, classic),
		"profile import accepts partial layouts with and without screen size and high coordinates")
	local positions = { ["DnD:ModernUI.PlayerGroup"] = {posX=80, posY=120} }
	profile.moverLayout = positions
	ok(import({version=77, tickMs=340}) and deepEquals(profile.moverLayout, positions),
		"old exports without live frame positions retain the active layout")
	profile.moverLayout = nil
	ok(config.MuiProfileImportString(previous), "profile import restores the original profile")
	ok(import({version=78, npNameAlign="left"}) and profile.npNameAlign == "center", "v78 full import centers names")
	ok(import({version=78, npNameAlign="right"}) and profile.npNameAlign == "right", "v78 right alignment survives")
	profile.npNameAlign = "left"
	local aligned = config.MuiProfileExportString()
	profile.npNameAlign = "center"
	ok(config.MuiProfileImportString(aligned) and profile.npNameAlign == "left", "v79 export retains manual left")
	local scoped = config.NpExportString()
	profile.npNameAlign = "right"
	ok(config.NpImportString(scoped) and profile.npNameAlign == "left", "scoped export retains manual left")
	config.MuiProfileImportString(previous)
	profile.groupClickLeft, profile.groupSmartResOutOfCombat = "menu", true
	local withRes = config.MuiProfileExportString()
	profile.groupClickLeft, profile.groupSmartResOutOfCombat = "default", false
	ok(config.MuiProfileImportString(withRes) and profile.groupClickLeft == "menu"
		and profile.groupSmartResOutOfCombat == true and profile.groupSmartResCombat == false,
		"current export restores independent smart resurrection and the underlying click binding")
	config.MuiProfileImportString(previous)
	profile.moverLayout = positions
	local beforeActivate = applies
	local source = { version = 78, tickMs = 525, groupSmartResCombat = true }
	local origin = config.ProfileActive()
	ok(config.CreateImportedProfile("Imported", source) and config.ProfileActive() == "Imported"
		and config.profile.tickMs == 525 and config.profile.groupSmartResCombat and applies == beforeActivate+1,
		"new profile becomes active in one refresh")
	ok(config.profile.moverLayout ~= positions and deepEquals(config.profile.moverLayout, positions)
		and config.profile ~= source, "old imports inherit an independent copy of the layout")
	local slot = config.profile
	ok(not config.CreateImportedProfile(origin, source) and config.profile == slot,
		"creation refuses to overwrite an existing profile")
	config.profile = config.LoadSettings()
	ok(config.ProfileActive() == "Imported" and config.profile.tickMs == 525 and config.profile.groupSmartResCombat,
		"the imported profile survives a login")
	config.ProfileActivate(origin)
	ok(not config.profile.groupSmartResCombat and config.profile.tickMs ~= 525, "the previous profile survives the import")
	config.ProfileClear("Imported")
	config.profile.moverLayout = nil
end
