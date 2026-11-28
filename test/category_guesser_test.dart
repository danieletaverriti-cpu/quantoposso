import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/category_guesser.dart';

void main() {
  Expense exp(
    String note,
    String category,
    ExpenseImpact impact,
    DateTime date,
  ) {
    return Expense(
      id: '$note-$date',
      amount: 10,
      category: category,
      date: date,
      note: note,
      impact: impact,
    );
  }

  void atteso(
    String nota,
    String categoria,
    ExpenseImpact impatto,
  ) {
    final g = CategoryGuesser.guess(nota, const []);
    expect(g, isNotNull, reason: 'nessuna proposta per "$nota"');
    expect(g!.category, categoria, reason: 'categoria di "$nota"');
    expect(g.impact, impatto, reason: 'impatto di "$nota"');
    expect(g.fromHistory, isFalse);
  }

  group('parole chiave', () {
    test('bar e ristoranti pesano sulla giornata', () {
      atteso('Caffè al bar', 'Bar', ExpenseImpact.daily);
      atteso('Pizza con amici', 'Ristorante', ExpenseImpact.daily);
      atteso('cena', 'Ristorante', ExpenseImpact.daily);
    });

    test('la spesa al supermercato pesa sulla settimana', () {
      atteso('Esselunga', 'Spesa alimentare', ExpenseImpact.weekly);
      atteso('Spesa Coop', 'Spesa alimentare', ExpenseImpact.weekly);
    });

    test('benzina e settimanale, assicurazione e bollo auto sono straordinarie', () {
      atteso('benzina', 'Auto', ExpenseImpact.weekly);
      atteso('Assicurazione auto', 'Auto', ExpenseImpact.cycle);
      atteso('bollo auto', 'Auto', ExpenseImpact.cycle);
    });

    test('bollette, salute, viaggi e palestra pesano su tutto il ciclo', () {
      atteso('Bolletta della luce', 'Bollette', ExpenseImpact.cycle);
      atteso('dentista', 'Salute', ExpenseImpact.cycle);
      atteso('volo Ryanair', 'Viaggi', ExpenseImpact.cycle);
      atteso('palestra', 'Sport', ExpenseImpact.cycle);
    });

    test('svago e trasporti sono giornalieri', () {
      atteso('Netflix', 'Svago', ExpenseImpact.daily);
      atteso('Cinema stasera', 'Svago', ExpenseImpact.daily);
      atteso('Uber', 'Trasporti', ExpenseImpact.daily);
    });

    test('maiuscole e accenti non contano', () {
      atteso('CAFFÈ', 'Bar', ExpenseImpact.daily);
      atteso('caffe', 'Bar', ExpenseImpact.daily);
    });

    test('inizio di parola: "pizzeria" e "caffetteria" si riconoscono', () {
      atteso('pizzeria', 'Ristorante', ExpenseImpact.daily);
      atteso('caffetteria', 'Bar', ExpenseImpact.daily);
    });

    test('le parole corte valgono solo intere: "barba" non e "bar"', () {
      expect(CategoryGuesser.guess('barba', const []), isNull);
    });

    test('vince la parola piu specifica: "bolletta casa" e una bolletta', () {
      atteso('bolletta casa', 'Bollette', ExpenseImpact.cycle);
    });

    test('"ricarica postepay" non e una bolletta, "bombolone" e un bar', () {
      expect(CategoryGuesser.guess('ricarica postepay a Marco', const []), isNull);
      atteso('bombolone con crema', 'Bar', ExpenseImpact.daily);
    });

    test('note sconosciute, vuote o troppo corte: nessuna proposta', () {
      expect(CategoryGuesser.guess('qualcosa di strano', const []), isNull);
      expect(CategoryGuesser.guess('', const []), isNull);
      expect(CategoryGuesser.guess('ab', const []), isNull);
      expect(CategoryGuesser.guess('   ', const []), isNull);
    });
  });

  group('abitudini dell\'utente', () {
    test('una nota gia usata vince sulle parole chiave', () {
      final storico = [
        exp('Pranzo ufficio', 'Bar', ExpenseImpact.weekly, DateTime(2026, 11, 1)),
      ];

      final g = CategoryGuesser.guess('pranzo ufficio', storico);

      expect(g, isNotNull);
      expect(g!.category, 'Bar');
      expect(g.impact, ExpenseImpact.weekly);
      expect(g.fromHistory, isTrue);
    });

    test('se la stessa nota e stata usata piu volte vince la piu recente', () {
      final storico = [
        exp('Pranzo ufficio', 'Bar', ExpenseImpact.weekly, DateTime(2026, 11, 1)),
        exp('Pranzo ufficio', 'Ristorante', ExpenseImpact.daily, DateTime(2026, 11, 10)),
        exp('Pranzo ufficio', 'Hobby', ExpenseImpact.cycle, DateTime(2026, 11, 5)),
      ];

      final g = CategoryGuesser.guess('Pranzo Ufficio!', storico);

      expect(g!.category, 'Ristorante');
      expect(g.impact, ExpenseImpact.daily);
    });

    test('una nota diversa non usa lo storico', () {
      final storico = [
        exp('Pranzo ufficio', 'Hobby', ExpenseImpact.cycle, DateTime(2026, 11, 1)),
      ];

      final g = CategoryGuesser.guess('pranzo', storico);

      expect(g!.category, 'Ristorante');
      expect(g.fromHistory, isFalse);
    });

    test('spese senza nota non confondono la ricerca', () {
      final storico = [
        exp('', 'Hobby', ExpenseImpact.cycle, DateTime(2026, 11, 1)),
      ];

      expect(CategoryGuesser.guess('   ', storico), isNull);
    });
  });

  group('normalize', () {
    test('minuscolo, senza accenti ne punteggiatura', () {
      expect(CategoryGuesser.normalize("  Caffè, all'Università!  "),
          'caffe all universita');
    });
  });
}
