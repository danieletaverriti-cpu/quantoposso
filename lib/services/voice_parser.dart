/// Trasforma una frase detta a voce ("speso 15 euro a padel") in una spesa
/// o entrata. Funziona tutta sul telefono, senza rete.
///
/// Se non trova un importo sicuro restituisce amount = null: l'app lo dice
/// all'utente invece di inventarlo.
class VoiceParseResult {
  final double? amount;
  final String note;
  final bool isIncome;
  final DateTime date;

  const VoiceParseResult({
    required this.amount,
    required this.note,
    required this.isIncome,
    required this.date,
  });
}

class VoiceParser {
  VoiceParser._();

  // ---------------------------------------------------------------------
  // Numeri a parole
  // ---------------------------------------------------------------------

  static const Map<String, int> _words = {
    'uno': 1,
    'due': 2,
    'tre': 3,
    'tré': 3,
    'quattro': 4,
    'cinque': 5,
    'sei': 6,
    'sette': 7,
    'otto': 8,
    'nove': 9,
    'dieci': 10,
    'undici': 11,
    'dodici': 12,
    'tredici': 13,
    'quattordici': 14,
    'quindici': 15,
    'sedici': 16,
    'diciassette': 17,
    'diciotto': 18,
    'diciannove': 19,
    'venti': 20,
    'vent': 20,
    'trenta': 30,
    'trent': 30,
    'quaranta': 40,
    'quarant': 40,
    'cinquanta': 50,
    'cinquant': 50,
    'sessanta': 60,
    'sessant': 60,
    'settanta': 70,
    'settant': 70,
    'ottanta': 80,
    'ottant': 80,
    'novanta': 90,
    'novant': 90,
    'cento': 100,
    'cent': 100,
    'mille': 1000,
    'mila': 1000,
  };

  static final List<String> _wordKeys = (_words.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length)));

  /// "ventitré" -> [20, 3]; null se il token non e un numero a parole.
  static List<int>? _wordParts(String token) {
    var rest = token;
    final parts = <int>[];
    while (rest.isNotEmpty) {
      String? hit;
      for (final k in _wordKeys) {
        if (rest.startsWith(k)) {
          hit = k;
          break;
        }
      }
      if (hit == null) return null;
      parts.add(_words[hit]!);
      rest = rest.substring(hit.length);
    }
    return parts.isEmpty ? null : parts;
  }

  static int _combine(List<int> parts) {
    var total = 0;
    var cur = 0;
    for (final p in parts) {
      if (p == 1000) {
        total += (cur == 0 ? 1 : cur) * 1000;
        cur = 0;
      } else if (p == 100) {
        cur = (cur == 0 ? 1 : cur) * 100;
      } else {
        cur += p;
      }
    }
    return total + cur;
  }

  static String _clean(String t) =>
      t.toLowerCase().replaceAll(RegExp(r'[^a-zàèéìòù0-9€]'), '');

  static bool _isEuro(String t) {
    final c = _clean(t);
    return c == 'euro' || c == 'euri' || c == 'eur' || c == '€';
  }

  /// Valore di un gruppo di token numerici consecutivi che parte da [start].
  /// Restituisce (valore, token consumati) oppure null.
  static (int, int)? _wordRun(List<String> tokens, int start) {
    final parts = <int>[];
    var i = start;
    while (i < tokens.length) {
      final p = _wordParts(_clean(tokens[i]));
      if (p == null) break;
      parts.addAll(p);
      i++;
    }
    if (parts.isEmpty) return null;
    return (_combine(parts), i - start);
  }

  /// Sostituisce "quindici euro" con "15 euro" e "dodici e cinquanta euro"
  /// con "12,50 euro". I numeri a parole senza "euro" restano come sono:
  /// "due caffe" non deve diventare un importo.
  static String _wordsToDigits(String text) {
    final tokens = text.trim().split(RegExp(r'\s+'));
    final out = <String>[];
    var i = 0;

    while (i < tokens.length) {
      final run = _wordRun(tokens, i);
      if (run == null) {
        out.add(tokens[i]);
        i++;
        continue;
      }

      final value = run.$1;
      var next = i + run.$2;

      // "dodici e cinquanta euro"
      if (next < tokens.length && _clean(tokens[next]) == 'e') {
        final run2 = _wordRun(tokens, next + 1);
        if (run2 != null) {
          final after = next + 1 + run2.$2;
          if (after < tokens.length &&
              _isEuro(tokens[after]) &&
              run2.$1 > 0 &&
              run2.$1 < 100) {
            final cents = run2.$1.toString().padLeft(2, '0');
            out.add('$value,$cents');
            out.add('euro');
            i = after + 1;
            continue;
          }
        }
      }

      // "quindici euro" (+ eventuali "e cinquanta" / "cinquanta")
      if (next < tokens.length && _isEuro(tokens[next])) {
        out.add(value.toString());
        out.add('euro');
        next++;

        var j = next;
        if (j < tokens.length && _clean(tokens[j]) == 'e') j++;
        final run2 = _wordRun(tokens, j);
        if (run2 != null && run2.$1 > 0 && run2.$1 < 100) {
          out.add('e');
          out.add(run2.$1.toString());
          next = j + run2.$2;
        }
        i = next;
        continue;
      }

      // numero a parole senza "euro": lascio le parole
      for (var k = 0; k < run.$2; k++) {
        out.add(tokens[i + k]);
      }
      i += run.$2;
    }

    return out.join(' ');
  }

  // ---------------------------------------------------------------------
  // Importo
  // ---------------------------------------------------------------------

  static const String _num =
      r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)';

  static final RegExp _withEuro = RegExp(
    _num + r'\s*(?:€|(?:euro|euri|eur)(?![a-zà-ù]))(?:\s*e?\s*(\d{1,2})(?![\d.,]))?',
    caseSensitive: false,
  );
  static final RegExp _euroFirst = RegExp(
    r'€\s*' + _num,
  );
  static final RegExp _eNumber = RegExp(
    r'(?<![\d.,])(\d+)\s+e\s+(\d{1,2})(?![\d.,])',
    caseSensitive: false,
  );
  static final RegExp _anyNumber = RegExp(_num);

  static double? _toDouble(String s) {
    var t = s.trim();
    if (t.contains('.') && t.contains(',')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
      t = t.replaceAll('.', '');
    } else {
      t = t.replaceAll(',', '.');
    }
    return double.tryParse(t);
  }

  static ({double amount, int start, int end})? _findAmount(String text) {
    final m1 = _withEuro.firstMatch(text);
    if (m1 != null) {
      final base = m1.group(1)!;
      var v = _toDouble(base);
      final cents = m1.group(2);
      final hasDecimal = RegExp(r'[.,]\d{1,2}$').hasMatch(base) &&
          !RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(base);
      if (v != null && cents != null && !hasDecimal) {
        v += int.parse(cents) / 100.0;
      }
      if (v != null && v > 0) {
        return (amount: v, start: m1.start, end: m1.end);
      }
    }

    final m2 = _euroFirst.firstMatch(text);
    if (m2 != null) {
      final v = _toDouble(m2.group(1)!);
      if (v != null && v > 0) {
        return (amount: v, start: m2.start, end: m2.end);
      }
    }

    final m3 = _eNumber.firstMatch(text);
    if (m3 != null) {
      final whole = int.parse(m3.group(1)!);
      final cents = int.parse(m3.group(2)!);
      final v = whole + cents / 100.0;
      if (v > 0) return (amount: v, start: m3.start, end: m3.end);
    }

    // Un solo numero in tutta la frase ("stipendio 1500", "padel 15").
    final all = _anyNumber.allMatches(text).toList();
    if (all.length == 1) {
      final v = _toDouble(all.first.group(1)!);
      if (v != null && v > 0) {
        return (amount: v, start: all.first.start, end: all.first.end);
      }
    }

    return null;
  }

  // ---------------------------------------------------------------------
  // Frase completa
  // ---------------------------------------------------------------------

  static const Set<String> _expenseVerbs = {
    'speso',
    'spesi',
    'pagato',
    'pagati',
    'pagata',
    'comprato',
    'comprati',
    'acquistato',
    'preso',
  };

  static const Set<String> _incomeTriggers = {
    'stipendio',
    'incassato',
    'incassati',
    'incasso',
    'entrata',
    'guadagnato',
    'guadagnati',
    'ricevuto',
    'ricevuti',
    'accreditato',
    'accreditati',
    'rimborso',
    'bonus',
    'straordinari',
    'straordinario',
  };

  /// Parole che spariscono dalla descrizione quando stanno ai bordi.
  static const Set<String> _fillers = {
    'ho',
    'hai',
    'abbiamo',
    'ha',
    'speso',
    'spesi',
    'pagato',
    'pagati',
    'pagata',
    'comprato',
    'comprati',
    'acquistato',
    'preso',
    'incassato',
    'incassati',
    'ricevuto',
    'ricevuti',
    'guadagnato',
    'guadagnati',
    'accreditato',
    'accreditati',
    'di',
    'a',
    'ad',
    'per',
    'da',
    'dal',
    'dalla',
    'il',
    'lo',
    'la',
    'le',
    'i',
    'gli',
    'l',
    'un',
    'una',
    'uno',
    'in',
    'al',
    'alla',
    'allo',
    'ai',
    'su',
    'con',
    'e',
    'euro',
    'euri',
    'eur',
    '€',
    'ieri',
    'oggi',
    'avantieri',
    'altroieri',
    'altro',
    'circa',
    'entrata',
    'spesa',
  };

  static VoiceParseResult parse(String raw, {DateTime? now}) {
    final today = now ?? DateTime.now();
    var text = raw.trim();
    var date = DateTime(today.year, today.month, today.day);

    // Data: ieri / l'altro ieri
    final lower = text.toLowerCase();
    if (RegExp(r"(l'altro\s*ieri|l’altro\s*ieri|altroieri|avantieri)")
        .hasMatch(lower)) {
      date = date.subtract(const Duration(days: 2));
    } else if (RegExp(r'\bieri\b').hasMatch(lower)) {
      date = date.subtract(const Duration(days: 1));
    }

    text = _wordsToDigits(text);
    final found = _findAmount(text);

    var rest = text;
    if (found != null) {
      rest = '${text.substring(0, found.start)} ${text.substring(found.end)}';
    }

    // Entrata o spesa
    final words = rest
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final lowers = words.map(_clean).toList();

    final hasExpenseVerb = lowers.any(_expenseVerbs.contains);
    final hasIncomeWord = lowers.any(_incomeTriggers.contains);
    final isIncome = hasIncomeWord && !hasExpenseVerb;

    // Descrizione: tolgo le parole "di servizio" ai bordi.
    // Le parole come "stipendio" o "bonus" restano, perche descrivono.
    var start = 0;
    var end = words.length;
    while (start < end && _fillers.contains(lowers[start])) {
      start++;
    }
    while (end > start && _fillers.contains(lowers[end - 1])) {
      end--;
    }

    var note = words.sublist(start, end).join(' ').trim();
    note = note.replaceAll(RegExp(r'[.,;:!?]+$'), '').trim();
    if (note.isNotEmpty) {
      note = note[0].toUpperCase() + note.substring(1);
    }

    return VoiceParseResult(
      amount: found?.amount,
      note: note,
      isIncome: isIncome,
      date: date,
    );
  }

  /// Categoria di un'entrata dalle parole della descrizione.
  static String incomeCategory(String note) {
    final n = note.toLowerCase();
    if (n.contains('stipendio')) return 'Stipendio';
    if (n.contains('straordinar')) return 'Straordinari';
    if (n.contains('bonus')) return 'Bonus';
    if (n.contains('rimborso')) return 'Rimborso';
    return 'Altro';
  }
}
