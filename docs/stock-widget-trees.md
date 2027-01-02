# Стоковые деревья виджетов (живой клиент)

Снято с боевого клиента, чтобы больше не гонять дампы по кругу. Источник —
`/mui dumpplates` (`diagDumpPlates` в `Scripts/Init.lua`), лог `mods.txt`.

- **Дата снятия:** 2026-07-25, 23:33 (сессия с ветки `fix/stock-plates-unchecked`, `dev 2f9d78d8`)
- **Версия клиента на момент снятия:** 17.0.00 с обновлением astral/ship/device HOTFIX.
  Актуальная редакция справочника описывает клиент 18.0.
  Allods Lua API
- **Как повторить:** `/mui dumpplates` в игре → журнал клиента `mods.txt`.
  Команда сама поднимает выгруженный `Plates`, дампит через 2 с и возвращает состояние
  через `applyStockPlates()`.

## Plates — что важно знать

- У `mainForm` аддона **ровно пять прямых детей**: `Avatar`, `Target`, `TargetsTarget`,
  `Mount`, `Party`. Это и есть все стоковые юнит-панели.
- **Виджета `Pet` не существует** — ни прямым ребёнком, ни рекурсивно. Стоковая полоса
  пета живёт внутри фрейма игрока: **`Avatar → PetBar`**. У каждого `Party → Member0N`
  тоже есть свой `PetBar`.
- Поэтому `PLATES_CHILDREN` хранит **пути** через слэш и резолвится `platesChild()`:
  `useStockPet = { "Avatar/PetBar" }`. Тогл виден только при включённом `useStockPlayer` —
  скрытый `Avatar` скрывает и свой `PetBar`.
- `Plates` также рисует нейм-плейты над мобами, поэтому выгружать его целиком можно
  только когда все `useStock*` выключены (это и делает `applyStockPlates`). Индикаторы
  здоровья ModernUI (`Scripts/Modules/Nameplates/Scene.lua`) рисуются своими, независимо от `Plates`.
- Другие команды для разведки стоковых деревьев: `/mui dumpovertip` (перепись
  `ContextOvertip` и карты), `/mui dumpopts [текст]` (дерево игровых опций),
  `/mui partydiag` (кэш лидера и слоты группы), `/mui env` (что клиент загружает в аддон).
- Чужие деревья читать ТОЛЬКО `GetChildUnchecked`: у `GetChildChecked` второй аргумент —
  `recursive`, а не `mustExist`, и на промахе движок пишет ошибку со стеком + инкрементит
  `ErrorStatistics::errorCounter` (100 → авто-отключение аддона).

### Карта настроек → путь

| Настройка        | Путь в Plates    |
|------------------|------------------|
| `useStockPlayer` | `Avatar`         |
| `useStockTarget` | `Target`         |
| `useStockToT`    | `TargetsTarget`  |
| `useStockMount`  | `Mount`          |
| `useStockParty`  | `Party`          |
| `useStockPet`    | `Avatar/PetBar`  |

### Дерево (depth ≤ 3, `vis=` — состояние на момент снятия)

Флаги `vis` сняты при выключенных стоковых фреймах (наш UI активен), поэтому верхние
узлы `vis=false` — это результат работы `enforceStockPlates`, а не свойство клиента.

```
Plates (mainForm, vis=true visEx=true)
  Avatar vis=false
    Bars vis=true
      Health vis=true
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
      Mana vis=false
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
      Rage vis=true
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
    LabelFrame vis=true
      Label vis=true
      ClassIcon vis=true
    Frame vis=true
      Portrait vis=true
        Image vis=true
        Combat vis=false
        Label vis=false
        Splash vis=false
      FrameFront vis=true
      UnitQuality vis=true
    Level vis=true
      Avatar vis=false
        Label vis=true
        Flare vis=false
      Soul vis=true
        Label vis=true
        Flare vis=false
      Button vis=true
    Crown vis=false
    Absorb vis=false
      Gauge vis=true
      Slice vis=false
        Splash vis=false
      Growth vis=true
        Splash vis=false
        Flare vis=false
      Text vis=true
    HaloExpBar vis=false
      Gauge vis=true
        Flare vis=false
      Level vis=false
    PvPFlag vis=true
      Button vis=true
      Blink vis=false
      Left vis=true
        Gauge vis=false
      Right vis=true
        Gauge vis=false
    HaloSign vis=true
      Flare vis=false
  Target vis=false
    Bars vis=true
      Health vis=false
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
      Mana vis=false
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
    LabelFrame vis=true
      Label vis=false
      ClassIcon vis=false
    Castbar vis=false
      Gauge vis=true
        Highlight vis=true
      Label vis=true
      Icon vis=true
    Frame vis=false
      Portrait vis=false
        Image vis=true
        Combat vis=false
        Label vis=false
        Splash vis=false
      FrameFront vis=true
      UnitQuality vis=true
    Level vis=false
      Avatar vis=true
        Label vis=true
        Flare vis=false
      Soul vis=true
        Label vis=true
        Flare vis=false
      Button vis=true
    Crown vis=false
    Absorb vis=false
      Gauge vis=true
      Slice vis=false
        Splash vis=false
      Growth vis=true
        Splash vis=false
        Flare vis=false
      Text vis=true
    PvPFlag vis=false
      Blink vis=false
    HaloSign vis=false
      Flare vis=false
  TargetsTarget vis=false
    Button vis=false
    Bars vis=true
      Health vis=false
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
    LabelFrame vis=true
      Label vis=false
      ClassIcon vis=false
    Absorb vis=false
      Gauge vis=true
      Slice vis=false
        Splash vis=false
      Growth vis=true
        Splash vis=false
        Flare vis=false
    Frame vis=false
      Portrait vis=false
        Image vis=true
        Combat vis=false
        Label vis=false
        Splash vis=false
      FrameFront vis=true
      UnitQuality vis=true
    PetBar vis=false
      Gauge vis=true
      Slice vis=false
        Splash vis=false
      Growth vis=true
        Splash vis=false
        Flare vis=false
    Level vis=false
      Label vis=true
      Flare vis=false
    PvPFlag vis=false
      Blink vis=false
    Crown vis=false
    HaloSign vis=false
      Flare vis=false
  Mount vis=false
    Bar vis=true
      Health vis=false
        Slice vis=false
        Gauge vis=true
        AntiHeal vis=false
        Growth vis=true
        Text vis=true
        Glare vis=true
        Invulnerable vis=false
    Hungry vis=true
    Frame vis=true
  Party vis=false
    Member01 vis=false
      Button vis=true
      Offline vis=true
        Button vis=true
        Status vis=true
        Label vis=true
        Level vis=true
      Bars vis=true
        Health vis=false
      LabelFrame vis=true
        Label vis=false
        ClassIcon vis=false
      Absorb vis=false
        Gauge vis=true
        Slice vis=false
        Growth vis=true
      Frame vis=false
        Portrait vis=false
        FrameFront vis=true
        UnitQuality vis=true
      PetBar vis=false
TRUNCATED at 200 lines (depth<=3)
```

Дамп обрывается на `Party → Member01 → PetBar`: у `diagDumpPlates` стоит потолок в
200 строк (Plates владеет ещё и нейм-плейтами всех видимых мобов). `Member02..06`
повторяют структуру `Member01`.

## Другие стоковые деревья

Те же диагностики есть и для соседних аддонов, дампы в `mods.txt`:

- `/mui dumpsoul`  — дерево `SoulTalents` (окно души/искры).
- `/mui dumpstock` — `ContextActionbar` (слоты экшн-бара свёрнуты) + состояния
  managed-аддонов + `SoulTalents`.
- `/mui dumpvis`   — все видимые top-level виджеты чужих аддонов с их placement
  (`dumpVisibleAddonWidgets` в `Install.lua`) — для охоты за «что это за полоска в углу».

Если снимете их — складывайте сюда же, рядом с деревом Plates.

## ContextBag и ContextDepositeBox — сумка и банк

Снято `/mui bagprobe tree` 2026-10-08 (`dev 0cf06b11`), клиент тот же. Строки слотов
свёрнуты; дамп сумки обрезан на 150 узлах, поэтому вкладки после `Tab03` не видны.

- Окно сумки — **`ContextBag → Bag`**, окно банка — **`ContextDepositeBox → MainPanel`**.
  Сами формы аддонов видимы всегда; открытость окна — это `IsVisible()` этих двух детей.
- Сетка сумки: `Area → SlotLine01…SlotLine14`, в каждой `Item01…Item06` — 84 слота одной
  вкладки. Строки сверх размера сумки скрыты, их слоты остаются `vis=true`.
- Банк — прокручиваемый контейнер (`DepositeBoxContainer` с `__ScrollBar`).

```text
ContextBag
  Bag                      <- окно сумки
    BagFrame / Lighting
    Header / Label
    Area
      SlotLine01..14       по Item01..Item06
      Locked               шесть Lock
    Bottom / Plus
    Overflow               OverflowHead (ButtonScrollLeft, ButtonScrollRight), OverflowLine01..02
    Buttons                Lock, Sort, DropDown
    Money                  gold, silver, copper
    Tabs                   Tab04 (Shield), Tab03, ... (обрезано)
ContextDepositeBox
  MainPanel                <- окно банка
    DepositeBoxContainer   __Border / __Content, __ScrollBar (__IncButton, __DecButton, __Slider)
    HeaderText
    Sorting                Content (Ascending, Descending, Separator, Compact), Cross
    GoldenCorner / CornerCross
    ButtonClose
```

### Проверка депозита в клиенте 18.0

В ресурсах 18.0.00.30 Allods Addon Studio 0.50.2 показывает внутри
`MainPanel` контейнер `DepositeBoxContainer → __Border → __Content →
DepositeBoxContentInner`, а также `Search`, `SortPanel` и `ButtonClose`.
На общей панели есть `SlotsPlate01` с ячейками `Slot01`…`Slot12`. В статическом
дереве `GetElementCount()` возвращает 0, а правый отступ `__Border` равен 21
даже без `__ScrollBar`. Штатный заголовок находится в `MainPanel → HeaderText`.
В ресурсах форма размещается по центру горизонтали с отступом 250 снизу.
В игровом клиенте форма растянута на экран. Перемещается `MainPanel` с `alignX=2`, `alignY=1`
и `sizingY=2`. Внутри `Container → __Border → __Content` видны 12 элементов
`Plate01`…`Plate12`. Исходная высота окна равна 93 + 384 + 60 = 537.
При изменении ширины в QA15i менялось только заданное значение `sizeY`
панели, фактическая высота оставалась прежней.

В QA15j при таком режиме высота штатного контейнера равна высоте видимой
части сетки. Верхний отступ равен 56 при наличии поиска, нижний равен 8.
Список и его панели остаются у клиента. Во время оформления
видимые ячейки находятся в `MuiBankCanvas → MuiDepositPlateN`. При переполнении
эта сетка становится первым элементом `MuiDepositScroll` выбранной темы.
Выполните `/mui bagprobe bank tree` в начале и конце прокрутки. Строка
`banktree ModernUI` показывает фактический размер окна, число ячеек
и столбцов, границы сетки и видимой области относительно окна, текущее
и максимальное смещение. Строка `elements` относится к скрытому штатному списку.
При выключенном оформлении проверьте возврат ячеек в исходные панели.

## Minimap — стоковая миникарта

Снято `/mui mapprobe tree` 2026-10-11 (`dev 127564f7`), экран 3840×2160 (прямоугольники в
логе — в пикселях экрана, размещения — в единицах интерфейса, здесь 1 : 2). Метки карты
(`Markers`, 46 штук) и подписи (`Texts`) свёрнуты.

- Форма растянута на весь экран; в ней **две карты сразу**: `Circle` (показана) и `Square`
  (скрыта). У каждой свои `Map → MapEngine`, `Controls` и `Clock`. Стоковый скрипт наполняет
  только показанную: у скрытой `Square` метки и подписи выключены, `MapEngine` стоит в нуле.
- `Square` — 300×300, с ручками размера (`Resize`, `ResizeLeft`) и ползунком прозрачности
  (`OpacitySlider`); её `Map` растянута по панели с отступом 12.
- Кнопка смены режима `BtnMode` у `Circle` скрыта, у `Square` — видима.
- `Title` (шапка: зона, кнопка `BtnMinimap`, плашка канала) — отдельный ребёнок формы, не
  часть ни одной из карт.
- `MapEngine` двигается под персонажем (`pos` дробный, меняется), `MarkAvatar` держится в
  центре `Map`; `Map` обрезает то, что выходит за её прямоугольник.
- Метки, которых сейчас нет на карте (`MarkSos`, `MarkSpouse`, `MarkMutation`,
  `MarkProceduralObjective`), лежат детьми формы в точке −2000, −2000.
- Наш виджет встаёт ребёнком формы (`/mui mapprobe attach .`): `AddChild` прошёл, виджет
  виден.
- Круг — это **маска текстуры виджета `Circle/Map`** (второй прогон, `dev 11ba558`): `Map`,
  растянутая до 240×160, показывает овал. Маска режет текстуру виджета и всех его детей;
  вызова, меняющего маску, в API нет. Слои: фон-текстура есть у `Map`, `Canvas`, `Title`;
  у `Circle`, `Controls`, кнопок слоёв нет (кнопки рисуются вариантами). Очистка фона `Map`
  на глаз ничего не меняет.
- `BtnMode` круглой карты, показанная руками (`show`), на экране не появилась.
- Размещение, заданное `Circle/Map`, держится (5 минут, `status`).
- **Движок карты переносится** (третий прогон, `dev 910004f`): `MapEngine`, отданный через
  `AddChild` нашей панели с обрезкой (ребёнок `Circle`), выходит из-под маски; стоковый
  скрипт продолжает его двигать (`pos` меняется), ошибок в логе нет. На этом стоит
  `Scripts/Modules/Minimap/MinimapStock.lua`.
- Клик по нашей кнопке, ребёнку стокового `Circle`, доходит до аддона.

```text
Minimap                      форма, на весь экран, prio 4700
  Title                      125.5x77, справа сверху
    ChannelPlate             скрыта: TextLine, Button, Indicator
    Location                 278x28 — название зоны
    Timer                    скрыт
    MainMazeIcon             скрыт
    BtnMinimap               177x28
    BtnChannel               скрыта
  Circle                     176x176, справа сверху          <- круглая карта
    Map                      162x162
      MapEngine              385x296, едет под персонажем
        Canvas
        Texts                MapLabel, Text01..04, DirectionText01..03
        Markers              MarkMapMark, MarkQuestObjective, MarkQuestReturn, MarkObject,
                             MarkTrack, MarkAvatar (prio 2000) — в каждой StarFlicker
        MinimapCirclePanel::<зона>   панели зон (Eden::1..10 — кнопки 10x10)
    Controls                 176x176
      BtnZoomIn, BtnZoomOut, BtnPin, BtnDetectors, BtnShowMap — 25x25
      BtnMode                скрыта
    Clock / Timer            60x20, снизу по центру
  Square                     300x300, скрыта                 <- квадратная карта
    Map                      растянута, отступ 12
      MapEngine              1154x886: Canvas, Texts (MapLabel), Markers
    Controls                 BtnShowMap, Resize, ResizeLeft, BtnZoomIn, BtnZoomOut, BtnPin,
                             BtnMode, BtnDetectors, OpacitySlider (__Button)
    Clock / Timer
  DropDownButton             скрыта: Indicator, Label
  Dropdown                   скрыт: Container (__Border / __Content)
  MarkProceduralObjective, MarkMutation, MarkSpouse, MarkSos   запас меток вне экрана
```

## Классовые индикаторы в ресурсах 18.0.00.30

Пути ниже получены в AAS 0.51.0 с ресурсами клиента. Для подтверждения в игре нужны
активные способности, питомец и события смены специализации. Первый компонент пути
обозначает имя аддона для `common.GetAddonMainForm`. Остальные компоненты читаются
через `GetChildUnchecked`.

| Родитель | Пассивные индикаторы |
|---|---|
| `Plates/Avatar` | `BardDissonance`, `Bars/Mana`, `Bars/WarlockRage`, `NecromancerPool`, `PriestVars`, `PsionicStress`, `StalkerMateriel` |
| `ClassAddonWarrior/MainPanel` | `Advantage`, `DamagePool` со щитом `Mask/Shield` |
| `ClassAddonMage/MainPanel` | `Fire`, `Ice`, `Lightning` |
| `ClassAddonEngineer/MainPanel` | `Arrow`, `OverheatingCounter`, `IndicatorFlame`, `IndicatorIce` |
| `ClassAddonPaladin/PaladinPanel` | `Back`, `LightCanons`, `PurityCanons`, `Barriers` |
| `ClassAddonPsionic/MainPanel/PsiPanel` | `Contact` |
| `StalkerCartridgeBelt2/MainPanel` | `BattleWounds` |

`Modules/Stock/ClassPanels.lua` скрывает найденные индикаторы с доступными данными.
Для общего `PriestVars` нужны оба ресурса. У воина щит находится внутри `DamagePool`.
У храмовника подложка `Back` находится рядом с канонами и барьерами. Пока ModernUI
получает хотя бы один ресурс соответствующего класса, он скрывает у воина `DamagePool`,
а у храмовника `Back` и `Barriers`. Так пустые увечья или истечение последнего барьера
не возвращают часть штатного оформления. Родительские панели остаются у игры.

Видимость проверяется при повторном показе,
после загрузки формы и раз в секунду. При освобождении виджета снимается подписка
`SetOnShowNotification`. ModernUI возвращает видимость только тем виджетам, которые
скрыл сам. Размещение штатных панелей остаётся в ведении клиента и ModernActionBars.

Перед скрытием проверяются видимость и доступность по всей цепочке родителей
через `IsVisibleEx` и `IsEnabledEx`, а также собственный `GetFade` индикатора.
Подписка на повторный показ сама по себе не даёт оснований включить виджет.
Если у `IndicatorFlame`, `IndicatorIce` или `Contact` нет именованных детей, ModernUI временно
задаёт им `SetFade(0)` и прозрачность для ввода. Так игра может менять их видимость
во время нагрева, охлаждения и исчезновения контакта. При возврате ModernUI восстанавливает
свои изменения прозрачности, сохраняя актуальное состояние `Show`. Для составных виджетов
используется `Show(false)`, поскольку в 2D прозрачность родителя не гарантирует скрытия детей.
Повторный `Show(false)` другого аддона на уже скрытом виджете не вызывает изменения видимости.

Для управляемых аддонов проверяется `common.GetStateManagedAddons()`. ModernUI выгружает
только загруженные аддоны и возвращает только те, которые сам выгрузил в этой сессии.
Статус загрузки и ссылки на виджеты в профиль не записываются.

Управление питомцами, стойками, `EngineerCommands`, кнопкой мистика и `SpellsPanel`
остаётся у игры. Отдельный пассивный индикатор заряженных стрел в проверенном дереве
не обнаружен. Панель колчана целиком остаётся доступной.
