part of 'budget.dart';

extension SpendingPlan on Budget {
  // День поступления не включаем, до зачисления деньги не считаем.
  ({int days, int total, int daily})? allowance(
    DateTime today, {
    int cost = 0,
    Purchase? capacity,
  }) {
    final result = capacity ?? spendingCapacity(today);
    if (result.available == null || result.horizon == null) return null;
    final end = parseDate(result.horizon!);
    final days = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (days <= 0) return null;
    final total = max(0, result.available! - cost);
    return (days: days, total: total, daily: total ~/ days);
  }

  Purchase purchase(int amount, String category, DateTime today) {
    _amount(amount);
    category = category.trim();
    if (category.isEmpty) {
      throw const FormatException('Укажите категорию покупки');
    }
    return _purchase(amount, category, today);
  }

  // Общая оценка без привязки к лимиту отдельной категории.
  Purchase spendingCapacity(DateTime today) => _purchase(1, null, today);

  Purchase _purchase(int amount, String? category, DateTime today) {
    final reasons = <String>[...receiptProblems],
        income = nextIncome(today),
        horizon = income ?? DateTime(today.year, today.month + 1, 1);
    if (income == null) reasons.add('Укажите дату следующего дохода');
    if (income == null &&
        expectations.any(
          (e) =>
              e.data['confirmed'] == false &&
              e.data['suppressed'] != true &&
              e.data['closed'] != true &&
              expectedDifference(e.entity) > 0 &&
              (e.data['date'] as String).compareTo(dateKey(today)) >= 0,
        )) {
      reasons.add(
        'Предварительные поступления не задают надёжный горизонт покупки',
      );
    }
    if (bufferOverlap) reasons.add('Разделите цель подушки и резервы платежей');
    if (conflicts.isNotEmpty) {
      reasons.add('Разрешите конфликты перед достоверной оценкой');
    }
    final current = monthKey(today);
    if (monthPlan(current) == null) reasons.add('Нет плана на $current');
    var month = DateTime(today.year, today.month, 1);
    while (month.isBefore(horizon)) {
      if (monthKey(month) != current && monthPlan(monthKey(month)) == null) {
        reasons.add('Нет плана на ${monthKey(month)}');
      }
      month = DateTime(month.year, month.month + 1, 1);
    }
    final fresh = freshDate == dateKey(today);
    if (reasons.isNotEmpty) {
      return Purchase(null, dateKey(horizon), reasons, false, fresh);
    }
    final free = everydayTotal - reserved(today),
        general = remaining(current),
        categoryLeft = limits(current).containsKey(category)
            ? remaining(current, category)
            : general;
    int provision(int cost) {
      var sum = 0, start = DateTime(today.year, today.month, today.day);
      while (start.isBefore(horizon)) {
        final end = DateTime(start.year, start.month + 1, 1),
            segmentEnd = horizon.isBefore(end) ? horizon : end;
        final days = DateTime.utc(
          segmentEnd.year,
          segmentEnd.month,
          segmentEnd.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
        final remainingDays = DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
        final left = max(
          0,
          remaining(monthKey(start)) - (monthKey(start) == current ? cost : 0),
        );
        sum += (left * days + remainingDays - 1) ~/ remainingDays;
        start = end;
      }
      return sum;
    }

    var low = 0, high = max(0, min(free, min(general, categoryLeft)));
    if (free < provision(0)) high = 0;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (free - mid >= provision(mid)) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    if (amount > free) reasons.add('Не хватает денег после резервов');
    if (bufferTarget > 0 &&
        (amount > free || free - amount < provision(amount))) {
      reasons.add('Покупка нарушает защищённую финансовую подушку');
    }
    if (amount > general) reasons.add('Превышается общий месячный бюджет');
    if (amount > categoryLeft) reasons.add('Не хватает лимита категории');
    if (free - amount < provision(amount)) {
      reasons.add('Не хватает на повседневные расходы до дохода');
    }
    return Purchase(low, dateKey(horizon), reasons, reasons.isEmpty, fresh);
  }
}
