# ModernUI — руководство разработчика

Руководство описывает разработку ModernUI 3.24.0 для клиента Allods Online 18.0.
При проверке API использованы карточки ветки main
и уточнения по версиям клиента
на ревизии `edb95025c0cebb9582c54294f16f4e5bffdfd309`.

- Установка, настройки и команды приведены в [руководстве пользователя](USER_GUIDE.md).
- Схема хранения настроек и её преобразования описаны в [реестре миграций](SETTINGS_MIGRATIONS.md).
- Изменения платформы и результаты проверок от 22 ноября 2026 года приведены в [отчёте о переходе на 18.0](client-18.md).
- Правила разработки и допущенные исключения описаны в [правилах Lua](../tools/allods-lua/docs/core.md), [соглашениях Allods Lua](../tools/allods-lua/docs/conventions.md) и [реестре исключений](lua-exceptions.md).
- Документация платформы и поисковый индекс поддерживаются в отдельном репозитории Allods Lua API.

## Структура проекта

```
ModernUI/                        # репо
├── README.md  CHANGELOG.md  TRANSFER.md  LICENSE
├── docs/                        # руководства и реестры ModernUI
├── scripts/                     # проверки, генераторы и упаковка
├── tests/                       # наборы (тесты без игрового клиента), perf/ (бюджеты вызовов)
├── tools/allods-lua/            # локальная копия средств анализа и документации
└── src/ModernUI/                # содержимое релизного архива
    ├── AddonDesc.(UIAddon).xdb  # манифест: имя, ScriptFileRefs, текстуры, корневая форма
    ├── Textures/
    ├── Scripts/
    │   ├── Config/AuraListEditor.lua
    │   ├── Config/BuildProfiles.lua
    │   ├── Config/ClassPanels.lua
    │   ├── Config/Database.lua
    │   ├── Config/Defaults.lua
    │   ├── Config/Import.lua
    │   ├── Config/Install.lua
    │   ├── Config/Migrations.lua
    │   ├── Config/Options/Actions.lua
    │   ├── Config/Options/ClassPanels.lua
    │   ├── Config/Options/Controls.lua
    │   ├── Config/Options/Dialog.lua
    │   ├── Config/Options/Schema.lua
    │   ├── Config/ProfileShare.lua
    │   ├── Config/Profiles.lua
    │   ├── Core/Engine.lua
    │   ├── Core/Lifecycle.lua
    │   ├── Core/Scheduler.lua
    │   ├── Core/State.lua
    │   ├── Core/UnitEvents.lua
    │   ├── Diagnostics/BagsProbe.lua
    │   ├── Diagnostics/Commands.lua
    │   ├── Diagnostics/Diagnostics.lua
    │   ├── Diagnostics/MinimapProbe.lua
    │   ├── Diagnostics/Nameplates.lua
    │   ├── Diagnostics/Perf.lua
    │   ├── Diagnostics/TestMode.lua
    │   ├── Init.lua
    │   ├── Locales.lua
    │   ├── Modules/AuraBars/AuraBars.lua
    │   ├── Modules/AuraBars/Lifecycle.lua
    │   ├── Modules/Bags/Bags.lua
    │   ├── Modules/Bags/Sorting.lua
    │   ├── Modules/Bags/BagsModel.lua
    │   ├── Modules/Bags/BagsStock.lua
    │   ├── Modules/Bags/BagsView.lua
    │   ├── Modules/Bags/Lifecycle.lua
    │   ├── Modules/ClassBar/BardBuffs.lua
    │   ├── Modules/ClassBar/Barriers.lua
    │   ├── Modules/ClassBar/Controller.lua
    │   ├── Modules/ClassBar/Layout.lua
    │   ├── Modules/ClassBar/Lifecycle.lua
    │   ├── Modules/ClassBar/Resources.lua
    │   ├── Modules/ClassBar/Rows.lua
    │   ├── Modules/ClassBar/Tooltip.lua
    │   ├── Modules/ClassBar/Wounds.lua
    │   ├── Modules/ClassBar/WoundTimeline.lua
    │   ├── Modules/DataBars/CustomTexts.lua
    │   ├── Modules/DataBars/DataBars.lua
    │   ├── Modules/DataBars/DataTexts.lua
    │   ├── Modules/DataBars/Lifecycle.lua
    │   ├── Modules/Fixators/Fixators.lua
    │   ├── Modules/Group/AuraWatch.lua
    │   ├── Modules/Group/Auras.lua
    │   ├── Modules/Group/DispelHighlight.lua
    │   ├── Modules/Group/Group.lua
    │   ├── Modules/Group/GroupClicks.lua
    │   ├── Modules/Group/GroupSlot.lua
    │   ├── Modules/Group/Indicators.lua
    │   ├── Modules/Group/Layout.lua
    │   ├── Modules/Group/Party.lua
    │   ├── Modules/Group/Preview.lua
    │   ├── Modules/Group/Raid.lua
    │   ├── Modules/Group/RaidMove.lua
    │   ├── Modules/Group/Range.lua
    │   ├── Modules/Group/ReadyCheck.lua
    │   ├── Modules/Group/Toolbar.lua
    │   ├── Modules/Inspect/Inspect.lua
    │   ├── Modules/Inspect/InspectModel.lua
    │   ├── Modules/Inspect/Lifecycle.lua
    │   ├── Modules/Interface/Interface.lua
    │   ├── Modules/Interface/Lifecycle.lua
    │   ├── Shared/PvpFlag.lua
    │   ├── Modules/Minimap/Lifecycle.lua
    │   ├── Modules/Minimap/Minimap.lua
    │   ├── Modules/Minimap/MinimapStock.lua
    │   ├── Modules/Nameplates/Auras.lua
    │   ├── Modules/Nameplates/Cast.lua
    │   ├── Modules/Nameplates/Controller.lua
    │   ├── Modules/Nameplates/Decorations.lua
    │   ├── Modules/Nameplates/Health.lua
    │   ├── Modules/Nameplates/Layout.lua
    │   ├── Modules/Nameplates/Lifecycle.lua
    │   ├── Modules/Nameplates/Marks.lua
    │   ├── Modules/Nameplates/Pool.lua
    │   ├── Modules/Nameplates/Preview.lua
    │   ├── Modules/Nameplates/Rules.lua
    │   ├── Modules/Nameplates/Scene.lua
    │   ├── Modules/Nameplates/Selection.lua
    │   ├── Modules/Nameplates/Text.lua
    │   ├── Modules/Player/Lifecycle.lua
    │   ├── Modules/Player/Player.lua
    │   ├── Modules/Stock/ClassPanels.lua
    │   ├── Modules/Stock/Stock.lua
    │   ├── Modules/Target/Lifecycle.lua
    │   ├── Modules/Target/Target.lua
    │   ├── Modules/Target/TargetInfoLine.lua
    │   ├── Modules/UnitMenu/UnitMenu.lua
    │   ├── Shared/AceWin.lua
    │   ├── Shared/Auras.lua
    │   ├── Shared/Bars.lua
    │   ├── Shared/Cast.lua
    │   ├── Shared/CastIcon.lua
    │   ├── Shared/Colors.lua
    │   ├── Shared/Esc.lua
    │   ├── Shared/Fonts.lua
    │   ├── Shared/Formatting.lua
    │   ├── Shared/Portrait.lua
    │   ├── Shared/Roster.lua
    │   ├── Shared/UnitBindings.lua
    │   ├── Shared/UnitInfo.lua
    │   ├── Shared/WidgetPool.lua
    │   ├── Shared/Widgets.lua
    │   ├── Locales/eng.lua
    │   ├── Locales/rus.lua
    └── Widgets/
        ├── MainForm.(WidgetForm).xdb
        ├── Common/              # BarFill, BarText, BuffSlot, StatusSquare*, форматы строк
        ├── PlayerFrame/  TargetFrame/  PetFrame/  ToTFrame/
        ├── PartyFrame/  RaidFrame/     # группа/панель + один шаблон слота
        ├── BuffTooltip/  ClassBar/  AuraBars/  BardBuffs/
        ├── DataBars/  DataTexts/  Minimap/  Nameplates/  # в Nameplates/ — текстуры стандартных значков
        ├── InspectForm/  UnitMenu/  LibMovers/
        ├── Bags/                # окно сумки: рамка, шаблон ячейки, заголовок кармана
        ├── ConfigForm/          # рамка (MainFrame) и формат заголовка: оформление ClassBar и меню юнита
        ├── UI/                  # шаблоны примитивов
        └── AceGUI/              # AceGUIHost + шаблоны виджетов бэкенда AceGUI, по теме
```

`UnitMenu/` по историческим причинам начинается с имён `PartyMenu*`.

## Цикл разработки

1. Измените ресурсы и исходный код дополнения в `src/ModernUI/`. Запустите синтаксическую
   проверку, статический анализ и регрессионные тесты, приведённые ниже.
2. Сохраните копию установленного дополнения вне каталога `Addons`.
3. При закрытой игре скопируйте `src/ModernUI` в каталог дополнений.
4. Запустите игру. В меню «Дополнения» нажмите «Перезагрузить».
   Проверьте обновление геометрии полос аур и иконок барда без повторной перезагрузки.
5. Проверьте [журнал клиента](#логи-и-отладка).

## Загрузка и жизненный цикл

Клиент загружает файлы в порядке `<ScriptFileRefs>` из `AddonDesc.(UIAddon).xdb`.
Сначала загружаются LibDnD, LibAce-Allods и oUF-Allods. За ними следуют ядро, общие
функции, локализации, константы, настройки и модули представления. `Init.lua` завершает
список. Ядро создаёт объект `E`, таблицы общих сервисов и экземпляры модулей.
Клиент видит ещё два имени ModernUI, `Locales` и `L`, для регистрации и чтения переводов.
Состояние и виджеты доступны через соответствующий модуль. Вспомогательные функции
внутри файла объявляются локально. Версия и ревизия читаются через `E:BuildLabel()`.

После загрузки профиля `E:Bind()` привязывает виджеты до появления аватара.
`E:Register()` один раз подключает обработчики в порядке `E.moduleOrder`.
`Listen` передаёт обработчику экземпляр модуля и параметры события. Пары имени и
функции в `EngineEvent` и `Reaction` используются при отписке через common.
Группа объединяет изменения состава через AceBucket. Сервис `E.UnitEvents`
управляет ролями, персональными событиями oUF и очередью отложенных обновлений.
Модули подписываются на изменения через AceEvent. Проверка архитектуры строит граф
прямых обращений между 14 игровыми модулями и проверяет его на циклы.

Единственный кадровый обработчик принадлежит AceTimer. Метод `Schedule` владельца
добавляет задачи через `EveryFrame` и `Periodic`. Из периодических задач за кадр
запускается одна с наибольшим опозданием. Изменяемая подписка окна сумки снимается
через `RemoveFrame`. Для коротких задержек с автоматической отменой есть `Delay`.

В манифесте `Config/ClassPanels.lua` загружается до базы настроек,
а `Config/BuildProfiles.lua` следует за `Config/Profiles.lua` до регистрации диалога.
На каждом `EVENT_AVATAR_CREATED` метод `E:AvatarSetup()` определяет класс, привязывает
персонажа и проверяет назначение грани до настройки панелей. При отсутствии аватара
или позднем появлении класса секундный таймер повторяет инициализацию. При перезагрузке
в мире достаточно первого секундного таймера. Кеш лидера заполняется до первой
отрисовки группы. Модули получают правки через `ApplySettings`. При выгрузке
`E:Shutdown()` освобождает подписки, таймеры и ресурсы в обратном порядке.

### Настройки и профили

AceDB хранит профили и привязки персонажей в секции `ModernUI_Settings`. При загрузке
`Scripts/Config/Database.lua` преобразует прежнее плоское хранилище в структуру AceDB и доводит
профили до `CURRENT_SETTINGS_VERSION`, равной 80. Версия хранится в самом профиле.
При его смене обработчик `onProfileEvent` обновляет ссылку `E.Config.profile` и применяет
параметры через `E.Config.ApplyAllRefresh()`. Мастер установки предлагает пять заданных имён
профилей. Страница «Профили» позволяет создавать дополнительные профили.

**Профили по грани талантов (№21).** Для этой функции сверены
карточки API 18.0
и уточнения
ревизии `8f72c3eb56e7bbbee7a3ed99f638fc45de9603e5`.
В конце `Config.BindCharacter()` компонент `Scripts/Config/BuildProfiles.lua`
получает имя персонажа и читает сервер через `unit.GetPlayerShardName(id)`.
При смене идентификатора аватара в той же локации или при переходе между
локациями пара из имени и сервера сохраняет прежнее состояние. Пока эти
данные недоступны, секундный обработчик повторяет привязку.

`EVENT_TALENTS_CHANGED` и `EVENT_AVATAR_UNLOCKS_CHANGED` запускают сверку.
Номер грани равен `avatar.GetActiveBuild() + 1`. Если результат отсутствует
или выходит за пределы `avatar.GetBuildsUnlockedCount()`, последняя
подтверждённая грань сохраняется. При включённой автоматике
`Scheduler.OnSecondTimer` повторяет сверку на случай задержки или пропуска
события. Отдельных таймеров нет. Компонент хранит признак ожидающей смены.
После закрытия окон и завершения расстановки он заново читает грань и её
назначение, проверяет существование профиля и вызывает `Config.ProfileActivate()`
только при смене профиля. `OnProfileChanged` восстанавливает и настройки,
и позиции рамок. Явный выбор или успешный импорт отменяет ожидание.

`Config/Options/Dialog.lua` добавляет элементы AceConfig между сбросом профиля
и экспортом. Изменение номера обновляет подпись на месте. Изменение числа
доступных граней обновляет набор списков. Обработчик `OnProfileDeleted`
удаляет назначения во всех записях, включая недоступные грани. При выгрузке
`Config:Release()` снимает подписки, а `Config:UnbindProfile()` освобождает
обработчики AceDB и состояние сверки. См. [реестр](SETTINGS_MIGRATIONS.md#профили-по-грани-талантов)
и [руководство](USER_GUIDE.md#профили-по-грани-талантов).

`Scripts/Config/ProfileShare.lua` сериализует параметры активного профиля через AceSerializer.
До миграции импорт проверяет наличие распознаваемых настроек с учётом версии схемы.
Пустые таблицы, одна версия или только неизвестные ключи отклоняются.
Проверяются типы всех известных полей, включая устаревшие ключи соответствующей
версии. Например, строка `"false"` на месте логического значения вызовет отказ
даже при наличии корректного `tickMs`. Миграция старых списков эффектов допускает
пустые строки в составе профиля. У каждого сохранённого 3D-портрета проверяются
`scale` и `posZ`. Проверяются компоненты цветов и обе раскладки. У позиций должны быть
конечные координаты, а у сохранённого размера экрана — положительные ширина и высота.
Отказ сохраняет активный профиль без записи в хранилище. Старые схемы
проходят миграции, более новые отклоняются. После проверки строки пользователь
подтверждает создание профиля под свободным именем или выбирает замену.
Новый профиль заполняется до первого вызова `SetProfile`. Для экспорта без
раскладки копируются текущие позиции. Имя `Imported` с числовым суффиксом
при совпадении служит ключом хранилища и одинаково в обеих кодировках.
Перед записью повторно проверяются
персонаж, активный профиль и доступность имени. Внутренний вызов
`MuiProfileImportString` сохраняет прежнюю семантику замены на месте.

Начиная со схемы 78 оба переключателя умного воскрешения находятся на странице группы.
При простом щелчке ЛКМ по погибшему союзнику обработчик выбирает цель и проверяет
режим боя, ограничения PvP, доступность «Дара Тенсеса», восстановление и дистанцию.
При двух стаках «Долга перед смертью» на аватаре применение в бою запрещено.
Выбор цели и применение выполняются в одной реакции мыши. Перенос в таймер
нарушил бы ограничения клиента.

Строки, начинающиеся с `{`, проходят через `Scripts/Config/Import.lua`. Разбор
ограничен 512 КиБ, 20 000 полей и 24 уровнями вложенности. Формат 3.45
сверен с Universe 3.4.11, ревизия `6052e0d5d88564759d3c07264200ab008993a5d7`.
В `tests/fixtures/universe-3.45.txt` лежит экспорт стандартного профиля
Universe 3.4.8 из AOUIEditor-qt. Доступ к чужому конфигу для импорта не нужен.
На этапе просмотра создаются пять наборов разрешённых изменений. При применении
сначала проверяется активный профиль, затем `profileSnapshot` создаёт копию
под свободным именем. Только после проверки копии вызывается `replaceActiveProfile`.
AceDB сохраняет данные через обычный механизм ModernUI.

Для проверки прав на готовность используются `group.GetLeader()`,
`raid.GetLeader()`, `raid.GetMemberRights()` и `avatar.GetUniqueId()`.
Сравнение UniqueId выполняется через `==`. Карточки функций и уточнения
по версиям клиента проверены в allods-lua-api,
ревизия `edb95025c0cebb9582c54294f16f4e5bffdfd309`.

## Соглашения Lua

Правила языка и платформы проверяет `scripts/lint.sh`. Ниже приведены соглашения,
которые непосредственно влияют на реализацию ModernUI. [Правила Lua](../tools/allods-lua/docs/core.md) ·
[Соглашения Allods Lua](../tools/allods-lua/docs/conventions.md) · [Реестр исключений](lua-exceptions.md)

### 1. Объявление глобальных переменных (свод G.1, G.2)

Собственный код объявляет через `Global()` только `E`, `L` и `Locales`.
Новые функции модуля размещайте на таблице владельца, например `E.Nameplates`.
Функции, нужные одному файлу, объявляйте через `local function`.

### 2. Область видимости локальных функций (свод core F.4)

Имена, объявленные через `local function`, видны с точки объявления. Размещайте
вспомогательные функции перед обработчиками, из которых они вызываются.

### 3. Персональные события и мана (свод Per.7)

В клиенте 18.0 событие `EVENT_OBJECT_MANA_CHANGED` формируется при наличии
персональной подписки на объект. В `Scripts/Core/UnitEvents.lua` рамка цели вызывает `OnManaChanged`,
а рамка игрока подписывается для класса `DRUID`. При выборе себя целью oUF-Allods
и AceEvent используют одну активацию для двух ролей. При смене класса снимается
подписка игрока, при выгрузке освобождаются все подписки диспетчера.

В `Scripts/Modules/ClassBar/Resources.lua` синтетический ресурс `DruidMana` проверяет тип через
`object.GetManaType`, затем читает `value` и `limit` из `object.GetManaInfo`.
Нулевое значение допустимо, максимум должен быть положительным. Неймплейт цели
использует последний результат ClassBar. Изменение максимума обновляет заливку
и текст существующего ряда. Покадрового запроса маны нет.

Ресурсы ClassBar обновляются при добавлении и изменении переменной. При удалении
в событии `EVENT_VARIABLE_REMOVED` может быть только идентификатор. Для сопоставления
с ресурсом ClassBar запоминает `id` из `avatar.GetVariableInfo`.

Для аудита использованы справочник и уточнения по клиентам
из ветки `main`, SHA `edb95025c0cebb9582c54294f16f4e5bffdfd309`.

#### Классовые панели в клиенте 18.0

В `Config/ClassPanels.lua` таблица `classResources` задаёт порядок рядов для каждого системного имени класса.
В `profile.classPanels[класс]` сохраняются только заданные значения. Отсутствие одного из пяти
параметров `classBar*` означает наследование этого параметра из корня профиля. Значение `false`
отключает флаг явно. В `hidden` хранятся выключенные ряды, в `colors` хранятся цвета RGBA.
Для отрицательной температуры используется ключ `EngineerCooling`. Только у барда есть таблица
`tracker`. У классов со встроенным индикатором режим `stock` требует подтверждённого `stockPlayer`.
Решение действует для текущего класса и сохраняет исходные значения `showPlayer` и `useStockPlayer`.

`ClassBar.resources` содержит данные настоящего персонажа. Неймплейт цели и `Stock` читают их и
во время предпросмотра. Для показа примера `ReadResources` строит отдельный набор данных для
`displayClass`. Изменение состава ресурсов вызывает `MUI_CLASS_AVAILABILITY`. Обработчики
`EVENT_VARIABLE_*`, смены талантов и классовых событий перечислены в `Modules/ClassBar/Lifecycle.lua`.
При смене специализации проверяются имена рядов и максимумы ресурсов. Величина увечий и предел
берутся из `avatar.GetWarriorDamagePoolInfo()`, боевое преимущество читается через
`avatar.GetVariableInfo("WarriorCombatAdvantage")`.

`Barriers.lua` приводит время контактов и барьеров к абсолютным срокам в миллисекундах.
Контакт с нулевой длительностью не истекает. Заливка использует `PlayResizeEffect`, планировщик
проверяет сроки и обновляет текст с шагом в 100 мс. По истечении времени слот исчезает даже без
нового события. Количество стрел и вместимость суммируются по ячейкам `avatar.GetStalkerCartridge()`.

Для `StalkerWounds` в `Wounds.lua` хранится снимок ран. События пула перечитывают только
`avatar.GetStalkerDamagePoolInfo()` и `avatar.GetStalkerDamagePoolSize()`. Для каждой раны
к `common.GetAbsTimeMs()` прибавляется `resolveTime`. Индекс по `internalId` позволяет
сохранить упорядоченный список при изменении только урона. Исходная сумма `totalDamage`
хранится отдельно от прогноза. Нулевой предел отключает шкалу, пустой список при
положительном пределе оставляет её видимой.

В клиенте 18.0.00.30 у «Воли к жизни» системное имя `CombatHeat`. При полной синхронизации
эффект находится через `object.GetBuffBySysName`. В бою его обновляют персональные события
рамки игрока. Срок берётся из `remainingMs`. Процент читается из `dmg_reduce_descr`
источника эффекта через `spellLib.GetDescriptionParams`. Если источник или параметр
недоступен, используются 40% по данным всех трёх рангов этой сборки. Прогноз округляется
для каждой раны со сроком строго раньше окончания эффекта. При равенстве сроков
защита не предполагается. Эти допущения нужно сверить с журналом боя в игре.

`WoundTimeline.lua` выводит строку типа `timeline`. Группа привязана к первой ране.
Метки из одного шаблона `WoundMarker` движутся за счёт `PlayMoveEffect`. При сокращении
шкалы раны за её пределом ждут на правом краю. Планировщик ClassBar раз в 100 мс
обновляет отсчёт и за один проход удаляет истёкшие записи. Предпросмотр использует
отдельный снимок. Настройки и расстановка остаются общими с панелью класса, схема
профиля сохраняет версию 80.

У LibMovers остаётся один объект `ClassBar`. При сохранении в `moverLayout` к ключам
`DnD:ModernUI.ClassBar` и `MoverAnchors.ClassBar` добавляется точка и системное имя класса.
Исходящие привязки других классов при записи сохраняются. В снимках Classic и Modern
ключ `ClassBar.DRUID` и аналогичные ключи других классов имеют приоритет перед старым `ClassBar`.
При повторном захвате сохраняются размеры экрана для позиций остальных классов.

Справочник Lua API и уточнения для версии клиента
проверены на ревизии `8f72c3eb56e7bbbee7a3ed99f638fc45de9603e5` ветки `main`.
Пути штатных индикаторов приведены в [описании деревьев виджетов](stock-widget-trees.md).

### 4. WString — не string (свод S.1)
Текст в виджет (`SetVal("text", value)`) идёт WString'ом: `userMods.ToWString` туда,
`userMods.FromWString` обратно. `string.format` отдаёт Lua-строку — её оборачивают.

### 5. Реакции — обработчики кликов и наведения
Виджет с `<reactionOnPointing>name</reactionOnPointing>` или с блоком
`<Variants><Reaction>name</Reaction></Variants>` шлёт событие в Lua-обработчик по имени:

```lua
function OnReactionMyButton( params )
    -- params.active: true на нажатии/наведении, false на отпускании/уходе
    -- params.sender: имя виджета-отправителя
end
common.RegisterReactionHandler( OnReactionMyButton, "name" )
```

Один обработчик можно вешать на много виджетов с одной реакцией; различай по
`params.sender`. `avatar.SelectTarget(id)` работает **только** внутри обработчика
мышиной реакции; из `OnFrame` и событий — молчаливый no-op.

### 6. Осмотр: данные чужого юнита живут, пока держится inspect-lock
```lua
avatar.StartInspect( targetId )       -- запрос серверу
-- EVENT_INSPECT_STARTED: сервер ответил, данные читаются СЕЙЧАС
avatar.EndInspect()                   -- после этого itemLib по чужим предметам отдаёт nil
```
Поэтому `inspectSnapshot` (`Scripts/Modules/Inspect/InspectModel.lua`) читает экипировку за один проход в простые
значения Lua, и окно держит снимок до закрытия или смены цели (`inspectState.mine/theirs`).

Инспект в клиенте один на всех, и владеет им LibGS: сам осматривает каждую новую цель и сам
закрывает осмотр в своём `EVENT_INSPECT_STARTED`. Окно осмотра своего `StartInspect` в обычном
пути не вызывает — два хозяина перебивают друг друга, и окно остаётся пустым.

### 7. Настройки «по типам» — плоские ключи с префиксом
Пять типов плашек описаны в `Scripts/Config/Defaults.lua`. Редактор, импорт и
рабочий код получают префиксы из одного набора. Пример чтения плоского ключа v77

```lua
local NP = E.Nameplates
local enabled = NP.NpT( "ENEMY_NPC", "Enabled" )
```

Поле `unit` в `E.Config.schema.rows` группирует настройки в редакторе. Для полос аур
ключи остаются плоскими, например `auraBarPlayerMax` и `auraBarTargetMax`.

### 8. Без pcall
`pcall` не ловит ошибок движка и только прячет свои (свод E.1–E.4). Где вызов может бросить,
его закрывает порядок операций или тихий предикат (`GetChildUnchecked`, `object.IsExist`).

## Соглашения XDB

### Структура виджета

```xml
<?xml version="1.0" encoding="UTF-8" ?>
<WidgetButton>
    <Name>MyButton</Name>           <!-- имя для GetChildChecked() -->
    <Priority>50</Priority>          <!-- z-order (выше = сверху) -->
    <Children>
        <Item href="ChildWidget.(WidgetTextView).xdb" />
    </Children>
    <BackLayer href="../../Textures/MyTex.(WidgetLayerSimpleTexture).xdb" />
    <Placement>
        <X><Align>WIDGET_ALIGN_LOW</Align><Pos>10</Pos><Size>50</Size></X>
        <Y><Align>WIDGET_ALIGN_LOW</Align><Pos>20</Pos><Size>30</Size></Y>
    </Placement>
    <Visible>true</Visible>
    <TransparentInput>false</TransparentInput>   <!-- false = виджет ловит клики -->
    <PickChildrenOnly>false</PickChildrenOnly>   <!-- true = пропускает клики к детям -->
    <reactionOnPointing>my_hover</reactionOnPointing>
    <Variants>
        <Item>
            <Reaction>my_lmb</Reaction>
            <ReactionRightClick>my_rmb</ReactionRightClick>
            <ReactionOnUp>true</ReactionOnUp>
        </Item>
    </Variants>
</WidgetButton>
```

### Особенности виджетов

Приведённые ограничения учитываются при разработке ModernUI. Расхождения между
поведением клиента и справочником API систематизированы отдельно. Уточнения к API

- **MainForm — `TransparentInput=false` + `PickChildrenOnly=true`**, иначе форма либо
  глотает клики, либо не пропускает их детям.
- **Тип виджета — по корневому тегу XML**, имя файла `.(WidgetXxx).xdb` — только соглашение
  (`PartySlot`/`RaidSlot` — `WidgetButton`, хотя файлы названы `(WidgetPanel)`).
- **`WidgetPanel` поддерживает только `reactionOnPointing`.** Для кликов — `WidgetButton` с
  `<Variants>`; кнопке без `<Variants>` может не достаться ввод даже для наведения.
- **Дети за границей `<Size>` родителя клипятся**, даже при `clipContent=false`.
- **`EmptyScalingLayer`** (слой без `textureItem`) рисует белым — нужен явный
  `SetBackgroundColor`; без текстуры он не пикается мышью.
- **Наследование XDB-прототипа (`<Header><Prototype href=…>`) ломает `SetBackgroundColor`
  на BackLayer экземпляра.** Это не clone-pattern: клоны через `CreateChildByDesc` красятся
  нормально. Для кнопок наследование `ButtonRegular.Prototype` из SampleCommon безопасно и
  даёт состояния и `button_label`.
- **`SetBackgroundTexture` наследует 9-slice Layout родителя.** Растягиваемой иконке —
  `WidgetLayerSimpleTexture` без Layout (`Textures/IconStretch`).
- **Тултип выше попапов, которые его вызывают:** BuffTooltip — 9700, попап списка аур — 9600.
- **Inline `<rs color=…>` в `SetVal`-строке не парсится.** Цвет текста —
  `widget:SetClassVal("color", "ColorName")` с классами из `AllDefinedStyles`.
- **Стандартные окна (InspectCharacter, Map) не открываются через `Show()`** — только по пути
  стандартного контекстного меню. Делай свой UI.
- **Дочерние виджеты стандартного `ChatInput` не трогать** — падает C-клиент.
  `mission.SetChatInputText` безопасен.
- **`/slash`-команды:** неизвестные съедаются до `EVENT_CHAT_MESSAGE`; слушать
  `EVENT_UNKNOWN_SLASH_COMMAND` (это делает AceConsole).
- **WidgetCore в аддон не загружается** (`/mui env`): `mainForm` — сырой userdata,
  `CreateChildByDesc` строго `(self, desc)`, клон именуют `SetName` после создания. Находки
  эмулятора AOUIEditor с `--common` описывают другую среду — сверяться с этим, прежде чем
  «чинить» по ним живой аддон.
- **Хвостовые нулевые байты** после перезаписи файла короче прежнего дают
  `unexpected symbol near '<eof>'`. Проверка — `tail -c 20 файл | xxd`.

### Ограничения API
- **`avatar.GetId` / `GetTarget` бросают до `EVENT_AVATAR_CREATED`** — звать после него или
  за `avatar.IsExist()`, не в pcall.
- **`object.RemoveBuff`** работает только на своём персонаже, питомце и корабле и только
  при `info.canDetach`.
- **`object.GetBuffs(id, true)`** отдаёт только бафы с `needVisualize = true`.
- **`unit.GetEquipmentSlotBonus`** отдаёт innate-статы пустыми; настоящий вклад
  экипировки — `itemLib.GetBonus(itemId)`, у чужой цели в полях `base + enchants`
  (`effective` = 0).

## Клонирование однотипных виджетов

Слоты рейда, значки аур и точки миникарты создаются клонированием ресурса XDB.

1. **Один XDB-шаблон** в подпапке (или в `Common/`, если общий), без числового суффикса,
   `<Visible>false</Visible>`, `<Pos>0</Pos>` — позицию ставит Lua.
2. Шаблон — ребёнок контейнера через обычный `<Item href="…xdb" />`.
3. `bindXxxSlots()` берёт шаблон, кэширует `desc` **до первого клона**, прячет оригинал и
   клонирует `parent:CreateChildByDesc(desc)` N раз.
4. Клон переименовывается `clone:SetName("XxxN")` — имена нужны для разбора
   `params.sender` в обработчиках (`^(%a+)BuffSlot(%d+)$`).

```lua
function bindMyThings()
	-- Шаблона может не быть (старый XDB): Unchecked отвечает nil, а не бросает (E.4).
	local template = wtMyContainer:GetChildUnchecked("MyThing", false)
	if not template then return end
	local desc = template:GetWidgetDesc()
	template:Show(false)  -- прототип всегда скрыт

	for n = 1, COUNT do
		-- Клон только что создан из живого desc: он валиден, проверять нечего (E.2).
		local clone = wtMyContainer:CreateChildByDesc(desc)
		clone:SetName("MyThing" .. n)
		local p = clone:GetPlacementPlain()
		p.posX = (n - 1) * STRIDE; p.highPosX = p.posX
		p.posY = BASE_Y; p.highPosY = BASE_Y
		p.sizeX = SIZE_W; p.sizeY = SIZE_H
		clone:SetPlacementPlain(p)
		wtMyThing[n] = clone
		wtMyThingInner[n] = clone:GetChildChecked("InnerName", false) -- дети — с именами шаблона
		clone:Show(false)
	end
end
```

`CreateWidgetByDesc` — устаревший псевдоним, используй `CreateChildByDesc`.

**Динамическое изменение числа клонов** (`maxBuffs`): `rebindBuffSlots()` (`Scripts/Shared/Auras.lua`) отдаёт
старые клоны в пул (`poolRelease`, `Scripts/Shared/WidgetPool.lua`) и обнуляет записи сразу, затем
`bindBuffSlots` берёт клоны из пула снова. Туда же — сброс состояния, указывающего на
старые виджеты (`tooltipActiveRec`). Вызывается из `optCommit` диалога.

**Когда применять:** от четырёх однотипных элементов, отличающихся только позицией
(слоты группы и рейда, бафы, строки инспекта, точки миникарты, кнопки меню). **Не применять:** к разнородным виджетам (рамки игрока и цели), к единичным.

**Флаг прототипа.** Для шаблонов, которые только клонируются, — стандартный
`<Header><isPrototype>true</isPrototype></Header>`. В `UI/UI*Holder.xdb` стоят оба —
`isPrototype` и `<Visible>false</Visible>`: для обёрток вокруг сложных виджетов
(`WidgetEditLine`) одного флага оказалось мало. Неожиданный артефакт на экране ищется
`/mui dumpvis` (запись на (0,0)).

## Архитектура

### Кадр (OnFrame)
`startFrameTicker()` → `LibStub("AceTimer-3.0"):RegisterFrameCallback(OnFrame)`. Покадровый
обработчик у аддона один, и это драйвер AceTimer; ModernUI сам
`common.RegisterFrameHandler` не вызывает (свод Per.1; бюджет кадра — 5 мс, Per.2).

Внутри:
1. Всегда: кольцо пробы `/mui perf` (`perfOnFrame`) и новое окно коалесценции событий
   (`peNewFrame`, `Scripts/Core/UnitEvents.lua`).
2. Если `uiHidden` или нет аватара — выход.
3. Каждый кадр сбрасывается кеш классов. Планировщик ClassBar проверяет активные таймеры раз в 100 мс.
   Полосы аур, кастбары и периодические задачи получают `timeMs` из обработчика кадра.
   По справочнику 18.0
   это те же часы, что и у `common.GetAbsTimeMs()`.
4. **Не больше одного периодического среза за кадр** (`PERIODIC` в `Scripts/Core/Scheduler.lua`) — самый
   просроченный из готовых:
   - миникарта — каждые `E.Config.profile.minimapTickMs` (100 мс);
   - игрок и его полосы аур — каждые `E.Config.profile.tickMs` (500 мс);
   - цель, её полосы аур и PvP-квадрат — `tickMs`;
   - остальное: инфотексты, PvP-квадрат игрока, пет, ToT, время в подсказке бафа — `tickMs`.

   Планировщик хранит ссылку на задачу с ближайшим сроком. Сроки меняются при регистрации,
   выравнивании через `PeriodicAlign` и запуске задачи. При совпадении сроков первым
   выполняется модуль, зарегистрированный раньше. После паузы пропущенные интервалы
   не воспроизводятся. Следующий срок отсчитывается от текущего кадра.

   Разрешение пета и ToT — поллеры oUF-Allods (0,5 с).

`common.Log*` из контекста кадра не звать: логирование там запрещено (`Scripts/Diagnostics/Perf.lua` его и не
делает).

### Раз в секунду (OnSecondTimer)
`OnSecondTimer` (`Scripts/Core/Scheduler.lua`): отметка тишины кадра для `/mui perf`, повторное прятанье
стандартных полос прогресса и детей `Plates`, перерисовка открытого инспекта (данные приходят
асинхронно), тик трекера барда, сверка неймплейтов с `avatar.GetUnitList()`
(`npEnforceTick`), затемнение группы по дистанции (`groupRangeSweep`) и через секунду —
страховочный проход инфополос (опыт, репутация, искра рисуются по своим событиям; проход
ловит то, что меняется без события).

### Роли юнитов и события (PE)
Роли — `player`, `target`, `pet`, `tot`, `party1..6`, `raid1..24`: по логическому
oUF-фрейму на роль (`Scripts/Core/UnitEvents.lua`). oUF-Allods владеет разрешением юнитов (резолверы
игрока/цели, поллеры пета/ToT, ручной резолвер для слотов группы и рейда —
`setRoleUnit(role, id)` из `Scripts/Modules/Group/Party.lua`/`Scripts/Modules/Group/Raid.lua`) и подписками на персональные события.
`PostUnitChanged` ведёт зеркала `roleUnit[role]` и `unitWatchers[id]` (обратный индекс
`id → роли`) и вызывает перерисовку роли. Реестр функций перерисовки — `Scripts/Core/UnitEvents.lua`
(`Monitor`, `MonitorHealth`, `MonitorAura`).

```
EVENT_OBJECT_HEALTH_CHANGED / BUFF_* (персональные, включены по id)
    ↓
oUF-Allods routeEvent               [каждому фрейму роли, привязанному к этому id]
    ↓
peFrameHandler(frame, …)            [Core/UnitEvents.lua]
    ↓
roleHealth[role]() / roleAura[role]() / roleRefresh[role]()
```

- Бафы с `isNeedVisualize == false` отбрасываются сразу; фрейм игрока пересылает события
  бафов трекеру барда.
- **Коалесценция:** первое событие вида (здоровье / остальное) у роли в окне кадра рисуется
  сразу, следующие только ставят роль в очередь; отложенный вызов (`DelayedCall`, кадром
  позже, не внутри `OnFrame`) перерисовывает каждую ждущую роль один раз, по 6 за вызов.
- **Одно событие — одна роль:** если юнит показан в двух ролях (цель цели = вы), событие
  приходит обоим фреймам, и каждый обновляет только себя.
- У игрока, цели и цели цели событие ауры обновляет только иконки, если рамка уже
  отрисована для текущего объекта. При смене объекта и при совместной обработке
  отложенного изменения здоровья и аур выполняется полная перерисовка. Отдельные
  полосы аур читают обновлённый снимок на своём периодическом шаге.
- Глобальные события изменения уровня и смерти обрабатывает `dispatchUnit(id)` через
  обратный индекс `unitWatchers[id]`. Событие изменения маны поступает по персональной
  подписке рамки цели.

### Группа и рейд
15 событий `EVENT_GROUP_*`/`EVENT_RAID_*` собраны в один AceBucket с окном 0,2 с
(`registerGroupRaidBucket`): кэш лидера, проверка готовности и `OnRosterChanged` —
пересчёт ролей группы и рейда и **по одной** перерисовке каждой панели. Тот же
`OnRosterChanged` вызывает смена зоны. `EVENT_RAID_LEADER_HELPER_CHANGED` подписан напрямую.
Отдельный бакет `EVENT_UNITS_CHANGED` (0,3 с) догоняет состав после холодного старта, пока не
у всех участников есть живой объект, и дальше молчит.

В `Scripts/Modules/Group/GroupSlot.lua` каждый набор слотов хранит свои кеши. Один вызов
`object.GetBuffs` и одно пакетное чтение непустого списка обслуживают аспект,
AuraWatch, подсветку диспела и полосу аур. При исчезновении участника `Clear`
сбрасывает состояние. Правка списка на месте требует `invalidateAuraWatch()`.
Смена профиля и импорт вызывают её через `E.Config.ApplyAllRefresh()`. Изменение
`groupAuraOpacity` передаётся существующим иконкам через `SetFade`.

При фильтрации по категориям без именного списка и проверки расходников сохраняется
порядок клиента. Такой фильтр обходится без чтения имён и сортировки. Ряды иконок
заполняются в пределах видимых мест. Если включено увеличение своих отрицательных
эффектов на цели, поиск продолжается, пока своими эффектами не заполнится весь
нижний ряд или не закончится список. Верхний ряд заполняется независимо.

### Контракты клиента 18.0

- LibGS и интеграция с AOPanel отправляют события дополнения через
  `common.SendUserModsEvent`.
- Сравнение идентификаторов участников при определении лидера, помощников и результатов
  проверки готовности учитывает числовой тип `UniqueId`.
- `buffCasterId` сначала читает `BuffInfo.casterId`. Если поле отсутствует и известен
  идентификатор экземпляра ауры, вызывается `object.GetBuffProducer`.
- Для переноса текста в подсказках AceGUI используется `SetTextStyle`. В рабочей ветке
  закреплены [версия LibAce-Allods из файла фиксации](../libace.lock.json), LibMovers v0.2.0 ревизии 9 (`8941bd05`) и oUF-Allods v1.1.0.
- Коммит `cbfd9d8` в `main`, внесённый после v3.15.0, ограничивает запрос цвета класса
  источника ауры объектами типа «юнит». Для устройства используется белый цвет.
  Исправление проверяется регрессионным сценарием в тестах.

### Окно настроек
В `Scripts/Config/Options/Controls.lua` каждая строка задаёт вид элемента,
категорию, ключ хранения, локализацию, начальное значение и применимые ограничения.
`Scripts/Config/Options/Schema.lua` собирает индексы полей, разделов и зависимостей
для перерисовки. `E.Config:View("nameplates")` возвращает снимок раздела.
Пять типов плашек и параметры без редактора определены в `Scripts/Config/Defaults.lua`.
Схема заполняет умолчания AceDB до первой загрузки профиля. При импорте целого
профиля проверяются типы данных. Для совместимости с прошлыми версиями сохраняются
числа за пределами нынешних ползунков. Для MUI-NP-1 проверяются и ограничения редактора.

`E.Config.BuildOptionsFromContent()` создаёт дерево AceConfig через LibAceConfigHelper.
AceConfigDialog-Allods рисует его через AceGUI-Allods в панели `AceGUIHost`.
При отсутствии панели `E.Config:Setup()` записывает причину в журнал.
Категория «Профили» — готовая страница AceDBOptions плюс экспорт/импорт. Если таблица
опций не зарегистрировалась, `E.Config:OpenDialog` ничего не открывает и пишет об этом в чат.

Категория или вкладка появляется, только если у неё есть строки. Обычная правка через
`optCommit` помечает профиль в AceDB через `MarkDirty`. Запись происходит на
`EVENT_SECOND_TIMER`. Для импорта, резервной копии и операций профиля используется
`E.Config.SaveSettings( true )`. Вызов `E.Config:ApplyChanges( keys )` объединяет ключи
до следующего `DelayedCall`. Таблица зависимостей в Schema.lua выбирает
модули и вид работы. Смена профиля, установка, сброс и неизвестный ключ вызывают
`E.Config.ApplyAllRefresh()` с отменой очереди. Подписи тестовых кнопок обновляются через
`RefreshButtons`, а `refreshPage` нужен при изменении состава страницы.

В `Scripts/Diagnostics/Commands.lua` зарегистрированы команды `/mui` и их псевдонимы.
Тест сравнивает реестр с выводом `/mui help` и руководством пользователя.

### Тестовый режим

`Scripts/Diagnostics/TestMode.lua` хранит активные примеры в `muiTest` на время сеанса.
Кнопки AceConfig и команда `/mui test` вызывают один обработчик. Он не меняет
профиль, состав, привязки ролей или подписки. Режимы используют обычные функции
отрисовки. Примеры участников и экранные 2D-индикаторы имеют отдельные виджеты.
Для остальных панелей обновление из игровых данных возобновляется при завершении
теста. Признак `preview` у списков эффектов блокирует снятие и подсказки.

`OnFrame` обслуживает один готовый к обновлению элемент за кадр. Для рейда
за один проход обновляются две рамки. Сценарий S13 проверяет стоимость анимации
24 участников и повторное использование виджетов. При входе в бой тест
закрывается, при вступлении в группу отключается только тест группы или рейда.

### Расстановка рамок

LibMovers рисует сетку, ручки и направляющие. `Scripts/Modules/Fixators/Fixators.lua` хранит координаты и связи
рамок в `moverLayout` активного профиля AceDB. При первом запуске адаптер один раз
копирует ключи зарегистрированных рамок из старой секции `ModernUI` в существующие
профили и ставит `global.migratedMovers`. Старая секция сохраняется для отката.
Координаты остаются в ключах `DnD:<путь виджета>`, связи по идентификаторам целей
находятся в `MoverAnchors` в той же секции. Сессия держит исходную раскладку и черновик
в памяти. «Применить» записывает их итог одним обновлением секции. Адаптер обновляет
цепочки при перетаскивании, смене размера окна и применении настроек. В расстановке
он сверяет все ручки с реальными границами рамок, вне расстановки обходит только
привязки. Интервал контрольной сверки в обработчике кадра составляет 100 мс.
Во время перетаскивания прямоугольником выбранной ручки управляет LibMovers.

После выбора персонажа адаптер сверяет координаты инфополос из 3.22.1 с предыдущим
снимком в `global.legacyDataBars`. Правила повторного входа и предпросмотра описаны
в [реестре миграций](SETTINGS_MIGRATIONS.md#координаты-инфополос).

### Стандартные дополнения клиента
- `ADDONS_TO_UNLOAD` (`Scripts/Core/State.lua`) и `STOCK_GROUPS` (`Scripts/Modules/Stock/Stock.lua`: настройка → стандартные
  аддоны) выгружаются `common.StateUnloadManagedAddon`, возвращаются `StateLoadManagedAddon`
  (`applyStockAddons`).
- Стандартные рамки игрока, цели, ToT, группы и маунта — дети аддона `Plates`. Их прячет
  `applyStockPlates` по `PLATES_CHILDREN` (пути вида `Avatar/PetBar`, найдены
  `/mui dumpplates`). Для заменённых `Avatar`, `Target`, `TargetsTarget` и `Party` модуль
  отслеживает `EVENT_WIDGET_SHOW_CHANGED`. При возврате штатных рамок и выгрузке
  снимает подписки. Раз в секунду `enforceStockPlates` проверяет замену виджетов.
  Событие `EVENT_AVATAR_TARGET_TARGET_CHANGED` обновляет привязку через oUF.
  Если скрыты все шесть рамок, `Plates` выгружается целиком. По умолчанию
  рамка маунта стандартная, и аддон остаётся загружен.
- `ContextOvertip` выгружается, пока включено `npHideStockOvertips`; стандартные полосы опыта и
  искры прячет `hideStockProgressBars`.
- При выгрузке ModernUI финализатор на `EVENT_ADDON_LOAD_STATE_CHANGED` возвращает всё.

### Анимация полос средствами клиента
Полосы HP, маны и каста, решимость, ряды ClassBar, заливки полос аур и инфополос, PvP-квадрат,
след урона на плашках анимируются движком (`PlayResizeEffect`), а не покадровым обработчиком Lua. Покадровый
путь полос аур обновляет только текст времени.

### Осмотр
```
ПКМ по фрейму → меню → «Осмотреть» → openInspect(targetId)
    ↓  inspectAcquire(acq, "open") → "request": GS.RequestInfo, если цель уже выбрана
    ↓  своего StartInspect нет; «ожидание данных…»
LibGS: StartInspect → EVENT_INSPECT_STARTED → GetFullInfo
    ↓  GS.OnInspectData(unitId) → inspectOnLibGSData: снимок, ТОЛЬКО данные
    ↓  avatar.EndInspect() — уже без нас
OnInspectStarted / inspectTick (1 Гц) / OnGearScoreAvailable → refreshInspectStats
    ↓  inspectCompare(mine, theirs, payload) → строки
renderStats(rows) — клоны InspectStatRow / InspectItemRow / InspectHeadRow в контейнере ScrollFrame
```
- Модель (`Scripts/Modules/Inspect/InspectModel.lua`) без виджетов: `inspectSnapshot`, `inspectCompare`,
  `inspectAcquire`, `inspectRuneString`. Эти функции проверяет регрессионный набор.
- `GS.OnInspectData` — наша точечная правка LibGS. Обработчик обратного вызова вызывается между `GetFullInfo` и
  `EndInspect`, поэтому только копирует данные: ошибка в нём оставит инспект открытым, а
  LibGS — в ожидании `EVENT_INSPECT_FINISHED`. Отрисовка — позже, вне обработчика обратного вызова.
- Снимок берётся и без обработчика обратного вызова: в своём `OnInspectStarted`, на тике и при открытии окна, если
  инспект уже стоит на этом юните (`isEquipReadable`: чужой мастер LibGS, стандартное окно).
- Запасной путь: два тика без данных → один свой `StartInspect` (`ownInspect`). LibGS после
  карты с запретом осмотра выключается до смены зоны и запросы молча глотает. Свой инспект
  закрываем сами, даже если окно уже закрыто; чужой не закрываем никогда. Пять тиков без
  данных → «данных нет».
- Для основных характеристик осмотр сравнивает вклад экипировки из `itemLib.GetBonus`.
  `avatar.GetInnateStats()` сопоставляет индексы с названиями для бонусов без имени.
- Ключ характеристики: `sysName`, иначе строковый ключ таблицы, иначе локализованное имя.
  Индекс массива ключом быть не может: разные характеристики разных вещей слиплись бы.
- Окно — AceGUI `Frame` (заголовок, строка статуса, кнопка закрытия, перетаскивание, Esc,
  уголок размера) с `ScrollFrame` внутри; создаётся при открытии, освобождается при закрытии.
  `Widgets/InspectForm/` — только скрытые шаблоны строк.
- Строки — наши клоны, а не виджеты AceGUI: его `Label` не несёт ни цвета, ни иконки.
  Растущие пулы на `mainForm`; элементом контейнера строка становится через `PushBack` и
  только пока показана. `Scripts/Shared/WidgetPool.lua` здесь не годится (потолок 64).
- Адаптер `scrollHost` в `Scripts/Modules/Inspect/Inspect.lua` проверяет `scroll.frame.real`, принадлежность
  контейнера окну и состояние парковки. Он же управляет `_scrollBar`. При обновлении
  LibAce проверьте эти поля, повторное открытие и запоздалый вызов старого окна.
- Строку цели красит `targetInfoLineStyle` — и из `OnGearScoreAvailable` тоже: GS приходит
  раньше ответа LibGS и закрывает быстрый путь `refreshTargetInfoLine`.

### Миникарта
- Для нового профиля `useStockMinimap=true` и `minimapStockSkin=false`.
  Переключатель миникарты ModernUI инвертирует значение `useStockMinimap`.
  Миграция 75 → 76 сохраняет прежний выбор с учётом пропущенных значений AceDB.
- Зона и её текстура пересчитываются по событиям смены зоны (`recomputeMinimapZone`);
  подпись зоны кэшируется и сбрасывается на `EVENT_AVATAR_ZONE_CHANGED` /
  `EVENT_AVATAR_CLIENT_ZONE_CHANGED`, раз в секунду — страховочное перечитывание.
- Свой периодический срез (`minimapTickMs`, 100 мс): прокрутка карты под аватара, точки.
  Футер (FPS и время) пишется не чаще раза в секунду и только при изменении.
- Точки — клоны (`bindMinimapDots`): POI 16, группа 5, SOS 6, задания 12, плюс точка супруга
  (`MINIMAP_*_DOTS` в `Scripts/Core/State.lua`).
- Стрелка аватара вращается `PlayRotationEffect` к `avatar.GetDir() − π/2` по
  `EVENT_AVATAR_DIR_CHANGED` и в срезе миникарты (изменение меньше 0,01 рад пропускается).
- Масштаб — радиус 50 / 100 / 200 м (`MINIMAP_ZOOM_LEVELS`).

### Индикаторы здоровья
- **Цвет текста.** В одном `NpName` имя и знак элиты используют класс `color`,
  а число уровня использует `levelColor`. Тип NPC задаёт цвет имени в режиме
  `auto`. Цвет угрозы имеет приоритет над выбранным вручную цветом имени.
  Для игроков обе части сохраняют цвет класса или ручную окраску.
  `EVENT_UNIT_LEVEL_CHANGED` обновляет одну строку. При изменении уровня
  персонажа модуль также пересчитывает цвет чисел у NPC по сохранённым уровням.
  Изменение только цвета сохраняет предыдущий замер строки.
- **Выравнивание.** В схеме 79 `npNameAlign` по умолчанию равен `center`.
  [Миграция 78 → 79](SETTINGS_MIGRATIONS.md) применяется ко всем сохранённым
  профилям и полному импорту. В формате `MUI-NP-1` явное значение сохраняется.
  В `Decorations.lua` дополнительная строка использует фактическое выравнивание
  имени после измерения. При размещении внутри полосы обе строки учитывают
  место для процентов здоровья. Предпросмотр получает гильдию из локали до
  расчёта высоты, а плашка в сцене использует данные игрока.
- **Ширина имени (QA15g).** Начиная со схемы 77 ключи `NameBackdropWidth` (`text`, `bar`)
  и `CenterLongNames` имеют префикс типа. Старый профиль получает значения по
  умолчанию. Частичный импорт `MUI-NP-1` меняет только переданные поля.
  `Scene.lua` оставляет по 120 единиц с обеих сторон полосы. Для центрирования
  используется меньшее из двух свободных полей с учётом значков, дистанции и
  ресурса класса. Для ресурса резервируется ширина подписи у края плашки.
  Поле здоровья вмещает `100%` при текущем кегле. Если полоса слишком узкая,
  проценты выносятся вправо с учётом стрелок.
- **Измерение.** В игре и предпросмотре `Decorations.lua` сначала даёт тексту
  доступную область. Через два вызова обработчика кадра очередь читает
  GetTextRect
  для максимум восьми плашек за кадр. Перевод из пикселей в единицы интерфейса
  использует `ceil(sizeX * fullVirtualSizeX / realSizeX)`. Поведение 3D-проекции
  требует проверки в клиенте 18.0. После двух пустых ответов
  ширина оценивается по числу символов, регистру и кеглю. Если до округления
  результат совпадает с шириной поля `item.available` с точностью до одного
  физического пикселя, оценка применяется сразу, когда она меньше поля
  более чем на один кегль. Это сохраняет замер почти заполненной строки.
  При `fallback=field-width` в `px` остаётся исходная ширина, в `text`
  выводится оценка. Текст, регистр, кегль,
  геометрия и смена масштаба сбрасывают замер. Отвязка удаляет запись из очереди
  и кэша. Команда `/mui np3d names` выводит сохранённый результат, форму ответа
  (числа или таблица), ширину и размещение поля здоровья.
  Команда `/mui np3d distance` выводит накопленные счётчики по типам.
  Для пользовательских дополнений `object.GetDistance` может вернуть `nil`.
  Такой ответ учитывается в пределах прохода и сам по себе не скрывает плашку.
  Сверены ветка `main` и уточнения API
  на SHA `8f72c3eb56e7bbbee7a3ed99f638fc45de9603e5`.
- **Сцена.** Для каждого назначения MUI регистрирует скрытый виджет через
  `MainScreenControl3D:AddWidget3D`, затем привязывает его к юниту через
  `object.AttachWidget3D` и показывает. Размер активной плашки меняет `SetWidget3DSize`.
- **Слои.** `E.Nameplates.ops` инкапсулирует вызовы клиента. В тестах его заменяет реализация,
  подсчитывающая вызовы. `E.Nameplates.npRoster`, созданный через `makeRoster`, связывает
  идентификатор объекта с записью индикатора. При освобождении MUI скрывает плашку и
  снимает её регистрацию в той же сцене. Пул хранит скрытые 2D-виджеты.
- **Выбор.** `npCollectCandidates` фильтрует `avatar.GetUnitList()` через `npWanted`
  (правила видимости и петы — в конце, они стоят вызовов), цель поднимается, `npSelect`
  берёт лучшие `npCap()` по (приоритет, дистанция). Раз в секунду `npEnforceTick` сверяет
  список; события — появление и исчезновение юнитов, пакеты изменений здоровья, отношение, имя, смерть, цель, смена зоны.
- **Пул.** После снятия регистрации виджет можно сразу использовать повторно.
  При отвязке удаляются таймеры, анимация масштаба, персональные подписки и данные
  предыдущего юнита. Если сцена отказала в регистрации или снятии, виджет уничтожается.
- **Каст.** Обработчики в `Scripts/Shared/Cast.lua` обновляют общий снимок `mobCasts` до передачи
  события индикаторам. FREEZE содержит прогресс, длительность берётся из START.
  Повторная привязка учитывает паузу, предельное время хранения паузы составляет 30 с.
  Если занятый ID снова появляется без события исчезновения, общий сервис сверяет каст
  с данными живого NPC. Таблица `seenUnits` включает юнитов за пределами видимости
  плашек. При выключенных плашках периодическое обновление учитывает известную цель
  без дополнительного запроса к клиенту. До первого наблюдения юнита сохраняется
  ранний START. При смене зоны и выгрузке сведения о юнитах очищаются.
  Опция восстановления обращается к `unit.GetMobActionProgress` только у живого NPC.
- **Ауры.** `Scripts/Modules/Nameplates/Auras.lua` фильтрует результат одного пакетного чтения. При событийном
  обновлении персональные подписки AceEvent принадлежат записи юнита. Повторные события
  объединяются в порядке поступления. За 100 мс обслуживаются до 12 записей.
  Ближайшее окончание видимой ауры ставит юнита в ту же очередь даже при скрытых
  таймерах. Сверка раз в 5 с восстанавливает
  пропущенные изменения. После освобождения последней записи снимаются общие подписки.
- **Декорации.** `Scripts/Modules/Nameplates/Decorations.lua` создаёт необязательные дочерние виджеты по мере надобности.
  `npTimerTick` обходит таймеры активных кастов и аур с интервалом 100 мс.
  Анимация размера в 3D длится 140 мс и использует отдельный список переходов.
- **Контекст.** `Scripts/Modules/Nameplates/Rules.lua` читает состав, роли и цели заданий для включённых
  функций. Проекция пересечений использует `object.GetInstantProjectedInfo` при сверке.
  Результат меняет только прозрачность. Ограничения типов действуют внутри общего лимита.
- **Профиль.** `npProfileFields` строит перечень полей из схемы настроек.
  `MUI-NP-1` проверяется до изменения профиля. `Scripts/Config/ProfileShare.lua` хранит один
  список изменённых полей для отмены. Поля возвращаются только при совпадении
  с применённым значением. `onProfileEvent` сбрасывает историю, включая замену
  содержимого той же таблицы AceDB. В `values` ключ `npCutaway` хранит цвет,
  а `npCutawayEnabled` указывает на переключатель `E.Config.profile.npCutaway`.
  Импорт `plates` через Universe
  требует выбора в окне импорта и использует общую резервную копию.
- **Редактор.** `npPreviewEditor` рисует экранный образец через `E.Nameplates.ops`.
  Тип, состояние и выделение принадлежат окну. Остальные поля используют ту же
  схему и профиль, что и основное меню. `NPView.forget` снимает образец с таймеров.
- **Проверка API.** Для этих изменений проверены карточки Allods Lua API
  и уточнения клиента
  из `main` на ревизии `edb95025c0cebb9582c54294f16f4e5bffdfd309`.
- **Профили** — `npUnitType()` и `npT(type, key)` (конвенция 7).
- **Приглушение** — одно `SetFade` на плашку: на Widget3D оно гасит её целиком
  (api-errata).
- **Значки заданий и служб.** Имя иконки считается по правилам клиента
  (`npQuestIconName`, порт `GetQuestIconName` из стандартного
  `ScriptQuestBookExtension.lua`); текстура ищется в списках клиента, затем в своей группе
  `marks`. Клиент аддону свои списки не отдаёт, поэтому `scripts/extract-stock-marks.py`
  копирует 29 текстур из `Interface.Mini.pak` в `Widgets/Nameplates/Texture/Stock/` байт в
  байт. Тест сторожит покрытие: 84 комбинации тип × флейвор × состояние. Недокументированные
  функции чтения пробуются только из `/mui np3d tex`.
- **Чего не будет** (проверено): кликабельной плашки — пришлось бы загородить мир;
  задержки кастбара после провала — у `EVENT_MOB_ACTION_PROGRESS_FINISH` только `id`
  (замер `npStat.castEarly` в `/mui np3d`); автора прерывания — нет CombatLog. Threat-метра
  нет, но «кого бьёт моб» дешёв: `unit.GetPrimaryTarget` отвечает по любому юниту.
- Безопасно на игроках `unit.GetQuality` (в отличие от `unit.HasBossPlate`).
  Питомцев и помощников проверяет `object.IsPet`. Для остальных призванных
  юнитов проверяется `unit.GetFollowerMaster`.

### Сумка и банк (Bags.lua, BagsView.lua, BagsModel.lua)
Экспериментальные окна сумки и банка включаются командой `/mui bags`. Клиент ограничивает
работу со ссылками на предметы, отдельными событиями стандартных окон и быстрыми
действиями у торговца, на почте, в банке, при обмене и на аукционе. Доступ к этим
операциям сохраняет режим оформления стандартных окон в `Scripts/Modules/Bags/BagsStock.lua`.

Окно сумки выключено по умолчанию (`bagsEnabled`); выключенный модуль не держит ни
обработчиков, ни опроса, ни виджетов. Окно банка включается вместе с ним (`bankEnabled`,
по умолчанию включено) и устроено так же — см. последний пункт. Всё, на чём стоит модуль,
выяснено пробой `/mui bagprobe` и записано в api-errata.

- **Зеркало.** Стандартный `ContextBag` остаётся загруженным: без него клавиша сумки не
  работает, а его скриптовые события до аддона не доходят. Его окно (`ContextBag → Bag`)
  гасится `SetFade( 0 )` и делается прозрачным для мыши (увод за экран сам по себе окно не прячет; исходное положение запоминается), а наше
  повторяет его `IsVisible()` опросом раз в 100 мс цепочкой `DelayedCall`. Клавиша сумки и
  Esc остаются за клиентом, поэтому у нашего окна нет кнопки закрытия. Выключение настройки,
  смена профиля и выгрузка аддона (`bagsShutdown` в финализаторе) возвращают стандартному окну
  его положение и останавливают опрос.
- **Слои.** `Scripts/Modules/Bags/Bags.lua` — контроллер: зеркало, события, раскладка, поиск, сортировка.
  `Scripts/Modules/Bags/BagsView.lua` — настоящий `bagOps` на виджетах `Widgets/Bags/`; собирается при первом
  включении (`bindBagsView`), там же регистрируются реакции. `Scripts/Modules/Bags/BagsModel.lua` — чистые
  функции. В тестах реализация `bagOps` подсчитывает вызовы, а функции клиентского API
  возвращают данные тестового контейнера.
- **Ячейки.** Ячейка `i` показывает слот `i − 1` всегда; раскладка её только двигает.
  Клоны шаблона `BagSlot` создаются порциями по 64 и не пересоздаются. Каждая ячейка
  зарегистрирована `DNDRegister( слот * 1000 + 1 )` — идентификатором стандартной сумки, — так
  что перенос делает стандартный `ContextDragNDrop`; своего кода переноса и продажи нет. Пробой
  проверена продажа броском на окно торговца; перенос между ячейками и на панель умений в
  игре ещё не проверен. `DNDUnregister` на незарегистрированном виджете бросает, поэтому
  ячейка помнит своё состояние.
- **События.** Пока модуль включён, подписаны `EVENT_CONTAINER_ITEM_ADDED` и
  `EVENT_CONTAINER_ITEM_REMOVED` — по ним живут метки новых предметов и при закрытом окне.
  `EVENT_CONTAINER_ITEM_CHANGED`, `EVENT_CONTAINER_CHANGED`, `EVENT_INVENTORY_SIZE_CHANGED` и
  `EVENT_AVATAR_MONEY_CHANGED` подписываются при показе окна и снимаются при скрытии.
- **Отрисовка.** Событие ничего не рисует, оно помечает слот грязным. Один отложенный сброс
  (50 мс) рисует грязные слоты, не больше 96 за раз, остаток — следующим кадром. Одна
  сортировка даёт по три события на каждый предмет инвентаря, и все они сходятся в те же
  несколько сбросов. Открытие окна — полная перерисовка тем же путём.
- **Сортировка** — `bagCompare` и один `avatar.ArrangeContainerItems` на секцию (базовая
  сумка и каждый карман). `bagBuildMoves` отрезает хвост из слотов, которые остаются на
  месте: список во всю длину сумки клиент отвергает. Список всегда короче секции
  (потолок `n − 1`). Секции уходят по одной, раз в 2,5 с: вызов, пришедший раньше, клиент
  молча отбрасывает.
- **ПКМ** — только надеть (`avatar.EquipItemById`) или применить (`CheckCanUseItem` →
  `UseItem`). Быстрого клика у торговца, почты, банка, обмена и аукциона нет: сказать
  стандартному коду «продай» аддон не может. Продажа — перетаскиванием на окно торговца.
- **Переполненная сумка.** Третья коробка `over` над `ITEM_CONT_INVENTORY_OVERFLOW` — не
  окно, а полоса `BagsOverflow` внутри окна сумки (`overOps`, тот же `makeOps` без стандартного
  окна, ячейки `MuiOverSlot<N>`, DnD-вид 22). `overPrepare` вызывается из раскладки сумки:
  показывает полосу при непустом контейнере и возвращает её высоту, на которую растёт окно.
  Размер контейнера плавает, поэтому полоса никогда не читается по номеру слота
  (`GetItem` на исчезнувшем слоте бросает): отрисовка — только через `GetItems`, клик —
  после сверки с `GetSize`. Три события `EVENT_INVENTORY_OVERFLOW_*` перекладывают и
  перерисовывают полосу целиком. ПКМ — `containerLib.MoveSlotItem` в сумку после
  `CheckMoveSlotItem`. В игре не проверено ничего из этого.
- **Отметки ячейки.** `bagReadLook` читает ещё `GetCountInfo` (заряды, при `limit` > 1
  идут на место счётчика одиночного предмета), `GetTemporaryInfo` (срок — плашка `BagSlotTemp` в левом
  верхнем углу: жёлтый текст 13 pt на чёрном 80 %, ширина по тексту — `bagTempWidth`;
  тикает вместе с откатами через `b.temps`) и `IsCursed` (уголок
  `BagSlotMark`); уровень (`info.level` у надеваемого или `forceShowLevel`, настройки
  `bagsItemLevel` и `bagsItemLevelThreshold`) — на том же месте `BagSlotLevel`, цвет —
  класс `color`. `containerLib.IsItemSlotEnabled` = false затемняет ячейку (`ops.setBusy`).
  `EVENT_GAME_ITEM_CURSED_CHANGED` и `EVENT_ITEM_SERVER_CMD_FINISHED` находят ячейку через
  `containerLib.GetItemSlot` и перерисовывают её. Цена — десять движковых вызовов на
  отрисованный предмет; её держит сценарий производительности S10 (открытие 336 ячеек и серия запросов сортировки).
- **Откат.** Откат предмета — откат его заклинания или суточный
  (`itemLib.GetStateCooldownMs`), что кончится позже: `bagReadCooldown` =
  `itemLib.GetSpell` → `spellLib.GetCooldown().remainingMs`, читается при отрисовке ячейки.
  `EVENT_CONTAINER_ITEM_EFFECT` (`EFFECT_TYPE_COOLDOWN_STARTED` / `_CHANGED` / `_FINISHED`,
  подписан только при показанном окне) перечитывает его; для предмета без заклинания
  берётся `remaining` события (единицы в карточке не названы, считаю миллисекундами).
  Ячейка помнит момент окончания, один тикер на оба окна раз в 500 мс переписывает текст
  (`ops.setCooldown`: затемнение `BagSlotShade` + текст `BagSlotCd`) и сам останавливается.
- **Правый клик** (`bagOnSlotRmb`) решает по тому, что предмет говорит о себе, в порядке
  стандартного `ScriptContextBuyPlusAdv`: надеть → «на предмет» → активатор
  (`GetActivationInfo().isItemActivator`, цель по следующему клику, `avatar.ActivateItem`) →
  сундучок стопкой (`GetBoxInfo().canUseStack`, `avatar.OpenBox( id, n )`) → на точку
  (`IsPointed`: `mission.ShowAEMark`, `EVENT_AEMARK_POINT_CLICKED`, `UseItemOnPoint`) → свои
  варианты (`IsUseItemAndTakeActions` / `IsUserChoice` у не-`IsUsable` предмета:
  `askChoice` → `askCount` → `askConfirm` → `UseItemAndTakeActions( id, n, sysIndex )`) →
  `UseItem`. Отсутствующая функция пропускает свой шаг. Вопросы — панель `BagsCount`
  (`ops.askCount` / `askChoice` / `askConfirm` в `Scripts/Modules/Bags/BagsView.lua`), ответ всегда уходит из
  реакции кнопки. Не проверено в игре ничего; про точку отдельно: карточка
  `UseItemOnPoint` требует мышиной реакции, а клик метки — событие, и своей текстуры метки
  (`SetAEMarkDecal`) у аддона нет. Применения на маунта и активации за валюту нет.
- **Деление стопки** — Shift + ПКМ: `shiftHeld( params )` в `Scripts/Modules/Bags/BagsView.lua` (бит 1 в
  `params.kbFlags`; глобалы `KBF_*` в песочнице аддона nil), `split` в `Scripts/Modules/Bags/Bags.lua`:
  `askCount( стопка − 1 )` → `bagFirstFree` → `containerLib.CheckMoveSlotItem` →
  `MoveSlotItem( cont, slot, cont, пустой, n )`. Пустой слот ищем сами: `nil` отдал бы
  выбор клиенту, а он мог бы слить часть обратно в ту же стопку.
- **Предмет на предмет.** Ожидание цели в стоке — состояние стандартного окна, поэтому своё:
  ПКМ по предмету с `itemLib.IsUseOnItemAndTakeActions` (и `CanActivateForUseOnItem` ≠ false)
  запоминает его в `mod.useSrc` и ставит курсор `itemLib.GetUseOnItemCursor`; следующий
  клик по ячейке любого из двух окон (реакции `mui_bag_lmb` и `mui_bag_rmb`) вызывает
  `avatar.UseItemOnItemAndTakeActions( источник, цель )`, если `itemLib.CanUseOnItem` ≠ false.
  Отказ оставляет предмет ждать, `itemLib.IsMultipleUse` — тоже; пустая ячейка, сам предмет
  и закрытие сумки снимают ожидание. Количество: если `itemLib.GetUsageInfo( источник )`
  отвечает `useStack` и в стопке больше одного, `bagOps.askCount` показывает окно
  `BagsCount` (ползунок 1…стопка, начальное значение — `useAmount`, при −1 вся стопка), а
  вызов уходит из реакции его кнопки третьим аргументом. Выбора варианта применения
  (`GetUsagesOnItemInfo`, `IsUserChoice`) нет — уходит вариант по умолчанию. Все функции
  известны только по карточкам.
- `/mui bags` переключает `bagsEnabled`, `/mui bags status` печатает счётчики опроса,
  сбросов и отрисовок.
- Страница «Сумки» в `E.Config.schema.rows` (вкладки `general` / `colors`) показывает только ключи,
  которые читает `Scripts/Modules/Bags/BagsStock.lua`: `bagsStockSkin`, `bagsWidth`, `bagsSlotSize`,
  `bagsSpacing`, `bagsQualityColors`, `bagsQualityPercent`, `bagsTempTime`, `bagsMoneyText`, `bagsMoneyIcons`, `bagsMoneyFormat`,
  `bagsStockBank`, `bankWidth`, `bankSlotSize`, `bankSpacing`, `bagsSlotSkin`,
  `colors.bagSlotBg`, `colors.bagSlotBorder`,
  `colors.bagFrameBg`. Три строки вкладки `sort` (`bagsSortAscending`, `bagsSortInverted`, `bagsSortCompact`) читает
  сортировка в `Scripts/Modules/Bags/Bags.lua`, которую вызывает кнопка стандартного режима. Ключи
  своего окна и банка (`bagsEnabled`, `bankEnabled`, `bagsSplit*`,
  цвета ячеек, размеры банка и др.) живут в настройках без строк —
  регрессионный тест следит, что строки не вернулись.
- **Банк.** В `Scripts/Modules/Bags/Bags.lua` состояние одного окна — «коробка» (`newBox`): `bag` над
  `ITEM_CONT_INVENTORY` и `bank` над `ITEM_CONT_DEPOSITE`; отрисовка, раскладка, поиск и
  сортировка у них общие, бэкенды — `bagOps` и `bankOps` (оба строит `makeOps` в
  `Scripts/Modules/Bags/BagsView.lua`, ячейки банка — клоны того же `BagSlot` под `BankFrame`, имя
  `MuiBankSlot<N>`). Отличия банка:
  - зеркалит `ContextDepositeBox → MainPanel`; содержимое читается только при
    `containerLib.IsOpen` (геттер по закрытому банку пишет ошибку в лог) — проверка
    `readable` стоит перед каждым чтением, а `EVENT_DEPOSITE_BOX_CHANGED` прячет окно,
    не дожидаясь опроса;
  - ячейки зарегистрированы `DNDRegister( слот * 1000 + 5 )` (`DND_DEPOSITE` из
    стандартного `GlobalScript`); перенос между банком и сумкой в игре ещё не проверен;
  - меток новых предметов, денег, ПКМ и своей строки поиска нет — поиск окна сумки
    затемняет и ячейки банка;
  - пауза 2,5 с между `ArrangeContainerItems` общая на оба окна;
  - `bankEnabled` выключается без перезагрузки (`bankOn` / `bankOff`): стандартное окно банка
    возвращается, окно сумки остаётся нашим.

**Оформление стандартной сумки.** Модуль `Scripts/Modules/Bags/BagsStock.lua` включается параметром
`bagsStockSkin`, который по умолчанию выключен. Для работы этого режима требуется
отключить экспериментальное окно (`bagsEnabled`). Клиент обрабатывает действия с
предметами, вкладки карманов и отправку ссылок в чат. ModernUI скрывает `BagFrame`,
прикрепляет `BagsStockBg` к `ContextBag → Bag` и размещает строки по шесть ячеек
в пределах настроенной ширины. Геометрию сетки рассчитывает `bagStockLayout`.

В клиенте 18.0 значения `sizingX` и `sizingY` определяются ресурсом XDB. При изменении
положения и размеров через `SetPlacementPlain` модуль сохраняет эти поля. При каждом
открытии он повторно применяет оформление. Периодическая проверка отслеживает
изменения размеров выбранной ячейки и параметров размещения. Если окно получает
размер от дочерней области `Area`, проверяются также её размеры. Исходные параметры
сохраняются для восстановления при отключении оформления. Счётчик `resets`
в диагностике `/mui bags status` фиксирует случаи восстановления геометрии клиентом.

Панель поиска `BagsSearch` присоединяется к стандартному окну через `bagsSearchMove`,
если ширины окна достаточно для её размещения. `BagSlotShade` затемняет неподходящие
результаты. Номер активного кармана определяется по вкладке с `GetVariant() == 1`.
`Tab01` соответствует базовой сумке, `Tab02` — первому карману. Индекс ячейки
вычисляется как начало секции плюс `(строка − 1) × 6 + (столбец − 1)`.
При смене вкладки, запроса, настроек или состояния контейнера данные обновляются
на очередном опросе.

При включённом `bagsQualityColors` рамка `BagSlotRim` использует цвет из
`PALETTE_ITEM_QUALITY`. Затемнение при поиске скрывает эту рамку. Процент качества
ремесленной экипировки рассчитывается функцией `bagBudgetText` по данным
`itemLib.GetBudgets`. Совпадающие бюджеты атаки и защиты обозначаются одним
числом, различные отображаются в порядке «атака/защита».

Оставшееся время временного предмета (`bagsTempTime`) отображается жёлтым текстом на
тёмном фоне `BagSlotTemp`. Оно вычисляется по сохранённому времени окончания
действия из `GetTemporaryInfo().remainingMs`. После истечения срока ячейка
перечитывается. Уровень предмета на стандартной ячейке отображает клиент.
`bagsItemLevel` применяется в экспериментальном окне.

Функции `placeFoot`, `dress` и `paintTabs` размещают заголовок, поиск, вкладки и
строку денег. Закрытие окна и смену кармана обрабатывают стандартные кнопки.
Сортировку и поиск выполняет ModernUI.

- **Оформление стандартных кнопок.** Модуль задаёт расположение и размер кнопки
  клиента. Поверх неё размещается графическая накладка с `TransparentInput`. Так сделаны крестик (`Close` 20×20 в
  правом верхнем углу под `BagsStockClose`, в игре принято 2026-10-10) и вкладки (`Tabs`
  влево вниз, `TabNN` по 72×22 под `BagsStockTab` с названием кармана; открытая — та, у
  которой `GetVariant() == 1`, сверяется на каждом опросе). Счётчик новых предметов
  берётся из текста кнопки клиента. Накладка показывает его справа от названия
  кармана и освобождает это место, когда клиент сбрасывает счётчик. У накладки
  нет подсветки под курсором: положение курсора аддону недоступно.
- **Тема.** Кнопка сортировки и накладки вкладок и крестика следуют теме окна настроек
  (`E.Config.profile.aceTheme`): на тему свой шаблон каждого (`BagsStockSortBtn[_ElvUI|_Classic]`,
  `BagsStockTab[...]`, `BagsStockClose[...]` с плашкой и крестиком темы в
  `BagsStockClosePlate[...]`; пишет `scripts/gen-bag-theme.py`) на плашках и подписи этой темы из
  `Widgets/AceGUI`. Заливка выбранной и остальных вкладок — `tabOn` / `tabOff` темы; бэкенд
  AceGUI их не отдаёт, поэтому таблица `THEME` в `Scripts/Modules/Bags/BagsStock.lua` повторяет его `THEMES`
  (альфа 1 — накладка должна закрывать стандартную вкладку). Смена темы без перезагрузки — восстановление исходной геометрии
  с последующим применением новой темы: виджет не меняет шаблон.
  В теме же — заголовок (`BagsStockTitle[...]`, формат `AceGUIWinTitle` темы; он по центру,
  как у окна настроек, поэтому заголовок растянут между левым полем и кнопками), подпись
  поиска и деньги (`AceGUITextRight`). Всего восемь шаблонов на тему (с чекбоксом меню сортировки).
- **Ячейки** (`bagsSlotSkin`, в депозите всегда). Под каждую ячейку кладётся клон
  `BagsStockSlotBg` (приоритет −1): его цвет — рамка (`colors.bagSlotBorder`), внутри на
  пиксель — заливка `BagsStockSlotFill` (`colors.bagSlotBg`). Сама стандартная ячейка сумки не
  трогается: ни у `ItemNN`, ни у строки `SlotLineNN` нет фонового слоя, `SetBackgroundColor`
  на них бросает «Back layer not exist» (в игре, 2026-10-11) — гасить нечего, и с нашим
  фоном под ячейкой она и так выглядит как надо (принято в игре). Смена
  настройки — восстановление исходной геометрии и повторное применение оформления.
- **Опции сортировки.** Кнопка со стрелкой `BagsStockSortOpt[...]` (реакция
  `mui_bagstock_sortopt`) рядом с кнопкой сортировки открывает меню `BagsStockMenu` — нашу
  панель, прикреплённую к стандартному окну под кнопкой (приоритет 300), с тремя строками
  `BagsStockCheck[...]` (чекбокс темы, реакция `mui_bagstock_sortcheck`): `bagsSortAscending`,
  `bagsSortCompact`, `bagsSortInverted`. Клик по строке сразу сохраняет настройку. Меню
  закрывается той же кнопкой и вместе со своим окном. Окно AceGUI для этого не годится
  (пробовали, в игре 2026-10-11): оно живёт в форме аддона, а та лежит под стандартными окнами,
  — окошко оказалось под сумкой, не у своей кнопки, и его строки слились в одну.
- **Сортировка текущего кармана.** `BagsStockSortBtn` — кнопка с подсветкой
  (реакция `mui_bagstock_sort`), сортирует секцию открытой вкладки через
  `bagSortSection( k, true )`: третий путь в `sortStart` (`loose`) работает без своего окна,
  с той же паузой 2,5 с и правилом длины списка. Стандартные `Buttons → Sort` и `DropDown`
  убраны с глаз и из-под курсора (`SetFade( 0 )` + размер 0 — одного гашения мало, погашенный
  виджет ловит клики); ряд `Buttons` с замком `Lock` стоит слева от нашей кнопки.
- Стандартный `Header` гасится `SetFade( 0 )` (ввод остаётся за ним — в игре принято), наш
  `BagsStockTitle` стоит у левого края. Подпись поля поиска — `BagsStockSearchLabel`, поле
  стоит после неё в строке под шапкой.
- Деньги (`bagsMoneyText`): наша панель `BagsStockMoney` (перерисовка по
  `EVENT_AVATAR_MONEY_CHANGED`). Со значками (`bagsMoneyIcons`) — на каждую монету из
  `bagMoneyParts` клон числа `BagsStockMoneyNum` и клон значка `BagsStockCoin`, от правого
  края; ширина числа — оценка 7 px на цифру и 3 px на апостроф (ширину текста аддон не знает;
  разряды делит `bagGroupDigits` — «12'195'873», и в строке буквами тоже). Значок один —
  серая монета `Textures/BagCoin` (рисует `scripts/gen-coin.py`, исходник
  `art/BagCoin.png`). Для генератора с Pillow укажите путь к AAS первым аргументом.
  Без аргумента он проверяет `AOUIEDITOR`, затем `AAS`, затем использует
  `/usr/local/bin/aas`. Для проверки работайте в копии дерева. Цвет золота, серебра и меди задаёт `SetBackgroundColor`. Без значков —
  строка `BagsStockMoneyText` с буквами (`bagFormatMoney`). Стандартный же `Money`
  убран (`SetFade( 0 )` + размер 0). Выключатель возвращает стандартный; смена
  режима — восстановление исходной геометрии и повторное применение оформления. Место в обоих случаях одно: своя строка
  над вкладками, справа (в одном ряду вкладки налезали на деньги — в игре, 2026-10-11). `Overflow` и `Bottom` (обычно скрыты) получают новые
  нижние поля.
- **Восстановление геометрии.** Клиент при открытии окна повторно размещает часть виджетов (в игре,
  2026-10-11: после второго открытия поверх нижних рядов лежала полупрозрачная полоса), а
  что именно — из его кода не прочитать. Поэтому: каждое открытие — новая перекройка; места
  `Tabs`, каждой `TabNN`, `Close` и `Buttons` сверяются на каждом опросе (`skin.watch`,
  возврат стоком считается в `resets`); стандартные
  полосы `Overflow` и `Bottom` стоят между ячейками и деньгами, и видимая отодвигает ячейки
  на свою высоту. Причина полосы снята логом открытий (2026-10-11, отладочная печать
  после этого убрана): при открытии сток возвращает `Area` свой нижний отступ (105 вместо
  нашего), `Tabs` — ширину 300, `Money` — ширину 250; отступы `Area` тоже под сторожем
  (размер — нет: его сток анимирует при смене вкладки). В лог режим больше не пишет;
  счётчики перекроек и возвратов — в `/mui bags status`.
- Шаблоны накладок, кнопки и подписей едут детьми `BagsStockBg`; при выключении клоны
  уничтожаются, места и `SetFade` стандартных виджетов возвращаются.

**Депозит** использует стандартное окно `ContextDepositeBox → MainPanel`.
Оформление требует `bagsStockSkin` и `bagsStockBank`. В `BagsStock.lua` для
банка выделено состояние `bank`. Окно и список читаются при открытом
`ITEM_CONT_DEPOSITE`. Структура описана в [деревьях виджетов](stock-widget-trees.md).

- `bankLayout` находит `DepositeBoxContainer` или `Container`. Панели
  `SlotsPlateNN` или `PlateNN` бывают детьми общей `DepositeBoxContentInner`
  или самостоятельными элементами списка. Нумерация At
  начинается с единицы. `bankSlots` ищет ячейки в самой панели или в её
  дочерней панели `Deposite`. Индекс предмета равен
  `(номер панели − 1) × 12 + позиция в панели`, где позиция начинается с нуля.
  Пропуск скрытой панели сохраняет индексы следующих предметов.
- После проверки всех ячеек `bindGrid` временно переносит их через
  AddChild.
  Для каждой группы одноимённых ячеек предусмотрена своя обёртка с общим
  началом координат. Владельцем и обработчиком ввода остаётся клиент.
  Штатный список скрыт. Его элементы остаются на месте.
- В QA15j при `sizingY=2` высоту `MainPanel` задаёт скрытый штатный контейнер.
  Согласно правилам размещения
  она равна сумме `posY`, `sizeY` и `highPosY` контейнера. В `fitBank` это
  верх сетки, высота видимой части и нижний отступ. Режим `sizingY` задан
  в ресурсе. Опрос восстанавливает все три поля, если клиент их сбросил.
  Для формы с собственными размерами сохраняется прямое задание высоты.
  `LibDnD` читает размер через `GetPlacementPlain()`, поэтому в поле
  `sizeY` перемещаемого виджета записывается фактическая высота из
  `GetSmartPlacementPlain()`. Для проверки сравните её с высотой
  `GetRealRect()` в пикселях с учётом масштаба.
- `DepositLayout` вызывает `BagLayout` для одной секции. Окно получает ширину
  `bankWidth` в пределах виртуального экрана. Сетка центрируется с отступами
  от 8 единиц. На заголовок отводится 30 единиц, на поиск ещё 26 и на нижний
  отступ 8. При переполнении расчёт повторяется с резервом 24 единицы справа.
  В отдельный статический `MuiDepositScroll` выбранной темы добавляется
  только `MuiBankCanvas` с уже рассчитанной высотой. После `ForceReposition`
  смещение ограничивается новым диапазоном. Без прокрутки панель крепится
  прямо к окну. При изменении разрешения учитывается виртуальный размер
  из `AceScreenSize`.
- В QA15k `anchorBank` читает фактические размеры из `GetSmartPlacementPlain()`
  до первого изменения штатного окна и после успешного перетаскивания.
  Перемещается форма с собственными размерами или `MainPanel` у полноэкранной
  формы. Для каждой оси `bankAxis` переводит штатное выравнивание в координату
  левого или верхнего края. Окно в одной половине экрана сохраняет внешний край.
  Пересечение середины сохраняет центр, кроме случая касания одного края экрана.
  Две независимые оси дают девять сочетаний.
- В `bank.x` и `bank.y` хранятся доля `anchor` (0, 0,5 или 1) и смещение
  относительно одноимённой точки экрана. При каждом изменении размеров
  `fitAxis` вычисляет начало окна как `(экран − размер) × anchor + offset`.
  Только результат ограничивается границами экрана и переводится обратно
  в `posX/Y` или `highPosX/Y`. Половины единицы сохраняются без округления.
  Смена темы, замена сетки и закрытие банка сохраняют выбор в памяти.
  Отключение оформления или выгрузка его сбрасывает. Схема 78 не меняется.
- `DnD.SetLayoutCallbacks` откладывает пересчёт во время движения. При отмене
  LibDnD возвращает исходное размещение. Событие `EVENT_POS_CONVERTER_CHANGED`
  сбрасывает ключ раскладки, поскольку LibDnD восстанавливает смещения
  последнего перемещения даже при прежнем виртуальном разрешении. Следующий
  опрос применяет привязку с учётом текущих размеров окна.
- `SetDepositSearch` создаёт `MuiDepositSearch` по шаблону `BagsSearch`.
  Оба поля передают ввод в `BagSetSearch`. Функция `SyncSearchText` обновляет
  только отличающийся текст, сохраняя позицию курсора. Для обоих окон
  используются общий запрос `skin.query`, функция `markItem` и обновление
  таймеров. При смене виджетов метки привязываются заново.
  Кнопка вызывает `Bags.BankSort(true)`. При закрытии отложенные шаги сортировки
  отменяются. При каждом опросе `bankControls` проверяет видимость штатных
  `HeaderText`, `Search`, `SortPanel` и `Sorting`, если созданы их замены.
  Для штатного заголовка повторно применяются `Show(false)` и `SetFade(0)`.
  Непрозрачная подложка собственной шапки закрывает и безымянные надписи.
- По уточнениям API
  запрос `avatar.ArrangeContainerItems` ограничен длиной секции минус одна
  ячейка. При свободном месте уплотнение может перенести последний предмет
  в сортируемую часть. Через 2,5 секунды выполняется повторная проверка.
  В игре нужно подтвердить уплотнение уже отсортированной части.
- При смене темы или ячеек, закрытии, выключении и выгрузке `restoreBank`
  возвращает ячейки их родителям до удаления обёрток. Клиент может сам
  перенести часть ячеек в FactoryCache
  до события закрытия. Такие ячейки остаются у клиента. Для сравнения
  родителя и обёртки служат ненулевые `GetInstanceId()` живых виджетов.
  Порядок очистки важен, поскольку
  DestroyWidget
  уничтожает и чужие дочерние виджеты. При неполной структуре остаётся
  штатное окно. Проверьте прокрутку и возврат ячеек после повторного открытия банка в клиенте.

В игре не проверено: принимает ли сток смену `alignX` у `Buttons`, `Tabs` и `Money`;
уходит ли из-под курсора виджет с размером 0; не возвращает ли сток места вкладок при
смене кармана; что показывает замок `Lock`; как выглядят `Overflow` и `Bottom` при полной
сумке; соответствие «TabNN = карман NN − 2».

Поиск: `lowerCp1251` сворачивает регистр в обеих кодировках — строку, которая целиком
верный UTF-8 с кириллицей, как UTF-8 (U+0410–042F и Ё), остальное как cp1251. Поводом была
жалоба из игры 2026-10-10 на различение регистра; в какой именно кодировке клиент отдаёт
имена и ввод, отдельно не снималось.

### Шрифты (Fonts.lua)
`FONT_TARGETS` — реестр `{ getter, baseSize, slot, alignx, color }`. `applyFontSettings()`
для каждого строит `<body alignx fontname fontsize shadow color><r name='SLOT'/></body>` с
`fontsize = round(baseSize × uiFontScale)` и вызывает `widget:SetFormat(ws)`. После `SetFormat`
значение слота сбрасывается, поэтому `E.Config.ApplyAllRefresh()` вызывает шрифты раньше перерисовок.

Регистрация — в `Scripts/Modules/Interface/Interface.lua`, после привязки: имена рамок, имена слотов группы и рейда,
тексты полос, заголовки миникарты и инспекта. Строки клонов, созданных позже (бафы, строки
инспекта), не регистрируются — их шрифт задан форматом.

- `SetTextAttributes` в нашем клиенте не меняет шрифт — только `SetFormat`.
- `TextView:GetWString()` после `SetVal` отдаёт уже подставленный текст (`<rs id=…/>`):
  так подсказка бафа меряет ширину имени.

### Портреты (Portrait.lua)
- **Плоский** — `mission.SetPortraitBackgroundTexture(slot, isSmall, widget, unitId)`.
  Привязка слота к виджету эксклюзивна; при смене юнита — `mission.FreePortrait`, иначе
  «призрак» (белый квадрат). Подписка на `EVENT_MISSION_FREE_PORTRAIT_SLOT`.
- **3D** — `mission.SetCharacterScene(sceneSlot, widget3D, unitId)`. Слоты 0..6 заняты
  стандартными сценами; игрок делит слот 5, цель — слот 6 (открытое стандартное окно затирает
  биндинг). Цель берёт подстройку из пользовательских `portraits3DTune`, затем из
  `PORTRAIT_3D_PRESETS` по ключу `<раса>:<пол>`; игрок — своя пара
  `portraits3DPlayerScale/PosZ` (ползунки в настройках, `/mui 3dsave player`).
- 3D — только человекообразным (`portrait3DEligible`); `unit.GetSex` звать только после
  `object.IsPlayer`.

### Мастер установки (Install.lua)
Шесть страниц (Добро пожаловать / Профиль / Отображение / Раскладка / Списки аур / Готово).
Открывается сам, пока `installCompleted == false` (у существующих установок миграция `[40]`
ставит `true`): `installWizardFirstRun` вызывается из `E.Config:Setup`, когда у бэкенда
AceGUI уже есть хост. Окно — `Frame` AceGUI без уголка размера: название страницы в
заголовке, `N / 6` в нижней строке, внутри группа страницы фиксированной высоты и строка
кнопок (три равные ячейки: «Пропустить», «Назад», «Далее»/«Завершить»). Обе группы
опустошаются и заполняются заново при смене страницы; описание — столбик `Label`, по
строке на строку (`aceAddText`).

Функции `captureClassicLayout` и `captureModernLayout` сохраняют положения рамок
и размер экрана. `applyInstallLayout` масштабирует координаты снимка. Если снимка нет,
`builtInLayout` в `Scripts/Modules/Fixators/Fixators.lua` рассчитывает позиции по текущим размерам виджетов.
Все рамки используют `LOW_ABS`, поэтому расчёт ведётся в реальных пикселях. Для
скрытых инфополос также резервируется место. При применении полной схемы связи
между рамками сохраняются с новыми смещениями. Частичный снимок может перемещать
отдельную рамку независимо от её родителя.

После привязки формы размер экрана ещё может измениться. `recoverFrames` вызывается
при настройке персонажа, событии `EVENT_POS_CONVERTER_CHANGED` и применении схемы.
Сначала восстанавливается родитель, затем зависимые рамки. Восстановление затрагивает
только полностью потерянные рамки. Снимки не перезаписываются. Команды
`/mui dumpclassic` и `/mui dumpmodern` печатают сохранённые координаты в журнал.

### Свои окна на AceGUI (AceWin.lua)
Все панели настроек рисует включённый в репозиторий AceGUI-Allods, поэтому они в одной теме
(`E.Config.profile.aceTheme`, `applyAceTheme` в `Scripts/Config/Options/Dialog.lua`): диалог `/mui`, окно осмотра, обмен
профилями, редактор списков аур, панель «Расстановки» с окошком подвижки, мастер установки.
Тема одевает виджет при создании, так что окно берёт её при открытии.

Образец окна: `local AceGUI, be = aceToolkit()`, `AceGUI:Create( "Frame" )`, размеры и
раскладка, `be:Open( f )` — **до** добавления детей (ребёнок материализуется в `AddChild`, у
нематериализованного родителя он пуст), затем `f:SetPosition`, дети, `f:DoLayout()`.
Закрытие — `AceGUI:Release( f )`; крестик и Esc приходят в `OnClose`. Позиция `Frame` — в
виртуальных единицах (`aceScreenSize`, `realToVirtualSize`), рамки HUD — в реальных пикселях.

`Scripts/Shared/AceWin.lua` даёт общее: `aceWrapText` / `aceAddText` (у `Label` одна строка с многоточием, а
мерить текст клиент не умеет — длинный текст режется на строки по оценке 8 px на знак),
`aceAddButton`, `aceAddSpacer` и слои `ACE_WIN_LEVEL` / `ACE_WIN_LEVEL_ABOVE` для
`Frame:SetTopLevel`: окно, которое открывается поверх диалога настроек, должно быть
top-level, иначе окажется под его контейнером прокрутки; окно, открываемое из такого окна, —
слоем выше. `Frame:EnableResize( false )` снимает уголок у окна с содержимым одного размера.
Виджет не из набора AceGUI в такое окно не кладётся.

### Полосы аур (AuraBars.lua, AuraListEditor.lua)
- Держатели `PlayerAuraBars` / `TargetAuraBars` — перетаскиваемые панели (DnD + Fixators.lua).
- Полосы — клоны шаблона `AuraBar` (иконка, заливка, имя, время); заливку анимирует
  движок, покадровый `_tickStack` обновляет текст по сохранённому времени окончания.
- События бафов из `Scripts/Core/UnitEvents.lua` помечают общий снимок по `ObjectId`. Срезы игрока и цели
  объединяют изменения до следующего `tickMs` и перечитывают список примерно раз в две
  секунды для восстановления после пропущенного события. При выборе себя целью обе
  панели используют один снимок с независимыми фильтрами.
- Ключи `auraBar<Side><Suffix>`; списки — таблицы строк или записей
  `{ name, color, mineOnly }`. `_parseListAndColors` за один проход даёт членство и палитру.
- Фильтр: режим → длительность → белый список (обязателен; `mineOnly` — только для цели) или
  чёрный → сортировка по приоритету и методу.
- Редактор — окно AceGUI (`Frame`, раскладка `HeaderBody`): сверху поле ввода с `+`, под
  ним `ScrollFrame` со строками (`SimpleGroup` с раскладкой `Flow`: кнопки `^` `v`,
  `ColorPicker` с названием, галочка, «Сброс цвета», `X`). Добавление и удаление
  пересобирают список целиком — контейнер прокрутки меряет высоту элемента один раз, при
  вставке; перестановка и цвет меняют строки на месте. Окно поверх диалога настроек и
  мастера установки (`SetTopLevel( ACE_WIN_LEVEL_ABOVE )`), Esc и крестик — через `OnClose`.

### Флаг войны (PvpFlag.lua)
- Данные — `unit.GetPvPFlagInfo(id)` и `EVENT_UNIT_PVP_FLAG_CHANGED`; `FLAG_STATE` — один
  источник цвета, CSS-класса и строк.
- Виджет `StatusSquare` → `StatusSquareInner` → `StatusSquareFill`; место под квадрат у
  имени резервирует `applyPortraitLayout`.
- **Клик**: дочерняя реакция квадрата не срабатывает — родитель `PlayerGroup` перехватывает
  клик. Переключение живёт в `OnReactionMuiUnitLmb`: `pvpFlagConsumeClick()` по
  hover-состоянию квадрата.
- Заливка временного флага — движковая анимация; знаменатель — пиковый остаток (исходной
  длительности клиент не отдаёт).

### Инфополосы (DataBars.lua)
Опыт (`avatar.GetExperience`), репутация (`avatar.GetReputationsList`, последняя
изменившаяся фракция), искра (`soulProgressLib.*`) — перерисовка по своим событиям плюс
страховочный проход раз в две секунды. Геометрия читается при привязке; `rebindDataBars()`
перестраивает полосы без перезагрузки из `E.Config.ApplyAllRefresh()`. Привязка и первая отрисовка —
`E.DataBars:Setup` (время аватара).

## Локализация

- Храните `Scripts/Locales/rus.lua` и `eng.lua` в UTF-8 в виде таблиц
  `Locales.<язык> = { KEY = "…" }`. При сборке основного архива CI преобразует
  только `rus.lua` в Windows-1251. Непредставимый символ прервёт сборку.
- `Scripts/Locales.lua` при первом обращении к `L.KEY` регистрирует таблицы в AceLocale. Английский используется
  по умолчанию, затем применяются значения локали клиента. Отсутствие ключа обозначается `?KEY?`.
- Для новой строки задайте один и тот же ключ в обеих локалях. В коде используйте
  `L.MY_KEY`. Строки чата и журнала в самом коде пишите в ASCII. В русской локали
  используйте `->` вместо `→`.
- Новый язык: `Scripts/Locales/<lang>.lua` под код `common.GetLocalization()`, строка в
  `<ScriptFileRefs>` после `eng.lua`.

## Расширение функциональности

### Кнопка в меню ПКМ
Кнопки меню — клоны шаблона `MenuBtn` (`bindMenuButtons`), все шлют реакцию
`mui_menu_btn`, её разбирает `OnReactionMuiMenuBtn` по имени клона.
1. `Scripts/Modules/UnitMenu/UnitMenu.lua`: запись `{ action = "Mark", label = L.MENU_MARK }` в `MENU_BUTTON_LIST`
   (клон — `PartyMenuBtnMark`), `"Mark"` в `PARTY_MENU_REGULAR`, условие в `vis`,
   обработчик и строка в `MENU_BTN_DISPATCH`.
2. Ключ `MENU_MARK` в обеих локалях.

### Новое поле настроек
1. Опишите поле с `defaultValue` в строке редактора или в таблице скрытых параметров.
2. Если требуется миграция, увеличьте `CURRENT_SETTINGS_VERSION` в `Scripts/Core/State.lua`
   и добавьте шаг в `Scripts/Config/Migrations.lua`.
3. Обновите [реестр миграций](SETTINGS_MIGRATIONS.md).
4. Добавьте тест в `tests/integration/profiles.lua`.

Новый переключатель, меняющий вид существующих профилей, — **выключен** по умолчанию
(`[63]`, `[70]`, `[72]`).

### Удаление параметра
1. Миграция удаляет ключ из профиля.
2. Ключ удаляется и из `E.Config.schema.defaults`, иначе AceDB вернёт его обратно (`[67]`).
3. Удалить строку `E.Config.schema.rows`, ключи локалей, запись в `ALPHA_PERCENT_KEYS`.
4. Сохраните существующие шаги миграции для воспроизводимости преобразований.
5. Проверьте, что `loadSettings()` удаляет ключ из старого профиля и что ключ отсутствует в умолчаниях.

### Добавление параметра в интерфейс
1. Поле и миграция — как выше.
2. Строка в `E.Config.schema.rows`:
   `{ kind="toggle", category="unitframes", tab="general", key="myNewField", label="CFG_MY_NEW_FIELD" }`.
   Виды: `toggle` / `stepper` (`min`/`max`/`step`) / `dropdown` (`options`) / `color` (ключ в
   `E.Config.profile.colors`) / `input` / `listbtn` / `action` / `label`. Доля 0..1 — проценты:
   `min=0, max=100` и ключ в `ALPHA_PERCENT_KEYS`.
3. Метка в обеих локалях; если применяется только после перезагрузки — так и написать.
4. Укажите зависимости в `Scripts/Config/Options/Schema.lua` через `dependencies` или правило `effects`.
   Проверьте применение в модуле и полное обновление при смене профиля.
5. Регрессионный тест проверяет, что каждый параметр используется в реализации.

### Новая группа виджетов
1. Папка `Widgets/MyFeature/` с корневым XDB; ссылки на текстуры — `../../Textures/…`, на
   общие шаблоны — `../Common/…`.
2. В `MainForm.(WidgetForm).xdb` — `<Item href="MyFeature/MyForm.(WidgetPanel).xdb" />`
   (пути — от `Widgets/`).
3. Добавьте файлы модуля в `<ScriptFileRefs>` перед `Scripts/Init.lua` и в карту этого руководства.
4. Включите модуль в `E.moduleOrder`, синхронизируйте загрузчик тестов.
   В `Bind` сохраните виджеты на экземпляре, в `Register` подключите события,
   в `Shutdown` освободите ресурсы, которые не покрывает `Release`.

## Тестирование и производительность

[Результаты перехода на LibAce 2.2.0 и проверки в клиенте](REVIEW-LIBACE-2.2.0.md)

- `scripts/check.sh` — разбор всех Lua-файлов LuaJIT.
- `scripts/lint.sh` — статический анализ.
- `scripts/test.sh` проверяет архитектуру, запускает наборы из `tests/unit/` и `tests/integration/` через общий `tests/harness.lua`, затем проверяет бюджеты через `tests/perf/run.sh`.

Регрессионный набор подменяет клиентский API и виджеты, загружает локальные копии Ace
и oUF и воспроизводит очередь отложенных вызовов. `PUMP(ms)` моделирует кадр, а
`FIRE(ev)` доставляет событие. Блок `guards: texts and docs` сверяет справку и таблицы
команд с диспетчером, список тегов с oUF, реестр миграций с кодом и карту модулей
с дескриптором. Этот блок также проверяет существование путей и относительных ссылок.

**Проверка регрессии.** Убедитесь, что тест воспроизводит сбой при временном исключении
исправления. При подмене клиентского API тест проверяет наблюдаемый порядок, аргументы
или количество вызовов. Поведение самого клиента проверяется в игре.

**Проверки производительности.** Сценарии `tests/perf` загружают дополнение в
порядке манифеста. Тестовая среда моделирует видимость и размещение виджетов
и предоставляет сценарные реализации клиентских функций из
`tests/perf/api-functions.txt`. Четырнадцать сценариев охватывают простой, бой,
рейд из 24 участников, смену цели, интенсивное обновление состава, сворачивание
клиента, накопление событий, скрытые ауры, индикаторы здоровья, открытие сумки,
полосы аур с таймерами, рейд с индикаторами дистанции и тестовый рейд из 24 участников.
Проверяются число вызовов API, число операций с виджетами, число событий и пиковая
нагрузка кадра и окна обработки событий. В каждом сценарии отдельный счётчик
`recoveries` ограничивает число отложенных вызовов восстановления CallbackHandler.
Эти вызовы не входят в счётчик API. Исходные 14 сценариев сохраняют 84 ограничения.

В отдельном процессе `luajit tests/perf/test_hot_paths.lua --combat` проверяет
ещё 18 пределов для S14–S16. В мире из 60 NPC действуют фильтр боя и лимит
в десять враждебных NPC. После 31 события входа в бой, 30 изменений отношения
или 31 события выхода должен произойти один вызов `avatar.GetUnitList()` за пакет.
Окно измерения включает кадр и выполнение отложенных вызовов.

При лимите по типу `Nameplates/Controller.lua` планирует сверку через `Delay(1, …)`.
Пока запрос ожидает, новые события боя, отношений и состава используют его же.
Список кандидатов читается при выполнении. Смена зоны сбрасывает запрос,
а полная сверка при настройке профиля, смене цели или секундном обновлении
поглощает его. При повторном появлении цели с прерванным заклинанием сверка
выполняется сразу для восстановления полосы. Без лимитов по типу сохранено
немедленное обновление отдельной плашки. При выгрузке `Release` отменяет задержки.

Превышение установленного бюджета
прерывает тест. Новые сценарии добавляются в конец, чтобы сохранить фазу модельных
часов в существующих сценариях. Параметр окружения `PERF_VERBOSE=1` включает
статистику по путям относительно `Scripts/`. Одноимённые файлы учитываются отдельно.

До замеров в отдельных процессах проверяются обработка нескольких событий здоровья
и аур для одного объекта в трёх ролях (`--unit-auras`), а также состав группы и смена
фильтров аур (`--roster`). Для проверки очереди без периодической сверки выполните
`luajit tests/perf/test_hot_paths.lua --unit-auras`.

### Сравнение производительности

Проверки `scripts/test.sh` выполняются без Qt.

[Сравнение с 3.22.1 по бюджетам и профилям AAS](performance-3.23.md)

Для сравнения из корня проекта нужны Python 3 и установленная Allods Addon Studio.
Передайте путь к программе через `--editor`. Без этого параметра скрипт ищет
исполняемый файл по переменной `AOUIEDITOR`, затем по имени `aas` в `PATH`.
Версия определяется локально через `--version`. Если нужны файлы SampleCommon,
укажите путь через `--common` или `SAMPLE_COMMON`.

Версии двух исходных миров и сценария боя закреплены в `tests/perf/fixtures/`. Параметр `--resources`
позволяет выбрать другой каталог миров. Скрипт сохраняет исходные и производные
миры в подкаталоге `inputs/` каталога результатов и записывает их контрольные суммы
в поле `input_sha256` отчётов.

```bash
work=$(mktemp -d)
git archive v3.22.1 src/ModernUI | tar -x -C "$work"
python3 tests/perf/aouieditor.py --editor "$(command -v aas)" --baseline "$work/src/ModernUI" \
  --out "$work/profiles" --jobs 6
```

Скрипт копирует аддон во временный каталог, включает нужные настройки через
1,5 секунды и проверяет запуск сценария. В сценарии боя 23 участника из
`world_raid.json` вместе с аватаром образуют четыре подгруппы по шесть.
Фильтр `--scenes raid details preview` оставляет бой с боссом, тот же бой
с расширенными индикаторами и тестовый рейд вне боя.

Для каждой версии сохраняются профиль функций и пять замеров времени без
отладочного перехвата. Версии запускаются поочерёдно. В `summary.json` указаны
медианы суммарного времени за 2000 кадров отдельно для кадрового обработчика,
событий и отложенных вызовов. Первое создание тестовых рамок входит в отложенные
вызовы. Загрузка скриптов считается отдельно в исходных профилях. Сравнивайте
результаты одной сборки эмулятора. Для оценки FPS нужен игровой клиент.

Список функций взят из Allods Lua API, коммит `0677072`.
При смене версии API скачайте индекс из проверенного коммита `allods-lua-api`, обновите список
и укажите здесь SHA коммита. Передайте путь к скачанному индексу в `api_index`.

```bash
LC_ALL=C sed -nE 's/^([a-z][A-Za-z0-9]*\.[A-Z][A-Za-z0-9]*)\(.*/\1/p' "$api_index" |
  LC_ALL=C sort -u > tests/perf/api-functions.txt
```

**`/mui perf`** (`Scripts/Diagnostics/Perf.lua`) задаёт тот же вопрос в игре: кольцо 64 секундных корзин,
при `EVENT_ADDON_REDUCE_PERFOMANCE` последние 15 с пишутся в `mods.txt` (не чаще раза в
10 с), `/mui perf dump` — 30 с. Поле `aura` показывает число чтений снимков и
перерисовок панелей за секунду. Правила точек счёта: в кадре — ни аллокаций, ни движковых
вызовов, ни лога; точка счёта — `local b = muiPerfB if b then b.x = b.x + 1 end`, так что
`/mui perf off` превращает каждую в одну проверку на nil; сырые счётчики событий движка
(`/mui perf on`) — отдельные обработчики, только пока включено.

### Приёмы оптимизации
Эффект оптимизации оценивается по результатам одного сценария `tests/perf` до и после изменения.

1. **Пропуск виджетного вызова по кэшу состояния.** Не звать `Get`/`SetPlacementPlain`
   каждый кадр ради «изменилось ли» — помнить последнее значение и пропускать.
2. **Кэшировать вход, а не выход.** `lastSecs`, `lastStackCount` сравниваются до
   `tostring` / форматирования, а не после.
3. **Переиспользовать корзины** (`slotList._entries` и т.п.), чистить на месте.
4. **Один проход разбора** (`_parseListAndColors`).
5. **Мемо по ResourceId на всю сессию:** ResourceId индексируется по значению —
   `_dispNameByBuffId` (слабые ключи) живёт между тиками. WString и ValuedText так не
   индексируются.
6. **Desc — при привязке, до первого клона**: клон наследует имя шаблона, и поздний
   `GetChildChecked` может вернуть клон с чужим placement.
7. **Запись «виджет → обработчик» убирать перед `DestroyWidget`**: движок может выдать тот
   же хэндл следующему виджету, и клик уйдёт в обработчик уничтоженного.
8. **Событие обновляет то, что от него зависит:** здоровье — только HP-часть, мана —
   полоса цели или ресурс язычника и его подпись, невидимый баф — ничего. Полная перерисовка — на смену юнита, смерть,
   уровень, ростер.
9. **Одно событие — одна роль** (иначе k²: ToT = игрок удваивал обе перерисовки).
10. **Коалесценция по окну кадра, сброс вне `OnFrame`** (у обработчика кадра лимит 5 мс).
11. **Не больше одного периодического среза за кадр** (`PERIODIC`).
12. **Кэш «показан/скрыт» — только если все `Show` идут через него.** Искать по всем
    псевдонимам (`local s = wtRaidSlot[n]; s:Show(false)`) и закреплять тестом «спрятали
    снаружи → показали снова». Группы игрока и цели так не кэшируются.
13. **Одна проверка существования** на вызов: после `object.IsExist(id)` — `hpInfoLive` /
    `isDeadLive` без повторной проверки.
14. **Список бафов — одним вызовом:** `object.GetBuffsInfo(ids, true)` на юнит вместо
    `GetBuffInfo` на каждый баф (`Scripts/Shared/Auras.lua`, v3.12).

## Статический анализ и исключения

`scripts/lint.sh` запускает luacheck, Lua Language Server, проверки правил Lua,
директив и отступов. Локальная копия инструментов находится в `tools/allods-lua/`,
её ревизия указана в `tools/allods-lua/VENDOR.txt`, целостность проверяется по
`MANIFEST.sha256`. Обновления инструментов вносятся в `allods-lua-guidelines`
и переносятся предусмотренным там сценарием синхронизации.

Область анализа задаёт `.allods-lint`. Для тестов предусмотрен отдельный профиль.
Глобальные имена, объявленные через `Global()` или определение функции верхнего
уровня, обнаруживаются автоматически. Псевдонимы функций перечислены в
`.luacheckrc`. Для директивы подавления предупреждения необходима запись
в реестре исключений. Неиспользуемые директивы также выявляются проверкой.
[Реестр исключений](lua-exceptions.md)

Код завершения 0 означает успешную проверку, 1 — обнаруженные нарушения, 2 — ошибку
конфигурации или локальной копии инструментов, 127 — отсутствие инструмента.
Проверки можно подключить к Git через `ln -s ../../scripts/check.sh .git/hooks/pre-commit`
и `ln -s ../../scripts/lint.sh .git/hooks/pre-push`.

## Релизы и CI

[GitHub Actions](../.github/workflows/ci.yml) проверяет синтаксис, запускает
статический анализ и регрессионные тесты при обновлении `main` и по тегам `vX.Y.Z`.
Для тега [сценарий упаковки](../scripts/package.py) готовит два ZIP с папкой
`ModernUI` и извлекает описание выпуска из раздела `## vX.Y.Z` в [истории версий](../CHANGELOG.md).
После успешных проверок GitHub Actions публикует оба архива и описание.
[Имена архивов и кодировки](USER_GUIDE.md#ручная-установка) зависят от версии.

## Логи и отладка

Проверьте журнал клиента `mods.txt`. [Команды диагностики](USER_GUIDE.md#команды)
также доступны через `/mui help`.

## Функции вне основного пути выполнения

- `OnGroupChanged` (`Scripts/Modules/Group/Group.lua`) — после перехода на `OnRosterChanged` не вызывается;
  `OnRaidChanged` (`Scripts/Modules/Group/Raid.lua`) вызывает только регрессионный тест;
- `deepFillDefaults` (`Scripts/Shared/Formatting.lua`) — значения по умолчанию подставляет AceDB.

## Ссылки

- **API Аллодов** — справочник и поисковый индекс.
  Расхождения с клиентом — api-errata.
- **Стандартные деревья виджетов** — [stock-widget-trees](stock-widget-trees.md).
- **Референсные аддоны** (исходники вне репо): Universe (паттерны PlayerInfoCache,
  AboveHead и профили), ElvUI.

## Проверка LibAce-Allods

Команда `python3 scripts/check_libace.py` сверяет порядок загрузки библиотеки и суммы SHA-256 исходников и виджетов с `libace.lock.json`.
После обновления проверьте импорт длинного профиля и расстановку панелей.
