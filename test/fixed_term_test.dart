import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/fixed_term.dart';

void main() {
  // Giorno di paga 10: oggi 14/12/2026 il ciclo e' 10/12/2026 - 09/01/2027.
  final today = DateTime(2026, 12, 14);
  const payday = 10;

  DateTime endFor(int n) => FixedTerm.endDateFor(
        remaining: n,
        today: today,
        paydayDay: payday,
      );

  FixedExpense loan(DateTime? end, {DateTime? snooze}) => FixedExpense(
        id: 'a',
        name: 'Finanziamento auto',
        amount: 180,
        endDate: end,
        endAskAfter: snooze,
      );

  group('FixedTerm.endDateFor', () {
    test('una sola rata: finisce con il ciclo in corso', () {
      expect(endFor(1), DateTime(2027, 1, 9));
    });

    test('tre rate: dicembre, gennaio, febbraio', () {
      expect(endFor(3), DateTime(2027, 3, 9));
    });

    test('dodici rate attraversano l\'anno', () {
      expect(endFor(12), DateTime(2027, 12, 9));
    });
  });

  group('FixedTerm.remainingInstallments', () {
    int? left(FixedExpense e, DateTime t) => FixedTerm.remainingInstallments(
          expense: e,
          today: t,
          paydayDay: payday,
        );

    test('senza fine: null', () {
      expect(left(loan(null), today), isNull);
    });

    test('appena inserite: stesso numero', () {
      expect(left(loan(endFor(3)), today), 3);
      expect(left(loan(endFor(12)), today), 12);
    });

    test('scende di uno a ogni nuovo ciclo', () {
      final e = loan(endFor(3));
      expect(left(e, DateTime(2027, 1, 10)), 2);
      expect(left(e, DateTime(2027, 2, 10)), 1);
    });

    test('ultimo giorno ancora 1, il giorno dopo 0', () {
      final e = loan(endFor(3));
      expect(left(e, DateTime(2027, 3, 9)), 1);
      expect(left(e, DateTime(2027, 3, 10)), 0);
    });
  });

  group('FixedTerm.dueForRemoval', () {
    test('la spesa finita viene proposta, quella attiva no', () {
      final finished = loan(endFor(1));
      final active = loan(endFor(5));
      final forever = loan(null);

      final after = DateTime(2027, 1, 10);
      final due = FixedTerm.dueForRemoval([finished, active, forever], after);
      expect(due.length, 1);
      expect(due.first, same(finished));
    });

    test('"chiedimelo dopo": non compare fino alla data scelta', () {
      final e = loan(endFor(1), snooze: DateTime(2027, 1, 13));
      expect(FixedTerm.dueForRemoval([e], DateTime(2027, 1, 11)), isEmpty);
      expect(FixedTerm.dueForRemoval([e], DateTime(2027, 1, 13)).length, 1);
    });

    test('prima della fine non si chiede nulla', () {
      expect(FixedTerm.dueForRemoval([loan(endFor(2))], today), isEmpty);
    });
  });

  group('FixedTermGuesser', () {
    test('riconosce finanziamenti e rate', () {
      for (final n in [
        'Finanziamento iPhone',
        'Rata auto',
        'Rate divano',
        'Prestito Agos',
        'Mutuo casa',
        'Leasing',
        'Noleggio a lungo termine',
        'Compass',
        'Pay in 3 Amazon',
        'Cessione del quinto',
      ]) {
        expect(FixedTermGuesser.looksLikeTermExpense(n), isTrue, reason: n);
      }
    });

    test('non scatta su spese senza fine ne su parole simili', () {
      for (final n in ['Affitto', 'Netflix', 'Palestra', 'Pirata', 'Corate']) {
        expect(FixedTermGuesser.looksLikeTermExpense(n), isFalse, reason: n);
      }
    });
  });

  group('FixedExpense salvataggio', () {
    test('le voci vecchie (senza endDate) restano senza fine', () {
      final e = FixedExpense.fromMap({
        'id': '1',
        'name': 'Affitto',
        'amount': 600,
        'category': 'Casa',
      });
      expect(e.endDate, isNull);
      expect(e.endAskAfter, isNull);
    });

    test('andata e ritorno', () {
      final e = loan(DateTime(2027, 3, 9), snooze: DateTime(2027, 3, 12));
      final back = FixedExpense.fromMap(e.toMap());
      expect(back.endDate, DateTime(2027, 3, 9));
      expect(back.endAskAfter, DateTime(2027, 3, 12));
    });

    test('copyWith toglie la fine', () {
      final e = loan(DateTime(2027, 3, 9));
      expect(e.copyWith(clearEndDate: true).endDate, isNull);
    });
  });
}
