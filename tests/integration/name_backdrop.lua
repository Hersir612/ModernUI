-- SPDX-License-Identifier: GPL-3.0-or-later
-- Exercise the real painters with previous-frame TextView bounds.
local np, view = E.Nameplates, E.Nameplates.view
local saved, converter = E.Config.profile, common.GetPosConverterParams
local profile = E.Formatting.DeepCopy(saved)
E.Config.profile = profile
profile.npEnemyNpcNameBackdrop, profile.npShowName, profile.npClassResources = true, true, false
profile.npEnemyNpcCenterLongNames, profile.npEnemyNpcNameBackdropWidth = true, "text"
profile.npNameFont, profile.npScaleText, profile.npEnemyNpcCustomSize = 16, false, false
profile.npNameAlign, profile.npNameInside = "left", false
common.GetPosConverterParams = function() return {fullVirtualSizeX=1920, realSizeX=1920} end
view.nameScaleChanged()
local reads, width = 0, 27
local function bounds()
	reads = reads + 1
	return 0, 0, width, 16
end
local function layout(h, name)
	h.unitType = "ENEMY_NPC"
	np.ops.setLayout(h, true, false, false, 120, 14)
	np.NpSetName(h, name, "ColorWhite")
end
local batch = {}
for i=1,10 do
	local h = assert(np.ops.makePlate("Measure"..i))
	h.nameW.GetTextRect = bounds
	layout(h, "Волк")
	assert(h.extras.StyleNameBg.width == 120)
	batch[i] = h
end
view.measureNames()
assert(reads == 0, "avoid the previous occupant's rectangle")
view.measureNames()
assert(reads == 8, "eight measurements per frame")
local first = batch[1]
local box = first.extras.StyleNameBg
assert(box.width == 33 and box.x == first.pad)
view.releaseName(batch[9])
view.measureNames()
assert(reads == 9, "cancel pending measurement on release")
for i=2,10 do view.releaseName(batch[i]); batch[i].w:DestroyWidget() end
np.layoutGeneration = np.layoutGeneration+1
layout(first,"Волк")
view.measureNames()
view.measureNames()
assert(reads == 9 and box.width == 33, "unrelated layout changes reuse rendered bounds")
for _, align in ipairs({"center","right"}) do
	profile.npNameAlign = align
	np.layoutGeneration = np.layoutGeneration+1
	layout(first,"Волк")
	view.measureNames()
	view.measureNames()
	assert(box.x == first.pad+math.floor((first.fullW-33)/(align == "center" and 2 or 1)))
end
width = 999
layout(first,"Длинное имя")
view.measureNames()
view.measureNames()
assert(box.width == first.labelWidth and box.x == 0 and box.width == 360, "clip to the name field")
width = 0
local before = reads
layout(first,"Missing")
for _=1,6 do view.measureNames(); layout(first,"Missing") end
assert(reads == before+2 and box.width == 74 and view.nameMeasurement(first).fallback == "empty-width", "two failures estimate by font size")
width = 60
common.GetPosConverterParams = function() return {fullVirtualSizeX=1920, realSizeX=3840} end
view.nameScaleChanged()
view.measureNames()
view.measureNames()
assert(box.width == 36, "scale change retries in virtual coordinates")
layout(first,"stale")
view.releaseName(first)
layout(first,"replacement")
assert(box.width == first.fullW)
before = reads
view.measureNames()
view.measureNames()
assert(reads == before+1 and box.width == 36, "reuse only measures the replacement")
assert(view.nameMeasurement(first).rect == "tuple")
first.nameW.GetTextRect = function() return {posX=0,posY=0,sizeX=72,sizeY=20} end
layout(first,"Table bounds")
view.measureNames()
view.measureNames()
assert(view.nameMeasurement(first).rect == "table" and box.width == 42, "accept a single rect from the client")
first.nameW.GetTextRect = function() return nil end
layout(first,"No bounds")
for _=1,5 do view.measureNames() end
local missing = view.nameMeasurement(first)
assert(missing.rect == "nil" and missing.fallback == "missing-rect" and missing.tries == 2)
first.nameW.GetTextRect = bounds
-- Centering uses the bar center, even though measurement can use the whole surface.
local function settle()
	view.measureNames()
	view.measureNames()
end
local function repaint(name, nameOnly, w, bh)
	np.layoutGeneration = np.layoutGeneration+1
	np.ops.setLayout(first, true, false, nameOnly or false, w or 120, bh or 14)
	np.NpSetName(first, name, "ColorWhite")
	settle()
end
-- Issue 20: client 18 returned the entire text field for a short enemy
-- name. 418 physical pixels round up to 384 units inside a 390-unit plate.
do
	common.GetPosConverterParams = function() return {fullVirtualSizeX=2347, realSizeX=2560} end
	view.nameScaleChanged()
	profile.npNameAlign = "center"
	local pixels, calls = 418, 0
	first.nameW.GetTextRect = function()
		calls = calls + 1
		return {posX=0,posY=0,sizeX=pixels,sizeY=18}
	end
	local fox = "ЛИСА 125"
	repaint(fox, false, 150)
	local m = view.nameMeasurement(first)
	assert(first.labelWidth == 390 and m.available == 384 and m.rect == "table" and m.pixels == 418)
	assert(m.fallback == "field-width" and m.tries == 1 and m.width > 0 and box.width == m.width+6 and box.width < 150,
		"short name uses the estimate when the client reports the full field")
	local shortWidth = box.width
	profile.npEnemyNpcNameBackdropWidth = "bar"
	repaint(fox, false, 150)
	assert(box.width == 150 and box.x == first.pad and calls == 1, "changing the minimum reuses the estimate")
	profile.npEnemyNpcNameBackdropWidth = "text"
	repaint("\203\200\209\192 125", false, 150) -- Same name in Windows-1251.
	assert(box.width == shortWidth and calls == 2, "both encodings produce the same short backdrop")
	repaint(fox:rep(12), false, 150)
	assert(box.width == 390 and box.x == 0 and calls == 3, "a genuinely overflowing name still fills the field")
	repaint(fox, false, 150)
	pixels = 85
	repaint(fox, false, 160)
	m = view.nameMeasurement(first)
	assert(m.pixels == 85 and m.width == 78 and not m.fallback and box.width == 84 and calls == 5,
		"resizing discards the estimate and accepts exact bounds on the next read")

	common.GetPosConverterParams = function() return {fullVirtualSizeX=1920, realSizeX=1920} end
	view.nameScaleChanged()
	pixels = 382
	repaint(fox, false, 150)
	m = view.nameMeasurement(first)
	assert(m.available == 384 and not m.fallback and box.width == 388 and calls == 6,
		"an exact reading two pixels short of the field is outside the rounding tolerance")
	profile.npEnemyNpcNameBackdrop, profile.npNameAlign = false, "left"
	pixels = 390
	repaint(fox, false, 150)
	m = view.nameMeasurement(first)
	assert(m.available == 390 and m.fallback == "field-width" and calls == 7
		and not box.on and first.nameAlign == "left", "a full field cannot force centering of a short name without a backdrop")
	profile.npEnemyNpcNameBackdrop = true
	pixels = 384
	repaint(string.rep("Ш", 39), false, 150)
	assert(not view.nameMeasurement(first).fallback and box.width == 390,
		"keep measured bounds when the estimate is within one em of the field width")
	first.nameW.GetTextRect = bounds
end
local long = "Разъярённый лесной волк"
for _,align in ipairs({"left","center","right"}) do
	profile.npNameAlign = align
	for _,mode in ipairs({"text","bar"}) do
		profile.npEnemyNpcNameBackdropWidth = mode
		width = 28
		repaint("Волк")
		local expected = mode == "bar" and 120 or 34
		local fraction = align == "left" and 0 or align == "center" and 0.5 or 1
		local pl = first.nameW:GetPlacementPlain()
		assert(first.nameAlign == align and box.width == expected and box.x == 120+(120-expected)*fraction)
		assert((360+pl.posX-pl.highPosX)/2 == 120+17+86*fraction, "short name retains alignment")
		width = 195
		layout(first, long)
		pl = first.nameW:GetPlacementPlain()
		assert(pl.posX == 3 and pl.highPosX == 3, "measure on the expanded surface")
		settle()
		assert(first.nameAlign == "center" and box.width == 201 and box.x == 79)
		profile.npEnemyNpcCenterLongNames = false
		repaint(long)
		assert(first.nameAlign == align and box.width == 201 and box.x == math.floor(120-81*fraction))
		profile.npEnemyNpcCenterLongNames = true
	end
end

profile.npEnemyNpcNameBackdrop = false
repaint(long)
assert(not box.on and first.nameAlign == "center" and first.nameLow == first.nameHigh)
width = 28
repaint("Волк")
assert(first.nameAlign == "right" and not box.on)
profile.npEnemyNpcNameBackdrop = true
repaint("Волк", true)
assert(box.width == 34, "name-only ignores the minimum bar width")
profile.npNameInside, profile.npHpInside = true, true
width = 195
repaint(long)
assert(first.labelWidth == 120-first.hpWidth-7 and box.width == first.labelWidth and box.x == first.pad)
profile.npNameInside, profile.npHpInside = false, false
profile.npScaleText, profile.npTargetScale, profile.npBossScale = true, 1.2, 1.3
profile.npEnemyNpcWidth = 120
for _,typeFlags in ipairs({{false,false},{true,false},{true,true},{false,false}}) do
	local w, bh = np.NpGeomFor("ENEMY_NPC", typeFlags[1], typeFlags[2])
	before = reads
	repaint(long, false, w, bh)
	assert(reads == before+1 and box.x == first.pad+math.floor((w-201)/2))
end
view.label(first,"BadgeText","B",94,first.nameY,22,12,"center")
np.nameRoom(first)
settle()
assert(first.labelWidth == 120 and box.width == 120 and box.x == first.pad)
view.hide(first,"BadgeText")
np.nameRoom(first)
settle()
assert(box.width == 201)
local savedResource = E.ClassBar.NpClassResource
E.ClassBar.NpClassResource = function() return "3/5" end
profile.npClassResources = true
np.rules.showResource(first,true)
settle()
local resource = first.extras.ClassResource
assert(box.width == 201 and box.x+box.width+2 <= resource.x and resource.on, "a target resource leaves space for long names")
E.ClassBar.NpClassResource = function() return "1000/1000" end
np.rules.showResource(first,true)
settle()
assert(box.width > first.fullW and box.x+box.width+2 <= resource.x and resource.x+resource.width <= np.NpBoxWidth(first.fullW))
np.rules.showResource(first,false)
settle()
assert(not resource.on and first.labelWidth == np.NpBoxWidth(first.fullW), "retargeting frees the resource column")
E.ClassBar.NpClassResource = savedResource
profile.npClassResources = false
profile.npCastReplace = true
layout(first,"Кастующий волк")
view.cast(first,{duration=1000,name=userMods.ToWString("Вой")},800,0)
before = reads
settle()
assert(not box.on and reads == before and not first.nameW._shown, "spell cancels pending measurement")
view.castOff(first)
settle()
assert(box.on and box.width == 201 and first.nameW._shown and reads == before+1)
width = 0
profile.npEnemyNpcNameBackdropWidth, profile.npScaleText = "text", false
repaint("Волк")
before = reads
view.measureNames()
assert(reads == before, "retry waits another frame")
view.measureNames()
assert(reads == before+1 and box.width == 45, "Cyrillic fallback counts four characters")
layout(first,"Лесной волк")
settle()
width = 97
settle()
assert(box.width == 103 and not view.nameMeasurement(first).fallback, "retry succeeds")
-- An HP update only changes the text. All percentages share a stable
-- column large enough for three digits and the percent sign.
local shown
first.hpText.SetVal = function(_, _, value) shown = userMods.FromWString(value) end
profile.npHideFull, profile.npNameInside, profile.npScaleText = false, true, true
profile.npArrows, profile.npArrowGap, profile.npArrowSize = "both", 12, 24
for _, inside in ipairs({true,false}) do
	for _, font in ipairs({9,12,20}) do
		for _, scale in ipairs({0.85,1,1.5}) do
			local bar = math.floor(150*scale+0.5)
			profile.npHpInside, profile.npHpFont = inside, font
			repaint(long, false, bar, 14)
			local hp = first.hpText:GetPlacementPlain()
			local left = np.NpBoxWidth(bar)-hp.highPosX-hp.sizeX
			assert(hp.sizeX >= first.hpFont*3.5 and hp.highPosX >= 0 and first.hpInside == inside)
			if inside then
				assert(box.x+box.width < left and left+hp.sizeX < first.pad+bar, "name and HP columns must not overlap")
			else
				assert(left > first.pad+bar+36 and first.labelWidth == bar, "external HP must clear the side arrow")
			end
			for _, pct in ipairs({9,99,100}) do
				np.ops.setHpText(first, np.NpHpString("percent",pct))
				assert(shown == tostring(pct).."%" and first.hpText._shown and first.hpText._pl.sizeX == hp.sizeX)
			end
		end
	end
end
profile.npHpInside = true
repaint(long,false,60,10)
assert(not first.hpInside and first.labelWidth == 60 and first.hpText._pl.highPosX >= 0,
	"move HP outside when both texts cannot fit the bar")
view.releaseName(first)
first.w:DestroyWidget()
E.Config.profile, common.GetPosConverterParams = saved, converter
view.nameScaleChanged()
print("name backdrop frame budget, sizing, retries and reuse: passed")
