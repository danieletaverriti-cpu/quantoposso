import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/budget_math.dart';
import '../services/fixed_term.dart';
import '../services/notifications.dart';
import '../services/pro_guard.dart';
import '../services/salary_cycle.dart';
import '../services/iap_service.dart';
import '../services/backup_service.dart';

class AppState extends ChangeNotifier {
  final repo = Repository.instance;

  List<Expense> expenses = [];
  List<Income> incomes = [];
  List<FixedExpense> fixed = [];
  List<Goal> goals = [];
  List<PlannedExpense> planned = [];

  SettingsModel settings = const SettingsModel(
    
    dailyReminderEnabled: true,
    dailyReminderHour: 19,
    dailyReminderMinute: 30,
    monthlySaving: 300,
  );
  // ---------------- PRO ----------------

bool get isProActive {
  if (!settings.isProUnlocked) return false;

  if (settings.proExpiryDateIso == null) return true;

  final expiry = DateTime.tryParse(settings.proExpiryDateIso!);
  if (expiry == null) return true;

  return DateTime.now().isBefore(expiry);
}

  // ✅ onboarding profile
  UserProfile? profile;
  bool get hasProfile => profile != null;

  Future<void> init() async {
    await repo.init();
    await repo.ensureDefaultSettings();

    expenses = repo.getExpenses();
    incomes = repo.getIncomes();
    fixed = repo.getFixed();
    goals = repo.getGoals();
    planned = repo.getPlanned();
    settings = repo.settings;

    profile = repo.getProfile();
    
    await _syncSalaryCycle();
    await _closeCycleIfNeeded();
    await IapService.instance.init(this);

    notifyListeners();
    await _rescheduleNotificationsSafe();
  }

  //attivazioe versione pro

Future<void> unlockPro({
  required String plan,
  required DateTime expiry,
}) async {
  final updated = settings.copyWith(
    isProUnlocked: true,
    proPlan: plan,
    proExpiryDateIso: expiry.toIso8601String(),
  );

  await repo.saveSettings(updated);
  settings = updated;

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

//versione di prova
Future<void> activateTrial() async {
  if (settings.proTrialUsed) return;

  final expiry = DateTime.now().add(const Duration(days: 7));

  final updated = settings.copyWith(
    isProUnlocked: true,
    proPlan: "trial",
    proExpiryDateIso: expiry.toIso8601String(),
    proTrialUsed: true,
  );

  await repo.saveSettings(updated);
  settings = updated;

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

//revoca pro
Future<void> revokePro() async {
  final updated = settings.copyWith(
    isProUnlocked: false,
    clearProPlan: true,
    clearProExpiryDateIso: true,
  );

  await repo.saveSettings(updated);
  settings = updated;
  notifyListeners();
}

  Future<void> refresh() async {
    expenses = repo.getExpenses();
    incomes = repo.getIncomes();
    fixed = repo.getFixed();
    goals = repo.getGoals();
    planned = repo.getPlanned();
    settings = repo.settings;
    profile = repo.getProfile();
    notifyListeners();
  }

//backup dati
Future<void> importBackup(Map<String, dynamic> data) async {
  // Lo stato Pro attuale non si tocca: il file di backup e' modificabile.
  final currentSettings = settings;

  // Pulisci DB
  await repo.clearAllData();

  // Expenses
  final importedExpenses =
      ((data['expenses'] as List?) ?? [])
          .map((e) => Expense.fromMap(e as Map<dynamic, dynamic>))
          .toList();

  for (final e in importedExpenses) {
    await repo.upsertExpense(e);
  }

  // Incomes
  final importedIncomes =
      ((data['incomes'] as List?) ?? [])
          .map((i) => Income.fromMap(i as Map<dynamic, dynamic>))
          .toList();

  for (final i in importedIncomes) {
    await repo.upsertIncome(i);
  }

  // Fixed
  final importedFixed =
      ((data['fixed'] as List?) ?? [])
          .map((f) => FixedExpense.fromMap(f as Map<dynamic, dynamic>))
          .toList();

  for (final f in importedFixed) {
    await repo.upsertFixed(f);
  }

  // Goals
  final importedGoals =
      ((data['goals'] as List?) ?? [])
          .map((g) => Goal.fromMap(g as Map<dynamic, dynamic>))
          .toList();

  for (final g in importedGoals) {
    await repo.upsertGoal(g);
  }

  // Planned
  final importedPlanned =
      ((data['planned'] as List?) ?? [])
          .map((p) => PlannedExpense.fromMap(p as Map<dynamic, dynamic>))
          .toList();

  for (final p in importedPlanned) {
    await repo.upsertPlanned(p);
  }

  // Settings
  final importedSettings = ProGuard.keepCurrentPro(
    imported: SettingsModel.fromMap(
      (data['settings'] as Map?)?.cast<dynamic, dynamic>() ?? {},
    ),
    current: currentSettings,
  );

  await repo.saveSettings(importedSettings);

  // Ricarica tutto da Hive
  await refresh();
  await _syncSalaryCycle();
  notifyListeners();
}
// Expenses
  Future<void> addExpense(Expense e) async {
  await repo.upsertExpense(e);
  expenses = repo.getExpenses();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  Future<void> deleteExpense(String id) async {
  await repo.deleteExpense(id);
  expenses = repo.getExpenses();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}
  // ---------------- USCITE PROGRAMMATE ----------------

  /// Fine (esclusa) del ciclo in corso.
  DateTime get currentCycleEndExclusive {
    final cycle = SalaryCycleService.estimateCycle(
      today: DateTime.now(),
      paydayDay: settings.paydayDay,
      lastSalaryDateIso: settings.lastSalaryDateIso,
      useRealSalaryCycle: settings.useRealSalaryCycle,
    );
    return SalaryCycleService.addDays(cycle.end, 1);
  }

  /// Primo giorno del ciclo in corso.
  DateTime get currentCycleStart {
    final cycle = SalaryCycleService.estimateCycle(
      today: DateTime.now(),
      paydayDay: settings.paydayDay,
      lastSalaryDateIso: settings.lastSalaryDateIso,
      useRealSalaryCycle: settings.useRealSalaryCycle,
    );
    return DateTime(cycle.start.year, cycle.start.month, cycle.start.day);
  }

  /// Import di molti movimenti in una volta (da estratto conto): un solo
  /// salvataggio, un solo ricalcolo delle notifiche, un solo backup.
  Future<void> importMovements({
    required List<Expense> newExpenses,
    required List<Income> newIncomes,
  }) async {
    for (final e in newExpenses) {
      await repo.upsertExpense(e);
    }
    for (final i in newIncomes) {
      await repo.upsertIncome(i);
    }

    expenses = repo.getExpenses();
    incomes = repo.getIncomes();

    await _syncSalaryCycle();
    await _rescheduleNotificationsSafe();

    if (isProActive) {
      await BackupService.instance.autoBackup(this);
    }

    notifyListeners();
  }

  /// Totale delle uscite programmate non ancora pagate che cadono prima di
  /// [endExclusive] (quelle scadute e non confermate comprese).
  double plannedReservedUntil(DateTime endExclusive) {
    return planned
        .where((p) => p.date.isBefore(endExclusive))
        .fold<double>(0.0, (s, p) => s + p.amount);
  }

  /// Aggiunge o modifica (stesso id) una uscita programmata.
  Future<void> addPlanned(PlannedExpense p) async {
    await repo.upsertPlanned(p);
    planned = repo.getPlanned();
    await _rescheduleNotificationsSafe();

    if (isProActive) {
      await BackupService.instance.autoBackup(this);
    }

    notifyListeners();
  }

  Future<void> deletePlanned(String id) async {
    await repo.deletePlanned(id);
    planned = repo.getPlanned();
    await _rescheduleNotificationsSafe();

    if (isProActive) {
      await BackupService.instance.autoBackup(this);
    }

    notifyListeners();
  }

  /// L'hai pagata: diventa una spesa vera, distribuita su tutto il ciclo
  /// (era gia' riservata, quindi il budget resta com'era).
  Future<void> confirmPlanned(PlannedExpense p) async {
    final e = Expense(
      id: 'e_${DateTime.now().millisecondsSinceEpoch}',
      amount: p.amount,
      category: p.category,
      date: DateTime.now(),
      note: p.title,
      impact: ExpenseImpact.cycle,
    );

    await repo.deletePlanned(p.id);
    planned = repo.getPlanned();
    await addExpense(e);
  }

  // Incomes
  Future<void> addIncome(Income i) async {
  await repo.upsertIncome(i);
  incomes = repo.getIncomes();
  await _syncSalaryCycle();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  Future<void> deleteIncome(String id) async {
  await repo.deleteIncome(id);
  incomes = repo.getIncomes();
  await _syncSalaryCycle();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  // Fixed
Future<void> addFixed(FixedExpense e) async {
  await repo.upsertFixed(e);
  fixed = repo.getFixed();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  Future<void> deleteFixed(String id) async {
  await repo.deleteFixed(id);
  fixed = repo.getFixed();
  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  // ---- spese fisse a termine (finanziamenti, rate) ----

  /// Spese fisse la cui ultima rata e' passata e di cui non si e' ancora
  /// chiesto (o e' stato rimandato) se rimuoverle.
  List<FixedExpense> get fixedDueForRemoval =>
      FixedTerm.dueForRemoval(fixed, DateTime.now());

  /// "Tienila": la spesa continua ogni mese, senza piu' una fine.
  Future<void> keepFixedForever(String id) async {
    final idx = fixed.indexWhere((f) => f.id == id);
    if (idx < 0) return;
    await addFixed(
      fixed[idx].copyWith(clearEndDate: true, clearEndAskAfter: true),
    );
  }

  /// "Chiedimelo dopo": non si ripropone la conferma per [days] giorni.
  Future<void> snoozeFixedEnd(String id, {int days = 3}) async {
    final idx = fixed.indexWhere((f) => f.id == id);
    if (idx < 0) return;
    final now = DateTime.now();
    final until = DateTime(now.year, now.month, now.day + days);
    await addFixed(fixed[idx].copyWith(endAskAfter: until));
  }

  // Goals
  Future<void> addGoal(Goal g) async {
  await repo.upsertGoal(g);
  goals = repo.getGoals();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}
  // Alias per compatibilità con GoalsScreen
  Future<void> updateGoal(Goal g) => addGoal(g);

  Future<void> deleteGoal(String id) async {
  await repo.deleteGoal(id);
  goals = repo.getGoals();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}

  // Settings
  Future<void> saveSettings(SettingsModel s) async {
  await repo.saveSettings(s);
  settings = repo.settings;

  if (!settings.notificationsPermissionRequested) {
    await NotificationsService.instance.requestPermissionsIfNeeded();

    final updated = settings.copyWith(
      notificationsPermissionRequested: true,
    );

    await repo.saveSettings(updated);
    settings = updated;
  }

  await _rescheduleNotificationsSafe();

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}
  // Alias per compatibilità con SettingsScreen
  Future<void> updateSettings(SettingsModel s) => saveSettings(s);

  // ✅ Profile
  Future<void> saveProfile(UserProfile p) async {
  await repo.saveProfile(p);
  profile = p;

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}
  Future<void> setProfileAvatarPath(String? path) async {
  final updated = settings.copyWith(profileAvatarPath: path);
  await saveSettings(updated);
}

  Future<void> clearProfile() async {
  await repo.clearProfile();
  profile = null;

  if (isProActive) {
    await BackupService.instance.autoBackup(this);
  }

  notifyListeners();
}
  /// Il ciclo reale parte dall'ultimo stipendio presente nell'elenco entrate
  /// (regola dei 20 giorni: vedi SalaryCycleService.latestCycleStart).
  /// Si ricalcola dopo ogni aggiunta, modifica o eliminazione di entrate.
  Future<void> _syncSalaryCycle() async {
    final start = SalaryCycleService.latestCycleStart(incomes);

    final iso = settings.lastSalaryDateIso;
    final current = iso == null ? null : DateTime.tryParse(iso);

    final SettingsModel updated;

    if (start == null) {
      // Nessuno stipendio: si torna al giorno di paga impostato.
      if (!settings.useRealSalaryCycle && iso == null) return;

      updated = settings.copyWith(
        useRealSalaryCycle: false,
        clearLastSalaryDateIso: true,
      );
    } else {
      final sameDay = current != null &&
          current.year == start.year &&
          current.month == start.month &&
          current.day == start.day;

      if (sameDay && settings.useRealSalaryCycle) return;

      updated = settings.copyWith(
        lastSalaryDateIso: start.toIso8601String(),
        useRealSalaryCycle: true,
      );
    }

    await repo.saveSettings(updated);
    settings = updated;
  }

  /// A fine ciclo i soldi che avanzano (stipendio meno spese fisse meno
  /// spese variabili: e' il risparmio previsto piu' quello che non hai speso)
  /// vengono aggiunti all'obiettivo scelto in Impostazioni.
  /// Il controllo parte all'avvio e quando l'app torna in primo piano.
  Future<void> _closeCycleIfNeeded() async {
    try {
      final now = DateTime.now();
      final cycle = SalaryCycleService.estimateCycle(
        today: now,
        paydayDay: settings.paydayDay,
        lastSalaryDateIso: settings.lastSalaryDateIso,
        useRealSalaryCycle: settings.useRealSalaryCycle,
      );
      final curStart =
          DateTime(cycle.start.year, cycle.start.month, cycle.start.day);

      final trackedRaw = settings.trackedCycleStartIso;
      final trackedParsed =
          trackedRaw == null ? null : DateTime.tryParse(trackedRaw);

      Future<void> remember() async {
        final updated = settings.copyWith(
          trackedCycleStartIso: curStart.toIso8601String(),
        );
        await repo.saveSettings(updated);
        settings = updated;
      }

      // Primo avvio con questa funzione: si segna il ciclo e basta.
      if (trackedParsed == null) {
        await remember();
        return;
      }

      final tracked = DateTime(
        trackedParsed.year,
        trackedParsed.month,
        trackedParsed.day,
      );

      if (!curStart.isAfter(tracked)) {
        if (curStart.isBefore(tracked)) await remember();
        return;
      }

      // Il ciclo [tracked, curStart) e' chiuso. Si segna subito il nuovo,
      // cosi' lo spostamento avviene una volta sola.
      await remember();

      final goalId = settings.autoGoalId;
      if (goalId == null) return;

      final idx = goals.indexWhere((g) => g.id == goalId);
      if (idx < 0) return;

      // Solo cicli "normali": se manca un pezzo di dati non si sposta nulla.
      final days = SalaryCycleService.daysBetween(tracked, curStart);
      if (days < 20 || days > 45) return;

      bool inRange(DateTime d) => !d.isBefore(tracked) && d.isBefore(curStart);

      final income = incomes
          .where((i) => inRange(i.date))
          .fold<double>(0.0, (sum, i) => sum + i.amount);
      if (income <= 0) return;

      final spent = expenses
          .where((e) => inRange(e.date))
          .fold<double>(0.0, (sum, e) => sum + e.amount);
      final fixedTotal = fixed.fold<double>(0.0, (sum, f) => sum + f.amount);

      final saved = BudgetMath.cycleSavings(
        income: income,
        fixedTotal: fixedTotal,
        variableSpent: spent,
      );
      if (saved < 1) return;

      final goal = goals[idx];
      await addGoal(goal.copyWith(currentAmount: goal.currentAmount + saved));
      await NotificationsService.instance.showCycleClosed(
        amount: saved,
        goalTitle: goal.title,
      );
    } catch (e) {
      if (kDebugMode) {
        print('close cycle failed: $e');
      }
    }
  }

  /// Ricalcola i testi delle notifiche. Si chiama all'avvio e quando l'app
  /// torna in primo piano, cosi' i numeri sono sempre quelli di oggi.
  Future<void> refreshNotifications() async {
    await _closeCycleIfNeeded();
    await _rescheduleNotificationsSafe();
  }

  Future<void> _rescheduleNotificationsSafe() async {
  try {
    final now = DateTime.now();

    final cycle = SalaryCycleService.estimateCycle(
      today: now,
      paydayDay: settings.paydayDay,
      lastSalaryDateIso: settings.lastSalaryDateIso,
      useRealSalaryCycle: settings.useRealSalaryCycle,
    );

    final cycleStart = DateTime(
      cycle.start.year,
      cycle.start.month,
      cycle.start.day,
    );

    final cycleEndExclusive = SalaryCycleService.addDays(cycle.end, 1);

    final monthlyIncome = incomes
        .where((i) =>
            !i.date.isBefore(cycleStart) && i.date.isBefore(cycleEndExclusive))
        .fold<double>(0.0, (sum, i) => sum + i.amount);

    final variableSpent = expenses
        .where((e) =>
            !e.date.isBefore(cycleStart) && e.date.isBefore(cycleEndExclusive))
        .fold<double>(0.0, (sum, e) => sum + e.amount);

    final fixedTotal = fixed.fold<double>(0.0, (sum, f) => sum + f.amount);

    final todayStart = DateTime(now.year, now.month, now.day);
    final cycleTotalDays = SalaryCycleService.daysBetween(cycle.start, cycle.end) + 1;
    final cycleRemainingDaysRaw = SalaryCycleService.daysBetween(todayStart, cycle.end) + 1;
    final cycleRemainingDays =
        cycleRemainingDaysRaw <= 0 ? 1 : cycleRemainingDaysRaw;

    final spentToday = BudgetMath.spentTodayWeighted(
      expenses,
      now,
      cycleRemainingDays,
    );

    final snap = BudgetMath.compute(
      today: now,
      monthlyIncome: monthlyIncome,
      fixedExpensesTotal: fixedTotal,
      goalMonthlySaving: settings.monthlySaving,
      variableSpentThisMonth: variableSpent,
      cycleTotalDays: cycleTotalDays,
      cycleRemainingDays: cycleRemainingDays,
      variableSpentToday: spentToday,
      variableSpentTodayFull: BudgetMath.spentTodayFull(expenses, now),
      plannedReserved: plannedReservedUntil(cycleEndExclusive),
    );

    // Quota di oggi e dei prossimi giorni, per i testi delle notifiche.
    final amounts = BudgetMath.projectedDailyAmounts(
      monthRemaining: snap.monthRemaining,
      todayRemaining: snap.todayRemaining,
      cycleRemainingDays: snap.remainingDaysInMonth,
    );

    if (settings.morningBudgetEnabled) {
      await NotificationsService.instance.scheduleMorningBudget(
        hour: settings.morningBudgetHour,
        minute: settings.morningBudgetMinute,
        amounts: amounts,
      );
    } else {
      await NotificationsService.instance.cancelMorningBudget();
    }

    if (settings.eveningStatusEnabled) {
      await NotificationsService.instance.scheduleEveningStatus(
        hour: settings.eveningStatusHour,
        minute: settings.eveningStatusMinute,
        dayAllowance: snap.plannedToday,
        spentToday: spentToday,
      );
    } else {
      await NotificationsService.instance.cancelEveningStatus();
    }

    if (settings.dailyReminderEnabled) {
      await NotificationsService.instance.scheduleDailyBudgetReminder(
        hour: settings.dailyReminderHour,
        minute: settings.dailyReminderMinute,
        amounts: amounts,
      );
    } else {
      await NotificationsService.instance.cancelDailyReminder();
    }

    if (settings.expenseReminderEnabled) {
      await NotificationsService.instance.scheduleExpenseReminder(
        hour: settings.expenseReminderHour,
        minute: settings.expenseReminderMinute,
      );
    } else {
      await NotificationsService.instance.cancelExpenseReminder();
    }

    if (settings.cycleEndNoticeEnabled) {
      String? goalTitle;
      for (final g in goals) {
        if (g.id == settings.autoGoalId) goalTitle = g.title;
      }
      await NotificationsService.instance.scheduleCycleEnd(
        cycleEnd: cycle.end,
        monthRemaining: snap.monthRemaining,
        monthlySaving: settings.monthlySaving,
        goalTitle: goalTitle,
      );
    } else {
      await NotificationsService.instance.cancelCycleEnd();
    }

    await NotificationsService.instance.schedulePlanned(planned);
  } catch (e) {
    if (kDebugMode) {
      print('reschedule notifications failed: $e');
    }
  }
}
  BudgetSnapshot get budget {
  final now = DateTime.now();

  final cycle = SalaryCycleService.estimateCycle(
    today: now,
    paydayDay: settings.paydayDay,
    lastSalaryDateIso: settings.lastSalaryDateIso,
    useRealSalaryCycle: settings.useRealSalaryCycle,
  );

  final cycleStart = DateTime(
    cycle.start.year,
    cycle.start.month,
    cycle.start.day,
  );

  final cycleEndExclusive = SalaryCycleService.addDays(cycle.end, 1);

  final monthlyIncome = incomes
      .where((i) =>
          !i.date.isBefore(cycleStart) && i.date.isBefore(cycleEndExclusive))
      .fold<double>(0.0, (sum, i) => sum + i.amount);

  final variableSpent = expenses
      .where((e) =>
          !e.date.isBefore(cycleStart) && e.date.isBefore(cycleEndExclusive))
      .fold<double>(0.0, (sum, e) => sum + e.amount);

  final fixedTotal = fixed.fold<double>(0.0, (sum, f) => sum + f.amount);

  final todayStart = DateTime(now.year, now.month, now.day);
  final cycleTotalDays = SalaryCycleService.daysBetween(cycle.start, cycle.end) + 1;
  final cycleRemainingDaysRaw = SalaryCycleService.daysBetween(todayStart, cycle.end) + 1;
  final cycleRemainingDays =
      cycleRemainingDaysRaw <= 0 ? 1 : cycleRemainingDaysRaw;

  final spentToday = BudgetMath.spentTodayWeighted(
      expenses,
      now,
      cycleRemainingDays,
    );

  return BudgetMath.compute(
    today: now,
    monthlyIncome: monthlyIncome,
    fixedExpensesTotal: fixedTotal,
    goalMonthlySaving: settings.monthlySaving,
    variableSpentThisMonth: variableSpent,
    cycleTotalDays: cycleTotalDays,
    cycleRemainingDays: cycleRemainingDays,
    variableSpentToday: spentToday,
    variableSpentTodayFull: BudgetMath.spentTodayFull(expenses, now),
    plannedReserved: plannedReservedUntil(cycleEndExclusive),
  );
}

}