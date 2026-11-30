import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'category_guesser.dart';

/// Errore leggibile dall'utente (messaggio gia' in italiano).
class ImportException implements Exception {
  final String message;
  const ImportException(this.message);

  @override
  String toString() => message;
}

/// Una riga del file: data, descrizione e importo CON il segno del file.
class ImportLine {
  final DateTime date;
  final String description;
  final double amount;

  const ImportLine({
    required this.date,
    required this.description,
    required this.amount,
  });
}

class ImportTable {
  final List<ImportLine> lines;

  /// Righe ignorate (totali, intestazioni ripetute, righe vuote di importo).
  final int skipped;

  /// true se nel file c'e' almeno un importo negativo.
  final bool hasNegatives;

  /// true se entrate e uscite sono in due colonne separate.
  final bool separateColumns;

  const ImportTable({
    required this.lines,
    required this.skipped,
    required this.hasNegatives,
    required this.separateColumns,
  });
}

class _Cols {
  final int firstRow;
  final int date;
  final int? dateAlt;
  final int? amount;
  final int? out;
  final int? inn;
  final List<int> desc;

  const _Cols({
    required this.firstRow,
    required this.date,
    this.dateAlt,
    this.amount,
    this.out,
    this.inn,
    required this.desc,
  });
}

/// Legge estratti conto in Excel (.xlsx) o CSV, tutto sul telefono.
class ImportParser {
  static const int maxLines = 1500;

  // ------------------------------------------------------------------
  // Punto d'ingresso
  // ------------------------------------------------------------------

  static ImportTable parseFile(String fileName, Uint8List bytes) {
    final lower = fileName.toLowerCase();

    if (lower.endsWith('.xlsx') || lower.endsWith('.xlsm')) {
      final tables = xlsxToTables(bytes);
      ImportTable? best;
      ImportException? lastError;

      for (final t in tables) {
        try {
          final r = parseTable(t);
          if (best == null || r.lines.length > best.lines.length) best = r;
        } on ImportException catch (e) {
          lastError = e;
        }
      }

      if (best == null) {
        throw lastError ??
            const ImportException('Nessun movimento trovato nel file.');
      }
      if (best.lines.isEmpty) {
        throw const ImportException('Nessun movimento trovato nel file.');
      }
      return best;
    }

    if (lower.endsWith('.xls')) {
      throw const ImportException(
        'Il vecchio formato .xls non è supportato. In Excel scegli '
        '"Salva con nome" e poi .xlsx oppure CSV.',
      );
    }

    if (lower.endsWith('.csv') || lower.endsWith('.txt')) {
      String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        text = latin1.decode(bytes);
      }
      final r = parseTable(parseCsv(text));
      if (r.lines.isEmpty) {
        throw const ImportException('Nessun movimento trovato nel file.');
      }
      return r;
    }

    throw const ImportException('Formato non supportato. Usa un file .xlsx o .csv.');
  }

  // ------------------------------------------------------------------
  // CSV
  // ------------------------------------------------------------------

  static List<List<String>> parseCsv(String input) {
    var text = input;
    if (text.startsWith('﻿')) text = text.substring(1);

    final delim = _detectDelimiter(text);
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;

    void endCell() {
      row.add(cell.toString());
      cell.clear();
    }

    void endRow() {
      endCell();
      rows.add(row);
      row = <String>[];
    }

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];

      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
        continue;
      }

      if (ch == '"') {
        inQuotes = true;
      } else if (ch == delim) {
        endCell();
      } else if (ch == '\n') {
        endRow();
      } else if (ch == '\r') {
        // si ignora: il \n chiude la riga
      } else {
        cell.write(ch);
      }
    }

    if (cell.isNotEmpty || row.isNotEmpty) endRow();

    return rows;
  }

  static String _detectDelimiter(String text) {
    final counts = {';': 0, ',': 0, '\t': 0};
    var lines = 0;
    var inQuotes = false;

    for (var i = 0; i < text.length && lines < 6; i++) {
      final ch = text[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == '\n') {
          lines++;
        } else if (counts.containsKey(ch)) {
          counts[ch] = counts[ch]! + 1;
        }
      }
    }

    var best = ';';
    var bestCount = counts[';']!;
    for (final d in const [',', '\t']) {
      if (counts[d]! > bestCount) {
        best = d;
        bestCount = counts[d]!;
      }
    }
    return best;
  }

  // ------------------------------------------------------------------
  // XLSX (zip + xml, senza librerie Excel)
  // ------------------------------------------------------------------

  static List<List<List<String>>> xlsxToTables(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);

      ArchiveFile? file(String name) {
        for (final f in archive.files) {
          if (f.name == name) return f;
        }
        return null;
      }

      String read(ArchiveFile f) =>
          utf8.decode(f.content as List<int>, allowMalformed: true);

      // Testi condivisi
      final shared = <String>[];
      final ss = file('xl/sharedStrings.xml');
      if (ss != null) {
        final doc = XmlDocument.parse(read(ss));
        for (final si in doc.findAllElements('si')) {
          shared.add(si.findAllElements('t').map((t) => t.innerText).join());
        }
      }

      // Quali stili sono date
      final dateXf = <bool>[];
      final st = file('xl/styles.xml');
      if (st != null) {
        final doc = XmlDocument.parse(read(st));
        final custom = <int, String>{};
        for (final n in doc.findAllElements('numFmt')) {
          final id = int.tryParse(n.getAttribute('numFmtId') ?? '');
          if (id != null) custom[id] = n.getAttribute('formatCode') ?? '';
        }
        final xfsList = doc.findAllElements('cellXfs').toList();
        if (xfsList.isNotEmpty) {
          for (final xf in xfsList.first.findElements('xf')) {
            final id = int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0;
            dateXf.add(_isDateFormat(id, custom[id]));
          }
        }
      }

      final sheets = archive.files
          .where((f) =>
              f.isFile &&
              RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name))
          .toList()
        ..sort((a, b) {
          final byLen = a.name.length.compareTo(b.name.length);
          return byLen != 0 ? byLen : a.name.compareTo(b.name);
        });

      if (sheets.isEmpty) {
        throw const ImportException('Il file Excel non contiene fogli leggibili.');
      }

      String two(int n) => n.toString().padLeft(2, '0');

      final tables = <List<List<String>>>[];

      for (final sheet in sheets) {
        final doc = XmlDocument.parse(read(sheet));
        final table = <List<String>>[];

        for (final rowEl in doc.findAllElements('row')) {
          final cells = <int, String>{};
          var maxCol = -1;
          var auto = 0;

          for (final c in rowEl.findElements('c')) {
            final ref = c.getAttribute('r');
            final col = ref != null ? _colIndex(ref) : auto;
            auto = col + 1;

            final t = c.getAttribute('t');
            final s = int.tryParse(c.getAttribute('s') ?? '');
            final v = c.getElement('v')?.innerText;
            var value = '';

            if (t == 's') {
              final i = int.tryParse(v ?? '');
              if (i != null && i >= 0 && i < shared.length) value = shared[i];
            } else if (t == 'inlineStr') {
              value = c.findAllElements('t').map((e) => e.innerText).join();
            } else if (t == 'str' || t == 'd' || t == 'b') {
              value = v ?? '';
            } else if (t == 'e') {
              value = '';
            } else if (v != null && v.isNotEmpty) {
              final n = double.tryParse(v);
              if (n == null) {
                value = v;
              } else if (s != null && s < dateXf.length && dateXf[s]) {
                final d = DateTime.utc(1899, 12, 30).add(Duration(days: n.floor()));
                value = '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
              } else {
                value = n.toStringAsFixed(2).replaceAll('.', ',');
              }
            }

            if (col < 0) continue;
            cells[col] = value;
            if (col > maxCol) maxCol = col;
          }

          table.add(List<String>.generate(maxCol + 1, (i) => cells[i] ?? ''));
        }

        tables.add(table);
      }

      return tables;
    } on ImportException {
      rethrow;
    } catch (_) {
      throw const ImportException(
        'Non riesco a leggere questo file Excel. Prova a salvarlo di nuovo come .xlsx o come CSV.',
      );
    }
  }

  static bool _isDateFormat(int id, String? code) {
    if ((id >= 14 && id <= 22) || (id >= 45 && id <= 47)) return true;
    if (code == null) return false;
    final c = code
        .toLowerCase()
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '');
    return RegExp(r'[dy]').hasMatch(c);
  }

  static int _colIndex(String ref) {
    var n = 0;
    for (final u in ref.toUpperCase().codeUnits) {
      if (u >= 65 && u <= 90) {
        n = n * 26 + (u - 64);
      } else {
        break;
      }
    }
    return n - 1;
  }

  // ------------------------------------------------------------------
  // Tabella -> righe
  // ------------------------------------------------------------------

  static ImportTable parseTable(List<List<String>> table) {
    final cols = _findColumns(table);
    if (cols == null) {
      throw const ImportException(
        'Non riesco a riconoscere le colonne (data, descrizione, importo). '
        'Controlla che il file sia un estratto conto con una riga di intestazione.',
      );
    }

    final lines = <ImportLine>[];
    var skipped = 0;
    var hasNeg = false;

    for (var r = cols.firstRow; r < table.length; r++) {
      final row = table[r];
      if (row.every((c) => c.trim().isEmpty)) continue;

      String at(int? i) =>
          (i == null || i < 0 || i >= row.length) ? '' : row[i].trim();

      final date = parseDate(at(cols.date)) ??
          (cols.dateAlt == null ? null : parseDate(at(cols.dateAlt)));
      if (date == null) {
        skipped++;
        continue;
      }

      double? amount;
      if (cols.amount != null) {
        amount = parseAmount(at(cols.amount));
      } else {
        final o = parseAmount(at(cols.out));
        final i = parseAmount(at(cols.inn));
        if (o != null && o != 0) {
          amount = -o.abs();
        } else if (i != null && i != 0) {
          amount = i.abs();
        }
      }
      if (amount == null || amount == 0) {
        skipped++;
        continue;
      }

      final seen = <String>{};
      final parts = <String>[];
      for (final c in cols.desc) {
        final s = at(c);
        if (s.isNotEmpty && seen.add(s)) parts.add(s);
      }

      if (amount < 0) hasNeg = true;

      lines.add(ImportLine(
        date: date,
        description: parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim(),
        amount: amount,
      ));
    }

    if (lines.length > maxLines) {
      throw const ImportException(
        'Il file ha troppi movimenti (massimo 1500). Dividilo per periodo e importalo in più volte.',
      );
    }

    return ImportTable(
      lines: lines,
      skipped: skipped,
      hasNegatives: hasNeg,
      separateColumns: cols.amount == null,
    );
  }

  static String _norm(String s) => CategoryGuesser.normalize(s);

  static _Cols? _findColumns(List<List<String>> table) {
    // 1) Riga di intestazione nelle prime 40 righe.
    final limit = table.length < 40 ? table.length : 40;

    for (var r = 0; r < limit; r++) {
      final row = table[r];
      int? date;
      int? dateAlt;
      int? amount;
      int? out;
      int? inn;
      final desc = <int>[];

      for (var c = 0; c < row.length; c++) {
        final h = _norm(row[c]);
        if (h.isEmpty) continue;
        final tokens = h.split(' ');

        if (h.contains('data') || tokens.contains('date')) {
          if (h.contains('valuta')) {
            dateAlt ??= c;
          } else {
            date ??= c;
          }
        } else if (h.contains('uscit') ||
            h.contains('addebit') ||
            h.contains('debit') ||
            tokens.contains('dare')) {
          out ??= c;
        } else if (h.contains('entrat') ||
            h.contains('accredit') ||
            h.contains('credit') ||
            tokens.contains('avere')) {
          inn ??= c;
        } else if (h.contains('saldo') || h.contains('balance')) {
          // il saldo non serve
        } else if (h.contains('importo') ||
            h.contains('amount') ||
            h.contains('ammontare') ||
            h.contains('totale') ||
            h.contains('cifra')) {
          amount ??= c;
        } else if (h.contains('descrizione') ||
            h.contains('causale') ||
            h.contains('dettagl') ||
            h.contains('description') ||
            h.contains('beneficiario') ||
            h.contains('esercente') ||
            h.contains('merchant') ||
            h.contains('movimento') ||
            h.contains('operazione') ||
            h.contains('controparte') ||
            h.contains('titolo') ||
            h == 'nota' ||
            h == 'note' ||
            h == 'nome') {
          desc.add(c);
        }
      }

      date ??= dateAlt;
      final hasMoney = amount != null || out != null || inn != null;
      if (date == null || !hasMoney) continue;

      if (desc.isEmpty) {
        // Nessuna colonna descrizione: la prima colonna con testo.
        for (var c = 0; c < row.length; c++) {
          if (c == date || c == dateAlt || c == amount || c == out || c == inn) {
            continue;
          }
          if (_norm(row[c]).contains('saldo')) continue;
          desc.add(c);
          break;
        }
      }

      return _Cols(
        firstRow: r + 1,
        date: date,
        dateAlt: dateAlt == date ? null : dateAlt,
        amount: amount,
        out: amount == null ? out : null,
        inn: amount == null ? inn : null,
        desc: desc,
      );
    }

    // 2) Senza intestazione: si guarda cosa c'e' nelle colonne.
    final sample = table.take(30).toList();
    var width = 0;
    for (final r in sample) {
      if (r.length > width) width = r.length;
    }
    if (width < 2) return null;

    final dateCount = List<int>.filled(width, 0);
    final amountCount = List<int>.filled(width, 0);
    final decimalCount = List<int>.filled(width, 0);
    final textLen = List<int>.filled(width, 0);

    for (final r in sample) {
      for (var c = 0; c < r.length; c++) {
        final s = r[c].trim();
        if (s.isEmpty) continue;
        if (parseDate(s) != null && RegExp(r'[/\-.]').hasMatch(s)) {
          dateCount[c]++;
        } else if (parseAmount(s) != null) {
          amountCount[c]++;
          if (RegExp(r'[.,]\d{1,2}$').hasMatch(s)) decimalCount[c]++;
        } else {
          textLen[c] += s.length;
        }
      }
    }

    var dateCol = -1;
    var best = 2;
    for (var c = 0; c < width; c++) {
      if (dateCount[c] > best) {
        best = dateCount[c];
        dateCol = c;
      }
    }
    if (dateCol < 0) return null;

    var amountCol = -1;
    for (var c = 0; c < width; c++) {
      if (c == dateCol) continue;
      if (amountCount[c] >= 3 && decimalCount[c] * 2 >= amountCount[c]) {
        amountCol = c;
        break;
      }
    }
    if (amountCol < 0) return null;

    var descCol = -1;
    var bestLen = 0;
    for (var c = 0; c < width; c++) {
      if (c == dateCol || c == amountCol) continue;
      if (textLen[c] > bestLen) {
        bestLen = textLen[c];
        descCol = c;
      }
    }

    return _Cols(
      firstRow: 0,
      date: dateCol,
      amount: amountCol,
      desc: descCol < 0 ? <int>[] : <int>[descCol],
    );
  }

  // ------------------------------------------------------------------
  // Numeri e date
  // ------------------------------------------------------------------

  /// "1.234,56", "-12,50", "12,50 EUR", "(12,50)", "12.5" -> numero.
  static double? parseAmount(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return null;

    var neg = false;

    if (s.startsWith('(') && s.endsWith(')')) {
      neg = true;
      s = s.substring(1, s.length - 1);
    }

    s = s
        .replaceAll(RegExp(r'EUR|Euro|euro|eur'), '')
        .replaceAll(RegExp(r'[€$£\s ]'), '');

    if (s.startsWith('+')) s = s.substring(1);
    if (s.startsWith('-') || s.startsWith('−')) {
      neg = !neg;
      s = s.substring(1);
    }
    if (s.endsWith('-') || s.endsWith('−')) {
      neg = !neg;
      s = s.substring(0, s.length - 1);
    }

    if (s.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(s)) return null;

    final lastDot = s.lastIndexOf('.');
    final lastComma = s.lastIndexOf(',');
    var normalized = s;

    if (lastDot >= 0 && lastComma >= 0) {
      if (lastComma > lastDot) {
        normalized = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        normalized = s.replaceAll(',', '');
      }
    } else if (lastComma >= 0) {
      final commas = ','.allMatches(s).length;
      normalized = commas == 1 ? s.replaceAll(',', '.') : s.replaceAll(',', '');
    } else if (lastDot >= 0) {
      final dots = '.'.allMatches(s).length;
      final after = s.length - lastDot - 1;
      if (dots > 1 || after == 3) {
        normalized = s.replaceAll('.', '');
      }
    }

    final v = double.tryParse(normalized);
    if (v == null) return null;
    return neg ? -v : v;
  }

  /// "15/01/2026", "15-01-26", "2026-01-15", "15.01.2026 10:30", seriale Excel.
  static DateTime? parseDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    // Numero seriale di Excel
    final serial = s.replaceAll(',', '.');
    if (RegExp(r'^\d+(\.\d+)?$').hasMatch(serial)) {
      final n = double.tryParse(serial);
      if (n != null && n >= 20000 && n <= 80000) {
        final d = DateTime.utc(1899, 12, 30).add(Duration(days: n.floor()));
        return DateTime(d.year, d.month, d.day);
      }
      return null;
    }

    final first = s.split(RegExp(r'[ T]')).first;

    var m = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})$').firstMatch(first);
    if (m != null) {
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      return _safeDate(y, int.parse(m.group(2)!), int.parse(m.group(1)!));
    }

    m = RegExp(r'^(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})$').firstMatch(first);
    if (m != null) {
      return _safeDate(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    }

    return null;
  }

  static DateTime? _safeDate(int y, int m, int d) {
    if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    if (dt.month != m || dt.day != d) return null;
    return dt;
  }
}
