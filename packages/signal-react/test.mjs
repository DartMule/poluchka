import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createElement as h } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { Screen, Controls, Button, Panel, Label, Stat, Input, Meter, Notice, AreaChart, SegmentedMeter, ChoiceGroup, ActionRow, Feedback } from './dist/index.js';

for (const mode of ['original','modern','mono']) {
  for (const fx of [true,false]) {
    test(mode + ' FX ' + fx, () => {
      const appearance = { mode, fx };
      const html = renderToStaticMarkup(h(Screen, { appearance },
        h(Controls, { value: appearance, onChange() {} }),
        h(Panel, null, h(Label, null, 'Итого'), h(Stat, { label: 'Баланс' }, '12 ₽'),
          h(Input, { defaultValue: 5 }), h(Button, null, 'Добавить'),
          h(Meter, { value: 25, max: 100 }), h(Notice, null, 'Ошибка'))));
      assert.ok(html.includes('data-signal="' + mode + '"'));
      assert.ok(html.includes('data-fx="' + fx + '"'));
      assert.ok(html.includes('aria-checked="' + fx + '"'));
      assert.equal(html.match(/aria-pressed="true"/g).length, 1);
      assert.match(html, /role="alert"/);
      assert.match(html, /12 ₽/);
    });
  }
}

test('график, выбор категории и переполнение лимита', () => {
  const html = renderToStaticMarkup(h(Screen, null,
    h(AreaChart, { points: [-3, 0, 5], label: 'Расходы' }),
    h(SegmentedMeter, { value: 1.15, label: 'Лимит' }),
    h(ChoiceGroup, { options: ['Кафе', 'Проезд'], value: 'Кафе', label: 'Категория', onChange() {} })));
  assert.match(html, /aria-valuenow="100"/);
  assert.match(html, /aria-pressed="true">Кафе/);
  assert.match(html, /role="img" aria-label="Расходы"/);
  assert.doesNotMatch(html, /NaN|Infinity/);
  assert.equal(renderToStaticMarkup(h(AreaChart, { points: [], label: 'Нет записей' })), '');
});

test('действия строки и уведомления не отправляют форму', () => {
  const html = renderToStaticMarkup(h(Screen, null,
    h(ActionRow, { label: 'Кафе', value: '100 ₽', action: 'Повторить', onAction() {} }),
    h(Feedback, { action: 'Отменить', onAction() {}, onDismiss() {} }, 'Записано')));
  assert.equal(html.match(/type="button"/g).length, 3);
  assert.match(html, /aria-label="Повторить"/);
  assert.match(html, /role="status">Записано/);
  assert.match(html, /aria-label="Закрыть"/);
});
