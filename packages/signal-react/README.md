# Signal UI для React

Набор компонентов по мотивам [Evangelion UI](https://www.ff.bio/ui/evangelion).
Поддерживает React 18 и 19, ESM и TypeScript. Стили ограничены деревом Screen.

## Запуск

В каталоге пакета выполните `npm ci`, затем `npm run demo`.
Откройте [локальное демо](http://127.0.0.1:4179).
Команда `npm test` собирает пакет и проверяет темы, индикаторы и действия.

## Подключение

Выполните `npm pack` в каталоге пакета. В другом проекте установите архив
командой `npm install /path/to/soyjanks-signal-ui-0.3.1.tgz`.
Импортируйте CSS один раз. В Original используется локальный Oswald с кириллицей
([лицензия OFL](fonts/OFL.txt)). При переносе CSS вручную сохраните рядом каталог `fonts`.

```tsx
import { useState } from 'react';
import { Screen, Controls, defaultAppearance, Panel, Stat, Meter } from '@soyjanks/signal-ui';
import '@soyjanks/signal-ui/styles.css';

export function Dashboard() {
  const [appearance, change] = useState(defaultAppearance);
  return (
    <Screen appearance={appearance}>
      <Controls value={appearance} onChange={change} />
      <Panel>
        <Stat label="Прогресс">45 %</Stat>
        <Meter aria-label="Прогресс" max={100} value={45} />
      </Panel>
    </Screen>
  );
}
```

`mode` принимает `original`, `modern` или `mono`. Флаг `fx` включает полосы,
а в Original также свечение панелей. Хранение выбора остаётся за приложением.
Компоненты Label, Button, Input и Notice принимают стандартные HTML-атрибуты.
У Button есть варианты `solid` и `outline`, тип по умолчанию — `button`.

В демо вкладка «Компоненты» показывает элементы в выбранной теме.
`SegmentedMeter` принимает долю от 0 до 1 и подпись `label`.
`AreaChart` отображает последовательность `points` с текстовым описанием `label`.
`ChoiceGroup` принимает `options`, `value`, `onChange` и `label`.

В версии 0.3.0 `ActionRow` показывает подпись, значение и кнопку действия.
При передаче `icon` строка `action` остаётся доступной экранному диктору.
`Feedback` выводит сообщение со статусом, кнопкой действия и закрытием.

```tsx
<Feedback action="Отменить" onAction={undo} onDismiss={dismiss}>
  Расход 420 ₽
</Feedback>
```
