-- Use the same event dispatcher and widget lifecycle as the hot-path suite.
local player, newWidget, child, plates, measure = ...
local bar, stock, cfg = E.ClassBar, E.Stock, E.Config
local old, getForm, class = cfg.profile, common.GetAddonMainForm, player.class
local original, vars, forms = {}, {}, {Plates = plates}
local pool, contacts, arrows, wounds, barriers
local function supply(key, fn)
	original[key] = avatar[key]
	avatar[key] = fn
end
supply("GetVariableInfo", function(name) return vars[name] end)
supply("GetWarriorDamagePoolInfo", function() return pool end)
supply("GetPsionicContacts", function() return contacts end)
supply("GetStalkerCartridge", function() return arrows end)
local poolDuration, poolReads = 5000, 0
supply("GetStalkerDamagePoolInfo", function() poolReads = poolReads + 1; return wounds end)
supply("GetStalkerDamagePoolSize", function() return poolDuration end)
supply("GetBarriersInfo", function() return barriers end)
supply("GetBarriersDelay", function() return 8000 end)
common.GetAddonMainForm = function(name) return forms[name] end
cfg.profile = E.Formatting.DeepCopy(old)
local panels = cfg.profile.classPanels
local function enter(name)
	player.class = name
	bar.RefreshClassBarOnAvatarCreated()
end

vars.WarriorCombatAdvantage = {id=71, value=58, maxValue=100}
enter("WARRIOR")
assert(bar.NpClassResource() == "58/100" and not bar._rows.WarriorDamagePool)
forms.ClassAddonWarrior = newWidget("Warrior")
local main = child(forms.ClassAddonWarrior, "MainPanel")
local adv, damage = child(main, "Advantage"), child(main, "DamagePool")
local shield = child(child(damage, "Mask"), "Shield")
main._pl.posX = 731
main:Show(false)
FIRE("EVENT_ADDON_LOAD_STATE_CHANGED", {name="ClassAddonWarrior", state=ADDON_STATE_LOADED})
assert(adv._shown and adv._notifications == 1, "leave a child of a hidden panel alone")
main:Show(true)
main._disabled = true
stock.SyncClassPanels()
assert(adv._shown, "a disabled panel belongs to its owner")
main._disabled, adv._fade = nil, 0
stock.SyncClassPanels()
assert(adv._shown and adv._fade == 0, "preserve a transparent stock indicator")
adv._fade = 1
FIRE("EVENT_WIDGET_SHOW_CHANGED", {widget=adv, addonName="ClassAddonWarrior"})
assert(not adv._shown, "take over when the panel actually appears")
FIRE("EVENT_ADDON_LOAD_STATE_CHANGED", {name="ClassAddonWarrior", state=ADDON_STATE_LOADED})
assert(not adv._shown and not damage._shown and main._shown and adv._notifications == 1, "late stock form")
assert(not shield:IsVisibleEx() and damage._notifications == 1, "no shield before the first wound")
stock.SyncClassPanels()
adv:Show(true)
FIRE("EVENT_WIDGET_SHOW_CHANGED", {widget=adv, addonName="ClassAddonWarrior"})
assert(not adv._shown and adv._notifications == 1)
pool = {value=1840, limit=5000}
FIRE("EVENT_AVATAR_WARRIOR_DAMAGE_POOL_ADDED")
assert(bar._rows.WarriorDamagePool.lastVal == 1840 and not damage._shown)
pool.limit = 7200
FIRE("EVENT_AVATAR_WARRIOR_DAMAGE_POOL_CHANGED")
assert(bar._rows.WarriorDamagePool.lastMax == 7200)
E.TestMode.active = {class={className="BARD"}}
vars.WarriorCombatAdvantage.value, pool = 12, nil
FIRE("EVENT_AVATAR_WARRIOR_DAMAGE_POOL_REMOVED")
assert(bar._rows.Drive and bar.NpClassResource() == "12/100" and not adv._shown and not shield:IsVisibleEx())
damage:Show(true)
FIRE("EVENT_WIDGET_SHOW_CHANGED", {widget=damage, addonName="ClassAddonWarrior"})
assert(not damage._shown and damage._notifications == 1)
E.TestMode.active = nil
bar.RefreshClassBar()
assert(not bar._rows.WarriorDamagePool and bar._rows.WarriorCombatAdvantage)
panels.WARRIOR = {stock=true}
stock.SyncClassPanels()
assert(adv._shown and shield:IsVisibleEx() and damage._notifications == 0)
-- Start a new takeover with the shield already hidden by its owner.
damage:Show(false)
panels.WARRIOR = nil
stock.SyncClassPanels()
pool = {value=100, limit=120}
FIRE("EVENT_AVATAR_WARRIOR_DAMAGE_POOL_ADDED")
panels.WARRIOR = {stock=true}
stock.SyncClassPanels()
bar.RefreshClassBar()
assert(not bar.wtClassBar._shown and adv._shown and not damage._shown, "preserve hidden stock widgets")
assert(adv._notifications == 0 and damage._notifications == 0 and main._pl.posX == 731)
panels.WARRIOR = nil
stock.SyncClassPanels()
assert(not adv._shown)
vars.MageIceInstability = {value=2, maxValue=3}
enter("MAGE")
assert(adv._shown and adv._notifications == 0 and #bar._rows.MageIceInstability.pips == 3)
vars.MageIceInstability, vars.MageFireInstability = nil, {value=1, maxValue=3}
FIRE("EVENT_TALENTS_CHANGED")
assert(not bar._rows.MageIceInstability and #bar._rows.MageFireInstability.pips == 3)
vars.MageFireInstability.maxValue = 5
FIRE("EVENT_VARIABLE_VALUE_CHANGED", {sysName="MageFireInstability"})
assert(#bar._rows.MageFireInstability.pips == 5)
vars.MageFireInstability.maxValue = 50
FIRE("EVENT_VARIABLE_VALUE_CHANGED", {sysName="MageFireInstability"})
assert(bar._rows.MageFireInstability.lastMax == 50)
vars.MageFireInstability.maxValue = 4
FIRE("EVENT_VARIABLE_VALUE_CHANGED", {sysName="MageFireInstability"})
assert(#bar._rows.MageFireInstability.pips == 4)

vars.EngineerOverheating = {value=-51, minValue=-100, maxValue=100}
forms.ClassAddonEngineer = newWidget("Engineer")
local panel = child(forms.ClassAddonEngineer, "MainPanel")
local button = child(panel, "EngineerCommands")
local heat, ice = child(panel, "IndicatorFlame"), child(panel, "IndicatorIce")
heat:SetFade(0.5)
ice:Show(false)
enter("ENGINEER")
assert(heat._shown and heat:GetFade() == 0 and heat:GetTransparentInput())
assert(not ice._shown and ice:GetFade() == 1 and not ice:GetTransparentInput())
heat:Show(false)
ice:Show(true)
FIRE("EVENT_WIDGET_SHOW_CHANGED", {widget=ice, addonName="ClassAddonEngineer"})
assert(ice:GetFade() == 0 and ice:GetTransparentInput())
assert(button._shown and not child(panel, "Arrow")._shown and panel._shown)
panels.ENGINEER = {colors={EngineerCooling={r=0.46,g=0.1,b=1,a=1}}}
bar.RefreshClassBar()
assert(bar._rows.EngineerOverheating.color.r == 0.46, "repaint unchanged negative temperature")
vars.EngineerOverheating.value = 25
FIRE("EVENT_VARIABLE_VALUE_CHANGED", {sysName="EngineerOverheating"})
assert(bar._rows.EngineerOverheating.color.r == bar.VAR_COLOR.EngineerOverheating.r)

forms.ClassAddonPsionic = newWidget("Psionic")
local psi = stock:Child(forms.ClassAddonPsionic, "MainPanel/PsiPanel")
local contact = child(psi, "Contact")
enter("PSIONIC")
assert(child(panel, "Arrow")._shown and contact._shown)
assert(not heat._shown and heat:GetFade() == 0.5 and not heat:GetTransparentInput())
assert(ice._shown and ice:GetFade() == 1 and not ice:GetTransparentInput())
contacts = {[0]={durationMs=0}, [1]={durationMs=5000, remainingMs=4321}}
FIRE("EVENT_AVATAR_PSIONIC_CONTACT_ADDED")
assert(contact:GetFade() == 0 and contact:GetTransparentInput() and child(psi, "Button")._shown and psi._shown)
assert(not bar._barrierSlots[1].timeText._shown and bar._barrierSlots[2].timeText._shown)
contacts[1].remainingMs = 1100
FIRE("EVENT_AVATAR_PSIONIC_CONTACT_CHANGED")
local now = common.GetAbsTimeMs()
assert(bar._barrierSlots[2].expiresAt == now + 1100)
bar.ExpireTimers(now + 1101)
assert(#bar.resources.PsionicContacts.slots == 1 and not bar._barrierSlots[2].bar._shown)
contact:Show(false)
contacts = {}
FIRE("EVENT_AVATAR_PSIONIC_CONTACT_REMOVED")
assert(not contact._shown and contact:GetFade() == 1 and not bar.wtClassBar._shown and not next(bar._barrierSlots))

forms.StalkerCartridgeBelt2 = newWidget("Belt")
local belt = child(forms.StalkerCartridgeBelt2, "MainPanel")
local stockWounds = child(belt, "BattleWounds")
stockWounds:Show(false)
enter("STALKER")
assert(bar.timeline and not bar._barrierSlots[1] and bar.timeline.created == 0)
assert(not stockWounds._shown and stockWounds._notifications == 1)
arrows = {[0]={arrowCount=2,maxArrowCount=5}, [1]={arrowCount=1,maxArrowCount=4}}
local reads = poolReads
FIRE("EVENT_AVATAR_STALKER_CARTRIDGE_BELT_CHANGED")
assert(bar.NpClassResource() == "3/9" and poolReads == reads)
local row, height = bar.timeline, bar.wtClassBar._pl.sizeY
wounds = {[0]={internalId=37, damage=2023, resolveTime=3000}}
FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_ADDED")
local first = row.active[37]
assert(first.expiresAt == now + 3000 and row.nextDamage == 2023 and row.totalDamage == 2023)
local entries = row.entries
wounds[0].damage = 88
local calls = measure(function() FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_CHANGED") end)
assert(row.entries == entries and row.nextDamage == 88 and row.active[37] == first)
assert(not calls.PlayMoveEffect and not calls.CreateChildByDesc)
wounds[1] = {internalId=5, damage=900, resolveTime=1000}
wounds[2] = {internalId=4, damage=1100, resolveTime=1000}
wounds[3] = {internalId=6, damage=500, resolveTime=1100}
calls = measure(function() FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_ADDED") end)
assert(calls.PlayMoveEffect == 1 and row.active[37] == first and row.active[4].count._shown)
assert(row.nextDamage == 2000 and row.totalDamage == 2588 and #row.entries == 4)
for _, label in ipairs({row.total, row.active[4].count}) do
	assert(not label._format:find("&#", 1, true), "the client can show character references literally")
end
assert(row.entries[1].internalId == 4 and row.entries[4].internalId == 37)
local byName, valid = object.GetBuffBySysName, object.IsValidBuff
local dynamic, producer, params = object.GetBuffDynamicInfo, object.GetBuffProducer, spellLib.GetDescriptionParams
local effect, duration, percent = {objectId=player.id, buffId=891112, sysName="CombatHeat"}, 1050, 40
object.GetBuffBySysName = function(id, name)
	assert(id == player.id and name == "CombatHeat")
	if duration then return effect.buffId end
end
object.IsValidBuff = function(id) return id == effect.buffId and duration ~= nil or valid(id) end
object.GetBuffDynamicInfo = function(id)
	assert(id == effect.buffId and duration, "never inspect removed buff")
	return {remainingMs=duration}
end
object.GetBuffProducer = function(id)
	if id == effect.buffId then return {spellId=33} end
	return producer(id)
end
spellLib.GetDescriptionParams = function(id)
	assert(id == 33)
	if percent then return {{key=userMods.ToWString("dmg_reduce_descr"), value=percent}} end
end
reads = poolReads
FIRE("EVENT_OBJECT_BUFF_ADDED", effect)
assert(row.cover._shown and row.saved == 800 and row.totalDamage == 1788 and row.nextDamage == 1200)
assert(row.info.totalDamage == 2588, "protected hits keep original damage")
assert(row.active[4].badgeTint == "0xffffcc66", "only part of the group is protected")
assert(bar.WoundForecast({totalDamage=375, entries={{damage=375,expiresAt=1}},
	protection={percent=20.4,expiresAt=2}}) == 299, "round half points up")
duration, percent = 3000, 25
FIRE("EVENT_OBJECT_BUFF_CHANGED", effect)
assert(row.nextDamage == 1500 and row.saved == 625 and row.totalDamage == 1963, "deadline itself is outside protection")
duration = nil
FIRE("EVENT_OBJECT_BUFF_REMOVED", effect)
assert(not row.cover._shown and row.totalDamage == 2588 and poolReads == reads)
duration, percent = 1050, nil
bar.RefreshClassBarOnAvatarCreated()
row = bar.timeline
assert(not first.root._shown and row.saved == 800, "active protection on login")
duration = nil
bar.ClassBarOnFrameTick(now + 1050)
assert(not row.cover._shown and #row.entries == 2 and row.nextDamage == 500 and row.totalDamage == 588)
assert(row.active[6] and not row.active[4] and row.active[37])
local clock = common.GetAbsTimeMs
common.GetAbsTimeMs = function() return now + 1101 end
duration = 1000
FIRE("EVENT_OBJECT_BUFF_ADDED", effect)
assert(row.nextDamage == 88 and row.totalDamage == 88 and not row.reduction._shown, "buff between ticks")
duration = nil
FIRE("EVENT_OBJECT_BUFF_REMOVED", effect)
common.GetAbsTimeMs = clock
object.GetBuffBySysName, object.IsValidBuff = byName, valid
object.GetBuffDynamicInfo, object.GetBuffProducer, spellLib.GetDescriptionParams = dynamic, producer, params
wounds = {}
for i=1,50 do wounds[i] = {internalId=i, damage=100, resolveTime=i*100} end
FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_ADDED")
assert(#row.entries == 50 and row.totalDamage == 5000 and row.created <= math.ceil(row.width / row.diameter))
assert(bar.wtClassBar._pl.sizeY == height)
reads = poolReads
calls = measure(function()
	for i=1,40 do bar.ClassBarOnFrameTick(now + 1200 + i*100) end
end)
assert(not calls.CreateChildByDesc and not calls.DestroyWidget and poolReads == reads)
assert(not next(row.active) and row.totalDamage == 0 and not row.incoming._shown)
assert(bar.wtClassBar._pl.sizeY == height and bar.timeline == row)
wounds = {{internalId=1, damage=1000, resolveTime=1000}, {internalId=2, damage=2000, resolveTime=4000}}
FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_CHANGED")
local before = row.active[2].root._pl.posX
wounds[1].resolveTime = 500
calls = measure(function() FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_CHANGED") end)
assert(calls.PlayMoveEffect == 1 and not calls.CreateChildByDesc)
poolDuration = 10000
calls = measure(function() FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_CHANGED") end)
assert(calls.PlayMoveEffect == 2 and math.abs(row.active[2].root._pl.posX - before/2) <= 1)
wounds[1] = nil
FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_REMOVED")
assert(not row.active[1] and row.nextDamage == 2000 and row.totalDamage == 2000)
wounds = nil
FIRE("EVENT_AVATAR_STALKER_DAMAGE_POOL_REMOVED")
assert(not bar._barrierSlots[1] and bar._rows.StalkerArrows and bar.timeline == row)
poolDuration = 0
FIRE("EVENT_TALENTS_CHANGED")
assert(not bar.timeline and not bar.resources.StalkerWounds)
assert(not stockWounds._shown and stockWounds._notifications == 0 and belt._shown)
forms.ClassAddonPaladin = newWidget("Paladin")
local paladin = child(forms.ClassAddonPaladin, "PaladinPanel")
local back, slots = child(paladin, "Back"), child(paladin, "Barriers")
enter("PALADIN")
assert(back._shown and slots._shown, "no replacement without live data")
barriers = {[0]={damage=0}, [1]={damage=120,remainingTimeMs=650}}
FIRE("EVENT_AVATAR_BARRIERS_CHANGED")
assert(paladin._shown and not back._shown and not slots._shown)
assert(bar._barrierSlots[2].bar._shown and not bar._barrierSlots[2].fill._shown)
local time = common.GetAbsTimeMs
common.GetAbsTimeMs = function() return now + 651 end
bar.ClassBarOnFrameTick(now + 651)
common.GetAbsTimeMs = time
assert(not bar.wtClassBar._shown and not bar.resources.Barriers)
assert(back._shown and slots._shown and back._notifications == 0)
barriers = {}
vars.LightCanon = {id=72, value=2, maxValue=3}
FIRE("EVENT_VARIABLE_ADDED", {sysName="LightCanon"})
assert(not back._shown and not slots._shown and paladin._shown, "canons with empty barriers")
back:Show(true)
FIRE("EVENT_WIDGET_SHOW_CHANGED", {widget=back, addonName="ClassAddonPaladin"})
assert(not back._shown and back._notifications == 1)
panels.PALADIN = {stock=true}
stock.SyncClassPanels()
assert(back._shown and slots._shown and back._notifications == 0)
back:Show(false)
panels.PALADIN = nil
stock.SyncClassPanels()
assert(not slots._shown)
stock.ReleaseClassPanels()
assert(not back._shown and slots._shown and back._notifications == 0, "preserve a previously hidden backdrop")

for key, fn in pairs(original) do avatar[key] = fn end
cfg.profile, common.GetAddonMainForm = old, getForm
enter(class)
print("class panels, spec changes, timers, stock lifecycle and live preview: passed")
