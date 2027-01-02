-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Group = E.Group

local auraRanks, auraColors, consumableMap
local function readAuras()
	local list = Config.profile.groupAuraList
	auraRanks, auraColors = {}, {}
	for i, entry in ipairs( type( list ) == "table" and list or {} ) do
		local name = type( entry ) == "table" and entry.name or entry
		if type( name ) == "string" then
			local key = name:gsub( "^%s+", "" ):gsub( "%s+$", "" ):lower()
			if key and not auraRanks[ key ] then
				auraRanks[ key ] = i
				if type( entry ) == "table" and type( entry.color ) == "table" then auraColors[ key ] = entry.color end
			end
		end
	end
end

local function applyOpacity( rows, opacity )
	if not rows then return end
	for _, row in pairs( rows ) do
		local strip = row.auras
		if strip then
			strip.groupOpacity = opacity
			for _, rec in ipairs( strip.allocated or strip ) do
				if rec.state.shown and rec.state.opacity ~= opacity then
					rec.state.opacity = opacity
					rec.slot:SetFade( opacity )
				end
			end
		end
	end
end

function Group.GroupToolsApplyOpacity()
	for _, panel in pairs( Group.panels ) do
		applyOpacity( panel.rows, Config.profile.groupAuraOpacity )
		applyOpacity( panel.samples, Config.profile.groupAuraOpacity )
	end
end

function Group.GroupToolsAuraSettingsChanged()
	auraRanks, auraColors = nil, nil
end

local function classifyAura( groups, isPositive )
	return (Config.profile.groupAuraSystem or groups.buffsofinterest and Config.profile.groupAuraImportant)
		or (not isPositive and (Config.profile.groupAuraAllDebuffs
			or Config.profile.groupAuraDispel and (groups.magics or groups.stackablemagics)
			or Config.profile.groupAuraSlows and groups.movementimpairing))
		or (Config.profile.groupAuraControl and E.Auras.IsControl( groups ))
end

-- With no priorities or consumables, the client order is already final.
-- Group flags alone decide visibility, even for effects without a name.
local NO_GROUPS = {}
local function filterByGroup( row, infos )
	row.auraOrder, row.auraOrderRank, row.auras.groupTint = nil, nil, nil
	local output = row.filtered or {}
	row.filtered = output
	local count = 0
	for _, info in ipairs( infos ) do
		if classifyAura( info.groups or NO_GROUPS, info.isPositive ) then
			count = count + 1
			output[ count ] = info
		end
	end
	for i = #output, count + 1, -1 do output[ i ] = nil end
	return output
end

function Group.GroupToolsAuras( kind, n, infos, sample )
	local filter = Config.profile.groupCustomizeAuras
	local row = sample or Group.panels[ kind ].rows[ n ]
	if not row or not row.auras then return infos end
	if not (filter or Group.consumables) then
		row.filtered, row.auraOrder, row.auraOrderRank = nil, nil, nil
		row.auras.groupTint = nil
		return infos
	end
	if not auraRanks then readAuras() end
	if not Group.consumables and not next( auraRanks ) then return filterByGroup( row, infos ) end
	if Group.consumables and not consumableMap then
		consumableMap = {}
		for _, name in ipairs( L.GROUP_CONSUMABLES ) do consumableMap[ name:lower() ] = true end
	end

	local output = row.filtered or {}
	local order = row.auraOrder or {}
	local ranks = row.auraOrderRank or {}
	row.filtered, row.auraOrder, row.auraOrderRank = output, order, ranks
	local auras = row.auras
	auras.groupTint = auras.groupTint or {}
	for id in pairs( auras.groupTint ) do auras.groupTint[ id ] = nil end
	for i = #order, 1, -1 do ranks[ order[ i ] ], order[ i ] = nil, nil end
	for i, info in ipairs( infos ) do
		local groups = info.groups or NO_GROUPS
		local key = E.AuraBars.AuraBuffNameKey( info )
		local rank = auraRanks[ key ]
		local supply = Group.consumables and (groups.Food or consumableMap[ key ])
		local allow = supply or rank or not filter or classifyAura( groups, info.isPositive )
		if allow then
			order[ #order + 1 ] = i
			ranks[ i ] = supply and 0 or rank or math.huge
			auras.groupTint[ info.id ] = auraColors[ key ]
		end
	end
	table.sort( order, function( a, b ) return ranks[ a ] == ranks[ b ] and a < b or ranks[ a ] < ranks[ b ] end )
	for i, idx in ipairs( order ) do output[ i ] = infos[ idx ] end
	for i = #output, #order + 1, -1 do output[ i ] = nil end
	return output
end
