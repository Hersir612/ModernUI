-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config

--------------------------------------------------------------------------------
-- ModernUI :: CustomTexts — ElvUI CustomText analog on the oUF-Allods tags
-- engine. A per-frame tag string (settings.customTextPlayer / customTextTarget,
-- e.g. "[name] [perhp]%") renders into a TextView cloned from the frame's own
-- Name widget (inherits its format/placeholder 'text' and the font registry
-- treatment) and pinned to the bottom strip of the unit group.
--
-- Empty string = feature off for that frame. Updates are event-driven through
-- frame:Tag — the tags element subscribes per-tag events and coalesces flushes.
--------------------------------------------------------------------------------

-- Allods runs in explicit-global mode: a bare `oUF` read errors. Resolve the
-- library locally (oUF-Allods loads before this file per AddonDesc order).
local oUF = LibStub and LibStub( "oUF-Allods", true )

local CT_H, CT_PAD = 16, 8

local state = {} -- role -> { wt = TextView clone, adapter = oUF text, tagged = str }

local function frameFor( role )
	return E.UnitEvents.RoleFrame and E.UnitEvents.RoleFrame( role ) or nil
end

local function groupAndName( role )
	if role == "player" then return E.Player.wtPlayerGroup, E.Player.wtPlayerName end
	return E.Target.wtTargetGroup, E.Target.wtTargetName
end

local function ensureWidget( role )
	local st = state[ role ]
	if st and st.wt and st.wt.IsValid and st.wt:IsValid() then return st end
	local group, nameW = groupAndName( role )
	if not (group and nameW) then return nil end
	local desc = nameW:GetWidgetDesc()
	if not desc then return nil end
	local clone = group:CreateChildByDesc(desc)
	if not clone then return nil end
	clone:SetName("CustomText")
	local gp = group:GetPlacementPlain()
	local gw = (gp and gp.sizeX or 300)
	local gh = (gp and gp.sizeY or 120)
	clone:SetPlacementPlain({
		posX = CT_PAD, posY = gh - CT_H - 2, sizeX = gw - CT_PAD * 2, sizeY = CT_H,
		alignX = 0, alignY = 0,
	})
	clone:Show(false)
	state[ role ] = { wt = clone, adapter = oUF and oUF:CreateText( clone ), tagged = nil }
	return state[ role ]
end

local function applyOne( role, str )
	local frame = frameFor( role )
	if not frame then return end
	local st = state[ role ]
	if not str or str == "" then
		-- off: untag + hide if we ever built it
		if st and st.tagged and frame.Untag and st.adapter then
			frame:Untag(st.adapter)
			st.tagged = nil
		end
		if st and st.wt then st.wt:Show(false) end
		return
	end
	st = ensureWidget( role )
	if not (st and st.adapter and frame.Tag) then return end
	if st.tagged ~= str then
		if st.tagged then frame:Untag(st.adapter) end
		frame:Tag( st.adapter, str )
		st.tagged = str
	end
	st.wt:Show(st.tagged ~= nil)
end

-- Re-read both tag strings from settings. Safe to call repeatedly (config
-- commit path) and before the avatar exists (roleFrame returns nil — no-op).
function E.DataBars.ApplyCustomTexts()
	if not Config.profile then return end
	applyOne( "player", Config.profile.customTextPlayer )
	applyOne( "target", Config.profile.customTextTarget )
end
