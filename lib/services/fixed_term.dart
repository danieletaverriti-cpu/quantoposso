import '../data/models.dart';
import 'salary_cycle.dart';

/// Spese fisse "a termine" (finanziamenti, rate, noleggi): quante rate
/// restano, quando finiscono, quali sono da proporre per la rimozione.
///
/// Il conto si fa per CICLI (stipendio -> stipendio), come il resto dell'app:
/// ogni ciclo vale una rata. "Rate rimanenti" include quella del ciclo in
/// corso.
class FixedTerm {
  FixedTerm._();

  /// Tetto di sicurezza sulle rate inseribili (50 anni di mutuo = 600).
  static const int maxInstallments = 600;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static SalaryCycleRange _cycleOf(
    DateTime day,
    int paydayDay,
    String? lastSalaryDateIso,
    bool useRealSalaryCycle,
  ) =>
      SalaryCycleService.estimateCycle(
        today: day,
        paydayDay: paydayDay,
        lastSalaryDateIso: lastSalaryDateIso,
        useRealSalaryCycle: useRealSalaryCycle,
      );

  /// Ultimo giorno dell'ultimo ciclo in cui si paga, se [remaining] rate sono
  /// ancora da pagare (1 = solo quella di questo ciclo).
  static DateTime endDateFor({
    required int remaining,
    required DateTime today,
    required int paydayDay,
    String? lastSalaryDateIso,
    bool useRealSalaryCycle = false,
  }) {
    final n = remaining.clamp(1, maxInstallments);
    var cycle = _cycleOf(
        _day(today), paydayDay, lastSalaryDateIso, useRealSalaryCycle);

    // Un ciclo alla volta: i cicli hanno lunghezze diverse, quindi non si
    // calcola con "mesi + n" ma si passa davvero al ciclo successivo.
    for (var i = 1; i < n; i++) {
      cycle = _cycleOf(SalaryCycleService.addDays(cycle.end, 1), paydayDay,
          lastSalaryDateIso, useRealSalaryCycle);
    }
    return _day(cycle.end);
  }

  /// Rate ancora da pagare (incluso il ciclo in corso). Null se la spesa non
  /// ha una fine. 0 se e' gia' finita.
  static int? remainingInstallments({
    required FixedExpense expense,
    required DateTime today,
    required int paydayDay,
    String? lastSalaryDateIso,
    bool useRealSalaryCycle = false,
  }) {
    final end = expense.endDate;
    if (end == null) return null;

    final endDay = _day(end);
    final now = _day(today);
    if (now.isAfter(endDay)) return 0;

    var cycle =
        _cycleOf(now, paydayDay, lastSalaryDateIso, useRealSalaryCycle);
    var count = 1;
    while (cycle.end.isBefore(endDay) && count < maxInstallments) {
      cycle = _cycleOf(SalaryCycleService.addDays(cycle.end, 1), paydayDay,
          lastSalaryDateIso, useRealSalaryCycle);
      count++;
    }
    return count;
  }

  /// La spesa ha una fine e quella fine e' passata.
  static bool isFinished(FixedExpense e, DateTime today) {
    final end = e.endDate;
    if (end == null) return false;
    return _day(today).isAfter(_day(end));
  }

  /// Spese finite per cui chiedere se rimuoverle (non rimandate a dopo).
  static List<FixedExpense> dueForRemoval(
    List<FixedExpense> all,
    DateTime today,
  ) {
    final now = _day(today);
    return all.where((e) {
      if (!isFinished(e, now)) return false;
      final snooze = e.endAskAfter;
      if (snooze != null && now.isBefore(_day(snooze))) return false;
      return true;
    }).toList();
  }
}

/// Riconoscimento locale (senza AI, senza rete) di nomi che indicano una
/// spesa a termine. E' la rete di sicurezza per chi non usa l'AI.
class FixedTermGuesser {
  FixedTermGuesser._();

  static const List<String> _words = [
    'finanziamento',
    'finanziamenti',
    'rata',
    'rate',
    'rateale',
    'rateizzazione',
    'prestito',
    'mutuo',
    'leasing',
    'noleggio',
    'nlt',
    'cessione del quinto',
    'cessione quinto',
    'findomestic',
    'agos',
    'compass',
    'santander',
    'cofidis',
    'younited',
    'klarna',
    'scalapay',
    'pay in 3',
    'paypal in 3',
    'oney',
  ];

  static String _norm(String s) {
    const from = 'àáâãäèéêëìíîïòóôõöùúûüç';
    const to = 'aaaaaeeeeiiiiooooouuuuc';
    var t = s.toLowerCase();
    for (var i = 0; i < from.length; i++) {
      t = t.replaceAll(from[i], to[i]);
    }
    t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// true se il nome contiene una parola tipica dei finanziamenti.
  /// Confronto per parola intera: "rata" non deve scattare su "pirata".
  static bool looksLikeTermExpense(String name) {
    final padded = ' ${_norm(name)} ';
    for (final w in _words) {
      if (padded.contains(' $w ')) return true;
    }
    return false;
  }
}
