-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

-- Rows provide the AceConfig controls and the persisted defaults.
-- The header and category order are shared by all themes.

-- Header (top) buttons. label keys live in Locales/*.lua.
Config.HEADER_BUTTONS = {
	{ key = "install", label = "CFG_HDR_INSTALL", desc = "CFG_HDR_INSTALL_DESC", handler = function()
		if Config.ShowInstallWizard then Config.ShowInstallWizard() end
	end },
	{ key = "status",  label = "CFG_HDR_STATUS",  desc = "CFG_HDR_STATUS_DESC",  handler = nil },
	{ key = "anchors", label = "CFG_HDR_ANCHORS", desc = "CFG_HDR_ANCHORS_DESC", handler = nil },
}

-- Sidebar categories — flat list matching ElvUI 15.13 RU.
Config.CATEGORIES = {
	-- Order matches ElvUI 15.13 RU sidebar (Russian alphabetical).
	{ key = "general",      label = "CFG_CAT_GENERAL",     tabs = {
		{ key = "general",     label = "CFG_TAB_GEN_GENERAL"     },
		{ key = "fonts",       label = "CFG_TAB_GEN_FONTS"       },
		{ key = "cosmetic",    label = "CFG_TAB_GEN_COSMETIC"    },
		{ key = "allods",      label = "CFG_TAB_GEN_ALLODS"      },
		{ key = "altpower",    label = "CFG_TAB_GEN_ALTPOWER"    },
	} },
	{ key = "cooldown",     label = "CFG_CAT_COOLDOWN",    stub = true },
	{ key = "nameplates",   label = "CFG_CAT_NP_SHORT",    tabs = {
		{ key = "general", label = "CFG_TAB_NP_GENERAL" },
		{ key = "types", label = "CFG_TAB_NP_TYPES" },
		{ key = "cast", label = "CFG_TAB_NP_CAST" },
		{ key = "effects", label = "CFG_TAB_NP_EFFECTS" },
		{ key = "filters", label = "CFG_TAB_NP_FILTERS" },
		{ key = "health", label = "CFG_TAB_NP_HEALTH" },
		{ key = "visibility", label = "CFG_TAB_NP_VISIBILITY" },
		{ key = "style", label = "CFG_TAB_NP_STYLE" },
		{ key = "colors", label = "CFG_TAB_NP_COLORS" },
		{ key = "target", label = "CFG_TAB_NP_TARGET" },
		{ key = "threat", label = "CFG_TAB_NP_THREAT" },
		{ key = "quests", label = "CFG_TAB_NP_QUESTS" },
		{ key = "presets", label = "CFG_TAB_NP_PRESETS" },
	} },
	{ key = "databars",     label = "CFG_CAT_DATABARS",    tabs = {
		{ key = "exp",    label = "CFG_TAB_DB_EXP"    },
		{ key = "rep",    label = "CFG_TAB_DB_REP"    },
		{ key = "spark",  label = "CFG_TAB_DB_SPARK"  },
	} },
	{ key = "datatexts",    label = "CFG_CAT_DATATEXTS",   tabs = {
		{ key = "general",  label = "CFG_TAB_DT_GENERAL"  },
	} },
	{ key = "maps",         label = "CFG_CAT_MAPS",        tabs = {
		{ key = "worldmap", label = "CFG_TAB_MAP_WORLDMAP" },
		{ key = "minimap",  label = "CFG_TAB_MAP_MINIMAP"  },
	} },
	{ key = "actionbar",    label = "CFG_CAT_ACTIONBARS",  stub = true, tabs = {
		{ key = "petbar",   label = "CFG_TAB_AB_PETBAR"   },
		{ key = "stance",   label = "CFG_TAB_AB_STANCE"   },
		{ key = "microbar", label = "CFG_TAB_AB_MICROBAR" },
		{ key = "totembar", label = "CFG_TAB_AB_TOTEMBAR" },
		{ key = "masque",   label = "CFG_TAB_AB_MASQUE"   },
		{ key = "extra",    label = "CFG_TAB_AB_EXTRA"    },
		{ key = "player",   label = "CFG_TAB_AB_PLAYER"   },
	} },
	{ key = "tooltip",      label = "CFG_CAT_TOOLTIP" },
	{ key = "unitframes",   label = "CFG_CAT_UNITFRAMES",  tabs = {
		{ key = "general", label = "CFG_TAB_UF_GENERAL" },
		{ key = "single",  label = "CFG_TAB_UF_SINGLE"  },
		{ key = "group",   label = "CFG_TAB_UF_GROUP"   },
		{ key = "groupclicks", label = "GROUP_CLICK_TAB" },
		{ key = "cast",    label = "CFG_TAB_UF_CAST"    },
		{ key = "colors",  label = "CFG_TAB_UF_COLORS"  },
		{ key = "range",   label = "CFG_TAB_UF_RANGE"   },
	} },
	{ key = "classPanels",  label = "CFG_CLASS_PANELS",        tabs = {
		{ key = "general", label = "CFG_TAB_UF_GENERAL" },
	} },
	{ key = "skins",        label = "CFG_CAT_SKINS",       stub = true, tabs = {
		{ key = "talkinghead", label = "CFG_TAB_SK_TALKING" },
	} },
	{ key = "bags",         label = "CFG_CAT_BAGS",        tabs = {
		{ key = "general", label = "CFG_TAB_BG_GENERAL" },
		{ key = "colors",  label = "CFG_TAB_BG_COLORS"  },
		{ key = "bagbar",  label = "CFG_TAB_BG_BAGBAR"  },
		{ key = "vendor",  label = "CFG_TAB_BG_VENDOR"  },
		{ key = "sort",    label = "CFG_TAB_BG_SORT"    },
	} },
	{ key = "chat",         label = "CFG_CAT_CHAT",        stub = true },
	{ key = "auras",        label = "CFG_CAT_AURAS",       stub = true, tabs = {
		{ key = "debuffcolors", label = "CFG_TAB_AU_DEBUFF_COLORS" },
		{ key = "buffs",        label = "CFG_TAB_AU_BUFFS"   },
		{ key = "debuffs",      label = "CFG_TAB_AU_DEBUFFS" },
		{ key = "private",      label = "CFG_TAB_AU_PRIVATE" },
		{ key = "icon",         label = "CFG_TAB_AU_ICON"    },
		{ key = "duration",     label = "CFG_TAB_AU_DURATION"},
		{ key = "raidwarn",     label = "CFG_TAB_AU_RAIDWARN"},
		{ key = "masque",       label = "CFG_TAB_AU_MASQUE"  },
	} },
	{ key = "tags",         label = "CFG_CAT_TAGS",        tabs = {
		{ key = "tags",    label = "CFG_TAB_TG_TAGS"    },
		{ key = "bartext", label = "CFG_TAB_TG_BARTEXT" },
	} },
	{ key = "filters",      label = "CFG_CAT_FILTERS",     stub = true, tabs = {
		{ key = "main", label = "CFG_TAB_FL_MAIN" },
		{ key = "help", label = "CFG_TAB_FL_HELP" },
	} },
	{ key = "info",         label = "CFG_CAT_INFO" },
	{ key = "profiles",     label = "CFG_CAT_PROFILES",    tabs = {
		{ key = "modcopy",  label = "CFG_TAB_PR_MODCOPY"  },
		{ key = "modreset", label = "CFG_TAB_PR_MODRESET" },
	} },
	{ key = "modulectrl",   label = "CFG_CAT_MODULECTRL"   },  -- our stock-overrides hub
}

-- Shared by the five per-type HP-text dropdowns: one option list, five rows.
-- Exact values are optional. The current format falls back to percent.
local NP_HPTEXT_OPTIONS = {
	{ value = "current", label = "NP_OPT_CURRENT" },
	{ value = "none",    label = "CFG_NP_HPT_NONE" },
	{ value = "percent", label = "CFG_NP_HPT_PCT"  },
}

local GROUP_CLICK_ACTIONS = {
	{ value = "default", label = "GROUP_BIND_DEFAULT" },
	{ value = "select", label = "GROUP_BIND_SELECT" },
	{ value = "target", label = "GROUP_BIND_TARGET" },
	{ value = "menu", label = "GROUP_BIND_MENU" },
	{ value = "resurrect", label = "GROUP_BIND_RESURRECT" },
	{ value = "spell", label = "GROUP_BIND_SPELL" },
	{ value = "item", label = "GROUP_BIND_ITEM" },
	{ value = "disabled", label = "GROUP_BIND_DISABLED" },
}

Config.schema.rows = {
	-- General > General (ElvUI port)
	{ defaultValue = true, kind = "toggle",   category = "general", tab = "general", key = "loginMessage",      label = "CFG_LOGIN_MSG"     },
	{ defaultValue = 0, kind = "stepper",  category = "general", tab = "general", key = "decimalLength",     label = "CFG_DECIMAL_LEN",
	  min = 0, max = 3, step = 1 },
	{ defaultValue = 500, kind = "stepper",  category = "general", tab = "general", key = "tickMs",            label = "CFG_TICK_MS",
	  min = 250, max = 2000, step = 250 },
	{ defaultValue = "METRIC", kind = "dropdown", category = "general", tab = "general", key = "numberPrefixStyle", label = "CFG_NUM_PREFIX",
	  options = {
	    { value = "METRIC",  label = "CFG_NUMP_METRIC"  },
	    { value = "ENGLISH", label = "CFG_NUMP_ENGLISH" },
	    { value = "NONE",    label = "CFG_NUMP_NONE"    },
	  } },
	{ defaultValue = false, kind = "toggle",   category = "general", tab = "general", key = "autoAcceptInvite",  label = "CFG_AUTOACCEPT_INVITE" },
	-- Look of this very dialog (LibAce AceGUI theme). A theme applies to widgets
	-- built after the switch, so optCommit rebuilds the dialog on a change.
	{ defaultValue = "ElvUI", kind = "dropdown", category = "general", tab = "general", key = "aceTheme", label = "CFG_ACE_THEME",
	  options = {
	    { value = "ElvUI",   label = "CFG_ACE_THEME_ELVUI"   },
	    { value = "Tetra",   label = "CFG_ACE_THEME_TETRA"   },
	    { value = "Classic", label = "CFG_ACE_THEME_CLASSIC" },
	  } },
	{ defaultValue = true, kind = "toggle",   category = "general", tab = "general", key = "readyCheckFlash",   label = "CFG_READYCHECK_FLASH" },

	-- General > Fonts (Targeter-style font config — runtime apply via
	-- WidgetTextView:SetTextAttributes; rebuilds size from baseSize * scale)
	-- Stock Allods CSS (AllDefinedStyles.(WidgetCss).xdb) defines only three
	-- font names: AllodsFantasy, AllodsConsole, AllodsSystem. The previous
	-- list included Arial/Times/Bold which do NOT exist — SetFormat with
	-- those silently fell back to default, making the dropdown look broken.
	{ defaultValue = "AllodsFantasy", kind = "dropdown", category = "general", tab = "fonts", key = "uiFontName", label = "CFG_FONT_NAME",
	  options = {
	    { value = "AllodsFantasy", label = "CFG_FONT_FANTASY" },
	    { value = "AllodsConsole", label = "CFG_FONT_CONSOLE" },
	    { value = "AllodsSystem",  label = "CFG_FONT_SYSTEM"  },
	  } },
	{ defaultValue = 1.0, kind = "stepper", category = "general", tab = "fonts", key = "uiFontScale", label = "CFG_FONT_SCALE",
	  min = 0.7, max = 1.5, step = 0.05 },
	{ defaultValue = true, kind = "toggle",  category = "general", tab = "fonts", key = "uiFontShadow", label = "CFG_FONT_SHADOW" },

	-- UnitFrames > Общие (ElvUI port)
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "classColorHP",      label = "CFG_HP_CLASS"   },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "classColorName",    label = "CFG_NAME_CLASS" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showPet",           label = "CFG_SHOW_PET"   },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showToT",           label = "CFG_SHOW_TOT"   },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showParty",         label = "CFG_SHOW_PARTY" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "dimUnavailable",    label = "CFG_DIM_UNAVAIL" },
	{ defaultValue = 0.50, kind = "stepper",  category = "unitframes", tab = "general", key = "dimUnavailableAlpha", label = "CFG_DIM_UNAVAIL_A",
	  min = 20, max = 100, step = 5 },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showThreat",        label = "CFG_THREAT"     },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showAbsorb",        label = "CFG_ABSORB"     },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "combatIndicator",   label = "CFG_COMBAT_IND" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showLeaderMarker",  label = "CFG_LEADER_MARK" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "auraWatchEnabled",  label = "CFG_AURAWATCH" },
	{ defaultValue = {}, kind = "listbtn",  category = "unitframes", tab = "general", key = "auraWatchList",     label = "CFG_AURAWATCH_LIST" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "showLevel",         label = "CFG_SHOW_LEVEL"  },
	{ defaultValue = false, kind = "toggle",   category = "unitframes", tab = "general", key = "showPortraits",     label = "CFG_PORTRAITS" },
	{ defaultValue = "current_max", kind = "dropdown", category = "unitframes", tab = "general", key = "textFormat",        label = "CFG_TEXT_FMT",
	  options = {
	    { value = "current_max",  label = "CFG_FMT_CUR_MAX" },
	    { value = "current_only", label = "CFG_FMT_CUR"     },
	    { value = "percent",      label = "CFG_FMT_PCT"     },
	  } },
	{ defaultValue = 10, kind = "stepper",  category = "unitframes", tab = "general", key = "maxBuffs",          label = "CFG_BUFFS",
	  min = 1, max = 30, step = 1 },
	{ defaultValue = true, kind = "toggle",   category = "classPanels", tab = "general", key = "classBarShowCount", label = "CFG_CLASSBAR_COUNT" },
	{ defaultValue = false, kind = "toggle",   category = "classPanels", tab = "general", key = "classBarChrome",    label = "CFG_CLASSBAR_CHROME" },
	{ defaultValue = 80, kind = "stepper",  category = "classPanels", tab = "general", key = "classBarPipWidth",  label = "CFG_CLASSBAR_WIDTH",  min = 20, max = 200, step = 4 },
	{ defaultValue = 18, kind = "stepper",  category = "classPanels", tab = "general", key = "classBarPipHeight", label = "CFG_CLASSBAR_HEIGHT", min = 8,  max = 48,  step = 2 },
	{ defaultValue = 11, kind = "stepper",  category = "classPanels", tab = "general", key = "classBarFontSize",  label = "CFG_CLASSBAR_FONT",   min = 6,  max = 24,  step = 1 },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "general", key = "smoothbars",        label = "CFG_SMOOTH_BARS"     },

	-- UnitFrames > Одиночные юниты (per-unit sub-tabs: player/target/pet/tot)
	-- Player
	{ defaultValue = true, kind = "toggle",  category = "unitframes", tab = "single", unit = "player", key = "showPlayer",     label = "CFG_UF_SHOW_PLAYER" },
	{ defaultValue = 300, kind = "stepper", category = "unitframes", tab = "single", unit = "player", key = "playerFrameW",   label = "CFG_UF_PLAYERW",
	  min = 200, max = 500, step = 10 },
	{ defaultValue = "LEFT", kind = "dropdown",category = "unitframes", tab = "single", unit = "player", key = "portraitSidePlayer", label = "CFG_PORTRAIT_SIDE",
	  options = {
	    { value = "LEFT",  label = "CFG_SIDE_LEFT"  },
	    { value = "RIGHT", label = "CFG_SIDE_RIGHT" },
	  } },
	{ defaultValue = false, kind = "toggle",  category = "unitframes", tab = "single", unit = "player", key = "portraits3DPlayer",      label = "CFG_PORTRAITS_3D" },
	{ defaultValue = 4.0, kind = "stepper", category = "unitframes", tab = "single", unit = "player", key = "portraits3DPlayerScale", label = "CFG_PORTRAITS_3D_SCALE",
	  min = 1.0, max = 8.0, step = 0.5 },
	{ defaultValue = -6.0, kind = "stepper", category = "unitframes", tab = "single", unit = "player", key = "portraits3DPlayerPosZ",  label = "CFG_PORTRAITS_3D_POSZ",
	  min = -10.0, max = 0.0, step = 0.5 },
	-- Target
	{ defaultValue = false, kind = "toggle",  category = "unitframes", tab = "single", unit = "target", key = "useStockTarget", label = "CFG_USE_STOCK_TARGET" },
	{ defaultValue = 300, kind = "stepper", category = "unitframes", tab = "single", unit = "target", key = "targetFrameW",   label = "CFG_UF_TARGETW",
	  min = 200, max = 500, step = 10 },
	{ defaultValue = "LEFT", kind = "dropdown",category = "unitframes", tab = "single", unit = "target", key = "portraitSideTarget", label = "CFG_PORTRAIT_SIDE",
	  options = {
	    { value = "LEFT",  label = "CFG_SIDE_LEFT"  },
	    { value = "RIGHT", label = "CFG_SIDE_RIGHT" },
	  } },
	{ defaultValue = false, kind = "toggle",  category = "unitframes", tab = "single", unit = "target", key = "portraits3DTarget",      label = "CFG_PORTRAITS_3D" },
	-- Pet
	{ kind = "toggle",  category = "unitframes", tab = "single", unit = "pet", key = "showPet",       label = "CFG_SHOW_PET" },
	{ defaultValue = 200, kind = "stepper", category = "unitframes", tab = "single", unit = "pet", key = "petFrameW",     label = "CFG_UF_PETW",
	  min = 150, max = 400, step = 10 },
	{ defaultValue = "LEFT", kind = "dropdown",category = "unitframes", tab = "single", unit = "pet", key = "portraitSidePet", label = "CFG_PORTRAIT_SIDE",
	  options = {
	    { value = "LEFT",  label = "CFG_SIDE_LEFT"  },
	    { value = "RIGHT", label = "CFG_SIDE_RIGHT" },
	  } },
	-- ToT (Цель цели)
	{ kind = "toggle",  category = "unitframes", tab = "single", unit = "tot", key = "showToT",       label = "CFG_SHOW_TOT" },
	{ defaultValue = 200, kind = "stepper", category = "unitframes", tab = "single", unit = "tot", key = "totFrameW",     label = "CFG_UF_TOTW",
	  min = 150, max = 400, step = 10 },
	{ defaultValue = "LEFT", kind = "dropdown",category = "unitframes", tab = "single", unit = "tot", key = "portraitSideToT", label = "CFG_PORTRAIT_SIDE",
	  options = {
	    { value = "LEFT",  label = "CFG_SIDE_LEFT"  },
	    { value = "RIGHT", label = "CFG_SIDE_RIGHT" },
	  } },

	-- UnitFrames > Group
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameShowSelf", label = "GROUP_OPT_SELF" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupSmartResOutOfCombat", label = "GROUP_SMART_RES_OUT" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupSmartResCombat", label = "GROUP_SMART_RES_COMBAT" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameHorizontal", label = "GROUP_OPT_HORIZONTAL" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameDetails", label = "GROUP_OPT_DETAILS" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameDistance", label = "GROUP_OPT_DISTANCE" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameArrow", label = "GROUP_OPT_ARROW" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameClass", label = "GROUP_OPT_CLASS" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameShard", label = "GROUP_OPT_SHARD" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameMana", label = "GROUP_OPT_MANA" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameHP", label = "GROUP_OPT_HP" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameAbsorb", label = "GROUP_OPT_ABSORB" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameWounds", label = "GROUP_OPT_WOUNDS" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupFrameTarget", label = "GROUP_OPT_TARGET" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupCustomizeAuras", label = "GROUP_OPT_AURAS" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraImportant", label = "GROUP_OPT_IMPORTANT" },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraDispel", label = "GROUP_OPT_DISPEL" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraAllDebuffs", label = "GROUP_OPT_DEBUFFS" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraSystem", label = "GROUP_OPT_SYSTEM" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraControl", label = "GROUP_OPT_CONTROL" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraSlows", label = "GROUP_OPT_SLOWS" },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "group", key = "groupAuraTimers", label = "GROUP_OPT_TIMERS" },
	{ defaultValue = 200, kind = "stepper", category = "unitframes", tab = "group", key = "groupPartyWidth", label = "GROUP_OPT_PARTY_WIDTH", min = 100, max = 320, step = 5 },
	{ defaultValue = 36, kind = "stepper", category = "unitframes", tab = "group", key = "groupPartyHeight", label = "GROUP_OPT_PARTY_HEIGHT", min = 36, max = 100, step = 2 },
	{ defaultValue = 130, kind = "stepper", category = "unitframes", tab = "group", key = "groupRaidWidth", label = "GROUP_OPT_RAID_WIDTH", min = 100, max = 320, step = 5 },
	{ defaultValue = 38, kind = "stepper", category = "unitframes", tab = "group", key = "groupRaidHeight", label = "GROUP_OPT_RAID_HEIGHT", min = 38, max = 100, step = 2 },
	{ defaultValue = 0, kind = "stepper", category = "unitframes", tab = "group", key = "groupFrameRange", label = "GROUP_OPT_RANGE", min = 0, max = 100, step = 1 },
	{ defaultValue = 16, kind = "stepper", category = "unitframes", tab = "group", key = "groupAuraSize", label = "GROUP_OPT_SIZE", min = 10, max = 32, step = 1 },
	{ defaultValue = 1, kind = "stepper", category = "unitframes", tab = "group", key = "groupAuraOpacity", label = "GROUP_OPT_ALPHA", min = 10, max = 100, step = 5 },
	{ defaultValue = {}, kind = "listbtn", category = "unitframes", tab = "group", key = "groupAuraList", label = "GROUP_OPT_LIST" },
	{ defaultValue = true, kind = "toggle",  category = "unitframes", tab = "group", key = "dispelHighlight",    label = "CFG_DISPEL_HL" },
	{ defaultValue = false, kind = "toggle",  category = "unitframes", tab = "group", key = "showPortraitsParty", label = "CFG_PORTRAITS_PARTY" },
	{ defaultValue = "LEFT", kind = "dropdown",category = "unitframes", tab = "group", key = "portraitSideParty",  label = "CFG_PORTRAIT_SIDE",
	  options = {
	    { value = "LEFT",  label = "CFG_SIDE_LEFT"  },
	    { value = "RIGHT", label = "CFG_SIDE_RIGHT" },
	  } },

	-- UnitFrames > Полоса заклинаний
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "cast", key = "showPlayerCast", label = "CFG_PCAST"        },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "cast", key = "showTargetCast", label = "CFG_TCAST"        },
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "cast", key = "interruptCastOnEsc", label = "CFG_ESC_INTERRUPT" },

	-- UnitFrames > Цвета (full ElvUI port)
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "colors", key = "hpGradient",  label = "CFG_HP_GRADIENT"       },
	{ defaultValue = { r = 0.20, g = 0.80, b = 0.25, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "hpGeneric",   label = "CFG_COL_HP"            },
	{ defaultValue = { r = 0.20, g = 0.45, b = 0.85, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "mpMana",      label = "CFG_COL_MP_MANA"       },
	{ defaultValue = { r = 1.00, g = 0.85, b = 0.00, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "mpEnergy",    label = "CFG_COL_MP_ENERGY"     },
	{ defaultValue = { r = 0.95, g = 0.80, b = 0.20, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "cast",        label = "CFG_COL_CAST"          },
	{ defaultValue = { r = 0.60, g = 0.60, b = 0.60, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "castFreeze",  label = "CFG_COL_CAST_FREEZE"   },
	{ defaultValue = { r = 1.00, g = 1.00, b = 1.00, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "buffPositive",label = "CFG_COL_BUFF_POSITIVE" },
	{ defaultValue = { r = 0.35, g = 0.35, b = 0.35, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "deadFill",    label = "CFG_COL_DEAD"          },
	{ defaultValue = { r = 0.40, g = 0.40, b = 0.50, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "farFill",     label = "CFG_COL_FAR"           },
	{ defaultValue = { r = 0.25, g = 0.25, b = 0.25, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "offlineFill", label = "CFG_COL_OFFLINE"       },
	{ defaultValue = { r = 0.90, g = 0.20, b = 0.20, a = 0.85 }, kind = "color",  category = "unitframes", tab = "colors", key = "threatHigh",  label = "CFG_COL_THREAT"        },
	{ defaultValue = { r = 0.00, g = 0.00, b = 0.00, a = 0.30 }, kind = "color",  category = "unitframes", tab = "colors", key = "groupBg",     label = "CFG_COL_GROUPBG"       },
	{ defaultValue = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 }, kind = "color",  category = "unitframes", tab = "colors", key = "barBg",       label = "CFG_COL_BAR_BG"        },
	{ defaultValue = { r = 1.00, g = 1.00, b = 0.00, a = 0.50 }, kind = "color",  category = "unitframes", tab = "colors", key = "absorb",      label = "CFG_COL_ABSORB"        },
	{ defaultValue = { r = 1.00, g = 0.92, b = 0.60, a = 1.00 }, kind = "color",  category = "unitframes", tab = "colors", key = "invulnerable",label = "CFG_COL_INVULN"        },

	-- Nameplates > Общие
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "general", key = "nameplatesEnabled", label = "CFG_NP_ENABLED" },
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "general", key = "npHideStockOvertips", label = "CFG_NP_HIDE_STOCK" },
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "general", key = "npShowName",        label = "CFG_NP_NAME" },
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "general", key = "npShowLevel",       label = "CFG_NP_LEVEL" },
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "general", key = "npQualityMark",     label = "CFG_NP_QUALITY" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npQualityBadge", label = "NP_QUALITYBADGE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npClassBadge", label = "NP_CLASSBADGE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npRoleBadge", label = "NP_ROLEBADGE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npGuild", label = "NP_GUILD" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npTitle", label = "NP_TITLE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npOwner", label = "NP_OWNER" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npWarFlag", label = "NP_WARFLAG" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "general", key = "npTeam", label = "NP_TEAM" },
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "general", key = "npBackdropFromFill",  label = "CFG_NP_BACKDROP" },
	{ defaultValue = 1.25, kind = "stepper", category = "nameplates", tab = "general", key = "npBossScale",       label = "CFG_NP_BOSS_SCALE",
	  min = 1, max = 1.75, step = 0.05 },
	{ defaultValue = 100, kind = "stepper", category = "nameplates", tab = "general", key = "npMaxCount",        label = "CFG_NP_MAX",
	  min = 10, max = 100, step = 5 },
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "general", key = "npSample", label = "NP_SAMPLE", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "casting", label = "NP_OPT_CASTING" }, { value = "control", label = "NP_OPT_CONTROL" }, { value = "aggro", label = "NP_OPT_AGGRO" }, { value = "hover", label = "NP_OPT_HOVER" } } },
	{ kind = "action", category = "nameplates", tab = "general", key = "npPreview", label = "NP_PREVIEW", handler = function() NP.NpPreviewEditor() end },

	-- Nameplates > Заклинания
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "cast", key = "npShowCast",        label = "CFG_NP_CAST" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastTargetOnly", label = "NP_CASTTARGETONLY" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastName", label = "NP_CASTNAME" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastTimer", label = "NP_CASTTIMER" },
	{ defaultValue = "off", kind = "dropdown", category = "nameplates", tab = "cast", key = "npCastIcon", label = "NP_CASTICON", options = {
		{ value = "off", label = "NP_OPT_OFF" }, { value = "left", label = "NP_OPT_LEFT" }, { value = "right", label = "NP_OPT_RIGHT" } } },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastReplace", label = "NP_CASTREPLACE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastVictim", label = "NP_CASTVICTIM" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastChannel", label = "NP_CASTCHANNEL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastSpark", label = "NP_CASTSPARK" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "cast", key = "npCastRecover", label = "NP_CASTRECOVER" },
	{ defaultValue = 5, kind = "stepper", category = "nameplates", tab = "cast", key = "npCastHeight", label = "NP_CASTHEIGHT", min = 3, max = 24, step = 1 },
	{ defaultValue = 100, kind = "stepper", category = "nameplates", tab = "cast", key = "npCastWidth", label = "NP_CASTWIDTH", min = 50, max = 130, step = 5 },
	{ defaultValue = 3, kind = "stepper", category = "nameplates", tab = "cast", key = "npCastGap", label = "NP_CASTGAP", min = 0, max = 14, step = 1 },
	{ defaultValue = 12, kind = "stepper", category = "nameplates", tab = "cast", key = "npCastFont", label = "NP_CASTFONT", min = 9, max = 20, step = 1 },
	{ defaultValue = 1, kind = "stepper", category = "nameplates", tab = "cast", key = "npCastScale", label = "NP_CASTSCALE", min = 1, max = 1.5, step = 0.05 },
	{ defaultValue = "", kind = "input", category = "nameplates", tab = "cast", key = "npCastList", label = "NP_CASTLIST" },

	-- Nameplates > Эффекты
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "effects", key = "npShowDebuffs",     label = "CFG_NP_DEBUFFS" },
	{ defaultValue = 4, kind = "stepper", category = "nameplates", tab = "effects", key = "npMaxDebuffs",      label = "CFG_NP_DEBUFFS_MAX",
	  min = 1, max = 12, step = 1 },
	{ defaultValue = 16, kind = "stepper", category = "nameplates", tab = "effects", key = "npDebuffSize",      label = "CFG_NP_DEBUFFS_SIZE",
	  min = 12, max = 32, step = 2 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "effects", key = "npAuraEvents", label = "NP_AURAEVENTS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "effects", key = "npAuraTimers", label = "NP_AURATIMERS" },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "effects", key = "npAuraExpire", label = "NP_AURAEXPIRE", min = 0, max = 15, step = 1 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "effects", key = "npAuraBuffs", label = "NP_AURABUFFS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "effects", key = "npAuraNames", label = "NP_AURANAMES" },
	{ defaultValue = 4, kind = "stepper", category = "nameplates", tab = "effects", key = "npAuraPerRow", label = "NP_AURAPERROW", min = 1, max = 12, step = 1 },
	{ defaultValue = "left", kind = "dropdown", category = "nameplates", tab = "effects", key = "npAuraAlign", label = "NP_AURAALIGN", options = {
		{ value = "left", label = "NP_OPT_LEFT" }, { value = "center", label = "NP_OPT_CENTER" }, { value = "right", label = "NP_OPT_RIGHT" } } },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "effects", key = "npAuraReverse", label = "NP_AURAREVERSE" },

	-- Nameplates > Фильтры аур
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "filters", key = "npDebuffsOnlyMine", label = "CFG_NP_DEBUFFS_MINE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "filters", key = "npAuraControl", label = "NP_AURACONTROL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "filters", key = "npAuraSlows", label = "NP_AURASLOWS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "filters", key = "npAuraMagic", label = "NP_AURAMAGIC" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "filters", key = "npAuraImportant", label = "NP_AURAIMPORTANT" },
	{ defaultValue = "all", kind = "dropdown", category = "nameplates", tab = "filters", key = "npAuraSource", label = "NP_AURASOURCE", options = {
		{ value = "all", label = "NP_OPT_ALL" }, { value = "mine", label = "NP_OPT_MINE" } } },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "filters", key = "npAuraTime", label = "NP_AURATIME", min = 0, max = 300, step = 5 },
	{ defaultValue = "", kind = "input", category = "nameplates", tab = "filters", key = "npAuraList", label = "NP_AURALIST" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "filters", key = "npAuraStrict", label = "NP_AURASTRICT" },
	{ defaultValue = "", kind = "input", category = "nameplates", tab = "filters", key = "npAuraBlock", label = "NP_AURABLOCK" },
	{ defaultValue = "", kind = "input", category = "nameplates", tab = "filters", key = "npAuraDefense", label = "NP_AURADEFENSE" },

	-- Nameplates > Здоровье
	{ defaultValue = 40, kind = "stepper", category = "nameplates", tab = "health", key = "npLowHealthPct",      label = "CFG_NP_LOW_PCT",
	  min = 0, max = 99, step = 5 },
	{ defaultValue = 20, kind = "stepper", category = "nameplates", tab = "health", key = "npCriticalHealthPct", label = "CFG_NP_CRIT_PCT",
	  min = 0, max = 99, step = 5 },
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "health", key = "npCutaway", profileKey = "npCutawayEnabled", label = "CFG_NP_CUTAWAY" },
	{ defaultValue = 400, kind = "stepper", category = "nameplates", tab = "health", key = "npCutawayMs",         label = "CFG_NP_CUTAWAY_MS",
	  min = 100, max = 1000, step = 50 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npAbsorb", label = "NP_ABSORB" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npInvulnerable", label = "NP_INVULNERABLE" },
	{ defaultValue = "", kind = "input", category = "nameplates", tab = "health", key = "npThresholds", label = "NP_THRESHOLDS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npHideFull", label = "NP_HIDEFULL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npHpInside", label = "NP_HPINSIDE" },
	{ defaultValue = 12, kind = "stepper", category = "nameplates", tab = "health", key = "npHpFont", label = "NP_HPFONT", min = 9, max = 20, step = 1 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npHpSmooth", label = "NP_HPSMOOTH" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npCriticalGlow", label = "NP_CRITICALGLOW" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npMana", label = "NP_MANA" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npClassResources", label = "NP_CLASSRESOURCES" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "health", key = "npDistance", label = "NP_DISTANCE" },

	-- Nameplates > Видимость
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "visibility", key = "npWorld", label = "NP_WORLD", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "hostile", label = "NP_OPT_HOSTILE" }, { value = "group", label = "NP_OPT_GROUP" }, { value = "combat", label = "NP_OPT_COMBAT" }, { value = "names", label = "NP_OPT_NAMES" } } },
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "visibility", key = "npParty", label = "NP_PARTY", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "hostile", label = "NP_OPT_HOSTILE" }, { value = "group", label = "NP_OPT_GROUP" }, { value = "combat", label = "NP_OPT_COMBAT" }, { value = "names", label = "NP_OPT_NAMES" } } },
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "visibility", key = "npRaid", label = "NP_RAID", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "hostile", label = "NP_OPT_HOSTILE" }, { value = "group", label = "NP_OPT_GROUP" }, { value = "combat", label = "NP_OPT_COMBAT" }, { value = "names", label = "NP_OPT_NAMES" } } },
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "visibility", key = "npBattle", label = "NP_BATTLE", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "hostile", label = "NP_OPT_HOSTILE" }, { value = "group", label = "NP_OPT_GROUP" }, { value = "combat", label = "NP_OPT_COMBAT" }, { value = "names", label = "NP_OPT_NAMES" } } },
	{ defaultValue = "normal", kind = "dropdown", category = "nameplates", tab = "visibility", key = "npInCombat", label = "NP_INCOMBAT", options = {
		{ value = "normal", label = "NP_OPT_NORMAL" }, { value = "hostile", label = "NP_OPT_HOSTILE" }, { value = "group", label = "NP_OPT_GROUP" }, { value = "names", label = "NP_OPT_NAMES" } } },
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "visibility", key = "npCombatOnly",       label = "CFG_NP_COMBAT_ONLY" },
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "visibility", key = "npHideFriendlyPets", label = "CFG_NP_HIDE_FR_PETS" },
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "visibility", key = "npHideEnemyPets",    label = "CFG_NP_HIDE_EN_PETS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npHideSummons", label = "NP_HIDESUMMONS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npHideCritters", label = "NP_HIDECRITTERS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npGroupOnly", label = "NP_GROUPONLY" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npInjured", label = "NP_INJURED" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npPersonal", label = "NP_PERSONAL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npPrioritizeCast", label = "NP_PRIORITIZECAST" },
	{ defaultValue = 45, kind = "stepper", category = "nameplates", tab = "visibility", key = "npMaxDistance",     label = "CFG_NP_DIST",
	  min = 20, max = 100, step = 5 },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "visibility", key = "npFarName", label = "NP_FARNAME", min = 0, max = 100, step = 5 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npFadeDistance", label = "NP_FADEDISTANCE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "visibility", key = "npReduceOverlap", label = "NP_REDUCEOVERLAP" },
	{ defaultValue = 1, kind = "stepper", category = "nameplates", tab = "visibility", key = "npOffset", label = "NP_OFFSET", min = 0, max = 3, step = 0.1 },

	-- Nameplates > Оформление
	{ defaultValue = 16, kind = "stepper", category = "nameplates", tab = "style", key = "npNameFont", label = "NP_NAMEFONT", min = 10, max = 24, step = 1 },
	{ defaultValue = "center", kind = "dropdown", category = "nameplates", tab = "style", key = "npNameAlign", label = "NP_NAMEALIGN", options = {
		{ value = "left", label = "NP_OPT_LEFT" }, { value = "center", label = "NP_OPT_CENTER" }, { value = "right", label = "NP_OPT_RIGHT" } } },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "style", key = "npNameOffset", label = "NP_NAMEOFFSET", min = -8, max = 8, step = 1 },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "style", key = "npHpOffset", label = "NP_HPOFFSET", min = -8, max = 8, step = 1 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "style", key = "npNameInside", label = "NP_NAMEINSIDE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "style", key = "npScaleText", label = "NP_SCALETEXT" },
	{ defaultValue = "flat", kind = "dropdown", category = "nameplates", tab = "style", key = "npTexture", label = "NP_TEXTURE", options = {
		{ value = "flat", label = "NP_OPT_FLAT" }, { value = "shine", label = "NP_OPT_SHINE" }, { value = "stripes", label = "NP_OPT_STRIPES" } } },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "style", key = "npBorder", label = "NP_BORDER", min = 0, max = 4, step = 1 },
	{ defaultValue = 1, kind = "stepper", category = "nameplates", tab = "style", key = "npNormalScale", label = "NP_NORMALSCALE", min = 0.5, max = 1.5, step = 0.05 },
	{ defaultValue = 1, kind = "stepper", category = "nameplates", tab = "style", key = "npSmallScale", label = "NP_SMALLSCALE", min = 0.5, max = 1.5, step = 0.05 },
	{ defaultValue = 0, kind = "stepper", category = "nameplates", tab = "style", key = "npAuraOffset", label = "NP_AURAOFFSET", min = -32, max = 32, step = 1 },

	-- Nameplates > Цвета
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "colors", key = "npClassColors",  label = "CFG_NP_CLASSCOLORS" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "colors", key = "npLevelDiffColor", label = "CFG_NP_LEVELDIFF" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "colors", key = "npAllyColors", label = "NP_ALLYCOLORS" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "colors", key = "npGuildColor", label = "NP_GUILDCOLOR" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "colors", key = "npTappedColor",   label = "CFG_NP_TAPPED" },
	{ defaultValue = { r = 0.55, g = 0.55, b = 0.55, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npTapped",       label = "CFG_NP_COL_TAPPED" },
	{ defaultValue = { r = 1.00, g = 0.00, b = 0.00, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npEnemy",        label = "CFG_NP_COL_ENEMY" },
	{ defaultValue = { r = 1.00, g = 1.00, b = 0.00, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npNeutral",      label = "CFG_NP_COL_NEUTRAL" },
	{ defaultValue = { r = 0.00, g = 1.00, b = 0.00, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npFriendly",     label = "CFG_NP_COL_FRIENDLY" },
	{ defaultValue = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 }, kind = "color",  category = "nameplates", tab = "colors", key = "npBarBg",        label = "CFG_NP_COL_BARBG" },
	{ defaultValue = { r = 0.290, g = 0.788, b = 0.902, a = 1 }, kind = "color", category = "nameplates", tab = "colors", key = "npAllyTint", label = "NP_ALLYTINT" },
	{ defaultValue = { r = 0.549, g = 0.855, b = 0.412, a = 1 }, kind = "color", category = "nameplates", tab = "colors", key = "npGuildTint", label = "NP_GUILDTINT" },
	{ defaultValue = { r = 1.00, g = 0.82, b = 0.00, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npHealthLow",    label = "CFG_NP_COL_LOW"   },
	{ defaultValue = { r = 0.90, g = 0.10, b = 0.10, a = 1.00 }, kind = "color",  category = "nameplates", tab = "colors", key = "npHealthCrit",   label = "CFG_NP_COL_CRIT"  },
	{ defaultValue = { r = 1.00, g = 1.00, b = 1.00, a = 0.90 }, kind = "color",  category = "nameplates", tab = "colors", key = "npTargetBorder",     label = "CFG_NP_COL_TGT" },
	{ defaultValue = { r = 0.80, g = 0.80, b = 0.30, a = 0.90 }, kind = "color",  category = "nameplates", tab = "colors", key = "npHoverBorder",      label = "CFG_NP_COL_HOVER" },
	{ defaultValue = { r = 1.000, g = 0.349, b = 0.161, a = 1 }, kind = "color", category = "nameplates", tab = "colors", key = "npDanger", label = "NP_DANGER" },
	{ defaultValue = { r = 0.278, g = 0.867, b = 0.914, a = 1 }, kind = "color", category = "nameplates", tab = "colors", key = "npChannel", label = "NP_CHANNEL" },
	{ defaultValue = { r = 1.00, g = 1.00, b = 1.00, a = 0.55 }, kind = "color",  category = "nameplates", tab = "colors", key = "npCutaway",      label = "CFG_NP_COL_CUTAWAY" },
	{ defaultValue = { r = 0.125, g = 0.149, b = 0.192, a = 1 }, kind = "color", category = "nameplates", tab = "colors", key = "npOutline", label = "NP_OUTLINE" },

	-- Nameplates > Цель
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npTargetAlwaysShow", label = "CFG_NP_TGT_ALWAYS" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npTargetFullPlate",  label = "CFG_NP_TGT_FULL" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npTargetHighlight",  label = "CFG_NP_TGT_HILITE" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npHoverHighlight",   label = "CFG_NP_HOVER" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npTargetRim", label = "NP_TARGETRIM" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npHoverRim", label = "NP_HOVERRIM" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npTargetWash", label = "NP_TARGETWASH" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npHoverWash", label = "NP_HOVERWASH" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npHoverBright", label = "NP_HOVERBRIGHT" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npNameTarget", label = "NP_NAMETARGET" },
	{ defaultValue = 1.15, kind = "stepper", category = "nameplates", tab = "target", key = "npTargetScale",    label = "CFG_NP_TGT_SCALE",
	  min = 1, max = 1.75, step = 0.05 },
	{ defaultValue = 2, kind = "stepper", category = "nameplates", tab = "target", key = "npTargetGlowSize",  label = "CFG_NP_GLOW_SIZE",
	  min = 2, max = 6, step = 1 },
	{ defaultValue = "off", kind = "dropdown", category = "nameplates", tab = "target", key = "npArrows", label = "NP_ARROWS", options = {
		{ value = "off", label = "NP_OPT_OFF" }, { value = "top", label = "NP_OPT_TOP" }, { value = "sides", label = "NP_OPT_SIDES" }, { value = "both", label = "NP_OPT_BOTH" } } },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npArrowClass", label = "NP_ARROWCLASS" },
	{ defaultValue = 12, kind = "stepper", category = "nameplates", tab = "target", key = "npArrowSize", label = "NP_ARROWSIZE", min = 8, max = 24, step = 2 },
	{ defaultValue = 3, kind = "stepper", category = "nameplates", tab = "target", key = "npArrowGap", label = "NP_ARROWGAP", min = 0, max = 12, step = 1 },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npSmoothTarget", label = "NP_SMOOTHTARGET" },
	{ defaultValue = true, kind = "toggle", category = "nameplates", tab = "target", key = "npFadeIn",          label = "CFG_NP_FADE_IN" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npDimOthers",        label = "CFG_NP_DIM" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "target", key = "npDimWithTarget", label = "NP_DIMWITHTARGET" },
	{ defaultValue = 0.55, kind = "stepper", category = "nameplates", tab = "target", key = "npDimAlpha",        label = "CFG_NP_DIM_ALPHA",
	  min = 10, max = 100, step = 5 },

	-- Nameplates > Агро
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "threat", key = "npThreat",            label = "CFG_NP_THREAT" },
	{ defaultValue = false, kind = "toggle",  category = "nameplates", tab = "threat", key = "npThreatTank",        label = "CFG_NP_THREAT_TANK" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npAttackers", label = "NP_ATTACKERS" },
	{ defaultValue = "fill", kind = "dropdown", category = "nameplates", tab = "threat", key = "npThreatMode", label = "NP_THREATMODE", options = {
		{ value = "fill", label = "NP_OPT_FILL" }, { value = "border", label = "NP_OPT_BORDER" }, { value = "name", label = "NP_OPT_NAME" } } },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npThreatName", label = "NP_THREATNAME" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npThreatGroup", label = "NP_THREATGROUP" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npThreatAuto", label = "NP_THREATAUTO" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npThreatRoles", label = "NP_THREATROLES" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "threat", key = "npThreatPet", label = "NP_THREATPET" },
	{ defaultValue = 1, kind = "stepper", category = "nameplates", tab = "threat", key = "npThreatScale", label = "NP_THREATSCALE", min = 1, max = 1.5, step = 0.05 },
	{ defaultValue = { r = 1.00, g = 0.30, b = 0.10, a = 1.00 }, kind = "color",  category = "nameplates", tab = "threat", key = "npThreatBad",   label = "CFG_NP_COL_THREAT_BAD" },
	{ defaultValue = { r = 0.30, g = 0.90, b = 0.30, a = 1.00 }, kind = "color",  category = "nameplates", tab = "threat", key = "npThreatGood",  label = "CFG_NP_COL_THREAT_GOOD" },

	-- Nameplates > Задания и службы
	{ defaultValue = true, kind = "toggle",  category = "nameplates", tab = "quests", key = "npShowQuestMark",   label = "CFG_NP_QUEST_MARK" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npObjective", label = "NP_OBJECTIVE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npQuestCount", label = "NP_QUESTCOUNT" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npQuestType", label = "NP_QUESTTYPE" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npQuestCurrent", label = "NP_QUESTCURRENT" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npQuestPriority", label = "NP_QUESTPRIORITY" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npQuestColor", label = "NP_QUESTCOLOR" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npHideTrader", label = "NP_HIDETRADER" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npHideMail", label = "NP_HIDEMAIL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npHidePortal", label = "NP_HIDEPORTAL" },
	{ defaultValue = false, kind = "toggle", category = "nameplates", tab = "quests", key = "npHideServices", label = "NP_HIDESERVICES" },
	{ defaultValue = { r = 0.918, g = 0.737, b = 0.275, a = 1 }, kind = "color", category = "nameplates", tab = "quests", key = "npQuestTint", label = "NP_QUESTTINT" },

	-- Nameplates > Наборы и перенос
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionMINIMAL", label = "NP_ACTIONMINIMAL", handler = function() Config.NpAction( "MINIMAL" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionCLASSIC", label = "NP_ACTIONCLASSIC", handler = function() Config.NpAction( "CLASSIC" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionCONTRAST", label = "NP_ACTIONCONTRAST", handler = function() Config.NpAction( "CONTRAST" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionTANK", label = "NP_TANK", half=true, handler = function() Config.NpAction( "TANK" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionHEAL", label = "NP_HEAL", half=true, handler = function() Config.NpAction( "HEAL" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionPVP", label = "NP_PVP", half=true, handler = function() Config.NpAction( "PVP" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionWORLD_MODE", label = "NP_WORLD_MODE", half=true, handler = function() Config.NpAction( "WORLD_MODE" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionUNDO", label = "NP_UNDO", handler = function() Config.NpAction( "UNDO" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionEXPORT", label = "NP_EXPORT", half=true, handler = function() Config.NpAction( "EXPORT" ) end },
	{ kind = "action", category = "nameplates", tab = "presets", key = "npActionIMPORT", label = "NP_IMPORT", half=true, handler = function() Config.NpAction( "IMPORT" ) end },

	-- UnitFrames > Радиус
	-- one threshold and one alpha for the target frame and the party/raid slots
	{ defaultValue = true, kind = "toggle", category = "unitframes", tab = "range", key = "rangeFadeTarget",  label = "CFG_UF_RANGEFADE"  },
	{ defaultValue = false, kind = "toggle", category = "unitframes", tab = "range", key = "rangeFadeEnabled", label = "CFG_RANGE_FADE"    },
	{ defaultValue = 40, kind = "stepper",category = "unitframes", tab = "range", key = "rangeFadeDistance", label = "CFG_UF_RANGEDIST",
	  min = 10, max = 120, step = 5 },
	{ defaultValue = 0.55, kind = "stepper",category = "unitframes", tab = "range", key = "rangeFadeAlpha",   label = "CFG_RANGE_ALPHA",
	  min = 10, max = 100, step = 5 },

	-- UnitFrames > Aura Bars (Player): independent per-stack settings.
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "player", key = "showPlayerPvpFlag",          label = "CFG_PVPFLAG_SHOW" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "player", key = "showPlayerBuffs",            label = "CFG_BUFFS_SHOW" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "player", key = "showPlayerAuraBars",         label = "CFG_AB_SHOW" },
	{ defaultValue = 8, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerMax",           label = "CFG_AB_MAX",     min = 1,   max = 30,    step = 1  },
	{ defaultValue = 18, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerHeight",        label = "CFG_AB_HEIGHT",  min = 10,  max = 30,    step = 1  },
	{ defaultValue = 200, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerWidth",         label = "CFG_AB_WIDTH",   min = 100, max = 400,   step = 10 },
	{ defaultValue = 2, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerSpacing",       label = "CFG_AB_SPACING", min = 0,   max = 10,    step = 1  },
	{ defaultValue = 0, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerMinDuration",   label = "CFG_AB_MIN_DUR", min = 0,   max = 3600,  step = 1  },
	{ defaultValue = 0, kind = "stepper",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerMaxDuration",   label = "CFG_AB_MAX_DUR", min = 0,   max = 86400, step = 60 },
	{ defaultValue = false, kind = "toggle",   category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerAbbrev",        label = "CFG_AB_ABBREV"   },
	{ defaultValue = false, kind = "toggle",   category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerReverseFill",   label = "CFG_AB_REVERSE"  },
	{ defaultValue = "TIME_DESC", kind = "dropdown", category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerSortMethod",    label = "CFG_AB_SORT",
	  options = {
		{ value = "TIME_DESC", label = "CFG_AB_SORT_TIME_DESC" },
		{ value = "TIME_ASC",  label = "CFG_AB_SORT_TIME_ASC"  },
		{ value = "NAME",      label = "CFG_AB_SORT_NAME"      },
		{ value = "INDEX",     label = "CFG_AB_SORT_INDEX"     },
	  } },
	{ defaultValue = "POSITIVE", kind = "dropdown", category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerFilter",        label = "CFG_AB_FILTER",
	  options = {
		{ value = "POSITIVE", label = "CFG_AB_FILTER_POSITIVE" },
		{ value = "NEGATIVE", label = "CFG_AB_FILTER_NEGATIVE" },
		{ value = "ALL",      label = "CFG_AB_FILTER_ALL"      },
		{ value = "MINE",     label = "CFG_AB_FILTER_MINE"     },
		{ value = "NOT_MINE", label = "CFG_AB_FILTER_NOT_MINE" },
	  } },
	{ defaultValue = "", kind = "input",    category = "unitframes", tab = "single", unit = "player", key = "customTextPlayer", label = "CFG_UF_CTEXT" },
	{ defaultValue = {}, kind = "listbtn",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerWhitelist",     label = "CFG_AB_WHITELIST" },
	{ defaultValue = {}, kind = "listbtn",  category = "unitframes", tab = "single", unit = "player", key = "auraBarPlayerBlacklist",     label = "CFG_AB_BLACKLIST" },

	-- UnitFrames > Aura Bars (Target).
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "target", key = "showTargetPvpFlag",          label = "CFG_PVPFLAG_SHOW" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "target", key = "showTargetBuffs",            label = "CFG_BUFFS_SHOW" },
	{ defaultValue = true, kind = "toggle",   category = "unitframes", tab = "single", unit = "target", key = "showTargetAuraBars",         label = "CFG_AB_SHOW" },
	{ defaultValue = 8, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetMax",           label = "CFG_AB_MAX",     min = 1,   max = 30,    step = 1  },
	{ defaultValue = 18, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetHeight",        label = "CFG_AB_HEIGHT",  min = 10,  max = 30,    step = 1  },
	{ defaultValue = 200, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetWidth",         label = "CFG_AB_WIDTH",   min = 100, max = 400,   step = 10 },
	{ defaultValue = 2, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetSpacing",       label = "CFG_AB_SPACING", min = 0,   max = 10,    step = 1  },
	{ defaultValue = 0, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetMinDuration",   label = "CFG_AB_MIN_DUR", min = 0,   max = 3600,  step = 1  },
	{ defaultValue = 0, kind = "stepper",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetMaxDuration",   label = "CFG_AB_MAX_DUR", min = 0,   max = 86400, step = 60 },
	{ defaultValue = false, kind = "toggle",   category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetAbbrev",        label = "CFG_AB_ABBREV"   },
	{ defaultValue = false, kind = "toggle",   category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetReverseFill",   label = "CFG_AB_REVERSE"  },
	{ defaultValue = "TIME_DESC", kind = "dropdown", category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetSortMethod",    label = "CFG_AB_SORT",
	  options = {
		{ value = "TIME_DESC", label = "CFG_AB_SORT_TIME_DESC" },
		{ value = "TIME_ASC",  label = "CFG_AB_SORT_TIME_ASC"  },
		{ value = "NAME",      label = "CFG_AB_SORT_NAME"      },
		{ value = "INDEX",     label = "CFG_AB_SORT_INDEX"     },
	  } },
	{ defaultValue = "NEGATIVE", kind = "dropdown", category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetFilter",        label = "CFG_AB_FILTER",
	  options = {
		{ value = "POSITIVE", label = "CFG_AB_FILTER_POSITIVE" },
		{ value = "NEGATIVE", label = "CFG_AB_FILTER_NEGATIVE" },
		{ value = "ALL",      label = "CFG_AB_FILTER_ALL"      },
		{ value = "MINE",     label = "CFG_AB_FILTER_MINE"     },
		{ value = "NOT_MINE", label = "CFG_AB_FILTER_NOT_MINE" },
	  } },
	{ defaultValue = "", kind = "input",    category = "unitframes", tab = "single", unit = "target", key = "customTextTarget", label = "CFG_UF_CTEXT" },
	{ defaultValue = {}, kind = "listbtn",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetWhitelist",     label = "CFG_AB_WHITELIST" },
	{ defaultValue = {}, kind = "listbtn",  category = "unitframes", tab = "single", unit = "target", key = "auraBarTargetBlacklist",     label = "CFG_AB_BLACKLIST" },

	-- Information (ElvUI port)
	{ kind = "label", category = "info", tab = "default", key = "info_title",   text=function() return L.CFG_INFO_TITLE end },
	{ kind = "label", category = "info", tab = "default", key = "info_version", text=function() return string.format( L.CFG_INFO_VERSION_FMT, tostring( E:BuildLabel() ) ) end },
	{ kind = "label", category = "info", tab = "default", key = "info_orig",    text=function() return L.CFG_INFO_ORIG end },
	{ kind = "label", category = "info", tab = "default", key = "info_cmd",     text=function() return L.CFG_INFO_CMD end },

	-- Available Tags > Теги: the tags the oUF-Allods tags element knows
	-- (Libs/oUF-Allods/elements/tags.lua), for the CustomTexts field. One
	-- tag_t_<name> row per Tags.Methods entry — the harness holds the two lists
	-- equal. There are no colour tags: TextViews colour through CSS classes.
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_intro",     text=function() return L.CFG_TAG_T_INTRO     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_syntax",    text=function() return L.CFG_TAG_T_SYNTAX    end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_name",      text=function() return L.CFG_TAG_T_NAME      end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_level",     text=function() return L.CFG_TAG_T_LEVEL     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_class",     text=function() return L.CFG_TAG_T_CLASS     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_curhp",     text=function() return L.CFG_TAG_T_CURHP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_maxhp",     text=function() return L.CFG_TAG_T_MAXHP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_perhp",     text=function() return L.CFG_TAG_T_PERHP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_missinghp", text=function() return L.CFG_TAG_T_MISSINGHP end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_shorthp",   text=function() return L.CFG_TAG_T_SHORTHP   end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_curmp",     text=function() return L.CFG_TAG_T_CURMP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_maxmp",     text=function() return L.CFG_TAG_T_MAXMP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_permp",     text=function() return L.CFG_TAG_T_PERMP     end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_dead",      text=function() return L.CFG_TAG_T_DEAD      end },
	{ kind = "label", category = "tags", tab = "tags", key = "tag_t_note",      text=function() return L.CFG_TAG_T_NOTE      end },

	-- Available Tags > Текст полос: the bar-text format options, as a reference.
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_intro",  text=function() return L.CFG_TAG_N_INTRO  end },
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_curmax", text=function() return L.CFG_TAG_N_CURMAX end },
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_cur",    text=function() return L.CFG_TAG_N_CUR    end },
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_pct",    text=function() return L.CFG_TAG_N_PCT    end },
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_dec",    text=function() return L.CFG_TAG_N_DEC    end },
	{ kind = "label", category = "tags", tab = "bartext", key = "tag_n_pref",   text=function() return L.CFG_TAG_N_PREF   end },

	-- Maps > Minimap (ElvUI port)
	{ defaultValue = 100, kind = "stepper", category = "maps", tab = "minimap", key = "minimapTickMs",       label = "CFG_MM_TICK_MS",
	  min = 33, max = 1000, step = 33 },
	{ defaultValue = 200, kind = "stepper", category = "maps", tab = "minimap", key = "minimapSize",          label = "CFG_MM_SIZE",
	  min = 120, max = 400, step = 10 },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapFooter",    label = "CFG_MM_FOOTER" },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapPartyDots", label = "CFG_MM_PARTY"  },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapPOI",       label = "CFG_MM_POI"    },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapSos",       label = "CFG_MM_SOS"    },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapSpouse",    label = "CFG_MM_SPOUSE" },
	{ defaultValue = true, kind = "toggle",  category = "maps", tab = "minimap", key = "showMinimapQuests",    label = "CFG_MM_QUESTS" },
	{ defaultValue = 1.00, kind = "stepper", category = "maps", tab = "minimap", key = "minimapMapAlpha",      label = "CFG_MM_ALPHA",
	  min = 20, max = 100, step = 5 },
	-- The stock minimap in our shape (MinimapStock.lua).
	{ defaultValue = false, kind = "toggle",  category = "maps", tab = "minimap", key = "minimapStockSkin",     label = "CFG_MM_STOCK_SKIN" },
	{ defaultValue = 220, kind = "stepper", category = "maps", tab = "minimap", key = "minimapStockWidth",    label = "CFG_MM_STOCK_W",
	  min = 200, max = 400, step = 10 },
	{ defaultValue = 160, kind = "stepper", category = "maps", tab = "minimap", key = "minimapStockHeight",   label = "CFG_MM_STOCK_H",
	  min = 120, max = 400, step = 10 },

	-- Tooltip > General (ElvUI port — applies to our BuffTooltip)
	{ defaultValue = true, kind = "toggle",  category = "tooltip", tab = "default", key = "tooltipEnable",       label = "CFG_TT_ENABLE"      },
	{ defaultValue = true, kind = "toggle",  category = "tooltip", tab = "default", key = "tooltipFadeOut",      label = "CFG_TT_FADEOUT"     },
	{ defaultValue = false, kind = "toggle",  category = "tooltip", tab = "default", key = "tooltipHideInCombat", label = "CFG_TT_HIDE_COMBAT" },

	-- Module Control — stock-addon overrides
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockCastbar", label = "CFG_USE_STOCK_CASTBAR" },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockBuffs",   label = "CFG_USE_STOCK_BUFFS"   },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockRaid",    label = "CFG_USE_STOCK_RAID"    },
	{ defaultValue = true, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockMinimap", label = "CFG_MUI_MINIMAP", inverted = true },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockPlayer",  label = "CFG_USE_STOCK_PLAYER"  },
	{ kind = "toggle", category = "modulectrl", tab = "default", key = "useStockTarget",  label = "CFG_USE_STOCK_TARGET"  },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockToT",     label = "CFG_USE_STOCK_TOT"     },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockParty",   label = "CFG_USE_STOCK_PARTY"   },
	{ defaultValue = false, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockPet",     label = "CFG_USE_STOCK_PET"     },
	{ defaultValue = true, kind = "toggle", category = "modulectrl", tab = "default", key = "useStockMount",   label = "CFG_USE_STOCK_MOUNT"   },

	-- Bard buff tracker (class-gated; settings always live but UI only renders for BARD).
	{ defaultValue = false, kind = "toggle",  category = "classPanels", tab = "general", tracker = true, key = "showBardBuffs",        label = "CFG_BARD_ENABLE"  },
	{ defaultValue = true, kind = "toggle",  category = "classPanels", tab = "general", tracker = true, key = "showBardBuffsAttack",  label = "CFG_BARD_ATTACK"  },
	{ defaultValue = true, kind = "toggle",  category = "classPanels", tab = "general", tracker = true, key = "showBardBuffsDefense", label = "CFG_BARD_DEFENSE" },
	{ defaultValue = true, kind = "toggle",  category = "classPanels", tab = "general", tracker = true, key = "showBardBuffsGain",    label = "CFG_BARD_GAIN"    },
	{ defaultValue = true, kind = "toggle",  category = "classPanels", tab = "general", tracker = true, key = "bardBuffsShowTimer",   label = "CFG_BARD_TIMER"   },
	{ defaultValue = 32, kind = "stepper", category = "classPanels", tab = "general", tracker = true, key = "bardBuffsIconSize",    label = "CFG_BARD_SIZE",
	  min = 16, max = 64, step = 4 },
	{ defaultValue = 0.30, kind = "stepper", category = "classPanels", tab = "general", tracker = true, key = "bardBuffsAlpha",       label = "CFG_BARD_ALPHA",
	  min = 0, max = 100, step = 5 },
	-- DataBars > Experience / Reputation / Spark (Tier 1)
	{ defaultValue = true, kind = "toggle",  category = "datatexts", tab = "general", key = "showDataTexts", label = "CFG_DT_SHOW" },
	{ defaultValue = "fps", kind = "dropdown",category = "datatexts", tab = "general", key = "dataTextSlot1", label = "CFG_DT_SLOT1", options = { { value = "none", label = "CFG_DT_SRC_NONE" }, { value = "fps", label = "CFG_DT_SRC_FPS" }, { value = "time", label = "CFG_DT_SRC_TIME" }, { value = "coords", label = "CFG_DT_SRC_COORDS" }, { value = "exp", label = "CFG_DT_SRC_EXP" }, { value = "spark", label = "CFG_DT_SRC_SPARK" } } },
	{ defaultValue = "time", kind = "dropdown",category = "datatexts", tab = "general", key = "dataTextSlot2", label = "CFG_DT_SLOT2", options = { { value = "none", label = "CFG_DT_SRC_NONE" }, { value = "fps", label = "CFG_DT_SRC_FPS" }, { value = "time", label = "CFG_DT_SRC_TIME" }, { value = "coords", label = "CFG_DT_SRC_COORDS" }, { value = "exp", label = "CFG_DT_SRC_EXP" }, { value = "spark", label = "CFG_DT_SRC_SPARK" } } },
	{ defaultValue = "coords", kind = "dropdown",category = "datatexts", tab = "general", key = "dataTextSlot3", label = "CFG_DT_SLOT3", options = { { value = "none", label = "CFG_DT_SRC_NONE" }, { value = "fps", label = "CFG_DT_SRC_FPS" }, { value = "time", label = "CFG_DT_SRC_TIME" }, { value = "coords", label = "CFG_DT_SRC_COORDS" }, { value = "exp", label = "CFG_DT_SRC_EXP" }, { value = "spark", label = "CFG_DT_SRC_SPARK" } } },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "exp", key = "showExpBar", label = "CFG_DB_SHOW" },
	{ defaultValue = "horizontal", kind = "dropdown",category = "databars", tab = "exp", key = "expBarOrient", label = "CFG_DB_ORIENT", options = {
	  { value = "horizontal", label = "CFG_DB_HORIZ" }, { value = "vertical", label = "CFG_DB_VERT" } } },
	{ defaultValue = 220, kind = "stepper", category = "databars", tab = "exp", key = "expBarLength", label = "CFG_DB_LENGTH", min = 60, max = 600, step = 10 },
	{ defaultValue = 14, kind = "stepper", category = "databars", tab = "exp", key = "expBarThickness", label = "CFG_DB_THICK", min = 6, max = 48, step = 1 },
	{ defaultValue = "cur_next_pct", kind = "dropdown",category = "databars", tab = "exp", key = "expBarTextFmt", label = "CFG_DB_TEXTFMT", options = {
	  { value = "cur_next_pct", label = "CFG_DB_FMT_FULL" }, { value = "pct", label = "CFG_DB_FMT_PCT" }, { value = "cur_next", label = "CFG_DB_FMT_VAL" } } },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "exp", key = "expBarRested", label = "CFG_DB_EXP_RESTED" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "exp", key = "expBarHideAtMax", label = "CFG_DB_HIDE_MAX" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "exp", key = "expBarTooltip", label = "CFG_DB_TOOLTIP" },
	{ defaultValue = false, kind = "toggle",  category = "databars", tab = "exp", key = "hideStockProgressBars", label = "CFG_DB_HIDE_STOCK" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "rep", key = "showRepBar", label = "CFG_DB_SHOW" },
	{ defaultValue = "horizontal", kind = "dropdown",category = "databars", tab = "rep", key = "repBarOrient", label = "CFG_DB_ORIENT", options = {
	  { value = "horizontal", label = "CFG_DB_HORIZ" }, { value = "vertical", label = "CFG_DB_VERT" } } },
	{ defaultValue = 220, kind = "stepper", category = "databars", tab = "rep", key = "repBarLength", label = "CFG_DB_LENGTH", min = 60, max = 600, step = 10 },
	{ defaultValue = 14, kind = "stepper", category = "databars", tab = "rep", key = "repBarThickness", label = "CFG_DB_THICK", min = 6, max = 48, step = 1 },
	{ defaultValue = "cur_next_pct", kind = "dropdown",category = "databars", tab = "rep", key = "repBarTextFmt", label = "CFG_DB_TEXTFMT", options = {
	  { value = "cur_next_pct", label = "CFG_DB_FMT_FULL" }, { value = "pct", label = "CFG_DB_FMT_PCT" }, { value = "cur_next", label = "CFG_DB_FMT_VAL" } } },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "rep", key = "repBarAutoTrack", label = "CFG_DB_REP_AUTO" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "rep", key = "repBarTooltip", label = "CFG_DB_TOOLTIP" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "spark", key = "showSparkBar", label = "CFG_DB_SHOW" },
	{ defaultValue = "horizontal", kind = "dropdown",category = "databars", tab = "spark", key = "sparkBarOrient", label = "CFG_DB_ORIENT", options = {
	  { value = "horizontal", label = "CFG_DB_HORIZ" }, { value = "vertical", label = "CFG_DB_VERT" } } },
	{ defaultValue = 220, kind = "stepper", category = "databars", tab = "spark", key = "sparkBarLength", label = "CFG_DB_LENGTH", min = 60, max = 600, step = 10 },
	{ defaultValue = 14, kind = "stepper", category = "databars", tab = "spark", key = "sparkBarThickness", label = "CFG_DB_THICK", min = 6, max = 48, step = 1 },
	{ defaultValue = "cur_next_pct", kind = "dropdown",category = "databars", tab = "spark", key = "sparkBarTextFmt", label = "CFG_DB_TEXTFMT", options = {
	  { value = "cur_next_pct", label = "CFG_DB_FMT_FULL" }, { value = "pct", label = "CFG_DB_FMT_PCT" }, { value = "cur_next", label = "CFG_DB_FMT_VAL" } } },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "spark", key = "sparkBarHideAtMax", label = "CFG_DB_HIDE_MAX" },
	{ defaultValue = true, kind = "toggle",  category = "databars", tab = "spark", key = "sparkBarTooltip", label = "CFG_DB_TOOLTIP" },
	-- Bags > General / Colors: the stock bag window in our shape, and only the
	-- settings BagsStock.lua reads have a row, and the two of the sort its
	-- button asks of Bags.lua (the bag bar and vendor tabs stay empty). Our own bag and bank windows are experimental - part of
	-- the bag API is protected - and have no rows: /mui bags turns them on.
	{ defaultValue = false, kind = "toggle",  category = "bags", tab = "general", key = "bagsStockSkin", label = "CFG_BG_STOCK_SKIN" },
	{ defaultValue = 600, kind = "stepper", category = "bags", tab = "general", key = "bagsWidth", label = "CFG_BG_WIDTH", min = 300, max = 1200, step = 10 },
	{ defaultValue = 34, kind = "stepper", category = "bags", tab = "general", key = "bagsSlotSize", label = "CFG_BG_SLOT_SIZE", min = 24, max = 48, step = 1 },
	{ defaultValue = 1, kind = "stepper", category = "bags", tab = "general", key = "bagsSpacing", label = "CFG_BG_SPACING", min = 0, max = 6, step = 1 },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsSlotSkin", label = "CFG_BG_SLOT_SKIN" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsQualityColors", label = "CFG_BG_QUALITY_COLORS" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsQualityPercent", label = "CFG_BG_QUALITY_PCT" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsTempTime", label = "CFG_BG_TEMP_TIME" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsMoneyText", label = "CFG_BG_MONEY_TEXT" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsMoneyIcons", label = "CFG_BG_MONEY_ICONS" },
	{ defaultValue = "SMART", kind = "dropdown",category = "bags", tab = "general", key = "bagsMoneyFormat", label = "CFG_BG_MONEY_FMT", options = {
	  { value = "SMART", label = "CFG_BG_MONEY_SMART" }, { value = "FULL", label = "CFG_BG_MONEY_FULL" }, { value = "SHORT", label = "CFG_BG_MONEY_SHORT" } } },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "general", key = "bagsStockBank", label = "CFG_BG_STOCK_BANK" },
	{ defaultValue = 800, kind = "stepper", category = "bags", tab = "general", key = "bankWidth", label = "CFG_BG_BANK_WIDTH", min = 300, max = 1400, step = 10 },
	{ defaultValue = 34, kind = "stepper", category = "bags", tab = "general", key = "bankSlotSize", label = "CFG_BG_BANK_SLOT_SIZE", min = 24, max = 48, step = 1 },
	{ defaultValue = 1, kind = "stepper", category = "bags", tab = "general", key = "bankSpacing", label = "CFG_BG_BANK_SPACING", min = 0, max = 6, step = 1 },
	{ defaultValue = { r = 0.06, g = 0.06, b = 0.06, a = 0.90 }, kind = "color",   category = "bags", tab = "colors", key = "bagFrameBg", label = "CFG_BG_COL_FRAME" },
	{ defaultValue = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 }, kind = "color",   category = "bags", tab = "colors", key = "bagSlotBg", label = "CFG_BG_COL_SLOT" },
	{ defaultValue = { r = 0.00, g = 0.00, b = 0.00, a = 1.00 }, kind = "color",   category = "bags", tab = "colors", key = "bagSlotBorder", label = "CFG_BG_COL_BORDER" },
	{ defaultValue = false, kind = "toggle",  category = "bags", tab = "sort", key = "bagsSortAscending", label = "CFG_BG_SORT_ASCENDING" },
	{ defaultValue = false, kind = "toggle",  category = "bags", tab = "sort", key = "bagsSortInverted", label = "CFG_BG_SORT_INVERTED" },
	{ defaultValue = true, kind = "toggle",  category = "bags", tab = "sort", key = "bagsSortCompact", label = "CFG_BG_SORT_COMPACT" },
}

-- L3 sub-tab labels. WHICH of these show up is derived from schema.rows — a tab
-- gets a strip of the units its rows name (fillLeaf) — so a new per-unit group
-- needs a schema.rows row plus a label here and nothing else. Nameplates use the
-- strip for their per-type profiles.
Config.UNIT_TABS = {
	{ key = "player", label = "CFG_UNIT_PLAYER" },
	{ key = "target", label = "CFG_UNIT_TARGET" },
	{ key = "pet",    label = "CFG_UNIT_PET"    },
	{ key = "tot",    label = "CFG_UNIT_TOT"    },
}

for _, kind in ipairs( NP.types ) do
	local prefix = NP.prefixByType[ kind ]
	Config.UNIT_TABS[ #Config.UNIT_TABS + 1 ] = { key = prefix, label = "CFG_NP_T_" .. kind }
	local function field( suffix, control, label, min, max, step )
		local row = { category = "nameplates", tab = "types", unit = prefix,
			kind = control, key = prefix .. suffix, label = label, min = min, max = max, step = step }
		Config.schema.rows[ #Config.schema.rows + 1 ] = row
		return row
	end
	field( "Enabled", "toggle", "CFG_NP_T_ENABLED" )
	field( "NameOnly", "toggle", "CFG_NP_T_NAMEONLY" )
	field( "CustomSize", "toggle", "NP_TYPE_SIZE" )
	field( "NameSize", "stepper", "NP_NAMEFONT", 10, 24, 1 )
	field( "NameTint", "dropdown", "NP_TYPE_TINT" ).options = {
		{ value="auto", label="NP_TYPE_AUTO" }, { value="ColorWhite", label="NP_TYPE_WHITE" },
		{ value="ColorRed", label="NP_TYPE_RED" }, { value="ColorYellow", label="NP_TYPE_YELLOW" },
		{ value="ColorGreen", label="NP_TYPE_GREEN" }, { value="ColorWarmYellow", label="NP_TYPE_GOLD" },
	}
	field( "Uppercase", "toggle", "NP_TYPE_CAPS" )
	field( "NameBackdrop", "toggle", "NP_TYPE_BG" )
	field( "NameBackdropWidth", "dropdown", "NP_TYPE_BG_WIDTH" ).options = {
		{ value="text", label="NP_TYPE_BG_TEXT" }, { value="bar", label="NP_TYPE_BG_BAR" },
	}
	field( "CenterLongNames", "toggle", "NP_TYPE_CENTER_LONG" )
	field( "HealthText", "dropdown", "CFG_NP_T_HPTEXT" ).options = NP_HPTEXT_OPTIONS
	field( "Auras", "toggle", "NP_AURAS" )
	field( "Width", "stepper", "CFG_NP_WIDTH", 60, 200, 1 )
	field( "BarHeight", "stepper", "CFG_NP_BAR_H", 6, 24, 1 )
	field( "Range", "stepper", "NP_RANGE", 0, 100, 5 )
	field( "Cap", "stepper", "NP_CAP", 0, 100, 5 )
	field( "Copy", "action", "NP_COPY" ).handler = function() Config.NpCopyType( prefix ) end
end

for _, modifier in ipairs( { "", "Shift", "Alt", "Ctrl" } ) do
	local names = {}
	for _, button in ipairs( { "Left", "Right" } ) do
		local key = "groupClick" .. button .. modifier
		local label = "GROUP_CLICK_" .. button:upper()
		local suffix = modifier == "" and "" or (" + " .. modifier)
		Config.schema.rows[ #Config.schema.rows + 1 ] = {
			kind = "dropdown", category = "unitframes", tab = "groupclicks", key = key,
			label = label, suffix = suffix, options = GROUP_CLICK_ACTIONS, default = "default",
		}
		names[ #names + 1 ] = {
			kind = "input", category = "unitframes", tab = "groupclicks", key = key .. "Name",
			label = "GROUP_CLICK_NAME", buttonLabel = label, suffix = suffix,
		}
	end
	for _, e in ipairs( names ) do Config.schema.rows[ #Config.schema.rows + 1 ] = e end
end

-- Only expose values that have an actual editor. In particular this keeps
-- internal stock restoration state out of portable plate profiles.
function Config.NpProfileFields()
	local fields = {}
	for _, row in pairs( Config.schema.sections.nameplates ) do
		if row.category == "nameplates" and row.key and row.kind ~= "action" then
			-- MUI-NP-1 already uses npCutaway for the colour. Export its
			-- switch under a distinct key, leaving saved settings intact.
			fields[ row.profileKey or row.key ] = row
		end
	end
	return fields
end

-- Alpha-percent keys: stored 0..1 float, displayed 0..100 int.
-- Settings stored as a 0..1 alpha fraction but edited as an integer 0..100
-- percent: the stepper's get multiplies by 100, its set divides by 100, and
-- the schema.rows row gives min/max/step in percent. Any new 0..1 alpha setting
-- belongs here.
Config.ALPHA_PERCENT_KEYS = {
	rangeFadeAlpha = true, bardBuffsAlpha = true, groupAuraOpacity = true,
	dimUnavailableAlpha = true, minimapMapAlpha = true, npDimAlpha = true,
}

function Config.L( key ) return L[ key ] or key end
