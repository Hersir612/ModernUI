-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Fixators = E.Fixators
local UnitEvents = E.UnitEvents

function Config.ApplyAllRefresh()
	Config:CancelChanges()
	Config:ApplySettings( {
		full = true, watch = true, roster = true, groupAuras = true, ready = true,
		background = E.bound, slots = E.bound and E.Player.wtPlayerBuffsFrame and #E.Player.wtPlayerBuffs ~= 2 * Config.profile.maxBuffs,
		theme = true, fonts = true, portraits = true, units = true, class = true,
		bard = true, custom = true, pvp = true, barLayout = true, texts = E.bound,
		map = E.bound, plates = true, bags = true, anchors = true, auras = true, auraLayout = true,
	} )
end

-- Header button handlers, wired by key so the table can lose a row without
-- shifting a handler onto its neighbour. Install is wired inline above.
local function headerButton( key )
	for _, hb in ipairs( Config.HEADER_BUTTONS ) do
		if hb.key == key then return hb end
	end
end

-- Status: the one line a support question starts with — what build, which
-- settings layout, which profile, which client language.
local function configStatusLine()
	return string.format( L.CFG_HDR_STATUS_FMT or "ModernUI %s | settings v%s | profile %s | %s",
		tostring( E:BuildLabel() ),
		tostring( Config.profile and Config.profile.version or "?" ),
		tostring( Config.ProfileActive and Config.ProfileActive() or "?" ),
		tostring( common.GetLocalization() ) )
end

headerButton( "status" ).handler  = function() E.Formatting.ChatSay( "notice", configStatusLine() ) end
headerButton( "anchors" ).handler = function() if Fixators.EnterFixators then Fixators.EnterFixators() end end

-- The ElvUI-style AceConfig dialog is the config (bare /mui, the AOPanel
-- button, the chat "mui" shortcut). Diagnostics stay OFF on a normal open —
-- only /mui ace flips SetScrollDiag on — so a regular open never spams the log.
-- OpenDialog says so in chat when the dialog cannot be opened.
function Config.MuiToggleConfig()
	local ACD = E and E.Libs and E.Libs.ACD
	local isOpen = ACD and ACD.OpenFrames and ACD.OpenFrames[ "ModernUI" ] ~= nil
	if isOpen then ACD:Close("ModernUI"); return end
	local AceGUI = LibStub( "AceGUI-Allods", true )
	local backend = AceGUI and AceGUI.AllodsBackend
	if backend and backend.SetScrollDiag then backend:SetScrollDiag( false ) end
	if E and E.Config and Config.OpenDialog then Config:OpenDialog() end
end
local function muiCloseConfig()
	local ACD = E and E.Libs and E.Libs.ACD
	if ACD then ACD:Close("ModernUI") end
end

function Config.OnAOPanelStart( _params )
	local v = { val = userMods.ToWString( "U" ) }
	local p = { header = v, ptype = "button", size = 30 }
	common.SendUserModsEvent("AOPANEL_SEND_ADDON", { name = Config.AOPANEL_NAME, sysName = Config.AOPANEL_NAME, param = p })
end

function Config.OnAOPanelLeftClick( params )
	if params and params.sender == Config.AOPANEL_NAME then Config.MuiToggleConfig() end
end

function Config.OnAOPanelRightClick( params )
	if params and params.sender == Config.AOPANEL_NAME then muiCloseConfig() end
end

function Config.OnChatMessage( params )
	if not params or not params.msg then return end
	-- Your own "mui" only: anyone else saying it in /say used to open your
	-- settings. A message whose sender is known and is not the player stops
	-- here, before the WString conversion; an unknown sender (senderId nil —
	-- not replicated) still reads, so your own line is never missed.
	local sender = params.senderId
	if sender ~= nil and UnitEvents.roleUnit and UnitEvents.roleUnit.player and sender ~= UnitEvents.roleUnit.player then return end
	local text = userMods.FromWString(params.msg)
	if type( text ) ~= "string" then return end
	local trimmed = text:match( "^%s*(.-)%s*$" ) or text
	if trimmed == "mui" or trimmed == "!mui" or trimmed == ".mui" then
		Config.MuiToggleConfig()
		return
	end
	if trimmed == "mui lock" or trimmed == "!mui lock" or trimmed == ".mui lock"
	or trimmed == "mui fix"  or trimmed == "!mui fix"  or trimmed == ".mui fix" then
		if Fixators.ToggleFramesLocked then Fixators.ToggleFramesLocked() end
	end
end
