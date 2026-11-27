import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationsService {
  NotificationsService._();
  static final NotificationsService instance = NotificationsService._();

  late final FlutterLocalNotificationsPlugin _plugin;

  // -------------------- IDS --------------------
  static const int _morningId = 1000;
  static const int _eveningStatusId = 1002;
  static const int _expenseReminderId = 1003; // ✅ promemoria spese (tap → Add spesa)
  static const int _dailyId = 1001; // legacy
  static const int _testId = 9999;
  static const int _debugId = 8888;

  // Le notifiche con un numero dentro (budget di oggi) non si ripetono ogni
  // giorno con lo stesso testo: se ne programmano una per ciascuno dei
  // prossimi giorni, ognuna con il suo numero. Ogni apertura dell'app le
  // ricalcola. Gli ID da 1000 a 1002 erano le vecchie notifiche ripetute.
  static const int _daysAhead = 7;
  static const int _morningDaysBase = 2000; // 2000..2006
  static const int _dailyDaysBase = 2100; // 2100..2106
  static const int _eveningDaysBase = 2200; // 2200..2206

  // -------------------- CHANNELS --------------------
  static const String _morningChannelId = 'morning_budget';
  static const String _eveningChannelId = 'evening_status';
  static const String _expenseChannelId = 'expense_reminder';
  static const String _dailyChannelId = 'daily_reminder'; // legacy
  static const String _testChannelId = 'test_channel';
  static const String _debugChannelId = 'debug_schedule';

  // -------------------- PAYLOADS --------------------
  static const String payloadOpenAddExpense = 'open_add_expense';

  Future<void> Function(String? payload)? _onTap;

  void setOnNotificationTapHandler(
    Future<void> Function(String? payload) handler,
  ) {
    _onTap = handler;
  }

  Future<void> init(FlutterLocalNotificationsPlugin plugin) async {
  _plugin = plugin;

  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosInit = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );

  const initSettings = InitializationSettings(
    android: androidInit,
    iOS: iosInit,
  );

  await _plugin.initialize(
    settings: initSettings,
    onDidReceiveNotificationResponse: (NotificationResponse r) async {
      try {
        final handler = _onTap;
        if (handler != null) await handler(r.payload);
      } catch (_) {}
    },
  );

  final android = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();

  if (android != null) {
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _morningChannelId,
        'Budget mattina',
        description: 'Notifica del budget giornaliero al mattino',
        importance: Importance.defaultImportance,
      ),
    );

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _dailyChannelId,
        'Promemoria budget',
        description: 'Promemoria con budget di oggi',
        importance: Importance.defaultImportance,
      ),
    );

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _eveningChannelId,
        'Esito giornata',
        description: 'Complimenti se sei in budget, avviso se sfori',
        importance: Importance.defaultImportance,
      ),
    );

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _expenseChannelId,
        'Promemoria spese',
        description: 'Promemoria per inserire le spese della giornata',
        importance: Importance.defaultImportance,
      ),
    );

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _testChannelId,
        'Test',
        description: 'Canale test notifiche',
        importance: Importance.high,
      ),
    );

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _debugChannelId,
        'Debug schedule',
        description: 'Canale debug schedulazione',
        importance: Importance.high,
      ),
    );
  }
}

  // ✅ permessi (Android 13+ / iOS)
  Future<void> requestPermissionsIfNeeded() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();

      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
  }

  // -------------------- DETAILS --------------------

  NotificationDetails _morningDetails() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _morningChannelId,
          'Budget mattina',
          channelDescription: 'Notifica del budget giornaliero al mattino',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );

  NotificationDetails _eveningDetails() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _eveningChannelId,
          'Esito giornata',
          channelDescription: 'Complimenti se sei in budget, avviso se sfori',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );

  NotificationDetails _expenseDetails() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _expenseChannelId,
          'Promemoria spese',
          channelDescription: 'Promemoria per inserire le spese della giornata',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );

  NotificationDetails _testDetails() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _testChannelId,
          'Test',
          channelDescription: 'Canale test notifiche',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );

  NotificationDetails _debugDetails() => const NotificationDetails(
        android: AndroidNotificationDetails(
          _debugChannelId,
          'Debug schedule',
          channelDescription: 'Canale debug schedulazione',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );

      NotificationDetails _dailyDetails() => const NotificationDetails(
      android: AndroidNotificationDetails(
        _dailyChannelId,
        'Promemoria budget',
        channelDescription: 'Promemoria con budget di oggi',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );

  // -------------------- CANCEL --------------------

  Future<void> _cancelDays(int base) async {
    for (var i = 0; i < _daysAhead; i++) {
      await _plugin.cancel(id: base + i);
    }
  }

  Future<void> cancelMorningBudget() async {
    await _plugin.cancel(id: _morningId); // vecchia notifica ripetuta
    await _cancelDays(_morningDaysBase);
  }

  Future<void> cancelEveningStatus() async {
    await _plugin.cancel(id: _eveningStatusId); // vecchia notifica ripetuta
    await _cancelDays(_eveningDaysBase);
  }

  Future<void> cancelExpenseReminder() async =>
      _plugin.cancel(id: _expenseReminderId);
  

  Future<void> cancelAllBudgetNotifications() async {
    await cancelMorningBudget();
    await cancelEveningStatus();
    await cancelDailyReminder();
    await cancelExpenseReminder();
  }

  // -------------------- DEBUG/TEST --------------------

  Future<void> showTestNow() async {
    await _plugin.show(
      id: _testId,
      title: 'Quanto Posso',
      body: 'Notifica di test ✅',
      notificationDetails: _testDetails(),
      payload: payloadOpenAddExpense,
    );
  }

  Future<void> debugScheduleIn10Seconds() async {
    final when = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10));
    await _plugin.zonedSchedule(
      id: _debugId,
      title: 'Debug',
      body: 'Schedulata: arriva ora ✅',
      scheduledDate: when,
      notificationDetails: _debugDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: payloadOpenAddExpense,
    );
  }

  Future<int> pendingCount() async {
    if (!kDebugMode) return 0;
    final pending = await _plugin.pendingNotificationRequests();
    return pending.length;
  }

  // -------------------- HELPERS --------------------

  tz.TZDateTime _nextInstance(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) scheduled = scheduled.add(const Duration(days: 1));
    return scheduled;
  }

  /// Programma una notifica per ciascuno dei prossimi giorni (oggi compreso,
  /// se l'orario non e' ancora passato). [bodyFor] riceve lo scarto in giorni
  /// da oggi (0 = oggi) e restituisce il testo di quel giorno.
  Future<void> _scheduleNextDays({
    required int baseId,
    required int hour,
    required int minute,
    required NotificationDetails details,
    required String Function(int dayOffset) bodyFor,
  }) async {
    final now = tz.TZDateTime.now(tz.local);

    for (var i = 0; i < _daysAhead; i++) {
      // Giorno + i sul calendario (non +24 ore: cosi' l'ora legale non conta).
      final when = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + i,
        hour,
        minute,
      );
      if (!when.isAfter(now)) continue;

      await _plugin.zonedSchedule(
        id: baseId + i,
        title: 'Quanto Posso',
        body: bodyFor(i),
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payloadOpenAddExpense,
      );
    }
  }

  /// Testo "oggi puoi spendere": [amount] null = giorno oltre la fine del ciclo.
  String _budgetBody(double? amount, {String emoji = '💡'}) {
    if (amount == null) {
      return 'Apri Quanto Posso per vedere quanto puoi spendere oggi $emoji'.trimRight();
    }
    if (amount < 0) {
      return 'Sei sopra budget di ~ ${_euro(-amount)}€: oggi meglio andarci piano ⚠️';
    }
    return 'Oggi puoi spendere ~ ${_euro(amount)}€ $emoji'.trimRight();
  }

  String _euro(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

  // -------------------- MATTINA: BUDGET DI OGGI --------------------

  /// [amounts]: quota di ciascun giorno, indice 0 = oggi
  /// (vedi BudgetMath.projectedDailyAmounts).
  Future<void> scheduleMorningBudget({
    required int hour,
    required int minute,
    required List<double?> amounts,
  }) async {
    await cancelMorningBudget();
    await _scheduleNextDays(
      baseId: _morningDaysBase,
      hour: hour,
      minute: minute,
      details: _morningDetails(),
      bodyFor: (i) => _budgetBody(i < amounts.length ? amounts[i] : null),
    );
  }

// -------------------- LEGACY (usato da state.dart) --------------------
/// NON rimuovere: serve per compatibilità con state.dart
Future<void> scheduleDailyBudgetReminder({
  required int hour,
  required int minute,
  required List<double?> amounts,
}) async {
  await cancelDailyReminder();
  await _scheduleNextDays(
    baseId: _dailyDaysBase,
    hour: hour,
    minute: minute,
    details: _dailyDetails(),
    bodyFor: (i) => _budgetBody(i < amounts.length ? amounts[i] : null, emoji: ''),
  );
}

Future<void> cancelDailyReminder() async {
  await _plugin.cancel(id: _dailyId); // vecchia notifica ripetuta
  await _cancelDays(_dailyDaysBase);
}
  // -------------------- SERA: ESITO GIORNATA --------------------

  /// Oggi: esito reale (quota prevista e speso). Giorni successivi: testo
  /// generico, perche' non si sa ancora come andra'.
  Future<void> scheduleEveningStatus({
    required int hour,
    required int minute,
    required double dayAllowance,
    required double spentToday,
  }) async {
    await cancelEveningStatus();

    final inBudget = spentToday <= dayAllowance;
    final diff = (dayAllowance - spentToday);

    final todayBody = inBudget
        ? 'Bravissimo! Sei dentro budget 🎉\nOggi ti restavano ~ ${_euro(diff)}€'
        : 'Hai sforato di ~ ${_euro(-diff)}€ ⚠️\nDomani fai più attenzione 💪';

    await _scheduleNextDays(
      baseId: _eveningDaysBase,
      hour: hour,
      minute: minute,
      details: _eveningDetails(),
      bodyFor: (i) => i == 0
          ? todayBody
          : 'Com\'è andata oggi? Apri Quanto Posso e controlla il tuo budget 🌙',
    );
  }

  // -------------------- ✅ PROMEMORIA INSERIMENTO SPESE --------------------

  Future<void> scheduleExpenseReminder({
    required int hour,
    required int minute,
  }) async {
    final when = _nextInstance(hour, minute);

    await _plugin.zonedSchedule(
      id: _expenseReminderId,
      title: 'Quanto Posso',
      body: 'Hai inserito tutte le spese di oggi? 🧾',
      scheduledDate: when,
      notificationDetails: _expenseDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: payloadOpenAddExpense,
    );
  }
}