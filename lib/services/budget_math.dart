import '../data/models.dart';

class BudgetSnapshot {
  final double monthBudget;
  final double monthRemaining;

  /// Media giornaliera da oggi a fine ciclo, con ciò che resta ADESSO
  /// (le spese di oggi sono già state tolte da monthRemaining).
  final double dayAllowance;

  /// Quota prevista per oggi PRIMA di contare le spese di oggi.
  final double plannedToday;

  final double weekRemaining; // quota giornaliera * giorni rimasti settimana

  /// Quanto pesano le spese di oggi sulla quota di oggi
  /// (giornaliera = tutto, settimanale = 1/7, straordinaria = 1/giorni rimasti).
  final double spentToday;

  /// QUANTO PUOI ANCORA SPENDERE OGGI.
  final double todayRemaining;

  final int remainingDaysInMonth; // per compatibilità: ora = giorni rimasti nel ciclo
  final int remainingDaysInWeek;

  const BudgetSnapshot({
    required this.monthBudget,
    required this.monthRemaining,
    required this.dayAllowance,
    required this.plannedToday,
    required this.weekRemaining,
    required this.spentToday,
    required this.todayRemaining,
    required this.remainingDaysInMonth,
    required this.remainingDaysInWeek,
  });
}

class BudgetMath {
  static double _r2(double v) => double.parse(v.toStringAsFixed(2));

  /// Quanto si riesce a mettere da parte in un ciclo chiuso: entrate meno
  /// spese fisse meno spese variabili. Comprende il risparmio previsto
  /// (gia' tolto dal budget) piu' quello che non e' stato speso, e scende se
  /// si e' intaccato il risparmio. Arrotondato per difetto al centesimo;
  /// mai sotto zero.
  static double cycleSavings({
    required double income,
    required double fixedTotal,
    required double variableSpent,
  }) {
    final raw = income - fixedTotal - variableSpent;
    if (raw <= 0) return 0.0;
    return (raw * 100 + 0.000001).floorToDouble() / 100;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Totale speso oggi, per intero (senza pesi).
  static double spentTodayFull(List<Expense> expenses, DateTime today) {
    return expenses
        .where((e) => _sameDay(e.date, today))
        .fold<double>(0.0, (s, e) => s + e.amount);
  }

  /// Peso delle spese di oggi sulla quota di oggi:
  /// giornaliera = per intero, settimanale = 1/7,
  /// straordinaria = divisa sui giorni rimasti del ciclo.
  static double spentTodayWeighted(
    List<Expense> expenses,
    DateTime today,
    int cycleRemainingDays,
  ) {
    final days = cycleRemainingDays <= 0 ? 1 : cycleRemainingDays;

    return expenses.where((e) => _sameDay(e.date, today)).fold<double>(0.0,
        (s, e) {
      switch (e.impact) {
        case ExpenseImpact.daily:
          return s + e.amount;
        case ExpenseImpact.weekly:
          return s + (e.amount / 7.0);
        case ExpenseImpact.cycle:
          return s + (e.amount / days);
      }
    });
  }

  /// Quanto potrai spendere tra [dayOffset] giorni (0 = oggi), ipotizzando
  /// di non spendere altro nel frattempo. Serve per scrivere in anticipo il
  /// testo delle notifiche dei prossimi giorni.
  /// Null se quel giorno cade dopo la fine del ciclo (il prossimo stipendio
  /// non e' ancora noto).
  static double? projectedDailyAmount({
    required double monthRemaining,
    required double todayRemaining,
    required int cycleRemainingDays,
    required int dayOffset,
  }) {
    if (dayOffset <= 0) return todayRemaining;
    final daysLeft = cycleRemainingDays - dayOffset;
    if (daysLeft <= 0) return null;
    return _r2(monthRemaining / daysLeft);
  }

  /// Lista delle quote dei prossimi [days] giorni (indice 0 = oggi).
  static List<double?> projectedDailyAmounts({
    required double monthRemaining,
    required double todayRemaining,
    required int cycleRemainingDays,
    int days = 7,
  }) {
    return List<double?>.generate(
      days,
      (i) => projectedDailyAmount(
        monthRemaining: monthRemaining,
        todayRemaining: todayRemaining,
        cycleRemainingDays: cycleRemainingDays,
        dayOffset: i,
      ),
    );
  }

  static BudgetSnapshot compute({
    required DateTime today,
    required double monthlyIncome,
    required double fixedExpensesTotal,
    required double goalMonthlySaving,

    /// Tutte le spese variabili del ciclo, per intero (oggi comprese).
    required double variableSpentThisMonth,

    // ciclo stipendio
    int? cycleTotalDays,
    int? cycleRemainingDays,

    /// Peso delle spese di oggi (vedi spentTodayWeighted).
    double variableSpentToday = 0.0,

    /// Totale delle spese di oggi per intero (vedi spentTodayFull).
    /// Se manca, si assume uguale a variableSpentToday.
    double? variableSpentTodayFull,

    /// Spese programmate non ancora pagate che cadono nel ciclo: sono gia'
    /// tolte dal budget, cosi' la quota di oggi le tiene in conto.
    double plannedReserved = 0.0,
  }) {
    final now = DateTime(today.year, today.month, today.day);

    final monthBudget = monthlyIncome - fixedExpensesTotal - goalMonthlySaving;
    final monthRemaining =
        monthBudget - variableSpentThisMonth - plannedReserved;

    final rawDays = cycleRemainingDays ?? 1;
    final remainingDaysInCycle = rawDays <= 0 ? 1 : rawDays;

    final fullToday = variableSpentTodayFull ?? variableSpentToday;

    // Media da oggi a fine ciclo, con ciò che resta ora.
    final dayAllowance = monthRemaining / remainingDaysInCycle;

    // Quota prevista per oggi: come se oggi non avessi ancora speso nulla.
    // (monthRemaining ha già tolto le spese di oggi, quindi le rimettiamo.)
    final plannedToday = (monthRemaining + fullToday) / remainingDaysInCycle;

    // Oggi reale = quota prevista - peso di ciò che hai speso oggi.
    // La spesa di oggi si toglie UNA volta sola.
    final todayRemaining = plannedToday - variableSpentToday;

    // Giorni rimasti fino a domenica compresa (oggi incluso).
    final remainingDaysInWeek = DateTime.sunday - now.weekday + 1;

    final weekRemaining = dayAllowance * remainingDaysInWeek;

    return BudgetSnapshot(
      monthBudget: _r2(monthBudget),
      monthRemaining: _r2(monthRemaining),
      dayAllowance: _r2(dayAllowance),
      plannedToday: _r2(plannedToday),
      weekRemaining: _r2(weekRemaining),
      spentToday: _r2(variableSpentToday),
      todayRemaining: _r2(todayRemaining),
      remainingDaysInMonth: remainingDaysInCycle,
      remainingDaysInWeek: remainingDaysInWeek,
    );
  }
}
