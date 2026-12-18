import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dashboard.dart';
import 'design_system.dart';

class ConsoleCalendar extends StatefulWidget {
  const ConsoleCalendar({super.key, required this.initial});
  final DateTime initial;
  @override
  State<ConsoleCalendar> createState() => _ConsoleCalendarState();
}

class _ConsoleCalendarState extends State<ConsoleCalendar> {
  late DateTime selected = DateUtils.dateOnly(widget.initial);
  late DateTime month = DateTime(selected.year, selected.month);
  late final first = selected.year < 1900 ? selected.year : 1900;
  late final last = selected.year > 2200 ? selected.year : 2200;
  bool years = false;
  void move(int delta) =>
      setState(() => month = DateTime(month.year, month.month + delta));
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final offset = month.weekday - 1;
    final today = DateTime.now();
    return SignalDialog(
      title: 'Выбор даты',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Предыдущий месяц',
                onPressed: years || month.year == first && month.month == 1
                    ? null
                    : () => move(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => years = !years),
                  child: Text(
                    years
                        ? 'К календарю'
                        : '${monthNames[month.month - 1]} ${month.year} ▾',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Следующий месяц',
                onPressed: years || month.year == last && month.month == 12
                    ? null
                    : () => move(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (years)
            SizedBox(
              height: 270,
              child: ListView.builder(
                itemExtent: 54,
                controller: yearScroll,
                itemCount: ((last - first + 1) / 3).ceil(),
                itemBuilder: (_, row) => Row(
                  children: [
                    for (
                      int y = first + row * 3;
                      y < first + row * 3 + 3 && y <= last;
                      y++
                    )
                      Expanded(
                        child: TextButton(
                          onPressed: () => setState(() {
                            month = DateTime(y, month.month);
                            years = false;
                          }),
                          child: Text(
                            '$y',
                            style: TextStyle(
                              color: y == month.year
                                  ? colors.secondary
                                  : colors.primary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else ...[
            Row(
              children: [
                for (final name in ['ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ', 'ВС'])
                  Expanded(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Table(
              border: TableBorder.all(color: colors.outlineVariant, width: .65),
              children: [
                for (int row = 0; row * 7 < count + offset; row++)
                  TableRow(
                    children: [
                      for (
                        int day = row * 7 - offset + 1;
                        day <= row * 7 - offset + 7;
                        day++
                      )
                        if (day < 1 || day > count)
                          const SizedBox.shrink()
                        else
                          _CalendarDay(
                            date: DateTime(month.year, month.month, day),
                            selected: selected,
                            today: today,
                            onChanged: (value) =>
                                setState(() => selected = value),
                          ),
                    ],
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${selected.day} ${monthDates[selected.month - 1]} ${selected.year}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.secondary,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    selected = DateUtils.dateOnly(today);
                    month = DateTime(today.year, today.month);
                  }),
                  child: const Text('Сегодня'),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        SignalDialogAction('Отмена', onPressed: () => Navigator.pop(context)),
        SignalDialogAction(
          'Выбрать',
          primary: true,
          onPressed: () => Navigator.pop(context, selected),
        ),
      ],
    );
  }

  late final yearScroll = ScrollController(
    initialScrollOffset:
        (((month.year - first) ~/ 3) - 2).clamp(
          0,
          ((last - first + 1) / 3).ceil() - 5,
        ) *
        54.0,
    keepScrollOffset: false,
  );
  @override
  void dispose() {
    yearScroll.dispose();
    super.dispose();
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.date,
    required this.selected,
    required this.today,
    required this.onChanged,
  });
  final DateTime date, selected, today;
  final ValueChanged<DateTime> onChanged;
  @override
  Widget build(BuildContext context) {
    final active = DateUtils.isSameDay(date, selected),
        current = DateUtils.isSameDay(date, today);
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Semantics(
      selected: active,
      button: true,
      label: MaterialLocalizations.of(context).formatFullDate(date),
      child: InkWell(
        onTap: () => onChanged(date),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: active
                ? colors.primary
                : date.weekday > 5
                ? colors.primaryContainer
                : null,
            border: current
                ? Border(bottom: BorderSide(color: colors.secondary, width: 3))
                : null,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 43),
            child: Center(
              child: ExcludeSemantics(
                child: Text(
                  '${date.day}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: active ? colors.onPrimary : colors.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ConsoleClock extends StatefulWidget {
  const ConsoleClock({super.key, required this.initial});
  final TimeOfDay initial;
  @override
  State<ConsoleClock> createState() => _ConsoleClockState();
}

class _ConsoleClockState extends State<ConsoleClock> {
  late final hours = TextEditingController(text: digits(widget.initial.hour));
  late final minutes = TextEditingController(
    text: digits(widget.initial.minute),
  );
  String digits(int number) => number.toString().padLeft(2, '0');
  TimeOfDay? get time {
    final h = int.tryParse(hours.text), m = int.tryParse(minutes.text);
    if (h == null || m == null || h > 23 || m > 59) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = time;
    return SignalDialog(
      title: 'Время напоминания',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              for (final (label, controller, limit) in [
                ('Часы', hours, 24),
                ('Минуты', minutes, 60),
              ]) ...[
                if (limit == 60)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      ':',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    spacing: 6,
                    children: [
                      Text(
                        label.toUpperCase(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Semantics(
                        label: label,
                        child: TextField(
                          controller: controller,
                          key: ValueKey(label),
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(2),
                          ],
                          onTap: () => controller.selection = TextSelection(
                            baseOffset: 0,
                            extentOffset: controller.text.length,
                          ),
                          onChanged: (_) => setState(() {}),
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontSize:
                                MediaQuery.textScalerOf(context).scale(14) > 20
                                ? 32
                                : 50,
                            color: theme.colorScheme.primary,
                            shadows: SignalGlow.text(context),
                          ),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 8,
                            ),
                            fillColor: theme.scaffoldBackgroundColor,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final step in [-1, 1])
                            Expanded(
                              child: IconButton(
                                tooltip: '$label ${step < 0 ? '−' : '+'}1',
                                icon: Icon(step < 0 ? Icons.remove : Icons.add),
                                onPressed: () => setState(() {
                                  controller.text = digits(
                                    ((int.tryParse(controller.text) ?? 0) +
                                            step) %
                                        limit,
                                  );
                                }),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (value == null)
            Text(
              'Укажите время от 00:00 до 23:59',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          SignalOptions<int>(
            items: {
              for (final h in [8, 12, 18, 20]) h: '${digits(h)}:00',
            },
            value: value?.minute == 0 ? value?.hour : null,
            onChanged: (h) {
              FocusScope.of(context).unfocus();
              setState(() {
                hours.text = digits(h);
                minutes.text = '00';
              });
            },
          ),
        ],
      ),
      actions: [
        SignalDialogAction('Отмена', onPressed: () => Navigator.pop(context)),
        SignalDialogAction(
          'Сохранить',
          primary: true,
          onPressed: value == null ? null : () => Navigator.pop(context, value),
        ),
      ],
    );
  }
}
