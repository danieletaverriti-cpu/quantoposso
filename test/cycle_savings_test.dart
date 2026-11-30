import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/services/budget_math.dart';

void main() {
  group('BudgetMath.cycleSavings', () {
    test('stipendio meno spese fisse meno spese variabili', () {
      final v = BudgetMath.cycleSavings(
        income: 1800,
        fixedTotal: 728.99,
        variableSpent: 300,
      );
      expect(v, closeTo(771.01, 0.001));
    });

    test('mai sotto zero se hai speso piu\' di quanto entra', () {
      final v = BudgetMath.cycleSavings(
        income: 1000,
        fixedTotal: 700,
        variableSpent: 500,
      );
      expect(v, 0.0);
    });

    test('non arrotonda per eccesso', () {
      final v = BudgetMath.cycleSavings(
        income: 100,
        fixedTotal: 0,
        variableSpent: 33.333,
      );
      expect(v, closeTo(66.66, 0.001));
    });
  });
}
