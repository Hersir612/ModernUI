-- SPDX-License-Identifier: GPL-3.0-or-later
local ok, BASE = ...

local profile = { colors = { buffPositive = { r = 1, g = 1, b = 1, a = 1 } }, ownDebuffsLarger = true }
local auras = { BUFF_MODE_SPLIT = E.Auras.BUFF_MODE_SPLIT, BUFF_MODE_TARGET_SPLIT = E.Auras.BUFF_MODE_TARGET_SPLIT }
local avatarReads, producers = 0, 0
local effects = {
	{ id = 1, texture = "other", casterId = 7 },
	{ id = 2, texture = "other", casterId = 8 },
	{ id = 3, texture = "mine", casterId = 42 },
	{ id = 4, texture = "mine" },
	{ id = 5, texture = "overflow" },
	{ id = 6, texture = "aspect", isPositive = true },
	{ id = 7, isPositive = true },
	{ id = 8, texture = "late", isPositive = true },
}
local env = setmetatable( {
	E = { Config = { profile = profile }, Auras = auras, Formatting = {} },
	avatar = { GetId = function() avatarReads = avatarReads + 1; return 42 end },
	object = {
		GetBuffProducer = function( id )
			producers = producers + 1
			return { casterId = id == 4 and 42 or 7 }
		end,
		GetBuffsInfo = function() return effects end,
	},
}, { __index = _G } )
setfenv( assert( loadfile( BASE .. "Shared/Formatting.lua" ) ), env )()
setfenv( assert( loadfile( BASE .. "Shared/Auras.lua" ) ), env )()

local slots = {}
for i = 1, 4 do
	local w = {}
	function w:Show( shown ) self.shown = shown end
	function w:GetPlacementPlain() return {} end
	function w:SetPlacementPlain( p ) self.size = p.sizeX end
	function w:SetBackgroundColor() end
	function w:SetBackgroundTexture( texture ) self.texture = texture end
	slots[ i ] = { slot = w, state = {} }
end

local function refresh( infos )
	auras.RefreshBuffSlots( slots, 9, auras.BUFF_MODE_TARGET_SPLIT, 6, nil, infos, 1000 )
end
refresh( effects )
ok( slots[ 3 ].state.buffId == 3 and slots[ 4 ].state.buffId == 4 and slots[ 4 ].slot.size == 32,
	"target strip: two late own effects displace earlier foreign debuffs" )
ok( producers == 1, "target strip: stop querying producers once own debuffs fill the row" )
ok( slots[ 1 ].slot.texture == "late" and not slots[ 2 ].slot.shown,
	"target strip: continue looking for positive effects after filling the negative row" )

local decoded = auras.DecodeBuffInfos( { 1, 2, 3, 4 }, {} )
auras.DecodeBuffInfos( { 2, 99, 1, 3 }, decoded )
refresh( decoded )
ok( #decoded == 3 and slots[ 3 ].state.buffId == 3 and slots[ 4 ].state.buffId == 2
	and slots[ 4 ].slot.size == 24 and not slots[ 1 ].slot.shown,
	"target strip: shrink the batch, drop missing ids and keep foreign order after own debuffs" )

avatarReads, producers = 0, 0
refresh( { effects[ 8 ] } )
ok( avatarReads == 0 and not slots[ 3 ].slot.shown and not slots[ 4 ].slot.shown,
	"target strip: a positive-only batch clears old debuffs without reading the avatar" )
avatarReads, producers = 0, 0
profile.ownDebuffsLarger = false
refresh( effects )
ok( avatarReads == 0 and producers == 0 and slots[ 3 ].state.buffId == 1 and slots[ 4 ].state.buffId == 2
	and slots[ 3 ].slot.size == 24, "target strip: disabling priority restores engine order and size" )
