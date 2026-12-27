local ok, BASE, load, doubles = ...

------------------------------------------------------- minimap: zone label and footer, not per tick
-- The 100 ms refresh re-read the zone info (GetCurrentZoneInfo + FromWString)
-- and re-showed the footer every tick; the label now follows the zone events
-- with a once-a-second safety net, the footer is shown on a change.
do
	local function fw()
		local w = { shows = 0, vals = 0, shown = true }
		function w:Show(v) self.shows = self.shows + 1; self.shown = v and true or false end
		function w:IsVisible() return self.shown end
		function w:SetVal() self.vals = self.vals + 1 end
		function w:GetPlacementPlain() return { posX = 0, posY = 0, sizeX = 200, sizeY = 200 } end
		function w:SetPlacementPlain() end
		function w:SetFade() end
		function w:SetBackgroundColor() end
		return w
	end
	local saved = { wtMinimap = E.Minimap.wtMinimap, wtMinimapHeader = E.Minimap.wtMinimapHeader,
		wtMinimapFooter = E.Minimap.wtMinimapFooter, wtMinimapFooterTime = E.Minimap.wtMinimapFooterTime,
		settings = E.Config.profile, cartographer = cartographer, uiHidden = E.Visibility.uiHidden,
		GetPos = avatar.GetPos, GetDir = avatar.GetDir,
		recomputeMinimapZone = E.Minimap.RecomputeMinimapZone, refreshMinimap = E.Minimap.RefreshMinimap }
	E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	E.Config.profile.useStockMinimap = false   -- the default is stock; this block tests ours
	E.Visibility.uiHidden = false
	E.Minimap.wtMinimap, E.Minimap.wtMinimapHeader = fw(), fw()
	E.Minimap.wtMinimapFooter, E.Minimap.wtMinimapFooterTime = fw(), fw()
	local zoneReads = 0
	cartographer = { GetCurrentZoneInfo = function()
		zoneReads = zoneReads + 1
		return { zoneName = { ws = "Zone" }, subZoneName = { ws = "" } }
	end }
	avatar.GetPos = function() return { posX = 1, posY = 2, posZ = 0 } end
	avatar.GetDir = function() return nil end
	local savedFps = common.GetFPSData
	common.GetFPSData = function() return { instant = 60 } end
	load(BASE .. "Modules/Minimap/Minimap.lua")
	E.Minimap.minimapState.textureApplied = true   -- no zone recompute in the way

	E.Minimap.RefreshMinimap(1000); E.Minimap.RefreshMinimap(1100); E.Minimap.RefreshMinimap(1200)
	ok(zoneReads == 1, "minimap: the zone label is read once, not per tick (" .. zoneReads .. ")")
	E.Minimap.RefreshMinimap(2100)
	ok(zoneReads == 2, "minimap: ...and again after a second, as a safety net")
	E.Minimap.OnAvatarClientZoneChanged({})
	E.Minimap.RefreshMinimap(2200)
	ok(zoneReads == 3, "minimap: a subzone change re-reads it at once")
	ok(E.Minimap.wtMinimapFooter.shows == 1 and E.Minimap.wtMinimapFooterTime.shows == 1,
		"minimap: the footer is shown once, not per tick (" .. E.Minimap.wtMinimapFooter.shows .. ")")
	E.Config.profile.showMinimapFooter = false
	E.Minimap.RefreshMinimap(2300)
	ok(E.Minimap.wtMinimapFooter.shown == false, "minimap: switching the footer off hides it")

	local oldLayer, oldState = E.Minimap.wtMinimapMapLayer, E.Minimap.minimapState
	E.Minimap.wtMinimapMapLayer, E.Minimap.minimapState = fw(), { radiusM = 100 }
	local map, markers, width = {}, 0, 100
	function E.Minimap.wtMinimapMapLayer:SetBackgroundTexture(t) self.tex = t end
	cartographer.GetCurrentZoneInfo = function() return { zonesMapId = 7 } end
	cartographer.GetZonesMapInfo = function() return map end
	cartographer.GetMapGeodata = function() return { x = 0, y = 0, width = width, height = 100 } end
	cartographer.GetMapMarkers = function() markers = markers + 1; return {} end
	E.Minimap.RecomputeMinimapZone()
	E.Minimap.RecomputeMinimapZone(true)
	ok(markers == 1 and not E.Minimap.minimapState.textureApplied, "minimap: a pending texture reuses the marker layer")
	width = 200
	E.Minimap.RecomputeMinimapZone(true)
	ok(markers == 2, "minimap: changed projection rebuilds markers even without a texture")
	map.texture = {}
	E.Minimap.RecomputeMinimapZone(true)
	ok(markers == 3 and E.Minimap.minimapState.textureApplied and E.Minimap.wtMinimapMapLayer.tex == map.texture,
		"minimap: a late texture is installed on the next retry")
	E.Minimap.wtMinimapMapLayer, E.Minimap.minimapState = oldLayer, oldState

	for k, v in pairs(saved) do
		if k == "GetPos" then avatar.GetPos = v elseif k == "GetDir" then avatar.GetDir = v else doubles[k] = v end
	end
	common.GetFPSData = savedFps
end
