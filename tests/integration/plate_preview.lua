-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run under tests/perf/test_hot_paths.lua with the projected widget and AceGUI fakes.
local original, make, icon, save = E.Config.profile, E.Nameplates.ops.makePlate, E.TestMode.MuiTestIcon, E.Config.SaveSettings
E.Config.profile = E.Formatting.DeepCopy(original)
E.Config.profile.nameplatesEnabled = false
E.Config.profile.npSample = "normal"
E.Config.profile.npCastReplace, E.Config.profile.npCastTimer, E.Config.profile.npAuraTimers = true, true, true
E.Config.profile.npAuraBuffs, E.Config.profile.npMaxDebuffs, E.Config.profile.npAuraPerRow = true, 12, 4
local h, writes = nil, 0
E.Config.SaveSettings = function() writes = writes + 1 end
E.TestMode.MuiTestIcon = function(k) return "preview"..k end
E.Nameplates.ops.makePlate = function(sample, parent)
	local handle = make(sample, parent)
	if sample == "Editor" then h = handle end
	return handle
end

local f = assert(E.Nameplates.NpPreviewEditor())
assert(E.Nameplates.NpPreviewEditor() == f and h and not h.scene)
local controls = f.children
local function choose(index, value)
	local w = controls[index]
	w:SetValue(value)
	w:Fire("OnValueChanged",value)
end
local prefixes = {
	ENEMY_NPC="npEnemyNpc", NEUTRAL_NPC="npNeutralNpc", FRIENDLY_NPC="npFriendlyNpc",
	ENEMY_PLAYER="npEnemyPlayer", FRIENDLY_PLAYER="npFriendlyPlayer",
}
local changes = 0
for utype,prefix in pairs(prefixes) do
	choose(1,utype)
	assert(controls[3]:GetValue() == E.Config.profile[prefix.."Width"] and controls[4]:GetValue() == E.Config.profile[prefix.."BarHeight"])
	local before = E.Formatting.DeepCopy(E.Config.profile)
	local width, height = 145 + changes*5, 15 + changes
	choose(3,width)
	choose(4,height)
	assert(h.fullW == width and h.bh == height)
	changes = changes+1
	for _,key in pairs(prefixes) do
		assert(E.Config.profile[key.."Width"] == (key == prefix and width or before[key.."Width"]))
		assert(E.Config.profile[key.."BarHeight"] == (key == prefix and height or before[key.."BarHeight"]))
	end
end

choose(1,"ENEMY_NPC")
assert(not h.cast._shown and h.debuffs[24].w._shown)
choose(2,"casting")
assert(h.cast._shown and h.extras.CastTime.on and not h.nameW._shown)
choose(2,"control")
assert(not h.cast._shown and not h.extras.CastTime.on and h.nameW._shown and h.debuffEntries[1].control)
E.Config.profile.npThreatMode = "border"
choose(2,"aggro")
assert(h.extras.AggroT.on and not h.debuffEntries[1].control)
choose(2,"hover")
assert(h.glow._shown and not h.extras.AggroT.on)
choose(2,"normal")
assert(not h.glow._shown)
local area = controls[#controls]
assert(area._y >= controls[#controls-1]._y + controls[#controls-1]:GetHeight())
assert(h.w._pl.posY+h.w._pl.sizeY <= area:GetHeight() and area._y + area:GetHeight() < f:GetHeight())
choose(1,"FRIENDLY_NPC")
assert(f._status == L.NP_PREVIEW_DISABLED)
choose(1,"FRIENDLY_PLAYER")
choose(2,"casting")
assert(f._status == string.format(L.NP_PREVIEW_HIDDEN,L.CFG_NP_T_NAMEONLY))
assert(h.nameOnlyOn and not h.debuffs[24].w._shown)
choose(10,true)
assert(not h.nameOnlyOn and h.glow._shown and h.debuffs[24].w._shown and f._status == "")
assert(E.Config.profile.npSample == "normal" and writes == 10, "sample changes must not save a profile")
choose(2,"casting")
assert(not h.castData and not h.timedAuras, "a static sample cannot leave a running timer")

-- A drag should update the matching live control in place. The main dialog
-- can keep a different unit selected from the one being previewed.
do
	local dialog = E.Libs.ACD
	local nav = dialog.NavState.ModernUI
	dialog.NavState.ModernUI = nil
	dialog:SelectGroup("ModernUI","nameplates","tab_types","unit_npEnemyNpc")
	dialog:Open("ModernUI")
	local menu = assert(dialog.OpenFrames.ModernUI)
	local function find(root, label)
		if root._label == label then return root end
		for _,child in ipairs(root.children or {}) do
			local result = find(child,label)
			if result then return result end
		end
	end
	local font = assert(find(menu,L.NP_NAMEFONT))
	local profile = E.Config.profile
	profile.npEnemyNpcCustomSize, profile.npNeutralNpcCustomSize = true, false
	profile.npNameFont, profile.npEnemyNpcNameSize = 14, 21
	local before = writes
	choose(1,"ENEMY_NPC")
	assert(controls[5]._label == L.NP_PREVIEW_TYPE_FONT and controls[5]:GetValue() == 21)
	choose(1,"NEUTRAL_NPC")
	assert(controls[5]._label == L.NP_PREVIEW_FONT and controls[5]:GetValue() == 14 and writes == before)
	choose(5,15)
	assert(profile.npNameFont == 15 and profile.npEnemyNpcNameSize == 21 and font:GetValue() == 21)
	choose(1,"ENEMY_NPC")
	choose(5,20)
	assert(font:GetValue() == 20 and h.labelHeight == 22 and profile.npNameFont == 15 and writes == before+2)
	profile.npEnemyNpcCustomSize = false
	E.Nameplates.ApplyNameplatesSettings()
	assert(controls[5]:GetValue() == 15 and h.labelHeight == 17 and writes == before+2)

	local slider = assert(find(menu,L.CFG_NP_WIDTH))
	local handle = assert(slider.frame.real)
	choose(1,"ENEMY_NPC")
	for value=160,163 do
		choose(3,value)
		assert(menu == dialog.OpenFrames.ModernUI and handle == find(menu,L.CFG_NP_WIDTH).frame.real)
		assert(slider:GetValue() == value, "main slider follows the preview while dragging")
	end
	choose(6,"none")
	choose(9,false)
	assert(find(menu,L.CFG_NP_T_HPTEXT):GetValue() == "none" and not find(menu,L.NP_AURAS):GetValue())
	choose(6,"percent")
	choose(9,true)
	assert(find(menu,L.CFG_NP_T_HPTEXT):GetValue() == "percent" and find(menu,L.NP_AURAS):GetValue())
	choose(1,"NEUTRAL_NPC")
	choose(3,126)
	assert(slider:GetValue() == 163 and E.Config.profile.npNeutralNpcWidth == 126)
	dialog:Close("ModernUI")
	dialog.NavState.ModernUI = nav
end

-- A separate target must survive truncation of the spell name, including
-- the smallest bar with the largest font and an icon on either side.
local function edge(t) return t.x+t.width end
E.Config.profile.npCastReplace, E.Config.profile.npCastName, E.Config.profile.npCastVictim = false, true, true
choose(10,false)
choose(1,"ENEMY_NPC")
local extras = h.extras
for _,width in ipairs({110,60}) do
	E.Config.profile.npEnemyNpcWidth = width
	E.Config.profile.npCastWidth = width == 60 and 50 or 100
	E.Config.profile.npCastFont = width == 60 and 20 or 12
	for _,side in ipairs({"right","left","off"}) do
		E.Config.profile.npCastIcon = side
		E.Nameplates.ApplyNameplatesSettings()
		local name, timer, victim, ic = extras.CastLabel, extras.CastTime, extras.CastVictim, extras.CastIcon
		assert(name.on and timer.on and victim.on and victim.text == "> "..L.TEST_NAMES[1])
		assert(name.text == L.TEST_EFFECTS[1] and edge(name)<timer.x and edge(timer)<victim.x)
		assert(timer.x>=h.castX and edge(timer)<=h.castX+h.castFillW and edge(victim)<=E.Nameplates.NpBoxWidth(h.fullW))
		if side=="right" then assert(ic.on and edge(ic)<victim.x)
		elseif side=="left" then assert(ic.on and (edge(ic)<name.x or edge(name)<ic.x))
		else assert(not ic.on) end
	end
end
choose(1,"ENEMY_PLAYER")
assert(h.cast._shown and not extras.CastVictim.on, "players do not supply a mob's primary target")
choose(1,"ENEMY_NPC")
E.Config.profile.npCastName, E.Config.profile.npCastTimer = false, false
E.Nameplates.ApplyNameplatesSettings()
assert(extras.CastVictim.on and not extras.CastTime.on and not extras.CastLabel.on)
E.Nameplates.view.cast(h,{duration=4000},1600,0,nil)
assert(not extras.CastVictim.on, "the next cast can have no target")
E.Config.profile.npCastTimer, E.Config.profile.npCastReplace = true, true
E.Nameplates.ApplyNameplatesSettings()
assert(extras.CastVictim.on and extras.CastReplace.on and not h.nameW._shown)
choose(2,"normal")
assert(not extras.CastVictim.on and not extras.CastReplace.on and h.nameW._shown)

-- Clip excess aura rows above the sample, preserving both bars and the footer.
local screen = E.Widgets.AceScreenSize
E.Widgets.AceScreenSize = function() return 1280,720 end
E.Config.profile.npDebuffSize, E.Config.profile.npAuraPerRow = 32, 1
E.Config.profile.npTargetScale, E.Config.profile.npCastScale = 1.75, 1.50
choose(10,true)
choose(2,"casting")
E.Nameplates.ApplyNameplatesSettings()
local p = h.w._pl
assert(f:GetHeight()<=660 and p.posY<0 and p.posY+h.barY>0 and p.posY+h.castY+h.castHeight<=area:GetHeight())
f:Fire("OnClose")
assert(not h.w._valid, "close releases the sample outside the scene pool")
E.Widgets.AceScreenSize = function() return 500,720 end
local nextWindow = assert(E.Nameplates.NpPreviewEditor())
assert(nextWindow:GetWidth()<=480 and h.w._valid and not h.cast._shown and not h.glow._shown)
nextWindow:Fire("OnClose")
E.Widgets.AceScreenSize = screen
E.Config.profile, E.Nameplates.ops.makePlate, E.TestMode.MuiTestIcon, E.Config.SaveSettings = original, make, icon, save
print("nameplate preview types, states, layout and cleanup: passed")
