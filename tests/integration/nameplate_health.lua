-- SPDX-License-Identifier: GPL-3.0-or-later
-- Exercise the scene backend with two plates taking the same area damage.
local np = E.Nameplates
local a, b = np.ops.makePlate("HealthA"), np.ops.makePlate("HealthB")
local convert, conversions = userMods.ToWString, 0
userMods.ToWString = function(s)
	conversions = conversions + 1
	return convert(s)
end
local function paint(h, text)
	np.ops.setHpText(h, text)
	assert(h.hpText._shown and h.hpText._text == text, "plate displays its own health")
end
for _, h in ipairs({a, b}) do
	h.hpText.SetVal = function(w, key, value)
		assert(key == "text" and apitype(value) == "WString")
		w._text = userMods.FromWString(value)
	end
	paint(h, "77%")
	paint(h, "55%")
end
assert(conversions <= 2, "convert each percentage at most once across plates")
local before = conversions
paint(a, "47500")
paint(b, "47500")
assert(conversions == before + 2, "do not retain arbitrary health values")
np.ops.setHpText(a, "")
assert(not a.hpText._shown and b.hpText._shown)
paint(a, "55%")
assert(conversions == before + 2, "restore a cached percentage after hiding")
userMods.ToWString = convert

a.barFillW = 125
a.cut:SetPlacementPlain({posY=3, sizeY=14})
a.cut.GetPlacementPlain = function() error("damage must not read the previous placement") end
local width
a.cut.PlayResizeEffect = function(_, start, finish, ms)
	assert(finish.sizeX == 0 and ms == 350)
	width = start.sizeX
end
np.ops.setCutaway(a, 77, 55, 350)
local p = a.cut._pl
assert(a.cut._shown and p.posX == 69 and p.sizeX == 27 and width == 27, "tail spans both rounded endpoints")
assert(p.posY == 3 and p.sizeY == 14, "keep the vertical placement")
a.w:DestroyWidget()
b.w:DestroyWidget()
print("nameplate health text and damage tail: passed")
