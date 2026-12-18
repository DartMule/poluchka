# Signal UI для Flutter

Нативные темы Material и виджеты по мотивам [Evangelion UI](https://www.ff.bio/ui/evangelion).
В Original заголовки и числа используют локальный Oswald ([лицензия OFL](fonts/OFL.txt)).
Для переключателей используйте `SignalSwitchTile`, для маркировки разделов
в Original — `SignalChannel`. Для нижней панели `SignalNavigation` передайте
подписи разделов и индекс активного раздела. Индекс −1 отключает выделение.

`SignalDialog` выводит заголовок, необязательную подпись `mark`, прокручиваемое
содержимое и действия `SignalDialogAction`. Для выбора одного значения из
короткого списка используйте `SignalOptions<T>` с картой значений и подписей.
В приложении эти компоненты подключаются при `signalOriginal(context)`.
Добавьте путь к каталогу пакета в pubspec.yaml своего проекта.

```yaml
dependencies:
  signal_ui:
    path: ../packages/signal_ui
```

Импортируйте `package:signal_ui/signal_ui.dart`. Передайте в MaterialApp
тему и обёртку. Пример для метода build внутри State с полем
`SignalStyle style = (mode: SignalMode.original, fx: true);`.

```dart
return MaterialApp(
  theme: style.mode.theme,
  builder: (context, child) => SignalScreen(
    style: style,
    onChanged: (next) => setState(() => style = next),
    child: SignalEffects(enabled: style.fx, child: child!),
  ),
  home: Scaffold(
    body: SafeArea(
      child: SignalPanel(
        child: SignalControls(
          value: style,
          onChanged: (next) => setState(() => style = next),
        ),
      ),
    ),
  ),
);
```

Доступны SignalMode.original, modern и mono. SignalEffects добавляет статическое зерно,
тонкие полосы и затемнение краёв. В Original подсветка доступна у SignalPanel,
SignalReadout и SignalLabel. Оберните основную кнопку в SignalGlow для ореола
и разместите SignalFxButton в шапке для быстрого переключения эффектов.
SignalLabel оформляет заголовки. Выбор можно менять из диалога через
`SignalScreen.maybeOf(context)`. Сохранение выбора реализует приложение.

`SignalReadout` показывает заголовок и значение с табличными цифрами.
`SignalMeter` принимает долю от 0 до 1 и подпись для экранного диктора.
В Original индикатор разделён на сегменты, в остальных темах он непрерывный.

`SignalFeedback` показывает сообщение с действием и кнопкой закрытия.
Приложение управляет видимостью и обработчиками. Передайте `null` в
`onAction`, чтобы отключить кнопку на время сохранения.

### Формы Original

`SignalHeading` выводит заголовок со штриховкой. `SignalDialog`
добавляет рамку, прокрутку содержимого и нижнюю панель действий.
Используйте `SignalDialogAction` с `primary: true` для основного действия.

`SignalField` выносит подпись над полем в Original. Передайте полю
`signalInput(context)` в качестве оформления. В остальных режимах
`SignalField` возвращает дочерний виджет без изменений, поэтому для них
сохраните подпись в `InputDecoration`.

`SignalOptions<T>` размещает варианты рядом. Для длинного списка подойдёт
`SignalSelect<T>`. Оба принимают карту `items`, текущее значение `value`
и обработчик `onChanged`. Передайте `null` в обработчик для блокировки.
