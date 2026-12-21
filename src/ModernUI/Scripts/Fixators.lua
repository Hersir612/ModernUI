-- SPDX-License-Identifier: GPL-3.0-or-later
-- ModernUI adapter for LibMovers-Allods. LibDnD still handles raw frame handles
-- and dialogs. The library owns the overlays and commits into the same store.
local mode
local registered = {}
local byId = {}
local links = {}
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
	ClassBar         = { cat = "unitframes", tab = "general"                  },
	BardBuffsFrame   = { cat = "bard",       tab = "general"                  },
	ExpBar           = { cat = "databars",   tab = "exp"                      },
	RepBar           = { cat = "databars",   tab = "rep"                      },
	SparkBar         = { cat = "databars",   tab = "spark"                    },
	DataTexts        = { cat = "datatexts",  tab = "general"                  },
}


local function position(p)
	return { posX = p.posX, posY = p.posY, highPosX = p.highPosX, highPosY = p.highPosY }
end

local function applyPosition(widget, saved)
	if not widget:IsValid() then return end
	local p = widget:GetPlacementPlain()
	p.posX, p.posY, p.highPosX, p.highPosY = saved.posX, saved.posY, saved.highPosX, saved.highPosY
	widget:SetPlacementPlain(p)
end

local function placementRect(p)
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

local function createsCycle(id, parent, graph)
	local seen = { [id] = true }
	while parent do
		if seen[parent] then return true end
		seen[parent] = true
		parent = graph[parent] and graph[parent].parent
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

local function setAnchor(id, parent, side)
	if not parent then links[id] = nil; return end
	local child, target = byId[id], byId[parent]
	if not child or not target or not SIDES[side] or createsCycle(id, parent, links) then return end
	if not child.widget:IsValid() or not target.widget:IsValid() then return end
	local p = child.widget:GetPlacementPlain()
	local x, y = anchorOrigin(p, target.widget:GetPlacementPlain(), side)
	links[id] = { parent = parent, side = side, x = p.posX - x, y = p.posY - y }
end

local function followAnchors(except, recovery, sw, sh)
	if not recovery and not next(links) then return end
	except = except or directDragId or (mode and mode:GetDragId())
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
		if mode and id ~= except then mode:UpdateRect(id, placementRect(p)) end
		return p
	end
	for id in pairs(recovery or links) do resolve(id) end
end

local function anchorChoices(id)
	local names, order = {}, {}
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() and not createsCycle(id, entry.target.id, links) then
			local candidate = entry.target.id
			names[candidate] = entry.target.label
			order[#order + 1] = candidate
		end
	end
	return names, order
end

local function writeLayout(writes, writeLinks)
	if not next(writes) and not writeLinks then return end
	local store = GetConfig() or {}
	for key, value in pairs(writes) do store[key] = value or nil end
	if writeLinks then store[ANCHORS_KEY] = next(links) and links or nil end
	userMods.SetGlobalConfigSection(common.GetAddonName(), store)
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
	if groupToolsEditMode then groupToolsEditMode(true) end
	local before = {}
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() then before[entry] = position(entry.widget:GetPlacementPlain()) end
	end
	session = { before = before, links = links, writes = {} }
	links = deepCopy(links)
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
	if groupToolsEditMode then groupToolsEditMode(false) end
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
	local entry = { widget = widget, reactor = reactor, key = key, initial = initial }
	registered[#registered + 1] = entry
	byId[id] = entry
	DnD.Init(widget, reactor, true, false)
	local function preview(rect)
		if not widget:IsValid() then return end
		move(widget, widget:GetPlacementPlain(), rect.x, rect.y)
		followAnchors(id)
	end
	entry.target = {
		id = id, label = label, options = OPTIONS[id],
		canSnapTo = function(other) return not links[other] or not createsCycle(id, other, links) end,
		read = function()
			if widget:IsValid() then return placementRect(widget:GetPlacementPlain()) end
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
			session.writes[key] = false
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
	register("PlayerName", wtPlayerGroup, wtPlayerName, "Player")
	register("TargetName", wtTargetGroup, wtTargetName, "Target")
	register("PetName", wtPetGroup, wtPetName, "Pet")
	register("ToTName", wtToTGroup, wtToTName, "Target's Tgt")
	register("PartyName1", wtPartyGroup, wtPartyName and wtPartyName[1], "Party")
	register("RaidName1", wtRaidGroup, wtRaidName and wtRaidName[1], "Raid")
	register("MinimapHeader", wtMinimap, wtMinimapHeader, "Minimap")
	register("PlayerBuffsFrame", wtPlayerBuffsFrame, wtPlayerBuffsFrame, "Player buffs")
	register("TargetBuffsFrame", wtTargetBuffsFrame, wtTargetBuffsFrame, "Target buffs")
	register("PlayerCastBar", wtPlayerCastBar, wtPlayerCastBar, "Player cast")
	register("TargetCastBar", wtTargetCastBar, wtTargetCastBar, "Target cast")
	register("ClassBar", wtClassBar, wtClassBar, "Class bar")
	register("PlayerAuraBars", wtPlayerAuraBars, wtPlayerAuraBars, "Player auras")
	register("TargetAuraBars", wtTargetAuraBars, wtTargetAuraBars, "Target auras")
	register("BardBuffsFrame", wtBardBuffsFrame, wtBardBuffsFrame, L.CFG_CAT_BARD)
	register("ExpBar", wtExpBar, wtExpBar, L.CFG_TAB_DB_EXP)
	register("RepBar", wtRepBar, wtRepBar, L.CFG_TAB_DB_REP)
	register("SparkBar", wtSparkBar, wtSparkBar, L.CFG_TAB_DB_SPARK)
	register("DataTexts", wtDataTexts, wtDataTexts, L.CFG_CAT_DATATEXTS)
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
local function placeDataBars(layout, first)
	local writes = {}
	for _, id in ipairs(dataIds) do
		local entry, dest = byId[id], layout[id]
		if dest then
			local p, old = entry.widget:GetPlacementPlain(), entry.initial
			entry.initial = { posX = dest.x, posY = dest.y, highPosX = 0, highPosY = 0 }
			local atDefault = p.posX == old.posX and p.posY == old.posY
			local saved = GetConfig(entry.key)
			if not links[id] and ((first and not saved) or (not first and atDefault)) then
				move(entry.widget, p, dest.x, dest.y)
				-- A built-in preset may have persisted the old default. Keep
				-- it in step with live orientation changes across relogins.
				if saved and not session and saved.posX == old.posX and saved.posY == old.posY
					and (dest.x ~= old.posX or dest.y ~= old.posY) then
					writes[entry.key] = position(p)
				end
			end
		end
	end
	writeLayout(writes, false)
end

function refreshDataBarPositions()
	if initialized then placeDataBars(builtInLayout(false), false) end
end

local function recoverFrames()
	local layout, sw, sh = builtInLayout(false)
	if sw <= 0 or sh <= 0 then return end
	if not initialized then
		placeDataBars(layout, true)
		initialized = true
	end
	followAnchors(nil, layout, sw, sh)
end

function applyBuiltInLayout(modern)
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

function resetFixatorLayout()
	if not mode then return false end
	mode:Exit()
	local writes = {}
	resetFrames(writes)
	writeLayout(writes, true)
	return true
end

function applyFixatorPresetLinks(moved)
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
	recoverFrames()
	for _, entry in ipairs(registered) do
		if entry.widget:IsValid() and moved[entry.widget:GetName()] then
			writes[entry.key] = position(entry.widget:GetPlacementPlain())
		end
	end
	saveLinkedPositions(writes)
	writeLayout(writes, changed)
end

function refreshFixatorAnchors(timeMs)
	if not next(links) then return end
	if timeMs then
		if nextAnchorRefresh and timeMs < nextAnchorRefresh then return end
		nextAnchorRefresh = timeMs + 100
	end
	followAnchors()
end

local function openOptions(path)
	local dialog = E and E.Libs and E.Libs.ACD
	if dialog then
		dialog:SelectGroup("ModernUI", path.cat, "tab_" .. path.tab, path.unit and ("unit_" .. path.unit))
	end
	if E and E.Config and E.Config.OpenDialog and E.Config:OpenDialog() then
		local frame = dialog and dialog.OpenFrames["ModernUI"]
		if frame and frame.SetTopLevel then frame:SetTopLevel(9200) end
	end
end

function setFramesLocked(locked, silent)
	if not DnD then return end
	for _, entry in ipairs(registered) do
		entry.disabled = locked or (mode and mode:IsActive())
		DnD.Enable(entry.reactor, not entry.disabled)
	end
	settings.framesLocked = locked
	if not silent then
		saveSettings()
		chatSay("notice", locked and L.MSG_FRAMES_LOCKED or L.MSG_FRAMES_UNLOCKED)
	end
end

function assertReactorLocked(reactor)
	if not reactor then return end
	for _, entry in ipairs(registered) do
		if entry.reactor == reactor then
			if entry.disabled and reactor:DNDGetState() ~= DND_STATE_NOT_REGISTERED then reactor:DNDEnable(false) end
			return
		end
	end
end

function bindFixators()
	if mode then return end
	registerFrames()
	links = loadLinks(GetConfig(ANCHORS_KEY))
	local lib = LibStub("LibMovers-Allods-1.0")
	mode = lib:New({
		root = mainForm,
		targets = function()
			local targets = {}
			for _, entry in ipairs(registered) do targets[#targets + 1] = entry.target end
			return targets
		end,
		getOption = function(key) return settings[OPTIONS_KEYS[key]] end,
		setOption = function(key, value)
			settings[OPTIONS_KEYS[key]] = value
			saveSettings()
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
		onMode = function(active) setFramesLocked(not active, true) end,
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
			local p = GetConfig(HUD_KEY)
			if p and p.posX and p.posY then return { x = p.posX, y = p.posY } end
		end,
		saveHud = function(p)
			session.writes[HUD_KEY] = { posX = p.x, posY = p.y, highPosX = p.x, highPosY = p.y }
		end,
		resetHud = function() session.writes[HUD_KEY] = false end,
	})
	setFramesLocked(true, true)
	followAnchors()
end

local function resizeMovers()
	recoverFrames()
	mode:Resize()
end

function enterFixators()
	if mode then
		if DnD.IsDragging and DnD.IsDragging() then return end
		bindAceWindowHost()
		applyAceTheme()
		mode:Enter()
	end
end

function exitFixators()
	if mode then mode:Exit() end
end

function toggleFramesLocked()
	if mode and mode:IsActive() then exitFixators()
	else setFramesLocked(settings.framesLocked == false) end
end

function E.Fixators:Bind()
	bindFixators()
end

function E.Fixators:Setup()
	recoverFrames()
end

function E.Fixators:Register()
	self:Listen( "EVENT_POS_CONVERTER_CHANGED", resizeMovers )
end

function E.Fixators:Shutdown()
	exitFixators()
end
