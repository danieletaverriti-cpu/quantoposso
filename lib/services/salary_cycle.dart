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

        final nextMonth = realStart.month == 12 ? 1 : realStart.month + 1;
        final nextYear =
            realStart.month == 12 ? realStart.year + 1 : realStart.year;

        final nextCycleStart = _safeDate(nextYear, nextMonth, realStart.day);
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
          DateTime start;

          if (normalizedToday.day >= realStart.day) {
            start = _safeDate(
              normalizedToday.year,
              normalizedToday.month,
              realStart.day,
            );
          } else {
            final prevMonth =
                normalizedToday.month == 1 ? 12 : normalizedToday.month - 1;
            final prevYear = normalizedToday.month == 1
                ? normalizedToday.year - 1
                : normalizedToday.year;
            start = _safeDate(prevYear, prevMonth, realStart.day);
          }

          final nextEstimatedMonth = start.month == 12 ? 1 : start.month + 1;
          final nextEstimatedYear =
              start.month == 12 ? start.year + 1 : start.year;
          final nextEstimatedStart =
              _safeDate(nextEstimatedYear, nextEstimatedMonth, start.day);
          final end = addDays(nextEstimatedStart, -1);

          return SalaryCycleRange(
            start: start,
            end: end,
            isEstimated: false,
          );
        }
      }
    }

    final safePayday = paydayDay.clamp(1, 31);

    DateTime start;

    if (normalizedToday.day >= safePayday) {
      start = _safeDate(normalizedToday.year, normalizedToday.month, safePayday);
    } else {
      final prevMonth =
          normalizedToday.month == 1 ? 12 : normalizedToday.month - 1;
      final prevYear = normalizedToday.month == 1
          ? normalizedToday.year - 1
          : normalizedToday.year;
      start = _safeDate(prevYear, prevMonth, safePayday);
    }

    final nextMonth = start.month == 12 ? 1 : start.month + 1;
    final nextYear = start.month == 12 ? start.year + 1 : start.year;

    final nextCycleStart = _safeDate(nextYear, nextMonth, safePayday);
    final end = addDays(nextCycleStart, -1);

    return SalaryCycleRange(
      start: start,
      end: end,
      isEstimated: true,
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