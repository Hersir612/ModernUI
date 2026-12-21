--------------------------------------------------------------------------------
-- oUF-Allods :: Power element (port of oUF elements/power.lua)
--
-- Widget: self.Power — a Bar adapter. Reads object.GetManaInfo(id); resource
-- kind (mana / energy / none) comes from unit.GetClass(id).manaType compared
-- against the engine enums MANA_TYPE_* when they exist.
--
-- Options:
--   .colorPower   - color by resource kind: colors.mana / colors.energy (boolean)
--   .colorClass   - color by unit class (boolean)
--   .hideNonPower - Show(false) the bar for units without a resource (boolean)
--
-- Hooks: element.Override, element:PreUpdate(id),
--        element:PostUpdate(id, value, limit, manaType), element.ForceUpdate().
--------------------------------------------------------------------------------

local oUF = LibStub('oUF-Allods')

local rawget = rawget
local MANA_NONE = rawget(_G, 'MANA_TYPE_NONE')
local MANA_ENERGY = rawget(_G, 'MANA_TYPE_ENERGY')

local function Update(self, event, _params)
	local element = self.Power
	local id = self.id

	--[[ Callback: Power:PreUpdate(id) ]]
	if(element.PreUpdate) then element:PreUpdate(id) end

	local class = id ~= nil and unit.GetClass(id) or nil
	local manaType = class and class.manaType

	if(element.hideNonPower and MANA_NONE ~= nil and manaType == MANA_NONE) then
		element:Show(false)
		if(element.PostUpdate) then element:PostUpdate(id, 0, 0, manaType) end
		return
	end
	element:Show(true)

	local info = id ~= nil and object.GetManaInfo(id) or nil
	local value, limit
	if(info and info.limit and info.limit > 0) then
		value, limit = info.value or 0, info.limit
	elseif(info and info.valuePercents) then
		value, limit = info.valuePercents, 100
	else
		value, limit = 0, 100
	end

	element:SetMinMaxValues(0, limit)
	element:SetValue(value)

	local colors = self.colors
	local color
	if(element.colorClass) then
		color = class and class.className and colors.class[class.className]
	end
	if(not color and element.colorPower ~= false) then
		if(MANA_ENERGY ~= nil and manaType == MANA_ENERGY) then
			color = colors.energy
		else
			color = colors.mana
		end
	end
	if(color) then element:SetStatusBarColor(color) end

	--[[ Callback: Power:PostUpdate(id, value, limit, manaType) ]]
	if(element.PostUpdate) then
		element:PostUpdate(id, value, limit, manaType)
	end
end

local function Path(self, ...)
	--[[ Override: Power.Override(self, event, params) ]]
	return (self.Power.Override or Update)(self, ...)
end

local function ForceUpdate(element)
	return Path(element.__owner, 'ForceUpdate')
end

local function Enable(self)
	local element = self.Power
	if(element) then
		element.__owner = self
		element.ForceUpdate = ForceUpdate

		self:RegisterEvent('EVENT_OBJECT_MANA_CHANGED', Path)

		return true
	end
end

local function Disable(self)
	local element = self.Power
	if(element) then
		self:UnregisterEvent('EVENT_OBJECT_MANA_CHANGED', Path)
	end
end

oUF:AddElement('Power', Path, Enable, Disable)
