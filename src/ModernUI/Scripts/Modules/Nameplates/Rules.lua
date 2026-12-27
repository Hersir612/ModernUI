-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

-- Context shared by selection and decoration. Only opt-in features read
-- group membership, quest objectives, faction marks or matchmaking roles.
NP.rules = {}
local R = NP.rules
local objectives, roles = {}, {}
local function value( w )
	return w and userMods.FromWString( w ) or ""
end

function NP.NpUnitLabel( id )
	if id and object.IsExist( id ) then return value( object.GetName( id ) ) end
end

function R.reset()
	objectives, roles = {}, {}
	R.mode, R.team, R.player, R.guild = "normal", nil, nil, nil
end
R.reset()

function NP.OnNpObjective( p )
	if p and p.unitId then objectives[ p.unitId ] = nil
	else objectives = {} end
end

function R.quest( id, current )
	if not Config.profile.npObjective then return end
	if objectives[ id ] ~= nil then return objectives[ id ] or nil end
	local ids = unit.GetRelatedQuestObjectives( id )
	local best
	for _, oid in pairs( ids or {} ) do
		local info = avatar.GetQuestObjectiveInfo( oid )
		if info and not info.isInternal and (not info.required or info.required <= 0 or (info.progress or 0) < info.required) then
			local active = current( info.questId )
			if not best or active then
				local text = "!"
				if Config.profile.npQuestType then
					text = info.type == QUEST_COUNT_KILL and L.NP_KILL or info.type == QUEST_COUNT_ITEM and L.NP_ITEM or L.NP_OTHER
				end
				if Config.profile.npQuestCount and info.showCounterValue and info.required and info.required > 0 then
					text = text .. " " .. (info.progress or 0) .. "/" .. info.required
				end
				best = { text=text, active=active and Config.profile.npQuestCurrent }
				if active then break end
			end
		end
	end
	objectives[ id ] = best or false
	return best
end

function R.refresh()
	local s = Config.profile
	R.player = E.UnitEvents.roleUnit.player or (s.npPersonal and avatar.GetId())
	R.mode = s.npWorld
	R.raid, R.party, R.team, R.guild = false, false, nil, nil
	if s.npRaid ~= "normal" or s.npParty ~= "normal" or s.npGroupOnly or s.npThreatGroup
		or s.npAllyColors or s.npWorld == "group" or s.npBattle == "group" or s.npInCombat == "group" then
		R.raid, R.party = raid.IsExist(), group.IsExist()
		if R.raid then R.mode = s.npRaid elseif R.party then R.mode = s.npParty end
	end
	if s.npTeam or s.npBattle ~= "normal" then
		R.team = battleground.GetAvatarMark()
		if R.team and s.npBattle ~= "normal" then R.mode = s.npBattle end
	end
	if s.npInCombat ~= "normal" and R.player and object.IsInCombat( R.player ) then R.mode = s.npInCombat end
	if s.npGuildColor and R.player then
		local guild = unit.GetGuildInfo( R.player )
		R.guild = guild and guild.guildId
	end
	if s.npThreatRoles or s.npRoleBadge or s.npThreatAuto then
		roles = {}
		for _, member in ipairs( matchMaking.GetMembersRoles() or {} ) do
			if member.id then roles[ member.id ] = member.role end
		end
	end
end

local function member( id )
	return (R.raid and raid.IsPlayerInAvatarsRaid( id )) or (R.party and group.IsCreatureInGroup( id ))
end

function R.allowed( id, kind, dist, target )
	local range = NP.NpT( kind, "Range" ) or 0
	if range > 0 and dist and dist > range then return false end
	if target then return true end
	if kind == "FRIENDLY_PLAYER" and (Config.profile.npGroupOnly or R.mode == "group") and not member( id ) then return false end
	if R.mode == "hostile" and kind ~= "ENEMY_NPC" and kind ~= "ENEMY_PLAYER" then return false end
	if R.mode == "group" and (kind == "FRIENDLY_NPC" or kind == "NEUTRAL_NPC") then return false end
	if R.mode == "combat" and not object.IsInCombat( id ) then return false end
	if kind ~= "ENEMY_PLAYER" and kind ~= "FRIENDLY_PLAYER" then
		if Config.profile.npHideCritters and unit.GetQuality( id ) == UNIT_QUALITY_CRITTER then return false end
		if Config.profile.npHideSummons and not object.IsPet( id ) and unit.GetFollowerMaster( id ) then return false end
	end
	return true
end

function R.nameOnly( id, kind, dist )
	if Config.profile.npFarName > 0 and dist and dist >= Config.profile.npFarName then return true end
	if kind == "FRIENDLY_PLAYER" then
		if Config.profile.npInjured then
			local hi = object.GetHealthInfo( id )
			if hi and hi.valuePercents and hi.valuePercents < 100 then return false end
		end
		if R.mode == "names" then return true end
	end
	return NP.NpT( kind, "NameOnly" ) and true or false
end

function R.scale( id, kind )
	local s = Config.profile
	if s.npNormalScale == 1 and s.npSmallScale == 1 then return 1 end
	if kind == "ENEMY_PLAYER" or kind == "FRIENDLY_PLAYER" then return 1 end
	local q = unit.GetQuality( id )
	if q == UNIT_QUALITY_CRITTER then return s.npSmallScale end
	if q == UNIT_QUALITY_COMMON then return s.npNormalScale end
	return 1
end

function R.threat( id, me )
	local s = Config.profile
	local target = unit.GetPrimaryTarget( id )
	if not target then return end
	local name = s.npThreatName and NP.NpUnitLabel( target ) or nil
	local tank = s.npThreatTank
	if s.npThreatAuto and roles[ me ] then tank = roles[ me ] == ENUM_LFGRole_Tank end
	if target == me then return tank and "good" or "bad", name, true end
	if s.npThreatRoles then
		if roles[ target ] == ENUM_LFGRole_Tank then return "tank", name end
		if roles[ target ] == ENUM_LFGRole_Healer then return "healer", name end
	end
	if s.npThreatPet and object.IsExist( target ) and object.IsPet( target ) then return "pet", name end
	return tank and "bad" or nil, name
end

function R.threatColor( state )
	local c = Config.profile.colors
	if state == "healer" then return c.npDanger end
	if state == "tank" then return c.npAllyTint end
	if state == "pet" then return c.npQuestTint end
	if state == "bad" then return c.npThreatBad end
	if state == "good" then return c.npThreatGood end
end

function R.service( key )
	if key == "vendor" then return not Config.profile.npHideTrader end
	if key == "teleport" then return not Config.profile.npHidePortal end
	if key == "mail" then return not Config.profile.npHideMail end
	return not Config.profile.npHideServices
end

function R.tint( id )
	local s = Config.profile
	if s.npQuestColor and objectives[id] then return s.colors.npQuestTint end
	if (s.npAllyColors or s.npGuildColor) and object.IsPlayer( id ) then
		if s.npAllyColors and member( id ) then return s.colors.npAllyTint end
		if s.npGuildColor and R.guild then
			local guild = unit.GetGuildInfo( id )
			if guild and guild.guildId == R.guild then return s.colors.npGuildTint end
		end
	end
end

local function playerDetail( id )
	local s, words = Config.profile, {}
	if s.npRoleBadge and roles[ id ] then
		if roles[ id ] == ENUM_LFGRole_Tank then words[#words+1] = L.NP_TANK
		elseif roles[ id ] == ENUM_LFGRole_Healer then words[#words+1] = L.NP_HEAL
		elseif roles[ id ] == ENUM_LFGRole_DamageDealer then words[#words+1] = L.NP_DAMAGE
		elseif roles[ id ] == ENUM_LFGRole_Support then words[#words+1] = L.NP_SUPPORT end
	end
	if s.npGuild then
		local g = unit.GetGuildInfo( id )
		if g and g.name then words[#words+1] = value(g.name) end
	end
	if s.npWarFlag then
		local flag = unit.GetPvPFlagInfo( id )
		if flag and flag.isOn then words[#words+1] = "PvP" end
	end
	if s.npTeam and R.team then
		local t = battleground.GetPlayerMark( id )
		if t then words[#words+1] = t == R.team and L.NP_TEAM_OWN or L.NP_TEAM_ENEMY end
	end
	return table.concat( words, " " )
end

local function npcDetail( id )
	if Config.profile.npOwner then
		local owner = NP.NpUnitLabel( unit.GetFollowerMaster( id ) )
		if owner then return owner end
	end
	if Config.profile.npTitle then return value( unit.GetTitle( id ) ) end
end

local function badge( h, id, player )
	local label, color
	if player and Config.profile.npClassBadge then
		local cls = E.Units.UnitClass( id )
		if cls and cls.className then
			label = E.Group.MuiClassMark( cls.className )
			color = Config.profile.classColors[ cls.className ]
		end
	elseif not player and Config.profile.npQualityBadge then
		local q = unit.GetQuality( id )
		if q == UNIT_QUALITY_BOSS or q == UNIT_QUALITY_RAID_BOSS then label = "B"
		elseif q == UNIT_QUALITY_MINI_BOSS then label = "M"
		elseif q == UNIT_QUALITY_ELITE or q == UNIT_QUALITY_RAID_ELITE or q == UNIT_QUALITY_FLAVOR_ELITE then label = "+" end
		color = Config.profile.colors.npQuestTint
	end
	R.showBadge( h, label, color )
end

function R.showBadge( h, label, color )
	NP.view.box( h, "Badge", label and color, h.pad-26, h.nameY, 22, 16 )
	NP.view.label( h, "BadgeText", label, h.pad-26, h.nameY, 22, 12, "center" )
end

function R.resource( rec )
	R.showResource( rec.h, rec.id == NP.NpResourceTarget() )
end

function R.showResource( h, target )
	local resource = Config.profile.npClassResources and target and E.ClassBar.NpClassResource() or nil
	-- The counter contains only digits and a slash at size 13. Anchor
	-- it to the outer edge so the name can use the rest of the margin.
	local width = resource and math.min( h.pad-2, #resource*8+4 ) or 0
	NP.view.label( h, "ClassResource", resource, NP.NpBoxWidth( h.fullW )-width,
		h.nameY, width, 13, "right", "ColorWarmYellow" )
	NP.nameRoom( h )
end

-- Measure and paint the same string. An enabled option may have no
-- value for this unit, and a pooled handle may last have held another type.
R.detailHeight = 17
function R.updateDetail( rec )
	local s, h, id = Config.profile, rec.h, rec.id
	local hadText = h.detailText ~= nil
	local text
	local q = s.npObjective and objectives[ id ]
	if not rec.markOnly then
		if q then
			text = q.text .. (q.active and " *" or "")
		elseif rec.utype == "ENEMY_PLAYER" or rec.utype == "FRIENDLY_PLAYER" then
			if s.npRoleBadge or s.npGuild or s.npWarFlag or s.npTeam then text = playerDetail( id ) end
		elseif s.npTitle or s.npOwner then
			text = npcDetail( id )
		end
	end
	h.detailText = text ~= "" and text or nil
	h.questDetail = q and true or false
	return hadText ~= (h.detailText ~= nil)
end

function R.details( rec )
	local s, h, id = Config.profile, rec.h, rec.id
	if not h.w or rec.markOnly then return end
	local player = rec.utype == "ENEMY_PLAYER" or rec.utype == "FRIENDLY_PLAYER"
	if s.npClassBadge or s.npQualityBadge then badge( h, id, player ) end
	NP.view.label( h, "Detail", h.detailText, 2, h.nameY-R.detailHeight, 2*h.pad+h.fullW-4, 12, "center",
		h.questDetail and "ColorWarmYellow" or nil )
	if s.npDistance then
		local meters = rec.dist and math.floor( rec.dist+0.5 )
		NP.view.label( h, "Range", meters and tostring(meters).." m", 2, h.nameY, 65, 12, "right" )
	end
	if s.npClassResources then R.resource( rec )
	elseif s.npClassBadge or s.npQualityBadge or s.npDistance then NP.nameRoom( h ) end
	if rec.nameOnly then return end
	if s.npMana then
		local kind = object.GetManaType( id )
		local power = kind ~= MANA_TYPE_NONE and object.GetManaInfo( id )
		local color = kind == MANA_TYPE_ENERGY and s.colors.mpEnergy or s.colors.mpMana
		local pct = power and power.valuePercents or 0
		NP.view.box( h, "Power", pct > 0 and color, h.pad+2, h.barY+h.bh, h.barFillW*pct/100, 2 )
	end
	if s.npAttackers then
		NP.view.label( h, "Attacker", rec.attacking and "!", 89, h.barY-3, 14, 15, "center", "ColorRed" )
	end
	if s.npThreatName then NP.view.label( h, "Victim", rec.victim, 0, h.barY, 88, 12, "right" ) end
	if s.npThreatMode == "border" then
		NP.view.outline( h, "Aggro", R.threatColor( rec.threat ), h.pad+1, h.barY, h.fullW-2, h.bh, 2 )
	end
end
