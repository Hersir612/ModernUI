-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars
local ClassBar = E.ClassBar
local Config = E.Config
local DataBars = E.DataBars
local Fixators = E.Fixators
local Group = E.Group
local Player = E.Player
local Target = E.Target
local Widgets = E.Widgets

-- ModernUI adapter for LibMovers-Allods. LibDnD still handles raw frame handles
-- and dialogs. Only the registered frames and overlay HUD belong to a profile.
local mode
local registered = {}
local byId = {}
local links = {}
local layoutClass
local session
local directDragId, nextAnchorRefresh
local HUD_KEY = "DnD:ModernUI.FixatorsHud"
local ANCHORS_KEY = "MoverAnchors"
local OPTIONS_KEYS = { grid = "fixGridSize", line = "fixLineWidth", sticky = "fixSticky", distance = "fixSnapDist" }
-- Parent point followed by child point, as fractions of each rectangle.
local SIDES = {
	top = { 0.5, 0, 0.5, 1 }, bottom = { 0.5, 1, 0.5, 0 },
	left = { 0, 0.5, 1, 0.5 }, right = { 1, 0.5, 0, 0.5 },
}

local OPTIONS = {
	PlayerName       = { cat = "unitframes", tab = "single",  unit = "player" },
	TargetName       = { cat = "unitframes", tab = "single",  unit = "target" },
	PetName          = { cat = "unitframes", tab = "single",  unit = "pet"    },
	ToTName          = { cat = "unitframes", tab = "single",  unit = "tot"    },
	PartyName1       = { cat = "unitframes", tab = "group"                    },
	RaidName1        = { cat = "unitframes", tab = "group"                    },
	PlayerBuffsFrame = { cat = "unitframes", tab = "general"                  },
	TargetBuffsFrame = { cat = "unitframes", tab = "general"                  },
	PlayerCastBar    = { cat = "unitframes", tab = "cast"                     },
	TargetCastBar    = { cat = "unitframes", tab = "cast"                     },
	MinimapHeader    = { cat = "maps",       tab = "minimap"                  },
	ClassBar         = { cat = "classPanels" },
	BardBuffsFrame   = { cat = "classPanels", class = "BARD" },
	ExpBar           = { cat = "databars",   tab = "exp"                      },
	RepBar           = { cat = "databars",   tab = "rep"                      },
	SparkBar         = { cat = "databars",   tab = "spark"                    },
	DataTexts        = { cat = "datatexts",  tab = "general"                  },
}


local function position(p)
	return { posX = p.posX, posY = p.posY, highPosX = p.highPosX, highPosY = p.highPosY }
end

local function samePoint(a, b)
	return type(a) == "table" and type(b) == "table" and a.posX == b.posX and a.posY == b.posY
end

local function applyPosition(widget, saved)
	if not widget:IsValid() then return end
	local p = widget:GetPlacementPlain()
	p.posX, p.posY, p.highPosX, p.highPosY = saved.posX, saved.posY, saved.highPosX or 0, saved.highPosY or 0
	widget:SetPlacementPlain(p)
end

local function placementRect(widget, p)
	-- LibMovers converts physical pixels to virtual units when placing its overlay.
	local rect = widget.GetRealRect and widget:GetRealRect()
	if rect and rect.x2 > rect.x1 and rect.y2 > rect.y1 then
		return { x = rect.x1, y = rect.y1, w = rect.x2 - rect.x1, h = rect.y2 - rect.y1 }
	end
	return { x = p.posX, y = p.posY, w = p.sizeX, h = p.sizeY }
end

local function move(widget, p, x, y)
	if p.posX == x and p.posY == y then return end
	p.highPosX = (p.highPosX or 0) - (x - p.posX)
	p.highPosY = (p.highPosY or 0) - (y - p.posY)
	p.posX, p.posY = x, y
	widget:SetPlacementPlain(p)
end

local function anchorOrigin(child, parent, side)
	local point = SIDES[side]
	return parent.posX + parent.sizeX * point[1] - child.sizeX * point[3],
		parent.posY + parent.sizeY * point[2] - child.sizeY * point[4]
end

local function createsCycle(id, parent, graph, alternate)
	local seen = { [id] = true }
	while parent do
		if seen[parent] then return true end
		seen[parent] = true
		local link = parent == "ClassBar" and alternate or graph[parent]
		parent = link and link.parent
	end
	return false
end

local function finite(n)
	return type(n) == "number" and n > -math.huge and n < math.huge
end

local function loadLinks(saved)
	local graph = {}
	if type(saved) ~= "table" then return graph end
	for id, link in pairs(saved) do
		if type(id) == "string" and type(link) == "table" and type(link.parent) == "string"
			and SIDES[link.side] and finite(link.x) and finite(link.y) then
			graph[id] = link
		end
	end
	local valid = {}
	for id, link in pairs(graph) do
		if not createsCycle(id, link.parent, graph) then valid[id] = link end
	end
	return valid
end

-- Only ClassBar has a class-specific parent. All other links must be
-- valid with each saved ClassBar parent as well as with the current draft.
local function conflicts(id, parent)
	if createsCycle(id, parent, links) then return true end
	if id == "ClassBar" or not layoutClass then return false end
	local saved = Config.profile.moverLayout[ANCHORS_KEY]
	if type(saved) ~= "table" then return false end
	for class in pairs(Config.classResources) do
		local alternate = saved[Config.ClassLayoutKey("ClassBar", class)]
		if class ~= layoutClass and type(alternate) == "table" and createsCycle(id, parent, links, alternate) then
			return true
		end
	end
	return false
end

local function setAnchor(id, parent, side)
	if not parent then links[id] = nil; return end
	local child, target = byId[id], byId[parent]
	if not child or not target or not SIDES[side] or conflicts(id, parent) then return end
	if not child.widget:IsValid() or not target.widget:IsValid() then return end
	local p = child.widget:GetPlacementPlain()
	local x, y = anchorOrigin(p, target.widget:GetPlacementPlain(), side)
	links[id] = { parent = parent, side = side, x = p.posX - x, y = p.posY - y }
end

local function followAnchors(except, recovery, sw, sh)
	except = except or directDragId or (mode and mode:GetDragId())
	-- A resized frame need not have an anchor. While editing, update every
	-- handle, but let LibMovers own the drag preview until drop or cancel.
	local targets = recovery or (session and not except and byId) or links
	if not next(targets) then return end
	local placements = {}
	local function resolve(id)
		if placements[id] ~= nil then return placements[id] end
		local entry = byId[id]
		if not entry or not entry.widget:IsValid() then
			placements[id] = false
			return false
		end
		local p = entry.widget:GetPlacementPlain()
		local link = links[id]
		local parent = link and id ~= except and resolve(link.parent)
		if parent then
			local x, y = anchorOrigin(p, parent, link.side)
			move(entry.widget, p, math.floor(x + link.x + 0.5), math.floor(y + link.y + 0.5))
		end
		-- All mover placements use LOW_ABS. A linked parent has already
		-- been recovered by resolve(), so adjust only a still-lost child.
		local dest = recovery and recovery[id]
		if dest and (p.posX >= sw or p.posY >= sh or p.posX + p.sizeX <= 0 or p.posY + p.sizeY <= 0) then
			move(entry.widget, p, dest.x, dest.y)
			if parent then setAnchor(id, link.parent, link.side) end
		end
		placements[id] = p
		if mode and mode:IsActive() and id ~= except then mode:UpdateRect(id, placementRect(entry.widget, p)) end
		return p
	end
	for id in pairs(targets) do resolve(id) end
end

local function anchorChoices(id)
	local names, order = {}, {}
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() and not conflicts(id, entry.target.id) then
			local candidate = entry.target.id
			names[candidate] = entry.target.label
			order[#order + 1] = candidate
		end
	end
	return names, order
end

-- Keep the physical screen size with each committed position. Dragging
-- one frame at another resolution must not reinterpret all the others.
local screenWidth, screenHeight
local function rememberSize(p, sw, sh)
	if p and sw and sh and sw > 0 and sh > 0 then p.sw, p.sh = sw, sh end
end

local function writeLayout(writes, writeLinks)
	if not next(writes) and not writeLinks then return end
	local store = Config.profile.moverLayout
	local screen = common.GetPosConverterParams()
	for key, value in pairs(writes) do
		if screen and key ~= HUD_KEY then rememberSize(value, screen.realSizeX, screen.realSizeY) end
		store[key] = value or nil
	end
	if writeLinks then
		local saved = E.Formatting.DeepCopy(links)
		if layoutClass then
			for id, link in pairs(store[ANCHORS_KEY] or {}) do
				if type(id) == "string" and id:match("^ClassBar%.") then saved[id] = link end
			end
			saved[Config.ClassLayoutKey("ClassBar", layoutClass)] = saved.ClassBar
			saved.ClassBar = nil
		end
		store[ANCHORS_KEY] = next(saved) and saved or nil
	end
	Config.SaveSettings(true)
end

local function saveLinkedPositions(writes)
	for id in pairs(links) do
		local entry = byId[id]
		if entry and entry.widget:IsValid() then
			writes[entry.key] = position(entry.widget:GetPlacementPlain())
		end
	end
end

local function commitFrame(entry)
	local id = entry.target.id
	local link = links[id]
	if link then setAnchor(id, link.parent, link.side) end
	followAnchors()
	local saved = position(entry.widget:GetPlacementPlain())
	if session then session.writes[entry.key] = saved; return end
	local writes = { [entry.key] = saved }
	saveLinkedPositions(writes)
	writeLayout(writes, link ~= nil)
end

local function beginSession()
	if Group.GroupToolsEditMode then Group.GroupToolsEditMode(true) end
	local before = {}
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() then before[entry] = position(entry.widget:GetPlacementPlain()) end
	end
	session = { before = before, links = links, writes = {} }
	links = E.Formatting.DeepCopy(links)
end

local function editAnchor(id, parent, side)
	local old = links[id]
	setAnchor(id, parent, side)
	if old ~= links[id] then
		local entry = byId[id]
		if entry and entry.widget:IsValid() then
			session.writes[entry.key] = position(entry.widget:GetPlacementPlain())
		end
	end
end

local function finishSession(apply)
	if Group.GroupToolsEditMode then Group.GroupToolsEditMode(false) end
	local pending = session
	session = nil
	if not apply then
		links = pending.links
		for entry, p in pairs(pending.before) do applyPosition(entry.widget, p) end
		followAnchors()
		return
	end
	local linksChanged = false
	for id, link in pairs(links) do
		local old = pending.links[id]
		if not old or old.parent ~= link.parent or old.side ~= link.side or old.x ~= link.x or old.y ~= link.y then
			linksChanged = true
		end
	end
	for id in pairs(pending.links) do
		if not links[id] then linksChanged = true end
	end
	if linksChanged or next(pending.writes) then
		saveLinkedPositions(pending.writes)
		writeLayout(pending.writes, linksChanged)
	end
end

local function register(id, widget, reactor, label)
	if not (widget and reactor) then return end
	local initial = position(widget:GetPlacementPlain())
	local key = "DnD:" .. DnD.GetWidgetTreePath(widget)
	local entry = { widget = widget, reactor = reactor, key = key, baseKey = key, initial = initial }
	registered[#registered + 1] = entry
	Widgets.byReactor[ reactor ] = entry
	byId[id] = entry
	DnD.Init(widget, reactor, false, false)
	local function preview(rect)
		if not widget:IsValid() then return end
		move(widget, widget:GetPlacementPlain(), rect.x, rect.y)
		followAnchors(id)
	end
	entry.target = {
		id = id, label = label, options = OPTIONS[id],
		canSnapTo = function(other) return not links[other] or not createsCycle(id, other, links) end,
		read = function()
			if widget:IsValid() then return placementRect(widget, widget:GetPlacementPlain()) end
		end,
		preview = preview,
		commit = function(destination)
			if not widget:IsValid() then return end
			preview(destination)
			commitFrame(entry)
		end,
		reset = function()
			links[id] = nil
			applyPosition(widget, entry.initial)
			session.writes[entry.key] = false
			followAnchors()
		end,
	}
	DnD.SetLayoutCallbacks(reactor, function()
		directDragId = id
		followAnchors(id)
	end, function(apply)
		directDragId = nil
		if apply then commitFrame(entry) else followAnchors() end
	end)
end

local function registerFrames()
	register("PlayerName", Player.wtPlayerGroup, Player.wtPlayerName, "Player")
	register("TargetName", Target.wtTargetGroup, Target.wtTargetName, "Target")
	register("PetName", Target.wtPetGroup, Target.wtPetName, "Pet")
	register("ToTName", Target.wtToTGroup, Target.wtToTName, "Target's Tgt")
	register("PartyName1", Group.wtPartyGroup, Group.wtPartyGroup, "Party")
	register("RaidName1", Group.wtRaidGroup, Group.wtRaidGroup, "Raid")
	register("MinimapHeader", E.Minimap.wtMinimap, E.Minimap.wtMinimapHeader, "Minimap")
	register("PlayerBuffsFrame", Player.wtPlayerBuffsFrame, Player.wtPlayerBuffsFrame, "Player buffs")
	register("TargetBuffsFrame", Target.wtTargetBuffsFrame, Target.wtTargetBuffsFrame, "Target buffs")
	register("PlayerCastBar", Player.wtPlayerCastBar, Player.wtPlayerCastBar, "Player cast")
	register("TargetCastBar", Target.wtTargetCastBar, Target.wtTargetCastBar, "Target cast")
	register("ClassBar", ClassBar.wtClassBar, ClassBar.wtClassBar, L.CFG_CLASS_PANELS)
	register("PlayerAuraBars", AuraBars.wtPlayerAuraBars, AuraBars.wtPlayerAuraBars, "Player auras")
	register("TargetAuraBars", AuraBars.wtTargetAuraBars, AuraBars.wtTargetAuraBars, "Target auras")
	register("BardBuffsFrame", ClassBar.wtBardBuffsFrame, ClassBar.wtBardBuffsFrame, L.CFG_CAT_BARD)
	register("ExpBar", DataBars.wtExpBar, DataBars.wtExpBar, L.CFG_TAB_DB_EXP)
	register("RepBar", DataBars.wtRepBar, DataBars.wtRepBar, L.CFG_TAB_DB_REP)
	register("SparkBar", DataBars.wtSparkBar, DataBars.wtSparkBar, L.CFG_TAB_DB_SPARK)
	register("DataTexts", DataBars.wtDataTexts, DataBars.wtDataTexts, L.CFG_CAT_DATATEXTS)
end

-- All registered movers are top-level LOW_ABS widgets. Reserve space even
-- for hidden bars so a level change or a new tracked faction cannot cover
-- Spark. Vertical bars grow along the right edge, horizontal ones stack.
local dataIds = { "DataTexts", "SparkBar", "RepBar", "ExpBar" }
local function builtInLayout(modern)
	local screen = common.GetPosConverterParams()
	if not screen or not screen.realSizeX or not screen.realSizeY then return {}, 0, 0 end
	local sw, sh = screen.realSizeX, screen.realSizeY
	local sizes, layout = {}, {}
	for id, entry in pairs(byId) do
		if entry.widget:IsValid() then sizes[id] = entry.widget:GetPlacementPlain() end
	end
	local function width(id) return sizes[id] and sizes[id].sizeX or 0 end
	local function height(id) return sizes[id] and sizes[id].sizeY or 0 end
	local function put(id, x, y)
		if not sizes[id] then return end
		layout[id] = {
			x = math.max(0, math.min(sw - width(id), math.floor(x + 0.5))),
			y = math.max(0, math.min(sh - height(id), math.floor(y + 0.5))),
		}
	end
	local bottom, right = sh - 10, sw - 10
	for _, id in ipairs(dataIds) do
		if sizes[id] then
			if id ~= "DataTexts" and height(id) > width(id) then
				right = right - width(id)
				put(id, right, sh - 10 - height(id))
				right = right - 4
			else
				bottom = bottom - height(id)
				put(id, (sw - width(id)) / 2, bottom)
				bottom = bottom - 4
			end
		end
	end

	local px = modern and sw / 2 - 24 - width("PlayerName") or 12
	local tx = modern and sw / 2 + 24 or px + math.max(width("PlayerName"), width("PlayerBuffsFrame")) + 60
	local y = modern and bottom - 24 - height("ClassBar") - math.max(height("PlayerName"), height("TargetName")) or 12
	local function unitColumn(prefix, x)
		local group, cast, buffs = prefix .. "Name", prefix .. "CastBar", prefix .. "BuffsFrame"
		put(group, x, y)
		local edge = y + height(group) + 6
		if prefix == "Player" then
			put("ClassBar", x, edge)
			edge = edge + height("ClassBar") + 6
		end
		local cy = modern and y - height(cast) - 6 or edge
		put(cast, x, cy)
		put(buffs, x, modern and cy - height(buffs) - 6 or cy + height(cast) + 6)
	end
	unitColumn("Player", px)
	unitColumn("Target", tx)
	local side = tx + math.max(width("TargetName"), width("TargetBuffsFrame")) + 8
	put("ToTName", side, y)
	put("PetName", modern and px - width("PetName") - 20 or side, modern and y or y + height("ToTName") + 8)
	put("MinimapHeader", sw - width("MinimapHeader") - 12, 12)
	for _, id in ipairs({ "PartyName1", "RaidName1" }) do
		put(id, 12, modern and 12 or bottom - height(id) - 12)
	end
	local ax = right - width("TargetAuraBars") - 8
	local ay = 24 + height("MinimapHeader")
	if modern then
		ax = math.min(ax, sw - width("MinimapHeader") - width("TargetAuraBars") - 24)
		ay = 12
	end
	put("TargetAuraBars", ax, ay)
	put("PlayerAuraBars", ax - width("PlayerAuraBars") - 8, ay)
	put("BardBuffsFrame", px, modern and 24 + height("RaidName1") or y + 200)
	return layout, sw, sh
end

-- Binding can precede the first real screen dimensions. Wait for avatar
-- setup or the converter event before deciding that a saved frame is lost.
local initialized = false
local function updateBarDefault(entry, id, old, dest, writes)
	if samePoint(old, dest) then return end
	local saved = Config.profile.moverLayout[entry.key]
	if saved and not samePoint(saved, old) then return end
	if session then
		-- Settings take effect independently of the drag session. Advance
		-- its rollback point and persist only the preset, never a draft.
		if session.links[id] or not samePoint(session.before[entry], old) then return end
		session.before[entry] = position(dest)
	elseif links[id] then
		return
	end
	-- A preset may have saved the old automatic position. Leave custom
	-- coordinates and resets alone, even across several slider changes.
	if saved then writes[entry.key] = position(dest) end
end

local function placeDataBars(layout, first)
	local writes = {}
	for _, id in ipairs(dataIds) do
		local entry, dest = byId[id], layout[id]
		if dest then
			local p, old = entry.widget:GetPlacementPlain(), entry.initial
			entry.initial = { posX = dest.x, posY = dest.y, highPosX = 0, highPosY = 0 }
			local saved = Config.profile.moverLayout[entry.key]
			-- A saved point can match the old default numerically but be
			-- projected elsewhere on this screen. Check the live point too.
			local draft = session and session.writes[entry.key]
			local atDefault = samePoint(p, old) and not draft
				and (draft == false or not saved or samePoint(saved, old))
			if not first and (session or atDefault) then updateBarDefault(entry, id, old, entry.initial, writes) end
			if not links[id] and ((first and not saved) or (not first and atDefault)) then
				move(entry.widget, p, dest.x, dest.y)
			end
		end
	end
	writeLayout(writes, false)
end

function Fixators.RefreshDataBarPositions()
	-- A queued option change may land between pick and drop. Do not let a
	-- later cancel restore the drag's stale rectangle over the new layout.
	local dragged = session and mode:GetDragId()
	if dragged then
		for _, id in ipairs(dataIds) do
			if id == dragged then mode:CancelDrag(true); break end
		end
	end
	if initialized then placeDataBars(builtInLayout(false), false) end
	if session then followAnchors() end
end

local function project(entry, saved, sw, sh)
	if type(saved) ~= "table" or not finite(saved.posX) or not finite(saved.posY) then return end
	if not finite(saved.sw) or not finite(saved.sh) or saved.sw <= 0 or saved.sh <= 0 then
		rememberSize(saved, screenWidth or sw, screenHeight or sh)
	end
	-- Always project from the original point to avoid accumulated rounding.
	local x = math.floor(saved.posX * sw / saved.sw + 0.5)
	local y = math.floor(saved.posY * sh / saved.sh + 0.5)
	move(entry.widget, entry.widget:GetPlacementPlain(), x, y)
end

local function recoverFrames(moved)
	local layout, sw, sh = builtInLayout(false)
	if sw <= 0 or sh <= 0 then return end
	if not initialized then
		-- All legacy copies originate from the same screen, including those
		-- for classes that will first log in at another resolution.
		if byId.ClassBar then
			for class in pairs(Config.classResources) do
				local key = Config.ClassLayoutKey(byId.ClassBar.baseKey, class)
				local p = Config.profile.moverLayout[key]
				if type(p) == "table" and not (finite(p.sw) and p.sw > 0 and finite(p.sh) and p.sh > 0) then
					rememberSize(p, screenWidth or sw, screenHeight or sh)
				end
			end
		end
		for _, entry in ipairs(registered) do
			if entry.widget:IsValid() and not links[entry.target.id] and not (moved and moved[entry.widget:GetName()]) then
				project(entry, Config.profile.moverLayout[entry.key], sw, sh)
			end
		end
		placeDataBars(layout, true)
		initialized = true
	end
	screenWidth, screenHeight = sw, sh
	followAnchors(nil, layout, sw, sh)
end

function Fixators.ApplyBuiltInLayout(modern)
	local layout = builtInLayout(modern)
	local moved = {}
	for id, dest in pairs(layout) do
		local w = byId[id].widget
		move(w, w:GetPlacementPlain(), dest.x, dest.y)
		moved[w:GetName()] = true
	end
	return moved
end

local function resetFrames(writes)
	links = {}
	for _, entry in ipairs(registered) do
		applyPosition(entry.widget, entry.initial)
		writes[entry.key] = false
	end
end

function Fixators.ResetFixatorLayout()
	if not mode then return false end
	mode:Exit()
	local writes = {}
	resetFrames(writes)
	writeLayout(writes, true)
	return true
end

function Fixators.ApplyFixatorPresetLinks(moved)
	if not mode then return end
	local writes, changed = {}, false
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() and moved[entry.widget:GetName()] then
			local id = entry.target.id
			local link = links[id]
			if link then
				-- Full layouts move both endpoints. Keep the link with the
				-- new offset. A partial preset can move a child on its own.
				local parent = byId[link.parent]
				if parent and moved[parent.widget:GetName()] then
					setAnchor(id, link.parent, link.side)
				else
					links[id] = nil
				end
				changed = true
			end
		end
	end
	recoverFrames(moved)
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() and moved[entry.widget:GetName()] then
			writes[entry.key] = position(entry.widget:GetPlacementPlain())
		end
	end
	saveLinkedPositions(writes)
	writeLayout(writes, changed)
end

function Fixators.RefreshFixatorAnchors(timeMs)
	if not session and not next(links) then return end
	if timeMs then
		if nextAnchorRefresh and timeMs < nextAnchorRefresh then return end
		nextAnchorRefresh = timeMs + 100
	end
	followAnchors()
end

local function openOptions(path)
	local dialog = E and E.Libs and E.Libs.ACD
	if dialog then
		dialog:SelectGroup("ModernUI", path.cat, path.tab and ("tab_" .. path.tab), path.unit and ("unit_" .. path.unit))
	end
	if E and E.Config and Config.OpenDialog and Config:OpenDialog(path.class) then
		local frame = dialog and dialog.OpenFrames["ModernUI"]
		if frame and frame.SetTopLevel then frame:SetTopLevel(9200) end
	end
end

function Fixators.SetFramesLocked(locked, silent)
	if not DnD then return end
	for _, entry in ipairs(registered) do
		entry.disabled = locked or (mode and mode:IsActive())
			or (entry == byId.ClassBar and E.TestMode.active and E.TestMode.active.class ~= nil)
		DnD.Enable(entry.reactor, not entry.disabled)
	end
	Config.profile.framesLocked = locked
	if not silent then
		Config.SaveSettings()
		E.Formatting.ChatSay("notice", locked and L.MSG_FRAMES_LOCKED or L.MSG_FRAMES_UNLOCKED)
	end
end


local function legacyPosition(p)
	if type(p) == "table" and finite(p.posX) and finite(p.posY)
		and (p.highPosX == nil or finite(p.highPosX)) and (p.highPosY == nil or finite(p.highPosY)) then
		return position(p)
	end
end

-- Legacy coordinates have no source resolution. Only accept points whose
-- bar intersects this screen, both on automatic import and on preview.
local function visibleLegacyBar(id, entry, saved, screen)
	if not saved or links[id] or not screen or not entry.widget:IsValid() then return end
	local sw, sh = screen.realSizeX, screen.realSizeY
	if not sw or not sh or sw <= 0 or sh <= 0 then return end
	local p = entry.widget:GetPlacementPlain()
	if saved.posX < sw and saved.posY < sh and saved.posX + p.sizeX > 0 and saved.posY + p.sizeY > 0 then
		return p
	end
end

-- A run of 3.22.1 writes only the old section. Compare its four bars
-- once, after the avatar has selected the right profile. Never replay a
-- previously seen position after a reset, or replace a local adjustment.
local pendingBars
local function reconcileLegacyBars()
	if not pendingBars then return false end
	local current = pendingBars
	pendingBars = nil
	local global = Config.muiData.global
	local previous = global.legacyDataBars
	local layout = Config.profile.moverLayout
	local screen = common.GetPosConverterParams()
	local tracked = type(previous) == "table"
	local changed, suggest = not tracked, false
	for _, id in ipairs(dataIds) do
		local entry = byId[id]
		if entry then
			local key = entry.key
			local old = tracked and previous[key] or nil
			local new = current[key]
			if (old or new) and not samePoint(old, new) then
				changed = true
				if visibleLegacyBar(id, entry, new, screen) and not samePoint(layout[key], new) then
					if tracked and (not layout[key] or samePoint(layout[key], old)) then
						layout[key] = position(new)
						initialized = false
					else
						-- Without a baseline, a rollback and a deliberate reset
						-- can produce exactly the same saved data.
						suggest = true
					end
				end
			end
		end
	end
	if changed then global.legacyDataBars = current end
	if suggest then E.Formatting.ChatSay("notice", L.MSG_LEGACY_BARS) end
	return changed
end

-- Keep the old section intact for other windows and for rollback.
local function migrateLayout()
	local db = Config.muiData
	local old = GetConfig() or {}
	local bars = {}
	for _, id in ipairs(dataIds) do
		local entry = byId[id]
		if entry then bars[entry.key] = legacyPosition(old[entry.key]) end
	end
	if db.global.migratedMovers then
		pendingBars = bars
		return
	end
	db.global.legacyDataBars = bars
	local layout = { [ANCHORS_KEY] = loadLinks(old[ANCHORS_KEY]) }
	local function capture(key)
		layout[key] = legacyPosition(old[key])
	end
	for _, entry in ipairs(registered) do capture(entry.key) end
	capture(HUD_KEY)
	for _, profile in pairs(db.profiles) do
		if type(profile) == "table" and profile.moverLayout == nil then
			profile.moverLayout = E.Formatting.DeepCopy(layout)
		end
	end
	db.global.migratedMovers = true
	Config.SaveSettings(true)
end

local function restoreLayout()
	local layout = type(Config.profile.moverLayout) == "table" and Config.profile.moverLayout or {}
	Config.profile.moverLayout = layout
	local class = ClassBar._classCache
	layoutClass = Config.classResources[class] and class or nil
	local saved = type(layout[ANCHORS_KEY]) == "table" and layout[ANCHORS_KEY] or nil
	if byId.ClassBar then byId.ClassBar.key = byId.ClassBar.baseKey end
	if layoutClass and byId.ClassBar then
		Config.SplitClassLayout(layout)
		byId.ClassBar.key = Config.ClassLayoutKey(byId.ClassBar.baseKey, layoutClass)
		local active = {}
		for id, link in pairs(saved or {}) do
			if type(id) == "string" and not id:match("^ClassBar%.") then active[id] = link end
		end
		active.ClassBar = saved and saved[Config.ClassLayoutKey("ClassBar", layoutClass)]
		saved = active
	end
	links = loadLinks(saved)
	for _, entry in ipairs(registered) do
		local p = layout[entry.key]
		if type(p) ~= "table" or not finite(p.posX) or not finite(p.posY) then p = entry.initial end
		applyPosition(entry.widget, p)
	end
	initialized = false
end

function Fixators.IsEditing()
	return directDragId ~= nil or (mode and mode:IsActive())
end

function Fixators.BeforeProfileChange()
	if not mode then return end
	if directDragId and DnD.IsDragging() then
		byId[directDragId].reactor:DNDCancelDrag()
		DnD.OnDragCancelled()
	end
	mode:Exit()
	initialized, links = false, {}
end

function Fixators.RestoreProfile()
	if not mode then return end
	restoreLayout()
	Fixators.SetFramesLocked(Config.profile.framesLocked ~= false, true)
	recoverFrames()
end

function Fixators.BindFixators()
	if mode then return end
	registerFrames()
	migrateLayout()
	restoreLayout()
	local lib = LibStub("LibMovers-Allods-1.0")
	mode = lib:New({
		root = mainForm,
		targets = function()
			local targets = {}
			for _, entry in ipairs(registered) do targets[#targets + 1] = entry.target end
			return targets
		end,
		getOption = function(key) return Config.profile[OPTIONS_KEYS[key]] end,
		setOption = function(key, value)
			Config.profile[OPTIONS_KEYS[key]] = value
			Config.SaveSettings()
		end,
		-- The CP1251 package transcodes the MUI locale file.
		strings = {
			title = L.CFG_HDR_ANCHORS, instructions = L.MSG_FIXATORS_HUD_TITLE,
			grid = L.MSG_FIX_GRID_LABEL, line = L.MSG_FIX_LINE_LABEL, sticky = L.MSG_FIX_STICKY,
			reset = L.CFG_FIXATORS_RESET, apply = L.CFG_FIXATORS_APPLY, cancel = L.CFG_FIXATORS_CANCEL,
			anchor = L.CFG_FIXATORS_ANCHOR, side = L.CFG_FIXATORS_SIDE, none = L.CFG_FIXATORS_NO_ANCHOR,
			top = L.CFG_FIXATORS_ABOVE, bottom = L.CFG_FIXATORS_BELOW,
			left = L.CFG_FIXATORS_LEFT, right = L.CFG_FIXATORS_RIGHT,
		},
		onMode = function(active) Fixators.SetFramesLocked(not active, true) end,
		onOptions = openOptions,
		beginSession = beginSession,
		finishSession = finishSession,
		resetAll = function() resetFrames(session.writes) end,
		anchors = {
			get = function(id)
				local link = links[id]
				if link then return link.parent, link.side end
			end,
			set = editAnchor,
			choices = anchorChoices,
		},
		readHud = function()
			local p = Config.profile.moverLayout[HUD_KEY]
			if p and p.posX and p.posY then return { x = p.posX, y = p.posY } end
		end,
		saveHud = function(p)
			session.writes[HUD_KEY] = { posX = p.x, posY = p.y, highPosX = p.x, highPosY = p.y }
		end,
		resetHud = function() session.writes[HUD_KEY] = false end,
	})
	Fixators.SetFramesLocked(true, true)
	followAnchors()
end

local function resizeMovers()
	if not mode then return end
	local screen = common.GetPosConverterParams()
	if screen and (screen.realSizeX ~= screenWidth or screen.realSizeY ~= screenHeight)
		and screen.realSizeX and screen.realSizeX > 0 and screen.realSizeY and screen.realSizeY > 0 then
		if session then mode:Exit(false) end
		initialized = false
	end
	recoverFrames()
	mode:Resize()
end

-- Make older bar coordinates available to any character without changing
-- another profile, resurrecting resets or overwriting an open draft.
local function previewLegacyBars()
	local old = GetConfig() or {}
	local screen = common.GetPosConverterParams()
	local found = false
	for _, id in ipairs(dataIds) do
		local entry = byId[id]
		local saved = entry and legacyPosition(old[entry.key])
		local p = visibleLegacyBar(id, entry, saved, screen)
		if p then
			move(entry.widget, p, saved.posX, saved.posY)
			session.writes[entry.key] = position(p)
			found = true
		end
	end
	if found then
		followAnchors()
	else
		mode:Exit(false)
		E.Formatting.ChatSay("notice", L.MSG_NO_LEGACY_BARS)
	end
end

function Fixators.EnterFixators(source)
	if not mode or (DnD.IsDragging and DnD.IsDragging()) then return end
	if E.TestMode.active and E.TestMode.active.class then E.TestMode.MuiTestStop(false, "class") end
	Widgets.BindAceWindowHost()
	Config.ApplyAceTheme()
	if mode:Enter() and source == "legacy" then previewLegacyBars() end
end

function Fixators.ExitFixators()
	if mode then mode:Exit() end
end

function Fixators.ToggleFramesLocked()
	if mode and mode:IsActive() then Fixators.ExitFixators()
	else Fixators.SetFramesLocked(Config.profile.framesLocked == false) end
end

function Fixators:Bind()
	Fixators.BindFixators()
end

function Fixators:Setup()
	if mode and byId.ClassBar and layoutClass ~= ClassBar._classCache then
		Fixators.BeforeProfileChange()
		restoreLayout()
	end
	local changed = reconcileLegacyBars()
	recoverFrames()
	if changed then Config.SaveSettings(true) end
end

function Fixators:Register()
	self:RegisterMessage( "MUI_CLASS_PREVIEW", function()
		if E.TestMode.active and E.TestMode.active.class then Fixators.ExitFixators() end
		Fixators.SetFramesLocked(Config.profile.framesLocked ~= false, true)
	end )
	self:RegisterMessage( "MUI_DATA_BAR_RESIZED", function() Fixators.RefreshDataBarPositions() end )
	self:Listen( "EVENT_POS_CONVERTER_CHANGED", function() resizeMovers() end )
end

function Fixators:Shutdown()
	Widgets.byReactor = {}
	Fixators.ExitFixators()
end
