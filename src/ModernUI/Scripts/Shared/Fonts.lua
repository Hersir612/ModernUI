-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Config = E.Config
local Fonts = E.Fonts

--------------------------------------------------------------------------------
-- ModernUI :: Fonts
--
-- Runtime font configuration — Targeter-inspired. Universe's production code
-- (Scripts/!sources/common/Utils.lua) uses widget:SetFormat( wstring ) to
-- replace a TextView's format string at runtime. SetTextAttributes was tried
-- first but didn't visibly affect this client; SetFormat does.
--
-- After SetFormat the slot still exists in the new format, but its current
-- value is dropped. So apply order matters: applyFontSettings is called from
-- applyAllRefresh BEFORE refreshPlayer/Target/etc — those re-populate the
-- text via SetVal on the next tick.
--
-- Registry entry: { getter, baseSize, slot, alignx, color }
--   getter  — closure returning the widget (lazy: globals may not be bound)
--   baseSize — fontsize from the widget's original FormatFileRef .txt
--   slot    — slot name in <r name='SLOT'/> placeholder (default "text")
--   alignx  — "left" / "center" / "right" (default "left")
--   color   — optional hex like "0xff90ff90" or nil (no color attr)
--------------------------------------------------------------------------------


function Fonts.RegisterFontTarget( getter, baseSize, slot, alignx, color, classColor )
	if not getter or not baseSize then return end
	table.insert( Fonts.FONT_TARGETS, {
		getter  = getter,
		baseSize = baseSize,
		slot    = slot   or "text",
		alignx  = alignx or "left",
		color   = color, -- may be nil
		classColor = classColor,
	} )
end

function Fonts.ApplyFontTo( widget, t )
	if not widget or not widget.SetFormat then return end
	if not Config.profile then return end
	local fontName = Config.profile.uiFontName or "AllodsFantasy"
	local scale    = tonumber( Config.profile.uiFontScale ) or 1.0
	if scale < 0.5 then scale = 0.5 end
	if scale > 2.5 then scale = 2.5 end
	local sz = math.floor( t.baseSize * scale + 0.5 )
	if sz < 6 then sz = 6 end

	local colorAttr = ""
	if t.color then colorAttr = " color='" .. tostring( t.color ) .. "'" end
	-- uiFontShadow: ElvUI-port toggle. Allods text body only exposes the
	-- shadow attribute (no native outline), so the dropdown collapses to
	-- a SHADOW/NONE pair. Default true matches the legacy hardcoded "1".
	local shadowVal = (Config.profile.uiFontShadow == false) and "0" or "1"
	local content = "<r name='" .. (t.slot or "text") .. "'/>"
	if t.classColor then content = "<rs class='color'>" .. content .. "</rs>" end
	local fmt = "<body alignx='" .. (t.alignx or "left") ..
	            "' fontname='" .. tostring( fontName ) ..
	            "' fontsize='" .. tostring( sz ) ..
	            "' shadow='" .. shadowVal .. "'" .. colorAttr ..
	            ">" .. content .. "</body>"
	widget:SetFormat(userMods.ToWString( fmt ))
end

function Fonts.ApplyFontSettings()
	if not Config.profile then return end
	for _, t in ipairs( Fonts.FONT_TARGETS ) do
		local w = t.getter()
		if w then Fonts.ApplyFontTo( w, t ) end
	end
	if E.Group.ApplySlotFonts then E.Group.ApplySlotFonts() end
	-- SetFormat clears each target widget's slot value, so the text/name caches
	-- in Bars.lua must be invalidated — otherwise a refresh that produces the
	-- same string would be skipped and the slot would stay blank.
	if Bars.TextCacheFlush then Bars.TextCacheFlush() end
	if Bars.NameCacheFlush then Bars.NameCacheFlush() end
end
