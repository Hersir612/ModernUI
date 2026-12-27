-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Minimap = E.Minimap

--------------------------------------------------------------------------------
-- ModernUI :: Minimap render pipeline
--------------------------------------------------------------------------------

-- Visible clip size depends on settings.minimapSize and the chrome inset
-- baked into MinimapClip.xdb (8px each side on X, none on Y so the map
-- area runs flush with the header/footer rows).
local MINIMAP_CLIP_INSET_X = 8
local MINIMAP_ZOOM_LEVELS = { 50, 100, 200 }
local function minimapClipW() return (Config.profile and Config.profile.minimapSize or 200) - 2 * MINIMAP_CLIP_INSET_X end
local function minimapClipH() return  Config.profile and Config.profile.minimapSize or 200 end
local function minimapPxPerM() return minimapClipW() / (2 * Minimap.minimapState.radiusM) end

local PARTY_DOT_BLUE   = { r = 0.30, g = 0.55, b = 1.00, a = 1.00 }
local SOS_DOT_RED      = { r = 1.00, g = 0.20, b = 0.20, a = 1.00 }
local SPOUSE_DOT_PINK  = { r = 1.00, g = 0.50, b = 0.80, a = 1.00 }
local QUEST_DOT_GOLD   = { r = 1.00, g = 0.85, b = 0.10, a = 1.00 }
local QUEST_RETURN_GREEN = { r = 0.20, g = 1.00, b = 0.30, a = 1.00 } -- ready-to-return distinct

-- Quest / SOS markers are STATIONARY world objects rendered as children of
-- the map layer, so they pan and zoom along with the layer for free. Their
-- layer-space position only needs recomputing when the underlying data
-- changes (quest/SOS events) or the projection changes (zone / zoom). These
-- dirty flags gate the rebuild so refreshMinimap (10Hz) doesn't walk the
-- whole quest book + call cartographer.GetQuestObjectiveGeodata per objective
-- every single tick. Spouse is exempt: it tracks a moving player, so it stays
-- on the per-tick path (one object.GetPos — negligible).
local _questDirty, _sosDirty = true, true

function Minimap.BindMinimapDots()
	if not Minimap.wtMinimapMapLayer then return end
	local function cloneDots( templateName, count, outList, color )
		local template = Minimap.wtMinimapMapLayer:GetChildChecked( templateName, false )
		if not template then return end
		local desc = template:GetWidgetDesc()
		if not desc then return end
		template:Show(false)
		for n = 1, count do
			local clone = Minimap.wtMinimapMapLayer:CreateChildByDesc( desc )
			if clone and clone.IsValid and clone:IsValid() then
				clone:SetName(templateName .. n)
				-- D7: a constant-colour dot (party) gets its tint once here instead
				-- of on every 10Hz tick in updateMinimapPartyDots.
				if color then clone:SetBackgroundColor(color) end
				clone:Show(false)
				outList[ n ] = clone
			end
		end
	end
	cloneDots( "MinimapPOIDot",   Minimap.MINIMAP_POI_DOTS,   Minimap.wtMinimapPOIDots   )
	cloneDots( "MinimapPartyDot", Minimap.MINIMAP_PARTY_DOTS, Minimap.wtMinimapPartyDots, PARTY_DOT_BLUE )
	cloneDots( "MinimapSosDot",   Minimap.MINIMAP_SOS_DOTS,   Minimap.wtMinimapSosDots   )
	cloneDots( "MinimapQuestDot", Minimap.MINIMAP_QUEST_DOTS, Minimap.wtMinimapQuestDots )
	-- Spouse: only one dot, no pool. Reuse the template directly (hidden
	-- by default so no extra clone needed).
	local spouseTpl = Minimap.wtMinimapMapLayer:GetChildChecked( "MinimapSpouseDot", false )
	if spouseTpl then
		spouseTpl:Show(false)
		spouseTpl:SetBackgroundColor(SPOUSE_DOT_PINK)  -- D7: constant colour, set once
		Minimap.wtMinimapSpouseDot = spouseTpl
	end
end

local function projectToMapLayer( geodata, posX, posY )
	if not geodata or not geodata.width or geodata.width <= 0 then return nil end
	local relX = (posX - geodata.x) / geodata.width
	local relY = (posY - geodata.y) / geodata.height
	local scale = minimapPxPerM()
	local layerW = scale * geodata.width
	local layerH = scale * geodata.height
	return relX * layerW, (1 - relY) * layerH, layerW, layerH
end

-- Per-widget placement cache: a stationary party member / POI dot would
-- otherwise allocate a new placement table every refresh. Weak keys so the
-- cache entry drops when its widget is destroyed.
local _placeCache = setmetatable( {}, { __mode = "k" } )

local function placeChildInLayer( w, x, y, sizeX, sizeY )
	if not w then return end
	local nx, ny = x - sizeX / 2, y - sizeY / 2
	local c = _placeCache[ w ]
	if c and c.x == nx and c.y == ny and c.w == sizeX and c.h == sizeY then
		return
	end
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	p.posX, p.posY         = nx, ny
	p.sizeX, p.sizeY       = sizeX, sizeY
	p.highPosX, p.highPosY = 0, 0
	w:SetPlacementPlain(p)
	if c then
		c.x, c.y, c.w, c.h = nx, ny, sizeX, sizeY
	else
		_placeCache[ w ] = { x = nx, y = ny, w = sizeX, h = sizeY }
	end
end

-- D7: per-dot last Show() state so a steady party/spouse dot (shown or hidden)
-- costs one comparison per 10Hz tick instead of a Show() C-call. Weak-keyed so a
-- destroyed dot's flag is collectable (mirrors _placeCache / refreshAbsorb.c.shown).
-- EVERY Show(true/false) site for these dots — including the settings-disabled hide
-- branches in refreshMinimap — must route through here to keep the flag in sync (a
-- raw Show(false) would strand the flag true and make the next Show(true) a no-op).
local _dotShown = setmetatable( {}, { __mode = "k" } )
local function showDot( w, on )
	if not w then return end
	if _dotShown[ w ] ~= on then
		_dotShown[ w ] = on
		w:Show(on)
	end
end

function Minimap.RecomputeMinimapZone( retry )
	if not Minimap.wtMinimapMapLayer then return end
	local zoneInfo = cartographer.GetCurrentZoneInfo()
	if not zoneInfo or not zoneInfo.zonesMapId then return end
	local mapInfo = cartographer.GetZonesMapInfo(zoneInfo.zonesMapId)
	local geodata = cartographer.GetMapGeodata(zoneInfo.zonesMapId)
	if not mapInfo or not geodata then return end

	-- Some zones have valid coordinates long before they have a texture.
	-- Keep polling the map, but do not rebuild all three marker layers on
	-- every retry. A new texture, projection or explicit request still wins.
	local old = Minimap.minimapState.geodata
	local scale = minimapPxPerM()
	if retry and not mapInfo.texture and old and zoneInfo.zonesMapId == Minimap.minimapState.zonesMapId
		and old.x == geodata.x and old.y == geodata.y and old.width == geodata.width
		and old.height == geodata.height and Minimap.minimapState.projectedScale == scale then return end
	Minimap.minimapState.projectedScale = scale

	-- Force a re-apply attempt below; refreshMinimap polls textureApplied
	-- and re-calls this function until cartographer has the texture ready.
	Minimap.minimapState.textureApplied = false
	Minimap.minimapState.zonesMapId     = zoneInfo.zonesMapId
	Minimap.minimapState.geodata        = geodata
	-- Projection changed (new zone or zoom level) — quest/SOS markers must
	-- re-project against the new geodata on the next refresh.
	_questDirty = true
	_sosDirty   = true

	local layerW = scale * geodata.width
	local layerH = scale * geodata.height
	local p = Minimap.wtMinimapMapLayer:GetPlacementPlain()
	if type( p ) == "table" then
		p.sizeX, p.sizeY       = layerW, layerH
		p.highPosX, p.highPosY = 0, 0
		Minimap.wtMinimapMapLayer:SetPlacementPlain(p)
	end
	if mapInfo.texture then
		Minimap.wtMinimapMapLayer:SetBackgroundTexture(mapInfo.texture)
		Minimap.minimapState.textureApplied = true
	end

	for n = 1, 16 do
		local d = Minimap.wtMinimapPOIDots[ n ]
		if d then d:Show(false) end
	end
	local poiSlot = 1
	local markers = cartographer.GetMapMarkers(zoneInfo.zonesMapId)
	if type( markers ) == "table" then
		for _, markerId in pairs( markers ) do
			if poiSlot > 16 then break end
			local mInfo = cartographer.GetMarkerInfo(markerId)
			local mObjs = cartographer.GetMapMarkerObjects(zoneInfo.zonesMapId, markerId)
			if mInfo and type( mObjs ) == "table" then
				for i = 0, 99 do
					local entry = mObjs[ i ]
					if not entry then break end
					if poiSlot > 16 then break end
					if entry.pos then
						local x, y = projectToMapLayer( geodata, entry.pos.posX, entry.pos.posY )
						if x then
							local d = Minimap.wtMinimapPOIDots[ poiSlot ]
							placeChildInLayer( d, x, y, 12, 12 )
							if mInfo.image then
								d:SetBackgroundTexture(mInfo.image)
							end
							d:Show(true)
							poiSlot = poiSlot + 1
						end
					end
				end
			end
		end
	end
	-- Remember how many POI dots are live so the per-tick refresh can re-show
	-- them when the user toggles showMinimapPOI back on without forcing a full
	-- zone recompute.
	Minimap.minimapState.poiActiveCount = poiSlot - 1
	-- recompute just Show(true)'d the active dots itself; force the per-tick
	-- re-assert loop to re-sync to the new count (and re-hide if toggled off).
	Minimap.minimapState.poiTickN = nil
end

local _lastPanX, _lastPanY, _lastPanW, _lastPanH
local function updateMinimapPan( pos )
	if not Minimap.wtMinimapMapLayer or not Minimap.minimapState.geodata then return end
	if not pos then return end
	local ax, ay, layerW, layerH = projectToMapLayer( Minimap.minimapState.geodata, pos.posX, pos.posY )
	if not ax then return end
	local nx = (minimapClipW() / 2) - ax
	local ny = (minimapClipH() / 2) - ay
	-- Cheapest possible no-op: standing still means identical projection
	-- four ticks per second. Skip GetPlacementPlain too (allocates a table).
	if nx == _lastPanX and ny == _lastPanY and layerW == _lastPanW and layerH == _lastPanH then
		return
	end
	_lastPanX, _lastPanY, _lastPanW, _lastPanH = nx, ny, layerW, layerH
	local p = Minimap.wtMinimapMapLayer:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	p.posX = nx
	p.posY = ny
	p.sizeX, p.sizeY       = layerW, layerH
	p.highPosX, p.highPosY = 0, 0
	Minimap.wtMinimapMapLayer:SetPlacementPlain(p)
end

-- The (sub)zone label changes on EVENT_AVATAR_ZONE_CHANGED and
-- EVENT_AVATAR_CLIENT_ZONE_CHANGED (subzones); both drop it here. Between them
-- it is re-read at most once a second as a safety net, instead of a
-- GetCurrentZoneInfo + FromWString on every 100 ms tick.
local _zoneLabel, _zoneLabelMs = nil, nil
local function zoneLabel( nowMs )
	if _zoneLabel ~= nil and _zoneLabelMs and (nowMs - _zoneLabelMs) < 1000 then
		return _zoneLabel
	end
	local zoneInfo = cartographer.GetCurrentZoneInfo()
	local label = "?"
	if zoneInfo then
		local sub = zoneInfo.subZoneName and userMods.FromWString( zoneInfo.subZoneName ) or ""
		if sub ~= "" then
			label = sub
		elseif zoneInfo.zoneName then
			label = userMods.FromWString( zoneInfo.zoneName ) or "?"
		end
	end
	_zoneLabel, _zoneLabelMs = label, nowMs
	return label
end

local _lastHeaderTxt, _lastHx, _lastHy, _lastHlabel
local function updateMinimapHeader( pos, nowMs )
	if not Minimap.wtMinimapHeader then return end
	local label = zoneLabel( nowMs )
	local x = pos and pos.posX or 0
	local y = pos and pos.posY or 0
	-- (x, label, y) are the only inputs to the format; when all three are
	-- unchanged (player standing still — GetPos returns identical floats) the
	-- output is identical too, so skip string.format entirely. Moving still
	-- formats, but the ToWString + SetVal below is gated on the result string.
	if x == _lastHx and y == _lastHy and label == _lastHlabel then return end
	_lastHx, _lastHy, _lastHlabel = x, y, label
	local txt = string.format( "%.1f | %s | %.1f", x, label, y )
	if txt == _lastHeaderTxt then return end
	_lastHeaderTxt = txt
	Minimap.wtMinimapHeader:SetVal("text", userMods.ToWString( txt ))
end

-- Footer is split into two widgets so neither jitters when content length
-- changes: FPS left-anchored, time right-anchored (see MinimapFooter*.txt).
-- We additionally throttle this update to 1Hz — refreshMinimap runs at 10Hz
-- to keep the avatar arrow / pan smooth, but FPS doesn't need that fast a
-- redraw and it's the most-noticeable digit churn.
local _lastFooterMs = 0
local _lastFpsTxt, _lastTimeTxt
local function updateMinimapFooter( nowMs )
	if (nowMs - _lastFooterMs) < 1000 then return end
	_lastFooterMs = nowMs
	-- LuaFullDateTime (server time in the client's timezone); the old
	-- mission.GetGlobalDateTimeMs is not on the live client and threw here,
	-- aborting OnFrame before the 500ms block (frozen datatexts, unbound
	-- target/player aura bars).
	local dt = mission.GetGlobalDateTime()
	local hh, mm, ss = 0, 0, 0
	if type( dt ) == "table" then
		hh, mm, ss = dt.h or 0, dt.min or 0, dt.s or 0
	end
	local fpsData = common.GetFPSData()
	local fps = 0
	if fpsData and fpsData.instant then
		fps = math.floor( fpsData.instant + 0.5 )
	end
	-- Cache the formatted strings: FPS often holds steady, and the time
	-- string only changes on second boundaries. Skip the ToWString + SetVal
	-- when the new value matches what's already on screen.
	if Minimap.wtMinimapFooter then
		local txt = string.format( "FPS:%d", fps )
		if txt ~= _lastFpsTxt then
			_lastFpsTxt = txt
			Minimap.wtMinimapFooter:SetVal("text", userMods.ToWString( txt ))
		end
	end
	if Minimap.wtMinimapFooterTime then
		local txt = string.format( "%02d:%02d:%02d", hh, mm, ss )
		if txt ~= _lastTimeTxt then
			_lastTimeTxt = txt
			Minimap.wtMinimapFooterTime:SetVal("text", userMods.ToWString( txt ))
		end
	end
end

-- Rotate the avatar-arrow widget to match avatar yaw (radians).
-- Allods: avatar.GetDir() -> yaw radians, EVENT_AVATAR_DIR_CHANGED for updates.
-- PlayRotationEffect(curAngle, newAngle, durationMs, easing) animates rotation.
-- The Universe arrow texture has its tip pointing RIGHT (east, 0 rad in screen
-- space), but avatar.GetDir() == 0 means the avatar faces "north" on the map.
-- Subtract π/2 so 0 rad maps to "tip up" (north) instead of "tip right" (east).
local ARROW_ROTATION_OFFSET = -math.pi / 2
-- Yaw at which the arrow was last OBSERVED to have reached its target. While it
-- equals the live avatar.GetDir(), the widget is provably still at that heading
-- (nothing but this function ever rotates the arrow), so the per-tick GetRotation
-- + angle compare below can't issue a new effect — skip them. Cleared the instant
-- an effect is launched, so any turn (even a rapid there-and-back mid-animation)
-- runs the full compare exactly as before; this only elides work on a settled arrow.
local _arrowSettledDir
local function updateMinimapArrow()
	if not Minimap.wtMinimapArrow then return end
	local dir = avatar.GetDir()
	if type( dir ) ~= "number" then return end
	if dir == _arrowSettledDir then return end
	local target = dir + ARROW_ROTATION_OFFSET
	local cur = Minimap.wtMinimapArrow:GetRotation() or 0
	if math.abs( cur - target ) < 0.01 then
		_arrowSettledDir = dir
		return
	end
	_arrowSettledDir = nil
	Minimap.wtMinimapArrow:PlayRotationEffect(cur, target, 150, EA_MONOTONOUS_INCREASE)
end

-- The 100 ms refresh turns the arrow too; the event makes a turn show at once.
-- Same gates as the refresh: nothing while hidden, replaced by the stock map,
-- or before the avatar is in the world (avatar.GetDir throws then).
function Minimap.OnAvatarDirChanged( _params )
	if E.Visibility.uiHidden or not Minimap.wtMinimap then return end
	if Config.profile and Config.profile.useStockMinimap then return end
	if not avatar.IsExist() then return end
	updateMinimapArrow()
end

local function updateMinimapPartyDots()
	if not Minimap.minimapState.geodata then return end
	for n = 1, E.Roster.PARTY_SLOTS do
		local d = Minimap.wtMinimapPartyDots[ n ]
		if d then
			local m  = E.Roster.partyMembers[ n ]
			local id = m and m.id or nil
			local pos = id and object.IsExist( id ) and object.GetPos(id) or nil
			if pos then
				local x, y = projectToMapLayer( Minimap.minimapState.geodata, pos.posX, pos.posY )
				if x then
					placeChildInLayer( d, x, y, 8, 8 )  -- colour set once at bind (D7)
					showDot( d, true )
				else
					showDot( d, false )
				end
			else
				showDot( d, false )
			end
		end
	end
end

-- SOS markers come from cartographer.GetSosObjects() — same-faction firework
-- calls. Each has a position in `current` zone or a sibling map; we only render
-- those whose zonesMapId matches the player's current zone (cross-zone display
-- needs separate UI we don't have yet).
local function updateMinimapSosDots()
	if not Minimap.minimapState.geodata or not Minimap.minimapState.zonesMapId then return end
	local list = cartographer.GetSosObjects()
	local rendered = 0
	if type( list ) == "table" then
		for i = 1, #list do
			if rendered >= Minimap.MINIMAP_SOS_DOTS then break end
			local info = cartographer.GetSosInfo(list[ i ])
			if info and info.position and info.zonesMapId == Minimap.minimapState.zonesMapId then
				local d = Minimap.wtMinimapSosDots[ rendered + 1 ]
				if d then
					local x, y = projectToMapLayer( Minimap.minimapState.geodata, info.position.posX, info.position.posY )
					if x then
						placeChildInLayer( d, x, y, 10, 10 )
						d:SetBackgroundColor(SOS_DOT_RED)
						d:Show(true)
						rendered = rendered + 1
					end
				end
			end
		end
	end
	for n = rendered + 1, Minimap.MINIMAP_SOS_DOTS do
		local d = Minimap.wtMinimapSosDots[ n ]
		if d then d:Show(false) end
	end
end

-- Spouse: family.GetSpouseId on the player returns the spouse's ObjectId;
-- object.GetPos is allowed for detectable units, which covers the spouse when
-- they're in the same zone as the player. Cross-zone position isn't available
-- through this path so we just hide the dot in that case.
local _avatarId  -- cached on first call; avatar.GetId is stable per session
local function updateMinimapSpouseDot()
	local d = Minimap.wtMinimapSpouseDot
	if not d or not Minimap.minimapState.geodata then return end
	_avatarId = _avatarId or avatar.GetId()
	if not _avatarId or not family.IsExist(_avatarId) then
		showDot( d, false ); return
	end
	local spouseId = family.GetSpouseId(_avatarId)
	if not spouseId or not object.IsExist(spouseId) then
		showDot( d, false ); return
	end
	local pos = object.GetPos(spouseId)
	if not pos then showDot( d, false ); return end
	local x, y = projectToMapLayer( Minimap.minimapState.geodata, pos.posX, pos.posY )
	if not x then showDot( d, false ); return end
	placeChildInLayer( d, x, y, 9, 9 )  -- colour set once at bind (D7)
	showDot( d, true )
end

-- Quest markers: walk the player's quest book and render each objective's
-- locations (in-progress) or the questgiver's returnLocation (ready-to-return).
-- Stock pattern (ScriptQuestBookExtension.lua): instead of comparing the
-- location's recorded zonesMapId to the current zone (the engine uses
-- different ids for canonical-vs-instanced versions of the same allod), ask
-- the engine for a per-quest / per-objective Geodata projected to OUR
-- current zone. If it returns nil for a slot, the location can't be drawn
-- here. If it returns a Geodata, use that to project — its width/height/
-- origin already match the current zone's texture, so projectToMapLayer
-- handles it without further translation.
local function updateMinimapQuestDots()
	if not Minimap.minimapState.geodata or not Minimap.minimapState.zonesMapId then return end
	local zoneId   = Minimap.minimapState.zonesMapId
	---@cast zoneId -nil
	local rendered = 0
	local function placeWithGeo( geo, loc, color )
		if rendered >= Minimap.MINIMAP_QUEST_DOTS then return end
		if not geo or not loc or not loc.position then return end
		local d = Minimap.wtMinimapQuestDots[ rendered + 1 ]
		if not d then return end
		local x, y = projectToMapLayer( geo, loc.position.posX, loc.position.posY )
		if not x then return end
		placeChildInLayer( d, x, y, 8, 8 )
		d:SetBackgroundColor(color)
		d:Show(true)
		rendered = rendered + 1
	end
	local quests = avatar.GetQuestBook()
	if type( quests ) == "table" then
		for _, qid in pairs( quests ) do
			if rendered >= Minimap.MINIMAP_QUEST_DOTS then break end
			local progress = avatar.GetQuestProgress(qid)
			if progress then
				if progress.state == QUEST_READY_TO_RETURN and progress.returnLocation then
					local qg = cartographer.GetQuestGeodata(qid, zoneId)
					if qg and qg.returnGeodata then
						placeWithGeo( qg.returnGeodata, progress.returnLocation, QUEST_RETURN_GREEN )
					end
				elseif progress.state == QUEST_IN_PROGRESS and type( progress.objectives ) == "table" then
					for _, oid in pairs( progress.objectives ) do
						if rendered >= Minimap.MINIMAP_QUEST_DOTS then break end
						local info = oid and avatar.GetQuestObjectiveInfo(oid) or nil
						local incomplete = info and info.progress
							and info.required
							and info.progress < info.required
						local visible = info and (not info.isInternal or info.alwaysShowMarker)
						if info and incomplete and visible and type( info.locations ) == "table" then
							-- Engine returns a table of per-location Geodatas, sparse:
							-- only entries that project onto the current zone are non-nil.
							-- Iterating geos (not locations) automatically filters cross-
							-- zone points without a brittle id equality check.
							-- см. docs/lua-exceptions.md#8
							---@diagnostic disable-next-line: param-type-mismatch
							local geos = cartographer.GetQuestObjectiveGeodata(oid, zoneId)
							if type( geos ) == "table" then
								for idx, geo in pairs( geos ) do
									if rendered >= Minimap.MINIMAP_QUEST_DOTS then break end
									local loc = geo and info.locations[ idx ] or nil
									if loc then placeWithGeo( geo, loc, QUEST_DOT_GOLD ) end
								end
							end
						end
					end
				end
			end
		end
	end
	for n = rendered + 1, Minimap.MINIMAP_QUEST_DOTS do
		local d = Minimap.wtMinimapQuestDots[ n ]
		if d then d:Show(false) end
	end
end

-- Map-layer opacity slider (Universe-style). Modulate the alpha of
-- MinimapMapLayer's background, which is what carries the map texture.
local _lastMapAlpha
local function applyMinimapMapAlpha()
	if not Minimap.wtMinimapMapLayer or not Config.profile then return end
	local a = Config.profile.minimapMapAlpha
	if type( a ) ~= "number" then a = 1.0 end
	if a == _lastMapAlpha then return end
	_lastMapAlpha = a
	Minimap.wtMinimapMapLayer:SetBackgroundColor({ r = 1.0, g = 1.0, b = 1.0, a = a })
end

-- Apply size from settings.minimapSize (the MAP-AREA size, square).
-- Total panel height = mapSize + 24 (header) + 20 (footer) so BG covers them too.
local HEADER_PX, FOOTER_PX = 24, 20
local _lastMinimapSize
local function applyMinimapSize()
	if not Minimap.wtMinimap or not Config.profile then return end
	local s = Config.profile.minimapSize or 200
	-- minimapSize only changes via the config stepper; skip the ~7
	-- GetPlacementPlain + SetPlacementPlain pairs on every 10Hz refresh tick
	-- when it hasn't moved. Mirrors the _lastPan / _lastHeaderTxt guards below.
	if s == _lastMinimapSize then return end
	_lastMinimapSize = s
	local totalH = s + HEADER_PX + FOOTER_PX
	local p = Minimap.wtMinimap:GetPlacementPlain()
	if type( p ) == "table" then
		p.sizeX, p.sizeY = s, totalH
		Minimap.wtMinimap:SetPlacementPlain(p)
	end
	-- Reposition footer + zoom buttons to bottom-relative coordinates.
	local function setY( w, y, h )
		if not w then return end
		local pl = w:GetPlacementPlain()
		if type( pl ) ~= "table" then return end
		pl.posY, pl.highPosY = y, y
		if h then pl.sizeY = h end
		w:SetPlacementPlain(pl)
	end
	-- MinimapClip occupies the middle map area
	if Minimap.wtMinimapClip then setY( Minimap.wtMinimapClip, HEADER_PX, s ) end
	-- Footer text just below the clip (FPS left, time right)
	if Minimap.wtMinimapFooter     then setY( Minimap.wtMinimapFooter,     HEADER_PX + s, FOOTER_PX ) end
	if Minimap.wtMinimapFooterTime then setY( Minimap.wtMinimapFooterTime, HEADER_PX + s, FOOTER_PX ) end
	-- Zoom buttons stack vertically near bottom-right of map area
	if Minimap.wtMinimapZoomIn  then setY( Minimap.wtMinimapZoomIn,  HEADER_PX + s - 36, 16 ) end
	if Minimap.wtMinimapZoomOut then setY( Minimap.wtMinimapZoomOut, HEADER_PX + s - 18, 16 ) end
end

-- The footer's shown state; only refreshMinimap shows or hides the two footer
-- widgets, and it used to Show them on every 100 ms tick.
local _footerShown = nil

-- nowMs: the frame's clock from the periodic slice (Init.lua); other callers
-- pass nothing and the clock is read here.
function Minimap.RefreshMinimap( nowMs )
	if E.Visibility.uiHidden or not Minimap.wtMinimap then return end
	nowMs = nowMs or common.GetAbsTimeMs()
	if Config.profile and Config.profile.useStockMinimap then
		Minimap.wtMinimap:Show(false); return
	end
	if not Minimap.wtMinimap:IsVisible() then
		Minimap.wtMinimap:Show(true)
	end
	-- Cartographer can be slow to populate texture/geodata on first login or
	-- right after a zone change. Retry recomputeMinimapZone every tick (100ms)
	-- until SetBackgroundTexture succeeds — otherwise the map area stays blank
	-- until the user clicks a zoom button (which triggers recompute manually).
	if not Minimap.minimapState.textureApplied then
		Minimap.RecomputeMinimapZone( true )
	end
	applyMinimapSize()
	-- The avatar / world position APIs (avatar.GetPos/GetDir, family.*,
	-- object.GetPos) throw a C-side "GMUIHelper::IGMSystem not found" while the
	-- player isn't fully in-world (loading screen, zone/instance transition).
	-- The calls are direct now (no catch), so an early one would error outright.
	-- Gate all avatar/world-dependent updates on avatar.IsExist() so the map
	-- stays quiet until the player exists; the footer (FPS/clock) needs no
	-- avatar and keeps updating.
	local footerOn = Config.profile.showMinimapFooter ~= false
	if _footerShown ~= footerOn then
		_footerShown = footerOn
		if Minimap.wtMinimapFooter     then Minimap.wtMinimapFooter:Show(footerOn) end
		if Minimap.wtMinimapFooterTime then Minimap.wtMinimapFooterTime:Show(footerOn) end
	end
	if footerOn then updateMinimapFooter( nowMs ) end
	if not (avatar.IsExist() and true) then applyMinimapMapAlpha(); return end
	-- D8: avatar.GetPos() is a C-bridge call; read it once per tick and hand the
	-- same table to both the header and the pan (they previously fetched it
	-- independently in the same tick).
	local pos = avatar.GetPos()
	updateMinimapHeader( pos, nowMs )
	updateMinimapPan( pos )
	updateMinimapArrow()
	if Config.profile.showMinimapPartyDots ~= false then
		updateMinimapPartyDots()
	elseif Minimap.wtMinimapMapLayer then
		-- hide all party dots (routed through showDot so their per-dot flags stay
		-- in sync — a raw Show(false) would make re-enabling skip Show(true); D7)
		for i = 1, Minimap.MINIMAP_PARTY_DOTS do
			local d = Minimap.wtMinimapPartyDots and Minimap.wtMinimapPartyDots[ i ]
			if d then showDot( d, false ) end
		end
	end
	if Config.profile.showMinimapPOI ~= false then
		-- Re-assert visibility of the dots recomputeMinimapZone placed (which
		-- already Show(true)s them). Their positions/count only change on a
		-- zone/zoom recompute (which nils poiTickN) or a POI-toggle flip, so the
		-- steady state is one comparison instead of a Show(true) sweep per tick.
		local n = Minimap.minimapState.poiActiveCount or 0
		if Minimap.minimapState.poiTickN ~= n then
			for i = 1, n do
				local d = Minimap.wtMinimapPOIDots[ i ]
				if d then d:Show(true) end
			end
			Minimap.minimapState.poiTickN = n
		end
	elseif Minimap.wtMinimapPOIDots then
		if Minimap.minimapState.poiTickN ~= 0 then
			for _, dot in ipairs( Minimap.wtMinimapPOIDots ) do dot:Show(false) end
			Minimap.minimapState.poiTickN = 0
		end
	end
	-- SOS / quest dots only rebuild when dirty (event-driven or zone/zoom),
	-- never per-tick — see the _questDirty/_sosDirty note up top.
	if Config.profile.showMinimapSos ~= false then
		if _sosDirty then updateMinimapSosDots(); _sosDirty = false end
	else
		if not _sosDirty then  -- hide once, then stay quiet until re-enabled
			for i = 1, Minimap.MINIMAP_SOS_DOTS do
				local d = Minimap.wtMinimapSosDots and Minimap.wtMinimapSosDots[ i ]
				if d then d:Show(false) end
			end
		end
		_sosDirty = true  -- re-enabling rebuilds from scratch
	end
	if Config.profile.showMinimapSpouse ~= false then
		updateMinimapSpouseDot()
	elseif Minimap.wtMinimapSpouseDot then
		showDot( Minimap.wtMinimapSpouseDot, false )
	end
	if Config.profile.showMinimapQuests ~= false then
		if _questDirty then updateMinimapQuestDots(); _questDirty = false end
	else
		if not _questDirty then
			for i = 1, Minimap.MINIMAP_QUEST_DOTS do
				local d = Minimap.wtMinimapQuestDots and Minimap.wtMinimapQuestDots[ i ]
				if d then d:Show(false) end
			end
		end
		_questDirty = true
	end
	applyMinimapMapAlpha()
end

function Minimap.OnAvatarZoneChanged( _params ) _zoneLabel = nil; Minimap.RecomputeMinimapZone(); Minimap.RefreshMinimap() end
-- A subzone boundary (client-side zones): the header label is stale.
function Minimap.OnAvatarClientZoneChanged( _params ) _zoneLabel = nil end
-- Party and spouse dots follow the 100 ms refresh, which re-reads every
-- position anyway. The position events used to redraw all of them again on
-- top of it — and past the settings: with the dots switched off, a party
-- member moving showed them again until the next refresh hid them.
-- Events just mark dirty; the next refresh tick does the actual rebuild so
-- a burst of quest/SOS events coalesces into a single re-projection.
function Minimap.OnSosChanged( _params )         _sosDirty   = true        end
function Minimap.OnQuestChanged( _params )       _questDirty = true        end

local function cycleZoom( delta )
	local cur = Minimap.minimapState.radiusM or 100
	local idx = 1
	for i, v in ipairs( MINIMAP_ZOOM_LEVELS ) do
		if v == cur then idx = i; break end
	end
	idx = math.max( 1, math.min( #MINIMAP_ZOOM_LEVELS, idx + delta ) )
	Minimap.minimapState.radiusM = MINIMAP_ZOOM_LEVELS[ idx ]
	Minimap.RecomputeMinimapZone()
	Minimap.RefreshMinimap()
end
function Minimap.OnReactionMuiMinimapZoomIn(  p ) if p and p.active then cycleZoom( -1 ) end end
function Minimap.OnReactionMuiMinimapZoomOut( p ) if p and p.active then cycleZoom(  1 ) end end
