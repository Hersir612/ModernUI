local ok = ...

------------------------------------------------------- settings [73]: bags and bank
do
	local s = { version = 73, colors = { bagNewGlow = { r = 0, g = 0, b = 1, a = 1 } },
		bagsWidth = 480 }
	E.Config.SETTINGS_MIGRATIONS[73](s)
	ok(s.version == 74, "settings: [73] stamps v74")
	ok(s.bagsEnabled == false and s.bankEnabled == true and s.bagsSlotSize == 34
			and s.bagsMoneyFormat == "SMART",
		"settings: [73] seeds the bags keys, the module OFF")
	ok(s.bagsWidth == 480 and s.colors.bagNewGlow.b == 1,
		"settings: [73] keeps what the profile already holds")
	ok(s.colors.bagQuestItem and s.colors.bagQuestItem ~= E.Config.schema.defaults.colors.bagQuestItem
			and s.colors.bagQuestItem.r == E.Config.schema.defaults.colors.bagQuestItem.r,
		"settings: [73] colours are copies, not the defaults' tables")
	-- every bags key of DEFAULT_SETTINGS is seeded by [73] (a key added to
	-- the defaults but forgotten in the migration fails here)
	local t = { version = 73, colors = {} }
	E.Config.SETTINGS_MIGRATIONS[73](t)
	local missing = {}
	for k in pairs(E.Config.schema.defaults) do
		if (k:match("^bags") or k:match("^bank")) and t[k] == nil then missing[#missing + 1] = k end
	end
	for k in pairs(E.Config.schema.defaults.colors) do
		if k:match("^bag") and t.colors[k] == nil then missing[#missing + 1] = "colors." .. k end
	end
	ok(#missing == 0, "settings: [73] seeds every bags default (" .. table.concat(missing, ",") .. ")")
end

------------------------------------------------------- settings [75]: stock minimap by default
do
	ok(E.Config.schema.defaults.useStockMinimap == true, "settings: the minimap defaults to stock")
	local s = { version = 75 }
	E.Config.SETTINGS_MIGRATIONS[75](s)
	ok(s.version == 76, "settings: [75] stamps v76")
	ok(s.useStockMinimap == false, "settings: [75] pins our minimap on an existing profile")
	local t = { version = 75, useStockMinimap = true }
	E.Config.SETTINGS_MIGRATIONS[75](t)
	ok(t.useStockMinimap == true, "settings: [75] keeps a stored stock minimap")

	-- round trip through AceDB: a v74 store keeps our minimap, a fresh one
	-- reads the stock default
	local savedSettings, savedRefresh = E.Config.profile, E.Config.ApplyAllRefresh
	local savedSection, savedProfiles = E.Config.SETTINGS_SECTION, E.Config.PROFILES_SECTION
	E.Config.ApplyAllRefresh = function() end
	E.Config.SETTINGS_SECTION = "MUI_T_StockMap"
	E.Config.PROFILES_SECTION = "MUI_T_StockMapProf"
	__store["MUI_T_StockMap"] = {
		profiles = { Default = { version = 74 } },
		profileKeys = {},
	}
	local old = E.Config.LoadSettings()
	ok(old.version == E.Config.CURRENT_SETTINGS_VERSION and old.useStockMinimap == false,
		"settings: a v74 profile keeps our minimap through AceDB")
	E.Config.SETTINGS_SECTION = "MUI_T_StockMapNew"
	E.Config.PROFILES_SECTION = "MUI_T_StockMapNewProf"
	local fresh = E.Config.LoadSettings()
	ok(fresh.useStockMinimap == true, "settings: a fresh install reads the stock minimap")
	E.Config.SETTINGS_SECTION = savedSection
	E.Config.PROFILES_SECTION = savedProfiles
	E.Config.profile, E.Config.ApplyAllRefresh = savedSettings, savedRefresh
end

------------------------------------------------------- settings [75]: the stock minimap in our shape
do
	local s = { version = 75, minimapStockWidth = 300 }
	E.Config.SETTINGS_MIGRATIONS[75](s)
	ok(s.version == 76, "settings: [75] stamps v76")
	ok(s.minimapStockSkin == false and s.minimapStockHeight == 160,
		"settings: [75] seeds the stock-minimap keys, the switch OFF")
	ok(s.minimapStockWidth == 300, "settings: [75] keeps what the profile already holds")
end
