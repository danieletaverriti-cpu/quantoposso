import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../app/state.dart';
import '../../data/models.dart';
import '../../services/ai_service.dart';
import '../../services/category_guesser.dart';
import '../../services/voice_parser.dart';
import '../../services/voice_trial.dart';
import '../screens/pro_screen.dart';

// ---------------------------------------------------------------------------
// Stile
// ---------------------------------------------------------------------------

class _Ui {
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const bg = Color(0xFFF4F6FB);
  static const blue = Color(0xFF2F5BFF);
  static const navy = Color(0xFF12349F);
  static const violet = Color(0xFF6D5BF6);
  static const gold = Color(0xFFF5B63D);

  static const numberFeatures = [FontFeature.tabularFigures()];
}

const List<String> _expenseCategories = [
  'Abbigliamento',
  'Animali',
  'Auto',
  'Bar',
  'Bollette',
  'Casa',
  'Cura Personale',
  'Hobby',
  'Farmacia',
  'Regali',
  'Ristorante',
  'Salute',
  'Spesa alimentare',
  'Sport',
  'Svago',
  'Tasse',
  'Tecnologia',
  'Trasporti',
  'Varie',
  'Viaggi',
];

const List<String> _incomeCategories = [
  'Stipendio',
  'Straordinari',
  'Bonus',
  'Rimborso',
  'Altro',
];

const Map<String, IconData> _catIcons = {
  'Abbigliamento': Icons.checkroom,
  'Animali': Icons.pets,
  'Auto': Icons.directions_car,
  'Bar': Icons.local_cafe,
  'Bollette': Icons.receipt_long,
  'Casa': Icons.home,
  'Cura Personale': Icons.spa,
  'Hobby': Icons.palette,
  'Farmacia': Icons.local_pharmacy,
  'Regali': Icons.card_giftcard,
  'Ristorante': Icons.restaurant,
  'Salute': Icons.favorite,
  'Spesa alimentare': Icons.shopping_cart,
  'Sport': Icons.fitness_center,
  'Svago': Icons.theaters,
  'Tasse': Icons.account_balance,
  'Tecnologia': Icons.devices,
  'Trasporti': Icons.directions_bus,
  'Varie': Icons.category,
  'Viaggi': Icons.flight,
  'Stipendio': Icons.payments,
  'Straordinari': Icons.schedule,
  'Bonus': Icons.emoji_events,
  'Rimborso': Icons.undo,
  'Altro': Icons.more_horiz,
};

double? _parseAmount(String raw) {
  var t = raw.trim().replaceAll('€', '').replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains('.') && t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else {
    t = t.replaceAll(',', '.');
  }
  return double.tryParse(t);
}

// ---------------------------------------------------------------------------
// Punto di ingresso
// ---------------------------------------------------------------------------

class VoiceEntry {
  VoiceEntry._();

  /// Apre la nota vocale. Se non sei Pro e le prove sono finite, mostra
  /// invece l'invito a passare a Pro.
  static Future<void> start(BuildContext context, AppState state) async {
    await VoiceTrial.instance.load();
    if (!context.mounted) return;

    final canUse =
        state.isProActive || VoiceTrial.instance.remaining.value > 0;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => canUse
          ? _VoiceSheet(state: state)
          : _LockedSheet(state: state, parentContext: context),
    );
  }
}

/// Pulsante tondo per la Home (sopra lo sfondo blu).
class VoiceMicButton extends StatefulWidget {
  final AppState state;
  const VoiceMicButton({super.key, required this.state});

  @override
  State<VoiceMicButton> createState() => _VoiceMicButtonState();
}

class _VoiceMicButtonState extends State<VoiceMicButton> {
  @override
  void initState() {
    super.initState();
    VoiceTrial.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final pro = widget.state.isProActive;
        return ValueListenableBuilder<int>(
          valueListenable: VoiceTrial.instance.remaining,
          builder: (context, left, _) {
            return SizedBox(
              width: 58,
              height: 58,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: CircleBorder(
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => VoiceEntry.start(context, widget.state),
                        child: const Center(
                          child: Icon(
                            Icons.mic_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!pro)
                    Positioned(
                      right: -4,
                      top: -6,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        height: 22,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: left > 0 ? _Ui.gold : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: _Ui.navy, width: 2),
                        ),
                        child: left > 0
                            ? Text(
                                '$left',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF5A3A00),
                                ),
                              )
                            : const Icon(
                                Icons.lock_rounded,
                                size: 12,
                                color: Color(0xFF334155),
                              ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Riga di testo sotto il pulsante in Home: "Nota vocale · 10 prove gratuite".
class VoiceTrialCaption extends StatelessWidget {
  final AppState state;
  const VoiceTrialCaption({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return ValueListenableBuilder<int>(
          valueListenable: VoiceTrial.instance.remaining,
          builder: (context, left, _) {
            final String text;
            if (state.isProActive) {
              text = 'Nota vocale';
            } else if (left > 0) {
              text = left == 1
                  ? 'Nota vocale · 1 prova gratuita'
                  : 'Nota vocale · $left prove gratuite';
            } else {
              text = 'Nota vocale · solo Pro';
            }
            return Text(
              text,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            );
          },
        );
      },
    );
  }
}

/// Grande scheda con il microfono per la schermata Aggiungi.
class VoiceMicCard extends StatefulWidget {
  final AppState state;
  const VoiceMicCard({super.key, required this.state});

  @override
  State<VoiceMicCard> createState() => _VoiceMicCardState();
}

class _VoiceMicCardState extends State<VoiceMicCard> {
  @override
  void initState() {
    super.initState();
    VoiceTrial.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        return ValueListenableBuilder<int>(
          valueListenable: VoiceTrial.instance.remaining,
          builder: (context, left, _) {
            final pro = widget.state.isProActive;
            final locked = !pro && left <= 0;

            final String sub;
            if (locked) {
              sub = 'Prove finite · passa a Pro';
            } else if (pro) {
              sub = 'Es. «speso 15 euro a padel»';
            } else {
              sub = left == 1
                  ? '1 prova gratuita · es. «speso 15 euro a padel»'
                  : '$left prove gratuite · es. «speso 15 euro a padel»';
            }

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(26),
                onTap: () => VoiceEntry.start(context, widget.state),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2F5BFF), Color(0xFF6D5BF6)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _Ui.blue.withValues(alpha: 0.35),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          locked ? Icons.lock_rounded : Icons.mic_rounded,
                          color: _Ui.blue,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tocca e parla',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Prove finite
// ---------------------------------------------------------------------------

class _LockedSheet extends StatelessWidget {
  final AppState state;
  final BuildContext parentContext;

  const _LockedSheet({required this.state, required this.parentContext});

  Widget _feature(String title, String sub) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          margin: const EdgeInsets.only(top: 1),
          decoration: const BoxDecoration(
            color: Color(0xFFDDF6E8),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_rounded,
              size: 14, color: Color(0xFF16A34A)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
                ),
              ),
              Text(
                sub,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _Ui.mute,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Handle(),
          const SizedBox(height: 18),
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2F5BFF), Color(0xFF6D5BF6)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _Ui.blue.withValues(alpha: 0.40),
                        blurRadius: 30,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.mic_rounded,
                      color: Colors.white, size: 40),
                ),
                Positioned(
                  right: -8,
                  bottom: -8,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _Ui.gold,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: const Icon(Icons.lock_rounded,
                        size: 16, color: Color(0xFF5A3A00)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              'Hai usato le 10 prove gratuite',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _Ui.ink,
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Center(
            child: Text(
              'Con Quanto Posso Pro continui a registrare le spese con la '
              'voce, in due secondi.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.4,
                color: _Ui.mute,
              ),
            ),
          ),
          const SizedBox(height: 20),
          _feature('Nota vocale illimitata',
              'Dici cosa hai speso, importo e categoria li trovo io'),
          const SizedBox(height: 14),
          _feature('Categorie con AI', 'Suggerimenti automatici su ogni spesa'),
          const SizedBox(height: 14),
          _feature('Backup e tutte le funzioni Pro',
              'Ritrovi i tuoi dati anche su un nuovo telefono'),
          const SizedBox(height: 22),
          _GradientButton(
            label: 'Scopri Pro',
            icon: Icons.workspace_premium_rounded,
            onPressed: () {
              final nav = Navigator.of(parentContext);
              Navigator.of(context).pop();
              nav.push(
                MaterialPageRoute(
                  builder: (_) => ProScreen(state: state),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Non ora',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _Ui.mute,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pezzi comuni
// ---------------------------------------------------------------------------

class _SheetFrame extends StatelessWidget {
  final Widget child;
  const _SheetFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.94;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH - inset),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        decoration: BoxDecoration(
          color: const Color(0xFFD5DCEB),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const _GradientButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2F5BFF), Color(0xFF12349F)],
        ),
        boxShadow: [
          BoxShadow(
            blurRadius: 30,
            offset: const Offset(0, 16),
            color: _Ui.blue.withValues(alpha: 0.40),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            shape: const StadiumBorder(),
          ),
          icon: Icon(icon, color: Colors.white, size: 22),
          label: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Foglio principale: ascolto -> controllo -> salvataggio
// ---------------------------------------------------------------------------

enum _Phase { starting, listening, error, confirm }

enum _CatSource { none, rules, ai }

class _VoiceSheet extends StatefulWidget {
  final AppState state;
  const _VoiceSheet({required this.state});

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet>
    with SingleTickerProviderStateMixin {
  final SpeechToText _stt = SpeechToText();
  late final AnimationController _wave;

  _Phase _phase = _Phase.starting;
  String _words = '';
  String _errorText = '';
  String? _localeId;
  bool _finished = false;
  bool _saving = false;
  Timer? _finishTimer;

  // livello del microfono (0..1) con auto-taratura
  double _level = 0;
  double _minDb = 1000;
  double _maxDb = -1000;

  // controllo
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  bool _isIncome = false;
  bool _amountMissing = false;
  DateTime _date = DateTime.now();
  String _expenseCat = 'Varie';
  String _incomeCat = 'Altro';
  ExpenseImpact _impact = ExpenseImpact.daily;
  _CatSource _catSource = _CatSource.none;
  bool _aiBusy = false;
  int _aiToken = 0;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController();
    _noteCtrl = TextEditingController();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _begin();
  }

  @override
  void dispose() {
    _finishTimer?.cancel();
    _stt.cancel();
    _wave.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  // ----------------------------- ascolto -----------------------------

  Future<void> _begin() async {
    _finishTimer?.cancel();
    _finished = false;
    _words = '';
    _level = 0;
    if (mounted) setState(() => _phase = _Phase.starting);

    try {
      final ok = await _stt.initialize(
        onStatus: _onStatus,
        onError: _onError,
      );
      if (!mounted) return;

      if (!ok) {
        _fail(
          'Non riesco ad usare il microfono. Controlla in Impostazioni che '
          'Quanto Posso abbia accesso a Microfono e Riconoscimento vocale.',
        );
        return;
      }

      if (_localeId == null) {
        final locales = await _stt.locales();
        for (final l in locales) {
          if (l.localeId.toLowerCase().startsWith('it')) {
            _localeId = l.localeId;
            break;
          }
        }
      }
      if (!mounted) return;

      HapticFeedback.mediumImpact();
      setState(() => _phase = _Phase.listening);

      await _stt.listen(
        onResult: _onResult,
        localeId: _localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        onSoundLevelChange: _onLevel,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } catch (_) {
      if (mounted) {
        _fail('Il riconoscimento vocale non è disponibile in questo momento.');
      }
    }
  }

  void _onLevel(double db) {
    _minDb = math.min(_minDb, db);
    _maxDb = math.max(_maxDb, db);
    final span = _maxDb - _minDb;
    _level = span < 1 ? 0.3 : ((db - _minDb) / span).clamp(0.0, 1.0).toDouble();
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!mounted || _phase != _Phase.listening) return;
    setState(() => _words = r.recognizedWords);
    if (r.finalResult) {
      _finishTimer?.cancel();
      _finish();
    }
  }

  void _onStatus(String status) {
    if (!mounted || _phase != _Phase.listening) return;
    if (status == 'done' || status == 'notListening') {
      // Lascio un attimo al risultato finale per arrivare.
      _finishTimer?.cancel();
      _finishTimer = Timer(const Duration(milliseconds: 500), _finish);
    }
  }

  void _onError(SpeechRecognitionError e) {
    if (!mounted || _phase != _Phase.listening) return;
    final msg = e.errorMsg;

    if (msg.contains('permission')) {
      _fail(
        'Serve il permesso per il microfono e il riconoscimento vocale. '
        'Puoi attivarlo in Impostazioni › Quanto Posso.',
      );
      return;
    }

    if (_words.trim().isEmpty) {
      _fail('Non ho sentito nulla. Riprova parlando vicino al telefono.');
    } else {
      _finishTimer?.cancel();
      _finish();
    }
  }

  Future<void> _stopByUser() async {
    if (_phase != _Phase.listening) return;
    HapticFeedback.selectionClick();
    await _stt.stop();
    _finishTimer?.cancel();
    _finishTimer = Timer(const Duration(milliseconds: 700), _finish);
  }

  void _fail(String text) {
    _finishTimer?.cancel();
    _finished = true;
    _stt.cancel();
    if (!mounted) return;
    setState(() {
      _errorText = text;
      _phase = _Phase.error;
    });
  }

  // ----------------------------- analisi -----------------------------

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;

    final text = _words.trim();
    if (text.isEmpty) {
      _fail('Non ho sentito nulla. Riprova parlando vicino al telefono.');
      return;
    }

    final r = VoiceParser.parse(text);
    final now = DateTime.now();

    _isIncome = r.isIncome;
    _amountMissing = r.amount == null;
    _amountCtrl.text = r.amount == null ? '' : _formatAmount(r.amount!);
    _noteCtrl.text = r.note;
    _date = DateTime(r.date.year, r.date.month, r.date.day, now.hour, now.minute);
    _catSource = _CatSource.none;
    _expenseCat = 'Varie';
    _impact = ExpenseImpact.daily;
    _incomeCat = VoiceParser.incomeCategory(r.note);

    if (!_isIncome) _guessCategory(r.note, r.amount);

    setState(() => _phase = _Phase.confirm);
  }

  String _formatAmount(double v) {
    final s = v.toStringAsFixed(2).replaceAll('.', ',');
    return s;
  }

  /// Prima le regole locali, poi (solo Pro con consenso) l'AI: stessa
  /// logica della schermata Aggiungi.
  Future<void> _guessCategory(String note, double? amount) async {
    if (note.trim().length < 3) return;

    final local = CategoryGuesser.guess(note, widget.state.expenses);
    if (local != null) {
      _expenseCat = local.category;
      _impact = local.impact;
      _catSource = _CatSource.rules;
      return;
    }

    if (!widget.state.isProActive) return;
    if (await AiService.instance.consentDecision() != true) return;

    final token = ++_aiToken;
    if (mounted) setState(() => _aiBusy = true);

    final ai = await AiService.instance.categorize(note, amount: amount);

    if (!mounted || token != _aiToken) return;
    setState(() {
      _aiBusy = false;
      if (ai != null) {
        _expenseCat = ai.category;
        _impact = ai.impact;
        _catSource = _CatSource.ai;
      }
    });
  }

  // ----------------------------- modifica -----------------------------

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute);
    });
  }

  Future<void> _pickCategory() async {
    final cats = _isIncome ? _incomeCategories : _expenseCategories;
    final current = _isIncome ? _incomeCat : _expenseCat;

    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            children: [
              for (final c in cats)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Icon(_catIcons[c] ?? Icons.category,
                      color: c == current ? _Ui.blue : _Ui.mute),
                  title: Text(
                    c,
                    style: TextStyle(
                      fontWeight:
                          c == current ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  trailing: c == current
                      ? const Icon(Icons.check_rounded, color: _Ui.blue)
                      : null,
                  onTap: () => Navigator.pop(ctx, c),
                ),
            ],
          ),
        ),
      ),
    );

    if (picked == null) return;
    setState(() {
      if (_isIncome) {
        _incomeCat = picked;
      } else {
        _expenseCat = picked;
      }
      _catSource = _CatSource.none;
      _aiToken++; // un'eventuale risposta AI in arrivo non deve sovrascrivere
      _aiBusy = false;
    });
  }

  void _setMode(bool income) {
    if (_isIncome == income) return;
    setState(() {
      _isIncome = income;
      if (income) {
        _incomeCat = VoiceParser.incomeCategory(_noteCtrl.text);
        _aiToken++;
        _aiBusy = false;
      }
    });
  }

  // ----------------------------- salvataggio -----------------------------

  Future<void> _save() async {
    if (_saving) return;

    final amount = _parseAmount(_amountCtrl.text);
    if (amount == null || amount <= 0) {
      HapticFeedback.heavyImpact();
      setState(() => _amountMissing = true);
      return;
    }

    setState(() => _saving = true);

    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final state = widget.state;
    final income = _isIncome;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final note = _noteCtrl.text.trim();
    final id = income ? 'i_$stamp' : 'e_$stamp';

    if (income) {
      await state.addIncome(
        Income(
          id: id,
          amount: amount,
          category: _incomeCat,
          date: _date,
          note: note,
        ),
      );
    } else {
      await state.addExpense(
        Expense(
          id: id,
          amount: amount,
          category: _expenseCat,
          date: _date,
          note: note,
          impact: _impact,
        ),
      );
    }

    if (!state.isProActive) {
      await VoiceTrial.instance.consume();
    }

    nav.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(income ? 'Entrata salvata ✅' : 'Spesa salvata ✅'),
        action: SnackBarAction(
          label: 'Annulla',
          onPressed: () {
            if (income) {
              state.deleteIncome(id);
            } else {
              state.deleteExpense(id);
            }
          },
        ),
      ),
    );
  }

  // ----------------------------- interfaccia -----------------------------

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      child: switch (_phase) {
        _Phase.starting || _Phase.listening => _buildListening(),
        _Phase.error => _buildError(),
        _Phase.confirm => _buildConfirm(),
      },
    );
  }

  Widget _buildListening() {
    final listening = _phase == _Phase.listening;
    final hasWords = _words.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Handle(),
        const SizedBox(height: 18),
        Text(
          listening ? 'TI ASCOLTO…' : 'UN ATTIMO…',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            color: _Ui.violet,
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Center(
            child: Text(
              hasWords ? _words : 'Di’ per esempio:\n«speso 15 euro a padel»',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: hasWords ? 26 : 18,
                height: 1.25,
                fontWeight: hasWords ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: hasWords ? -0.5 : 0,
                color: hasWords ? _Ui.ink : _Ui.mute,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 64,
          child: AnimatedBuilder(
            animation: _wave,
            builder: (context, _) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (var i = 0; i < 21; i++)
                    Container(
                      width: 5,
                      height: 8 +
                          (listening ? 52 : 0) *
                              (0.15 + 0.85 * _level) *
                              (0.35 +
                                  0.65 *
                                      math
                                          .sin(_wave.value * 2 * math.pi +
                                              i * 0.55)
                                          .abs()),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [_Ui.violet, _Ui.blue],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        GestureDetector(
          onTap: _stopByUser,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _Ui.blue.withValues(alpha: 0.10),
                ),
              ),
              Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2F5BFF), Color(0xFF6D5BF6)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _Ui.blue.withValues(alpha: 0.45),
                      blurRadius: 36,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: Icon(
                  listening ? Icons.stop_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: 48,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Tocca quando hai finito',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _Ui.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Mi fermo da solo se smetti di parlare',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: _Ui.mute,
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Annulla',
            style: TextStyle(fontWeight: FontWeight.w700, color: _Ui.mute),
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Handle(),
        const SizedBox(height: 22),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: const Color(0xFFFFE9E3),
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Icon(Icons.mic_off_rounded,
              size: 34, color: Color(0xFFF0512F)),
        ),
        const SizedBox(height: 16),
        const Text(
          'Non ci sono riuscito',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _Ui.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _errorText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            height: 1.4,
            color: _Ui.mute,
          ),
        ),
        const SizedBox(height: 20),
        _GradientButton(
          label: 'Riprova',
          icon: Icons.mic_rounded,
          onPressed: _begin,
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Chiudi',
            style: TextStyle(fontWeight: FontWeight.w700, color: _Ui.mute),
          ),
        ),
      ],
    );
  }

  Widget _modePill(String label, bool income) {
    final selected = _isIncome == income;
    return GestureDetector(
      onTap: () => _setMode(income),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            color: selected
                ? (income ? const Color(0xFF15803D) : const Color(0xFFE2452A))
                : Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }

  Widget _tile({
    required Color bg,
    required Color fg,
    required IconData icon,
    required String label,
    required Widget value,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Material(
      color: _Ui.bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: fg, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _Ui.mute,
                      ),
                    ),
                    value,
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      ),
    );
  }

  String _dateLabel() {
    final now = DateTime.now();
    final d = _date;
    final fmt = DateFormat('d MMMM', 'it_IT').format(d);
    if (d.year == now.year && d.month == now.month && d.day == now.day) {
      return 'Oggi, $fmt';
    }
    final y = now.subtract(const Duration(days: 1));
    if (d.year == y.year && d.month == y.month && d.day == y.day) {
      return 'Ieri, $fmt';
    }
    return fmt;
  }

  Widget _buildConfirm() {
    final cat = _isIncome ? _incomeCat : _expenseCat;

    Widget? badge;
    if (!_isIncome && _aiBusy) {
      badge = const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      );
    } else if (!_isIncome && _catSource != _CatSource.none) {
      badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF1EEFF),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          _catSource == _CatSource.ai ? 'AI' : 'Auto',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Color(0xFF5B4BD6),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Handle(),
        const SizedBox(height: 14),
        const Text(
          'Ho capito così',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: _Ui.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '«${_words.trim()}»',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: _Ui.mute,
          ),
        ),
        const SizedBox(height: 16),

        // importo
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A1640), Color(0xFF12349F), Color(0xFF2F5BFF)],
            ),
            boxShadow: [
              BoxShadow(
                color: _Ui.navy.withValues(alpha: 0.35),
                blurRadius: 30,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _modePill('SPESA', false),
                  const SizedBox(width: 8),
                  _modePill('ENTRATA', true),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: IntrinsicWidth(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 90),
                        child: TextField(
                          controller: _amountCtrl,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          onChanged: (_) {
                            if (_amountMissing) {
                              setState(() => _amountMissing = false);
                            }
                          },
                          cursorColor: Colors.white,
                          style: const TextStyle(
                            fontSize: 54,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -2,
                            color: Colors.white,
                            fontFeatures: _Ui.numberFeatures,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: '0,00',
                            hintStyle: TextStyle(
                              fontSize: 54,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -2,
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '€',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
              if (_amountMissing)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _Ui.gold,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Non ho trovato l’importo: scrivilo qui',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF5A3A00),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // descrizione
        _tile(
          bg: const Color(0xFFE6EDFF),
          fg: _Ui.blue,
          icon: Icons.edit_note_rounded,
          label: 'Descrizione',
          value: TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: 'Aggiungi una descrizione',
              hintStyle: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF94A3B8),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // categoria
        _tile(
          bg: const Color(0xFFDDF6E8),
          fg: const Color(0xFF16A34A),
          icon: _catIcons[cat] ?? Icons.category,
          label: 'Categoria',
          value: Text(
            cat,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
          ),
          onTap: _pickCategory,
          trailing: badge ??
              const Icon(Icons.chevron_right_rounded, color: _Ui.mute),
        ),
        const SizedBox(height: 10),

        // data
        _tile(
          bg: const Color(0xFFFFE9E3),
          fg: const Color(0xFFF0512F),
          icon: Icons.calendar_month_rounded,
          label: 'Data',
          value: Text(
            _dateLabel(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
          ),
          onTap: _pickDate,
          trailing: const Icon(Icons.chevron_right_rounded, color: _Ui.mute),
        ),
        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7E6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: Color(0xFFB45309)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Controlla l’importo: tocca un campo per correggerlo.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            Expanded(
              flex: 1,
              child: SizedBox(
                height: 58,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _begin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEDF1F8),
                    foregroundColor: _Ui.ink,
                    elevation: 0,
                    padding: EdgeInsets.zero,
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.mic_rounded, size: 18),
                  label: const Text(
                    'Riprova',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2F5BFF), Color(0xFF12349F)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      blurRadius: 30,
                      offset: const Offset(0, 16),
                      color: _Ui.blue.withValues(alpha: 0.40),
                    ),
                  ],
                ),
                child: SizedBox(
                  height: 58,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      elevation: 0,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.check_rounded,
                        color: Colors.white, size: 22),
                    label: const Text(
                      'Salva',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
