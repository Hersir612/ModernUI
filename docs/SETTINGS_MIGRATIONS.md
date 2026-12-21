# Реестр миграций настроек

Профиль настроек несёт поле `version`. При загрузке `migrateSettings()`
(`src/ModernUI/Scripts/Settings.lua`) прогоняет профиль по цепочке `SETTINGS_MIGRATIONS[N]`:
каждая функция переводит профиль из версии N в N+1, пока тот не догонит
`CURRENT_SETTINGS_VERSION` (`src/ModernUI/Scripts/Globals.lua`, сейчас **77**).

Здесь по строке на каждую миграцию. Тест-страж в `tests/harness.lua` держит реестр полным:
ключи `[N]` в коде и строки таблицы должны совпадать, а их число — быть
`CURRENT_SETTINGS_VERSION − 1`.

## Правила
- Миграции не удаляются и не перенумеровываются: старый профиль может прийти с любой версии.
- Миграция всегда поднимает `s.version`; `migrateSettings` останавливается, если версия не
  выросла.
- Новый тумблер вехи — **выключен**, если он меняет вид существующего профиля: веха добавляет
  переключатель, а не перекрашивает профиль ([63], [70], [72]).
- Снятый ключ убирается и из профиля, и из `DEFAULT_SETTINGS`, иначе метатаблица умолчаний
  AceDB вернёт его обратно ([59], [67], [72]).
- Поле `version` не входит в умолчания AceDB: его ставит загрузчик и `onProfileEvent`.
- Рецепты «добавить», «снять», «добавить с UI» — в [DEVELOPER_GUIDE](DEVELOPER_GUIDE.md).

«Вышла в» — первый тег, где `CURRENT_SETTINGS_VERSION` не меньше целевой версии миграции.
Теги до v3.0.0 не ставились, поэтому миграции [1]–[18] помечены «до v3.0.0».

## Таблица

| Миграция | Версии | Вышла в | Что делает |
|---|---|---|---|
| [1] | 1 → 2 | до v3.0.0 | `showParty`; цвета `farFill`, `offlineFill` |
| [2] | 2 → 3 | до v3.0.0 | `maxBuffs` = 10 |
| [3] | 3 → 4 | до v3.0.0 | `showThreat`; цвет `threatHigh` |
| [4] | 4 → 5 | до v3.0.0 | `useStockCastbar`, `useStockBuffs`, `useStockTargetSel`, `useStockMinimap` |
| [5] | 5 → 6 | до v3.0.0 | `useStockParty` |
| [6] | 6 → 7 | до v3.0.0 | `useStockPlayer`, `useStockPet` |
| [7] | 7 → 8 | до v3.0.0 | `useStockTargetSel` делится на `useStockTarget` и `useStockToT`; `useStockMount` |
| [8] | 8 → 9 | до v3.0.0 | `loginMessage`, `decimalLength`, `numberPrefixStyle`, `autoAcceptInvite` |
| [9] | 9 → 10 | до v3.0.0 | ширины рамок игрока/цели, `rangeFade*`; `fontSize`, `targetOnMouseDown`, `partyAlpha`, `raidAlpha`, `glowOn*` (сняты в [72]) |
| [10] | 10 → 11 | до v3.0.0 | миникарта: размер, футер, точки группы, POI; `tooltipEnable`, `tooltipFadeOut` |
| [11] | 11 → 12 | до v3.0.0 | ширины рамок пета и ToT; `showPlayer` |
| [12] | 12 → 13 | до v3.0.0 | разово: классовые цвета HP и имени снова включены |
| [13] | 13 → 14 | до v3.0.0 | `minimapTickMs` = 100 |
| [14] | 14 → 15 | до v3.0.0 | разово: классовые цвета — палитра Targeter |
| [15] | 15 → 16 | до v3.0.0 | шрифт: `uiFontName`, `uiFontScale` |
| [16] | 16 → 17 | до v3.0.0 | разово: классовые цвета — назад к палитре ModernUI |
| [17] | 17 → 18 | до v3.0.0 | `combatIndicator`, `showLeaderMarker`; цвет `combatBg` |
| [18] | 18 → 19 | до v3.0.0 | `useStockRaid` |
| [19] | 19 → 20 | v3.1.0 | поглощение: `showAbsorb`, цвет `absorb` |
| [20] | 20 → 21 | v3.1.2 | цвет поглощения v20 по умолчанию → жёлтый ElvUI (свой цвет не трогается) |
| [21] | 21 → 22 | v3.1.3 | задержка каста: `castLatency`, цвет `castLatency` |
| [22] | 22 → 23 | v3.1.4 | `ownDebuffsLarger` |
| [23] | 23 → 24 | v3.1.11 | `framesLocked` = true (рамки заблокированы по умолчанию) |
| [24] | 24 → 25 | v3.1.12 | сетка «Расстановки»: `fixGridSize`, `fixLineWidth` |
| [25] | 25 → 26 | v3.1.19 | `classBarShowCount` |
| [26] | 26 → 27 | v3.1.20 | `classBarChrome` |
| [27] | 27 → 28 | v3.1.25 | `smoothbars`, `uiFontShadow`, `tooltipHideInCombat` |
| [28] | 28 → 29 | v3.1.26 | цвет `invulnerable` |
| [29] | 29 → 30 | v3.2.0 | `hpGradient` |
| [30] | 30 → 31 | v3.2.0 | прилипание: `fixSticky`, `fixSnapDist` |
| [31] | 31 → 32 | v3.2.0 | `showPortraits` = false |
| [32] | 32 → 33 | v3.2.0 | сторона портрета игрока и цели |
| [33] | 33 → 34 | v3.2.0 | сторона портрета пета и ToT |
| [34] | 34 → 35 | v3.2.0 | сторона портрета в группе |
| [35] | 35 → 36 | v3.2.0 | `showPortraitsParty` наследует `showPortraits` |
| [36] | 36 → 37 | v3.2.0 | `showLevel` |
| [37] | 37 → 38 | v3.2.0 | `portraits3D` = false |
| [38] | 38 → 39 | v3.2.0 | `portraits3DTune` = {} |
| [39] | 39 → 40 | v3.2.0 | `portraits3D` делится на `portraits3DPlayer`/`Target`; `portraits3DPlayerScale`/`PosZ` |
| [40] | 40 → 41 | v3.2.4 | `installCompleted` = true у существующих (мастер не всплывает) |
| [41] | 41 → 42 | v3.2.16 | настройки `auraBar<X>` делятся на `auraBarPlayer<X>` и `auraBarTarget<X>` |
| [42] | 42 → 43 | v3.2.16 | списки аур-баров: строка через запятую → таблица |
| [43] | 43 → 44 | v3.2.17 | ClassBar в px: `classBarPipWidth`/`Height`, `classBarFontSize` |
| [44] | 44 → 45 | v3.2.17 | квадрат флага войны: `showPlayerPvpFlag`, `showTargetPvpFlag` |
| [45] | 45 → 46 | v3.2.17 | слоты бафов по рамке: `showPlayerBuffs`, `showTargetBuffs` |
| [46] | 46 → 47 | v3.2.21 | трекер барда: `showBardBuffs` = false |
| [47] | 47 → 48 | v3.2.22 | `dimUnavailable`, `dimUnavailableAlpha` |
| [48] | 48 → 49 | v3.2.23 | миникарта: SOS, супруг, задания, `minimapMapAlpha` |
| [49] | 49 → 50 | v3.2.25 | `interruptCastOnEsc` |
| [50] | 50 → 51 | v3.4.0 | DataBars: опыт, репутация, искра + их цвета |
| [51] | 51 → 52 | v3.4.0 | `hideStockProgressBars` = false |
| [52] | 52 → 53 | v3.4.0 | волна паритета 1: `rangeFadeTarget`/`Distance`, свой текст, DataTexts, AuraWatch |
| [53] | 53 → 54 | v3.8.0 | неймплейты v1: включение, ширина/высота, лимит 30, дистанция, цвета |
| [54] | 54 → 55 | v3.8.0 | цвет `npBarBg` v54 по умолчанию → новый (свой не трогается) |
| [55] | 55 → 56 | v3.8.0 | `npShowCast` |
| [56] | 56 → 57 | v3.8.0 | дебаффы на плашке: `npShowDebuffs`, `npDebuffsOnlyMine`, `npMaxDebuffs` |
| [57] | 57 → 58 | v3.8.0 | `npHideStockOvertips` |
| [58] | 58 → 59 | v3.8.0 | `npStockBarsPrev` = {} (стэш снятого механизма игровых опций) |
| [59] | 59 → 60 | v3.9.0 | профили плашек по 5 типам вместо `npShowNeutral`/`npShowFriendly` (сняты) |
| [60] | 60 → 61 | v3.9.0 | текст здоровья по типам, пороги низкого HP, фон от заливки |
| [61] | 61 → 62 | v3.9.0 | подсветка под курсором, приглушение не-целей, толщина рамки |
| [62] | 62 → 63 | v3.9.0 | уровень, метки элиты, цвет по разнице уровней, серый «чужой» моб |
| [63] | 63 → 64 | v3.9.0 | правила видимости (только в бою, петы) — все выключены |
| [64] | 64 → 65 | v3.9.0 | `npShowQuestMark` |
| [65] | 65 → 66 | v3.9.0 | числовые форматы текста здоровья → `percent` |
| [66] | 66 → 67 | v3.9.0 | лимит плашек 30 → 100 (сниженный вручную не трогается) |
| [67] | 67 → 68 | v3.10.0 | ширина/высота плашки по типам (`npWidth`/`npBarHeight` сняты); масштабы цели и босса |
| [68] | 68 → 69 | v3.10.0 | `npFadeIn` |
| [69] | 69 → 70 | v3.10.0 | след урона: `npCutaway`, `npCutawayMs`, цвет |
| [70] | 70 → 71 | v3.10.0 | эрзац-threat: `npThreat`, `npThreatTank` — выключены; цвета |
| [71] | 71 → 72 | v3.10.0 | `npTargetFullPlate` |
| [72] | 72 → 73 | v3.11.0 | честный конфиг: сняты `glowOnHover`/`glowOnTarget`, `partyAlpha`/`raidAlpha`, `fontSize`, `targetOnMouseDown`, цвет `buffNegative`; `rangeFadeEnabled` сброшен к умолчанию (выкл) |
| [73] | 73 → 74 | v3.14.0 | сумки и банк: `bagsEnabled` (выкл), `bagsStockSkin` (выкл), `bankEnabled`, геометрия, цвета рамок, уровень, срок временного предмета (`bagsTempTime`), качество в % (`bagsQualityPercent`), деньги (`bagsMoneyText`, `bagsMoneyIcons`), депозит (`bagsStockBank`), порядок сортировки (`bagsSortAscending`), фон ячеек сумки (`bagsSlotSkin`), деньги, сортировка, поиск |
| [74] | 74 → 75 | v3.19.0 | Активные размеры Universe перенесены в размеры группы и рейда. Удалены три поля пресета. |
| [75] | 75 → 76 | v3.20.0 | Для новых профилей выбрана стандартная миникарта. Старые сохраняют выбор карты. Добавлены настройки прямоугольной карты, по умолчанию оформление выключено. |
| [76] | 76 → 77 | v3.21.0 | Дополнительные параметры неймплейтов. Сохранены прежние размеры, цвета и фильтры. |
