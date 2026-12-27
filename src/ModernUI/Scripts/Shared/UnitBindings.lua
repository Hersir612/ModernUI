-- SPDX-License-Identifier: GPL-3.0-or-later

local Widgets = E.Widgets

function E.Bars.BindBar( group, barName )
	local bar = group and group:GetChildChecked( barName, false )
	if not bar then return nil, nil, nil, nil end
	-- Absorb (HP bars) and CastIcon (cast bars) are OPTIONAL children, so they go
	-- through GetChildUnchecked: the checked variant logs a C-side error + stack
	-- on every miss (the second arg is `recursive`, not `mustExist`, and pcall
	-- doesn't suppress an engine-side log). Fill/BarText stay checked — a bar
	-- without them is a broken XDB and should shout.
	local extra = bar:GetChildUnchecked( "Absorb", false )
		or bar:GetChildUnchecked( "CastIcon", false )
	return bar,
		bar:GetChildChecked( "Fill",    false ),
		bar:GetChildChecked( "BarText", false ),
		extra
end

Widgets.byReactor = {}

function Widgets.AssertReactorLocked( reactor )
	local entry = Widgets.byReactor[ reactor ]
	if entry and entry.disabled and reactor:DNDGetState() ~= DND_STATE_NOT_REGISTERED then
		reactor:DNDEnable( false )
	end
end
