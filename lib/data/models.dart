import 'package:flutter/foundation.dart';

enum ExpenseImpact {
  daily,
  weekly,
  cycle,
}


@immutable

class Expense {
  final String id;
  final double amount;
  final String category;
  final DateTime date;
  final String note;
  final ExpenseImpact impact;

  const Expense({
    required this.id,
    required this.amount,
    required this.category,
    required this.date,
    required this.note,
    this.impact = ExpenseImpact.daily,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount,
        'category': category,
        'date': date.toIso8601String(),
        'note': note,
        'impact' : impact.name,
      };

  factory Expense.fromMap(Map<dynamic, dynamic> m) => Expense(
        id: (m['id'] as String?) ?? '',
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        category: (m['category'] as String?) ?? '',
        date: DateTime.tryParse((m['date'] as String?) ?? '') ?? DateTime.now(),
        note: (m['note'] as String?) ?? '',
        impact: _expenseImpactFromString((m['impact'] as String?) ?? 'daily'),
      );
}

ExpenseImpact _expenseImpactFromString(String value) {
  switch (value) {
    case 'weekly':
      return ExpenseImpact.weekly;
    case 'cycle':
      return ExpenseImpact.cycle;
    case 'daily':
    default:
      return ExpenseImpact.daily;
  }
}

@immutable
class Income {
  final String id;
  final double amount;
  final String category;
  final DateTime date;
  final String note;

  const Income({
    required this.id,
    required this.amount,
    required this.category,
    required this.date,
    required this.note,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount,
        'category': category,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory Income.fromMap(Map<dynamic, dynamic> m) => Income(
        id: (m['id'] as String?) ?? '',
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        category: (m['category'] as String?) ?? '',
        date: DateTime.tryParse((m['date'] as String?) ?? '') ?? DateTime.now(),
        note: (m['note'] as String?) ?? '',
      );
}

@immutable
class FixedExpense {
  final String id;
  final String name;
  final double amount;

  /// Categoria della spesa fissa. Vuota = non ancora assegnata (le voci
  /// salvate prima di questa versione): la schermata la ricava dal nome.
  final String category;

  /// Ultimo giorno dell'ultimo ciclo in cui la spesa si paga (finanziamenti,
  /// rate, noleggi). Null = non ha una fine (affitto, bollette, abbonamenti):
  /// e il caso di tutte le voci salvate prima di questa versione.
  final DateTime? endDate;

  /// "Chiedimelo dopo": fino a questa data non si ripropone la conferma di
  /// rimozione di una spesa finita.
  final DateTime? endAskAfter;

  const FixedExpense({
    required this.id,
    required this.name,
    required this.amount,
    this.category = '',
    this.endDate,
    this.endAskAfter,
  });

  FixedExpense copyWith({
    String? name,
    double? amount,
    String? category,
    DateTime? endDate,
    DateTime? endAskAfter,
    bool clearEndDate = false,
    bool clearEndAskAfter = false,
  }) =>
      FixedExpense(
        id: id,
        name: name ?? this.name,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        endAskAfter:
            clearEndAskAfter ? null : (endAskAfter ?? this.endAskAfter),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'amount': amount,
        'category': category,
        'endDate': endDate?.toIso8601String(),
        'endAskAfter': endAskAfter?.toIso8601String(),
      };

  factory FixedExpense.fromMap(Map<dynamic, dynamic> m) => FixedExpense(
        id: (m['id'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        category: (m['category'] as String?) ?? '',
        endDate: DateTime.tryParse((m['endDate'] as String?) ?? ''),
        endAskAfter: DateTime.tryParse((m['endAskAfter'] as String?) ?? ''),
      );
}

@immutable
class Goal {
  final String id;
  final String title;
  final double targetAmount;
  final double currentAmount;

  /// Tipo scelto per l'obiettivo (travel, car, home, safety, gift, star):
  /// decide icona e colori quando non c'e una foto.
  final String iconKey;

  /// Foto dell'obiettivo, come percorso RELATIVO alla cartella documenti
  /// dell'app (es. "goals/goal_123.jpg"): l'iPhone puo cambiare il percorso
  /// assoluto dopo un aggiornamento.
  final String? imagePath;

  /// Scadenza facoltativa: serve a calcolare quanto mettere da parte al mese.
  final DateTime? targetDate;

  const Goal({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.currentAmount,
    this.iconKey = 'star',
    this.imagePath,
    this.targetDate,
  });

  double get progress =>
      targetAmount <= 0 ? 0 : (currentAmount / targetAmount).clamp(0, 1);

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'targetAmount': targetAmount,
        'currentAmount': currentAmount,
        'iconKey': iconKey,
        'imagePath': imagePath,
        'targetDate': targetDate?.toIso8601String(),
      };

  factory Goal.fromMap(Map<dynamic, dynamic> m) => Goal(
        id: (m['id'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        targetAmount: ((m['targetAmount'] as num?) ?? 0).toDouble(),
        currentAmount: ((m['currentAmount'] as num?) ?? 0).toDouble(),
        iconKey: (m['iconKey'] as String?) ?? 'star',
        imagePath: m['imagePath'] as String?,
        targetDate: DateTime.tryParse((m['targetDate'] as String?) ?? ''),
      );

  Goal copyWith({
    String? title,
    double? targetAmount,
    double? currentAmount,
    String? iconKey,
    String? imagePath,
    DateTime? targetDate,
    bool clearImage = false,
    bool clearDate = false,
  }) =>
      Goal(
        id: id,
        title: title ?? this.title,
        targetAmount: targetAmount ?? this.targetAmount,
        currentAmount: currentAmount ?? this.currentAmount,
        iconKey: iconKey ?? this.iconKey,
        imagePath: clearImage ? null : (imagePath ?? this.imagePath),
        targetDate: clearDate ? null : (targetDate ?? this.targetDate),
      );
}

@immutable
class SettingsModel {
  // -------------------- LEGACY (compatibilità) --------------------
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final int paydayDay;
  final String? lastSalaryDateIso;
  final bool useRealSalaryCycle;
  final bool isProUnlocked;
  final String? proPlan; // monthly / yearly
  final String? proExpiryDateIso;
  final bool proTrialUsed;
  final bool appLockEnabled;
  final String appLockType; // 'none' | 'biometric' | 'pin' | 'biometric_pin'
  final String? appLockPin;
  final bool appLockSetupCompleted;

  /// Risparmio mensile
  final double monthlySaving;

  /// Obiettivo che riceve in automatico i soldi avanzati a fine ciclo
  /// (null = nessuno).
  final String? autoGoalId;

  /// Inizio del ciclo in corso l'ultima volta che l'app l'ha controllato:
  /// serve a capire quando un ciclo si chiude.
  final String? trackedCycleStartIso;

  /// Notifica "mancano pochi giorni" a fine ciclo.
  final bool cycleEndNoticeEnabled;

  // -------------------- NOTIFICHE --------------------
  /// Mattina: "Oggi puoi spendere..."
  final bool morningBudgetEnabled;
  final int morningBudgetHour;
  final int morningBudgetMinute;

  /// Sera: "Complimenti 🎉" oppure "Hai sforato ⚠️"
  final bool eveningStatusEnabled;
  final int eveningStatusHour;
  final int eveningStatusMinute;

  /// ✅ NUOVA: promemoria inserimento spese (tap → Add spesa)
  final bool expenseReminderEnabled;
  final int expenseReminderHour;
  final int expenseReminderMinute;

  // -------------------- Profilo / onboarding --------------------
  final bool onboardingCompleted;
  final String? profileName;
  final String? profileAgeRange;
  final String? profileJob;
  final String? profileReason;
  final String? profileGoal;
  final String? profileAvatarPath;
  final bool notificationsPermissionRequested;
  final bool proUnlocked;

  /// Giro guidato già visto (o saltato).
  final bool tourCompleted;

  const SettingsModel({
    // legacy
    this.dailyReminderEnabled = false,
    this.dailyReminderHour = 20,
    this.dailyReminderMinute = 0,

    //blocco faceid/pin
    this.appLockEnabled = false,
this.appLockType = 'none',
this.appLockPin,
this.appLockSetupCompleted = false,

   //stpendio
   this.paydayDay = 28,
   this.lastSalaryDateIso,
   this.useRealSalaryCycle = false,
    // app
    this.monthlySaving = 300,
    this.autoGoalId,
    this.trackedCycleStartIso,
    this.cycleEndNoticeEnabled = true,

    // notifiche (default attive)
    this.morningBudgetEnabled = true,
    this.morningBudgetHour = 8,
    this.morningBudgetMinute = 30,

    this.eveningStatusEnabled = true,
    this.eveningStatusHour = 21,
    this.eveningStatusMinute = 30,

    //abbonamento
    this.isProUnlocked = false,
    this.proPlan,
    this.proExpiryDateIso,
    this.proTrialUsed = false,

    // ✅ nuova
    this.expenseReminderEnabled = true,
    this.expenseReminderHour = 20,
    this.expenseReminderMinute = 0,

    // onboarding/profile
    this.onboardingCompleted = false,
    this.profileName,
    this.profileAgeRange,
    this.profileJob,
    this.profileReason,
    this.profileGoal,
    this.profileAvatarPath,
    this.notificationsPermissionRequested = false,
    this.proUnlocked = false,
    this.tourCompleted = false,
  });

  Map<String, dynamic> toMap() => {
        // legacy
        'dailyReminderEnabled': dailyReminderEnabled,
        'dailyReminderHour': dailyReminderHour,
        'dailyReminderMinute': dailyReminderMinute,

        // blocco faceID/ping
        'appLockEnabled': appLockEnabled,
'appLockType': appLockType,
'appLockPin': appLockPin,
'appLockSetupCompleted': appLockSetupCompleted,

        // app
        'monthlySaving': monthlySaving,
        'autoGoalId': autoGoalId,
        'trackedCycleStartIso': trackedCycleStartIso,
        'cycleEndNoticeEnabled': cycleEndNoticeEnabled,
        'paydayDay' : paydayDay,
        'lastSalaryDateIso' : lastSalaryDateIso,
        'useRealSalaryCycle': useRealSalaryCycle,

        // notifiche
        'morningBudgetEnabled': morningBudgetEnabled,
        'morningBudgetHour': morningBudgetHour,
        'morningBudgetMinute': morningBudgetMinute,

'notificationsPermissionRequested': notificationsPermissionRequested,

        'eveningStatusEnabled': eveningStatusEnabled,
        'eveningStatusHour': eveningStatusHour,
        'eveningStatusMinute': eveningStatusMinute,

        //abbonamento
        'isProUnlocked': isProUnlocked,
        'proPlan': proPlan,
        'proExpiryDateIso': proExpiryDateIso,
        'proTrialUsed': proTrialUsed,
        'proUnlocked' : proUnlocked,
        'tourCompleted': tourCompleted,

        // ✅ nuova
        'expenseReminderEnabled': expenseReminderEnabled,
        'expenseReminderHour': expenseReminderHour,
        'expenseReminderMinute': expenseReminderMinute,

        // profile
        'onboardingCompleted': onboardingCompleted,
        'profileName': profileName,
        'profileAgeRange': profileAgeRange,
        'profileJob': profileJob,
        'profileReason': profileReason,
        'profileGoal': profileGoal,
        'profileAvatarPath': profileAvatarPath,
      };

  factory SettingsModel.fromMap(Map<dynamic, dynamic> m) => SettingsModel(
        // legacy
        dailyReminderEnabled: (m['dailyReminderEnabled'] as bool?) ?? false,
        dailyReminderHour: (m['dailyReminderHour'] as int?) ?? 20,
        dailyReminderMinute: (m['dailyReminderMinute'] as int?) ?? 0,

        // blocco faceID/pin
        appLockEnabled: (m['appLockEnabled'] as bool?) ?? false,
appLockType: (m['appLockType'] as String?) ?? 'none',
appLockPin: m['appLockPin'] as String?,
appLockSetupCompleted: (m['appLockSetupCompleted'] as bool?) ?? false,

        // app
        monthlySaving: ((m['monthlySaving'] as num?) ?? 300).toDouble(),
        autoGoalId: m['autoGoalId'] as String?,
        trackedCycleStartIso: m['trackedCycleStartIso'] as String?,
        cycleEndNoticeEnabled: (m['cycleEndNoticeEnabled'] as bool?) ?? true,
        paydayDay: (m['paydayDay'] as int?) ?? 10,
        lastSalaryDateIso: m['lastSalaryDateIso'] as String?,
        useRealSalaryCycle: (m['useRealSalaryCycle'] as bool?) ?? false,

        // notifiche
        morningBudgetEnabled: (m['morningBudgetEnabled'] as bool?) ?? true,
        morningBudgetHour: (m['morningBudgetHour'] as int?) ?? 8,
        morningBudgetMinute: (m['morningBudgetMinute'] as int?) ?? 30,
        
        notificationsPermissionRequested: (m['notificationsPermissionRequested'] as bool?) ?? false,

        eveningStatusEnabled: (m['eveningStatusEnabled'] as bool?) ?? true,
        eveningStatusHour: (m['eveningStatusHour'] as int?) ?? 21,
        eveningStatusMinute: (m['eveningStatusMinute'] as int?) ?? 30,

        //abbonamento
        isProUnlocked: (m['isProUnlocked'] as bool?) ?? false,
        proPlan: m['proPlan'] as String?,
        proExpiryDateIso: m['proExpiryDateIso'] as String?,
        proTrialUsed: (m['proTrialUsed'] as bool?) ?? false,
        proUnlocked: (m['proUnlocked'] as bool?) ?? false,
        // chi usa già l'app (onboarding fatto) non vede il giro, a meno che lo richieda
        tourCompleted: (m['tourCompleted'] as bool?) ??
            ((m['onboardingCompleted'] as bool?) ?? false),

        // ✅ nuova (fallback ai default)
        expenseReminderEnabled: (m['expenseReminderEnabled'] as bool?) ?? true,
        expenseReminderHour: (m['expenseReminderHour'] as int?) ?? 21,
        expenseReminderMinute: (m['expenseReminderMinute'] as int?) ?? 0,

        // profile
        onboardingCompleted: (m['onboardingCompleted'] as bool?) ?? false,
        profileName: m['profileName'] as String?,
        profileAgeRange: m['profileAgeRange'] as String?,
        profileJob: m['profileJob'] as String?,
        profileReason: m['profileReason'] as String?,
        profileGoal: m['profileGoal'] as String?,
        profileAvatarPath: m['profileAvatarPath'] as String?,
      );

  SettingsModel copyWith({
    // legacy
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,

    //blocco faceID/pin
    bool? appLockEnabled,
String? appLockType,
String? appLockPin,
bool? clearAppLockPin,
bool? appLockSetupCompleted,

    // app
    double? monthlySaving,
    String? autoGoalId,
    bool clearAutoGoalId = false,
    String? trackedCycleStartIso,
    bool? cycleEndNoticeEnabled,
    int? paydayDay,
    String? lastSalaryDateIso,
    bool? useRealSalaryCycle,
    bool clearLastSalaryDateIso = false,

    // notifiche
    bool? morningBudgetEnabled,
    int? morningBudgetHour,
    int? morningBudgetMinute,

    bool? notificationsPermissionRequested,

    bool? eveningStatusEnabled,
    int? eveningStatusHour,
    int? eveningStatusMinute,

    //abbonamento
    bool? isProUnlocked,
    String? proPlan,
    String? proExpiryDateIso,
    bool? proTrialUsed,
    bool clearProPlan = false,
    bool clearProExpiryDateIso = false,
    bool? proUnlocked,
    bool? tourCompleted,

    // ✅ nuova
    bool? expenseReminderEnabled,
    int? expenseReminderHour,
    int? expenseReminderMinute,

    // profile
    bool? onboardingCompleted,
    String? profileName,
    String? profileAgeRange,
    String? profileJob,
    String? profileReason,
    String? profileGoal,
    String? profileAvatarPath,

    bool clearProfileName = false,
    bool clearProfileAgeRange = false,
    bool clearProfileJob = false,
    bool clearProfileReason = false,
    bool clearProfileGoal = false,
    bool clearProfileAvatarPath = false,
  }) {
    return SettingsModel(
      // legacy
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,

      //blocco faceID/Pin
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
appLockType: appLockType ?? this.appLockType,
appLockPin: clearAppLockPin == true ? null : (appLockPin ?? this.appLockPin),
appLockSetupCompleted: appLockSetupCompleted ?? this.appLockSetupCompleted,
      
      // app
      monthlySaving: monthlySaving ?? this.monthlySaving,
      autoGoalId: clearAutoGoalId ? null : (autoGoalId ?? this.autoGoalId),
      trackedCycleStartIso:
          trackedCycleStartIso ?? this.trackedCycleStartIso,
      cycleEndNoticeEnabled:
          cycleEndNoticeEnabled ?? this.cycleEndNoticeEnabled,
      paydayDay: paydayDay ?? this.paydayDay,
      lastSalaryDateIso: clearLastSalaryDateIso
    ? null
    : (lastSalaryDateIso ?? this.lastSalaryDateIso),
useRealSalaryCycle: useRealSalaryCycle ?? this.useRealSalaryCycle,

      // notifiche
      morningBudgetEnabled: morningBudgetEnabled ?? this.morningBudgetEnabled,
      morningBudgetHour: morningBudgetHour ?? this.morningBudgetHour,
      morningBudgetMinute: morningBudgetMinute ?? this.morningBudgetMinute,

      notificationsPermissionRequested: notificationsPermissionRequested ?? this.notificationsPermissionRequested,

      eveningStatusEnabled: eveningStatusEnabled ?? this.eveningStatusEnabled,
      eveningStatusHour: eveningStatusHour ?? this.eveningStatusHour,
      eveningStatusMinute: eveningStatusMinute ?? this.eveningStatusMinute,

      //abbonamento
      isProUnlocked: isProUnlocked ?? this.isProUnlocked,
      proPlan: clearProPlan ? null : (proPlan ?? this.proPlan),
      proExpiryDateIso: clearProExpiryDateIso
      ? null
      : (proExpiryDateIso ?? this.proExpiryDateIso),
      proTrialUsed: proTrialUsed ?? this.proTrialUsed,
      proUnlocked: proUnlocked ?? this.proUnlocked,
      tourCompleted: tourCompleted ?? this.tourCompleted,

      // ✅ nuova
      expenseReminderEnabled: expenseReminderEnabled ?? this.expenseReminderEnabled,
      expenseReminderHour: expenseReminderHour ?? this.expenseReminderHour,
      expenseReminderMinute: expenseReminderMinute ?? this.expenseReminderMinute,

      // profile
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      profileName: clearProfileName ? null : (profileName ?? this.profileName),
      profileAgeRange: clearProfileAgeRange ? null : (profileAgeRange ?? this.profileAgeRange),
      profileJob: clearProfileJob ? null : (profileJob ?? this.profileJob),
      profileReason: clearProfileReason ? null : (profileReason ?? this.profileReason),
      profileGoal: clearProfileGoal ? null : (profileGoal ?? this.profileGoal),
      profileAvatarPath: clearProfileAvatarPath ? null : (profileAvatarPath ?? this.profileAvatarPath),
    );
  }
}
@immutable
class UserProfile {
  final String name;
  final String ageRange;
  final String job;
  final String reason;
  final String goal;

  const UserProfile({
    required this.name,
    required this.ageRange,
    required this.job,
    required this.reason,
    required this.goal,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'ageRange': ageRange,
        'job': job,
        'reason': reason,
        'goal': goal,
      };

  factory UserProfile.fromMap(Map<dynamic, dynamic> m) => UserProfile(
        name: (m['name'] as String?) ?? '',
        ageRange: (m['ageRange'] as String?) ?? '',
        job: (m['job'] as String?) ?? '',
        reason: (m['reason'] as String?) ?? '',
        goal: (m['goal'] as String?) ?? '',
      );

  /// Applica i campi profilo ai settings ESISTENTI (senza resettare il resto).
  SettingsModel applyToSettings(SettingsModel base, {bool onboardingCompleted = true}) {
    return base.copyWith(
      onboardingCompleted: onboardingCompleted,
      profileName: name.isEmpty ? null : name,
      profileAgeRange: ageRange.isEmpty ? null : ageRange,
      profileJob: job.isEmpty ? null : job,
      profileReason: reason.isEmpty ? null : reason,
      profileGoal: goal.isEmpty ? null : goal,
    );
  }
}

/// Una spesa gia' prevista (visita, parrucchiere, bollo...). Il budget la
/// riserva da subito; quando la paghi diventa una spesa normale.
@immutable
class PlannedExpense {
  final String id;
  final String title;
  final double amount;
  final DateTime date;
  final String category;

  const PlannedExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.category = 'Varie',
  });

  PlannedExpense copyWith({
    String? title,
    double? amount,
    DateTime? date,
    String? category,
  }) =>
      PlannedExpense(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        date: date ?? this.date,
        category: category ?? this.category,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'date': date.toIso8601String(),
        'category': category,
      };

  factory PlannedExpense.fromMap(Map<dynamic, dynamic> m) => PlannedExpense(
        id: (m['id'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        date: DateTime.tryParse((m['date'] as String?) ?? '') ?? DateTime.now(),
        category: (m['category'] as String?) ?? 'Varie',
      );
}
