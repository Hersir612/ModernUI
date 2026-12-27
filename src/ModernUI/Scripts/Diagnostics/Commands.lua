-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Diagnostics = E.Diagnostics
local Fixators = E.Fixators
local Formatting = E.Formatting
local Portraits = E.Portraits

Config.muiConsole = {}
LibStub( "AceConsole-3.0" ):Embed( Config.muiConsole )

-- What /mui help prints: one entry per command (aliases share one), the
-- diagnostics — they write to mods.txt — after their own heading. The harness
-- holds the names equal to the `arg == "..."` branches of handleMuiCommand,
-- so a new branch needs an entry here. Chat text built in this file stays
-- ASCII (CI re-encodes only Locales/rus.lua); the descriptions are locale keys.
local MUI_COMMANDS = {
	{ names = { "test" }, args = "[name|off]", desc = "MUI_HELP_TEST" },
	{ names = { "help" },                          desc = "MUI_HELP_HELP" },
	{ names = { "lock", "unlock", "fix" },         desc = "MUI_HELP_LOCK" },
	{ names = { "movers", "anchors" },             desc = "MUI_HELP_MOVERS" },
	{ names = { "install" },                       desc = "MUI_HELP_INSTALL" },
	{ names = { "bags" },        args = "[status]", desc = "MUI_HELP_BAGS" },
	{ names = { "savemodern", "saveclassic" },     desc = "MUI_HELP_SAVE_LAYOUT" },
	{ names = { "3dscale", "3dz", "3dpos", "3drot" }, args = "player|target N", desc = "MUI_HELP_3D_TUNE" },
	{ names = { "3dsave", "3dwipe" },              args = "player|target", desc = "MUI_HELP_3D_SAVE" },
	{ names = { "3dlist" },                        desc = "MUI_HELP_3D_LIST" },
	{ names = { "perf" },        args = "[on|off|dump|buffs]", desc = "MUI_HELP_PERF",        diag = true },
	{ names = { "ace" },                           desc = "MUI_HELP_ACE",         diag = true },
	{ names = { "env" },                           desc = "MUI_HELP_ENV",         diag = true },
	{ names = { "udata" },                         desc = "MUI_HELP_UDATA",       diag = true },
	{ names = { "dumpvis" },                       desc = "MUI_HELP_DUMPVIS",     diag = true },
	{ names = { "dumpmodern", "dumpclassic" },     desc = "MUI_HELP_DUMP_LAYOUT", diag = true },
	{ names = { "dumpplates" },                    desc = "MUI_HELP_DUMPPLATES",  diag = true },
	{ names = { "dumpovertip" },                   desc = "MUI_HELP_DUMPOVERTIP", diag = true },
	{ names = { "dumpopts" },    args = "[text]",  desc = "MUI_HELP_DUMPOPTS",    diag = true },
	{ names = { "dumpstock" },                     desc = "MUI_HELP_DUMPSTOCK",   diag = true },
	{ names = { "dumpsoul" },                      desc = "MUI_HELP_DUMPSOUL",    diag = true },
	{ names = { "partydiag" },                     desc = "MUI_HELP_PARTYDIAG",   diag = true },
	{ names = { "np3d" },        args = "[probe] [value]", desc = "MUI_HELP_NP3D", diag = true },
	{ names = { "bagprobe" },    args = "[probe] [a] [b]", desc = "MUI_HELP_BAGPROBE", diag = true },
	{ names = { "mapprobe" },    args = "[probe] [a] [b]", desc = "MUI_HELP_MAPPROBE", diag = true },
}

local function printMuiHelp()
	Formatting.ChatSay( "notice", L.MUI_HELP_TITLE )
	local diagShown = false
	for _, c in ipairs( MUI_COMMANDS ) do
		if c.diag and not diagShown then
			Formatting.ChatSay( "notice", L.MUI_HELP_DIAG )
			diagShown = true
		end
		local line = "/mui " .. table.concat( c.names, " | " )
		if c.args then line = line .. " " .. c.args end
		Formatting.ChatSay( "notice", line .. " - " .. tostring( L[ c.desc ] ) )
	end
end

local handlers = {}
handlers[ "test" ] = function( _, arg2 )
	E.TestMode.MuiTestCommand( arg2 )
end
	-- /mui help — every command, one line each (MUI_COMMANDS).
handlers[ "help" ] = function()
	printMuiHelp()
	return
end
	-- /mui lock|unlock|fix — toggle the persistent-frame DnD lock.
handlers[ "lock" ] = function()
	if Fixators.ToggleFramesLocked then Fixators.ToggleFramesLocked() end
	return
end
	-- /mui movers|anchors — enter the fixators (mover grid) overlay, ElvUI's
	-- /moveui. Close any open dialog first so the grid isn't buried.
handlers[ "movers" ] = function( _, arg2 )
	if E and E.Libs and E.Libs.ACD then E.Libs.ACD:Close("ModernUI") end
	if Fixators.EnterFixators then Fixators.EnterFixators( arg2 ) end
	return
end
	-- /mui install — re-run the install wizard.
handlers[ "install" ] = function()
	if E and E.Libs and E.Libs.ACD then E.Libs.ACD:Close("ModernUI") end
	if Config.ShowInstallWizard then Config.ShowInstallWizard() end
	return
end
	-- /mui bags [status] — switch the ModernUI bag window on or off (the
	-- bagsEnabled setting), or print its counters.
handlers[ "bags" ] = function( _, arg2 )
	if E.Bags.MuiBagsCommand then E.Bags.MuiBagsCommand( arg2 ) end
	return
end
	-- /mui savemodern  — capture current DnD-frame positions into Modern preset
	-- /mui saveclassic — capture current DnD-frame positions into Classic preset
	-- Both are used by the Install wizard's Layout buttons.
handlers[ "savemodern" ] = function( arg )
	local capture = (arg == "savemodern") and Config.CaptureModernLayout or Config.CaptureClassicLayout
	local msg     = (arg == "savemodern")
		and (L.INSTALL_MODERN_SAVED  or "[install] saved %d positions as Modern preset")
		or  (L.INSTALL_CLASSIC_SAVED or "[install] saved %d positions as Classic preset")
	local n = capture and capture() or 0
	Formatting.ChatSay( "notice", string.format( msg, n ) )
	return
end
	-- /mui dumpmodern / dumpclassic — print the saved preset as Lua table
	-- source to mods.txt so the captured positions can be baked into
	-- INSTALL_*_DEFAULTS in Install.lua and shipped as fallback defaults.
handlers[ "dumpmodern" ] = function( arg )
	local key   = (arg == "dumpmodern") and "modernPositions" or "classicPositions"
	local label = (arg == "dumpmodern") and "Modern" or "Classic"
	if Config.DumpLayoutPositions then Config.DumpLayoutPositions( key, label ) end
	Formatting.ChatSay( "notice", string.format( "[install] dumped %s preset to mods.txt", label ) )
	return
end
	-- /mui dumpvis — log every addon top-level widget that's currently
	-- visible, with its placement. Used to identify mystery on-screen
	-- artefacts ("what's that stripe in the corner?").
handlers[ "dumpvis" ] = function()
	if Config.DumpVisibleAddonWidgets then Config.DumpVisibleAddonWidgets() end
	Formatting.ChatSay( "notice", "[diag] dumped visible widgets to mods.txt" )
	return
end
	-- /mui env — report whether this client loads the core scripts (WidgetCore)
	-- into the addon: TWidget wrappers, GetRaw, "wt"..name children, and whether
	-- CreateChildByDesc honours a name given at creation.
handlers[ "env" ] = function()
	if Diagnostics.DiagEnv then Diagnostics.DiagEnv() end
	return
end
	-- /mui udata — which handles compare and index by value, and whether a
	-- ResourceId survives a config section (rulebook O.11, O.12). Twice, with
	-- an add-on reload in between.
handlers[ "udata" ] = function()
	if Diagnostics.DiagUdata then Diagnostics.DiagUdata() end
	return
end
	-- /mui perf [on|off|dump|buffs] — the frame/event probe (Perf.lua): status,
	-- raw engine-stream counters on/off, the last 30 s to mods.txt, and the
	-- GetBuffInfo vs GetBuffsInfo field check.
handlers[ "perf" ] = function( _, arg2 )
	if Diagnostics.DiagPerf then Diagnostics.DiagPerf( arg2 ) end
	return
end
	-- /mui dumpstock — log SoulTalents addon state + ContextActionbar widget
	-- tree, to wire the spark-bar click + residual stock-bar texture.
handlers[ "dumpstock" ] = function()
	if Diagnostics.DiagDumpStock then Diagnostics.DiagDumpStock() end
	return
end
	-- /mui dumpsoul — focused dump of just the SoulTalents addon tree.
handlers[ "dumpsoul" ] = function()
	if Diagnostics.DiagDumpSoul then Diagnostics.DiagDumpSoul() end
	return
end
	-- /mui dumpplates — Plates tree + a verdict per PLATES_CHILDREN name, to find
	-- where the live client keeps the stock frames (the Pet one isn't a direct child).
handlers[ "dumpplates" ] = function()
	if Diagnostics.DiagDumpPlates then Diagnostics.DiagDumpPlates() end
	return
end
	-- /mui np3d [names|size|scale|unit|interact|threat|quest|markers|tex|overtip]
	-- <val> — nameplates status dump plus the engine probes (see diagNp3d).
	-- The v2 fade probes are gone: their verdict is in, SetFade dims a
	-- scene-attached plate whole.
handlers[ "np3d" ] = function( _, arg2, arg3 )
	if Diagnostics.DiagNp3d then Diagnostics.DiagNp3d( arg2, arg3 ) end
	return
end
	-- /mui bagprobe [probe] [a] [b] — the bags-and-bank phase-0 probe (see
	-- diagBagProbe). It takes one argument more than the rest, so re-split.
handlers[ "bagprobe" ] = function( _, _, _, argsStr )
	local _, s1, s2, s3 = Config.muiConsole:GetArgs( argsStr or "", 4 )
	if type( s1 ) ~= "string" then s1 = nil end
	if type( s2 ) ~= "string" then s2 = nil end
	if type( s3 ) ~= "string" then s3 = nil end
	if Diagnostics.DiagBagProbe then Diagnostics.DiagBagProbe( s1 or "", s2, s3 ) end
	return
end
	-- /mui mapprobe [probe] [a] [b] — the stock-minimap phase-0 probe (see
	-- diagMapProbe); split the same way as bagprobe.
handlers[ "mapprobe" ] = function( _, _, _, argsStr )
	local _, s1, s2, s3 = Config.muiConsole:GetArgs( argsStr or "", 4 )
	if type( s1 ) ~= "string" then s1 = nil end
	if type( s2 ) ~= "string" then s2 = nil end
	if type( s3 ) ~= "string" then s3 = nil end
	if Diagnostics.DiagMapProbe then Diagnostics.DiagMapProbe( s1 or "", s2, s3 ) end
	return
end
	-- /mui dumpopts [подстрока] — walk the game-options tree to find the
	-- stock over-head HP bar option (see diagDumpOpts).
handlers[ "dumpopts" ] = function( _, arg2 )
	if Diagnostics.DiagDumpOpts then Diagnostics.DiagDumpOpts( arg2 ) end
	return
end
	-- /mui dumpovertip — census of ContextOvertip/Map (the over-head label
	-- layer lives there, see diagDumpOvertip).
handlers[ "dumpovertip" ] = function()
	if Diagnostics.DiagDumpOvertip then Diagnostics.DiagDumpOvertip() end
	return
end
	-- /mui partydiag — dump leader cache + per-slot member info so we
	-- can diagnose why the leader marker isn't appearing on a slot.
handlers[ "partydiag" ] = function()
	if E.Group.DiagParty then E.Group.DiagParty() end
	return
end
	-- /mui 3dpos <role> <y>     — live-tune SetCharacterScenePosition for role
	-- /mui 3dscale <role> <s>   — live-tune SetCharacterSceneScaleFactor for role
	-- /mui 3dz <role> <z>       — live-tune posZ (depth) for role
	-- /mui 3drot <role> <deg>   — live-tune RotateCharacterScene angle (degrees)
handlers[ "3dscale" ] = function( arg, arg2, arg3 )
	local role = arg2
	local val  = tonumber( arg3 )
	local s    = Portraits.portraitState3D and Portraits.portraitState3D[ role ]
	if not s or not val then
		Formatting.ChatSay( "notice", "[3D] usage: /mui " .. arg .. " <player|target> <number>" )
		return
	end
	if arg == "3dpos" then
		mission.SetCharacterScenePosition(s.sceneSlot, { posX = 0.0, posY = val, posZ = 0.0 })
		Formatting.ChatSay( "notice", string.format( "[3D] %s posY=%s", role, tostring( val ) ) )
	elseif arg == "3dscale" then
		mission.SetCharacterSceneScaleFactor(s.sceneSlot, val)
		s.tuneScale = val
		Formatting.ChatSay( "notice", string.format( "[3D] %s scale=%s", role, tostring( val ) ) )
	elseif arg == "3dz" then
		mission.SetCharacterScenePosition(s.sceneSlot, { posX = 0.0, posY = 0.0, posZ = val })
		s.tunePosZ = val
		Formatting.ChatSay( "notice", string.format( "[3D] %s posZ=%s", role, tostring( val ) ) )
	elseif arg == "3drot" then
		mission.RotateCharacterScene(s.sceneSlot, math.rad( val ))
		Formatting.ChatSay( "notice", string.format( "[3D] %s rotate=%s deg", role, tostring( val ) ) )
	end
	return
end
	-- /mui 3dlist  — dump all currently active tunes (user saves + presets) to chat.
handlers[ "3dlist" ] = function()
	local saved = (Config.profile and Config.profile.portraits3DTune) or {}
	Formatting.ChatSay( "notice", "[3D] user saves:" )
	local any = false
	for k, v in pairs( saved ) do
		any = true
		Formatting.ChatSay( "notice", string.format( "  %s = scale=%s posZ=%s",
			tostring( k ), tostring( v.scale ), tostring( v.posZ ) ) )
	end
	if not any then Formatting.ChatSay( "notice", "  (none)" ) end
	Formatting.ChatSay( "notice", "[3D] presets:" )
	any = false
	for k, v in pairs( Portraits.PORTRAIT_3D_PRESETS or {} ) do
		any = true
		Formatting.ChatSay( "notice", string.format( "  %s = scale=%s posZ=%s",
			tostring( k ), tostring( v.scale ), tostring( v.posZ ) ) )
	end
	if not any then Formatting.ChatSay( "notice", "  (none)" ) end
	return
end
	-- /mui 3dsave <role>  — persist current {scale, posZ}: for target under the
	--                       bound unit's race key, for player into its own pair.
	-- /mui 3dwipe <role>  — target: remove the saved tune for that race;
	--                       player: back to the default pair (4.0 / -6.0).
handlers[ "3dsave" ] = function( arg, arg2 )
	local role = arg2
	local s = Portraits.portraitState3D and Portraits.portraitState3D[ role ]
	if not s then
		Formatting.ChatSay( "notice", "[3D] usage: /mui " .. arg .. " <player|target>" )
		return
	end
	-- The player frame never reads the race tunes (setPortrait3D): it reads
	-- its own pair, the one the player page's 3D scale / camera Z steppers
	-- write. Saving a race tune for it changed nothing.
	if role == "player" then
		if arg == "3dsave" then
			if not s.unitId then
				Formatting.ChatSay( "notice", "[3D] no unit currently bound to player" )
				return
			end
			Config.profile.portraits3DPlayerScale = s.tuneScale or 4.0
			Config.profile.portraits3DPlayerPosZ  = s.tunePosZ  or -6.0
		else
			Config.profile.portraits3DPlayerScale = 4.0
			Config.profile.portraits3DPlayerPosZ  = -6.0
			s.tuneScale, s.tunePosZ = 4.0, -6.0
			if s.unitId then
				mission.SetCharacterSceneScaleFactor( s.sceneSlot, 4.0 )
				mission.SetCharacterScenePosition( s.sceneSlot, { posX = 0.0, posY = 0.0, posZ = -6.0 } )
			end
		end
		if Config.SaveSettings then Config.SaveSettings() end
		Formatting.ChatSay( "notice", string.format( "[3D] %s player frame: scale=%s posZ=%s",
			arg == "3dsave" and "saved" or "reset",
			tostring( Config.profile.portraits3DPlayerScale ), tostring( Config.profile.portraits3DPlayerPosZ ) ) )
		return
	end
	if not s.raceKey then
		Formatting.ChatSay( "notice", "[3D] no unit currently bound to " .. tostring( role ) )
		return
	end
	Config.profile.portraits3DTune = Config.profile.portraits3DTune or {}
	if arg == "3dsave" then
		Config.profile.portraits3DTune[ s.raceKey ] = {
			scale = s.tuneScale or 4.0,
			posZ  = s.tunePosZ  or -6.0,
		}
		if Config.SaveSettings then Config.SaveSettings() end
		Formatting.ChatSay( "notice", string.format( "[3D] saved %s: scale=%s posZ=%s",
			tostring( s.raceKey ), tostring( s.tuneScale ), tostring( s.tunePosZ ) ) )
	else
		Config.profile.portraits3DTune[ s.raceKey ] = nil
		if Config.SaveSettings then Config.SaveSettings() end
		Formatting.ChatSay( "notice", string.format( "[3D] wiped tune for %s", tostring( s.raceKey ) ) )
	end
	return
end
	-- /mui ace — opens the AceGUI dialog (the default /mui) with diagnostics:
	-- the container bind / PushBack / reposition trace AND a per-pane layout
	-- dump go to the GAME LOG (mods.txt, category ModernUI, tags [scroll] /
	-- [AceGUI]) — chat truncates and can't be attached to a report.
handlers[ "ace" ] = function()
	local AceGUI = LibStub( "AceGUI-Allods", true )
	local backend = AceGUI and AceGUI.AllodsBackend
	if backend and backend.SetScrollDiag then backend:SetScrollDiag( true ) end
	Formatting.ChatSay( "notice", "[mui] ace diag -> game log mods.txt, tags [scroll]/[AceGUI]" )
	if E and E.Config and Config.OpenDialog then Config:OpenDialog() end
	return
end

local commands = {}
for _, command in ipairs( MUI_COMMANDS ) do
	local handler = handlers[ command.names[ 1 ] ]
	for _, alias in ipairs( command.names ) do commands[ alias ] = handler end
end
Diagnostics.commands = commands

local function handleMuiCommand( argsStr )
	local a1, a2, a3 = Config.muiConsole:GetArgs( argsStr or "", 3 )
	-- GetArgs terminates with the end-of-string POSITION (1e9) right after
	-- the last real argument, so a NUMBER lands in the next slot whenever
	-- the user typed fewer tokens than requested (live catch: bare
	-- "/mui dumpopts" ran with filter='1000000000'). Arguments are strings.
	if type( a1 ) ~= "string" then a1 = nil end
	if type( a2 ) ~= "string" then a2 = nil end
	if type( a3 ) ~= "string" then a3 = nil end
	local arg, arg2, arg3 = a1 or "", a2 or "", a3 or ""
	if commands[ arg ] then return commands[ arg ]( arg, arg2, arg3, argsStr ) end
	-- bare /mui: the ElvUI-style AceConfig dialog (toggle); the diagnostics
	-- variant is /mui ace.
	Config.MuiToggleConfig()
end

function Config:RegisterCommand()
	Config.muiConsole:RegisterChatCommand( "mui", handleMuiCommand )
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Build a dependency table from the same rows that create the controls.
-- A flag is consumed at most once, even when several controls share it.
