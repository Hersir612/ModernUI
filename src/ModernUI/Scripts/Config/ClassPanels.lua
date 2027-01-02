-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config

-- The keys are client class names and resource identifiers, never localised labels.
Config.classResources = {
	BARD        = { "Drive" },
	WARRIOR     = { "WarriorCombatAdvantage", "WarriorDamagePool" },
	MAGE        = { "MageFireInstability", "MageIceInstability", "MageEnergyInstability" },
	WARLOCK     = { "DemonRage" },
	PRIEST      = { "PriestFaith", "PriestZeal" },
	ENGINEER    = { "EngineerOverheating" },
	PSIONIC     = { "StressManaType", "PsionicContacts" },
	NECROMANCER = { "BloodPool" },
	STALKER     = { "MaterielEnergyType", "StalkerArrows", "StalkerWounds" },
	PALADIN     = { "LightCanon", "PurityCanon", "Barriers" },
	DRUID       = { "DruidMana" },
}

-- These indicators share their parent with the player's health and portrait.
Config.playerResources = {
	BARD = "BardDissonance", DRUID = "Bars/Mana", WARLOCK = "Bars/WarlockRage",
	NECROMANCER = "NecromancerPool", PRIEST = "PriestVars",
	PSIONIC = "PsionicStress", STALKER = "StalkerMateriel",
}

function Config.ClassPanel( class )
	local panels = Config.profile and Config.profile.classPanels
	return panels and panels[ class ]
end

function Config.ClassSetting( class, key )
	local panel = Config.ClassPanel( class )
	if panel and panel[ key ] ~= nil then return panel[ key ] end
	return Config.profile and Config.profile[ key ]
end

-- Compute an effective override without modifying either global switch.
function Config.ClassStockPlayer()
	local class = E.ClassBar._classCache
	local panel = Config.ClassPanel( class )
	return Config.playerResources[ class ] and panel and panel.stock and panel.stockPlayer
end

local function validColor( color )
	if type( color ) ~= "table" then return false end
	for _, key in ipairs( { "r", "g", "b", "a" } ) do
		local v = color[ key ]
		if type( v ) ~= "number" or not (v >= 0 and v <= 1) then return false end
	end
	return true
end

local function validOptions( values, tracker )
	if type( values ) ~= "table" then return false end
	for key, value in pairs( values ) do
		local row = Config.schema.fields[ key ]
		if not row or row.category ~= "classPanels" or (row.tracker == true) ~= tracker then return false end
		if type( value ) ~= type( row.defaultValue ) then return false end
		if row.kind == "stepper" then
			local scale = Config.ALPHA_PERCENT_KEYS[ key ] and 100 or 1
			if not (value * scale >= row.min and value * scale <= row.max) then return false end
		end
	end
	return true
end

function Config.ValidClassPanels( panels )
	for class, panel in pairs( panels ) do
		local names = Config.classResources[ class ]
		if not names or type( panel ) ~= "table" then return false end
		if Config.playerResources[ class ] and (panel.stock == true) ~= (panel.stockPlayer == true) then return false end
		local resources = {}
		for _, name in ipairs( names ) do resources[ name ] = true end
		for key, value in pairs( panel ) do
			if key == "stock" or key == "stockPlayer" then
				if type( value ) ~= "boolean" or (key == "stockPlayer" and not Config.playerResources[ class ]) then return false end
			elseif key == "tracker" then
				if class ~= "BARD" or not validOptions( value, true ) then return false end
			elseif key == "hidden" or key == "colors" then
				if type( value ) ~= "table" then return false end
				for name, item in pairs( value ) do
					local cold = class == "ENGINEER" and key == "colors" and name == "EngineerCooling"
					if not (cold or resources[ name ]) then return false end
					if key == "hidden" then
						if type( item ) ~= "boolean" then return false end
					elseif not validColor( item ) then return false end
				end
			elseif not validOptions( { [ key ] = value }, false ) then return false end
		end
	end
	return true
end

-- LibMovers owns a single live ClassBar target. Its saved position and
-- outgoing anchor are indexed by the real class, including during preview.
function Config.ClassLayoutKey( key, class )
	return class and Config.classResources[ class ] and (key .. "." .. class) or key
end

function Config.SplitClassLayout( layout )
	if type( layout ) ~= "table" then return end
	local function split( store, key )
		if type( store ) ~= "table" or type( store[ key ] ) ~= "table" then return end
		for class in pairs( Config.classResources ) do
			local id = Config.ClassLayoutKey( key, class )
			if store[ id ] == nil then store[ id ] = E.Formatting.DeepCopy( store[ key ] ) end
		end
		store[ key ] = nil
	end
	split( layout, "DnD:ModernUI.ClassBar" )
	split( layout.MoverAnchors, "ClassBar" )
end
