-- SPDX-License-Identifier: GPL-3.0-or-later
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

-- FONT_TARGETS / FONT_NAMES are declared in Globals.lua — Allods forbids
-- implicit global variable declaration outside Global().

function registerFontTarget( getter, baseSize, slot, alignx, color )
	if not getter or not baseSize then return end
	table.insert( FONT_TARGETS, {
		getter  = getter,
		baseSize = baseSize,
		slot    = slot   or "text",
		alignx  = alignx or "left",
		color   = color, -- may be nil
	} )
end

function applyFontTo( widget, t )
	if not widget or not widget.SetFormat then return end
	if not settings then return end
	local fontName = settings.uiFontName or "AllodsFantasy"
	local scale    = tonumber( settings.uiFontScale ) or 1.0
	if scale < 0.5 then scale = 0.5 end
	if scale > 2.5 then scale = 2.5 end
	local sz = math.floor( t.baseSize * scale + 0.5 )
	if sz < 6 then sz = 6 end

	local colorAttr = ""
	if t.color then colorAttr = " color='" .. tostring( t.color ) .. "'" end
	-- uiFontShadow: ElvUI-port toggle. Allods text body only exposes the
	-- shadow attribute (no native outline), so the dropdown collapses to
	-- a SHADOW/NONE pair. Default true matches the legacy hardcoded "1".
	local shadowVal = (settings.uiFontShadow == false) and "0" or "1"
	local fmt = "<body alignx='" .. (t.alignx or "left") ..
	            "' fontname='" .. tostring( fontName ) ..
	            "' fontsize='" .. tostring( sz ) ..
	            "' shadow='" .. shadowVal .. "'" .. colorAttr ..
	            "><r name='" .. (t.slot or "text") .. "'/></body>"
	widget:SetFormat(userMods.ToWString( fmt ))
end

function applyFontSettings()
	if not settings then return end
	for _, t in ipairs( FONT_TARGETS ) do
		local w = t.getter()
		if w then applyFontTo( w, t ) end
	end
	-- SetFormat clears each target widget's slot value, so the text/name caches
	-- in Bars.lua must be invalidated — otherwise a refresh that produces the
	-- same string would be skipped and the slot would stay blank.
	if textCacheFlush then textCacheFlush() end
	if nameCacheFlush then nameCacheFlush() end
end
