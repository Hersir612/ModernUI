-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

function NP.NpHpString( fmt, pct, value )
	if Config.profile.npHideFull and pct >= 100 then return "" end
	if fmt == "current" and value then return E.Units.FormatNumber( value, Config.profile.numberPrefixStyle, Config.profile.decimalLength ) end
	if fmt == "percent" or fmt == "current" then return tostring( pct ) .. "%" end
	return ""
end

function NP.NpHpTextOn( utype )
	local fmt = NP.NpT( utype, "HealthText" )
	return (fmt ~= nil and fmt ~= "none") and true or false
end

-- Ordinary screen widgets. Do not consume a scene slot, attach to a real
-- unit, or take ownership of any stock overtip while editing a profile.
