import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/services/import_parser.dart';
import 'package:quantoposso/services/import_service.dart';

void main() {
  group('ImportParser.parseAmount', () {
    test('formati italiani e con punto', () {
      expect(ImportParser.parseAmount('-12,50'), -12.5);
      expect(ImportParser.parseAmount('1.234,56'), 1234.56);
      expect(ImportParser.parseAmount('12.5'), 12.5);
      expect(ImportParser.parseAmount('(12,50)'), -12.5);
      expect(ImportParser.parseAmount('12,50 EUR'), 12.5);
      expect(ImportParser.parseAmount('1,234.56'), 1234.56);
      expect(ImportParser.parseAmount('12,5-'), -12.5);
      expect(ImportParser.parseAmount('abc'), isNull);
    });
  });

  group('ImportParser.parseDate', () {
    test('formati comuni', () {
      expect(ImportParser.parseDate('15/01/2026'), DateTime(2026, 1, 15));
      expect(ImportParser.parseDate('15-1-26'), DateTime(2026, 1, 15));
      expect(ImportParser.parseDate('2026-01-15'), DateTime(2026, 1, 15));
      expect(ImportParser.parseDate('15.01.2026 10:30'), DateTime(2026, 1, 15));
      expect(ImportParser.parseDate('31/02/2026'), isNull);
      expect(ImportParser.parseDate('Totale'), isNull);
    });
  });

  group('ImportParser.parseTable', () {
    test('CSV con punto e virgola e importo con segno', () {
      const csv = 'Data;Descrizione;Importo;Saldo\n'
          '15/01/2026;PAGAMENTO POS ESSELUNGA;-45,30;1.000,00\n'
          '16/01/2026;STIPENDIO GENNAIO;1.800,00;2.800,00\n'
          'Totale;;;\n';
      final t = ImportParser.parseTable(ImportParser.parseCsv(csv));
      expect(t.lines.length, 2);
      expect(t.lines[0].amount, -45.3);
      expect(t.lines[0].date, DateTime(2026, 1, 15));
      expect(t.lines[1].amount, 1800);
      expect(t.hasNegatives, isTrue);
      expect(t.skipped, 1);
    });

    test('colonne Dare e Avere separate', () {
      const csv = 'Data contabile;Causale;Dare;Avere\n'
          '10/02/2026;Bar Roma;3,50;\n'
          '11/02/2026;Rimborso;;20,00\n';
      final t = ImportParser.parseTable(ImportParser.parseCsv(csv));
      expect(t.separateColumns, isTrue);
      expect(t.lines[0].amount, -3.5);
      expect(t.lines[1].amount, 20);
    });

    test('senza colonne riconoscibili da errore leggibile', () {
      expect(
        () => ImportParser.parseTable([
          ['a', 'b'],
          ['c', 'd'],
        ]),
        throwsA(isA<ImportException>()),
      );
    });
  });

  group('Import: privacy e risparmi', () {
    test('toglie IBAN, nomi, numeri e carte', () {
      final c = ImportRedactor.clean(
        'BONIFICO A FAVORE DI MARIO ROSSI IT60X0542811101000000123456 CAUSALE AFFITTO',
      );
      expect(c.contains('MARIO'), isFalse);
      expect(c.contains('IT60'), isFalse);
      expect(c.contains('AFFITTO'), isTrue);
      expect(ImportRedactor.clean('POS ESSELUNGA CARTA ****1234'),
          isNot(contains('1234')));
    });

    test('riconosce gli spostamenti sui risparmi', () {
      expect(ImportClassifier.looksSavings('Giroconto verso Salvadanaio'), isTrue);
      expect(ImportClassifier.looksSavings('Accantonamento mensile'), isTrue);
      expect(ImportClassifier.looksSavings('PAGAMENTO POS ESSELUNGA'), isFalse);
    });
  });
}
