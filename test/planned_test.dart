import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/budget_math.dart';

BudgetSnapshot _snap(double reserved) => BudgetMath.compute(
      today: DateTime(2026, 12, 1),
      monthlyIncome: 2000,
      fixedExpensesTotal: 500,
      goalMonthlySaving: 300,
      variableSpentThisMonth: 0,
      cycleTotalDays: 30,
      cycleRemainingDays: 30,
      plannedReserved: reserved,
    );

void main() {
  group('uscite programmate', () {
    test('senza uscite programmate il budget non cambia', () {
      final s = _snap(0);
      expect(s.monthRemaining, closeTo(1200, 0.001));
      expect(s.dayAllowance, closeTo(40, 0.001));
    });

    test('una spesa riservata toglie subito dal budget del mese', () {
      final s = _snap(120);
      expect(s.monthBudget, closeTo(1200, 0.001));
      expect(s.monthRemaining, closeTo(1080, 0.001));
      expect(s.dayAllowance, closeTo(36, 0.001));
    });

    test('salvataggio e lettura', () {
      final p = PlannedExpense(
        id: 'p_1',
        title: 'Visita dentista',
        amount: 90,
        date: DateTime(2026, 12, 10),
        category: 'Salute',
      );
      final back = PlannedExpense.fromMap(p.toMap());
      expect(back.title, 'Visita dentista');
      expect(back.amount, 90);
      expect(back.date, DateTime(2026, 12, 10));
      expect(back.category, 'Salute');
    });
  });
}
