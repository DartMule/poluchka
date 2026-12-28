import 'budget.dart';
import 'dashboard.dart';

List<String> reviewInsights(Budget b, DateTime now) {
  if (b.conflicts.isNotEmpty || b.receiptProblems.isNotEmpty) return [];
  final last = DateTime(now.year, now.month, 0);
  final day = now.day.clamp(1, last.day);
  final current = DateTime(now.year, now.month, day);
  final previous = DateTime(last.year, last.month, day);
  final until = DateTime(now.year, now.month, now.day + 7);
  final since = DateTime(now.year, now.month, now.day - 89);
  final notes = <String>[];
  if (b
      .records('operation')
      .any(
        (op) => (op.data['date'] as String).startsWith(monthKey(previous)),
      )) {
    final delta =
        b.planExpensesThrough(current) - b.planExpensesThrough(previous);
    notes.add(
      delta == 0
          ? 'За первые $day дн. повседневные расходы такие же, как месяц назад.'
          : 'За первые $day дн. повседневные расходы на ${dashboardMoney(delta.abs())} ${delta > 0 ? "выше" : "ниже"}, чем месяц назад.',
    );
  }
  for (final p in b.paymentPlan(now, until)) {
    final date = p['date'] as String;
    if (date.compareTo(dateKey(until)) > 0) continue;
    notes.add(
      '${p["name"]} · $date · ${dashboardMoney(p["amount"] as int)}. ${p["missing"] == 0 ? "Сумма собрана." : "Из цели не покрыто ${dashboardMoney(p["missing"] as int)}."}',
    );
    break;
  }
  for (final goal in b.records('goal')) {
    final left = (goal.data['target'] as int) - b.saved(goal.entity);
    if (left <= 0) continue;
    final amount = b
        .records('contribution')
        .where(
          (op) =>
              op.data['goal'] == goal.entity &&
              (op.data['date'] as String).compareTo(dateKey(since)) >= 0 &&
              (op.data['date'] as String).compareTo(dateKey(now)) <= 0,
        )
        .fold<int>(0, (sum, e) => sum + (e.data['amount'] as int));
    if (amount <= 0) continue;
    final days = (left * 90 + amount - 1) ~/ amount;
    notes.add(
      '«${goal.data["name"]}» · осталось ${dashboardMoney(left)}. При темпе взносов за 90 дней без снятий — ещё около $days дн.',
    );
    break;
  }
  return notes;
}
