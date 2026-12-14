import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:quantoposso/app/state.dart';
import 'dashboard_screen.dart' as dash;
import 'movements_screen.dart' as mov;
import 'add_movement_screen.dart' as add;
import 'fixed_screen.dart' as fix;
import 'goals_screen.dart' as goal;
import 'package:quantoposso/ui/screens/settings_screen.dart';
import 'faq_screen.dart';
import '../../services/salary_cycle.dart';
import 'package:quantoposso/ui/screens/pro_screen.dart';
import 'package:quantoposso/ui/screens/statistics_screen.dart';
import 'package:quantoposso/ui/screens/import_screen.dart';
import '../widgets/guided_tour.dart';
import '../widgets/format.dart';
import 'package:quantoposso/ui/screens/security/app_lock_screen.dart';

class HomeShell extends StatefulWidget {
  final AppState state;
  const HomeShell({super.key, required this.state});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int index = 0;
  int addMode = 0; // 0 = spesa, 1 = entrata 
  bool _locked = false; //da mettere true per riattivare il blocco con codice o faceid
  bool _isCheckingLock = false;
  bool _endDialogOpen = false;

  // ---- giro guidato ----
  bool _tourActive = false;
  int _tourStart = 0;
  int _tourRun = 0;
  int? _tourPausedAt;
  List<TourStep> _tourSteps = const [];

@override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Primo avvio: parte il giro guidato.
    if (!widget.state.settings.tourCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) _startTour();
        });
      });
    }

    // Spese fisse a termine finite: chiede se rimuoverle.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) _checkEndedFixed();
      });
    });

    //WidgetsBinding.instance.addPostFrameCallback((_) {
    //  _checkLock();
   // });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

//da togliere commenti per riattivare blocco pin/facedid/figerprint
@override
void didChangeAppLifecycleState(AppLifecycleState state) {
 // if (state == AppLifecycleState.paused ||
   //   state == AppLifecycleState.inactive) {
    //_locked = true;
 // }

  if (state == AppLifecycleState.resumed) {
    widget.state.refreshNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _locked && !_isCheckingLock) {
        _checkLock();
      }
      if (mounted) _checkEndedFixed();
    });
  }
}

  /// Per ogni spesa fissa a termine finita chiede: "Hai finito di pagare X?".
  /// Una alla volta; non parte durante il giro guidato o se c'e' gia' un
  /// dialogo aperto.
  Future<void> _checkEndedFixed() async {
    if (_endDialogOpen || _tourActive || _locked || !mounted) return;
    _endDialogOpen = true;

    try {
      // Si ricalcola a ogni giro: dopo una scelta la lista cambia.
      while (mounted && !_tourActive) {
        final due = widget.state.fixedDueForRemoval;
        if (due.isEmpty) break;

        final f = due.first;
        final choice = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Text('Hai finito di pagare \u00ab${f.name}\u00bb?'),
            content: Text(
              'L\'ultima rata era prevista entro il '
              '${dateLabel(f.endDate ?? DateTime.now())}.\n\n'
              'Se la rimuovi, il tuo budget sale di ${euro(f.amount)} al mese.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'later'),
                child: const Text('Chiedimelo dopo'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'keep'),
                child: const Text('Tienila'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'remove'),
                child: const Text('Rimuovi'),
              ),
            ],
          ),
        );

        if (!mounted) break;

        if (choice == 'remove') {
          await widget.state.deleteFixed(f.id);
          if (!mounted) break;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Spesa rimossa \u2705 Hai ${euro(f.amount)} in pi\u00f9 al mese.',
              ),
            ),
          );
        } else if (choice == 'keep') {
          await widget.state.keepFixedForever(f.id);
        } else {
          // "Chiedimelo dopo", ma anche chiusura inattesa: si rimanda, cosi'
          // il ciclo while non riparte subito con la stessa spesa.
          await widget.state.snoozeFixedEnd(f.id);
        }
      }
    } finally {
      _endDialogOpen = false;
    }
  }

  Future<void> _checkLock() async {
  if (_isCheckingLock) return;
  _isCheckingLock = true;

  final s = widget.state.settings;

  if (!s.appLockEnabled || !s.appLockSetupCompleted) {
    if (mounted) {
      setState(() => _locked = false);
    }
    _isCheckingLock = false;
    return;
  }

  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AppLockScreen(
        type: s.appLockType,
        pin: s.appLockPin,
      ),
    ),
  );

  if (!mounted) {
    _isCheckingLock = false;
    return;
  }

  if (result == true) {
    setState(() => _locked = false);
  } else {
    setState(() => _locked = true);
  }

  _isCheckingLock = false;
}

Widget _bottomItem({
  required IconData icon,
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) {
  const selectedColor = Color(0xFF2563EB);
  const normalColor = Color(0xFF6B7280);

  return GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: SizedBox(
      width: 58,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: selected ? selectedColor : normalColor,
            size: selected ? 24 : 22,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? selectedColor : normalColor,
            ),
          ),
        ],
      ),
    ),
  );
}
  int? _pendingAddMode; // 0=spesa 1=entrata
  void _go(int i) {
    if (i == index) return;
    setState(() => index = i);

    // Tornando alla Home dopo l'inserimento dello stipendio, il giro riprende.
    if (i == 0 && _tourPausedAt != null) _resumeTourAfterAdd();
  }

  // ------------------------- giro guidato -------------------------

  List<TourStep> _buildTourSteps() {
    final needIncome = widget.state.incomes.isEmpty;

    return [
      TourStep(
        title: 'Facciamo un giro veloce?',
        text: needIncome
            ? 'Per iniziare serve una cosa sola: il tuo stipendio. '
                'Poi ti mostro il resto in 30 secondi.'
            : 'Ti mostro le poche cose che ti servono. Ci vogliono 30 secondi.',
        nextLabel: 'Iniziamo',
      ),
      if (needIncome)
        TourStep(
          target: TourKeys.cta,
          radius: 999,
          title: 'Prima di tutto: segna il tuo stipendio',
          text: 'Tocca “Aggiungi entrata” e scrivi quanto ricevi ogni mese.',
          why: 'Senza entrate l’app non sa quanto hai a disposizione, '
              'e la cifra di oggi resta a zero.',
          nextLabel: 'Aggiungi stipendio',
          pausesTour: true,
        ),
      TourStep(
        target: TourKeys.fisse,
        title: 'Poi le spese che tornano ogni mese',
        text: 'Nella tab Fisse metti affitto, bollette, rate e abbonamenti.',
        why: 'Si tolgono dal budget da sole: quello che resta è davvero tuo da spendere.',
      ),
      TourStep(
        target: TourKeys.amount,
        title: 'Ecco la tua cifra di oggi',
        text: 'È quanto puoi spendere oggi senza rovinare il tuo obiettivo di risparmio.',
        why: 'Così non devi fare conti: ti basta guardare questa.',
      ),
      TourStep(
        target: TourKeys.cycle,
        radius: 999,
        title: 'Il tuo mese va da stipendio a stipendio',
        text: 'Qui vedi quando inizia e quando finisce il tuo ciclo.',
        why: 'La cifra di oggi si calcola dividendo quello che ti resta '
            'per i giorni che mancano allo stipendio.',
      ),
      TourStep(
        target: TourKeys.cta,
        radius: 999,
        title: 'Tocca qui quando spendi',
        text: 'Scrivi importo e nota: categoria e peso si compilano da soli.',
        why: 'Più spese segni, più la cifra di oggi è precisa.',
      ),
      TourStep(
        target: TourKeys.mic,
        radius: 999,
        title: 'Oppure dillo a voce',
        text: 'Tocca il microfono e di’, per esempio, “12 euro pizza”.',
        why: 'È più veloce quando sei in giro. Prima di salvare controlli sempre quello che ha capito.',
      ),
      TourStep(
        target: TourKeys.fab,
        radius: 999,
        title: 'Il + aggiunge spese ed entrate',
        text: 'Quando arriva un rimborso, un bonus o un’entrata extra, segnala anche quella.',
        why: 'Se non la segni, l’app non sa che hai più soldi e la cifra resta bassa.',
      ),
      TourStep(
        target: TourKeys.premi,
        title: 'Qui ci sono i tuoi obiettivi',
        text: 'Un viaggio, un’auto, il fondo emergenze: scegli una foto e guarda i progressi.',
        why: 'Vedere quanto manca aiuta a non mollare.',
      ),
      TourStep(
        target: TourKeys.menu,
        radius: 16,
        title: 'Nel menu c’è tutto il resto',
        text: 'Statistiche, import dell’estratto conto da Excel, impostazioni e FAQ.',
        why: 'Se ti blocchi, nelle FAQ trovi le risposte e puoi rivedere questo giro.',
      ),
      const TourStep(
        title: 'Sei pronto!',
        text: 'Parti segnando la prima spesa di oggi: il resto lo fa l’app.',
        nextLabel: 'Inizia a usare l’app',
      ),
    ];
  }

  void _startTour() {
    if (!mounted) return;
    setState(() {
      index = 0;
      _tourSteps = _buildTourSteps();
      _tourStart = 0;
      _tourPausedAt = null;
      _tourRun++;
      _tourActive = true;
    });
  }

  /// Dalle FAQ: "Rivedi il giro".
  void _replayTour() {
    if (!mounted) return;
    setState(() => index = 0);
    Future.delayed(const Duration(milliseconds: 450), _startTour);
  }

  void _onTourPause(int stepIndex) {
    setState(() {
      _tourActive = false;
      _tourPausedAt = stepIndex;
    });
    openAdd(mode: 1); // apre la schermata Entrata
  }

  void _resumeTourAfterAdd() {
    final paused = _tourPausedAt;
    if (paused == null) return;
    _tourPausedAt = null;

    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      final gotIncome = widget.state.incomes.isNotEmpty;
      final next = gotIncome ? paused + 1 : paused;
      setState(() {
        _tourStart = next >= _tourSteps.length ? _tourSteps.length - 1 : next;
        _tourRun++;
        _tourActive = true;
      });
    });
  }

  Future<void> _finishTour() async {
    if (mounted) {
      setState(() {
        _tourActive = false;
        _tourPausedAt = null;
      });
    }
    final s = widget.state.settings;
    if (!s.tourCompleted) {
      await widget.state.saveSettings(s.copyWith(tourCompleted: true));
    }
  }

  void _openSettings() {
  Navigator.pop(context); // chiude drawer
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SettingsScreen(state: widget.state),
    ),
  );
}

  void _openFaq() {
    Navigator.pop(context); // chiude drawer
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FaqScreen(
          onReplayTour: () {
            Navigator.of(context).pop(); // chiude le FAQ
            _replayTour();
          },
        ),
      ),
    );
  }

  void _openTools() {
  Navigator.pop(context); // chiude il drawer

  if (!widget.state.isProActive) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProScreen(state: widget.state),
      ),
    );
    return;
  }

  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ToolsScreen(state: widget.state),
    ),
  );
}


 void _openStatistics() {
  Navigator.pop(context); // chiude drawer

  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => StatisticsScreen(state: widget.state),
    ),
  );
}

  void _openImport() {
    Navigator.pop(context); // chiude drawer
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImportScreen(state: widget.state),
      ),
    );
  }

  void _openPro() {
    Navigator.pop(context); // chiude drawer
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProScreen(state: widget.state),
      ),
    );
  }

  void _drawerGo(int i) {
    Navigator.pop(context); // chiude drawer
    _go(i);
  }

  Widget _drawerSection(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w800,
          color: Color(0xFF94A3B8),
        ),
      ),
    );
  }

  Widget _drawerItem({
    required IconData icon,
    required String title,
    required Color tint,
    required VoidCallback onTap,
    String? subtitle,
    bool active = false,
    bool showPro = false,
    String? badge,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? const Color(0xFFE9EFFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: active ? tint : tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: active ? Colors.white : tint,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: active
                              ? const Color(0xFF1E40AF)
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (badge != null)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDF6E8),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        color: Color(0xFF15803D),
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (showPro)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB300),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'PRO',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerHeader(BuildContext context) {
    final st = widget.state;
    final isPro = st.isProActive;
    final snap = st.budget;
    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');

    final profileName = (st.profile?.name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
    final initial = profileName.isEmpty ? 'Q' : profileName[0].toUpperCase();

    final today = snap.todayRemaining;
    final over = today < 0;
    final days = snap.remainingDaysInMonth;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.of(context).padding.top + 18,
        18,
        20,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Color(0xFF1E40AF),
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  if (isPro)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFB300),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profileName.isEmpty ? 'Ciao!' : 'Ciao, $profileName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isPro ? 'Quanto Posso PRO' : 'Quanto Posso',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        over ? 'OGGI SEI OLTRE DI' : 'OGGI PUOI SPENDERE',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        euro.format(over ? -today : today),
                        style: TextStyle(
                          color: over ? const Color(0xFFFFC9BD) : Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (days > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$days',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          days == 1 ? 'giorno' : 'giorni',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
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

  Widget _buildDrawer(BuildContext context) {
    final isPro = widget.state.isProActive;

    return Column(
      children: [
        _drawerHeader(context),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            children: [
              _drawerSection('NAVIGA'),
              _drawerItem(
                icon: Icons.grid_view_rounded,
                title: 'Home',
                tint: const Color(0xFF2563EB),
                active: index == 0,
                onTap: () => _drawerGo(0),
              ),
              _drawerItem(
                icon: Icons.receipt_long_rounded,
                title: 'Movimenti',
                tint: const Color(0xFF0EA5E9),
                active: index == 1,
                onTap: () => _drawerGo(1),
              ),
              _drawerItem(
                icon: Icons.lock_rounded,
                title: 'Uscite fisse',
                tint: const Color(0xFF7C3AED),
                active: index == 3,
                onTap: () => _drawerGo(3),
              ),
              _drawerItem(
                icon: Icons.emoji_events_rounded,
                title: 'Obiettivi',
                tint: const Color(0xFFF59E0B),
                active: index == 4,
                onTap: () => _drawerGo(4),
              ),

              _drawerSection('ANALISI E STRUMENTI'),
              _drawerItem(
                icon: Icons.bar_chart_rounded,
                title: 'Statistiche',
                subtitle: isPro
                    ? 'Analisi, categorie e insight'
                    : 'Scopri dove vanno i tuoi soldi',
                tint: const Color(0xFF10B981),
                showPro: !isPro,
                onTap: _openStatistics,
              ),
              _drawerItem(
                icon: Icons.table_view_rounded,
                title: 'Importa movimenti',
                subtitle: 'Da Excel o CSV',
                tint: const Color(0xFF14B8A6),
                badge: 'Nuovo',
                onTap: _openImport,
              ),
              _drawerItem(
                icon: Icons.build_rounded,
                title: 'Strumenti',
                subtitle: isPro
                    ? 'Export • Backup • Ripristino'
                    : 'Disponibile con Quanto Posso PRO',
                tint: const Color(0xFF6366F1),
                showPro: !isPro,
                onTap: _openTools,
              ),

              _drawerSection('ALTRO'),
              _drawerItem(
                icon: Icons.settings_rounded,
                title: 'Impostazioni',
                tint: const Color(0xFF64748B),
                onTap: _openSettings,
              ),
              _drawerItem(
                icon: Icons.help_outline_rounded,
                title: 'FAQ',
                tint: const Color(0xFF0EA5A4),
                onTap: _openFaq,
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: isPro
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4D6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.workspace_premium_rounded,
                            size: 18, color: Color(0xFFB45309)),
                        SizedBox(width: 6),
                        Text(
                          'PRO attivo',
                          style: TextStyle(
                            color: Color(0xFFB45309),
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  )
                : Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _openPro,
                      child: Ink(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFB300), Color(0xFFFF8A00)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.workspace_premium_rounded,
                                color: Colors.white, size: 26),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Passa a PRO',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Statistiche, backup e import illimitati',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  bool _isAddOpen() {
    // Se sei sulla tab "Aggiungi" (index 2), considera già aperto “Add”
    if (index == 2) return true;

    // Se sopra lo stack c’è già una pagina AddMovementScreen, evitiamo doppioni.
    // Non possiamo leggere direttamente lo stack, quindi usiamo una route name
    // (vedi openAdd) oppure controlliamo con ModalRoute in pushNamed.
    return false;
  }

  /// ✅ apre direttamente la schermata "Aggiungi" in modalità:
  /// mode: 0 = Spesa, 1 = Entrata
void openAdd({required int mode}) {
  setState(() {
    addMode = mode; // memorizza cosa hai premuto
    index = 2; // vai alla tab Aggiungi
  });
}

  @override
  Widget build(BuildContext context) {
    if (_locked) {
  return const Scaffold(
    body: Center(
      child: CircularProgressIndicator(),
    ),
  );
}

    final pages = <Widget>[
      dash.DashboardScreen(
        state: widget.state,
        onNavigate: _go,
        onQuickAddExpense: () => openAdd(mode: 0),
        onQuickAddIncome: () => openAdd(mode: 1),
      ),

      mov.MovementsScreen(state: widget.state),

      // tab "Aggiungi"
  add.AddMovementScreen(
  key: ValueKey(addMode),
  state: widget.state,
  initialMode: addMode,
  onDone: () => _go(0),
),
      fix.FixedScreen(state: widget.state),
      goal.GoalsScreen(state: widget.state),
    ];

    final scaffold = Scaffold(
      body: pages[index],

      drawer: Drawer(
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(32)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => _buildDrawer(context),
        ),
      ),

   bottomNavigationBar: Padding(
  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
  child: Container(
    height: 78,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.10),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _bottomItem(
          icon: Icons.grid_view_rounded,
          label: 'Home',
          selected: index == 0,
          onTap: () => _go(0),
        ),
        _bottomItem(
          icon: Icons.receipt_long_rounded,
          label: 'Lista',
          selected: index == 1,
          onTap: () => _go(1),
        ),

        // bottone centrale premium
        Transform.translate(
          offset: const Offset(0, -14),
          child: GestureDetector(
          key: TourKeys.fab,
          onTap: () => _go(2),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.add_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ),
        ),

        KeyedSubtree(
          key: TourKeys.fisse,
          child: _bottomItem(
            icon: Icons.lock_rounded,
            label: 'Fisse',
            selected: index == 3,
            onTap: () => _go(3),
          ),
        ),
        KeyedSubtree(
          key: TourKeys.premi,
          child: _bottomItem(
            icon: Icons.emoji_events_rounded,
            label: 'Premi',
            selected: index == 4,
            onTap: () => _go(4),
          ),
        ),
      ],
    ),
  ),
   ),
   );

    // Lo Scaffold sta sempre nello stesso posto: il giro si sovrappone senza
    // ricostruire le schermate.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_tourActive)
          Positioned.fill(
            child: GuidedTour(
              key: ValueKey('tour_$_tourRun'),
              steps: _tourSteps,
              initialIndex: _tourStart,
              onFinish: _finishTour,
              onPause: _onTourPause,
            ),
          ),
      ],
    );
  }
}
