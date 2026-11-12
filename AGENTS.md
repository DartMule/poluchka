# Получка — Правила для Codex

## Правила кода

- Flutter-виджеты оформляй классами, а не функциями, возвращающими виджеты.
- Вместо `Container` используй `DecoratedBox`, `SizedBox` и `Padding`.
- Пиши комментарии на русском языке.

## Git коммиты

- Выполняй `git commit` и `git push` только по прямому указанию пользователя.
- Пиши сообщения коммитов на английском языке одной строкой.
- Используй формат Conventional Commits: `<type>: <purpose>`.
- Не добавляй `Co-Authored-By` в коммиты.

## Agent skills

### Issue tracker

Спецификации и задачи хранятся локально в `.scratch/`.
Перед работой с ними прочитай `docs/agents/issue-tracker.md`.

### Triage labels

Используются пять стандартных статусов.
Перед назначением статуса прочитай `docs/agents/triage-labels.md`.

### Domain docs

Один доменный контекст: `CONTEXT.md` и `docs/adr/`.
Перед изучением предметной области прочитай `docs/agents/domain.md`.
