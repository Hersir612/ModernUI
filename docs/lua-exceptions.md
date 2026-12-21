# Отступления от правил Allods-Lua

Норма — [`tools/allods-lua/docs/core.md`](../tools/allods-lua/docs/core.md) (язык) и
[`tools/allods-lua/docs/conventions.md`](../tools/allods-lua/docs/conventions.md) (платформа).
Каждое отступление от неё записано здесь отдельным пунктом, а в коде ссылается на
свой пункт:

```lua
return type( unit.SetOvertipCustomView ) == "function" -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
```

Для lua-language-server ссылка стоит строкой выше (`Minimap.lua`, пункт 8):

```lua
-- см. docs/lua-exceptions.md#8
---@diagnostic disable-next-line: param-type-mismatch
```

Пункты 1 и 2 описывают исключения целых путей в `.allods-lint`.

Гейт (`tools/allods-lua/lint.sh`) проверяет, что у каждой директивы есть номер,
пункт с этим номером существует, а сама директива ещё что-то подавляет.
**Номера стабильны: на них ссылается код — не перенумеровывать.** Снятый пункт
остаётся с пометкой «(снят)».

## 1. Вендоренные LibAce-Allods и oUF-Allods вне гейта

- **Где:** `src/ModernUI/Scripts/Libs/Ace/`, `src/ModernUI/Scripts/Libs/oUF-Allods/`
  (пины — `VENDOR.txt` в каждой).
- **Какое правило:** Lib.1.
- **Почему:** копии линтуются в своих репозиториях; правка на месте разошлась бы с
  исходником (P.6).
- **Форма:** `exclude` в `.allods-lint`.
- **Как снять:** не снимается, пока библиотеки вендорятся.

## 2. Сторонние LibDnD и LibGS вне гейта

- **Где:** `src/ModernUI/Scripts/Libs/LibDnD.lua` (SLA/oldodin), `src/ModernUI/Scripts/Libs/LibGS.lua`
  (протокол InspectEquipRating3).
- **Какое правило:** Lib.4.
- **Почему:** чужой код с нашими точечными правками. У LibDnD в наших аддонах три
  расходящихся форка; привести любую из библиотек к правилам — значит поменять поведение.
  Наши правки LibGS помечены словом `ModernUI`: вызов `GS.OnInspectData` перед
  `avatar.EndInspect()` (окно осмотра читает экипировку, пока LibGS держит инспект) и две
  nil-страховки в подсчёте качества, без которых ошибка оставляла инспект открытым.
- **Форма:** `exclude` в `.allods-lint`.
- **Как снять:** LibDnD — вехой сведения форков с проверкой в игре; LibGS — если протокол
  перейдёт к нам целиком.

## 3. Недокументированные функции, которые плашки пробуют по наличию

- **Где:** `src/ModernUI/Scripts/Nameplates.lua`:
  - `unit.SetOvertipCustomView` (подавление стоковых оверхедов);
  - `avatar.GetInteractorQuestIconLayers` (иконки заданий);
  - `common.GetStateRelatedTexture` (диагностика `/mui np3d tex`).
- **Какое правило:** G.5 (имена API — только существующие), в рамках G.6.
- **Почему:** этих функций нет ни в карточках API, ни в поверхности эмулятора. Код
  проверяет каждую через `type(...) == "function"` и без неё деградирует до пустой
  операции. Индексация таблицы библиотеки безопасна: отсутствующее поле — это `nil`, а не
  ошибка. Проба в игре 2026-08-23 показала, что `GetInteractorQuestIconLayers` и
  `GetStateRelatedTexture` в состоянии аддона отсутствуют — поэтому они и пробуются, а не
  вызываются.
- **Форма:** `-- luacheck: ignore 143 (docs/lua-exceptions.md#3)` на строке и
  `---@diagnostic disable-next-line: undefined-field` над ней.
- **Как снять:** когда функция попадёт в документацию (или в `api_names_extra.txt`
  эмулятора с доказательством из живого клиента), она окажется в поверхности, и директивы
  станут устаревшими — гейт сам укажет их.

## 4. Диагностика окружения пробует обёртку TWidget

- **Где:** `src/ModernUI/Scripts/Diagnostics.lua`, `diagEnv()`: `mainForm.GetRaw` и
  `mainForm:CreateChildByDesc(desc, false, PROBE)`.
- **Какое правило:** гейт `[luals undefined-field]` и `[luals redundant-parameter]`.
- **Почему:** `diagEnv` выясняет, обёрнут ли `mainForm` в TWidget из WidgetCore. У сырого
  виджета клиента `GetRaw` нет, а `CreateChildByDesc` принимает ровно `(self, desc)` и
  бросает на лишних аргументах (замер 2026-08-22, G.7). Поэтому вызов с тремя аргументами
  стоит только за проверкой `GetRaw` — это и есть предмет пробы.
- **Форма:** `---@diagnostic disable-next-line` над каждой строкой.
- **Как снять:** удалить `diagEnv`, если вопрос про WidgetCore больше не нужен.

## 5. Тип MainScreenControl3D (снят)

`npResolveControl3D` указывает тип найденного контрола, а `ops.attach` проверяет его
наличие перед регистрацией и привязкой плашки.

## 6. Устаревший API (снят)

Строка цели проверяет `object.IsUnit` и использует `object.IsPlayer` и `object.IsPet`.
`OnAOPanelStart` использует `common.SendUserModsEvent`.

## 7. События других аддонов

- **Где:** `src/ModernUI/Scripts/BagsProbe.lua`, проба `/mui bagprobe listen`:
  `SCRIPT_TOGGLE_BAGS`, `SCRIPT_REQUEST_BAG`, `SCRIPT_BAG_ACTIVE_STATE_CHANGED`,
  `SCRIPT_ITEM_SLOT_PRESSED` — события стоковых аддонов (ContextBag, привязка клавиши
  сумки, ContextItemUsage). Доходят ли они до пользовательского аддона — вопрос пробы.
- **Какое правило:** гейт `[luals param-type-mismatch]`: параметр `sysEventName` имеет тип
  `EventName` — список событий из карточек и `api_names_extra.txt` эмулятора, — чтобы
  опечатка в имени события была ошибкой типа, а не молча мёртвым обработчиком.
- **Почему:** события других аддонов (`userMods.SendEvent`) в этот список не попадают по
  природе.
- **Форма:** `---@diagnostic disable-next-line: param-type-mismatch` над регистрацией.
- **Как снять:** не снимается.
- **Закрыто 2026-09-27 — два события движка, которых нет в документации.** Здесь же
  числились `EVENT_MOB_ACTION_PROGRESS_UPDATE` (обработчики `OnMobActionUpdate` и второй
  `OnNpMobCast`) и `EVENT_INVENTORY_ITEM_ADDED` (`OnInventoryItemAdded`). Проба в игре
  (бой с кастующим мобом в цели, предмет в сумку, счётчики на оба события) дала **0 и 0**:
  клиент их не присылает, обработчики не вызывались никогда. Регистрации и обработчики
  удалены — поведение не изменилось. Документированная замена для сумки —
  `EVENT_CONTAINER_ITEM_ADDED`; для каста моба замены не нужно, данные несёт START.
  Вердикт записан и в api-errata.md.

## 8. Дефекты документации, которые код обходит

- **Где:**
  - `src/ModernUI/Scripts/Minimap.lua`, `cartographer.GetQuestObjectiveGeodata( oid, zoneId )`:
    карточка типизирует `objectiveId` как `QuestId`, а передаётся идентификатор цели
    задания из `avatar.GetQuestProgress` — `ObjectId`;
  - `src/ModernUI/Scripts/Nameplates.lua`, `npIsCurrentQuest`: `cur.IsEqual` за проверкой
    `type( cur ) == "userdata"` — после неё сервер видит в `cur` голый userdata, а не `QuestId`.
- **Какое правило:** гейт `[luals param-type-mismatch]` и `[luals undefined-field]`.
- **Почему:** код работает в игре, а заглушки честно повторяют карточки; править
  генератор под одну опечатку документации значит учить его неправде. Все известные
  расхождения карточек с клиентом собраны в api-errata.md.
- **Форма:** `---@diagnostic disable-next-line` над каждой строкой.
- **Как снять:** когда карточки исправят, директивы станут устаревшими — гейт укажет их.
  `npIsCurrentQuest` проще переписать без проверки `type` (поведенческая правка, проверка
  подсветки текущего задания на плашках в игре).

## 9. Функции сложнее 50 ветвей

- **Где:** `src/ModernUI/Scripts/`: `Nameplates.lua` `diagNp3d` (191),
  `UnitMenu.lua` `showPartyMenu` (123), `ConfigForm.lua` `handleMuiCommand` (111),
  `ClassBar.lua` `refreshClassBar` (69), `BuffSlots.lua`
  `OnReactionMuiBuffHover` (53).
- **Какое правило:** core.md F.6, гейт `[luacheck W561]` (`max_cyclomatic_complexity = 50`).
- **Почему:** функции написаны до правила. Распил меняет исполняемое, а половина из них —
  диспетчеры слэш-команд, меню и `Init`, которые проверяются только в игре.
- **Форма:** `-- luacheck: ignore 561 (docs/lua-exceptions.md#9)` на строке объявления функции.
- **Как снять:** отдельной вехой, по функции за коммит, с проверкой в игре: диспетчеры
  (`handleMuiCommand`, `diagNp3d`) — таблицей обработчиков (core.md F.6), `showPartyMenu` —
  по пунктам меню, `Init` — по модулям. Снятая функция уносит свою директиву.
