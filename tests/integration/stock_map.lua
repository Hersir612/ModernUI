local ok = ...

------------------------------------------------------- MinimapStock (the stock minimap in our shape)
do
	local function W(name, place)
		local w = { name = name, kids = {}, place = place or {}, vis = true, valid = true, bg = false }
		function w:GetName() return self.name end
		function w:GetChildUnchecked(n) return self.kids[n] end
		function w:GetPlacementPlain() local t = {}; for k, v in pairs(self.place) do t[k] = v end; return t end
		function w:SetPlacementPlain(p) self.place = p end
		function w:IsVisible() return self.vis end
		function w:IsValid() return self.valid end
		function w:Show(v) self.vis = v end
		function w:AddChild(c)
			if c.parent then c.parent.kids[c.name] = nil end
			c.parent = self; self.kids[c.name] = c
		end
		function w:GetParent() return self.parent end
		function w:SetPriority(n) self.priority = n end
		function w:GetPriority() return self.priority or 0 end
		function w:CreateChildByDesc(desc) local c = W(desc .. "#" .. tostring(os.clock())); c.vis = false; return c end
		function w:DestroyWidget() self.valid = false; if self.parent then self.parent.kids[self.name] = nil end end
		function w:HasBackground() return self.bg end
		function w:GetBackgroundColor() return self.color end
		function w:SetBackgroundColor(c) self.color = c end
		function w:SetClipContent(v) self.clip = v end
		function w:GetWidgetDesc() return self.name end
		return w
	end
	local function add(parent, name, place) local c = W(name, place); parent:AddChild(c); return c end
	local form = W("Minimap")
	local title = add(form, "Title", { posX = 0, posY = 9, highPosX = 116, alignX = 1, alignY = 0, sizeX = 239, sizeY = 77 })
	title.bg, title.color = true, { r = 1, g = 1, b = 1, a = 1 }
	local circle = add(form, "Circle", { posX = 0, posY = 6, highPosX = 6, alignX = 1, alignY = 0, sizeX = 176, sizeY = 176 })
	local map = add(circle, "Map", { posX = 0, posY = 4, highPosX = 4, sizeX = 162, sizeY = 162 })
	map.bg, map.color = true, { r = 1, g = 1, b = 1, a = 1 }
	local engine = add(map, "MapEngine", { posX = -14, posY = -13, sizeX = 385, sizeY = 296 })
	local controls = add(circle, "Controls", { sizeX = 176, sizeY = 176, alignX = 1 })
	local zoomIn = add(controls, "BtnZoomIn", { posX = 150, posY = 128, sizeX = 25, sizeY = 25 })
	local showMap = add(controls, "BtnShowMap", { posX = 7, posY = 17, sizeX = 25, sizeY = 25 })
	local clock = add(circle, "Clock", { posX = 5, highPosY = -3, alignX = 2, alignY = 1, sizeX = 60, sizeY = 20 })
	local square = add(form, "Square"); square.vis = false

	local savedForm, savedMain = common.GetAddonMainForm, rawget(_G, "mainForm")
	local stock = form
	common.GetAddonMainForm = function(name) return name == "Minimap" and stock or nil end
	mainForm = W("ModernUI"); add(mainForm, "MinimapStockClip")
	local sv = { E.Config.profile.useStockMinimap, E.Config.profile.minimapStockSkin, E.Config.profile.minimapStockWidth, E.Config.profile.minimapStockHeight }

	E.Config.profile.useStockMinimap, E.Config.profile.minimapStockSkin = true, false
	E.Minimap.ApplyMinimapStockSettings()
	ok(not E.Minimap.MinimapStockStat().on and engine.parent == map, "mapskin: off by default, the stock map untouched")

	E.Config.profile.minimapStockSkin, E.Config.profile.minimapStockWidth, E.Config.profile.minimapStockHeight = true, 220, 160
	E.Minimap.ApplyMinimapStockSettings()
	local st = E.Minimap.MinimapStockStat()
	ok(st.on and st.applies == 1 and st.key == "220x160", "mapskin: on with the setting while the stock minimap is in use")
	ok(circle.place.sizeX == 228 and circle.place.sizeY == 216, "mapskin: Circle is the map plus the rim, the head and the foot")
	local clip = engine.parent
	ok(clip ~= map and clip.parent == circle and clip.clip == true and map.vis == false,
		"mapskin: the stock engine sits in a clipping panel of ours, the masked Map is hidden")
	ok(clip.place.posX == 4 and clip.place.posY == 28 and clip.place.sizeX == 220 and clip.place.sizeY == 160,
		"mapskin: the panel is the rectangle of the settings, under the head")
	ok(zoomIn.place.posX == 199 and zoomIn.place.posY == 189 and showMap.place.posX == 4 and showMap.place.posY == 189,
		"mapskin: the buttons stand in the foot, left and right")
	ok(clock.place.posX == -14 and clock.place.highPosY == 4, "mapskin: the clock stands between the two button groups")
	ok(map.color.a == 0, "mapskin: the bare round backdrop of Map is cleared")
	-- the stock script shows Map again: hidden again, counted
	map.vis = true
	PUMP(600)
	ok(map.vis == false and E.Minimap.MinimapStockStat().shows == 1, "mapskin: Map shown by the stock script is hidden again")
	ok(title.place.highPosX == -54 and title.place.posY == 0 and title.color.a == 0 and title.priority == 1,
		"mapskin: the zone line moves into the head, its plate cleared")

	-- nothing moved: the poll leaves it alone
	PUMP(600)
	ok(E.Minimap.MinimapStockStat().applies == 1 and E.Minimap.MinimapStockStat().resets == 0, "mapskin: a quiet poll does nothing")
	-- the stock script puts a button back: ours again, counted
	zoomIn.place.posX = 150
	PUMP(600)
	ok(zoomIn.place.posX == 199 and E.Minimap.MinimapStockStat().resets == 1, "mapskin: a placement the stock script put back is ours again")
	-- another size in the settings
	E.Config.profile.minimapStockWidth = 300
	PUMP(600)
	ok(circle.place.sizeX == 308 and clip.place.sizeX == 300 and engine.parent == clip, "mapskin: a new size re-lays the map")
	-- the stock Square mode: not ours
	circle.vis = false
	zoomIn.place.posX = 150
	PUMP(600)
	ok(zoomIn.place.posX == 150, "mapskin: nothing is touched while the stock Square mode is on")
	circle.vis = true
	PUMP(600)

	-- off: everything as it was
	E.Config.profile.minimapStockSkin = false
	E.Minimap.ApplyMinimapStockSettings()
	ok(engine.parent == map and map.vis == true and map.color.a == 1 and not clip.valid,
		"mapskin: off - the engine is back in Map with its backdrop, our panels are gone")
	ok(circle.place.sizeX == 176 and zoomIn.place.posX == 150 and zoomIn.place.posY == 128
			and clock.place.posX == 5 and clock.place.highPosY == -3,
		"mapskin: off - the stock placements are back")
	ok(title.place.highPosX == 116 and title.place.posY == 9 and title.color.a == 1 and title.priority == 0,
		"mapskin: off - the zone line is back with its plate")
	local appliesOff = E.Minimap.MinimapStockStat().applies
	PUMP(600)
	ok(E.Minimap.MinimapStockStat().applies == appliesOff, "mapskin: off - the poll has stopped")

	-- the stock addon unloaded under us: no throw, and on again when it is back
	E.Config.profile.minimapStockSkin = true
	E.Minimap.ApplyMinimapStockSettings()
	stock = nil
	PUMP(600)
	stock = form
	PUMP(600)
	ok(engine.parent ~= map and engine.parent.clip == true, "mapskin: the stock addon gone and back - shaped again")
	-- the unload finaliser
	E.Minimap.MinimapStockShutdown()
	ok(engine.parent == map and not E.Minimap.MinimapStockStat().on, "mapskin: the finaliser gives the round map back")

	E.Config.profile.useStockMinimap, E.Config.profile.minimapStockSkin, E.Config.profile.minimapStockWidth, E.Config.profile.minimapStockHeight = sv[1], sv[2], sv[3], sv[4]
	common.GetAddonMainForm = savedForm
	mainForm = savedMain
end
