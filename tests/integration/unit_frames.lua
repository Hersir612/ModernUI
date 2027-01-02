local ok, BASE, load, doubles = ...

------------------------------------------------------- class bar: only its own variables repaint it
-- EVENT_VARIABLE_VALUE_CHANGED fires for every game-design variable of the
-- avatar; the bar repaints for the ones the current class reads.
do
	local saved = E.ClassBar.RefreshClassBar
	load(BASE .. "Modules/ClassBar/Layout.lua")
	load(BASE .. "Modules/ClassBar/Rows.lua")
	load(BASE .. "Modules/ClassBar/Barriers.lua")
	load(BASE .. "Modules/ClassBar/Wounds.lua")
	load(BASE .. "Modules/ClassBar/WoundTimeline.lua")
	load(BASE .. "Modules/ClassBar/Tooltip.lua")
	load(BASE .. "Modules/ClassBar/Controller.lua")
	local savedClass, savedBar, savedUiHidden = unit.GetClass, E.ClassBar.wtClassBar, E.Visibility.uiHidden
	local shown = true
	unit.GetClass = function() return { className = "WARRIOR" } end
	E.ClassBar.wtClassBar = { Show = function(_, visible) shown = visible end }
	E.Visibility.uiHidden = false
	E.ClassBar.RefreshClassBarOnAvatarCreated()
	ok(shown == false, "class bar: warrior hides the panel when both resources are absent")
	unit.GetClass, E.ClassBar.wtClassBar, E.Visibility.uiHidden = savedClass, savedBar, savedUiHidden
	E.ClassBar.RefreshClassBarOnAvatarCreated()

	local repaints, class = 0, E.ClassBar._classCache
	E.ClassBar.RefreshClassBar = function() repaints = repaints + 1 end
	E.ClassBar.OnVariableValueChanged({ sysName = "QuestCounterSomething" })
	ok(repaints == 0, "class bar: a variable no bar reads repaints nothing")
	E.ClassBar._classCache = "PALADIN"
	E.ClassBar.OnVariableValueChanged({ sysName = "PriestZeal" })
	ok(repaints == 0, "class bar: a priest variable cannot repaint the paladin bar")
	E.ClassBar.OnVariableValueChanged({ sysName = "LightCanon" })
	E.ClassBar._classCache = "PRIEST"
	E.ClassBar.OnVariableValueChanged({ sysName = "PriestZeal" })
	ok(repaints == 2, "class bar: a class variable and a priest source repaint (" .. repaints .. ")")
	E.ClassBar.OnVariableValueChanged({})
	ok(repaints == 3, "class bar: no sysName, repaint anyway")
	E.ClassBar.RefreshClassBar, E.ClassBar._classCache = saved, class
end

------------------------------------------------------- target change: one repaint, by the resolver
-- The oUF resolver repaints the target frame through PostUnitChanged; the
-- engine-event handler keeps the side effects and repaints nothing itself.
do
	local repaints, casts = 0, 0
	local saved = { refreshTarget = E.Target.RefreshTarget, swapTargetCast = E.Cast.SwapTargetCast,
		npOnTargetChanged = E.Nameplates.NpOnTargetChanged, enforceStockPlates = E.Stock.EnforceStockPlates }
	E.Target.RefreshTarget = function() repaints = repaints + 1 end
	E.Cast.SwapTargetCast = function() casts = casts + 1 end
	E.Nameplates.NpOnTargetChanged = function() end
	E.Stock.EnforceStockPlates = function() end
	E.Target.OnTargetChanged({})
	ok(repaints == 0 and casts == 1, "target change: the handler keeps the side effects, repaints nothing ("
		.. repaints .. ")")
	for k, v in pairs(saved) do doubles[k] = v end
end

------------------------------------------------------- buff strip: placement follows the buffs
-- BuffSlots remembers where each slot sits and skips the placement round trip
-- when nothing moved. On the target's debuff row an own debuff is drawn larger
-- and pushes the rest right; when it falls off, the rest must come back.
do
	local function fw(name)
		local w = { name = name, shown = nil, sets = 0, shows = 0, kids = {},
			pl = { posX = 0, posY = 0, highPosX = 0, highPosY = 0, sizeX = 24, sizeY = 24 } }
		function w:Show(v) self.shows = self.shows + 1; self.shown = v and true or false end
		function w:IsVisible() return self.shown end
		function w:IsValid() return true end
		function w:SetName(n) self.name = n end
		function w:GetPlacementPlain()
			local c = {}
			for k, v in pairs(self.pl) do c[k] = v end
			return c
		end
		function w:SetPlacementPlain(p) self.sets = self.sets + 1; self.pl = p end
		function w:GetChildChecked(n)
			local c = self.kids[n]
			if not c then c = fw(n); self.kids[n] = c end
			return c
		end
		function w:SetVal() end
		function w:SetBackgroundTexture() end
		function w:SetBackgroundColor() end
		function w:GetWidgetDesc() return {} end
		function w:CreateChildByDesc() return fw("clone") end
		function w:AddChild() end
		return w
	end

	local saved = { settings = E.Config.profile, GetBuffs = object.GetBuffs, GetBuffInfo = object.GetBuffInfo,
		GetBuffsInfo = object.GetBuffsInfo,
		refreshBuffSlots = E.Auras.RefreshBuffSlots, bindBuffSlots = E.Auras.BindBuffSlots }
	E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	E.Config.profile.ownDebuffsLarger = true
	load(BASE .. "Shared/WidgetPool.lua")
	load(BASE .. "Shared/Auras.lua")

	local infos = {
		[1] = { id = 1, texture = "a", isPositive = false, casterId = 42 }, -- own
		[2] = { id = 2, texture = "b", isPositive = false, stackCount = 3 },
		[3] = { id = 3, texture = "c", isPositive = false, remainingMs = 9000 },
	}
	local onUnit = { 1, 2, 3 }
	local singles, batches = 0, 0
	object.GetBuffs = function() local t = {}; for i = 1, #onUnit do t[i] = onUnit[i] end; return t end
	object.GetBuffInfo = function(id) singles = singles + 1; return infos[id] end
	-- the batch answers a map keyed by instance id, in no particular order;
	-- entry 2 comes without `id` to check the decode fills it from the key
	object.GetBuffsInfo = function(ids)
		batches = batches + 1
		local map = {}
		for i = 1, #ids do
			local src = infos[ids[i]]
			if src then
				local c = {}
				for k, v in pairs(src) do c[k] = v end
				if ids[i] == 2 then c.id = nil end
				map[ids[i]] = c
			end
		end
		return map
	end

	local list = {}
	E.Auras.BindBuffSlots(fw("group"), "T", list, 3, true, 0)
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(batches == 1 and singles == 0, "buff strip: one batch call per refresh, no per-buff call ("
		.. batches .. "/" .. singles .. ")")
	ok(list[5].state.buffId == 2, "buff strip: a batch entry without id gets it from its key")
	local neg = { list[4].slot, list[5].slot, list[6].slot }
	local function row() return string.format("%d/%d %d/%d", neg[1].pl.posX, neg[1].pl.sizeX,
		neg[2].pl.posX, neg[2].pl.sizeX) end

	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(row() == "0/32 36/24" and neg[3].pl.posX == 64,
		"buff strip: an own debuff is drawn larger and pushes the row (" .. row() .. ")")

	local sets = neg[1].sets + neg[2].sets + neg[3].sets
	local textShows = list[5].stack.shows + list[6].time.shows
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].sets + neg[2].sets + neg[3].sets == sets
			and list[5].stack.shows + list[6].time.shows == textShows,
		"buff strip: a steady refresh places nothing and re-shows no text")

	onUnit = { 2, 3 }
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(row() == "0/24 28/24" and neg[3].shown == false,
		"buff strip: the own debuff gone, the rest move back and shrink (" .. row() .. ")")

	-- the tint is a setting: a new buff in a slot changes its texture, not its
	-- colour; an edited colour is applied
	local tints, textures = 0, 0
	for i = 1, #list do
		local w = list[i].slot
		w.SetBackgroundColor = function() tints = tints + 1 end
		w.SetBackgroundTexture = function() textures = textures + 1 end
	end
	onUnit = { 3, 1 }  -- the slots now carry other buffs
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(textures > 0 and tints == 0,
		"buff strip: new buffs retexture the slots and keep the tint (" .. textures .. "/" .. tints .. ")")
	E.Config.profile.colors.buffPositive.g = 0.5   -- edited in place, as the colour editor does
	onUnit = { 2, 3 }  -- (as before the change: the tint goes on with the next buff)
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(tints > 0, "buff strip: an edited tint is applied with the next buff")

	list.groupLimit = 1
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].shown and not neg[2].shown and not list[5].state.buffId, "buff strip: smaller limit hides old tail")
	onUnit = {}
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(not neg[1].shown and not list[4].state.buffId, "buff strip: an empty row forgets the old effect")
	list.groupLimit, onUnit = nil, { 2, 3 }
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	E.Config.profile.useStockBuffs = true
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(not neg[1].shown and not neg[2].shown, "buff strip: stock UI clears the whole occupied row")
	E.Config.profile.useStockBuffs = false
	E.Auras.RefreshBuffSlots(list, 7, E.Auras.BUFF_MODE_TARGET_SPLIT)
	ok(neg[1].shown and neg[2].shown and list[5].state.buffId == 3, "buff strip: returning from stock restores it")

	-- the tooltip's fade-out asks for EVENT_EFFECT_FINISHED, which hides it
	local tip = fw("BuffTooltip")
	tip.shown = true
	local fadeArgs
	tip.fade = 1
	-- the model: an effect lands on its final opacity at once
	function tip:PlayFadeEffect(...) fadeArgs = { ... }; self.fade = fadeArgs[2] end
	function tip:IsEqual(o) return o == self end
	local savedTip, savedTipInfo, savedClamp = E.Auras.wtBuffTooltip, object.GetBuffTooltipInfo, E.Bars.ClampTooltipOnScreen
	E.Auras.wtBuffTooltip = tip
	object.GetBuffTooltipInfo = function() return {} end
	E.Bars.ClampTooltipOnScreen = function(x, y) return x, y end  -- needs the engine's screen converter
	E.Auras.HideBuffTooltip()
	ok(fadeArgs and fadeArgs[5] == true, "tooltip: the fade-out asks for its finished event")
	E.Auras.OnBuffTooltipEffectFinished({ wtOwner = tip })
	ok(tip.shown == false, "tooltip: the finished fade hides it")
	-- the next hover must bring it back visible, not shown at opacity 0
	local rec = { state = { buffId = 1 } }
	E.Auras.ShowBuffTooltip(rec, 10, 10)
	ok(tip.shown == true and tip.fade == 1,
		"tooltip: the hover after a finished fade shows it opaque (fade " .. tostring(tip.fade) .. ")")
	-- hidden at once in the middle of a fade-out: the next hover is opaque too
	E.Auras.HideBuffTooltip()
	E.Auras.HideBuffTooltipInstant()
	E.Auras.ShowBuffTooltip(rec, 10, 10)
	ok(tip.shown == true and tip.fade == 1, "tooltip: the hover after an instant hide mid-fade shows it opaque")

	-- A live caster can be a device. A buff can also outlive its caster.
	do
		local savedBuffs, savedPlayer = E.Player.wtPlayerBuffs, E.UnitEvents.roleUnit.player
		local savedCaster, savedRec = E.Auras.wtBuffTooltipCaster, E.Auras.tooltipActiveRec
		local savedExist, savedIsUnit, savedName = object.IsExist, object.IsUnit, object.GetName
		local savedClass = unit.GetClass
		local unitId, deviceId = 730, 731
		local names = { [42] = "Player", [unitId] = "Mage", [deviceId] = "Device" }
		local invalidClassReads = 0
		local caster = fw("BuffTooltipCaster")
		function caster:SetVal(_, value) self.text = userMods.FromWString(value) end
		function caster:SetClassVal(_, value) self.color = value end
		E.Auras.wtBuffTooltipCaster = caster
		E.Player.wtPlayerBuffs, E.UnitEvents.roleUnit.player = { [5] = rec }, 42
		onUnit = { 1 }
		object.IsExist = function(id) return names[id] ~= nil end
		object.IsUnit = function(id) return names[id] ~= nil and id ~= deviceId end
		object.GetName = function(id) return { ws = assert(names[id]) } end
		unit.GetClass = function(id)
			if id == unitId and names[id] then return { className = "MAGE" } end
			invalidClassReads = invalidClassReads + 1
		end
		E.Units.UnitClassFlush()
		local function hover(casterId)
			E.Auras.HideBuffTooltipInstant()
			infos[1].casterId = casterId
			E.Auras.OnReactionMuiBuffHover({ sender = "PlayerBuffSlot5", active = true, x = 10, y = 10 })
		end
		hover(unitId)
		ok(tip.shown and caster.text == "Mage" and caster.color == "ColorBlue",
			"buff hover: a unit caster keeps its class color")
		hover(deviceId)
		ok(tip.shown and caster.text == "Device" and caster.color == "ColorWhite" and invalidClassReads == 0,
			"buff hover: an existing device shows its name without a unit class lookup")
		hover(unitId)
		names[unitId] = nil
		E.Units.UnitClassFlush()
		hover(unitId)
		ok(tip.shown and caster.text == "" and caster.color == "ColorWhite" and invalidClassReads == 0,
			"buff hover: a vanished caster clears the previous name and color")
		E.Units.UnitClassFlush()
		unit.GetClass = savedClass
		object.IsExist, object.IsUnit, object.GetName = savedExist, savedIsUnit, savedName
		E.Auras.wtBuffTooltipCaster, E.Auras.tooltipActiveRec = savedCaster, savedRec
		E.Player.wtPlayerBuffs, E.UnitEvents.roleUnit.player = savedBuffs, savedPlayer
	end
	E.Auras.wtBuffTooltip, object.GetBuffTooltipInfo, E.Bars.ClampTooltipOnScreen = savedTip, savedTipInfo, savedClamp

	E.Config.profile = saved.settings
	object.GetBuffs, object.GetBuffInfo = saved.GetBuffs, saved.GetBuffInfo
	object.GetBuffsInfo = saved.GetBuffsInfo
	E.Auras.RefreshBuffSlots, E.Auras.BindBuffSlots = saved.refreshBuffSlots, saved.bindBuffSlots
end
