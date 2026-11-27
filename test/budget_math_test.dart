import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/budget_math.dart';

// Scenario di base usato quasi ovunque:
// entrate 1000 - spese fisse 600 - risparmio 100 = budget del ciclo 300 EUR,
// con 10 giorni rimasti al prossimo stipendio => 30 EUR al giorno.

void main() {
  final today = DateTime(2026, 11, 27);

  Expense exp(
    double amount, {
    DateTime? date,
    ExpenseImpact impact = ExpenseImpact.daily,
  }) {
    return Expense(
      id: 'test',
      amount: amount,
      category: 'Varie',
      date: date ?? DateTime(2026, 11, 27, 12),
      note: '',
      impact: impact,
    );
  }

  BudgetSnapshot calc({
    double income = 1000,
    double spentCycle = 0,
    double weighted = 0,
    double? full,
    int days = 10,
  }) {
    return BudgetMath.compute(
      today: today,
      monthlyIncome: income,
      fixedExpensesTotal: 600,
      goalMonthlySaving: 100,
      variableSpentThisMonth: spentCycle,
      cycleTotalDays: 30,
      cycleRemainingDays: days,
      variableSpentToday: weighted,
      variableSpentTodayFull: full,
    );
  }

  group('BudgetMath.compute', () {
    test('nessuna spesa: oggi puoi spendere 30 EUR', () {
      final s = calc();
      expect(s.monthBudget, closeTo(300, 0.001));
      expect(s.dayAllowance, closeTo(30, 0.001));
      expect(s.plannedToday, closeTo(30, 0.001));
      expect(s.todayRemaining, closeTo(30, 0.001));
    });

    test('spesa giornaliera di 20 EUR oggi: restano 10 EUR (non 8)', () {
      // Questo era il bug: la spesa di oggi veniva tolta due volte.
      final s = calc(spentCycle: 20, weighted: 20, full: 20);
      expect(s.monthRemaining, closeTo(280, 0.001));
      expect(s.dayAllowance, closeTo(28, 0.001));
      expect(s.plannedToday, closeTo(30, 0.001));
      expect(s.spentToday, closeTo(20, 0.001));
      expect(s.todayRemaining, closeTo(10, 0.001));
    });

    test('spesa di ieri (40 EUR): oggi la quota e 26 EUR', () {
      final s = calc(spentCycle: 40, weighted: 0, full: 0);
      expect(s.dayAllowance, closeTo(26, 0.001));
      expect(s.todayRemaining, closeTo(26, 0.001));
    });

    test('straordinaria da 90 EUR oggi: pesa 9 EUR al giorno, restano 21', () {
      final s = calc(spentCycle: 90, weighted: 9, full: 90);
      expect(s.dayAllowance, closeTo(21, 0.001));
      expect(s.todayRemaining, closeTo(21, 0.001));
    });

    test('settimanale da 70 EUR oggi: oggi pesa 10 EUR, restano 20', () {
      final s = calc(spentCycle: 70, weighted: 10, full: 70);
      expect(s.dayAllowance, closeTo(23, 0.001));
      expect(s.todayRemaining, closeTo(20, 0.001));
    });

    test('sforando oggi di 20 EUR il valore e negativo', () {
      final s = calc(spentCycle: 50, weighted: 50, full: 50);
      expect(s.todayRemaining, closeTo(-20, 0.001));
    });

    test('il giorno dopo uno sforamento la quota scende (250 / 9 giorni)', () {
      final s = calc(spentCycle: 50, weighted: 0, full: 0, days: 9);
      expect(s.todayRemaining, closeTo(27.78, 0.001));
    });

    test('ultimo giorno del ciclo: resta tutto il budget meno la spesa', () {
      final s = calc(spentCycle: 20, weighted: 20, full: 20, days: 1);
      expect(s.todayRemaining, closeTo(280, 0.001));
    });

    test('giorni rimasti 0 vengono trattati come 1 (nessuna divisione per zero)', () {
      final s = calc(days: 0);
      expect(s.todayRemaining, closeTo(300, 0.001));
    });

    test('senza il totale intero di oggi usa il peso: stesso risultato di 10 EUR', () {
      final s = calc(spentCycle: 20, weighted: 20);
      expect(s.todayRemaining, closeTo(10, 0.001));
    });

    test('entrate insufficienti: il budget e negativo', () {
      final s = calc(income: 100);
      expect(s.monthBudget, closeTo(-600, 0.001));
      expect(s.todayRemaining, closeTo(-60, 0.001));
    });
  });

  group('helper sulle spese di oggi', () {
    final expenses = [
      exp(20), // giornaliera oggi
      exp(90, impact: ExpenseImpact.cycle), // straordinaria oggi
      exp(70, impact: ExpenseImpact.weekly), // settimanale oggi
      exp(40, date: DateTime(2026, 11, 26, 18)), // ieri: non conta
    ];

    test('spentTodayFull somma per intero solo le spese di oggi', () {
      expect(BudgetMath.spentTodayFull(expenses, today), closeTo(180, 0.001));
    });

    test('spentTodayWeighted: 20 + 90/10 + 70/7 = 39', () {
      expect(
        BudgetMath.spentTodayWeighted(expenses, today, 10),
        closeTo(39, 0.001),
      );
    });

    test('spentTodayWeighted con 0 giorni rimasti divide per 1', () {
      final only = [exp(90, impact: ExpenseImpact.cycle)];
      expect(BudgetMath.spentTodayWeighted(only, today, 0), closeTo(90, 0.001));
    });

    test('una lista vuota da 0', () {
      expect(BudgetMath.spentTodayFull(const [], today), 0);
      expect(BudgetMath.spentTodayWeighted(const [], today, 10), 0);
    });
  });

  group('caso completo con le spese reali', () {
    test('giornaliera 20 + straordinaria 90 oggi: restano 1 EUR', () {
      final list = [
        exp(20),
        exp(90, impact: ExpenseImpact.cycle),
      ];

      final full = BudgetMath.spentTodayFull(list, today); // 110
      final weighted = BudgetMath.spentTodayWeighted(list, today, 10); // 29

      final s = calc(spentCycle: full, weighted: weighted, full: full);

      expect(s.monthRemaining, closeTo(190, 0.001));
      expect(s.dayAllowance, closeTo(19, 0.001));
      expect(s.plannedToday, closeTo(30, 0.001));
      expect(s.todayRemaining, closeTo(1, 0.001));
    });
  });
}
