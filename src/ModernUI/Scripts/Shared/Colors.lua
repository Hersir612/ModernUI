-- SPDX-License-Identifier: GPL-3.0-or-later

local Colors = E.Colors
local Formatting = E.Formatting

--------------------------------------------------------------------------------
-- ModernUI :: Palette
--
-- Canonical Allods colour palettes, cribbed verbatim from stock-addon
-- side Lua (`Interface/Common/Script/ScriptCommonUtility.lua`). User
-- addons don't inherit those tables, but the values are the engine-side
-- truth — using them keeps unit-frame / quality / quest colours in
-- pixel-perfect lockstep with the stock UI.
--
-- All tables are plain {a, r, g, b} (0..1 floats). Pull via the lookup
-- helpers below; never mutate the tables in place (use deepCopy first).
--------------------------------------------------------------------------------

-- Unit nameplate / target-name colouring. Class names match those that
-- ScriptCommonUtility.GetUnitNameCSSClass returns; pass one straight in.
Colors.PALETTE_UNIT_NAME = {
	Avatar          = { a = 1, r = 255/255, g = 230/255, b = 094/255 },
	Spouse          = { a = 1, r = 255/255, g = 156/255, b = 192/255 },
	Dead            = { a = 1, r = 128/256, g = 128/256, b = 128/256 },
	Party           = { a = 1, r = 080/255, g = 140/255, b = 255/255 },
	Raid            = { a = 1, r = 225/255, g = 125/255, b = 050/255 },
	Friendly        = { a = 1, r = 000/255, g = 255/255, b = 000/255 },
	Aggressive      = { a = 1, r = 1,       g = 0,       b = 0       },
	Neutral         = { a = 1, r = 1,       g = 1,       b = 0       },
	-- Reputation tiers (used for hostile/neutral NPC nameplates).
	RepHostility    = { a = 1, r = 1,       g = 0,       b = 0       },
	RepEnemy        = { a = 1, r = 1,       g = 0.33,    b = 0       },
	RepUnfriendly   = { a = 1, r = 1,       g = 0.67,    b = 0       },
	RepNeutral      = { a = 1, r = 1,       g = 1,       b = 0       },
	RepKindly       = { a = 1, r = 0.67,    g = 1,       b = 0       },
	RepFriendly     = { a = 1, r = 0.33,    g = 1,       b = 0       },
	RepConfidential = { a = 1, r = 0,       g = 1,       b = 0       },
}

-- Item quality / drop colours. Class names match GetItemQualityCSSClass.
-- *Cursed variants share the base colour (engine renders the cursed mark
-- via a separate overlay, not via tinting).
Colors.PALETTE_ITEM_QUALITY = {
	Junk      = { a = 1, r = 153/255, g = 153/255, b = 153/255 },
	Goods     = { a = 1, r = 0.863,   g = 0.863,   b = 0.863   },
	Common    = { a = 1, r = 0,       g = 0.898,   b = 0.149   },
	Uncommon  = { a = 1, r = 32/256,  g = 0.502,   b = 1       },
	Rare      = { a = 1, r = 0.753,   g = 0.251,   b = 1       },
	Epic      = { a = 1, r = 1,       g = 0.502,   b = 0       },
	Legendary = { a = 1, r = 0,       g = 1,       b = 0.823   },
	Relic     = { a = 1, r = 0.878,   g = 1,       b = 0.251   },
	Dragon    = { a = 1, r = 250/255, g = 044/255, b = 148/255 },
}

-- Quest log level colours. Class names match GetQuestCSSClass.level.
Colors.PALETTE_QUEST = {
	WhiteQuestName  = { a = 1, r = 0.615, g = 0.96,  b = 0.123 },
	PartyQuestName  = { a = 1, r = 0.105, g = 0.235, b = 0.447 },
	RaidQuestName   = { a = 1, r = 0.631, g = 0.262, b = 0     },
	GrayQuestName   = { a = 1, r = 153/255, g = 153/255, b = 153/255 },
	YellowQuestName = { a = 1, r = 0.968, g = 0.772, b = 0     },
	-- GreenQuestName / RedQuestName aren't in the stock argb table — engine
	-- renders them via a CSS class, but we expose plausible fallbacks for
	-- direct SetBackgroundColor / SetTextColor callers.
	GreenQuestName  = { a = 1, r = 0,     g = 1,     b = 0     },
	RedQuestName    = { a = 1, r = 1,     g = 0,     b = 0     },
}

-- (PALETTE_REP_CLASS — mapping REPUTATION_LEVEL_* enum → Rep* class name —
-- is deliberately omitted. The engine constants are referenced freely in
-- stock-side scripts but may not be globally exposed to user addons in
-- this Allods build, and an unresolved global at parse time aborts the
-- whole script chunk. Use unit.GetReputationLevel() at the call site and
-- map to a Rep* class name there if you need this.)

-- Lookup helpers — return a FRESH copy so callers can't mutate the
-- shared palette. Pass the class name (string) from GetUnitNameCSSClass /
-- GetItemQualityCSSClass / GetQuestCSSClass equivalents.
function Colors.PaletteUnitNameColor( className )
	local c = Colors.PALETTE_UNIT_NAME[ className ]
	return c and Formatting.DeepCopy( c ) or nil
end

function Colors.PaletteItemQualityColor( className )
	-- Strip "Cursed" suffix — same colour as base for our purposes.
	if type( className ) == "string" and className:sub( -6 ) == "Cursed" then
		className = className:sub( 1, -7 )
	end
	local c = Colors.PALETTE_ITEM_QUALITY[ className ]
	return c and Formatting.DeepCopy( c ) or nil
end

function Colors.PaletteQuestColor( className )
	local c = Colors.PALETTE_QUEST[ className ]
	return c and Formatting.DeepCopy( c ) or nil
end
