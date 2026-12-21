-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run under tests/perf/test_hot_paths.lua with the projected widget and AceGUI fakes.
local original, make, icon, save = settings, npOps.makePlate, muiTestIcon, saveSettings
settings = deepCopy(original)
settings.nameplatesEnabled = false
settings.npSample = "normal"
settings.npCastReplace, settings.npCastTimer, settings.npAuraTimers = true, true, true
settings.npAuraBuffs, settings.npMaxDebuffs, settings.npAuraPerRow = true, 12, 4
local h, writes = nil, 0
saveSettings = function() writes = writes + 1 end
muiTestIcon = function(k) return "preview"..k end
npOps.makePlate = function(sample, parent)
	local handle = make(sample, parent)
	if sample == "Editor" then h = handle end
	return handle
end

local f = assert(npPreviewEditor())
assert(npPreviewEditor() == f and h and not h.scene)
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
	assert(controls[3]:GetValue() == settings[prefix.."Width"] and controls[4]:GetValue() == settings[prefix.."BarHeight"])
	local before = deepCopy(settings)
	local width, height = 145 + changes*5, 15 + changes
	choose(3,width)
	choose(4,height)
	assert(h.fullW == width and h.bh == height)
	changes = changes+1
	for _,key in pairs(prefixes) do
		assert(settings[key.."Width"] == (key == prefix and width or before[key.."Width"]))
		assert(settings[key.."BarHeight"] == (key == prefix and height or before[key.."BarHeight"]))
	end
end

choose(1,"ENEMY_NPC")
assert(not h.cast._shown and h.debuffs[24].w._shown)
choose(2,"casting")
assert(h.cast._shown and h.extras.CastTime.on and not h.nameW._shown)
choose(2,"control")
assert(not h.cast._shown and not h.extras.CastTime.on and h.nameW._shown and h.debuffEntries[1].control)
settings.npThreatMode = "border"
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
assert(settings.npSample == "normal" and writes == 10, "sample changes must not save a profile")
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
	assert(slider:GetValue() == 163 and settings.npNeutralNpcWidth == 126)
	dialog:Close("ModernUI")
	dialog.NavState.ModernUI = nav
end

-- A separate target must survive truncation of the spell name, including
-- the smallest bar with the largest font and an icon on either side.
local function edge(t) return t.x+t.width end
settings.npCastReplace, settings.npCastName, settings.npCastVictim = false, true, true
choose(10,false)
choose(1,"ENEMY_NPC")
local extras = h.extras
for _,width in ipairs({110,60}) do
	settings.npEnemyNpcWidth = width
	settings.npCastWidth = width == 60 and 50 or 100
	settings.npCastFont = width == 60 and 20 or 12
	for _,side in ipairs({"right","left","off"}) do
		settings.npCastIcon = side
		applyNameplatesSettings()
		local name, timer, victim, ic = extras.CastLabel, extras.CastTime, extras.CastVictim, extras.CastIcon
		assert(name.on and timer.on and victim.on and victim.text == "> "..L.TEST_NAMES[1])
		assert(name.text == L.TEST_EFFECTS[1] and edge(name)<timer.x and edge(timer)<victim.x)
		assert(timer.x>=h.castX and edge(timer)<=h.castX+h.castFillW and edge(victim)<=npBoxWidth(h.fullW))
		if side=="right" then assert(ic.on and edge(ic)<victim.x)
		elseif side=="left" then assert(ic.on and (edge(ic)<name.x or edge(name)<ic.x))
		else assert(not ic.on) end
	end
end
choose(1,"ENEMY_PLAYER")
assert(h.cast._shown and not extras.CastVictim.on, "players do not supply a mob's primary target")
choose(1,"ENEMY_NPC")
settings.npCastName, settings.npCastTimer = false, false
applyNameplatesSettings()
assert(extras.CastVictim.on and not extras.CastTime.on and not extras.CastLabel.on)
NPView.cast(h,{duration=4000},1600,0,nil)
assert(not extras.CastVictim.on, "the next cast can have no target")
settings.npCastTimer, settings.npCastReplace = true, true
applyNameplatesSettings()
assert(extras.CastVictim.on and extras.CastReplace.on and not h.nameW._shown)
choose(2,"normal")
assert(not extras.CastVictim.on and not extras.CastReplace.on and h.nameW._shown)

-- Clip excess aura rows above the sample, preserving both bars and the footer.
local screen = aceScreenSize
aceScreenSize = function() return 1280,720 end
settings.npDebuffSize, settings.npAuraPerRow = 32, 1
settings.npTargetScale, settings.npCastScale = 1.75, 1.50
choose(10,true)
choose(2,"casting")
applyNameplatesSettings()
local p = h.w._pl
assert(f:GetHeight()<=660 and p.posY<0 and p.posY+h.barY>0 and p.posY+h.castY+h.castHeight<=area:GetHeight())
f:Fire("OnClose")
assert(not h.w._valid, "close releases the sample outside the scene pool")
aceScreenSize = function() return 500,720 end
local nextWindow = assert(npPreviewEditor())
assert(nextWindow:GetWidth()<=480 and h.w._valid and not h.cast._shown and not h.glow._shown)
nextWindow:Fire("OnClose")
aceScreenSize = screen
settings, npOps.makePlate, muiTestIcon, saveSettings = original, make, icon, save
print("nameplate preview types, states, layout and cleanup: passed")
