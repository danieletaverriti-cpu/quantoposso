import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'category_guesser.dart';

/// Quanti import gratuiti restano nel mese (con PRO sono illimitati).
class ImportUsage {
  ImportUsage._();
  static final ImportUsage instance = ImportUsage._();

  static const int freeMonthlyLimit = 2;

  String _monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/import_usage.txt');
  }

  Future<int> usedThisMonth() async {
    try {
      final f = await _file();
      if (!await f.exists()) return 0;
      final parts = (await f.readAsString()).trim().split(':');
      if (parts.length != 2) return 0;
      if (parts[0] != _monthKey(DateTime.now())) return 0;
      return int.tryParse(parts[1]) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> remainingFree() async {
    final used = await usedThisMonth();
    final left = freeMonthlyLimit - used;
    return left < 0 ? 0 : left;
  }

  Future<void> registerImport() async {
    try {
      final used = await usedThisMonth();
      final f = await _file();
      await f.writeAsString('${_monthKey(DateTime.now())}:${used + 1}', flush: true);
    } catch (_) {}
  }
}

/// Toglie dal testo tutto cio' che identifica una persona o un conto
/// (IBAN, numeri di carta, telefoni, email, nomi dopo "a favore di"...)
/// PRIMA di mandarlo all'AI. Resta solo il nome dell'esercente.
class ImportRedactor {
  static String clean(String raw) {
    var s = raw;

    // Email
    s = s.replaceAll(RegExp(r'\S+@\S+\.\S+'), ' ');

    // IBAN (anche con spazi)
    s = s.replaceAll(
      RegExp(r'\b[A-Za-z]{2}\d{2}(?:\s?[A-Za-z0-9]{4}){2,7}\s?[A-Za-z0-9]{1,4}\b'),
      ' ',
    );
    s = s.replaceAll(RegExp(r'\b[A-Za-z]{2}\d{2}[A-Za-z0-9]{11,30}\b'), ' ');

    // Carte mascherate: ****1234, XXXX 1234
    s = s.replaceAll(RegExp(r'[*xX•]{2,}\s?\d{2,}'), ' ');

    // Telefoni
    s = s.replaceAll(RegExp(r'\+?\d[\d \-]{7,}\d'), ' ');

    // Nomi di persone dopo le parole che li introducono
    s = s.replaceAll(
      RegExp(
        r'(a favore di|beneficiario|ordinante|disposto da|mittente|intestatario|nome)\s*:?\s*\S+(\s+\S+){0,2}',
        caseSensitive: false,
      ),
      ' ',
    );

    // Date e orari scritti nella descrizione
    s = s.replaceAll(RegExp(r'\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b'), ' ');
    s = s.replaceAll(RegExp(r'\b\d{1,2}:\d{2}\b'), ' ');

    // Numeri lunghi (riferimenti, CRO, numeri carta)
    s = s.replaceAll(RegExp(r'\b\d{5,}\b'), ' ');

    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > 60) s = s.substring(0, 60).trim();
    return s;
  }
}

class ImportClassifier {
  static const List<String> _savingsWords = [
    'salvadanaio',
    'accantonamento',
    'accantona',
    'risparmio',
    'risparmi',
    'vault',
    'obiettivo',
    'giroconto',
    'girofondi',
    'trasferimento tra conti',
    'tra i miei conti',
    'a me stesso',
    'a se stesso',
    'conto deposito',
    'spaces',
  ];

  /// true se la descrizione sembra uno spostamento sui propri risparmi
  /// (salvadanaio, accantonamento, giroconto...): non e' una spesa.
  static bool looksSavings(String description) {
    final t = ' ${CategoryGuesser.normalize(description)} ';
    for (final w in _savingsWords) {
      if (t.contains(' $w ') || t.contains(' $w')) return true;
    }
    return false;
  }

  static String incomeCategory(String description) {
    final t = CategoryGuesser.normalize(description);
    if (t.contains('stipendio') ||
        t.contains('emolument') ||
        t.contains('retribuzion') ||
        t.contains('salary')) {
      return 'Stipendio';
    }
    if (t.contains('rimborso')) return 'Rimborso';
    if (t.contains('bonus') || t.contains('premio')) return 'Bonus';
    if (t.contains('straordinar')) return 'Straordinari';
    return 'Altro';
  }
}
