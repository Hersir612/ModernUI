# Перенос проекта

Скачайте репозиторий и установите зависимости из [рабочего процесса CI](.github/workflows/ci.yml). Инструкции по установке дополнения приведены в [руководстве](docs/USER_GUIDE.md).

## Проверка после переноса

1. Запустите [проверку синтаксиса](scripts/check.sh) в корне репозитория.
2. Выполните [статический анализ](scripts/lint.sh). [Настройки](.luarc.json) используют [локальный справочник](tools/allods-lua/luals/allods_api.lua).
3. Запустите [регрессионные тесты](scripts/test.sh), включая [сценарии производительности](tests/perf/run.sh).
4. Проверьте дескриптор `src/ModernUI/AddonDesc.(UIAddon).xdb` и установите папку `src/ModernUI`.

[Структура проекта](docs/DEVELOPER_GUIDE.md#структура-проекта) · [Миграции настроек](docs/SETTINGS_MIGRATIONS.md) · [История версий](CHANGELOG.md)
