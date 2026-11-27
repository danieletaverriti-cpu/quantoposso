import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/salary_cycle.dart';

void main() {
  Income inc(
    DateTime date, {
    String category = 'Stipendio',
    double amount = 1500,
  }) {
    return Income(
      id: '${date.toIso8601String()}-$category',
      amount: amount,
      category: category,
      date: date,
      note: '',
    );
  }

  group('SalaryCycleService.latestCycleStart (regola dei 20 giorni)', () {
    test('nessuno stipendio: null', () {
      expect(SalaryCycleService.latestCycleStart(const []), isNull);
    });

    test('un solo stipendio: il ciclo parte da quella data', () {
      final r = SalaryCycleService.latestCycleStart([inc(DateTime(2026, 11, 10))]);
      expect(r, DateTime(2026, 11, 10));
    });

    test('secondo stipendio dopo 17 giorni (10/11 e 27/11): non riavvia il ciclo', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 11, 27)),
      ]);
      expect(r, DateTime(2026, 11, 10));
    });

    test('stipendio del mese dopo (10/11 e 10/12): nuovo ciclo dal 10/12', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 12, 10)),
      ]);
      expect(r, DateTime(2026, 12, 10));
    });

    test('stipendio in anticipo (10/11 e 5/12, 25 giorni): nuovo ciclo dal 5/12', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 12, 5)),
      ]);
      expect(r, DateTime(2026, 12, 5));
    });

    test('l\'ordine di inserimento non conta', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 27)),
        inc(DateTime(2026, 11, 10)),
      ]);
      expect(r, DateTime(2026, 11, 10));
    });

    test('uno stipendio vecchio inserito dopo non sposta il ciclo', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 10, 10)),
        inc(DateTime(2026, 11, 27)),
      ]);
      expect(r, DateTime(2026, 11, 10));
    });

    test('19 giorni: ignorato. 20 giorni: nuovo ciclo', () {
      final base = DateTime(2026, 11, 10);

      final dopo19 = SalaryCycleService.latestCycleStart([
        inc(base),
        inc(DateTime(2026, 11, 29)),
      ]);
      expect(dopo19, DateTime(2026, 11, 10));

      final dopo20 = SalaryCycleService.latestCycleStart([
        inc(base),
        inc(DateTime(2026, 11, 30)),
      ]);
      expect(dopo20, DateTime(2026, 11, 30));
    });

    test('20 giorni a cavallo del cambio ora legale (10/03 e 30/03) contano 20', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 3, 10)),
        inc(DateTime(2026, 3, 30)),
      ]);
      expect(r, DateTime(2026, 3, 30));
    });

    test('le altre categorie (Bonus) non contano', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 12, 10), category: 'Bonus'),
      ]);
      expect(r, DateTime(2026, 11, 10));

      final soloBonus = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10), category: 'Bonus'),
      ]);
      expect(soloBonus, isNull);
    });

    test('l\'orario viene ignorato', () {
      final r = SalaryCycleService.latestCycleStart([
        inc(DateTime(2026, 11, 10, 23, 59)),
      ]);
      expect(r, DateTime(2026, 11, 10));
    });

    test('eliminare lo stipendio di prova riporta al precedente', () {
      final tutti = [
        inc(DateTime(2026, 11, 10)),
        inc(DateTime(2026, 11, 27)),
      ];
      final senzaProva = tutti.where((i) => i.date.day != 27).toList();

      expect(SalaryCycleService.latestCycleStart(senzaProva), DateTime(2026, 11, 10));
    });
  });

  group('SalaryCycleService.estimateCycle', () {
    test('ciclo reale dal 10/11: finisce il 9/12', () {
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 11, 27),
        paydayDay: 10,
        lastSalaryDateIso: DateTime(2026, 11, 10).toIso8601String(),
        useRealSalaryCycle: true,
      );
      expect(c.start, DateTime(2026, 11, 10));
      expect(c.end, DateTime(2026, 12, 9));
      expect(c.isEstimated, isFalse);
    });

    test('ciclo stimato con giorno di paga 10: dal 10/11 al 9/12', () {
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 11, 27),
        paydayDay: 10,
      );
      expect(c.start, DateTime(2026, 11, 10));
      expect(c.end, DateTime(2026, 12, 9));
      expect(c.isEstimated, isTrue);
    });

    test('prima del giorno di paga si e ancora nel ciclo del mese prima', () {
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 11, 5),
        paydayDay: 10,
      );
      expect(c.start, DateTime(2026, 10, 10));
      expect(c.end, DateTime(2026, 11, 9));
    });
  });

  group('giorni di calendario e ora legale', () {
    test('daysBetween: 20/03 -> 9/04 sono 20 giorni (cambio ora legale in mezzo)', () {
      expect(
        SalaryCycleService.daysBetween(DateTime(2026, 3, 20), DateTime(2026, 4, 9)),
        20,
      );
    });

    test('daysBetween: 10/10 -> 9/11 sono 30 giorni (cambio ora solare in mezzo)', () {
      expect(
        SalaryCycleService.daysBetween(DateTime(2026, 10, 10), DateTime(2026, 11, 9)),
        30,
      );
    });

    test('daysBetween: stesso giorno = 0, orario ignorato', () {
      expect(
        SalaryCycleService.daysBetween(
          DateTime(2026, 11, 27, 23, 59),
          DateTime(2026, 11, 27, 0, 1),
        ),
        0,
      );
    });

    test('addDays resta sempre a mezzanotte, anche a cavallo del cambio ora', () {
      expect(SalaryCycleService.addDays(DateTime(2026, 3, 28), 2), DateTime(2026, 3, 30));
      expect(SalaryCycleService.addDays(DateTime(2026, 10, 24), 2), DateTime(2026, 10, 26));
      expect(SalaryCycleService.addDays(DateTime(2026, 3, 30), -1), DateTime(2026, 3, 29));
      expect(SalaryCycleService.addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
    });

    test('ciclo 10/03 -> 9/04: 31 giorni totali, 21 rimasti dal 20/03', () {
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 3, 20),
        paydayDay: 10,
        lastSalaryDateIso: DateTime(2026, 3, 10).toIso8601String(),
        useRealSalaryCycle: true,
      );
      expect(c.start, DateTime(2026, 3, 10));
      expect(c.end, DateTime(2026, 4, 9));

      expect(SalaryCycleService.daysBetween(c.start, c.end) + 1, 31);
      expect(SalaryCycleService.daysBetween(DateTime(2026, 3, 20), c.end) + 1, 21);
    });

    test('ciclo 10/11 -> 9/12: 30 giorni totali, 13 rimasti dal 27/11', () {
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 11, 27),
        paydayDay: 10,
        lastSalaryDateIso: DateTime(2026, 11, 10).toIso8601String(),
        useRealSalaryCycle: true,
      );
      expect(SalaryCycleService.daysBetween(c.start, c.end) + 1, 30);
      expect(SalaryCycleService.daysBetween(DateTime(2026, 11, 27), c.end) + 1, 13);
    });

    test('giorno di paga 30 con prossimo ciclo il 30/03: il ciclo finisce il 29/03 a mezzanotte', () {
      // Prima della correzione finiva il 28/03 alle 23:00 (giorno sbagliato).
      final c = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 3, 2),
        paydayDay: 30,
      );
      expect(c.start, DateTime(2026, 2, 28));
      expect(c.end, DateTime(2026, 3, 29));
    });
  });

  group('giorno di paga 29, 30, 31 nei mesi corti', () {
    SalaryCycleRange stima(DateTime oggi, int giorno) =>
        SalaryCycleService.estimateCycle(today: oggi, paydayDay: giorno);

    test('giorno 31, oggi 28/02: e il giorno di paga, il ciclo parte oggi', () {
      final c = stima(DateTime(2026, 2, 28), 31);
      expect(c.start, DateTime(2026, 2, 28));
      expect(c.end, DateTime(2026, 3, 30)); // il prossimo e il 31/03
    });

    test('giorno 31, oggi 30/04: il ciclo parte oggi e finisce il 30/05', () {
      final c = stima(DateTime(2026, 4, 30), 31);
      expect(c.start, DateTime(2026, 4, 30));
      expect(c.end, DateTime(2026, 5, 30));
    });

    test('giorno 31, oggi 31/03: ciclo 31/03 - 29/04', () {
      final c = stima(DateTime(2026, 3, 31), 31);
      expect(c.start, DateTime(2026, 3, 31));
      expect(c.end, DateTime(2026, 4, 29));
    });

    test('giorno 31, oggi 15/03: il ciclo e partito il 28/02 e dura fino al 30/03', () {
      final c = stima(DateTime(2026, 3, 15), 31);
      expect(c.start, DateTime(2026, 2, 28));
      expect(c.end, DateTime(2026, 3, 30));
    });

    test('ciclo reale partito il 31/01: finisce il 27/02, poi riparte il 28/02', () {
      final iso = DateTime(2026, 1, 31).toIso8601String();

      final dentro = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 2, 15),
        paydayDay: 31,
        lastSalaryDateIso: iso,
        useRealSalaryCycle: true,
      );
      expect(dentro.start, DateTime(2026, 1, 31));
      expect(dentro.end, DateTime(2026, 2, 27));

      final dopo = SalaryCycleService.estimateCycle(
        today: DateTime(2026, 2, 28),
        paydayDay: 31,
        lastSalaryDateIso: iso,
        useRealSalaryCycle: true,
      );
      expect(dopo.start, DateTime(2026, 2, 28));
      expect(dopo.end, DateTime(2026, 3, 30));
    });

    test('i cicli consecutivi con giorno 31 non lasciano buchi ne si sovrappongono', () {
      var oggi = DateTime(2026, 1, 15);
      DateTime? fineStorica;

      for (var i = 0; i < 14; i++) {
        final c = stima(oggi, 31);
        if (fineStorica != null) {
          expect(c.start, SalaryCycleService.addDays(fineStorica, 1));
        }
        fineStorica = c.end;
        oggi = SalaryCycleService.addDays(c.end, 1);
      }
    });

    test('per ogni giorno di paga e ogni giorno del 2026 il ciclo contiene oggi e dura 28-31 giorni', () {
      final problemi = <String>[];

      for (var giorno = 1; giorno <= 31; giorno++) {
        var d = DateTime(2026, 1, 1);
        while (d.year == 2026) {
          final c = stima(d, giorno);
          final contiene = !d.isBefore(c.start) && !d.isAfter(c.end);
          final durata = SalaryCycleService.daysBetween(c.start, c.end) + 1;
          if (!contiene || durata < 28 || durata > 31) {
            problemi.add('paga $giorno, oggi $d -> ${c.start} / ${c.end}');
          }
          d = SalaryCycleService.addDays(d, 1);
        }
      }

      expect(problemi, isEmpty);
    });
  });
}
