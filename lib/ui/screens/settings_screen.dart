import 'dart:async';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/budget_math.dart';
import 'package:quantoposso/services/notifications.dart';
import 'package:quantoposso/services/ai_service.dart';
import 'package:quantoposso/services/salary_cycle.dart';
import 'package:quantoposso/ui/screens/pro_screen.dart';
import 'package:quantoposso/ui/screens/export_screen.dart';
import 'package:quantoposso/ui/screens/import_screen.dart';
import 'package:quantoposso/services/backup_service.dart';
import 'package:quantoposso/ui/screens/security/app_pin_setup_screen.dart';


class SettingsScreen extends StatefulWidget {
  final AppState state;
  const SettingsScreen({super.key, required this.state});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _savingCtrl;
  Timer? _debounce;
  double? _paydayDayDraft;


  @override
  void initState() {
    super.initState();
    _savingCtrl =
        TextEditingController(text: _fmt(widget.state.settings.monthlySaving));
    widget.state.addListener(_syncSavingController);
    _paydayDayDraft = widget.state.settings.paydayDay.toDouble();
  }
Future<void> _pickAvatar() async {
  final picker = ImagePicker();
  final xfile = await picker.pickImage(
    source: ImageSource.gallery,
    imageQuality: 85,
    maxWidth: 512,
  );
  if (xfile == null) return;

  final dir = await getApplicationDocumentsDirectory();
  final avatarDir = Directory('${dir.path}/profile');

  if (!await avatarDir.exists()) {
    await avatarDir.create(recursive: true);
  }

  final oldPath = widget.state.settings.profileAvatarPath;

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final savedFile = File('${avatarDir.path}/avatar_$timestamp.jpg');

  await File(xfile.path).copy(savedFile.path);

  final updated = widget.state.settings.copyWith(
    profileAvatarPath: savedFile.path,
  );

  await widget.state.saveSettings(updated);
  await widget.state.refresh();

  if (oldPath != null && oldPath.isNotEmpty && oldPath != savedFile.path) {
    final oldFile = File(oldPath);
    if (await oldFile.exists()) {
      await oldFile.delete();
    }
  }

  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Foto profilo aggiornata ✅')),
  );
}
Future<void> _clearAvatar() async {
  final oldPath = widget.state.settings.profileAvatarPath;

  if (oldPath != null && oldPath.isNotEmpty) {
    final file = File(oldPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  final updated = widget.state.settings.copyWith(
    clearProfileAvatarPath: true,
  );

  await widget.state.saveSettings(updated);
  await widget.state.refresh();

  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Foto profilo rimossa'),
    ),
  );
}
  @override
  void dispose() {
    widget.state.removeListener(_syncSavingController);
    _debounce?.cancel();
    _savingCtrl.dispose();
    super.dispose();
  }

  void _syncSavingController() {
    final focus = FocusManager.instance.primaryFocus;
    _paydayDayDraft = widget.state.settings.paydayDay.toDouble();
    if (focus != null && focus.hasFocus) return;

    final wanted = _fmt(widget.state.settings.monthlySaving);
    if (_savingCtrl.text != wanted) _savingCtrl.text = wanted;
  }

  static String _fmt(double v) =>
      v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

  double? _parseEuro(String raw) {
    final cleaned = raw.trim().replaceAll('€', '').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned.replaceAll(',', '.'));
  }

  BudgetSnapshot _computeBudget() {
  final now = DateTime.now();

  final cycle = SalaryCycleService.estimateCycle(
    today: now,
    paydayDay: widget.state.settings.paydayDay,
    lastSalaryDateIso: widget.state.settings.lastSalaryDateIso,
    useRealSalaryCycle: widget.state.settings.useRealSalaryCycle,
  );

  final cycleStart = DateTime(
    cycle.start.year,
    cycle.start.month,
    cycle.start.day,
  );

  final cycleEndExclusive = SalaryCycleService.addDays(cycle.end, 1);

  final income = widget.state.incomes
      .where((i) => !i.date.isBefore(cycleStart) && i.date.isBefore(cycleEndExclusive))
      .fold<double>(0, (s, i) => s + i.amount);

  final spentCycle = widget.state.expenses
      .where((e) => !e.date.isBefore(cycleStart) && e.date.isBefore(cycleEndExclusive))
      .fold<double>(0, (s, e) => s + e.amount);

  final fixed = widget.state.fixed.fold<double>(0, (s, f) => s + f.amount);

  final todayStart = DateTime(now.year, now.month, now.day);
  final cycleTotalDays = SalaryCycleService.daysBetween(cycle.start, cycle.end) + 1;
  final cycleRemainingDaysRaw = SalaryCycleService.daysBetween(todayStart, cycle.end) + 1;
  final cycleRemainingDays = cycleRemainingDaysRaw <= 0 ? 1 : cycleRemainingDaysRaw;

  return BudgetMath.compute(
    today: now,
    monthlyIncome: income,
    fixedExpensesTotal: fixed,
    goalMonthlySaving: widget.state.settings.monthlySaving,
    variableSpentThisMonth: spentCycle,
    plannedReserved: widget.state.plannedReservedUntil(cycleEndExclusive),
    cycleTotalDays: cycleTotalDays,
    cycleRemainingDays: cycleRemainingDays,
    variableSpentToday: BudgetMath.spentTodayWeighted(
      widget.state.expenses,
      now,
      cycleRemainingDays,
    ),
    variableSpentTodayFull: BudgetMath.spentTodayFull(
      widget.state.expenses,
      now,
    ),
  );
}

  Future<void> _applyAllSchedules(SettingsModel s) async {
    final snap = _computeBudget();
    final amounts = BudgetMath.projectedDailyAmounts(
      monthRemaining: snap.monthRemaining,
      todayRemaining: snap.todayRemaining,
      cycleRemainingDays: snap.remainingDaysInMonth,
    );

    // Mattina
    if (s.morningBudgetEnabled) {
      await NotificationsService.instance.scheduleMorningBudget(
        hour: s.morningBudgetHour,
        minute: s.morningBudgetMinute,
        amounts: amounts,
      );
    } else {
      await NotificationsService.instance.cancelMorningBudget();
    }

    // Sera
    if (s.eveningStatusEnabled) {
      await NotificationsService.instance.scheduleEveningStatus(
        hour: s.eveningStatusHour,
        minute: s.eveningStatusMinute,
        dayAllowance: snap.plannedToday,
        spentToday: snap.spentToday,
      );
    } else {
      await NotificationsService.instance.cancelEveningStatus();
    }

    // Promemoria spese (DEVONO ESISTERE in SettingsModel + NotificationsService)
    if (s.expenseReminderEnabled) {
      await NotificationsService.instance.scheduleExpenseReminder(
        hour: s.expenseReminderHour,
        minute: s.expenseReminderMinute,
      );
    } else {
      await NotificationsService.instance.cancelExpenseReminder();
    }

    // Fine ciclo e resto: li ricalcola lo stato dell'app.
    await widget.state.refreshNotifications();
  }

  Future<void> _pickTime({
    required int initialHour,
    required int initialMinute,
    required Future<void> Function(TimeOfDay picked) onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );
    if (picked == null) return;

    await onPicked(picked);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Orario impostato: '
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')} ✅',
        ),
      ),
    );
  }

/* da attivare quando si lancia adesso disattivata per check funzione
 void _openExport() {
  if (!widget.state.isProActive) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProScreen(state: widget.state),
      ),
    );
    return;
  }
*/

 void _openExport() {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ExportScreen(state: widget.state),
    ),
  );
}
void _openImport() {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ImportScreen(state: widget.state),
    ),
  );
}

void _openTools() {
  if (!widget.state.isProActive) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProScreen(state: widget.state),
      ),
    );
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ToolsScreen(state: widget.state),
    ),
  );
}
Future<void> _openEmailSupport() async {
  final uri = Uri(
    scheme: 'mailto',
    path: 'quantoposso.app@gmail.com',
    query: 'subject=Supporto Quanto Posso',
  );

  if (await canLaunchUrl(uri)) {
    await launchUrl(uri);
    return;
  }

  if (!mounted) return;
  await Clipboard.setData(const ClipboardData(text: 'quantoposso.app@gmail.com'));
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Email copiata: quantoposso.app@gmail.com'),
    ),
  );
}



void _openSupportPage() {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const _SupportPage(),
    ),
  );
}

void _openPrivacyPage() {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const _PrivacyPage(),
    ),
  );
}

void _openTermsPage() {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const _TermsPage(),
    ),
  );
}

String get _privacyText => '''
Privacy Policy  
Aggiornata al 23/03/2026  

Quanto Posso ("noi", "nostro") rispetta la tua privacy. La presente Informativa descrive come vengono gestite le informazioni quando utilizzi l’applicazione mobile Quanto Posso.

## Dati raccolti

Quanto Posso non raccoglie dati personali, come ad esempio:
- Nome
- Email
- Numero di telefono
- Posizione

Tutti i dati inseriti dall’utente (come spese e informazioni finanziarie) vengono salvati esclusivamente sul dispositivo dell’utente e non vengono trasmessi ai nostri server.

## Utilizzo dei dati

Poiché non raccogliamo dati personali, non utilizziamo, condividiamo o vendiamo alcuna informazione degli utenti.

## Pagamenti

Tutti i pagamenti e gli abbonamenti sono gestiti in modo sicuro da Apple tramite App Store.  
Non abbiamo accesso ai dati di pagamento dell’utente.

## Conservazione dei dati

I dati vengono salvati localmente sul dispositivo dell’utente.  
Se l’app viene disinstallata, i dati potrebbero essere eliminati definitivamente, salvo eventuali backup del dispositivo.

## Servizi di terze parti

L’app non utilizza strumenti di tracciamento, analisi o pubblicità di terze parti.

## Minori

L’app non è destinata a minori di 13 anni e non raccoglie consapevolmente dati personali di minori.

## Modifiche alla presente informativa

Ci riserviamo il diritto di aggiornare la presente Privacy Policy. Eventuali modifiche saranno rese disponibili all’interno dell’app.

## Contatti

Per qualsiasi domanda relativa alla presente informativa, puoi contattarci all’indirizzo:  
quantoposso.app@gmail.com
''';


String get _termsText => '''
Termini di utilizzo – Quanto Posso

Rimando a : https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

Per supporto o informazioni:
quantoposso.app@gmail.com
''';

void _showAppInfo() {
  showAboutDialog(
    context: context,
    applicationName: 'Quanto Posso',
    applicationVersion: 'v1.0',
    applicationLegalese: '© 2026 Quanto Posso',
  );
}
  // ---------------------------------------------------------------------
  // Interfaccia
  // ---------------------------------------------------------------------

  String? _proExpiryLabel(SettingsModel s) {
    final iso = s.proExpiryDateIso;
    if (iso == null) return null;
    final d = DateTime.tryParse(iso);
    if (d == null) return null;
    return DateFormat('dd/MM/yyyy').format(d);
  }

  static String _hhmm(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final s = widget.state.settings;
        final isPro = widget.state.isProActive;
        final topInset = MediaQuery.paddingOf(context).top;
        final bottomInset = MediaQuery.paddingOf(context).bottom;

        final avatarPath = s.profileAvatarPath;
        final hasAvatar = avatarPath != null &&
            avatarPath.isNotEmpty &&
            File(avatarPath).existsSync();
        final ImageProvider? avatarImage =
            hasAvatar ? FileImage(File(avatarPath)) : null;

        return Scaffold(
          backgroundColor: _Ui.bg,
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              _SettingsHero(
                topInset: topInset,
                name: (s.profileName ?? '').trim(),
                avatar: avatarImage,
                isPro: isPro,
                expiry: _proExpiryLabel(s),
                onBack: () => Navigator.of(context).maybePop(),
                onPickAvatar: _pickAvatar,
                onClearAvatar: hasAvatar ? _clearAvatar : null,
                onUpgrade: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ProScreen(state: widget.state),
                    ),
                  );
                },
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 18, 16, 28 + bottomInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMonthCard(s),
                    const SizedBox(height: 14),
                    _buildNotificationsCard(s),
                    if (_kAppLockVisible) ...[
                      const SizedBox(height: 14),
                      _buildSecurityCard(s),
                    ],
                    const _SectionLabel('Privacy'),
                    _buildPrivacyCard(),
                    const _SectionLabel('Strumenti'),
                    _buildToolsCard(isPro),
                    const _SectionLabel('Supporto'),
                    _buildSupportCard(),
                    const SizedBox(height: 22),
                    const Center(
                      child: Text(
                        'Quanto Posso · © 2026',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _Ui.faint,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------- Il tuo mese ----------------------------

  Widget _buildMonthCard(SettingsModel s) {
    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
    final draft = (_paydayDayDraft ?? s.paydayDay.toDouble())
        .clamp(1.0, 31.0)
        .toDouble();

    InputBorder border([Color color = Colors.transparent, double w = 0]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: w == 0 ? BorderSide.none : BorderSide(color: color, width: w),
      );
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconTile(
                icon: Icons.calendar_month_rounded,
                bg: Color(0xFFE6EDFF),
                fg: _Ui.blue,
                size: 42,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: _CardTitle(
                  'Il tuo mese',
                  subtitle: 'Va da stipendio a stipendio',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Il giorno di paga serve a stimare quando inizia e finisce il tuo mese: puoi cambiarlo se cambi lavoro o data di accredito.',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: _Ui.mute,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            decoration: BoxDecoration(
              color: _Ui.bg,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Giorno di paga',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _Ui.mute,
                        ),
                      ),
                      Text(
                        '${s.paydayDay}',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: _Ui.ink,
                          fontFeatures: _Ui.numberFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
                _RoundBtn(
                  icon: Icons.remove_rounded,
                  filled: false,
                  onTap: () async {
                    final newDay = (s.paydayDay - 1).clamp(1, 31).toInt();
                    final updated = s.copyWith(paydayDay: newDay);
                    await widget.state.saveSettings(updated);
                  },
                ),
                const SizedBox(width: 8),
                _RoundBtn(
                  icon: Icons.add_rounded,
                  filled: true,
                  onTap: () async {
                    final newDay = (s.paydayDay + 1).clamp(1, 31).toInt();
                    final updated = s.copyWith(paydayDay: newDay);
                    await widget.state.saveSettings(updated);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: _Ui.blue,
              inactiveTrackColor: const Color(0xFFE2E8F0),
              thumbColor: _Ui.blue,
              overlayColor: _Ui.blue.withValues(alpha: 0.12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
            ),
            child: Slider(
              min: 1,
              max: 31,
              divisions: 30,
              value: draft,
              label: draft.round().toString(),
              onChanged: (v) {
                setState(() => _paydayDayDraft = v);
              },
              onChangeEnd: (v) async {
                final updated = s.copyWith(paydayDay: v.round());
                await widget.state.saveSettings(updated);

                if (mounted) {
                  setState(() => _paydayDayDraft = updated.paydayDay.toDouble());
                }
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '1',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _Ui.faint,
                  ),
                ),
                Text(
                  '31',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _Ui.faint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 1, color: _Ui.line),
          const SizedBox(height: 16),
          Row(
            children: [
              const _IconTile(
                icon: Icons.savings_outlined,
                bg: Color(0xFFDDF6E8),
                fg: _Ui.green,
                size: 42,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: _CardTitle(
                  'Risparmio',
                  subtitle: 'Quanto vuoi mettere da parte ogni mese',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _savingCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () async {
                final v = _parseEuro(_savingCtrl.text);
                if (v == null || v < 0) return;
                await widget.state.saveSettings(
                  widget.state.settings.copyWith(monthlySaving: v),
                );
                await _applyAllSchedules(widget.state.settings);
              });
            },
            decoration: InputDecoration(
              labelText: 'Risparmio mensile',
              prefixText: '€ ',
              helperText: 'Attuale: ${euro.format(s.monthlySaving)}',
              filled: true,
              fillColor: _Ui.bg,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              border: border(),
              enabledBorder: border(),
              focusedBorder: border(_Ui.blue, 1.6),
            ),
          ),
          const SizedBox(height: 12),
          _autoGoalPicker(s),
        ],
      ),
    );
  }

  /// Obiettivo che riceve in automatico i soldi avanzati a fine ciclo.
  Widget _autoGoalPicker(SettingsModel s) {
    Goal? current;
    for (final g in widget.state.goals) {
      if (g.id == s.autoGoalId) current = g;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _pickAutoGoal(s),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: _Ui.bg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.flag_outlined, color: _Ui.blue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'A fine ciclo i soldi avanzati vanno in',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _Ui.mute,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    current?.title ?? 'Nessun obiettivo',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _Ui.mute),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAutoGoal(SettingsModel s) async {
    final goals = widget.state.goals;

    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Dove mettere i soldi avanzati?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'A fine ciclo aggiungo in automatico quello che non hai '
                'speso, risparmio previsto compreso.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _Ui.mute,
                ),
              ),
              const SizedBox(height: 10),
              if (goals.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Non hai ancora obiettivi: creane uno dalla sezione Obiettivi.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _Ui.ink,
                    ),
                  ),
                ),
              for (final g in goals)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    g.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _Ui.ink,
                    ),
                  ),
                  trailing: g.id == s.autoGoalId
                      ? const Icon(Icons.check_circle, color: _Ui.blue)
                      : null,
                  onTap: () => Navigator.pop(ctx, g.id),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Nessuno',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _Ui.mute,
                  ),
                ),
                trailing: s.autoGoalId == null
                    ? const Icon(Icons.check_circle, color: _Ui.blue)
                    : null,
                onTap: () => Navigator.pop(ctx, ''),
              ),
            ],
          ),
        ),
      ),
    );

    if (picked == null) return;

    final updated = picked.isEmpty
        ? s.copyWith(clearAutoGoalId: true)
        : s.copyWith(autoGoalId: picked);
    await widget.state.saveSettings(updated);
    if (mounted) setState(() {});
  }

  // ----------------------------- Notifiche -----------------------------

  Widget _notifBlock({
    required IconData icon,
    required Color bg,
    required Color fg,
    required String title,
    required String subtitle,
    required bool enabled,
    required int hour,
    required int minute,
    required ValueChanged<bool> onToggle,
    required VoidCallback onTime,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Column(
        children: [
          Row(
            children: [
              _IconTile(icon: icon, bg: bg, fg: fg, size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _Ui.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _Ui.mute,
                      ),
                    ),
                  ],
                ),
              ),
              _Toggle(value: enabled, onChanged: onToggle),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: enabled
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, left: 56),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Orario',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _Ui.mute,
                            ),
                          ),
                        ),
                        _TimeChip(text: _hhmm(hour, minute), onTap: onTime),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationsCard(SettingsModel s) {
    const divider = Divider(
      height: 1,
      thickness: 1,
      indent: 74,
      endIndent: 18,
      color: _Ui.line,
    );

    return _Card(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 10, 18, 4),
            child: _CardTitle('Notifiche'),
          ),
          _notifBlock(
            icon: Icons.wb_sunny_outlined,
            bg: const Color(0xFFFFF1D6),
            fg: const Color(0xFFB45309),
            title: 'Budget al mattino',
            subtitle: 'Quanto puoi spendere oggi',
            enabled: s.morningBudgetEnabled,
            hour: s.morningBudgetHour,
            minute: s.morningBudgetMinute,
            onToggle: (v) async {
              await NotificationsService.instance.requestPermissionsIfNeeded();
              final updated = s.copyWith(morningBudgetEnabled: v);
              await widget.state.saveSettings(updated);
              await _applyAllSchedules(updated);
            },
            onTime: () => _pickTime(
              initialHour: s.morningBudgetHour,
              initialMinute: s.morningBudgetMinute,
              onPicked: (t) async {
                final updated = s.copyWith(
                  morningBudgetHour: t.hour,
                  morningBudgetMinute: t.minute,
                );
                await widget.state.saveSettings(updated);
                await _applyAllSchedules(updated);
              },
            ),
          ),
          divider,
          _notifBlock(
            icon: Icons.nights_stay_outlined,
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
            title: 'Esito giornata',
            subtitle: 'Com’è andata oggi',
            enabled: s.eveningStatusEnabled,
            hour: s.eveningStatusHour,
            minute: s.eveningStatusMinute,
            onToggle: (v) async {
              await NotificationsService.instance.requestPermissionsIfNeeded();
              final updated = s.copyWith(eveningStatusEnabled: v);
              await widget.state.saveSettings(updated);
              await _applyAllSchedules(updated);
            },
            onTime: () => _pickTime(
              initialHour: s.eveningStatusHour,
              initialMinute: s.eveningStatusMinute,
              onPicked: (t) async {
                final updated = s.copyWith(
                  eveningStatusHour: t.hour,
                  eveningStatusMinute: t.minute,
                );
                await widget.state.saveSettings(updated);
                await _applyAllSchedules(updated);
              },
            ),
          ),
          divider,
          _notifBlock(
            icon: Icons.edit_notifications_outlined,
            bg: const Color(0xFFFFE9E3),
            fg: _Ui.coral,
            title: 'Promemoria spese',
            subtitle: 'Se dimentichi di inserirle',
            enabled: s.expenseReminderEnabled,
            hour: s.expenseReminderHour,
            minute: s.expenseReminderMinute,
            onToggle: (v) async {
              await NotificationsService.instance.requestPermissionsIfNeeded();
              final updated = s.copyWith(expenseReminderEnabled: v);
              await widget.state.saveSettings(updated);
              await _applyAllSchedules(updated);
            },
            onTime: () => _pickTime(
              initialHour: s.expenseReminderHour,
              initialMinute: s.expenseReminderMinute,
              onPicked: (t) async {
                final updated = s.copyWith(
                  expenseReminderHour: t.hour,
                  expenseReminderMinute: t.minute,
                );
                await widget.state.saveSettings(updated);
                await _applyAllSchedules(updated);
              },
            ),
          ),
          divider,
          _SettingsRow(
            icon: Icons.flag_outlined,
            bg: const Color(0xFFF1EEFF),
            fg: const Color(0xFF6D5BF6),
            title: 'Fine ciclo',
            subtitle: 'Incoraggiamento o avviso negli ultimi giorni',
            trailing: _Toggle(
              value: s.cycleEndNoticeEnabled,
              onChanged: (v) async {
                await NotificationsService.instance
                    .requestPermissionsIfNeeded();
                final updated = s.copyWith(cycleEndNoticeEnabled: v);
                await widget.state.saveSettings(updated);
                await _applyAllSchedules(updated);
              },
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------- Sicurezza -----------------------------
  // Nascosta come nella versione precedente: per mostrarla basta mettere
  // _kAppLockVisible = true (in cima a questo file).

  Future<void> _onAppLockToggle(bool v, SettingsModel s) async {
    if (!v) {
      final updated = s.copyWith(
        appLockEnabled: false,
        appLockType: 'none',
        clearAppLockPin: true,
      );
      await widget.state.saveSettings(updated);
      return;
    }

    if (!mounted) return;
    _showLockSheet(s);
  }

  Widget _lockOption({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Material(
      color: _Ui.bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              _IconTile(
                icon: icon,
                bg: const Color(0xFFE6EDFF),
                fg: _Ui.blue,
                size: 40,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _Ui.ink,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _Ui.faint),
            ],
          ),
        ),
      ),
    );
  }

  void _showLockSheet(SettingsModel s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Scegli il blocco app',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _Ui.ink,
                  ),
                ),
                const SizedBox(height: 16),
                _lockOption(
                  icon: Icons.face_rounded,
                  title: 'Face ID / impronta',
                  onTap: () async {
                    Navigator.of(context).pop();
                    final updated = s.copyWith(
                      appLockEnabled: true,
                      appLockType: 'biometric',
                      clearAppLockPin: true,
                      appLockSetupCompleted: true,
                    );
                    await widget.state.saveSettings(updated);
                  },
                ),
                const SizedBox(height: 10),
                _lockOption(
                  icon: Icons.pin_rounded,
                  title: 'PIN a 4 cifre',
                  onTap: () async {
                    Navigator.of(context).pop();

                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AppPinSetupScreen(
                          onCompleted: (pin) async {
                            final updated = widget.state.settings.copyWith(
                              appLockEnabled: true,
                              appLockType: 'pin',
                              appLockPin: pin,
                              appLockSetupCompleted: true,
                            );
                            await widget.state.saveSettings(updated);
                            if (!mounted) return;
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _lockOption(
                  icon: Icons.security_rounded,
                  title: 'Biometria + PIN',
                  onTap: () async {
                    Navigator.of(context).pop();

                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AppPinSetupScreen(
                          onCompleted: (pin) async {
                            final updated = widget.state.settings.copyWith(
                              appLockEnabled: true,
                              appLockType: 'biometric_pin',
                              appLockPin: pin,
                              appLockSetupCompleted: true,
                            );
                            await widget.state.saveSettings(updated);
                            if (!mounted) return;
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSecurityCard(SettingsModel s) {
    final typeLabel = switch (s.appLockType) {
      'biometric' => 'Face ID / impronta',
      'pin' => 'PIN a 4 cifre',
      'biometric_pin' => 'Biometria + PIN',
      _ => 'Nessuno',
    };

    return _Card(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          _SettingsRow(
            icon: Icons.lock_outline_rounded,
            bg: const Color(0xFFDDF6E8),
            fg: _Ui.green,
            title: 'Blocca app',
            subtitle: s.appLockEnabled
                ? 'Protezione attiva · $typeLabel'
                : 'Protezione disattivata',
            trailing: _Toggle(
              value: s.appLockEnabled,
              onChanged: (v) => _onAppLockToggle(v, s),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------ Privacy ------------------------------

  Widget _buildPrivacyCard() {
    return const _Card(
      padding: EdgeInsets.fromLTRB(0, 8, 0, 14),
      child: _AiConsentRow(),
    );
  }

  // ----------------------------- Strumenti -----------------------------

  Widget _buildToolsCard(bool isPro) {
    return _Card(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          _SettingsRow(
            icon: Icons.table_view_rounded,
            bg: const Color(0xFFDDF6E8),
            fg: _Ui.green,
            title: 'Importa movimenti',
            subtitle: isPro
                ? 'Da Excel o CSV, con categorie automatiche'
                : 'Da Excel o CSV · 2 import gratis al mese',
            trailing: const Icon(Icons.chevron_right_rounded, color: _Ui.faint),
            onTap: _openImport,
          ),
          const Divider(
            height: 1,
            thickness: 1,
            indent: 74,
            endIndent: 18,
            color: _Ui.line,
          ),
          _SettingsRow(
            icon: Icons.ios_share_rounded,
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
            title: 'Esporta e backup',
            subtitle: 'Esporta i dati, crea e ripristina un backup',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isPro) ...[
                  const _ProBadge(),
                  const SizedBox(width: 8),
                ],
                const Icon(Icons.chevron_right_rounded, color: _Ui.faint),
              ],
            ),
            onTap: _openTools,
          ),
        ],
      ),
    );
  }

  // ----------------------------- Supporto -----------------------------

  Widget _buildSupportCard() {
    const divider = Divider(
      height: 1,
      thickness: 1,
      indent: 74,
      endIndent: 18,
      color: _Ui.line,
    );
    const chevron = Icon(Icons.chevron_right_rounded, color: _Ui.faint);

    return _Card(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          _SettingsRow(
            icon: Icons.support_agent_outlined,
            bg: const Color(0xFFFFF1D6),
            fg: const Color(0xFFB45309),
            title: 'Assistenza',
            trailing: chevron,
            onTap: _openSupportPage,
          ),
          divider,
          _SettingsRow(
            icon: Icons.privacy_tip_outlined,
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
            title: 'Privacy Policy',
            trailing: chevron,
            onTap: _openPrivacyPage,
          ),
          divider,
          _SettingsRow(
            icon: Icons.gavel_outlined,
            bg: const Color(0xFFF1F5F9),
            fg: const Color(0xFF475569),
            title: 'Termini e condizioni',
            trailing: chevron,
            onTap: _openTermsPage,
          ),
          divider,
          _SettingsRow(
            icon: Icons.mail_outline_rounded,
            bg: const Color(0xFFFFE9E3),
            fg: _Ui.coral,
            title: 'Contattaci',
            subtitle: 'quantoposso.app@gmail.com',
            trailing: chevron,
            onTap: _openEmailSupport,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stile e componenti (nuova grafica)
// ---------------------------------------------------------------------------

/// Metti true per mostrare di nuovo la sezione "Blocca app" nelle impostazioni.
/// (Era nascosta anche nella versione precedente.)
const bool _kAppLockVisible = false;

class _Ui {
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const faint = Color(0xFF94A3B8);
  static const bg = Color(0xFFF4F6FB);
  static const blue = Color(0xFF2F5BFF);
  static const navy = Color(0xFF12349F);
  static const coral = Color(0xFFF0512F);
  static const green = Color(0xFF16A34A);
  static const violet = Color(0xFF6D5BF6);
  static const gold = Color(0xFFF5B63D);
  static const line = Color(0xFFEDF1F8);

  static const numberFeatures = [FontFeature.tabularFigures()];

  static List<BoxShadow> shadow([double alpha = 0.06]) => [
        BoxShadow(
          color: ink.withValues(alpha: alpha),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];
}

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: _Ui.shadow(),
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final double size;

  const _IconTile({
    required this.icon,
    required this.bg,
    required this.fg,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(icon, color: fg, size: size * 0.5),
    );
  }
}

class _CardTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _CardTitle(this.title, {this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: _Ui.ink,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _Ui.mute,
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 24, 6, 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
          color: _Ui.mute,
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _Toggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? _Ui.blue
            : const Color(0xFFCBD5E1);
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }
}

class _TimeChip extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _TimeChip({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE6EDFF),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.schedule_rounded, size: 15, color: _Ui.blue),
              const SizedBox(width: 6),
              Text(
                text,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _Ui.blue,
                  fontFeatures: _Ui.numberFeatures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  const _RoundBtn({
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? _Ui.blue : Colors.white,
      elevation: filled ? 0 : 1.5,
      shadowColor: _Ui.ink.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 22,
            color: filled ? Colors.white : _Ui.ink,
          ),
        ),
      ),
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _Ui.gold,
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Text(
        'PRO',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
          color: Color(0xFF5A3A00),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            _IconTile(icon: icon, bg: bg, fg: fg, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _Ui.ink,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _Ui.mute,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Consenso all'analisi AI delle note: si puo dare o ritirare in ogni momento.
class _AiConsentRow extends StatefulWidget {
  const _AiConsentRow();

  @override
  State<_AiConsentRow> createState() => _AiConsentRowState();
}

class _AiConsentRowState extends State<_AiConsentRow> {
  bool _value = false;

  @override
  void initState() {
    super.initState();
    AiService.instance.consentDecision().then((v) {
      if (mounted) setState(() => _value = v == true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SettingsRow(
          icon: Icons.auto_awesome_rounded,
          bg: const Color(0xFFF1EEFF),
          fg: _Ui.violet,
          title: 'Analisi AI delle note',
          subtitle: 'Categoria e peso della spesa (Pro)',
          trailing: _Toggle(
            value: _value,
            onChanged: (v) async {
              setState(() => _value = v);
              await AiService.instance.setConsent(v);
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 2, 18, 0),
          child: Text(
            'Se attiva, il testo della nota e l\'importo vengono inviati al nostro '
            'server e ad Anthropic per proporre categoria e peso della spesa. '
            'Se disattiva, non viene inviato nulla.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: _Ui.mute,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsHero extends StatelessWidget {
  final double topInset;
  final String name;
  final ImageProvider? avatar;
  final bool isPro;
  final String? expiry;
  final VoidCallback onBack;
  final VoidCallback onPickAvatar;
  final VoidCallback? onClearAvatar;
  final VoidCallback onUpgrade;

  const _SettingsHero({
    required this.topInset,
    required this.name,
    required this.avatar,
    required this.isPro,
    required this.expiry,
    required this.onBack,
    required this.onPickAvatar,
    required this.onClearAvatar,
    required this.onUpgrade,
  });

  Widget _avatar() {
    final initial =
        name.isEmpty ? null : String.fromCharCode(name.runes.first).toUpperCase();

    return GestureDetector(
      onTap: onPickAvatar,
      child: SizedBox(
        width: 88,
        height: 88,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.85),
                  width: 3,
                ),
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF9A8B), _Ui.violet],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                image: avatar == null
                    ? null
                    : DecorationImage(image: avatar!, fit: BoxFit.cover),
              ),
              child: avatar != null
                  ? null
                  : (initial != null
                      ? Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.person_rounded,
                          size: 38,
                          color: Colors.white,
                        )),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  size: 16,
                  color: _Ui.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _planPill() {
    if (isPro) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF5B63D), Color(0xFFF59E0B)],
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.workspace_premium_rounded,
              size: 15,
              color: Color(0xFF5A3A00),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                expiry == null ? 'Pro attivo' : 'Pro attivo · fino al $expiry',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF5A3A00),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onUpgrade,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Piano gratuito · Passa a Pro',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, topInset + 10, 20, 30),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
        gradient: LinearGradient(
          begin: Alignment(-0.4, -1),
          end: Alignment(0.6, 1),
          colors: [Color(0xFF0A1640), Color(0xFF12349F), Color(0xFF2F5BFF)],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -120,
            top: -110,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x886D5BF6), Color(0x006D5BF6)],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Material(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onBack,
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Impostazioni',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _avatar(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Il tuo profilo' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _planPill(),
                        ),
                        const SizedBox(height: 6),
                        if (onClearAvatar != null)
                          GestureDetector(
                            onTap: onClearAvatar,
                            child: Text(
                              'Rimuovi foto',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                                decorationColor:
                                    Colors.white.withValues(alpha: 0.6),
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                          )
                        else
                          Text(
                            'Tocca la foto per cambiarla',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* -------------------- BACKGROUND (TOP LEVEL) -------------------- */

class _BlueHeaderBackground extends StatelessWidget {
  const _BlueHeaderBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF1D4ED8),
              Color(0xFF2563EB),
              Color(0xFFF4F6FA),
              Color(0xFFF4F6FA),
            ],
            stops: [0.0, 0.38, 0.38, 1.0],
          ),
        ),
        child: CustomPaint(painter: _WavesPainter()),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.10);
    final path = Path()
      ..moveTo(0, size.height * 0.16)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.10,
        size.width * 0.55,
        size.height * 0.18,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.26,
        size.width,
        size.height * 0.20,
      )
      ..lineTo(size.width, 0)
      ..lineTo(0, 0)
      ..close();

    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/* -------------------- GLASS CARD (TOP LEVEL) -------------------- */

class _GlassCard extends StatelessWidget {
  final Widget child;
  final double radius;

  const _GlassCard({required this.child, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                blurRadius: 22,
                offset: const Offset(0, 14),
                color: Colors.black.withValues(alpha: 0.10),
              ),
            ],
          ),
          child: child,   
        ),

      ),
    );
  }
}
class _SupportPage extends StatelessWidget {
  const _SupportPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assistenza')),
      body: const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Hai bisogno di aiuto con Quanto Posso?\n\n'
          'Puoi contattare il supporto scrivendo a:\n\n'
          'quantoposso.app@gmail.com',
        ),
      ),
    );
  }
}
class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  Future<void> _openPrivacy(BuildContext context) async {
    final uri = Uri.parse(
      'https://victorious-argon-075.notion.site/Privacy-Policy-Quanto-Posso-32cdb36f4b6080e4b1dae80dd3b5aa7c',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Impossibile aprire la Privacy Policy')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Consulta la Privacy Policy completa al link qui sotto.',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => _openPrivacy(context),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Apri Privacy Policy'),
            ),
            const SizedBox(height: 8),
            const Divider(),
            const _AiConsentTile(),
          ],
        ),
      ),
    );
  }
}

/// Consenso all'analisi AI delle note: si puo dare o ritirare in ogni momento.
class _AiConsentTile extends StatefulWidget {
  const _AiConsentTile();

  @override
  State<_AiConsentTile> createState() => _AiConsentTileState();
}

class _AiConsentTileState extends State<_AiConsentTile> {
  bool _value = false;

  @override
  void initState() {
    super.initState();
    AiService.instance.consentDecision().then((v) {
      if (mounted) setState(() => _value = v == true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Analisi AI delle note (Pro)'),
      subtitle: const Text(
        'Se attiva, il testo della nota e l\'importo vengono inviati al nostro '
        'server e ad Anthropic per proporre categoria e peso della spesa. '
        'Se disattiva, non viene inviato nulla.',
      ),
      value: _value,
      onChanged: (v) async {
        setState(() => _value = v);
        await AiService.instance.setConsent(v);
      },
    );
  }
}
class _TermsPage extends StatelessWidget {
  const _TermsPage();

  Future<void> _openTerms(BuildContext context) async {
    final uri = Uri.parse(
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Impossibile aprire i Termini di utilizzo')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Termini e condizioni')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Quanto Posso utilizza i Termini di utilizzo standard Apple per gli abbonamenti auto-rinnovabili.',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => _openTerms(context),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Apri Termini di utilizzo'),
            ),
          ],
        ),
      ),
    );
  }
}
class ToolsScreen extends StatefulWidget {
  final AppState state;
  const ToolsScreen({super.key, required this.state});
  

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
   bool _showBackupInfo = false;

Widget _backupInfoCard(ThemeData theme) {
  return _GlassCard(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              setState(() {
                _showBackupInfo = !_showBackupInfo;
              });
            },
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Come funziona il backup?',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Icon(
                  _showBackupInfo
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: Colors.grey.shade700,
                ),
              ],
            ),
          ),
          if (_showBackupInfo) ...[
            const SizedBox(height: 14),
            Text(
              'QuantoPosso salva automaticamente una copia locale dei tuoi dati sul dispositivo ogni volta che modifichi spese, entrate, uscite fisse, obiettivi o impostazioni.',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Questo ti permette di:',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const _BackupBullet(text: 'ripristinare rapidamente l’ultimo backup automatico'),
            const _BackupBullet(text: 'esportare un backup manuale quando vuoi'),
            const _BackupBullet(text: 'importare un backup salvato in precedenza'),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Importante: il backup automatico è locale. Se disinstalli l’app o azzeri il dispositivo, i backup automatici potrebbero non essere recuperabili. Per maggiore sicurezza usa anche “Crea backup”.',
                style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

  Future<void> _showBusyDialog({
    required String text,
  }) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.6),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDoneSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmRestore() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Text(
          'Ripristinare backup?',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: const Text(
          'Il ripristino sostituirà tutti i dati attuali con quelli del backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continua'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const _BlueHeaderBackground(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Strumenti',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFB300),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [

                      const SizedBox(height: 8),

                      _backupInfoCard(theme),

                      const SizedBox(height: 12),

                      _GlassCard(
                        child: Column(
                          children: [
                            _ToolTile(
                              icon: Icons.ios_share_rounded,
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF2563EB),
                                  Color(0xFF7C3AED),
                                ],
                              ),
                              title: 'Esporta dati',
                              subtitle: 'PDF e CSV premium',
                              badge: 'PDF',
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ExportScreen(state: widget.state),
                                  ),
                                );
                              },
                            ),

                            const Divider(height: 1),

                            _ToolTile(
                              icon: Icons.cloud_upload_rounded,
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF22C55E),
                                  Color(0xFF16A34A),
                                ],
                              ),
                              title: 'Crea backup',
                              subtitle: 'Salva tutti i dati dell\'app',
                              badge: 'Backup',
                              onTap: () async {
                                await _showBusyDialog(
                                  text: 'Sto creando il backup...',
                                );

                                try {
                                  await BackupService.instance.exportBackup(widget.state);

                                  if (mounted) Navigator.of(context).pop();

                                  _showDoneSnack('Backup creato con successo ✅');
                                } catch (_) {
                                  if (mounted) Navigator.of(context).pop();

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Errore durante il backup'),
                                    ),
                                  );
                                }
                              },
                            ),

                            const Divider(height: 1),

                            _ToolTile(
                              icon: Icons.cloud_download_rounded,
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFFF59E0B),
                                  Color(0xFFF97316),
                                ],
                              ),
                              title: 'Ripristina backup',
                              subtitle: 'Importa dati da backup',
                              badge: 'Restore',
                              onTap: () async {
                                final ok = await _confirmRestore();
                                if (!ok) return;

                                await _showBusyDialog(
                                  text: 'Sto ripristinando il backup...',
                                );

                                try {
                                  await BackupService.instance.importBackup(widget.state);

                                  if (mounted) Navigator.of(context).pop();

                                  _showDoneSnack('Backup ripristinato ✅');
                                } catch (_) {
                                  if (mounted) Navigator.of(context).pop();

                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Errore durante il ripristino'),
                                    ),
                                  );
                                }
                              },
                            ),

                            const Divider(height: 1),

                            _ToolTile(
                              icon: Icons.table_view_rounded,
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF14B8A6),
                                  Color(0xFF0D9488),
                                ],
                              ),
                              title: 'Importa movimenti',
                              subtitle: 'Da Excel o CSV, con categorie automatiche',
                              badge: 'Excel',
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ImportScreen(state: widget.state),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      _GlassCard(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFB300)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.workspace_premium_rounded,
                                  color: Color(0xFFFFB300),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'I backup proteggono spese, entrate e obiettivi.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackupBullet extends StatelessWidget {
  final String text;

  const _BackupBullet({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(
              Icons.check_circle_rounded,
              size: 16,
              color: Color(0xFF16A34A),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  final IconData icon;
  final Gradient gradient;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  const _ToolTile({
    required this.icon,
    required this.gradient,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      leading: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: Colors.white),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w900,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badge,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Icon(
            Icons.chevron_right_rounded,
            color: Colors.grey,
          ),
        ],
      ),
    );
  }
}
