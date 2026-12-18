import * as React from 'react';
import { createRoot } from 'react-dom/client';
import { Screen, Controls, Panel, Label, Stat, Input, Button, Notice, ChoiceGroup,
  SegmentedMeter, AreaChart, Feedback, ActionRow, defaultAppearance } from './index';
import './styles.css';

const limits = { Продукты: 1500000, Транспорт: 500000, Кафе: 400000 };
const initial = [
  { category: 'Продукты', amount: 431000 },
  { category: 'Транспорт', amount: 68000 },
  { category: 'Кафе', amount: 42000 },
  { category: 'Продукты', amount: 121000 },
  { category: 'Транспорт', amount: 96000 },
];
const limit = Object.values(limits).reduce((a, b) => a + b);
const money = (amount: number) => (amount / 100).toLocaleString('ru-RU', { minimumFractionDigits: amount % 100 ? 2 : 0 }) + '\u00a0₽';

function Demo() {
  const [appearance, change] = React.useState(defaultAppearance);
  const [entries, update] = React.useState(initial);
  const [category, select] = React.useState('Продукты');
  const [error, showError] = React.useState(false);
  const [draft, setDraft] = React.useState('');
  const [saved, setSaved] = React.useState(false);
  const input = React.useRef<HTMLInputElement>(null);
  const [view, setView] = React.useState('Бюджет');
  const totals = [0];
  for (const entry of entries) totals.push(totals[totals.length - 1] + entry.amount);
  const spent = totals[totals.length - 1];
  return <Screen appearance={appearance} style={{ minHeight: '100vh' }}>
    <main>
      <header>
        <h1>Получка</h1>
        <Controls value={appearance} onChange={change} />
      </header>
      <nav>
        <ChoiceGroup label="Раздел" options={['Бюджет','Компоненты']} value={view} onChange={setView} />
        <small>Signal UI / Демо</small>
      </nav>
      {view === 'Бюджет' ? <div className="columns">
        <div className="stack">
          <Panel>
            <Stat label="Остаток плана">{money(limit - spent)}</Stat>
            <span>Потрачено {money(spent)} из {money(limit)}</span>
            <AreaChart label={'Расходы нарастающим итогом до ' + money(spent)} points={totals} />
            <small>Расходы по операциям · {entries.length}</small>
            {spent > limit && <Notice>Расходы превысили план</Notice>}
          </Panel>
          <Panel>
            <Label>Лимиты категорий</Label>
            {Object.entries(limits).map(([name, max]) => {
              const amount = entries.filter(row => row.category === name).reduce((n, row) => n + row.amount, 0);
              return <div className="item" key={name}>
                <div className="line"><span>{name}</span><small>{amount > max ? 'Сверх лимита ' : 'Осталось '}{money(Math.abs(max - amount))}</small></div>
                <SegmentedMeter value={amount / max} label={name} />
              </div>;
            })}
          </Panel>
        </div>
        <div className="stack">
          <Panel>
            <Label>Новый расход</Label>
            <form onSubmit={event => {
              event.preventDefault();
              const raw = draft.trim();
              const amount = Math.round(Number(raw.replace(',', '.')) * 100);
              if (!/^\d{1,8}([.,]\d{1,2})?$/.test(raw) || amount <= 0) return showError(true);
              update([...entries, { category, amount }]);
              setSaved(true);
              setDraft('');
            }}>
              <label>Сумма, ₽<Input name="amount" inputMode="decimal" placeholder="0,00" required
                ref={input} value={draft} onChange={event => {
                  setDraft(event.target.value);
                  showError(false);
                }} aria-invalid={error} /></label>
              {error && <Notice>Введите сумму больше нуля с точностью до копеек</Notice>}
              <ChoiceGroup options={Object.keys(limits)} label="Категория" value={category} onChange={select} />
              <Button type="submit">Записать расход</Button>
            </form>
            {saved && <Feedback action="Отменить" onDismiss={() => setSaved(false)} onAction={() => {
              update(entries.slice(0, -1));
              setSaved(entries.length > initial.length + 1);
            }}>Расход {money(entries[entries.length - 1].amount)}</Feedback>}
          </Panel>
          <Panel>
            <Label>Последние операции</Label>
            <div aria-live="polite">
              {entries.slice(-3).reverse().map((entry, i) => <ActionRow key={entries.length - i}
                label={entry.category} value={'−' + money(entry.amount)}
                action={`Повторить расход · ${entry.category} · ${money(entry.amount)}`}
                icon={<svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true" fill="none"
                  stroke="currentColor" strokeWidth="2" strokeLinejoin="round">
                  <path d="M3 11V8a2 2 0 0 1 2-2h15m-4-4 4 4-4 4M21 13v3a2 2 0 0 1-2 2H4m4 4-4-4 4-4" />
                </svg>}
                onAction={() => {
                  select(entry.category);
                  setDraft((entry.amount / 100).toFixed(2).replace('.', ','));
                  showError(false);
                  input.current?.focus();
                  input.current?.select();
                }}
              />)}
            </div>
            <small>Кнопка справа подставит сумму и категорию в форму.</small>
          </Panel>
        </div>
      </div> : <div className="columns">
        <Panel>
          <Label>Stat / AreaChart</Label>
          <Stat label="Продажи">72 400 ₽</Stat>
          <AreaChart points={[1,4,2,7,5,8,7,11]} label="Продажи за 8 дней" />
          <Label>SegmentedMeter</Label>
          <SegmentedMeter value={.72} label="Выполнение плана" />
        </Panel>
        <Panel>
          <Label>Input / ChoiceGroup</Label>
          <label>Название<Input placeholder="Пример поля" /></label>
          <ChoiceGroup options={Object.keys(limits)} label="Категория" value={category} onChange={select} />
          <Label>Button / Notice</Label>
          <Button onClick={() => setView('Бюджет')}>Открыть бюджет</Button>
          <ActionRow label="Категория" value={category} action="Сбросить" onAction={() => select('Продукты')} />
          <Notice>Пример сообщения об ошибке</Notice>
        </Panel>
      </div>}
      <small>Учебные данные в памяти страницы. Обновите страницу для сброса.</small>
    </main>
  </Screen>;
}

createRoot(document.getElementById('demo')!).render(<Demo />);
