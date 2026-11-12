import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/reminders.dart';

void main() {
  test(
    'добровольные напоминания планируются только в будущем без финансовых подробностей',
    () {
      final b = Budget(), now = DateTime(2026, 11, 8, 19);
      expect(reminderPlan(b, now), isEmpty);
      b.settings({
        'evening': true,
        'weekly': true,
        'payments': true,
        'hour': 20,
        'minute': 15,
      });
      b.payment('Секретный банк', 999999, '2026-11-10', monthly: false);
      final reminders = reminderPlan(b, now);
      expect(reminders.every((r) => r.at.isAfter(now)), true);
      expect(
        reminders.any(
          (r) => r.body.contains('Секретный') || r.body.contains('999'),
        ),
        false,
      );
      expect(reminders.any((r) => r.at == DateTime(2026, 11, 8, 20, 15)), true);
      final reviews = reminders.where((r) => r.id >= 200 && r.id < 300).length;
      b.completeReview(now);
      expect(
        reminderPlan(b, now).where((r) => r.id >= 200 && r.id < 300).length,
        reviews - 1,
      );
      final account = b.account('Карта', 1000000);
      b.pay(
        b.duePayments(DateTime(2026, 11, 30)).single,
        account,
        999999,
        '2026-11-10',
      );
      expect(reminderPlan(b, now).where((r) => r.id >= 300), isEmpty);
      b.settings({'evening': false, 'weekly': false, 'payments': false});
      expect(reminderPlan(b, now), isEmpty);
    },
  );
}
