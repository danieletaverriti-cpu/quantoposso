import '../data/models.dart';

/// Proposta di categoria e peso sul budget a partire dalla nota di una spesa.
class CategoryGuess {
  final String category;
  final ExpenseImpact impact;

  /// true = trovata nelle spese gia inserite dall'utente, false = parola chiave.
  final bool fromHistory;

  const CategoryGuess({
    required this.category,
    required this.impact,
    this.fromHistory = false,
  });
}

class _Rule {
  final String category;
  final ExpenseImpact impact;
  final List<String> keywords;

  const _Rule(this.category, this.impact, this.keywords);
}

/// Indovina categoria e impatto, tutto in locale (nessun dato esce dal telefono).
///
/// Ordine: 1) una spesa passata con la stessa nota (le abitudini dell'utente
/// vincono sempre); 2) parole chiave italiane; 3) niente (null).
class CategoryGuesser {
  static const int _minLength = 3;

  /// Le parole di almeno questa lunghezza valgono anche come inizio di
  /// parola ("caffe" riconosce "caffetteria"); le piu corte solo intere
  /// ("bar" non deve riconoscere "barba").
  static const int _prefixMinLength = 5;

  static const _d = ExpenseImpact.daily;
  static const _w = ExpenseImpact.weekly;
  static const _c = ExpenseImpact.cycle;

  static const List<_Rule> _rules = [
    _Rule('Spesa alimentare', _w, [
      'spesa', 'supermercato', 'esselunga', 'coop', 'conad', 'lidl',
      'eurospin', 'carrefour', 'md', 'pam', 'penny', 'aldi', 'iper',
      'ipercoop', 'bennet', 'tigros', 'famila', 'despar', 'interspar',
      'macelleria', 'pescheria', 'frutta', 'verdura', 'ortofrutta',
      'alimentari', 'mercato', 'salumeria', 'panificio', 'latte', 'uova',
      'supermarket', 'unes', 'sigma', 'crai',
    ]),
    _Rule('Bar', _d, [
      'caffe', 'cappuccino', 'colazione', 'aperitivo', 'spritz', 'birra',
      'brioche', 'cornetto', 'bar', 'gelato', 'drink', 'cocktail',
      'pasticceria', 'merenda', 'tramezzino', 'starbucks', 'bombolone',
      'krapfen', 'croissant', 'pasticcino', 'pasticcini', 'panino', 'toast',
      'focaccia', 'succo', 'cioccolata',
    ]),
    _Rule('Ristorante', _d, [
      'ristorante', 'pizza', 'pizzeria', 'trattoria', 'osteria', 'sushi',
      'kebab', 'mcdonald', 'burger', 'cena', 'pranzo', 'glovo', 'deliveroo',
      'just eat', 'justeat', 'takeaway', 'paninoteca', 'hamburger', 'poke',
      'agriturismo', 'tavola calda', 'rosticceria',
    ]),
    _Rule('Auto', _w, [
      'benzina', 'diesel', 'gasolio', 'carburante', 'rifornimento',
      'autostrada', 'pedaggio', 'telepass', 'parcheggio', 'lavaggio',
      'q8', 'tamoil', 'gpl', 'metano',
    ]),
    _Rule('Auto', _c, [
      'assicurazione', 'rca', 'bollo', 'meccanico', 'gommista', 'tagliando',
      'revisione', 'carrozziere', 'pneumatici', 'gomme', 'officina',
    ]),
    _Rule('Trasporti', _d, [
      'treno', 'trenitalia', 'italo', 'autobus', 'bus', 'metro',
      'metropolitana', 'taxi', 'uber', 'biglietto bus', 'flixbus',
      'monopattino', 'tram', 'atm', 'atac', 'bike sharing',
    ]),
    _Rule('Bollette', _c, [
      'bolletta', 'bollette', 'luce', 'gas', 'enel', 'internet', 'wifi',
      'fibra', 'telefono', 'tim', 'vodafone', 'windtre', 'iliad', 'fastweb',
      'rifiuti', 'tari', 'condominio', 'riscaldamento',
    ]),
    _Rule('Casa', _c, [
      'affitto', 'mutuo', 'ikea', 'mobili', 'arredamento', 'lavatrice',
      'ferramenta', 'leroy merlin', 'bricolage', 'idraulico', 'elettricista',
      'imbianchino', 'frigorifero', 'divano', 'materasso', 'casa',
    ]),
    _Rule('Salute', _c, [
      'dentista', 'medico', 'visita', 'ospedale', 'analisi', 'fisioterapista',
      'oculista', 'psicologo', 'ticket', 'specialista', 'ecografia',
      'osteopata', 'occhiali', 'lenti', 'dermatologo', 'ginecologo',
    ]),
    _Rule('Farmacia', _w, [
      'farmacia', 'medicinali', 'farmaco', 'farmaci', 'tachipirina',
      'parafarmacia', 'sciroppo', 'cerotti', 'integratori',
    ]),
    _Rule('Abbigliamento', _w, [
      'vestiti', 'vestito', 'scarpe', 'zara', 'maglia', 'maglione', 'giacca',
      'jeans', 'pantaloni', 'abbigliamento', 'camicia', 'cappotto',
      'intimo', 'zalando', 'shein', 'vinted', 'calzini', 'felpa', 'gonna',
    ]),
    _Rule('Cura Personale', _w, [
      'parrucchiere', 'barbiere', 'estetista', 'manicure', 'unghie',
      'massaggio', 'profumo', 'trucco', 'sephora', 'cosmetici',
      'depilazione', 'tatuaggio', 'shampoo', 'make up', 'makeup',
    ]),
    _Rule('Svago', _d, [
      'cinema', 'netflix', 'spotify', 'disney', 'teatro', 'concerto',
      'discoteca', 'serata', 'museo', 'videogioco', 'playstation', 'steam',
      'mostra', 'bowling', 'luna park', 'karaoke', 'evento', 'pub',
    ]),
    _Rule('Sport', _c, [
      'palestra', 'piscina', 'skipass', 'crossfit', 'abbonamento palestra',
    ]),
    _Rule('Sport', _d, [
      'calcetto', 'padel', 'tennis', 'yoga', 'pilates', 'decathlon', 'sci',
      'running', 'boxe', 'nuoto',
    ]),
    _Rule('Tecnologia', _c, [
      'iphone', 'smartphone', 'computer', 'laptop', 'cuffie', 'caricabatterie',
      'tastiera', 'mouse', 'monitor', 'tablet', 'mediaworld', 'unieuro',
      'software', 'ipad', 'macbook', 'televisore', 'smartwatch', 'airpods',
    ]),
    _Rule('Animali', _w, [
      'cane', 'gatto', 'veterinario', 'crocchette', 'lettiera',
      'toelettatura', 'acquario', 'criceto', 'pappa gatto',
    ]),
    _Rule('Regali', _w, [
      'regalo', 'regali', 'compleanno', 'fiori', 'matrimonio',
      'anniversario', 'laurea', 'battesimo', 'bomboniera',
    ]),
    _Rule('Hobby', _w, [
      'libro', 'libri', 'libreria', 'fumetti', 'fumetto', 'pittura',
      'chitarra', 'fotografia', 'lego', 'modellismo', 'pesca',
      'giardinaggio', 'hobby', 'cucito', 'puzzle',
    ]),
    _Rule('Tasse', _c, [
      'tasse', 'tassa', 'imposta', 'imu', 'irpef', 'f24', 'multa',
      'commercialista', 'agenzia entrate', 'canone rai', 'sanzione',
    ]),
    _Rule('Viaggi', _c, [
      'hotel', 'albergo', 'airbnb', 'booking', 'volo', 'aereo', 'ryanair',
      'easyjet', 'vacanza', 'vacanze', 'viaggio', 'ostello', 'crociera',
      'traghetto', 'noleggio', 'weekend',
    ]),
  ];

  /// Minuscolo, senza accenti e punteggiatura, parole separate da uno spazio.
  static String normalize(String input) {
    const from = 'àáâäèéêëìíîïòóôöùúûüç';
    const to = 'aaaaeeeeiiiioooouuuuc';

    final lower = input.toLowerCase();
    final buf = StringBuffer();

    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      final idx = from.indexOf(ch);
      if (idx >= 0) {
        buf.write(to[idx]);
      } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
        buf.write(ch);
      } else {
        buf.write(' ');
      }
    }

    return buf.toString().split(' ').where((t) => t.isNotEmpty).join(' ');
  }

  static CategoryGuess? guess(String note, List<Expense> history) {
    final text = normalize(note);
    if (text.length < _minLength) return null;

    // 1) Abitudini dell'utente: stessa nota gia usata, vince la piu recente.
    Expense? latest;
    for (final e in history) {
      if (normalize(e.note) != text) continue;
      if (latest == null || e.date.isAfter(latest.date)) latest = e;
    }
    if (latest != null) {
      return CategoryGuess(
        category: latest.category,
        impact: latest.impact,
        fromHistory: true,
      );
    }

    // 2) Parole chiave: vince la parola piu lunga (piu specifica).
    final tokens = text.split(' ');
    final padded = ' $text ';

    _Rule? best;
    var bestLength = 0;

    for (final rule in _rules) {
      for (final kw in rule.keywords) {
        if (kw.length <= bestLength) continue;

        final whole = padded.contains(' $kw ');
        final prefix = !whole &&
            !kw.contains(' ') &&
            kw.length >= _prefixMinLength &&
            tokens.any((t) => t.startsWith(kw));

        if (whole || prefix) {
          best = rule;
          bestLength = kw.length;
        }
      }
    }

    if (best == null) return null;
    return CategoryGuess(category: best.category, impact: best.impact);
  }
}
