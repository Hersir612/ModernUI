-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: ConfigForm v4 (ElvUI 15.13 Russian-mirror layout)
--
-- Sidebar: flat list of categories (matches ElvUI 15.13 RU translation).
-- Header: 3 top-buttons (Установка / Статус / Расстановка).
-- Content area top: per-category tab strip (e.g. UnitFrames has 6 tabs).
-- Categories without implementation are flagged stub=true and, having no
-- CONTENT rows, are not shown.
--
-- The settings are one data table, CONTENT, and one renderer: the AceConfig
-- dialog built from it by buildOptionsFromContent and drawn through the AceGUI
-- provider. Bare /mui, the AOPanel button and the chat "mui" shortcut all open
-- it; /mui ace opens it with scroll/layout diagnostics on.
--------------------------------------------------------------------------------

-- Header (top) buttons. label keys live in Locales/*.lua.
local HEADER_BUTTONS = {
	{ key = "install", label = "CFG_HDR_INSTALL", desc = "CFG_HDR_INSTALL_DESC", handler = function()
		if showInstallWizard then showInstallWizard() end
	end },
	{ key = "status",  label = "CFG_HDR_STATUS",  desc = "CFG_HDR_STATUS_DESC",  handler = nil },
	{ key = "anchors", label = "CFG_HDR_ANCHORS", desc = "CFG_HDR_ANCHORS_DESC", handler = nil },
}

-- Sidebar categories — flat list matching ElvUI 15.13 RU.
local CATEGORIES = {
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
	{ key = "bard",         label = "CFG_CAT_BARD",        tabs = {
		{ key = "general", label = "CFG_TAB_BARD_GENERAL" },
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
	{ value="current", label="NP_OPT_CURRENT" },
	{ value="none",    label="CFG_NP_HPT_NONE" },
	{ value="percent", label="CFG_NP_HPT_PCT"  },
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

local CONTENT = {
	-- General > General (ElvUI port)
	{ kind="toggle",   category="general", tab="general", key="loginMessage",      label="CFG_LOGIN_MSG"     },
	{ kind="stepper",  category="general", tab="general", key="decimalLength",     label="CFG_DECIMAL_LEN",
	  min=0, max=3, step=1 },
	{ kind="stepper",  category="general", tab="general", key="tickMs",            label="CFG_TICK_MS",
	  min=250, max=2000, step=250 },
	{ kind="dropdown", category="general", tab="general", key="numberPrefixStyle", label="CFG_NUM_PREFIX",
	  options = {
	    { value="METRIC",  label="CFG_NUMP_METRIC"  },
	    { value="ENGLISH", label="CFG_NUMP_ENGLISH" },
	    { value="NONE",    label="CFG_NUMP_NONE"    },
	  } },
	{ kind="toggle",   category="general", tab="general", key="autoAcceptInvite",  label="CFG_AUTOACCEPT_INVITE" },
	-- Look of this very dialog (LibAce AceGUI theme). A theme applies to widgets
	-- built after the switch, so optCommit rebuilds the dialog on a change.
	{ kind="dropdown", category="general", tab="general", key="aceTheme", label="CFG_ACE_THEME",
	  options = {
	    { value="ElvUI",   label="CFG_ACE_THEME_ELVUI"   },
	    { value="Tetra",   label="CFG_ACE_THEME_TETRA"   },
	    { value="Classic", label="CFG_ACE_THEME_CLASSIC" },
	  } },
	{ kind="toggle",   category="general", tab="general", key="readyCheckFlash",   label="CFG_READYCHECK_FLASH" },

	-- General > Fonts (Targeter-style font config — runtime apply via
	-- WidgetTextView:SetTextAttributes; rebuilds size from baseSize * scale)
	-- Stock Allods CSS (AllDefinedStyles.(WidgetCss).xdb) defines only three
	-- font names: AllodsFantasy, AllodsConsole, AllodsSystem. The previous
	-- list included Arial/Times/Bold which do NOT exist — SetFormat with
	-- those silently fell back to default, making the dropdown look broken.
	{ kind="dropdown", category="general", tab="fonts", key="uiFontName", label="CFG_FONT_NAME",
	  options = {
	    { value="AllodsFantasy", label="CFG_FONT_FANTASY" },
	    { value="AllodsConsole", label="CFG_FONT_CONSOLE" },
	    { value="AllodsSystem",  label="CFG_FONT_SYSTEM"  },
	  } },
	{ kind="stepper", category="general", tab="fonts", key="uiFontScale", label="CFG_FONT_SCALE",
	  min=0.7, max=1.5, step=0.05 },
	{ kind="toggle",  category="general", tab="fonts", key="uiFontShadow", label="CFG_FONT_SHADOW" },

	-- UnitFrames > Общие (ElvUI port)
	{ kind="toggle",   category="unitframes", tab="general", key="classColorHP",      label="CFG_HP_CLASS"   },
	{ kind="toggle",   category="unitframes", tab="general", key="classColorName",    label="CFG_NAME_CLASS" },
	{ kind="toggle",   category="unitframes", tab="general", key="showPet",           label="CFG_SHOW_PET"   },
	{ kind="toggle",   category="unitframes", tab="general", key="showToT",           label="CFG_SHOW_TOT"   },
	{ kind="toggle",   category="unitframes", tab="general", key="showParty",         label="CFG_SHOW_PARTY" },
	{ kind="toggle",   category="unitframes", tab="general", key="dimUnavailable",    label="CFG_DIM_UNAVAIL" },
	{ kind="stepper",  category="unitframes", tab="general", key="dimUnavailableAlpha", label="CFG_DIM_UNAVAIL_A",
	  min=20, max=100, step=5 },
	{ kind="toggle",   category="unitframes", tab="general", key="showThreat",        label="CFG_THREAT"     },
	{ kind="toggle",   category="unitframes", tab="general", key="showAbsorb",        label="CFG_ABSORB"     },
	{ kind="toggle",   category="unitframes", tab="general", key="combatIndicator",   label="CFG_COMBAT_IND" },
	{ kind="toggle",   category="unitframes", tab="general", key="showLeaderMarker",  label="CFG_LEADER_MARK" },
	{ kind="toggle",   category="unitframes", tab="general", key="auraWatchEnabled",  label="CFG_AURAWATCH" },
	{ kind="listbtn",  category="unitframes", tab="general", key="auraWatchList",     label="CFG_AURAWATCH_LIST" },
	{ kind="toggle",   category="unitframes", tab="general", key="showLevel",         label="CFG_SHOW_LEVEL"  },
	{ kind="toggle",   category="unitframes", tab="general", key="showPortraits",     label="CFG_PORTRAITS" },
	{ kind="dropdown", category="unitframes", tab="general", key="textFormat",        label="CFG_TEXT_FMT",
	  options = {
	    { value="current_max",  label="CFG_FMT_CUR_MAX" },
	    { value="current_only", label="CFG_FMT_CUR"     },
	    { value="percent",      label="CFG_FMT_PCT"     },
	  } },
	{ kind="stepper",  category="unitframes", tab="general", key="maxBuffs",          label="CFG_BUFFS",
	  min=1, max=30, step=1 },
	{ kind="toggle",   category="unitframes", tab="general", key="classBarShowCount", label="CFG_CLASSBAR_COUNT" },
	{ kind="toggle",   category="unitframes", tab="general", key="classBarChrome",    label="CFG_CLASSBAR_CHROME" },
	{ kind="stepper",  category="unitframes", tab="general", key="classBarPipWidth",  label="CFG_CLASSBAR_WIDTH",  min=20, max=200, step=4 },
	{ kind="stepper",  category="unitframes", tab="general", key="classBarPipHeight", label="CFG_CLASSBAR_HEIGHT", min=8,  max=48,  step=2 },
	{ kind="stepper",  category="unitframes", tab="general", key="classBarFontSize",  label="CFG_CLASSBAR_FONT",   min=6,  max=24,  step=1 },
	{ kind="toggle",   category="unitframes", tab="general", key="smoothbars",        label="CFG_SMOOTH_BARS"     },

	-- UnitFrames > Одиночные юниты (per-unit sub-tabs: player/target/pet/tot)
	-- Player
	{ kind="toggle",  category="unitframes", tab="single", unit="player", key="showPlayer",     label="CFG_UF_SHOW_PLAYER" },
	{ kind="stepper", category="unitframes", tab="single", unit="player", key="playerFrameW",   label="CFG_UF_PLAYERW",
	  min=200, max=500, step=10 },
	{ kind="dropdown",category="unitframes", tab="single", unit="player", key="portraitSidePlayer", label="CFG_PORTRAIT_SIDE",
	  options = {
	    { value="LEFT",  label="CFG_SIDE_LEFT"  },
	    { value="RIGHT", label="CFG_SIDE_RIGHT" },
	  } },
	{ kind="toggle",  category="unitframes", tab="single", unit="player", key="portraits3DPlayer",      label="CFG_PORTRAITS_3D" },
	{ kind="stepper", category="unitframes", tab="single", unit="player", key="portraits3DPlayerScale", label="CFG_PORTRAITS_3D_SCALE",
	  min=1.0, max=8.0, step=0.5 },
	{ kind="stepper", category="unitframes", tab="single", unit="player", key="portraits3DPlayerPosZ",  label="CFG_PORTRAITS_3D_POSZ",
	  min=-10.0, max=0.0, step=0.5 },
	-- Target
	{ kind="toggle",  category="unitframes", tab="single", unit="target", key="useStockTarget", label="CFG_USE_STOCK_TARGET" },
	{ kind="stepper", category="unitframes", tab="single", unit="target", key="targetFrameW",   label="CFG_UF_TARGETW",
	  min=200, max=500, step=10 },
	{ kind="dropdown",category="unitframes", tab="single", unit="target", key="portraitSideTarget", label="CFG_PORTRAIT_SIDE",
	  options = {
	    { value="LEFT",  label="CFG_SIDE_LEFT"  },
	    { value="RIGHT", label="CFG_SIDE_RIGHT" },
	  } },
	{ kind="toggle",  category="unitframes", tab="single", unit="target", key="portraits3DTarget",      label="CFG_PORTRAITS_3D" },
	-- Pet
	{ kind="toggle",  category="unitframes", tab="single", unit="pet", key="showPet",       label="CFG_SHOW_PET" },
	{ kind="stepper", category="unitframes", tab="single", unit="pet", key="petFrameW",     label="CFG_UF_PETW",
	  min=150, max=400, step=10 },
	{ kind="dropdown",category="unitframes", tab="single", unit="pet", key="portraitSidePet", label="CFG_PORTRAIT_SIDE",
	  options = {
	    { value="LEFT",  label="CFG_SIDE_LEFT"  },
	    { value="RIGHT", label="CFG_SIDE_RIGHT" },
	  } },
	-- ToT (Цель цели)
	{ kind="toggle",  category="unitframes", tab="single", unit="tot", key="showToT",       label="CFG_SHOW_TOT" },
	{ kind="stepper", category="unitframes", tab="single", unit="tot", key="totFrameW",     label="CFG_UF_TOTW",
	  min=150, max=400, step=10 },
	{ kind="dropdown",category="unitframes", tab="single", unit="tot", key="portraitSideToT", label="CFG_PORTRAIT_SIDE",
	  options = {
	    { value="LEFT",  label="CFG_SIDE_LEFT"  },
	    { value="RIGHT", label="CFG_SIDE_RIGHT" },
	  } },

	-- UnitFrames > Group
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameShowSelf", label="GROUP_OPT_SELF" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameHorizontal", label="GROUP_OPT_HORIZONTAL" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameDetails", label="GROUP_OPT_DETAILS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameDistance", label="GROUP_OPT_DISTANCE" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameArrow", label="GROUP_OPT_ARROW" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameClass", label="GROUP_OPT_CLASS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameShard", label="GROUP_OPT_SHARD" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameMana", label="GROUP_OPT_MANA" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameHP", label="GROUP_OPT_HP" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameAbsorb", label="GROUP_OPT_ABSORB" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameWounds", label="GROUP_OPT_WOUNDS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupFrameTarget", label="GROUP_OPT_TARGET" },
	{ kind="toggle", category="unitframes", tab="group", key="groupCustomizeAuras", label="GROUP_OPT_AURAS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraImportant", label="GROUP_OPT_IMPORTANT" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraDispel", label="GROUP_OPT_DISPEL" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraAllDebuffs", label="GROUP_OPT_DEBUFFS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraSystem", label="GROUP_OPT_SYSTEM" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraControl", label="GROUP_OPT_CONTROL" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraSlows", label="GROUP_OPT_SLOWS" },
	{ kind="toggle", category="unitframes", tab="group", key="groupAuraTimers", label="GROUP_OPT_TIMERS" },
	{ kind="stepper", category="unitframes", tab="group", key="groupPartyWidth", label="GROUP_OPT_PARTY_WIDTH", min=100, max=320, step=5 },
	{ kind="stepper", category="unitframes", tab="group", key="groupPartyHeight", label="GROUP_OPT_PARTY_HEIGHT", min=36, max=100, step=2 },
	{ kind="stepper", category="unitframes", tab="group", key="groupRaidWidth", label="GROUP_OPT_RAID_WIDTH", min=100, max=320, step=5 },
	{ kind="stepper", category="unitframes", tab="group", key="groupRaidHeight", label="GROUP_OPT_RAID_HEIGHT", min=38, max=100, step=2 },
	{ kind="stepper", category="unitframes", tab="group", key="groupFrameRange", label="GROUP_OPT_RANGE", min=0, max=100, step=1 },
	{ kind="stepper", category="unitframes", tab="group", key="groupAuraSize", label="GROUP_OPT_SIZE", min=10, max=32, step=1 },
	{ kind="stepper", category="unitframes", tab="group", key="groupAuraOpacity", label="GROUP_OPT_ALPHA", min=10, max=100, step=5 },
	{ kind="listbtn", category="unitframes", tab="group", key="groupAuraList", label="GROUP_OPT_LIST" },
	{ kind="toggle",  category="unitframes", tab="group", key="dispelHighlight",    label="CFG_DISPEL_HL" },
	{ kind="toggle",  category="unitframes", tab="group", key="showPortraitsParty", label="CFG_PORTRAITS_PARTY" },
	{ kind="dropdown",category="unitframes", tab="group", key="portraitSideParty",  label="CFG_PORTRAIT_SIDE",
	  options = {
	    { value="LEFT",  label="CFG_SIDE_LEFT"  },
	    { value="RIGHT", label="CFG_SIDE_RIGHT" },
	  } },

	-- UnitFrames > Полоса заклинаний
	{ kind="toggle", category="unitframes", tab="cast", key="showPlayerCast", label="CFG_PCAST"        },
	{ kind="toggle", category="unitframes", tab="cast", key="showTargetCast", label="CFG_TCAST"        },
	{ kind="toggle", category="unitframes", tab="cast", key="interruptCastOnEsc", label="CFG_ESC_INTERRUPT" },

	-- UnitFrames > Цвета (full ElvUI port)
	{ kind="toggle", category="unitframes", tab="colors", key="hpGradient",  label="CFG_HP_GRADIENT"       },
	{ kind="color",  category="unitframes", tab="colors", key="hpGeneric",   label="CFG_COL_HP"            },
	{ kind="color",  category="unitframes", tab="colors", key="mpMana",      label="CFG_COL_MP_MANA"       },
	{ kind="color",  category="unitframes", tab="colors", key="mpEnergy",    label="CFG_COL_MP_ENERGY"     },
	{ kind="color",  category="unitframes", tab="colors", key="cast",        label="CFG_COL_CAST"          },
	{ kind="color",  category="unitframes", tab="colors", key="castFreeze",  label="CFG_COL_CAST_FREEZE"   },
	{ kind="color",  category="unitframes", tab="colors", key="buffPositive",label="CFG_COL_BUFF_POSITIVE" },
	{ kind="color",  category="unitframes", tab="colors", key="deadFill",    label="CFG_COL_DEAD"          },
	{ kind="color",  category="unitframes", tab="colors", key="farFill",     label="CFG_COL_FAR"           },
	{ kind="color",  category="unitframes", tab="colors", key="offlineFill", label="CFG_COL_OFFLINE"       },
	{ kind="color",  category="unitframes", tab="colors", key="threatHigh",  label="CFG_COL_THREAT"        },
	{ kind="color",  category="unitframes", tab="colors", key="groupBg",     label="CFG_COL_GROUPBG"       },
	{ kind="color",  category="unitframes", tab="colors", key="barBg",       label="CFG_COL_BAR_BG"        },
	{ kind="color",  category="unitframes", tab="colors", key="absorb",      label="CFG_COL_ABSORB"        },
	{ kind="color",  category="unitframes", tab="colors", key="invulnerable",label="CFG_COL_INVULN"        },

	-- Nameplates > Общие
	{ kind="toggle",  category="nameplates", tab="general", key="nameplatesEnabled", label="CFG_NP_ENABLED" },
	{ kind="toggle",  category="nameplates", tab="general", key="npHideStockOvertips", label="CFG_NP_HIDE_STOCK" },
	{ kind="toggle",  category="nameplates", tab="general", key="npShowName",        label="CFG_NP_NAME" },
	{ kind="toggle",  category="nameplates", tab="general", key="npShowLevel",       label="CFG_NP_LEVEL" },
	{ kind="toggle",  category="nameplates", tab="general", key="npQualityMark",     label="CFG_NP_QUALITY" },
	{ kind="toggle", category="nameplates", tab="general", key="npQualityBadge", label="NP_QUALITYBADGE" },
	{ kind="toggle", category="nameplates", tab="general", key="npClassBadge", label="NP_CLASSBADGE" },
	{ kind="toggle", category="nameplates", tab="general", key="npRoleBadge", label="NP_ROLEBADGE" },
	{ kind="toggle", category="nameplates", tab="general", key="npGuild", label="NP_GUILD" },
	{ kind="toggle", category="nameplates", tab="general", key="npTitle", label="NP_TITLE" },
	{ kind="toggle", category="nameplates", tab="general", key="npOwner", label="NP_OWNER" },
	{ kind="toggle", category="nameplates", tab="general", key="npWarFlag", label="NP_WARFLAG" },
	{ kind="toggle", category="nameplates", tab="general", key="npTeam", label="NP_TEAM" },
	{ kind="toggle",  category="nameplates", tab="general", key="npBackdropFromFill",  label="CFG_NP_BACKDROP" },
	{ kind="stepper", category="nameplates", tab="general", key="npBossScale",       label="CFG_NP_BOSS_SCALE",
	  min=1, max=1.75, step=0.05 },
	{ kind="stepper", category="nameplates", tab="general", key="npMaxCount",        label="CFG_NP_MAX",
	  min=10, max=100, step=5 },
	{ kind="dropdown", category="nameplates", tab="general", key="npSample", label="NP_SAMPLE", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="casting", label="NP_OPT_CASTING" }, { value="control", label="NP_OPT_CONTROL" }, { value="aggro", label="NP_OPT_AGGRO" }, { value="hover", label="NP_OPT_HOVER" } } },
	{ kind="action", category="nameplates", tab="general", key="npPreview", label="NP_PREVIEW", handler=function() npPreviewEditor() end },

	-- Nameplates > Типы юнитов
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyNpc",       key="npEnemyNpcEnabled",        label="CFG_NP_T_ENABLED"  },
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyNpc",       key="npEnemyNpcNameOnly",       label="CFG_NP_T_NAMEONLY" },
	{ kind="dropdown", category="nameplates", tab="types", unit="npEnemyNpc",      key="npEnemyNpcHealthText",     label="CFG_NP_T_HPTEXT", options = NP_HPTEXT_OPTIONS },
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyNpc", key="npEnemyNpcAuras", label="NP_AURAS" },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyNpc",       key="npEnemyNpcWidth",          label="CFG_NP_WIDTH", min=60, max=200, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyNpc",       key="npEnemyNpcBarHeight",      label="CFG_NP_BAR_H", min=6, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyNpc", key="npEnemyNpcRange", label="NP_RANGE", min=0, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyNpc", key="npEnemyNpcCap", label="NP_CAP", min=0, max=100, step=5 },
	{ kind="action", category="nameplates", tab="types", unit="npEnemyNpc", key="npEnemyNpcCopy", label="NP_COPY", handler=function() npCopyType( "npEnemyNpc" ) end },
	{ kind="toggle", category="nameplates", tab="types", unit="npNeutralNpc",     key="npNeutralNpcEnabled",      label="CFG_NP_T_ENABLED"  },
	{ kind="toggle", category="nameplates", tab="types", unit="npNeutralNpc",     key="npNeutralNpcNameOnly",     label="CFG_NP_T_NAMEONLY" },
	{ kind="dropdown", category="nameplates", tab="types", unit="npNeutralNpc",    key="npNeutralNpcHealthText",   label="CFG_NP_T_HPTEXT", options = NP_HPTEXT_OPTIONS },
	{ kind="toggle", category="nameplates", tab="types", unit="npNeutralNpc", key="npNeutralNpcAuras", label="NP_AURAS" },
	{ kind="stepper", category="nameplates", tab="types", unit="npNeutralNpc",     key="npNeutralNpcWidth",        label="CFG_NP_WIDTH", min=60, max=200, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npNeutralNpc",     key="npNeutralNpcBarHeight",    label="CFG_NP_BAR_H", min=6, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npNeutralNpc", key="npNeutralNpcRange", label="NP_RANGE", min=0, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="types", unit="npNeutralNpc", key="npNeutralNpcCap", label="NP_CAP", min=0, max=100, step=5 },
	{ kind="action", category="nameplates", tab="types", unit="npNeutralNpc", key="npNeutralNpcCopy", label="NP_COPY", handler=function() npCopyType( "npNeutralNpc" ) end },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyNpc",    key="npFriendlyNpcEnabled",     label="CFG_NP_T_ENABLED"  },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyNpc",    key="npFriendlyNpcNameOnly",    label="CFG_NP_T_NAMEONLY" },
	{ kind="dropdown", category="nameplates", tab="types", unit="npFriendlyNpc",   key="npFriendlyNpcHealthText",  label="CFG_NP_T_HPTEXT", options = NP_HPTEXT_OPTIONS },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyNpc", key="npFriendlyNpcAuras", label="NP_AURAS" },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyNpc",    key="npFriendlyNpcWidth",       label="CFG_NP_WIDTH", min=60, max=200, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyNpc",    key="npFriendlyNpcBarHeight",   label="CFG_NP_BAR_H", min=6, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyNpc", key="npFriendlyNpcRange", label="NP_RANGE", min=0, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyNpc", key="npFriendlyNpcCap", label="NP_CAP", min=0, max=100, step=5 },
	{ kind="action", category="nameplates", tab="types", unit="npFriendlyNpc", key="npFriendlyNpcCopy", label="NP_COPY", handler=function() npCopyType( "npFriendlyNpc" ) end },
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyPlayer",    key="npEnemyPlayerEnabled",     label="CFG_NP_T_ENABLED"  },
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyPlayer",    key="npEnemyPlayerNameOnly",    label="CFG_NP_T_NAMEONLY" },
	{ kind="dropdown", category="nameplates", tab="types", unit="npEnemyPlayer",   key="npEnemyPlayerHealthText",  label="CFG_NP_T_HPTEXT", options = NP_HPTEXT_OPTIONS },
	{ kind="toggle", category="nameplates", tab="types", unit="npEnemyPlayer", key="npEnemyPlayerAuras", label="NP_AURAS" },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyPlayer",    key="npEnemyPlayerWidth",       label="CFG_NP_WIDTH", min=60, max=200, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyPlayer",    key="npEnemyPlayerBarHeight",   label="CFG_NP_BAR_H", min=6, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyPlayer", key="npEnemyPlayerRange", label="NP_RANGE", min=0, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="types", unit="npEnemyPlayer", key="npEnemyPlayerCap", label="NP_CAP", min=0, max=100, step=5 },
	{ kind="action", category="nameplates", tab="types", unit="npEnemyPlayer", key="npEnemyPlayerCopy", label="NP_COPY", handler=function() npCopyType( "npEnemyPlayer" ) end },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerEnabled",  label="CFG_NP_T_ENABLED"  },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerNameOnly", label="CFG_NP_T_NAMEONLY" },
	{ kind="dropdown", category="nameplates", tab="types", unit="npFriendlyPlayer",key="npFriendlyPlayerHealthText", label="CFG_NP_T_HPTEXT", options = NP_HPTEXT_OPTIONS },
	{ kind="toggle", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerAuras", label="NP_AURAS" },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerWidth",    label="CFG_NP_WIDTH", min=60, max=200, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerBarHeight",label="CFG_NP_BAR_H", min=6, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerRange", label="NP_RANGE", min=0, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerCap", label="NP_CAP", min=0, max=100, step=5 },
	{ kind="action", category="nameplates", tab="types", unit="npFriendlyPlayer", key="npFriendlyPlayerCopy", label="NP_COPY", handler=function() npCopyType( "npFriendlyPlayer" ) end },

	-- Nameplates > Заклинания
	{ kind="toggle",  category="nameplates", tab="cast", key="npShowCast",        label="CFG_NP_CAST" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastTargetOnly", label="NP_CASTTARGETONLY" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastName", label="NP_CASTNAME" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastTimer", label="NP_CASTTIMER" },
	{ kind="dropdown", category="nameplates", tab="cast", key="npCastIcon", label="NP_CASTICON", options={
		{ value="off", label="NP_OPT_OFF" }, { value="left", label="NP_OPT_LEFT" }, { value="right", label="NP_OPT_RIGHT" } } },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastReplace", label="NP_CASTREPLACE" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastVictim", label="NP_CASTVICTIM" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastChannel", label="NP_CASTCHANNEL" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastSpark", label="NP_CASTSPARK" },
	{ kind="toggle", category="nameplates", tab="cast", key="npCastRecover", label="NP_CASTRECOVER" },
	{ kind="stepper", category="nameplates", tab="cast", key="npCastHeight", label="NP_CASTHEIGHT", min=3, max=24, step=1 },
	{ kind="stepper", category="nameplates", tab="cast", key="npCastWidth", label="NP_CASTWIDTH", min=50, max=130, step=5 },
	{ kind="stepper", category="nameplates", tab="cast", key="npCastGap", label="NP_CASTGAP", min=0, max=14, step=1 },
	{ kind="stepper", category="nameplates", tab="cast", key="npCastFont", label="NP_CASTFONT", min=9, max=20, step=1 },
	{ kind="stepper", category="nameplates", tab="cast", key="npCastScale", label="NP_CASTSCALE", min=1, max=1.5, step=0.05 },
	{ kind="input", category="nameplates", tab="cast", key="npCastList", label="NP_CASTLIST" },

	-- Nameplates > Эффекты
	{ kind="toggle",  category="nameplates", tab="effects", key="npShowDebuffs",     label="CFG_NP_DEBUFFS" },
	{ kind="stepper", category="nameplates", tab="effects", key="npMaxDebuffs",      label="CFG_NP_DEBUFFS_MAX",
	  min=1, max=12, step=1 },
	{ kind="stepper", category="nameplates", tab="effects", key="npDebuffSize",      label="CFG_NP_DEBUFFS_SIZE",
	  min=12, max=32, step=2 },
	{ kind="toggle", category="nameplates", tab="effects", key="npAuraEvents", label="NP_AURAEVENTS" },
	{ kind="toggle", category="nameplates", tab="effects", key="npAuraTimers", label="NP_AURATIMERS" },
	{ kind="stepper", category="nameplates", tab="effects", key="npAuraExpire", label="NP_AURAEXPIRE", min=0, max=15, step=1 },
	{ kind="toggle", category="nameplates", tab="effects", key="npAuraBuffs", label="NP_AURABUFFS" },
	{ kind="toggle", category="nameplates", tab="effects", key="npAuraNames", label="NP_AURANAMES" },
	{ kind="stepper", category="nameplates", tab="effects", key="npAuraPerRow", label="NP_AURAPERROW", min=1, max=12, step=1 },
	{ kind="dropdown", category="nameplates", tab="effects", key="npAuraAlign", label="NP_AURAALIGN", options={
		{ value="left", label="NP_OPT_LEFT" }, { value="center", label="NP_OPT_CENTER" }, { value="right", label="NP_OPT_RIGHT" } } },
	{ kind="toggle", category="nameplates", tab="effects", key="npAuraReverse", label="NP_AURAREVERSE" },

	-- Nameplates > Фильтры аур
	{ kind="toggle",  category="nameplates", tab="filters", key="npDebuffsOnlyMine", label="CFG_NP_DEBUFFS_MINE" },
	{ kind="toggle", category="nameplates", tab="filters", key="npAuraControl", label="NP_AURACONTROL" },
	{ kind="toggle", category="nameplates", tab="filters", key="npAuraSlows", label="NP_AURASLOWS" },
	{ kind="toggle", category="nameplates", tab="filters", key="npAuraMagic", label="NP_AURAMAGIC" },
	{ kind="toggle", category="nameplates", tab="filters", key="npAuraImportant", label="NP_AURAIMPORTANT" },
	{ kind="dropdown", category="nameplates", tab="filters", key="npAuraSource", label="NP_AURASOURCE", options={
		{ value="all", label="NP_OPT_ALL" }, { value="mine", label="NP_OPT_MINE" } } },
	{ kind="stepper", category="nameplates", tab="filters", key="npAuraTime", label="NP_AURATIME", min=0, max=300, step=5 },
	{ kind="input", category="nameplates", tab="filters", key="npAuraList", label="NP_AURALIST" },
	{ kind="toggle", category="nameplates", tab="filters", key="npAuraStrict", label="NP_AURASTRICT" },
	{ kind="input", category="nameplates", tab="filters", key="npAuraBlock", label="NP_AURABLOCK" },
	{ kind="input", category="nameplates", tab="filters", key="npAuraDefense", label="NP_AURADEFENSE" },

	-- Nameplates > Здоровье
	{ kind="stepper", category="nameplates", tab="health", key="npLowHealthPct",      label="CFG_NP_LOW_PCT",
	  min=0, max=99, step=5 },
	{ kind="stepper", category="nameplates", tab="health", key="npCriticalHealthPct", label="CFG_NP_CRIT_PCT",
	  min=0, max=99, step=5 },
	{ kind="toggle",  category="nameplates", tab="health", key="npCutaway", profileKey="npCutawayEnabled", label="CFG_NP_CUTAWAY" },
	{ kind="stepper", category="nameplates", tab="health", key="npCutawayMs",         label="CFG_NP_CUTAWAY_MS",
	  min=100, max=1000, step=50 },
	{ kind="toggle", category="nameplates", tab="health", key="npAbsorb", label="NP_ABSORB" },
	{ kind="toggle", category="nameplates", tab="health", key="npInvulnerable", label="NP_INVULNERABLE" },
	{ kind="input", category="nameplates", tab="health", key="npThresholds", label="NP_THRESHOLDS" },
	{ kind="toggle", category="nameplates", tab="health", key="npHideFull", label="NP_HIDEFULL" },
	{ kind="toggle", category="nameplates", tab="health", key="npHpInside", label="NP_HPINSIDE" },
	{ kind="stepper", category="nameplates", tab="health", key="npHpFont", label="NP_HPFONT", min=9, max=20, step=1 },
	{ kind="toggle", category="nameplates", tab="health", key="npHpSmooth", label="NP_HPSMOOTH" },
	{ kind="toggle", category="nameplates", tab="health", key="npCriticalGlow", label="NP_CRITICALGLOW" },
	{ kind="toggle", category="nameplates", tab="health", key="npMana", label="NP_MANA" },
	{ kind="toggle", category="nameplates", tab="health", key="npClassResources", label="NP_CLASSRESOURCES" },
	{ kind="toggle", category="nameplates", tab="health", key="npDistance", label="NP_DISTANCE" },

	-- Nameplates > Видимость
	{ kind="dropdown", category="nameplates", tab="visibility", key="npWorld", label="NP_WORLD", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="hostile", label="NP_OPT_HOSTILE" }, { value="group", label="NP_OPT_GROUP" }, { value="combat", label="NP_OPT_COMBAT" }, { value="names", label="NP_OPT_NAMES" } } },
	{ kind="dropdown", category="nameplates", tab="visibility", key="npParty", label="NP_PARTY", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="hostile", label="NP_OPT_HOSTILE" }, { value="group", label="NP_OPT_GROUP" }, { value="combat", label="NP_OPT_COMBAT" }, { value="names", label="NP_OPT_NAMES" } } },
	{ kind="dropdown", category="nameplates", tab="visibility", key="npRaid", label="NP_RAID", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="hostile", label="NP_OPT_HOSTILE" }, { value="group", label="NP_OPT_GROUP" }, { value="combat", label="NP_OPT_COMBAT" }, { value="names", label="NP_OPT_NAMES" } } },
	{ kind="dropdown", category="nameplates", tab="visibility", key="npBattle", label="NP_BATTLE", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="hostile", label="NP_OPT_HOSTILE" }, { value="group", label="NP_OPT_GROUP" }, { value="combat", label="NP_OPT_COMBAT" }, { value="names", label="NP_OPT_NAMES" } } },
	{ kind="dropdown", category="nameplates", tab="visibility", key="npInCombat", label="NP_INCOMBAT", options={
		{ value="normal", label="NP_OPT_NORMAL" }, { value="hostile", label="NP_OPT_HOSTILE" }, { value="group", label="NP_OPT_GROUP" }, { value="names", label="NP_OPT_NAMES" } } },
	{ kind="toggle",  category="nameplates", tab="visibility", key="npCombatOnly",       label="CFG_NP_COMBAT_ONLY" },
	{ kind="toggle",  category="nameplates", tab="visibility", key="npHideFriendlyPets", label="CFG_NP_HIDE_FR_PETS" },
	{ kind="toggle",  category="nameplates", tab="visibility", key="npHideEnemyPets",    label="CFG_NP_HIDE_EN_PETS" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npHideSummons", label="NP_HIDESUMMONS" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npHideCritters", label="NP_HIDECRITTERS" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npGroupOnly", label="NP_GROUPONLY" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npInjured", label="NP_INJURED" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npPersonal", label="NP_PERSONAL" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npPrioritizeCast", label="NP_PRIORITIZECAST" },
	{ kind="stepper", category="nameplates", tab="visibility", key="npMaxDistance",     label="CFG_NP_DIST",
	  min=20, max=100, step=5 },
	{ kind="stepper", category="nameplates", tab="visibility", key="npFarName", label="NP_FARNAME", min=0, max=100, step=5 },
	{ kind="toggle", category="nameplates", tab="visibility", key="npFadeDistance", label="NP_FADEDISTANCE" },
	{ kind="toggle", category="nameplates", tab="visibility", key="npReduceOverlap", label="NP_REDUCEOVERLAP" },
	{ kind="stepper", category="nameplates", tab="visibility", key="npOffset", label="NP_OFFSET", min=0, max=3, step=0.1 },

	-- Nameplates > Оформление
	{ kind="stepper", category="nameplates", tab="style", key="npNameFont", label="NP_NAMEFONT", min=10, max=24, step=1 },
	{ kind="dropdown", category="nameplates", tab="style", key="npNameAlign", label="NP_NAMEALIGN", options={
		{ value="left", label="NP_OPT_LEFT" }, { value="center", label="NP_OPT_CENTER" }, { value="right", label="NP_OPT_RIGHT" } } },
	{ kind="stepper", category="nameplates", tab="style", key="npNameOffset", label="NP_NAMEOFFSET", min=-8, max=8, step=1 },
	{ kind="stepper", category="nameplates", tab="style", key="npHpOffset", label="NP_HPOFFSET", min=-8, max=8, step=1 },
	{ kind="toggle", category="nameplates", tab="style", key="npNameInside", label="NP_NAMEINSIDE" },
	{ kind="toggle", category="nameplates", tab="style", key="npScaleText", label="NP_SCALETEXT" },
	{ kind="dropdown", category="nameplates", tab="style", key="npTexture", label="NP_TEXTURE", options={
		{ value="flat", label="NP_OPT_FLAT" }, { value="shine", label="NP_OPT_SHINE" }, { value="stripes", label="NP_OPT_STRIPES" } } },
	{ kind="stepper", category="nameplates", tab="style", key="npBorder", label="NP_BORDER", min=0, max=4, step=1 },
	{ kind="stepper", category="nameplates", tab="style", key="npNormalScale", label="NP_NORMALSCALE", min=0.5, max=1.5, step=0.05 },
	{ kind="stepper", category="nameplates", tab="style", key="npSmallScale", label="NP_SMALLSCALE", min=0.5, max=1.5, step=0.05 },
	{ kind="stepper", category="nameplates", tab="style", key="npAuraOffset", label="NP_AURAOFFSET", min=-32, max=32, step=1 },

	-- Nameplates > Цвета
	{ kind="toggle", category="nameplates", tab="colors", key="npClassColors",  label="CFG_NP_CLASSCOLORS" },
	{ kind="toggle", category="nameplates", tab="colors", key="npLevelDiffColor", label="CFG_NP_LEVELDIFF" },
	{ kind="toggle", category="nameplates", tab="colors", key="npAllyColors", label="NP_ALLYCOLORS" },
	{ kind="toggle", category="nameplates", tab="colors", key="npGuildColor", label="NP_GUILDCOLOR" },
	{ kind="toggle", category="nameplates", tab="colors", key="npTappedColor",   label="CFG_NP_TAPPED" },
	{ kind="color",  category="nameplates", tab="colors", key="npTapped",       label="CFG_NP_COL_TAPPED" },
	{ kind="color",  category="nameplates", tab="colors", key="npEnemy",        label="CFG_NP_COL_ENEMY" },
	{ kind="color",  category="nameplates", tab="colors", key="npNeutral",      label="CFG_NP_COL_NEUTRAL" },
	{ kind="color",  category="nameplates", tab="colors", key="npFriendly",     label="CFG_NP_COL_FRIENDLY" },
	{ kind="color",  category="nameplates", tab="colors", key="npBarBg",        label="CFG_NP_COL_BARBG" },
	{ kind="color", category="nameplates", tab="colors", key="npAllyTint", label="NP_ALLYTINT" },
	{ kind="color", category="nameplates", tab="colors", key="npGuildTint", label="NP_GUILDTINT" },
	{ kind="color",  category="nameplates", tab="colors", key="npHealthLow",    label="CFG_NP_COL_LOW"   },
	{ kind="color",  category="nameplates", tab="colors", key="npHealthCrit",   label="CFG_NP_COL_CRIT"  },
	{ kind="color",  category="nameplates", tab="colors", key="npTargetBorder",     label="CFG_NP_COL_TGT" },
	{ kind="color",  category="nameplates", tab="colors", key="npHoverBorder",      label="CFG_NP_COL_HOVER" },
	{ kind="color", category="nameplates", tab="colors", key="npDanger", label="NP_DANGER" },
	{ kind="color", category="nameplates", tab="colors", key="npChannel", label="NP_CHANNEL" },
	{ kind="color",  category="nameplates", tab="colors", key="npCutaway",      label="CFG_NP_COL_CUTAWAY" },
	{ kind="color", category="nameplates", tab="colors", key="npOutline", label="NP_OUTLINE" },

	-- Nameplates > Цель
	{ kind="toggle", category="nameplates", tab="target", key="npTargetAlwaysShow", label="CFG_NP_TGT_ALWAYS" },
	{ kind="toggle", category="nameplates", tab="target", key="npTargetFullPlate",  label="CFG_NP_TGT_FULL" },
	{ kind="toggle", category="nameplates", tab="target", key="npTargetHighlight",  label="CFG_NP_TGT_HILITE" },
	{ kind="toggle", category="nameplates", tab="target", key="npHoverHighlight",   label="CFG_NP_HOVER" },
	{ kind="toggle", category="nameplates", tab="target", key="npTargetRim", label="NP_TARGETRIM" },
	{ kind="toggle", category="nameplates", tab="target", key="npHoverRim", label="NP_HOVERRIM" },
	{ kind="toggle", category="nameplates", tab="target", key="npTargetWash", label="NP_TARGETWASH" },
	{ kind="toggle", category="nameplates", tab="target", key="npHoverWash", label="NP_HOVERWASH" },
	{ kind="toggle", category="nameplates", tab="target", key="npHoverBright", label="NP_HOVERBRIGHT" },
	{ kind="toggle", category="nameplates", tab="target", key="npNameTarget", label="NP_NAMETARGET" },
	{ kind="stepper", category="nameplates", tab="target", key="npTargetScale",    label="CFG_NP_TGT_SCALE",
	  min=1, max=1.75, step=0.05 },
	{ kind="stepper", category="nameplates", tab="target", key="npTargetGlowSize",  label="CFG_NP_GLOW_SIZE",
	  min=2, max=6, step=1 },
	{ kind="dropdown", category="nameplates", tab="target", key="npArrows", label="NP_ARROWS", options={
		{ value="off", label="NP_OPT_OFF" }, { value="top", label="NP_OPT_TOP" }, { value="sides", label="NP_OPT_SIDES" }, { value="both", label="NP_OPT_BOTH" } } },
	{ kind="toggle", category="nameplates", tab="target", key="npArrowClass", label="NP_ARROWCLASS" },
	{ kind="stepper", category="nameplates", tab="target", key="npArrowSize", label="NP_ARROWSIZE", min=8, max=24, step=2 },
	{ kind="stepper", category="nameplates", tab="target", key="npArrowGap", label="NP_ARROWGAP", min=0, max=12, step=1 },
	{ kind="toggle", category="nameplates", tab="target", key="npSmoothTarget", label="NP_SMOOTHTARGET" },
	{ kind="toggle", category="nameplates", tab="target", key="npFadeIn",          label="CFG_NP_FADE_IN" },
	{ kind="toggle", category="nameplates", tab="target", key="npDimOthers",        label="CFG_NP_DIM" },
	{ kind="toggle", category="nameplates", tab="target", key="npDimWithTarget", label="NP_DIMWITHTARGET" },
	{ kind="stepper", category="nameplates", tab="target", key="npDimAlpha",        label="CFG_NP_DIM_ALPHA",
	  min=10, max=100, step=5 },

	-- Nameplates > Агро
	{ kind="toggle",  category="nameplates", tab="threat", key="npThreat",            label="CFG_NP_THREAT" },
	{ kind="toggle",  category="nameplates", tab="threat", key="npThreatTank",        label="CFG_NP_THREAT_TANK" },
	{ kind="toggle", category="nameplates", tab="threat", key="npAttackers", label="NP_ATTACKERS" },
	{ kind="dropdown", category="nameplates", tab="threat", key="npThreatMode", label="NP_THREATMODE", options={
		{ value="fill", label="NP_OPT_FILL" }, { value="border", label="NP_OPT_BORDER" }, { value="name", label="NP_OPT_NAME" } } },
	{ kind="toggle", category="nameplates", tab="threat", key="npThreatName", label="NP_THREATNAME" },
	{ kind="toggle", category="nameplates", tab="threat", key="npThreatGroup", label="NP_THREATGROUP" },
	{ kind="toggle", category="nameplates", tab="threat", key="npThreatAuto", label="NP_THREATAUTO" },
	{ kind="toggle", category="nameplates", tab="threat", key="npThreatRoles", label="NP_THREATROLES" },
	{ kind="toggle", category="nameplates", tab="threat", key="npThreatPet", label="NP_THREATPET" },
	{ kind="stepper", category="nameplates", tab="threat", key="npThreatScale", label="NP_THREATSCALE", min=1, max=1.5, step=0.05 },
	{ kind="color",  category="nameplates", tab="threat", key="npThreatBad",   label="CFG_NP_COL_THREAT_BAD" },
	{ kind="color",  category="nameplates", tab="threat", key="npThreatGood",  label="CFG_NP_COL_THREAT_GOOD" },

	-- Nameplates > Задания и службы
	{ kind="toggle",  category="nameplates", tab="quests", key="npShowQuestMark",   label="CFG_NP_QUEST_MARK" },
	{ kind="toggle", category="nameplates", tab="quests", key="npObjective", label="NP_OBJECTIVE" },
	{ kind="toggle", category="nameplates", tab="quests", key="npQuestCount", label="NP_QUESTCOUNT" },
	{ kind="toggle", category="nameplates", tab="quests", key="npQuestType", label="NP_QUESTTYPE" },
	{ kind="toggle", category="nameplates", tab="quests", key="npQuestCurrent", label="NP_QUESTCURRENT" },
	{ kind="toggle", category="nameplates", tab="quests", key="npQuestPriority", label="NP_QUESTPRIORITY" },
	{ kind="toggle", category="nameplates", tab="quests", key="npQuestColor", label="NP_QUESTCOLOR" },
	{ kind="toggle", category="nameplates", tab="quests", key="npHideTrader", label="NP_HIDETRADER" },
	{ kind="toggle", category="nameplates", tab="quests", key="npHideMail", label="NP_HIDEMAIL" },
	{ kind="toggle", category="nameplates", tab="quests", key="npHidePortal", label="NP_HIDEPORTAL" },
	{ kind="toggle", category="nameplates", tab="quests", key="npHideServices", label="NP_HIDESERVICES" },
	{ kind="color", category="nameplates", tab="quests", key="npQuestTint", label="NP_QUESTTINT" },

	-- Nameplates > Наборы и перенос
	{ kind="action", category="nameplates", tab="presets", key="npActionMINIMAL", label="NP_ACTIONMINIMAL", handler=function() npAction( "MINIMAL" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionCLASSIC", label="NP_ACTIONCLASSIC", handler=function() npAction( "CLASSIC" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionCONTRAST", label="NP_ACTIONCONTRAST", handler=function() npAction( "CONTRAST" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionTANK", label="NP_TANK", half=true, handler=function() npAction( "TANK" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionHEAL", label="NP_HEAL", half=true, handler=function() npAction( "HEAL" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionPVP", label="NP_PVP", half=true, handler=function() npAction( "PVP" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionWORLD_MODE", label="NP_WORLD_MODE", half=true, handler=function() npAction( "WORLD_MODE" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionUNDO", label="NP_UNDO", handler=function() npAction( "UNDO" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionEXPORT", label="NP_EXPORT", half=true, handler=function() npAction( "EXPORT" ) end },
	{ kind="action", category="nameplates", tab="presets", key="npActionIMPORT", label="NP_IMPORT", half=true, handler=function() npAction( "IMPORT" ) end },

	-- UnitFrames > Радиус
	-- one threshold and one alpha for the target frame and the party/raid slots
	{ kind="toggle", category="unitframes", tab="range", key="rangeFadeTarget",  label="CFG_UF_RANGEFADE"  },
	{ kind="toggle", category="unitframes", tab="range", key="rangeFadeEnabled", label="CFG_RANGE_FADE"    },
	{ kind="stepper",category="unitframes", tab="range", key="rangeFadeDistance", label="CFG_UF_RANGEDIST",
	  min=10, max=120, step=5 },
	{ kind="stepper",category="unitframes", tab="range", key="rangeFadeAlpha",   label="CFG_RANGE_ALPHA",
	  min=10, max=100, step=5 },

	-- UnitFrames > Aura Bars (Player): independent per-stack settings.
	{ kind="toggle",   category="unitframes", tab="single", unit="player", key="showPlayerPvpFlag",          label="CFG_PVPFLAG_SHOW" },
	{ kind="toggle",   category="unitframes", tab="single", unit="player", key="showPlayerBuffs",            label="CFG_BUFFS_SHOW" },
	{ kind="toggle",   category="unitframes", tab="single", unit="player", key="showPlayerAuraBars",         label="CFG_AB_SHOW" },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerMax",           label="CFG_AB_MAX",     min=1,   max=30,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerHeight",        label="CFG_AB_HEIGHT",  min=10,  max=30,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerWidth",         label="CFG_AB_WIDTH",   min=100, max=400,   step=10 },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerSpacing",       label="CFG_AB_SPACING", min=0,   max=10,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerMinDuration",   label="CFG_AB_MIN_DUR", min=0,   max=3600,  step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="player", key="auraBarPlayerMaxDuration",   label="CFG_AB_MAX_DUR", min=0,   max=86400, step=60 },
	{ kind="toggle",   category="unitframes", tab="single", unit="player", key="auraBarPlayerAbbrev",        label="CFG_AB_ABBREV"   },
	{ kind="toggle",   category="unitframes", tab="single", unit="player", key="auraBarPlayerReverseFill",   label="CFG_AB_REVERSE"  },
	{ kind="dropdown", category="unitframes", tab="single", unit="player", key="auraBarPlayerSortMethod",    label="CFG_AB_SORT",
	  options = {
		{ value = "TIME_DESC", label = "CFG_AB_SORT_TIME_DESC" },
		{ value = "TIME_ASC",  label = "CFG_AB_SORT_TIME_ASC"  },
		{ value = "NAME",      label = "CFG_AB_SORT_NAME"      },
		{ value = "INDEX",     label = "CFG_AB_SORT_INDEX"     },
	  } },
	{ kind="dropdown", category="unitframes", tab="single", unit="player", key="auraBarPlayerFilter",        label="CFG_AB_FILTER",
	  options = {
		{ value = "POSITIVE", label = "CFG_AB_FILTER_POSITIVE" },
		{ value = "NEGATIVE", label = "CFG_AB_FILTER_NEGATIVE" },
		{ value = "ALL",      label = "CFG_AB_FILTER_ALL"      },
		{ value = "MINE",     label = "CFG_AB_FILTER_MINE"     },
		{ value = "NOT_MINE", label = "CFG_AB_FILTER_NOT_MINE" },
	  } },
	{ kind="input",    category="unitframes", tab="single", unit="player", key="customTextPlayer", label="CFG_UF_CTEXT" },
	{ kind="listbtn",  category="unitframes", tab="single", unit="player", key="auraBarPlayerWhitelist",     label="CFG_AB_WHITELIST" },
	{ kind="listbtn",  category="unitframes", tab="single", unit="player", key="auraBarPlayerBlacklist",     label="CFG_AB_BLACKLIST" },

	-- UnitFrames > Aura Bars (Target).
	{ kind="toggle",   category="unitframes", tab="single", unit="target", key="showTargetPvpFlag",          label="CFG_PVPFLAG_SHOW" },
	{ kind="toggle",   category="unitframes", tab="single", unit="target", key="showTargetBuffs",            label="CFG_BUFFS_SHOW" },
	{ kind="toggle",   category="unitframes", tab="single", unit="target", key="showTargetAuraBars",         label="CFG_AB_SHOW" },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetMax",           label="CFG_AB_MAX",     min=1,   max=30,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetHeight",        label="CFG_AB_HEIGHT",  min=10,  max=30,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetWidth",         label="CFG_AB_WIDTH",   min=100, max=400,   step=10 },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetSpacing",       label="CFG_AB_SPACING", min=0,   max=10,    step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetMinDuration",   label="CFG_AB_MIN_DUR", min=0,   max=3600,  step=1  },
	{ kind="stepper",  category="unitframes", tab="single", unit="target", key="auraBarTargetMaxDuration",   label="CFG_AB_MAX_DUR", min=0,   max=86400, step=60 },
	{ kind="toggle",   category="unitframes", tab="single", unit="target", key="auraBarTargetAbbrev",        label="CFG_AB_ABBREV"   },
	{ kind="toggle",   category="unitframes", tab="single", unit="target", key="auraBarTargetReverseFill",   label="CFG_AB_REVERSE"  },
	{ kind="dropdown", category="unitframes", tab="single", unit="target", key="auraBarTargetSortMethod",    label="CFG_AB_SORT",
	  options = {
		{ value = "TIME_DESC", label = "CFG_AB_SORT_TIME_DESC" },
		{ value = "TIME_ASC",  label = "CFG_AB_SORT_TIME_ASC"  },
		{ value = "NAME",      label = "CFG_AB_SORT_NAME"      },
		{ value = "INDEX",     label = "CFG_AB_SORT_INDEX"     },
	  } },
	{ kind="dropdown", category="unitframes", tab="single", unit="target", key="auraBarTargetFilter",        label="CFG_AB_FILTER",
	  options = {
		{ value = "POSITIVE", label = "CFG_AB_FILTER_POSITIVE" },
		{ value = "NEGATIVE", label = "CFG_AB_FILTER_NEGATIVE" },
		{ value = "ALL",      label = "CFG_AB_FILTER_ALL"      },
		{ value = "MINE",     label = "CFG_AB_FILTER_MINE"     },
		{ value = "NOT_MINE", label = "CFG_AB_FILTER_NOT_MINE" },
	  } },
	{ kind="input",    category="unitframes", tab="single", unit="target", key="customTextTarget", label="CFG_UF_CTEXT" },
	{ kind="listbtn",  category="unitframes", tab="single", unit="target", key="auraBarTargetWhitelist",     label="CFG_AB_WHITELIST" },
	{ kind="listbtn",  category="unitframes", tab="single", unit="target", key="auraBarTargetBlacklist",     label="CFG_AB_BLACKLIST" },

	-- Information (ElvUI port)
	{ kind="label", category="info", tab="default", key="info_title",   text=function() return L.CFG_INFO_TITLE end },
	{ kind="label", category="info", tab="default", key="info_version", text=function() return string.format( L.CFG_INFO_VERSION_FMT, tostring( ADDON_VERSION or "dev" ) ) end },
	{ kind="label", category="info", tab="default", key="info_orig",    text=function() return L.CFG_INFO_ORIG end },
	{ kind="label", category="info", tab="default", key="info_cmd",     text=function() return L.CFG_INFO_CMD end },

	-- Available Tags > Теги: the tags the oUF-Allods tags element knows
	-- (Libs/oUF-Allods/elements/tags.lua), for the CustomTexts field. One
	-- tag_t_<name> row per Tags.Methods entry — the harness holds the two lists
	-- equal. There are no colour tags: TextViews colour through CSS classes.
	{ kind="label", category="tags", tab="tags", key="tag_t_intro",     text=function() return L.CFG_TAG_T_INTRO     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_syntax",    text=function() return L.CFG_TAG_T_SYNTAX    end },
	{ kind="label", category="tags", tab="tags", key="tag_t_name",      text=function() return L.CFG_TAG_T_NAME      end },
	{ kind="label", category="tags", tab="tags", key="tag_t_level",     text=function() return L.CFG_TAG_T_LEVEL     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_class",     text=function() return L.CFG_TAG_T_CLASS     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_curhp",     text=function() return L.CFG_TAG_T_CURHP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_maxhp",     text=function() return L.CFG_TAG_T_MAXHP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_perhp",     text=function() return L.CFG_TAG_T_PERHP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_missinghp", text=function() return L.CFG_TAG_T_MISSINGHP end },
	{ kind="label", category="tags", tab="tags", key="tag_t_shorthp",   text=function() return L.CFG_TAG_T_SHORTHP   end },
	{ kind="label", category="tags", tab="tags", key="tag_t_curmp",     text=function() return L.CFG_TAG_T_CURMP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_maxmp",     text=function() return L.CFG_TAG_T_MAXMP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_permp",     text=function() return L.CFG_TAG_T_PERMP     end },
	{ kind="label", category="tags", tab="tags", key="tag_t_dead",      text=function() return L.CFG_TAG_T_DEAD      end },
	{ kind="label", category="tags", tab="tags", key="tag_t_note",      text=function() return L.CFG_TAG_T_NOTE      end },

	-- Available Tags > Текст полос: the bar-text format options, as a reference.
	{ kind="label", category="tags", tab="bartext", key="tag_n_intro",  text=function() return L.CFG_TAG_N_INTRO  end },
	{ kind="label", category="tags", tab="bartext", key="tag_n_curmax", text=function() return L.CFG_TAG_N_CURMAX end },
	{ kind="label", category="tags", tab="bartext", key="tag_n_cur",    text=function() return L.CFG_TAG_N_CUR    end },
	{ kind="label", category="tags", tab="bartext", key="tag_n_pct",    text=function() return L.CFG_TAG_N_PCT    end },
	{ kind="label", category="tags", tab="bartext", key="tag_n_dec",    text=function() return L.CFG_TAG_N_DEC    end },
	{ kind="label", category="tags", tab="bartext", key="tag_n_pref",   text=function() return L.CFG_TAG_N_PREF   end },

	-- Maps > Minimap (ElvUI port)
	{ kind="stepper", category="maps", tab="minimap", key="minimapTickMs",       label="CFG_MM_TICK_MS",
	  min=33, max=1000, step=33 },
	{ kind="stepper", category="maps", tab="minimap", key="minimapSize",          label="CFG_MM_SIZE",
	  min=120, max=400, step=10 },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapFooter",    label="CFG_MM_FOOTER" },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapPartyDots", label="CFG_MM_PARTY"  },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapPOI",       label="CFG_MM_POI"    },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapSos",       label="CFG_MM_SOS"    },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapSpouse",    label="CFG_MM_SPOUSE" },
	{ kind="toggle",  category="maps", tab="minimap", key="showMinimapQuests",    label="CFG_MM_QUESTS" },
	{ kind="stepper", category="maps", tab="minimap", key="minimapMapAlpha",      label="CFG_MM_ALPHA",
	  min=20, max=100, step=5 },
	-- The stock minimap in our shape (MinimapStock.lua).
	{ kind="toggle",  category="maps", tab="minimap", key="minimapStockSkin",     label="CFG_MM_STOCK_SKIN" },
	{ kind="stepper", category="maps", tab="minimap", key="minimapStockWidth",    label="CFG_MM_STOCK_W",
	  min=200, max=400, step=10 },
	{ kind="stepper", category="maps", tab="minimap", key="minimapStockHeight",   label="CFG_MM_STOCK_H",
	  min=120, max=400, step=10 },

	-- Tooltip > General (ElvUI port — applies to our BuffTooltip)
	{ kind="toggle",  category="tooltip", tab="default", key="tooltipEnable",       label="CFG_TT_ENABLE"      },
	{ kind="toggle",  category="tooltip", tab="default", key="tooltipFadeOut",      label="CFG_TT_FADEOUT"     },
	{ kind="toggle",  category="tooltip", tab="default", key="tooltipHideInCombat", label="CFG_TT_HIDE_COMBAT" },

	-- Module Control — stock-addon overrides
	{ kind="toggle", category="modulectrl", tab="default", key="useStockCastbar", label="CFG_USE_STOCK_CASTBAR" },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockBuffs",   label="CFG_USE_STOCK_BUFFS"   },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockRaid",    label="CFG_USE_STOCK_RAID"    },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockMinimap", label="CFG_MUI_MINIMAP", inverted=true },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockPlayer",  label="CFG_USE_STOCK_PLAYER"  },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockTarget",  label="CFG_USE_STOCK_TARGET"  },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockToT",     label="CFG_USE_STOCK_TOT"     },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockParty",   label="CFG_USE_STOCK_PARTY"   },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockPet",     label="CFG_USE_STOCK_PET"     },
	{ kind="toggle", category="modulectrl", tab="default", key="useStockMount",   label="CFG_USE_STOCK_MOUNT"   },

	-- Bard buff tracker (class-gated; settings always live but UI only renders for BARD).
	{ kind="toggle",  category="bard", tab="general", key="showBardBuffs",        label="CFG_BARD_ENABLE"  },
	{ kind="toggle",  category="bard", tab="general", key="showBardBuffsAttack",  label="CFG_BARD_ATTACK"  },
	{ kind="toggle",  category="bard", tab="general", key="showBardBuffsDefense", label="CFG_BARD_DEFENSE" },
	{ kind="toggle",  category="bard", tab="general", key="showBardBuffsGain",    label="CFG_BARD_GAIN"    },
	{ kind="toggle",  category="bard", tab="general", key="bardBuffsShowTimer",   label="CFG_BARD_TIMER"   },
	{ kind="stepper", category="bard", tab="general", key="bardBuffsIconSize",    label="CFG_BARD_SIZE",
	  min=16, max=64, step=4 },
	{ kind="stepper", category="bard", tab="general", key="bardBuffsAlpha",       label="CFG_BARD_ALPHA",
	  min=0, max=100, step=5 },
	-- DataBars > Experience / Reputation / Spark (Tier 1)
	{ kind="toggle",  category="datatexts", tab="general", key="showDataTexts", label="CFG_DT_SHOW" },
	{ kind="dropdown",category="datatexts", tab="general", key="dataTextSlot1", label="CFG_DT_SLOT1", options={ { value="none", label="CFG_DT_SRC_NONE" }, { value="fps", label="CFG_DT_SRC_FPS" }, { value="time", label="CFG_DT_SRC_TIME" }, { value="coords", label="CFG_DT_SRC_COORDS" }, { value="exp", label="CFG_DT_SRC_EXP" }, { value="spark", label="CFG_DT_SRC_SPARK" } } },
	{ kind="dropdown",category="datatexts", tab="general", key="dataTextSlot2", label="CFG_DT_SLOT2", options={ { value="none", label="CFG_DT_SRC_NONE" }, { value="fps", label="CFG_DT_SRC_FPS" }, { value="time", label="CFG_DT_SRC_TIME" }, { value="coords", label="CFG_DT_SRC_COORDS" }, { value="exp", label="CFG_DT_SRC_EXP" }, { value="spark", label="CFG_DT_SRC_SPARK" } } },
	{ kind="dropdown",category="datatexts", tab="general", key="dataTextSlot3", label="CFG_DT_SLOT3", options={ { value="none", label="CFG_DT_SRC_NONE" }, { value="fps", label="CFG_DT_SRC_FPS" }, { value="time", label="CFG_DT_SRC_TIME" }, { value="coords", label="CFG_DT_SRC_COORDS" }, { value="exp", label="CFG_DT_SRC_EXP" }, { value="spark", label="CFG_DT_SRC_SPARK" } } },
	{ kind="toggle",  category="databars", tab="exp", key="showExpBar", label="CFG_DB_SHOW" },
	{ kind="dropdown",category="databars", tab="exp", key="expBarOrient", label="CFG_DB_ORIENT", options={
	  { value="horizontal", label="CFG_DB_HORIZ" }, { value="vertical", label="CFG_DB_VERT" } } },
	{ kind="stepper", category="databars", tab="exp", key="expBarLength", label="CFG_DB_LENGTH", min=60, max=600, step=10 },
	{ kind="stepper", category="databars", tab="exp", key="expBarThickness", label="CFG_DB_THICK", min=6, max=48, step=1 },
	{ kind="dropdown",category="databars", tab="exp", key="expBarTextFmt", label="CFG_DB_TEXTFMT", options={
	  { value="cur_next_pct", label="CFG_DB_FMT_FULL" }, { value="pct", label="CFG_DB_FMT_PCT" }, { value="cur_next", label="CFG_DB_FMT_VAL" } } },
	{ kind="toggle",  category="databars", tab="exp", key="expBarRested", label="CFG_DB_EXP_RESTED" },
	{ kind="toggle",  category="databars", tab="exp", key="expBarHideAtMax", label="CFG_DB_HIDE_MAX" },
	{ kind="toggle",  category="databars", tab="exp", key="expBarTooltip", label="CFG_DB_TOOLTIP" },
	{ kind="toggle",  category="databars", tab="exp", key="hideStockProgressBars", label="CFG_DB_HIDE_STOCK" },
	{ kind="toggle",  category="databars", tab="rep", key="showRepBar", label="CFG_DB_SHOW" },
	{ kind="dropdown",category="databars", tab="rep", key="repBarOrient", label="CFG_DB_ORIENT", options={
	  { value="horizontal", label="CFG_DB_HORIZ" }, { value="vertical", label="CFG_DB_VERT" } } },
	{ kind="stepper", category="databars", tab="rep", key="repBarLength", label="CFG_DB_LENGTH", min=60, max=600, step=10 },
	{ kind="stepper", category="databars", tab="rep", key="repBarThickness", label="CFG_DB_THICK", min=6, max=48, step=1 },
	{ kind="dropdown",category="databars", tab="rep", key="repBarTextFmt", label="CFG_DB_TEXTFMT", options={
	  { value="cur_next_pct", label="CFG_DB_FMT_FULL" }, { value="pct", label="CFG_DB_FMT_PCT" }, { value="cur_next", label="CFG_DB_FMT_VAL" } } },
	{ kind="toggle",  category="databars", tab="rep", key="repBarAutoTrack", label="CFG_DB_REP_AUTO" },
	{ kind="toggle",  category="databars", tab="rep", key="repBarTooltip", label="CFG_DB_TOOLTIP" },
	{ kind="toggle",  category="databars", tab="spark", key="showSparkBar", label="CFG_DB_SHOW" },
	{ kind="dropdown",category="databars", tab="spark", key="sparkBarOrient", label="CFG_DB_ORIENT", options={
	  { value="horizontal", label="CFG_DB_HORIZ" }, { value="vertical", label="CFG_DB_VERT" } } },
	{ kind="stepper", category="databars", tab="spark", key="sparkBarLength", label="CFG_DB_LENGTH", min=60, max=600, step=10 },
	{ kind="stepper", category="databars", tab="spark", key="sparkBarThickness", label="CFG_DB_THICK", min=6, max=48, step=1 },
	{ kind="dropdown",category="databars", tab="spark", key="sparkBarTextFmt", label="CFG_DB_TEXTFMT", options={
	  { value="cur_next_pct", label="CFG_DB_FMT_FULL" }, { value="pct", label="CFG_DB_FMT_PCT" }, { value="cur_next", label="CFG_DB_FMT_VAL" } } },
	{ kind="toggle",  category="databars", tab="spark", key="sparkBarHideAtMax", label="CFG_DB_HIDE_MAX" },
	{ kind="toggle",  category="databars", tab="spark", key="sparkBarTooltip", label="CFG_DB_TOOLTIP" },
	-- Bags > General / Colors: the stock bag window in our shape, and only the
	-- settings BagsStock.lua reads have a row, and the two of the sort its
	-- button asks of Bags.lua (the bag bar and vendor tabs stay empty). Our own bag and bank windows are experimental - part of
	-- the bag API is protected - and have no rows: /mui bags turns them on.
	{ kind="toggle",  category="bags", tab="general", key="bagsStockSkin", label="CFG_BG_STOCK_SKIN" },
	{ kind="stepper", category="bags", tab="general", key="bagsWidth", label="CFG_BG_WIDTH", min=300, max=1200, step=10 },
	{ kind="stepper", category="bags", tab="general", key="bagsSlotSize", label="CFG_BG_SLOT_SIZE", min=24, max=48, step=1 },
	{ kind="stepper", category="bags", tab="general", key="bagsSpacing", label="CFG_BG_SPACING", min=0, max=6, step=1 },
	{ kind="toggle",  category="bags", tab="general", key="bagsSlotSkin", label="CFG_BG_SLOT_SKIN" },
	{ kind="toggle",  category="bags", tab="general", key="bagsQualityColors", label="CFG_BG_QUALITY_COLORS" },
	{ kind="toggle",  category="bags", tab="general", key="bagsQualityPercent", label="CFG_BG_QUALITY_PCT" },
	{ kind="toggle",  category="bags", tab="general", key="bagsTempTime", label="CFG_BG_TEMP_TIME" },
	{ kind="toggle",  category="bags", tab="general", key="bagsMoneyText", label="CFG_BG_MONEY_TEXT" },
	{ kind="toggle",  category="bags", tab="general", key="bagsMoneyIcons", label="CFG_BG_MONEY_ICONS" },
	{ kind="dropdown",category="bags", tab="general", key="bagsMoneyFormat", label="CFG_BG_MONEY_FMT", options={
	  { value="SMART", label="CFG_BG_MONEY_SMART" }, { value="FULL", label="CFG_BG_MONEY_FULL" }, { value="SHORT", label="CFG_BG_MONEY_SHORT" } } },
	{ kind="toggle",  category="bags", tab="general", key="bagsStockBank", label="CFG_BG_STOCK_BANK" },
	{ kind="stepper", category="bags", tab="general", key="bankWidth", label="CFG_BG_BANK_WIDTH", min=300, max=1400, step=10 },
	{ kind="stepper", category="bags", tab="general", key="bankSlotSize", label="CFG_BG_BANK_SLOT_SIZE", min=24, max=48, step=1 },
	{ kind="stepper", category="bags", tab="general", key="bankSpacing", label="CFG_BG_BANK_SPACING", min=0, max=6, step=1 },
	{ kind="color",   category="bags", tab="colors", key="bagFrameBg", label="CFG_BG_COL_FRAME" },
	{ kind="color",   category="bags", tab="colors", key="bagSlotBg", label="CFG_BG_COL_SLOT" },
	{ kind="color",   category="bags", tab="colors", key="bagSlotBorder", label="CFG_BG_COL_BORDER" },
	{ kind="toggle",  category="bags", tab="sort", key="bagsSortAscending", label="CFG_BG_SORT_ASCENDING" },
	{ kind="toggle",  category="bags", tab="sort", key="bagsSortInverted", label="CFG_BG_SORT_INVERTED" },
	{ kind="toggle",  category="bags", tab="sort", key="bagsSortCompact", label="CFG_BG_SORT_COMPACT" },
}

-- L3 sub-tab labels. WHICH of these show up is derived from CONTENT — a tab
-- gets a strip of the units its rows name (fillLeaf) — so a new per-unit group
-- needs a CONTENT row plus a label here and nothing else. Nameplates use the
-- strip for their per-type profiles.
local UNIT_TABS = {
	{ key = "player", label = "CFG_UNIT_PLAYER" },
	{ key = "target", label = "CFG_UNIT_TARGET" },
	{ key = "pet",    label = "CFG_UNIT_PET"    },
	{ key = "tot",    label = "CFG_UNIT_TOT"    },
	{ key = "npEnemyNpc",       label = "CFG_NP_T_ENEMY_NPC"       },
	{ key = "npNeutralNpc",     label = "CFG_NP_T_NEUTRAL_NPC"     },
	{ key = "npFriendlyNpc",    label = "CFG_NP_T_FRIENDLY_NPC"    },
	{ key = "npEnemyPlayer",    label = "CFG_NP_T_ENEMY_PLAYER"    },
	{ key = "npFriendlyPlayer", label = "CFG_NP_T_FRIENDLY_PLAYER" },
}

for _, modifier in ipairs( { "", "Shift", "Alt", "Ctrl" } ) do
	local names = {}
	for _, button in ipairs( { "Left", "Right" } ) do
		local key = "groupClick" .. button .. modifier
		local label = "GROUP_CLICK_" .. button:upper()
		local suffix = modifier == "" and "" or (" + " .. modifier)
		CONTENT[ #CONTENT + 1 ] = {
			kind = "dropdown", category = "unitframes", tab = "groupclicks", key = key,
			label = label, suffix = suffix, options = GROUP_CLICK_ACTIONS, default = "default",
		}
		names[ #names + 1 ] = {
			kind = "input", category = "unitframes", tab = "groupclicks", key = key .. "Name",
			label = "GROUP_CLICK_NAME", buttonLabel = label, suffix = suffix,
		}
	end
	for _, e in ipairs( names ) do CONTENT[ #CONTENT + 1 ] = e end
end

-- Only expose values that have an actual editor. In particular this keeps
-- internal stock restoration state out of portable plate profiles.
function npProfileFields()
	local fields = {}
	for _, row in ipairs( CONTENT ) do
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
-- the CONTENT row gives min/max/step in percent. Any new 0..1 alpha setting
-- belongs here.
local ALPHA_PERCENT_KEYS = {
	rangeFadeAlpha = true, bardBuffsAlpha = true, groupAuraOpacity = true,
	dimUnavailableAlpha = true, minimapMapAlpha = true, npDimAlpha = true,
}

local function l( key ) return L[ key ] or key end

function applyAllRefresh()
	E.Config:CancelChanges()
	if invalidateAuraWatch then invalidateAuraWatch() end
	if groupToolsAuraSettingsChanged then groupToolsAuraSettingsChanged() end
	if wtPartyGroup and recomputePartyRoles then recomputePartyRoles() end
	if E.bound then
		E.Interface:ApplySettings()
		if wtPlayerBuffsFrame and #wtPlayerBuffs ~= 2 * settings.maxBuffs then rebindBuffSlots() end
		refreshMinimap()
		initDataTexts()
	end
	if auraBarsSettingsChanged then auraBarsSettingsChanged() end
	if resizeAuraBars then resizeAuraBars() end
	if applyAceTheme        then applyAceTheme()        end
	if applyFontSettings    then applyFontSettings()    end
	-- Portrait layout shift reads settings.showPortraits and re-applies the
	-- Name/HPBar offsets — must run before the per-frame refreshes so the
	-- next refresh draws into the correct rectangles.
	if applyPortraitLayout  then applyPortraitLayout()  end
	if refreshPlayer  then refreshPlayer()   end
	if refreshTarget  then refreshTarget()   end
	if refreshPet     then refreshPet()      end
	if refreshToT     then refreshToT()      end
	if refreshParty   then refreshParty()    end
	if refreshRaid    then refreshRaid()     end
	if refreshReadyCheck then refreshReadyCheck() end
	if refreshClassBar then refreshClassBar() end
	-- bard panel: backdrop, timer and the per-row switches apply on the spot
	-- instead of waiting for the next bard buff event
	if refreshBardBuffs then refreshBardBuffs() end
	if applyCustomTexts then applyCustomTexts() end
	if refreshPvpFlag then refreshPvpFlag() end
	-- DataBars geometry (orient/length/thickness) is bind-time; rebind re-applies
	-- it live so exp/rep/spark bar settings no longer wait for an addon reload.
	if rebindDataBars then rebindDataBars() end
	-- Nameplates: re-lays out and re-paints the live plates in place; a size
	-- change moves the scene width with SetWidget3DSize, the pool survives.
	if applyNameplatesSettings then applyNameplatesSettings() end
	-- Bags: the switch itself (also on a profile change), and the grid of an
	-- open window. Off, it reads one setting and returns.
	if applyBagsSettings then applyBagsSettings() end
	if muiTest then muiTestRefresh( true ) end
	if refreshFixatorAnchors then refreshFixatorAnchors() end
	-- The stock minimap in our shape: the switch; its poll reads the size.
	if applyMinimapStockSettings then applyMinimapStockSettings() end
end

-- Header button handlers, wired by key so the table can lose a row without
-- shifting a handler onto its neighbour. Install is wired inline above.
local function headerButton( key )
	for _, hb in ipairs( HEADER_BUTTONS ) do
		if hb.key == key then return hb end
	end
end

-- Status: the one line a support question starts with — what build, which
-- settings layout, which profile, which client language.
local function configStatusLine()
	return string.format( L.CFG_HDR_STATUS_FMT or "ModernUI %s | settings v%s | profile %s | %s",
		tostring( ADDON_VERSION or "dev" ),
		tostring( settings and settings.version or "?" ),
		tostring( profileActive and profileActive() or "?" ),
		tostring( common.GetLocalization() ) )
end

headerButton( "status" ).handler  = function() chatSay( "notice", configStatusLine() ) end
headerButton( "anchors" ).handler = function() if enterFixators then enterFixators() end end

-- The ElvUI-style AceConfig dialog is the config (bare /mui, the AOPanel
-- button, the chat "mui" shortcut). Diagnostics stay OFF on a normal open —
-- only /mui ace flips SetScrollDiag on — so a regular open never spams the log.
-- OpenDialog says so in chat when the dialog cannot be opened.
local function muiToggleConfig()
	local ACD = E and E.Libs and E.Libs.ACD
	local isOpen = ACD and ACD.OpenFrames and ACD.OpenFrames[ "ModernUI" ] ~= nil
	if isOpen then ACD:Close("ModernUI"); return end
	local AceGUI = LibStub( "AceGUI-Allods", true )
	local backend = AceGUI and AceGUI.AllodsBackend
	if backend and backend.SetScrollDiag then backend:SetScrollDiag( false ) end
	if E and E.Config and E.Config.OpenDialog then E.Config:OpenDialog() end
end
local function muiCloseConfig()
	local ACD = E and E.Libs and E.Libs.ACD
	if ACD then ACD:Close("ModernUI") end
end

function OnAOPanelStart( _params )
	local v = { val = userMods.ToWString( "U" ) }
	local p = { header = v, ptype = "button", size = 30 }
	common.SendUserModsEvent("AOPANEL_SEND_ADDON", { name = AOPANEL_NAME, sysName = AOPANEL_NAME, param = p })
end

function OnAOPanelLeftClick( params )
	if params and params.sender == AOPANEL_NAME then muiToggleConfig() end
end

function OnAOPanelRightClick( params )
	if params and params.sender == AOPANEL_NAME then muiCloseConfig() end
end

function OnChatMessage( params )
	if not params or not params.msg then return end
	-- Your own "mui" only: anyone else saying it in /say used to open your
	-- settings. A message whose sender is known and is not the player stops
	-- here, before the WString conversion; an unknown sender (senderId nil —
	-- not replicated) still reads, so your own line is never missed.
	local sender = params.senderId
	if sender ~= nil and roleUnit and roleUnit.player and sender ~= roleUnit.player then return end
	local text = userMods.FromWString(params.msg)
	if type( text ) ~= "string" then return end
	local trimmed = text:match( "^%s*(.-)%s*$" ) or text
	if trimmed == "mui" or trimmed == "!mui" or trimmed == ".mui" then
		muiToggleConfig()
		return
	end
	if trimmed == "mui lock" or trimmed == "!mui lock" or trimmed == ".mui lock"
	or trimmed == "mui fix"  or trimmed == "!mui fix"  or trimmed == ".mui fix" then
		if toggleFramesLocked then toggleFramesLocked() end
	end
end

-- /mui — dispatched through AceConsole-3.0 (LibAce migration, docs/history/libace-migration.md
-- §3): the shared EVENT_UNKNOWN_SLASH_COMMAND engine handler now lives in the
-- library and routes by first token; this file only owns the command body.
-- Diag subcommands stay hand-rolled per §6.5.
local muiConsole = {}
LibStub( "AceConsole-3.0" ):Embed( muiConsole )

-- What /mui help prints: one entry per command (aliases share one), the
-- diagnostics — they write to mods.txt — after their own heading. The harness
-- holds the names equal to the `arg == "..."` branches of handleMuiCommand,
-- so a new branch needs an entry here. Chat text built in this file stays
-- ASCII (CI re-encodes only Locales/rus.lua); the descriptions are locale keys.
local MUI_COMMANDS = {
	{ names = { "test" }, args = "[name|off]", desc = "MUI_HELP_TEST" },
	{ names = { "help" },                          desc = "MUI_HELP_HELP" },
	{ names = { "lock", "unlock", "fix" },         desc = "MUI_HELP_LOCK" },
	{ names = { "movers", "anchors" },             desc = "MUI_HELP_MOVERS" },
	{ names = { "install" },                       desc = "MUI_HELP_INSTALL" },
	{ names = { "bags" },        args = "[status]", desc = "MUI_HELP_BAGS" },
	{ names = { "savemodern", "saveclassic" },     desc = "MUI_HELP_SAVE_LAYOUT" },
	{ names = { "3dscale", "3dz", "3dpos", "3drot" }, args = "player|target N", desc = "MUI_HELP_3D_TUNE" },
	{ names = { "3dsave", "3dwipe" },              args = "player|target", desc = "MUI_HELP_3D_SAVE" },
	{ names = { "3dlist" },                        desc = "MUI_HELP_3D_LIST" },
	{ names = { "perf" },        args = "[on|off|dump|buffs]", desc = "MUI_HELP_PERF",        diag = true },
	{ names = { "ace" },                           desc = "MUI_HELP_ACE",         diag = true },
	{ names = { "env" },                           desc = "MUI_HELP_ENV",         diag = true },
	{ names = { "udata" },                         desc = "MUI_HELP_UDATA",       diag = true },
	{ names = { "dumpvis" },                       desc = "MUI_HELP_DUMPVIS",     diag = true },
	{ names = { "dumpmodern", "dumpclassic" },     desc = "MUI_HELP_DUMP_LAYOUT", diag = true },
	{ names = { "dumpplates" },                    desc = "MUI_HELP_DUMPPLATES",  diag = true },
	{ names = { "dumpovertip" },                   desc = "MUI_HELP_DUMPOVERTIP", diag = true },
	{ names = { "dumpopts" },    args = "[text]",  desc = "MUI_HELP_DUMPOPTS",    diag = true },
	{ names = { "dumpstock" },                     desc = "MUI_HELP_DUMPSTOCK",   diag = true },
	{ names = { "dumpsoul" },                      desc = "MUI_HELP_DUMPSOUL",    diag = true },
	{ names = { "partydiag" },                     desc = "MUI_HELP_PARTYDIAG",   diag = true },
	{ names = { "np3d" },        args = "[probe] [value]", desc = "MUI_HELP_NP3D", diag = true },
	{ names = { "bagprobe" },    args = "[probe] [a] [b]", desc = "MUI_HELP_BAGPROBE", diag = true },
	{ names = { "mapprobe" },    args = "[probe] [a] [b]", desc = "MUI_HELP_MAPPROBE", diag = true },
}

local function printMuiHelp()
	chatSay( "notice", L.MUI_HELP_TITLE )
	local diagShown = false
	for _, c in ipairs( MUI_COMMANDS ) do
		if c.diag and not diagShown then
			chatSay( "notice", L.MUI_HELP_DIAG )
			diagShown = true
		end
		local line = "/mui " .. table.concat( c.names, " | " )
		if c.args then line = line .. " " .. c.args end
		chatSay( "notice", line .. " - " .. tostring( L[ c.desc ] ) )
	end
end

local function handleMuiCommand( argsStr ) -- luacheck: ignore 561 (docs/lua-exceptions.md#9)
	local a1, a2, a3 = muiConsole:GetArgs( argsStr or "", 3 )
	-- GetArgs terminates with the end-of-string POSITION (1e9) right after
	-- the last real argument, so a NUMBER lands in the next slot whenever
	-- the user typed fewer tokens than requested (live catch: bare
	-- "/mui dumpopts" ran with filter='1000000000'). Arguments are strings.
	if type( a1 ) ~= "string" then a1 = nil end
	if type( a2 ) ~= "string" then a2 = nil end
	if type( a3 ) ~= "string" then a3 = nil end
	local arg, arg2, arg3 = a1 or "", a2 or "", a3 or ""
	if arg == "test" then muiTestCommand( arg2 ); return end
	-- /mui help — every command, one line each (MUI_COMMANDS).
	if arg == "help" then
		printMuiHelp()
		return
	end
	-- /mui lock|unlock|fix — toggle the persistent-frame DnD lock.
	if arg == "lock" or arg == "unlock" or arg == "fix" then
		if toggleFramesLocked then toggleFramesLocked() end
		return
	end
	-- /mui movers|anchors — enter the fixators (mover grid) overlay, ElvUI's
	-- /moveui. Close any open dialog first so the grid isn't buried.
	if arg == "movers" or arg == "anchors" then
		if E and E.Libs and E.Libs.ACD then E.Libs.ACD:Close("ModernUI") end
		if enterFixators then enterFixators() end
		return
	end
	-- /mui install — re-run the install wizard.
	if arg == "install" then
		if E and E.Libs and E.Libs.ACD then E.Libs.ACD:Close("ModernUI") end
		if showInstallWizard then showInstallWizard() end
		return
	end
	-- /mui bags [status] — switch the ModernUI bag window on or off (the
	-- bagsEnabled setting), or print its counters.
	if arg == "bags" then
		if muiBagsCommand then muiBagsCommand( arg2 ) end
		return
	end
	-- /mui savemodern  — capture current DnD-frame positions into Modern preset
	-- /mui saveclassic — capture current DnD-frame positions into Classic preset
	-- Both are used by the Install wizard's Layout buttons.
	if arg == "savemodern" or arg == "saveclassic" then
		local capture = (arg == "savemodern") and captureModernLayout or captureClassicLayout
		local msg     = (arg == "savemodern")
			and (L.INSTALL_MODERN_SAVED  or "[install] saved %d positions as Modern preset")
			or  (L.INSTALL_CLASSIC_SAVED or "[install] saved %d positions as Classic preset")
		local n = capture and capture() or 0
		chatSay( "notice", string.format( msg, n ) )
		return
	end
	-- /mui dumpmodern / dumpclassic — print the saved preset as Lua table
	-- source to mods.txt so the captured positions can be baked into
	-- INSTALL_*_DEFAULTS in Install.lua and shipped as fallback defaults.
	if arg == "dumpmodern" or arg == "dumpclassic" then
		local key   = (arg == "dumpmodern") and "modernPositions" or "classicPositions"
		local label = (arg == "dumpmodern") and "Modern" or "Classic"
		if dumpLayoutPositions then dumpLayoutPositions( key, label ) end
		chatSay( "notice", string.format( "[install] dumped %s preset to mods.txt", label ) )
		return
	end
	-- /mui dumpvis — log every addon top-level widget that's currently
	-- visible, with its placement. Used to identify mystery on-screen
	-- artefacts ("what's that stripe in the corner?").
	if arg == "dumpvis" then
		if dumpVisibleAddonWidgets then dumpVisibleAddonWidgets() end
		chatSay( "notice", "[diag] dumped visible widgets to mods.txt" )
		return
	end
	-- /mui env — report whether this client loads the core scripts (WidgetCore)
	-- into the addon: TWidget wrappers, GetRaw, "wt"..name children, and whether
	-- CreateChildByDesc honours a name given at creation.
	if arg == "env" then
		if diagEnv then diagEnv() end
		return
	end
	-- /mui udata — which handles compare and index by value, and whether a
	-- ResourceId survives a config section (rulebook O.11, O.12). Twice, with
	-- an add-on reload in between.
	if arg == "udata" then
		if diagUdata then diagUdata() end
		return
	end
	-- /mui perf [on|off|dump|buffs] — the frame/event probe (Perf.lua): status,
	-- raw engine-stream counters on/off, the last 30 s to mods.txt, and the
	-- GetBuffInfo vs GetBuffsInfo field check.
	if arg == "perf" then
		if diagPerf then diagPerf( arg2 ) end
		return
	end
	-- /mui dumpstock — log SoulTalents addon state + ContextActionbar widget
	-- tree, to wire the spark-bar click + residual stock-bar texture.
	if arg == "dumpstock" then
		if diagDumpStock then diagDumpStock() end
		return
	end
	-- /mui dumpsoul — focused dump of just the SoulTalents addon tree.
	if arg == "dumpsoul" then
		if diagDumpSoul then diagDumpSoul() end
		return
	end
	-- /mui dumpplates — Plates tree + a verdict per PLATES_CHILDREN name, to find
	-- where the live client keeps the stock frames (the Pet one isn't a direct child).
	if arg == "dumpplates" then
		if diagDumpPlates then diagDumpPlates() end
		return
	end
	-- /mui np3d [size|scale|unit|interact|threat|quest|markers|tex|overtip]
	-- <val> — nameplates status dump plus the engine probes (see diagNp3d).
	-- The v2 fade probes are gone: their verdict is in, SetFade dims a
	-- scene-attached plate whole.
	if arg == "np3d" then
		if diagNp3d then diagNp3d( arg2, arg3 ) end
		return
	end
	-- /mui bagprobe [probe] [a] [b] — the bags-and-bank phase-0 probe (see
	-- diagBagProbe). It takes one argument more than the rest, so re-split.
	if arg == "bagprobe" then
		local _, s1, s2, s3 = muiConsole:GetArgs( argsStr or "", 4 )
		if type( s1 ) ~= "string" then s1 = nil end
		if type( s2 ) ~= "string" then s2 = nil end
		if type( s3 ) ~= "string" then s3 = nil end
		if diagBagProbe then diagBagProbe( s1 or "", s2, s3 ) end
		return
	end
	-- /mui mapprobe [probe] [a] [b] — the stock-minimap phase-0 probe (see
	-- diagMapProbe); split the same way as bagprobe.
	if arg == "mapprobe" then
		local _, s1, s2, s3 = muiConsole:GetArgs( argsStr or "", 4 )
		if type( s1 ) ~= "string" then s1 = nil end
		if type( s2 ) ~= "string" then s2 = nil end
		if type( s3 ) ~= "string" then s3 = nil end
		if diagMapProbe then diagMapProbe( s1 or "", s2, s3 ) end
		return
	end
	-- /mui dumpopts [подстрока] — walk the game-options tree to find the
	-- stock over-head HP bar option (see diagDumpOpts).
	if arg == "dumpopts" then
		if diagDumpOpts then diagDumpOpts( arg2 ) end
		return
	end
	-- /mui dumpovertip — census of ContextOvertip/Map (the over-head label
	-- layer lives there, see diagDumpOvertip).
	if arg == "dumpovertip" then
		if diagDumpOvertip then diagDumpOvertip() end
		return
	end
	-- /mui partydiag — dump leader cache + per-slot member info so we
	-- can diagnose why the leader marker isn't appearing on a slot.
	if arg == "partydiag" then
		if diagParty then diagParty() end
		return
	end
	-- /mui 3dpos <role> <y>     — live-tune SetCharacterScenePosition for role
	-- /mui 3dscale <role> <s>   — live-tune SetCharacterSceneScaleFactor for role
	-- /mui 3dz <role> <z>       — live-tune posZ (depth) for role
	-- /mui 3drot <role> <deg>   — live-tune RotateCharacterScene angle (degrees)
	if arg == "3dpos" or arg == "3dscale" or arg == "3dz" or arg == "3drot" then
		local role = arg2
		local val  = tonumber( arg3 )
		local s    = portraitState3D and portraitState3D[ role ]
		if not s or not val then
			chatSay( "notice", "[3D] usage: /mui " .. arg .. " <player|target> <number>" )
			return
		end
		if arg == "3dpos" then
			mission.SetCharacterScenePosition(s.sceneSlot, { posX = 0.0, posY = val, posZ = 0.0 })
			chatSay( "notice", string.format( "[3D] %s posY=%s", role, tostring( val ) ) )
		elseif arg == "3dscale" then
			mission.SetCharacterSceneScaleFactor(s.sceneSlot, val)
			s.tuneScale = val
			chatSay( "notice", string.format( "[3D] %s scale=%s", role, tostring( val ) ) )
		elseif arg == "3dz" then
			mission.SetCharacterScenePosition(s.sceneSlot, { posX = 0.0, posY = 0.0, posZ = val })
			s.tunePosZ = val
			chatSay( "notice", string.format( "[3D] %s posZ=%s", role, tostring( val ) ) )
		elseif arg == "3drot" then
			mission.RotateCharacterScene(s.sceneSlot, math.rad( val ))
			chatSay( "notice", string.format( "[3D] %s rotate=%s deg", role, tostring( val ) ) )
		end
		return
	end
	-- /mui 3dlist  — dump all currently active tunes (user saves + presets) to chat.
	if arg == "3dlist" then
		local saved = (settings and settings.portraits3DTune) or {}
		chatSay( "notice", "[3D] user saves:" )
		local any = false
		for k, v in pairs( saved ) do
			any = true
			chatSay( "notice", string.format( "  %s = scale=%s posZ=%s",
				tostring( k ), tostring( v.scale ), tostring( v.posZ ) ) )
		end
		if not any then chatSay( "notice", "  (none)" ) end
		chatSay( "notice", "[3D] presets:" )
		any = false
		for k, v in pairs( PORTRAIT_3D_PRESETS or {} ) do
			any = true
			chatSay( "notice", string.format( "  %s = scale=%s posZ=%s",
				tostring( k ), tostring( v.scale ), tostring( v.posZ ) ) )
		end
		if not any then chatSay( "notice", "  (none)" ) end
		return
	end
	-- /mui 3dsave <role>  — persist current {scale, posZ}: for target under the
	--                       bound unit's race key, for player into its own pair.
	-- /mui 3dwipe <role>  — target: remove the saved tune for that race;
	--                       player: back to the default pair (4.0 / -6.0).
	if arg == "3dsave" or arg == "3dwipe" then
		local role = arg2
		local s = portraitState3D and portraitState3D[ role ]
		if not s then
			chatSay( "notice", "[3D] usage: /mui " .. arg .. " <player|target>" )
			return
		end
		-- The player frame never reads the race tunes (setPortrait3D): it reads
		-- its own pair, the one the player page's 3D scale / camera Z steppers
		-- write. Saving a race tune for it changed nothing.
		if role == "player" then
			if arg == "3dsave" then
				if not s.unitId then
					chatSay( "notice", "[3D] no unit currently bound to player" )
					return
				end
				settings.portraits3DPlayerScale = s.tuneScale or 4.0
				settings.portraits3DPlayerPosZ  = s.tunePosZ  or -6.0
			else
				settings.portraits3DPlayerScale = 4.0
				settings.portraits3DPlayerPosZ  = -6.0
				s.tuneScale, s.tunePosZ = 4.0, -6.0
				if s.unitId then
					mission.SetCharacterSceneScaleFactor( s.sceneSlot, 4.0 )
					mission.SetCharacterScenePosition( s.sceneSlot, { posX = 0.0, posY = 0.0, posZ = -6.0 } )
				end
			end
			if saveSettings then saveSettings() end
			chatSay( "notice", string.format( "[3D] %s player frame: scale=%s posZ=%s",
				arg == "3dsave" and "saved" or "reset",
				tostring( settings.portraits3DPlayerScale ), tostring( settings.portraits3DPlayerPosZ ) ) )
			return
		end
		if not s.raceKey then
			chatSay( "notice", "[3D] no unit currently bound to " .. tostring( role ) )
			return
		end
		settings.portraits3DTune = settings.portraits3DTune or {}
		if arg == "3dsave" then
			settings.portraits3DTune[ s.raceKey ] = {
				scale = s.tuneScale or 4.0,
				posZ  = s.tunePosZ  or -6.0,
			}
			if saveSettings then saveSettings() end
			chatSay( "notice", string.format( "[3D] saved %s: scale=%s posZ=%s",
				tostring( s.raceKey ), tostring( s.tuneScale ), tostring( s.tunePosZ ) ) )
		else
			settings.portraits3DTune[ s.raceKey ] = nil
			if saveSettings then saveSettings() end
			chatSay( "notice", string.format( "[3D] wiped tune for %s", tostring( s.raceKey ) ) )
		end
		return
	end
	-- /mui ace — opens the AceGUI dialog (the default /mui) with diagnostics:
	-- the container bind / PushBack / reposition trace AND a per-pane layout
	-- dump go to the GAME LOG (mods.txt, category ModernUI, tags [scroll] /
	-- [AceGUI]) — chat truncates and can't be attached to a report.
	if arg == "ace" then
		local AceGUI = LibStub( "AceGUI-Allods", true )
		local backend = AceGUI and AceGUI.AllodsBackend
		if backend and backend.SetScrollDiag then backend:SetScrollDiag( true ) end
		chatSay( "notice", "[mui] ace diag -> game log mods.txt, tags [scroll]/[AceGUI]" )
		if E and E.Config and E.Config.OpenDialog then E.Config:OpenDialog() end
		return
	end
	-- bare /mui: the ElvUI-style AceConfig dialog (toggle); the diagnostics
	-- variant is /mui ace.
	muiToggleConfig()
end

function E.Config:RegisterCommand()
	muiConsole:RegisterChatCommand( "mui", handleMuiCommand )
end

--------------------------------------------------------------------------------
-- Phase E (docs/history/libace-migration.md §6): the CONTENT data drives an Ace
-- options table. buildOptionsFromContent() translates every entry through ACH
-- into nested select-nav groups (category -> tab -> unit). The get/set
-- semantics are the ones the settings were stored with from the start:
--   * steppers on ALPHA_PERCENT_KEYS display 0..100 and store /100,
--   * color rows set r/g/b and PRESERVE the stored alpha,
--   * every set() runs one commit (mark dirty and queue affected modules),
--   * profiles are not CONTENT rows: AceDBOptions:GetOptionsTable (plan §6.3)
--     supplies the whole group,
--   * listbtn opens the AuraListEditor window (§6.5),
--   * categories and tabs without CONTENT rows (the stubs) are left out.
--------------------------------------------------------------------------------

-- Build a dependency table from the same rows that create the controls.
-- A flag is consumed at most once, even when several controls share it.
local dependencies = {
	aceTheme = "theme", decimalLength = "units data", numberPrefixStyle = "units data",
	readyCheckFlash = "ready", showParty = "groupVisible partySwitch", showPet = "pet", showToT = "tot",
	showPlayer = "player", showThreat = "target", maxBuffs = "slots player target tot anchors",
	showPortraits = "portraits units anchors", showPortraitsParty = "partyLayout layout",
	portraitSideParty = "partyLayout layout", groupFrameShowSelf = "roster layout",
	groupFrameHorizontal = "layout", groupFrameDetails = "layout",
	groupPartyWidth = "partyLayout layout", groupPartyHeight = "partyLayout layout",
	groupBg = "background", barBg = "background",
	groupRaidWidth = "layout", groupRaidHeight = "layout", groupAuraSize = "layout groupAuras",
	groupAuraTimers = "layout groupAuras", groupCustomizeAuras = "layout groupAuras",
	auraWatchEnabled = "groupAuras", auraWatchList = "watch groupAuras", groupAuraOpacity = "opacity",
	hideStockProgressBars = "progress", useStockCastbar = "stock cast",
	useStockBuffs = "stock units", useStockRaid = "stock groupVisible raidSwitch",
	useStockParty = "stock groupVisible partySwitch", useStockTarget = "stock target auras",
	useStockToT = "stock tot", useStockPet = "stock pet", useStockMount = "stock",
	useStockMinimap = "stock map anchors", useStockPlayer = "stock player auras",
}
local categories = {
	general = "", nameplates = "plates", bags = "bags", maps = "map",
	datatexts = "texts", databars = "data", bard = "bard", tooltip = "",
}
local tabs = {
	general = "units", colors = "units cast", group = "group", groupclicks = "",
	cast = "cast", range = "target group",
}
local function effects( row, key )
	if row.tab == "fonts" then return "fonts units data bard class texts" end
	if key == "mpMana" then return "units cast class" end
	if key:find( "^classBar" ) then return "class anchors" end
	if key:find( "^groupAura" ) or key == "dispelHighlight" then return "groupAuras" end
	if key:find( "AuraBar" ) or key:find( "^auraBar" ) then
		if key:find( "Width" ) or key:find( "Height" ) or key:find( "Spacing" ) or key:find( "Max$" ) then
			return "auraLayout auras anchors"
		end
		return "auras"
	end
	if key:find( "^customText" ) then return "custom" end
	if key:find( "PvpFlag" ) then return "pvp" end
	if row.tab == "single" then
		if key:lower():find( "portrait" ) or key:find( "FrameW" ) then
			return "portraits anchors " .. row.unit
		end
		return row.unit
	end
	if key == "minimapSize" then return "map anchors" end
	if key == "bardBuffsIconSize" then return "bard anchors" end
	if row.category == "databars" and (key:find( "Orient" ) or key:find( "Length" ) or key:find( "Thickness" )) then
		return "barLayout anchors"
	end
	return categories[ row.category ] or tabs[ row.tab ]
end
for _, row in ipairs( CONTENT ) do
	local key = row.key
	if key and not dependencies[ key ] then dependencies[ key ] = effects( row, key ) end
end

function E.Config:CancelChanges()
	if self.pendingRef then common.CancelDelayedCall( self.pendingRef ) end
	self.pendingRef, self.pendingKeys = nil, nil
end

function E.Config:ApplySettings( flags )
	if flags.stock then applyStockAddons()
	elseif flags.progress then applyHideStockProgress() end
	if flags.theme then
		applyAceTheme()
		local dialog = E.Libs.ACD
		if dialog.OpenFrames.ModernUI then dialog:Open( "ModernUI" ) end
	end
	if flags.fonts then applyFontSettings() end
	if flags.slots then rebindBuffSlots() end
	if flags.background then E.Interface:ApplySettings() end
	if flags.portraits then applyPortraitLayout()
	elseif flags.partyLayout then applyPartyPortraitLayout() end
	if flags.player or flags.units or flags.bard then E.Player:ApplySettings( flags ) end
	if flags.target or flags.units or flags.pet or flags.tot then E.Target:ApplySettings( flags ) end
	if flags.opacity then groupToolsApplyOpacity() end
	if flags.watch then invalidateAuraWatch() end
	if flags.group or flags.units or flags.layout or flags.groupVisible or flags.groupAuras or flags.ready then
		E.Group:ApplySettings( flags )
	end
	if flags.auras then E.AuraBars:ApplySettings( flags ) end
	if flags.class then E.ClassBar:ApplySettings() end
	if flags.cast then castOnFrameTick( common.GetAbsTimeMs() ) end
	if flags.custom then applyCustomTexts() end
	if flags.pvp then refreshPvpFlag() end
	if flags.data or flags.barLayout then E.DataBars:ApplySettings( flags ) end
	if flags.texts then initDataTexts() end
	if flags.map then E.Minimap:ApplySettings() end
	if flags.plates then E.Nameplates:ApplySettings() end
	if flags.bags then E.Bags:ApplySettings() end
	if muiTest and (flags.units or flags.player or flags.target or flags.cast or flags.bard
		or flags.class or flags.auras or flags.data or flags.barLayout or flags.plates) then muiTestRefresh( true ) end
	if flags.anchors or flags.layout or flags.groupVisible then refreshFixatorAnchors() end
end

local function flushChanges()
	local config = E.Config
	local keys = config.pendingKeys
	config.pendingRef, config.pendingKeys = nil, nil
	local flags = {}
	for key in pairs( keys ) do
		local changes = dependencies[ key ]
		if not changes then applyAllRefresh(); return end
		for flag in changes:gmatch( "%S+" ) do flags[ flag ] = true end
	end
	config:ApplySettings( flags )
end

function E.Config:ApplyChanges( keys )
	self.pendingKeys = self.pendingKeys or {}
	for key, value in pairs( keys ) do
		self.pendingKeys[ type( key ) == "number" and value or key ] = true
	end
	if not self.pendingRef then self.pendingRef = common.DelayedCall( 1, flushChanges ) end
end

local function optCommit( e )
	saveSettings()
	E.Config:ApplyChanges( { e.key } )
end

local function optNode( ACH, e, order )
	local name = l( e.label ) .. (e.suffix or "")
	if e.buttonLabel then name = l( e.label ) .. " (" .. l( e.buttonLabel ) .. e.suffix .. ")" end
	if e.kind == "toggle" then
		-- Keep the stored stock preference compatible with existing profiles.
		if e.inverted then
			return ACH:Toggle( name, nil, order, nil, nil, "full",
				function() return not settings[ e.key ] end,
				function( _, v ) settings[ e.key ] = not v; optCommit( e ) end )
		end
		-- no width: ACD's default 170px unit, so toggles pack 2-3 per flow row
		return ACH:Toggle( name, nil, order, nil, nil, nil,
			function() return settings[ e.key ] and true or false end,
			function( _, v ) settings[ e.key ] = v and true or false; optCommit( e ) end )
	elseif e.kind == "stepper" then
		local isAlpha = ALPHA_PERCENT_KEYS[ e.key ]
		local step = e.step or 1
		-- alpha sliders display 0..100 and store /100 -> they ARE percentages, so the
		-- slider shows "%" on its value + min/max (ElvUI style); the "(%)" hint in the
		-- label is then redundant and dropped from the locale strings.
		return ACH:Range( name, nil, order,
			{ min = e.min, max = e.max, step = step, isPercent = isAlpha }, nil,
			function()
				if isAlpha then return math.floor( ((settings[ e.key ] or 1) * 100) + 0.5 ) end
				return settings[ e.key ] or e.min
			end,
			function( _, v )
				local q = math.floor( (v - e.min) / step + 0.5 ) * step + e.min
				if q < e.min then q = e.min elseif q > e.max then q = e.max end
				if isAlpha then settings[ e.key ] = q / 100 else settings[ e.key ] = q end
				optCommit( e )
			end )
	elseif e.kind == "dropdown" then
		local values = {}
		for _, o in ipairs( e.options or {} ) do values[ o.value ] = l( o.label ) end
		return ACH:Select( name, nil, order, values, nil, nil,
			function() return settings[ e.key ] or e.default end,
			function( _, v ) settings[ e.key ] = v; optCommit( e ) end )
	elseif e.kind == "color" then
		return ACH:Color( name, nil, order, false, nil,
			function()
				local c = settings.colors and settings.colors[ e.key ] or {}
				return c.r or 1, c.g or 1, c.b or 1, c.a or 1
			end,
			function( _, r, g, b )
				settings.colors = settings.colors or {}
				local c = settings.colors[ e.key ] or { a = 1 }
				c.r, c.g, c.b = r, g, b -- the stored alpha is preserved
				settings.colors[ e.key ] = c
				optCommit( e )
			end )
	elseif e.kind == "input" then
		return ACH:Input( name, nil, order, nil, "full",
			function() return tostring( settings[ e.key ] or "" ) end,
			function( _, v ) settings[ e.key ] = v; optCommit( e ) end )
	elseif e.kind == "action" then
		return ACH:Execute( name, nil, order, function()
			if e.handler then e.handler() end
		end )
	elseif e.kind == "listbtn" then
		return ACH:Execute( name, nil, order, function()
			if openAuraListEditor then openAuraListEditor( e.key, l( e.label ) ) end
		end )
	elseif e.kind == "label" then
		-- label rows carry their display text in e.text (often a function, e.g. the
		-- Info page), not e.label — read it from there or the row shows "?nil?".
		local raw = e.text or l( e.label )
		if type( raw ) == "function" then raw = raw() end
		return ACH:Header( tostring( raw or "" ), order )
	end
	return nil
end

-- Execute nodes bypass optCommit: toggling a test is not a profile edit.
function muiTestOptionsChanged()
	E.Libs.ACD:RefreshButtons( "ModernUI" )
end

local function testButton( page, key, label, order )
	if not page then return end
	page.args[ "test_" .. key ] = {
		type = "execute", order = order or -2, width = order and 0.48 or "full",
		name = function()
			local action = muiTest and muiTest[ key ] and L.TEST_HIDE or L.TEST_SHOW
			return action .. "  /  " .. l( label )
		end,
		func = function() muiTestCommand( key ) end,
	}
end

local function addTestButtons( root )
	local frames = root.args.unitframes.args
	for _, part in pairs( frames.tab_group.args ) do
		testButton( part, "party", "TEST_PARTY", -2 )
		testButton( part, "raid", "TEST_RAID", -1 )
	end
	testButton( frames.tab_cast, "cast", "CFG_TAB_UF_CAST" )
	testButton( frames.tab_general, "class", "TEST_CLASS" )
	for id, unit in pairs( frames.tab_single.args ) do
		local key = id:sub( 6 )
		testButton( unit.args.sec_general or unit, key, "CFG_UNIT_" .. key:upper() )
		testButton( unit.args.sec_auras, "buffs", "TEST_BUFFS", -2 )
		testButton( unit.args.sec_auras, "auras", "TEST_AURAS", -1 )
	end
	testButton( root.args.bard, "bard", "CFG_CAT_BARD" )
	for _, key in ipairs( { "exp", "rep", "spark" } ) do
		testButton( root.args.databars.args[ "tab_" .. key ], key, "CFG_TAB_DB_" .. key:upper() )
	end
	for _, tab in pairs( root.args.nameplates.args ) do
		testButton( tab, "nameplates", "CFG_CAT_NAMEPLATES" )
	end
end

function buildOptionsFromContent()
	local ACH = E and E.Libs and E.Libs.ACH
	if not ACH then return nil end

	-- The ElvUI page anatomy, three nesting levels:
	--   * ROOT childGroups="tree"  -> the left category sidebar
	--   * a category with >1 tab   -> childGroups="tab" -> a top TAB STRIP, each
	--                                 tab a leaf page; a single-tab/tabless
	--                                 category is itself the leaf page
	--   * a leaf page flows its controls (several per row) and nests per-unit
	--     entries as inline boxes (Player / Target / ...).
	-- The provider gives each leaf its own scroll viewport, so the sidebar and
	-- tab strip stay put while only the content scrolls.
	local root = ACH:Group( l( "CFG_TITLE" ), nil, nil, "tree" )

	-- Top toolbar (ElvUI window chrome): Установка / Статус / Расстановка.
	-- These are NOT category content — as root-level execute nodes (the
	-- tree's only non-group args) they render in the dialog's fixed header strip
	-- ABOVE the category sidebar, the way ElvUI puts them next to its logo.
	for hi, hb in ipairs( HEADER_BUTTONS ) do
		root.args[ "_hdr_" .. hb.key ] = ACH:Execute( l( hb.label ), hb.desc and l( hb.desc ) or nil, hi,
			function() if hb.handler then hb.handler() end end,
			nil, nil, 130 )  -- narrow + explicit so they sit in one row, not full-width
	end

	local function unitLabel( unitKey )
		for _, t in ipairs( UNIT_TABS or {} ) do
			if t.key == unitKey then return l( t.label ) end
		end
		return unitKey
	end

	-- index CONTENT by category -> tabKey -> { plain = {entries}, units = { [unitKey] = {entries} }, unitOrder = {} }
	local byCat = {}
	for _, e in ipairs( CONTENT ) do
		if e.category ~= "profiles" then
			local tabKey = e.tab or "general"
			local cat = byCat[ e.category ]; if not cat then cat = { tabs = {}, tabOrder = {} }; byCat[ e.category ] = cat end
			local tab = cat.tabs[ tabKey ]
			if not tab then tab = { plain = {}, units = {}, unitOrder = {} }; cat.tabs[ tabKey ] = tab; cat.tabOrder[ #cat.tabOrder + 1 ] = tabKey end
			if e.unit then
				local u = tab.units[ e.unit ]
				if not u then u = {}; tab.units[ e.unit ] = u; tab.unitOrder[ #tab.unitOrder + 1 ] = e.unit end
				u[ #u + 1 ] = e
			else
				tab.plain[ #tab.plain + 1 ] = e
			end
		end
	end

	-- order is per-leaf-page (each tab / single category page restarts it), so a
	-- shared upvalue counter is wrong; pass a small mutable counter per page.
	local function emit( into, e, oc )
		oc.n = oc.n + 1
		local node = optNode( ACH, e, oc.n )
		if node then
			local key = e.key or (e.kind .. oc.n)
			if into.args[ key ] then key = key .. "_" .. oc.n end
			if e.category == "nameplates" then
				-- Inline dropdown pages have no scroll pane. Keep two
				-- columns, reserving a full line for text and long buttons.
				local full = e.kind == "input" or (e.kind == "action" and not e.half)
				node.width, node.customWidth = full and "full" or 0.49, nil
			end
			if key == "minimapStockSkin" then node.width = "full" end
			if e.tab == "groupclicks" then
				node.width = 0.48
				if e.kind == "input" then
					node.width, node.customWidth = "full", nil
					local action = key:sub( 1, -5 )
					node.hidden = function()
						local v = settings[ action ]
						return v ~= "spell" and v ~= "item" and v ~= "resurrect"
					end
				else
					node.refreshPage = true
				end
			end
			into.args[ key ] = node
			return node
		end
	end
	local function groupPages( page, td )
		local sections = {
			{ "layout", "GROUP_LAYOUT", "groupPartyWidth", "groupPartyHeight", "groupRaidWidth", "groupRaidHeight",
				"groupFrameShowSelf", "groupFrameHorizontal", "showPortraitsParty", "portraitSideParty" },
			{ "indicators", "GROUP_INDICATORS", "groupFrameDetails", "groupFrameClass", "groupFrameShard",
				"groupFrameMana", "groupFrameHP", "groupFrameAbsorb", "groupFrameWounds", "groupFrameTarget" },
			{ "auras", "GROUP_AURAS", "groupCustomizeAuras", "groupAuraImportant", "groupAuraDispel",
				"groupAuraAllDebuffs", "groupAuraSystem", "groupAuraControl", "groupAuraSlows", "groupAuraSize",
				"groupAuraList", "groupAuraTimers", "groupAuraOpacity", "dispelHighlight" },
			{ "distance", "GROUP_DISTANCE", "groupFrameRange", "groupFrameDistance", "groupFrameArrow" },
		}
		local entries = {}
		for _, e in ipairs( td.plain ) do entries[ e.key ] = e end
		page.childGroups = "tab"
		for index, section in ipairs( sections ) do
			local key = section[ 1 ]
			local part = ACH:Group( l( section[ 2 ] ), nil, index )
			page.args[ key ] = part
			local oc = { n = 0 }
			for n = 3, #section do
				local id = section[ n ]
				local node = emit( part, entries[ id ], oc )
				node.width = 0.48
				if id == "groupFrameDetails" or id == "groupCustomizeAuras" or id == "showPortraitsParty" then
					node.refreshPage = true
					if id ~= "showPortraitsParty" then node.width, node.customWidth = "full", nil end
				elseif id == "portraitSideParty" then
					node.hidden = function() return not settings.showPortraitsParty end
				elseif key == "indicators" and id ~= "groupFrameTarget" then
					node.hidden = function() return not settings.groupFrameDetails end
				elseif id == "groupAuraSize" then
					node.hidden = function() return not (settings.groupCustomizeAuras or settings.groupAuraTimers) end
				elseif id == "groupAuraTimers" then
					node.refreshPage = true
				elseif id:match( "^groupAura" ) and id ~= "groupAuraOpacity" then
					node.hidden = function() return not settings.groupCustomizeAuras end
				elseif id == "groupFrameRange" then
					node.width, node.customWidth = "full", nil
				end
			end
			if key == "distance" then
				part.args.hint = { type = "description", name = l( "GROUP_DISTANCE_HINT" ), order = 4, width = "full" }
			end
		end
	end
	-- A unit's controls split into ElvUI-style sub-sections (the THIRD nav level:
	-- a per-unit tree Общие / Портрет / Ауры / Текст). There is no per-option
	-- section field, so derive it from the key — they are regular enough
	-- (portraitSide*/portraits3D*, auraBar*/…Buffs/…PvpFlag, customText*).
	local SECTION_ORDER = { "general", "portrait", "auras", "text" }
	local SECTION_LABEL = {
		general = "CFG_SEC_GENERAL", portrait = "CFG_SEC_PORTRAIT",
		auras = "CFG_SEC_AURAS", text = "CFG_SEC_TEXT",
	}
	local function sectionOf( e )
		if e.category == "nameplates" then return "general" end
		local k = ( e.key or "" ):lower()  -- case-insensitive: showPlayerAuraBars vs auraBarPlayerMax
		if k:find( "portrait" ) then return "portrait"
		elseif k:find( "aura" ) or k:find( "buff" ) or k:find( "pvpflag" ) then return "auras"
		elseif k:find( "customtext" ) then return "text"
		else return "general" end
	end

	-- Fill a tab page. Plain controls flow on the page; if the tab carries per-unit
	-- entries, nameplates use a dropdown for long type names, individual units a strip
	-- (Игрок / Питомец / Цель / ToT) — the ElvUI "individualUnits" level — and each
	-- unit is a TREE of sub-sections (Общие / Портрет / Ауры / Текст), the third
	-- ElvUI level, with that section's controls flowing on its own leaf. A unit with
	-- a single section skips the tree and flows directly.
	local function fillLeaf( page, td, category )
		local oc = { n = 0 }
		for _, e in ipairs( td.plain ) do emit( page, e, oc ) end
		if #td.unitOrder > 0 then
			page.childGroups = category == "nameplates" and "select" or "tab"
			for ui, uk in ipairs( td.unitOrder ) do
				local ug = ACH:Group( unitLabel( uk ), nil, ui )
				page.args[ "unit_" .. uk ] = ug
				local buckets = {}   -- section key -> {entries} (CONTENT order preserved)
				for _, e in ipairs( td.units[ uk ] ) do
					local s = sectionOf( e )
					local b = buckets[ s ]; if not b then b = {}; buckets[ s ] = b end
					b[ #b + 1 ] = e
				end
				local present = {}
				for _, s in ipairs( SECTION_ORDER ) do if buckets[ s ] then present[ #present + 1 ] = s end end
				if #present <= 1 then
					local uoc = { n = 0 }
					for _, e in ipairs( td.units[ uk ] ) do emit( ug, e, uoc ) end
				else
					ug.childGroups = "tree"
					for si, s in ipairs( present ) do
						local sg = ACH:Group( l( SECTION_LABEL[ s ] ), nil, si )
						ug.args[ "sec_" .. s ] = sg
						local soc = { n = 0 }
						for _, e in ipairs( buckets[ s ] ) do emit( sg, e, soc ) end
					end
				end
			end
		end
	end

	for ci, cat in ipairs( CATEGORIES ) do
		if cat.key and cat.key ~= "profiles" then
			local data = byCat[ cat.key ]
			-- declared tab order first, then any tabs only present in CONTENT
			local seen, tabKeys = {}, {}
			for _, tab in ipairs( cat.tabs or {} ) do tabKeys[ #tabKeys + 1 ] = tab.key; seen[ tab.key ] = true end
			if data then for _, tk in ipairs( data.tabOrder ) do if not seen[ tk ] then tabKeys[ #tabKeys + 1 ] = tk; seen[ tk ] = true end end end
			-- only tabs that actually carry content become pages
			local withData = {}
			for _, tk in ipairs( tabKeys ) do if data and data.tabs[ tk ] then withData[ #withData + 1 ] = tk end end

			if #withData > 1 then
				-- The nameplate page names exceed the width of a tab strip.
				local cg = ACH:Group( l( cat.label ), nil, ci, cat.key == "nameplates" and "select" or "tab" )
				root.args[ cat.key ] = cg
				for ti, tk in ipairs( withData ) do
					local tabLabel
					for _, tab in ipairs( cat.tabs or {} ) do if tab.key == tk then tabLabel = l( tab.label ) end end
					local page = ACH:Group( tabLabel or tk, nil, ti )
					cg.args[ "tab_" .. tk ] = page
					if cat.key == "unitframes" and tk == "group" then
						groupPages( page, data.tabs[ tk ] )
					else
						fillLeaf( page, data.tabs[ tk ], cat.key )
					end
				end
			elseif #withData == 1 then
				-- single-tab / tabless category: the category IS the leaf page
				local cg = ACH:Group( l( cat.label ), nil, ci )
				root.args[ cat.key ] = cg
				fillLeaf( cg, data.tabs[ withData[1] ], cat.key )
			end
			-- #withData == 0: a not-yet-implemented (stub) category — omit it from
			-- the menu entirely rather than show a "В разработке" placeholder page.
		end
	end

	addTestButtons( root )

	-- profiles: the ready-made AceDBOptions group over the AceDB store
	if muiData and E.Libs.AceDBOptions then
		local prof = E.Libs.AceDBOptions:GetOptionsTable( muiData, {
			title          = l( "ADBO_TITLE" ),
			desc           = l( "ADBO_DESC" ),
			current        = l( "ADBO_CURRENT" ),
			choose         = l( "ADBO_CHOOSE" ),
			new            = l( "ADBO_NEW" ),
			new_desc       = l( "ADBO_NEW_DESC" ),
			copy           = l( "ADBO_COPY" ),
			delete         = l( "ADBO_DELETE" ),
			delete_confirm = l( "ADBO_DELETE_CONFIRM" ),
			reset          = l( "ADBO_RESET" ),
			reset_confirm  = l( "ADBO_RESET_CONFIRM" ),
		} )
		-- AceDBOptions caches this table. Install each save wrapper once.
		if not prof.muiSaves then
			for _, name in ipairs( { "choose", "new", "copy", "delete", "reset" } ) do
				local option = prof.args[ name ]
				local field = option.set and "set" or "func"
				local edit = option[ field ]
				option[ field ] = function( ... ) edit( ... ); saveSettings( true ) end
			end
			prof.muiSaves = true
		end
		prof.order = #CATEGORIES + 1
		prof.name = l( "CFG_CAT_PROFILES" )
		-- Distributor-lite: export/import the active profile as a string
		prof.args.muiExport = ACH:Execute( l( "CFG_PROF_EXPORT" ), nil, 90,
			function() if muiProfileShareExport then muiProfileShareExport() end end )
		prof.args.muiImport = ACH:Execute( l( "CFG_PROF_IMPORT" ), nil, 91,
			function() if muiProfileShareImport then muiProfileShareImport() end end )
		root.args.profiles = prof
	end

	return root
end

function E.Config:Register()
	self:EngineEvent( "AOPANEL_START", OnAOPanelStart )
	self:EngineEvent( "AOPANEL_BUTTON_LEFT_CLICK", OnAOPanelLeftClick )
	self:EngineEvent( "AOPANEL_BUTTON_RIGHT_CLICK", OnAOPanelRightClick )
	self:Listen( "EVENT_CHAT_MESSAGE", OnChatMessage )
	self:RegisterCommand()
	OnAOPanelStart( nil )
end

-- Hand the chosen dialog theme to AceGUI. Cheap and idempotent: the library
-- ignores a repeat of the current key. Called from
-- applyAllRefresh (profile changes) and once at config enable below.
function applyAceTheme()
	local AceGUI = LibStub( "AceGUI-Allods", true )
	if AceGUI and AceGUI.SetTheme then
		AceGUI:SetTheme( settings.aceTheme or DEFAULT_SETTINGS.aceTheme )
	end
end

-- Phase E: register the ACH-built options table and bind ACD's default
-- AceGUI provider to the AceGUIHost panel. Every settings window of the addon
-- is drawn by that toolkit, so there is no second provider to fall back to: a
-- form without the host is a broken install, and the log says so. Runs at avatar time
-- (module auto-enable): L is resolvable, muiData exists.
function E.Config:Setup()
	if E.Config.optionsRegistered then return end
	local opts = buildOptionsFromContent and buildOptionsFromContent()
	if opts and E.Libs.AceConfig then
		E.Libs.AceConfig:RegisterOptionsTable( "ModernUI", opts )
		-- Dialog size: 700 wide keeps three 170px control units per flow row;
		-- 600 tall so the 18-entry category sidebar (two labels wrap to two
		-- lines) fits without the bottom categories clipping. The resize grip
		-- overwrites this for the session on drag.
		if E.Libs.ACD and E.Libs.ACD.SetDefaultSize then
			E.Libs.ACD:SetDefaultSize( "ModernUI", 700, 600 )
		end
		-- Prefer ACD's default AceGUI provider (Frame + tree/tab nav, the
		-- ElvUI-like dialog): bind the backend to the AceGUIHost panel.
		local backend = mainForm and bindAceWindowHost()
		if backend then
			-- lib diagnostics land in the game log under our own category,
			-- next to ModernUI's LogInfo lines (chat truncates + scrolls away)
			if backend.SetLogCategory then backend:SetLogCategory( "ModernUI" ) end
			if applyAceTheme then applyAceTheme() end  -- the saved dialog theme
			-- the first-run wizard is an AceGUI window: it waited for the host
			if installWizardFirstRun then installWizardFirstRun() end
		elseif mainForm then
			common.LogInfo( "ModernUI", "[config] no AceGUI toolkit or AceGUIHost panel: the settings windows cannot be drawn" )
		end
		E.Config.optionsRegistered = true
	end
end

-- Open the Ace dialog. When the options never registered there is nothing to
-- open, and a command that does nothing looks like a dead addon: say so in chat.
function E.Config:OpenDialog()
	if E.Config.optionsRegistered and E.Libs.ACD then
		E.Libs.ACD:Open( "ModernUI" )
		return true
	end
	if chatSay then chatSay( "notice", L.MSG_CFG_UNAVAILABLE ) end
	return false
end

function E.Config:OnEnable()
	if E.entered then self:Setup() end
end

function E.Config:Shutdown()
	self:CancelChanges()
	muiConsole:UnregisterChatCommand( "mui" )
	closeAuraListEditor()
	E.Libs.ACD:Close( "ModernUI" )
end
