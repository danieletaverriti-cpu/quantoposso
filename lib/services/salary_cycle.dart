import '../data/models.dart';

class SalaryCycleRange {
  final DateTime start;
  final DateTime end;
  final bool isEstimated;

  const SalaryCycleRange({
    required this.start,
    required this.end,
    required this.isEstimated,
  });
}

class SalaryCycleService {
  /// Ciclo che contiene [today].
  ///
  /// Con uno stipendio reale registrato il primo ciclo parte da quella data;
  /// poi (o senza stipendio registrato) il ciclo si stima dal giorno di paga.
  /// Il giorno di paga 29, 30 o 31 nei mesi piu' corti cade sull'ultimo
  /// giorno del mese (es. giorno 31: 28/02, 30/04), e il mese dopo torna
  /// al giorno vero (31/03).
  static SalaryCycleRange estimateCycle({
    required DateTime today,
    required int paydayDay,
    String? lastSalaryDateIso,
    bool useRealSalaryCycle = false,
  }) {
    final normalizedToday = DateTime(today.year, today.month, today.day);

    if (useRealSalaryCycle && lastSalaryDateIso != null) {
      final parsed = DateTime.tryParse(lastSalaryDateIso);
      if (parsed != null) {
        final realStart = DateTime(parsed.year, parsed.month, parsed.day);

        final nextCycleStart =
            _safeDate(realStart.year, realStart.month + 1, realStart.day);
        final realEnd = addDays(nextCycleStart, -1);

        if (!normalizedToday.isBefore(realStart) &&
            !normalizedToday.isAfter(realEnd)) {
          return SalaryCycleRange(
            start: realStart,
            end: realEnd,
            isEstimated: false,
          );
        }

        if (normalizedToday.isAfter(realEnd)) {
          // Dopo il primo ciclo reale si continua con lo stesso giorno.
          return _cycleAround(normalizedToday, realStart.day,
              isEstimated: false);
        }
      }
    }

    return _cycleAround(normalizedToday, paydayDay.clamp(1, 31),
        isEstimated: true);
  }

  /// Ciclo mensile con inizio nel giorno [day] che contiene [today].
  static SalaryCycleRange _cycleAround(
    DateTime today,
    int day, {
    required bool isEstimated,
  }) {
    final thisMonthStart = _safeDate(today.year, today.month, day);

    final start = today.isBefore(thisMonthStart)
        ? _safeDate(today.year, today.month - 1, day)
        : thisMonthStart;

    // Il prossimo inizio si calcola dal giorno di paga vero, non da quello
    // eventualmente accorciato di [start] (es. 28/02 -> 31/03, non 28/03).
    final nextStart = _safeDate(start.year, start.month + 1, day);

    return SalaryCycleRange(
      start: start,
      end: addDays(nextStart, -1),
      isEstimated: isEstimated,
    );
  }

  /// Somma (o toglie, con n negativo) giorni di calendario a una data,
  /// restituendo sempre la mezzanotte locale. Non usare
  /// `date.add(Duration(days: n))`: a cavallo dell'ora legale sbaglia di un'ora.
  static DateTime addDays(DateTime d, int n) =>
      DateTime(d.year, d.month, d.day + n);

  /// Giorni minimi tra due stipendi perche' il secondo faccia partire un
  /// nuovo ciclo. Uno stipendio che arriva prima conta come entrata in piu'
  /// dentro lo stesso ciclo.
  static const int minDaysBetweenSalaries = 20;

  /// Giorni di calendario tra due date (b - a), ignorando l'orario.
  /// Si calcola in UTC: con DateTime locali il cambio dell'ora legale
  /// (marzo: giorno da 23 ore) farebbe perdere un giorno.
  static int daysBetween(DateTime a, DateTime b) {
    final ua = DateTime.utc(a.year, a.month, a.day);
    final ub = DateTime.utc(b.year, b.month, b.day);
    return ub.difference(ua).inDays;
  }

  /// Data di inizio del ciclo reale, ricavata dagli stipendi presenti
  /// nell'elenco entrate (categoria 'Stipendio'). Null se non ce ne sono.
  ///
  /// Non dipende dall'ordine di inserimento: eliminare o modificare uno
  /// stipendio, o inserirne uno vecchio, da' sempre il risultato corretto.
  static DateTime? latestCycleStart(
    List<Income> incomes, {
    int minGapDays = minDaysBetweenSalaries,
  }) {
    final dates = incomes
        .where((i) => i.category == 'Stipendio')
        .map((i) => DateTime(i.date.year, i.date.month, i.date.day))
        .toList()
      ..sort();

    DateTime? start;
    for (final d in dates) {
      if (start == null || daysBetween(start, d) >= minGapDays) {
        start = d;
      }
    }
    return start;
  }

  static DateTime _safeDate(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final safeDay = day > lastDay ? lastDay : day;
    return DateTime(year, month, safeDay);
  }
}