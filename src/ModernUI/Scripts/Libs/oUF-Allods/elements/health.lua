--------------------------------------------------------------------------------
-- oUF-Allods :: Health element (port of oUF elements/health.lua)
--
-- Widget: self.Health — a Bar adapter (oUF:CreateBar) or anything exposing
-- SetMinMaxValues / SetValue / SetStatusBarColor.
--
-- Options (set on the element):
--   .colorDead         - grey out the bar when the unit is dead (boolean)
--   .colorInvulnerable - use colors.invulnerable when info.isInvulnerable (boolean)
--   .colorClass        - color by unit class via colors.class (boolean)
--   .colorSmooth       - lerp colors.smooth.low -> .high by health fraction (boolean)
--   .colorHealth       - fall back to colors.health (boolean)
--
-- Hooks: element.Override(self, event, params), element:PreUpdate(id),
--        element:PostUpdate(id, value, limit, isDead, info), element.ForceUpdate().
--
-- Engine reads: object.GetHealthInfo(id) -> { value, limit, valuePercents,
-- isInvulnerable, additionalValue (absorb) }, object.IsDead(id).
-- Events: EVENT_OBJECT_HEALTH_CHANGED (unit), EVENT_UNIT_DEAD_CHANGED (unit).
--------------------------------------------------------------------------------

local oUF = LibStub('oUF-Allods')
local smoothColor = oUF.Private.smoothColor

local function Update(self, event, _params)
	local element = self.Health
	local id = self.id

	--[[ Callback: Health:PreUpdate(id) ]]
	if(element.PreUpdate) then element:PreUpdate(id) end

	local info = id ~= nil and object.GetHealthInfo(id) or nil
	local dead = id ~= nil and object.IsDead(id) == true

	local value, limit
	if(info and info.limit and info.limit > 0) then
		value, limit = info.value or 0, info.limit
	elseif(info and info.valuePercents) then
		value, limit = info.valuePercents, 100
	else
		value, limit = 0, 100
	end

	element:SetMinMaxValues(0, limit)
	element:SetValue(dead and 0 or value)

	local colors = self.colors
	local color
	if(dead and element.colorDead) then
		color = colors.dead
	elseif(element.colorInvulnerable and info and info.isInvulnerable) then
		color = colors.invulnerable
	elseif(element.colorClass) then
		local class = id ~= nil and unit.GetClass(id) or nil
		color = class and class.className and colors.class[class.className]
	end
	if(not color and element.colorSmooth) then
		element.__smooth = element.__smooth or {}
		color = smoothColor(element.__smooth, value / limit, colors.smooth.low, colors.smooth.high)
	end
	if(not color and element.colorHealth ~= false) then
		color = colors.health
	end
	if(color) then element:SetStatusBarColor(color) end

	--[[ Callback: Health:PostUpdate(id, value, limit, isDead, info) ]]
	if(element.PostUpdate) then
		element:PostUpdate(id, value, limit, dead, info)
	end
end

local function Path(self, ...)
	--[[ Override: Health.Override(self, event, params) ]]
	return (self.Health.Override or Update)(self, ...)
end

local function ForceUpdate(element)
	return Path(element.__owner, 'ForceUpdate')
end

local function Enable(self)
	local element = self.Health
	if(element) then
		element.__owner = self
		element.ForceUpdate = ForceUpdate

		self:RegisterEvent('EVENT_OBJECT_HEALTH_CHANGED', Path)
		self:RegisterEvent('EVENT_UNIT_DEAD_CHANGED', Path)

		return true
	end
end

local function Disable(self)
	local element = self.Health
	if(element) then
		self:UnregisterEvent('EVENT_OBJECT_HEALTH_CHANGED', Path)
		self:UnregisterEvent('EVENT_UNIT_DEAD_CHANGED', Path)
	end
end

oUF:AddElement('Health', Path, Enable, Disable)
