local ok, BASE, load = ...

------------------------------------------------------- /mui 3dsave|3dwipe (Portrait.lua)
-- The player frame reads portraits3DPlayerScale/PosZ and never a race tune, so
-- "/mui 3dsave player" used to save something nothing read.
do
	load(BASE .. "Shared/Portrait.lua")
	local saved = { mission = mission, GetRace = unit.GetRace, GetSex = unit.GetSex,
		settings = E.Config.profile }
	local live = {}
	mission = setmetatable({
		SetCharacterScene = function() end,
		ClearCharacterScene = function() end,
		SetCharacterSceneScaleFactor = function(slot, v) live[slot] = live[slot] or {}; live[slot].scale = v end,
		SetCharacterScenePosition = function(slot, p) live[slot] = live[slot] or {}; live[slot].posZ = p.posZ end,
	}, { __index = saved.mission })
	unit.GetRace = function() return { sysCharacterRaceName = "Elf" } end
	unit.GetSex = function() return { sex = 1 } end
	local function mui(cmd) FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui " .. cmd) }) end
	local w3d = { Show = function() end }
	E.Config.profile = { portraits3DPlayerScale = 4.0, portraits3DPlayerPosZ = -6.0, portraits3DTune = {} }
	E.Portraits.portraitState3D.player = { sceneSlot = 5, widget3D = w3d }
	E.Portraits.portraitState3D.target = { sceneSlot = 6, widget3D = w3d }

	E.Portraits.SetPortrait3D("player", 501)
	mui("3dscale player 5.5"); mui("3dz player -7"); mui("3dsave player")
	ok(E.Config.profile.portraits3DPlayerScale == 5.5 and E.Config.profile.portraits3DPlayerPosZ == -7
			and next(E.Config.profile.portraits3DTune) == nil,
		"3dsave player writes the player frame's own pair, not a race tune")
	E.Portraits.ClearPortrait3D("player"); live[5] = nil
	E.Portraits.SetPortrait3D("player", 501)
	ok(live[5] and live[5].scale == 5.5 and live[5].posZ == -7, "3dsave player: the saved pair comes back on a rebind")
	mui("3dwipe player")
	ok(E.Config.profile.portraits3DPlayerScale == 4.0 and E.Config.profile.portraits3DPlayerPosZ == -6.0
			and live[5].scale == 4.0 and live[5].posZ == -6.0,
		"3dwipe player: back to the defaults, on the live scene too")

	E.Portraits.SetPortrait3D("target", 502)
	mui("3dscale target 3"); mui("3dsave target")
	local t = E.Config.profile.portraits3DTune["Elf:1"]
	ok(t and t.scale == 3 and E.Config.profile.portraits3DPlayerScale == 4.0, "3dsave target still saves the race tune")
	mui("3dwipe target")
	ok(E.Config.profile.portraits3DTune["Elf:1"] == nil, "3dwipe target removes the race tune")

	E.Portraits.ClearPortrait3D("player"); E.Portraits.ClearPortrait3D("target")
	mission, unit.GetRace, unit.GetSex = saved.mission, saved.GetRace, saved.GetSex
	E.Config.profile = saved.settings
end
