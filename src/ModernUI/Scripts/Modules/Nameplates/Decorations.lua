-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

-- Optional children are allocated on first use. All coordinates refer to
-- the plate surface, including the side margins reserved for long names.
NP.view = {}
local V = NP.view
local white = { r=1, g=1, b=1, a=1 }
local shine = { r=1, g=1, b=1, a=0.16 }
local muted = { r=0, g=0, b=0, a=0.32 }
local clock = {}
local function hide( h, key )
	local t = h.extras and h.extras[ key ]
	if t and t.on then t.w:Show( false ); t.on = false end
end
V.hide = hide

local function child( h, key, text, layer )
	h.extras = h.extras or {}
	local t = h.extras[ key ]
	if not t then
		local template = text and h.nameW or h.fill
		local w = h.w:CreateChildByDesc( template:GetWidgetDesc() )
		if not w or not w:IsValid() then return end
		w:SetName( "Np" .. key )
		w:SetPriority( layer or (text and 7 or 3) )
		t = { w = w }
		h.extras[ key ] = t
	end
	if not t.on then t.w:Show( true ); t.on = true end
	return t
end

local function position( t, x, y, width, height )
	x, y = math.floor( x ), math.floor( y )
	width, height = math.max( 1, math.floor( width ) ), math.max( 1, math.floor( height ) )
	if t.x == x and t.y == y and t.width == width and t.height == height then return end
	t.x, t.y, t.width, t.height = x, y, width, height
	t.w:SetPlacementPlain( { alignX=WIDGET_ALIGN_LOW, alignY=WIDGET_ALIGN_LOW,
		posX=x, posY=y, sizeX=width, sizeY=height, highPosX=0, highPosY=0 } )
end

function V.box( h, key, color, x, y, w, height, tex, layer )
	if not color or w < 1 then hide( h, key ); return end
	local t = child( h, key, false, layer )
	if not t then return end
	position( t, x, y, w, height )
	if tex and t.tex ~= tex then t.w:SetBackgroundTexture( tex ); t.tex = tex end
	if t.r ~= color.r or t.g ~= color.g or t.b ~= color.b or t.a ~= color.a then
		t.w:SetBackgroundColor( color )
		t.r, t.g, t.b, t.a = color.r, color.g, color.b, color.a
	end
	return t.w
end

function V.font( w, size, align, nameLine )
	local tags = "<rs class='color'><r name='text'/></rs>"
	if nameLine then
		tags = tags .. "<rs class='levelColor'><r name='level'/></rs><rs class='color'><r name='mark'/></rs>"
	end
	local fmt = "<body alignx='" .. align .. "' shadow='1' fontsize='" .. size .. "'>" .. tags .. "</body>"
	w:SetFormat( userMods.ToWString( fmt ) )
end

function V.label( h, key, value, x, y, width, size, align, css )
	if not value or value == "" then hide( h, key ); return end
	local t = child( h, key, true )
	if not t then return end
	position( t, x, y, width, size + 4 )
	if t.size ~= size or t.align ~= align then
		t.size, t.align, t.text, t.css = size, align, nil, nil
		V.font( t.w, size, align )
	end
	if t.text ~= value then
		t.text = value
		t.w:SetVal( "text", userMods.ToWString( value ) )
	end
	css = css or "ColorWhite"
	if t.css ~= css then t.css = css; t.w:SetClassVal( "color", css ) end
end

function V.forget( h )
	clock[ h ], h.castData, h.timedAuras = nil, nil, nil
end

function V.clear( h, prefix )
	if h.extras then
		for key in pairs( h.extras ) do
			if not prefix or key:sub( 1, #prefix ) == prefix then hide( h, key ) end
		end
	end
	if not prefix then
		V.forget( h )
		h.hpCritical, h.styleCleared = nil, h.extras ~= nil
	end
end

function V.outline( h, key, c, x, y, w, height, size )
	if not c or size <= 0 then V.clear( h, key ); return end
	V.box( h, key.."T", c, x, y, w, size )
	V.box( h, key.."B", c, x, y+height-size, w, size )
	V.box( h, key.."L", c, x, y, size, height )
	V.box( h, key.."R", c, x+w-size, y, size, height )
end

-- GetTextRect reads the previous render. Wait through a frame boundary
-- even when an event changes the text just before the frame callback.
-- Each visible name owns at most one cancellable queue entry.
local head, tail, frame = nil, nil, 0
local activeNames = {}
local unitsPerPixel

local function dequeue( item )
	if not item.due then return end
	if item.prev then item.prev.next = item.next else head = item.next end
	if item.next then item.next.prev = item.prev else tail = item.prev end
	item.prev, item.next, item.due = nil, nil, nil
end

local function queue( item, delay )
	item.due, item.prev = frame + delay, tail
	if tail then tail.next = item else head = item end
	tail = item
end

function V.releaseName( h )
	local item = activeNames[ h ]
	if item then dequeue( item ); activeNames[ h ] = nil end
	h.nameText = nil
end

-- The detail row can use both outer margins above the badges. Anchor it to
-- the actual name column, including the HP reservation and text padding.
function V.detail( h )
	if not h.detailText or h.markOnly then hide( h, "Detail" ); return end
	local align = h.nameAlign or h.labelAlign
	local inset = h.backdrop and 3 or 0
	local left, right = 2, NP.NpBoxWidth( h.fullW ) - 2
	if align == "left" then
		left = h.pad + inset
	elseif align == "right" then
		right = h.pad + h.labelBase - inset
	else
		right = 2*h.pad + h.labelBase - left
	end
	local y = h.nameY - NP.rules.detailHeight + math.min( 0, Config.profile.npNameOffset )
	V.label( h, "Detail", h.detailText, left, y, right-left, 12, align,
		h.questDetail and "ColorWarmYellow" or nil )
end

-- NpName stretches between two insets. Keep the wide field for the
-- previous-frame read, then move its center only for short aligned names.
local function drawName( h, measured )
	local inset = h.backdrop and 3 or 0
	local x, width = h.labelX, h.labelWidth
	local align = h.labelAlign
	local padded = measured and measured + inset*2 or h.labelBase
	if h.centerLong then
		if not measured or padded > h.labelBase then
			align = "center"
		elseif align ~= "center" then
			local shift = h.labelBase - padded
			width = width - shift
			if align == "right" then x = x + shift end
			-- GetTextRect rounds to pixels. A field exactly that wide may
			-- trigger ellipsis. Keep three spare units on each side.
			inset = math.min( inset, math.floor( (width-measured)/2 ) - 3 )
		end
	end
	if h.nameAlign ~= align then
		h.nameAlign = align
		if h.detailText then V.detail( h ) end
	end
	local low, high = x+inset, NP.NpBoxWidth( h.fullW )-x-width+inset
	if h.nameLow ~= low or h.nameHigh ~= high or h.nameTop ~= h.labelY or h.nameSize ~= h.labelHeight then
		h.nameLow, h.nameHigh, h.nameTop, h.nameSize = low, high, h.labelY, h.labelHeight
		h.nameW:SetPlacementPlain( { posX=low, highPosX=high, posY=h.labelY, sizeY=h.labelHeight } )
	end
	if not h.backdrop then hide( h, "StyleNameBg" ); return end
	local box = math.min( h.labelWidth, math.max( padded, h.barMinimum and h.labelBase or 0 ) )
	local space = h.labelBase - box
	local bx = h.pad + (align == "center" and space/2 or align == "right" and space or 0)
	V.box( h, "StyleNameBg", muted, bx, h.labelY, box, h.labelHeight, nil, 5 )
end

function V.nameMeasurement( h )
	return activeNames[ h ]
end

function V.nameBackdrop( h )
	local item = activeNames[ h ]
	if not h.nameW or not h.labelWidth or h.markOnly or h.replaced
		or not (Config.profile.npShowName or h.nameOnlyOn) then
		if item then dequeue( item ) end
		hide( h, "StyleNameBg" )
		return
	end
	if not (h.backdrop or h.centerLong) then
		if item then dequeue( item ); activeNames[ h ] = nil end
		drawName( h )
		return
	end
	if not item then
		item = { plate = h }
		activeNames[ h ] = item
	end
	local available = h.labelWidth - (h.backdrop and 6 or 0)
	if item.text ~= h.nameText or item.key ~= h.nameGeometry or item.available ~= available then
		dequeue( item )
		item.text, item.key, item.available = h.nameText, h.nameGeometry, available
		item.width, item.pixels, item.fallback, item.rect, item.tries = nil, nil, nil, nil, 0
	end
	drawName( h, item.width )
	if item.text and item.text ~= "" and not item.width and not item.due then queue( item, 2 ) end
end

local function textScale()
	if not unitsPerPixel then
		local p = common.GetPosConverterParams()
		unitsPerPixel = p and p.fullVirtualSizeX and p.realSizeX and p.realSizeX > 0
			and p.fullVirtualSizeX / p.realSizeX or 1
	end
	return unitsPerPixel
end

function V.nameScaleChanged()
	unitsPerPixel = nil
	for h, item in pairs( activeNames ) do
		item.key = nil
		V.nameBackdrop( h )
	end
end

local function estimateWidth( h, text )
	-- Count UTF-8 sequences once. Unpaired Windows-1251 bytes count
	-- individually, including lowercase Cyrillic.
	local chars = text:gsub( "[\194-\223][\128-\191]", "." )
		:gsub( "[\224-\239][\128-\191][\128-\191]", "." )
		:gsub( "[\240-\244][\128-\191][\128-\191][\128-\191]", "." )
	return math.ceil( #chars * (h.labelHeight-2) * (h.uppercase and 0.72 or 0.6) )
end

-- The API card uses a rect in the example and lists four coordinates
-- as results. Accept both representations from one previous-frame read.
local function textBounds( rect, _, width, height )
	if type( rect ) == "table" then return rect.sizeX, rect.sizeY, "table" end
	return width, height, type( rect ) == "number" and "tuple" or type( rect )
end

function V.measureNames()
	frame = frame + 1
	for _ = 1, 8 do
		local item = head
		if not item or item.due > frame then break end
		dequeue( item )
		local h = item.plate
		if h.nameW and h.nameW:IsValid() then
			local width, height, shape = textBounds( h.nameW:GetTextRect() )
			item.rect = shape
			item.tries = item.tries + 1
			if type( width ) == "number" and width > 0 and type( height ) == "number" and height > 0 then
				local scale = textScale()
				local measured = width * scale
				item.pixels, item.width = width, math.ceil( measured )
				-- Client 18 can return the whole field even for a short name.
				-- Allow one physical pixel of rounding. Keep the measurement
				-- for text within one em of filling the field or overflowing it.
				if math.abs( measured - item.available ) <= scale then
					local estimate = estimateWidth( h, item.text )
					if estimate + (h.labelHeight-2) < item.available then
						item.width, item.fallback = estimate, "field-width"
					end
				end
			elseif item.tries < 2 then
				queue( item, 2 )
			else
				item.fallback = (type( width ) ~= "number" or type( height ) ~= "number") and "missing-rect"
					or width <= 0 and "empty-width" or "empty-height"
				item.width = estimateWidth( h, item.text )
			end
			if item.width then drawName( h, item.width ) end
		else
			V.releaseName( h )
		end
	end
end

function V.healthStyle( h )
	h.styleCleared = nil
	local s, x, y, w, bh = Config.profile, h.pad, h.barY, h.fullW, h.bh
	V.clear( h, "Style" )
	V.nameBackdrop( h )
	if h.nameOnlyOn then return end
	if s.npTexture == "shine" then V.box( h, "StyleShine", shine, x+2, y, w-4, bh/2 )
	elseif s.npTexture == "stripes" then
		for i=1, 4 do V.box( h, "StyleStripe"..i, muted, x+w*i/5, y, 1, bh ) end
	end
	V.outline( h, "StyleEdge", s.colors.npOutline, x+(w-h.barFillW)/2, y, h.barFillW, bh, math.min(s.npBorder, math.floor(bh/2)) )
	local n = 0
	for tick in s.npThresholds:gmatch( "%d+" ) do
		local pct = tonumber( tick )
		if pct > 0 and pct < 100 and n < 8 then
			n = n + 1
			V.box( h, "StyleTick"..n, white, x+2+(w-4)*pct/100, y, 1, bh )
		end
	end
end

function V.health( h, pct, info )
	local s = Config.profile
	local absorb = info.additionalPercents or (info.limit and info.limit > 0 and
		(info.additionalValue or 0) * 100 / info.limit) or 0
	local w = h.barFillW
	local visible = math.min( absorb, 100 )
	V.box( h, "Shield", s.npAbsorb and absorb > 0 and s.colors.absorb,
		h.pad + (h.fullW-w)/2 + w*math.min(pct,100-visible)/100, h.barY, w*visible/100, 3 )
	V.box( h, "Immune", s.npInvulnerable and info.isInvulnerable and s.colors.invulnerable,
		h.pad, h.barY+h.bh-3, h.fullW, 3 )
	local critical = s.npCriticalGlow and pct <= s.npCriticalHealthPct and s.npCriticalHealthPct > 0
	if critical or critical ~= h.hpCritical then
		h.hpCritical = critical
		V.outline( h, "Critical", critical and s.colors.npHealthCrit, h.pad+2, h.barY, h.fullW-4, h.bh, 2 )
	end
end

-- Stepped triangles keep their colour, scale and orientation without
-- relying on a particular client's font glyphs or texture groups.
local function arrow( h, side, color, cx, cy, dx, dy )
	local size = Config.profile.npArrowSize
	local step = math.ceil( size/6 )
	for i=0,5 do
		local span = math.ceil( size*(6-i)/6 )
		local w, height = dx == 0 and span or step, dy == 0 and span or step
		V.box( h, "Arrow"..side..i, color, cx+dx*i*step-w/2, cy+dy*i*step-height/2, w, height )
	end
end

function V.mark( h, mode )
	local s = Config.profile
	local target = mode == "target" and s.npTargetHighlight
	local hover = mode == "hover" and s.npHoverHighlight
	local style = s.npArrows
	if h.markOnly or (h.nameOnlyOn and not s.npNameTarget) then target, hover = false, false end
	local x, y, w = h.pad, h.nameOnlyOn and h.nameY or h.barY, h.fullW
	local bh = h.nameOnlyOn and h.nameH or h.bh
	local c = target and s.colors.npTargetBorder or s.colors.npHoverBorder
	local tint = (target and s.npTargetWash) or (hover and s.npHoverWash) or (target and h.nameOnlyOn)
	V.box( h, "Wash", tint and { r=c.r, g=c.g, b=c.b, a=0.26 }, x, y, w, bh )
	local sides = style == "both" or style == "sides"
	local nameArrows = h.nameOnlyOn and target and sides or nil
	if h.nameArrows ~= nameArrows then
		h.nameArrows = nameArrows
		NP.nameRoom( h )
	end
	if not target or style == "off" then V.clear( h, "Arrow" ); return end
	local gap = s.npArrowGap + s.npArrowSize
	if s.npArrowClass and E.UnitEvents.roleUnit.player then
		local cls = E.Units.UnitClass( E.UnitEvents.roleUnit.player )
		c = cls and s.classColors[ cls.className ] or c
	end
	if style == "both" or style == "top" then arrow( h, "T", c, x+w/2, 2, 0, 1 ) end
	if sides then
		-- Six rounded steps can be wider than the requested arrow size.
		if nameArrows then gap = s.npArrowGap + 6*math.ceil( s.npArrowSize/6 ) end
		arrow( h, "L", c, x-gap, y+bh/2, 1, 0 )
		arrow( h, "R", c, x+w+gap, y+bh/2, -1, 0 )
	end
end

local function tickCast( h, now )
	local d = h.castData
	local remain = math.max( 0, d.frozen or (d.ends - now) )
	local s = Config.profile
	if s.npCastTimer then
		V.label( h, "CastTime", string.format( "%.1f", remain/1000 ), d.timeX, d.timeY, d.timeW, d.timeSize, "right" )
	end
	if s.npCastSpark then
		V.box( h, "CastSpark", white, h.castX + (h.castFillW-2)*(1-remain/d.duration), h.castY, 2, h.castHeight )
	end
end

function V.castOff( h )
	V.clear( h, "Cast" )
	h.castData = nil
	if not h.timedAuras then clock[ h ] = nil end
	if h.replaced then
		h.nameW:Show( not h.markOnly and (Config.profile.npShowName or h.nameOnlyOn) )
		h.replaced = nil
		V.nameBackdrop( h )
	end
end

function V.cast( h, e, remaining, now, victim, icon )
	V.castOff( h )
	local s, fs = Config.profile, Config.profile.npCastFont
	local name = e.name and userMods.FromWString( e.name ) or ""
	local special = NP.NpListEntry( s.npCastList, name, e.spellId )
	local color = special and (special.color or s.colors.npDanger) or (e.isChannel and s.npCastChannel and s.colors.npChannel)
	if color and not e.frozen then h.castFill:SetBackgroundColor( color ) end
	local x, y, w = h.castX, h.castY, h.castFillW
	local left, right = x, x+w
	if special then V.outline( h, "CastImportant", color, x-1, y-1, w+2, h.castHeight+2, 1 ) end
	if s.npCastIcon ~= "off" then
		local tex = icon or (e.spellId and spellLib.GetIcon( e.spellId )) or E.Cast.castIconByName[ name ]
		if tex then
			local size = math.max( 14, h.castHeight )
			local ix = s.npCastIcon == "left" and x-size-2 or x+w+2
			V.box( h, "CastIcon", white, ix, y, size, size, tex )
			if s.npCastIcon == "left" then left = ix else right = ix+size end
		end
	end
	-- Keep the target in its own field, beyond the bar and any right-hand icon.
	if s.npCastVictim and victim and victim ~= "" then
		local width = NP.NpBoxWidth( h.fullW )-right-6
		local size = math.min( fs, math.floor( width/5 ) )
		V.label( h, "CastVictim", "> "..victim, right+4, y+(h.castHeight-size-4)/2, width, size, "left", "ColorWarmYellow" )
	end
	-- Reserve the widest timer once, so the spell stays put as seconds elapse.
	local timeW, timeSize = 0, fs
	if s.npCastTimer then
		local needed = math.ceil( #string.format( "%.1f", e.duration/1000 ) * fs * 0.66 ) + 2
		timeW = math.min( w-2, needed )
		timeSize = math.max( 9, math.floor( fs*timeW/needed ) )
	end
	local ty = y + (h.castHeight-fs-4)/2
	if s.npCastReplace and name ~= "" then
		h.replaced = true
		V.nameBackdrop( h )
		h.nameW:Show( false )
		V.label( h, "CastReplace", name, h.pad, h.nameY, h.fullW+80, fs, "left", "ColorWarmYellow" )
	elseif s.npCastName and name ~= "" then
		local width = w - timeW - (s.npCastTimer and 5 or 2)
		if width < fs*3 then
			V.label( h, "CastLabel", name, 2, ty, left-6, fs, "right" )
		else
			V.label( h, "CastLabel", name, x+1, ty, width, fs, "left" )
		end
	end
	if s.npCastTimer or s.npCastSpark then
		h.castData = { ends=now+remaining, frozen=e.frozen and remaining, duration=e.duration,
			timeX=x+w-timeW-1, timeY=y+(h.castHeight-timeSize-4)/2, timeW=timeW, timeSize=timeSize }
		tickCast( h, now )
		if not e.frozen then clock[ h ] = true end
	end
end

-- A separate baseline under the icon leaves the top-right stack count
-- readable. Keep the label height in sync with V.label's text padding.
local timerFont = 10
V.auraTimerHeight = timerFont+4
local timerUnits
local function durationLabel( left )
	if left <= 0 then return end
	if left < 60 then return tostring( left ) end
	timerUnits = timerUnits or { L.UNIT_M, L.UNIT_H, L.BAGS_CD_DAY }
	return E.Formatting.FormatCooldown( left*1000, timerUnits )
end

local function tickAuras( h, now )
	local live = false
	for _, e in ipairs( h.timedAuras ) do
		local left = math.ceil( (e.ends-now)/1000 )
		if left > 0 then live = true end
		if left ~= e.last then
			e.last = left
			local warn = left > 0 and left <= Config.profile.npAuraExpire
			if Config.profile.npAuraTimers then
				V.label( h, e.key.."Time", durationLabel( left ), math.max( 0, e.x+(e.size-e.timeWidth)/2 ), e.y+e.size,
					e.timeWidth, timerFont, "center",
					warn and "ColorWarmYellow" or "ColorWhite" )
			end
			if warn or e.warn then
				V.outline( h, e.key.."Warn", warn and Config.profile.colors.npDanger, e.x, e.y, e.size, e.size, 2 )
				e.warn = warn
			end
		end
	end
	if not live then h.timedAuras = nil end
end

function V.auraDetails( h, entries )
	V.clear( h, "Aura" )
	local timed = {}
	for i, e in ipairs( entries ) do
		local key = "Aura"..i
		if e.color then V.outline( h, key.."Rim", e.color, e.x, e.y, e.size, e.size, 2 ) end
		if e.ends and (Config.profile.npAuraTimers or Config.profile.npAuraExpire > 0) then
			timed[ #timed+1 ] = { key=key, ends=e.ends, x=e.x, y=e.y, size=e.size, timeWidth=e.timeWidth or e.size }
		end
	end
	h.timedAuras = #timed > 0 and timed or nil
	if h.timedAuras then
		clock[ h ] = true
		tickAuras( h, common.GetAbsTimeMs() )
	elseif not h.castData then clock[ h ] = nil end
end

local due = 0
function NP.NpTimerTick( now )
	if Config.profile.npSmoothTarget and NP.ops and NP.ops.animate then NP.ops.animate( now ) end
	if now < due then return end
	due = now + 100
	for h in pairs( clock ) do
		if h.castData and not h.castData.frozen then tickCast( h, now ) end
		if h.timedAuras then tickAuras( h, now ) end
		if not h.timedAuras and (not h.castData or h.castData.frozen) then clock[ h ] = nil end
	end
	NP.NpDrainAuras( now )
end
