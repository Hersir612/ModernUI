-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Locales (infrastructure)
--
-- Per-language data lives in Scripts/Locales/<lang>.lua, each populating
-- Locales.<lang> = { KEY = "..." }. This file (loaded BEFORE the language
-- files in AddonDesc) just wires the global plumbing:
--   - Locales      — table of per-language tables
--   - L            — proxy whose __index returns the active language's value
--                    for KEY, falling back to "?<KEY>?" if missing
--
-- Active language is resolved LAZILY on first L.KEY access so the language
-- files (loaded after this file) have already populated Locales.<lang> by
-- then. Cached after first hit — no per-lookup pcall overhead.
--
-- Inspired by ElvUI (WoW)'s AceLocale-3.0 pattern: one file per language,
-- translators only touch their file, addon picks one based on engine locale.
--------------------------------------------------------------------------------

Global( "Locales", {} )

local AceLocale = LibStub( "AceLocale-3.0" )

local activeLocale = nil
local function resolveActive()
	-- eng registers as the default; AceLocale returns nil for the writer
	-- when the language is not active, so guard each fill loop.
	local eng = AceLocale:NewLocale( "ModernUI", "eng", true )
	if eng then
		for k, v in pairs( Locales.eng or {} ) do eng[ k ] = v end
	end
	local lang = common.GetLocalization()
	-- AOUIEditor also reports the two-letter language code.
	local data = Locales[ lang == "ru" and "rus" or lang ]
	if lang and lang ~= "eng" and data then
		local loc = AceLocale:NewLocale( "ModernUI", lang )
		if loc then
			for k, v in pairs( data ) do loc[ k ] = v end
		end
	end
	activeLocale = AceLocale:GetLocale( "ModernUI", true ) or {}
end

Global( "L", setmetatable( {}, {
	__index = function( _, k )
		if activeLocale == nil then resolveActive() end
		---@cast activeLocale -nil -- resolveActive() always sets it, at worst to {}
		local v = activeLocale[ k ]
		-- AceLocale's silent fallback returns the key itself; translate that
		-- back into ModernUI's visible "?KEY?" marker for untranslated keys.
		if v ~= nil and v ~= k then return v end
		return "?" .. tostring( k ) .. "?"
	end,
} ) )
