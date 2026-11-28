import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:path_provider/path_provider.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';

// ---------------------------------------------------------------------------
// Stile e utilita
// ---------------------------------------------------------------------------

class _Ui {
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const bg = Color(0xFFF4F6FB);
  static const blue = Color(0xFF2F5BFF);
  static const navy = Color(0xFF12349F);
  static const line = Color(0xFFEDF1F8);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFEF4444);

  static List<BoxShadow> shadow([double alpha = 0.06]) => [
        BoxShadow(
          color: ink.withValues(alpha: alpha),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  static const numberFeatures = [FontFeature.tabularFigures()];
}

class _Preset {
  final String key;
  final String label;
  final IconData icon;
  final List<Color> colors;

  const _Preset(this.key, this.label, this.icon, this.colors);
}

const List<_Preset> _presets = [
  _Preset('travel', 'Viaggio', Icons.flight_takeoff_rounded,
      [Color(0xFFFF9A8B), Color(0xFF6D5BF6), Color(0xFF12349F)]),
  _Preset('car', 'Auto', Icons.directions_car_rounded,
      [Color(0xFFFBBF24), Color(0xFFF0512F), Color(0xFFB91C1C)]),
  _Preset('home', 'Casa', Icons.home_rounded,
      [Color(0xFF60A5FA), Color(0xFF2F5BFF), Color(0xFF1E3A8A)]),
  _Preset('safety', 'Sicurezza', Icons.shield_rounded,
      [Color(0xFF34D399), Color(0xFF0D9488), Color(0xFF115E59)]),
  _Preset('gift', 'Regalo', Icons.card_giftcard_rounded,
      [Color(0xFFF9A8D4), Color(0xFFEC4899), Color(0xFF9D174D)]),
  _Preset('star', 'Altro', Icons.star_rounded,
      [Color(0xFFA78BFA), Color(0xFF6D5BF6), Color(0xFF312E81)]),
];

_Preset _presetOf(String key) =>
    _presets.firstWhere((p) => p.key == key, orElse: () => _presets.last);

double? _parse(String raw) => double.tryParse(
    raw.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.'));

final _wholeFmt = NumberFormat('#,##0', 'it_IT');
final _centsFmt = NumberFormat('#,##0.00', 'it_IT');

/// "1.240" se tondo, altrimenti "1.240,50".
String _num(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble() ? _wholeFmt.format(d) : _centsFmt.format(d);
}

String _monthYear(DateTime d) => DateFormat('MMMM yyyy', 'it_IT').format(d);

int _monthsUntil(DateTime d) {
  final now = DateTime.now();
  final m = (d.year - now.year) * 12 + (d.month - now.month);
  return m < 1 ? 1 : m;
}

/// Frase sul ritmo: con una scadenza dice quanto serve al mese, altrimenti
/// stima la data di arrivo dal risparmio mensile impostato.
String? _paceText(Goal g, double monthlySaving) {
  final missing = g.targetAmount - g.currentAmount;
  if (missing <= 0) return null;

  final date = g.targetDate;
  if (date != null) {
    if (date.isBefore(DateTime.now())) return 'Scadenza superata';
    final need = missing / _monthsUntil(date);
    return 'Entro ${_monthYear(date)}: servono ${_num(need)} €/mese';
  }

  if (monthlySaving > 0) {
    final days = (missing / monthlySaving * 30.4).ceil();
    final arrive = DateTime.now().add(Duration(days: days));
    return 'Al ritmo di ${_num(monthlySaving)} €/mese: ${_monthYear(arrive)}';
  }
  return null;
}

Color _accentOf(Goal g) {
  final p = g.progress;
  if (p >= 1) return _Ui.green;
  if (p >= 0.6) return _Ui.blue;
  if (p >= 0.25) return const Color(0xFFF59E0B);
  return const Color(0xFF64748B);
}

String _statusOf(Goal g) {
  final p = g.progress;
  if (p >= 1) return 'Completato 🎉';
  if (p >= 0.6) return 'Ottimo';
  if (p >= 0.25) return 'Avviato';
  return 'All’inizio';
}

Color _statusFg(Goal g) {
  final p = g.progress;
  if (p >= 1) return const Color(0xFF15803D);
  if (p >= 0.6) return _Ui.blue;
  if (p >= 0.25) return const Color(0xFFB45309);
  return _Ui.mute;
}

Color _statusBg(Goal g) {
  final p = g.progress;
  if (p >= 1) return const Color(0xFFDDF6E8);
  if (p >= 0.6) return const Color(0xFFE6EDFF);
  if (p >= 0.25) return const Color(0xFFFEF3C7);
  return const Color(0xFFEDF1F8);
}

/// Sfondo di un obiettivo: la foto scelta, oppure sfumatura + icona.
class _Cover extends StatelessWidget {
  final String iconKey;
  final File? image;
  final double iconSize;
  final bool bigWatermark;

  const _Cover({
    required this.iconKey,
    required this.image,
    required this.iconSize,
    this.bigWatermark = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = _presetOf(iconKey);
    final gradient = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.colors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (bigWatermark)
            Positioned(
              right: -iconSize * 0.2,
              top: -iconSize * 0.1,
              child: Icon(
                p.icon,
                size: iconSize * 4.2,
                color: Colors.white.withValues(alpha: 0.20),
              ),
            ),
          Center(child: Icon(p.icon, size: iconSize, color: Colors.white)),
        ],
      ),
    );

    if (image == null) return gradient;
    return Image.file(
      image!,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => gradient,
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _RingPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = _Ui.line;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (progress > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.color != color;
}

// ---------------------------------------------------------------------------
// Schermata
// ---------------------------------------------------------------------------

class GoalsScreen extends StatefulWidget {
  final AppState state;
  const GoalsScreen({super.key, required this.state});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  String? _docs;

  @override
  void initState() {
    super.initState();
    getApplicationDocumentsDirectory().then((d) {
      if (mounted) setState(() => _docs = d.path);
    });
  }

  File? _fileFor(Goal g) {
    final p = g.imagePath;
    if (p == null || p.isEmpty || _docs == null) return null;
    final f = File('$_docs/$p');
    return f.existsSync() ? f : null;
  }

  Future<void> _openGoalSheet({Goal? existing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GoalSheet(
        state: widget.state,
        existing: existing,
        monthlySaving: widget.state.settings.monthlySaving,
      ),
    );
  }

  Future<void> _openSavingsSheet(Goal g) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SavingsSheet(state: widget.state, goal: g),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final goals = widget.state.goals.toList()
          ..sort((a, b) => b.progress.compareTo(a.progress));

        Goal? featured;
        for (final g in goals) {
          if (g.progress < 1) {
            featured = g;
            break;
          }
        }
        featured ??= goals.isEmpty ? null : goals.first;

        final monthly = widget.state.settings.monthlySaving;
        final topInset = MediaQuery.paddingOf(context).top;
        final compact = MediaQuery.sizeOf(context).height < 720;
        final heroHeight = topInset + 116 + 160;
        final anyWithoutPhoto = goals.any((g) => _fileFor(g) == null);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: _Ui.bg,
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: heroHeight,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(40),
                        ),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(-0.4, -1),
                              end: Alignment(0.6, 1),
                              colors: [
                                Color(0xFF0A1640),
                                Color(0xFF12349F),
                                Color(0xFF2F5BFF),
                              ],
                            ),
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                right: -80,
                                top: -60,
                                child: Container(
                                  width: 300,
                                  height: 300,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      colors: [
                                        Color(0x886D5BF6),
                                        Color(0x006D5BF6),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.track_changes_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Obiettivi',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openGoalSheet(),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: _Ui.navy,
                                  elevation: 8,
                                  shadowColor:
                                      Colors.black.withValues(alpha: 0.30),
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: const Text(
                                  'Nuovo',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Il perché di ogni euro che metti da parte.',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (featured == null)
                            _EmptyCard(onCreate: () => _openGoalSheet())
                          else
                            _FeaturedGoal(
                              goal: featured,
                              image: _fileFor(featured),
                              pace: _paceText(featured, monthly),
                              height: compact ? 300 : 330,
                              onAdd: () => _openSavingsSheet(featured!),
                              onEdit: () => _openGoalSheet(existing: featured),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (goals.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            const Expanded(
                              child: Text(
                                'Tutti gli obiettivi',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: _Ui.ink,
                                ),
                              ),
                            ),
                            Text(
                              goals.length == 1
                                  ? '1 obiettivo'
                                  : '${goals.length} obiettivi',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _Ui.mute,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        for (final g in goals) ...[
                          _GoalCard(
                            goal: g,
                            image: _fileFor(g),
                            onTap: () => _openSavingsSheet(g),
                            onEdit: () => _openGoalSheet(existing: g),
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (anyWithoutPhoto)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1EEFF),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  color: Color(0xFF6D5BF6),
                                  size: 22,
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Aggiungi una foto a ogni obiettivo: vedere il motivo ti aiuta a non spendere per caso.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                      color: Color(0xFF5B4BD6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  const SizedBox(height: 28),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyCard({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: _Ui.shadow(0.14),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: [Color(0xFF2F5BFF), Color(0xFF6D5BF6)],
              ),
            ),
            child: const Icon(
              Icons.emoji_events_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Nessun obiettivo ancora',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Per cosa stai mettendo da parte? Un viaggio, un’auto, la '
            'sicurezza: scegli una foto e tieni d’occhio i progressi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: _Ui.mute,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: onCreate,
              style: ElevatedButton.styleFrom(
                backgroundColor: _Ui.blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Crea il tuo primo obiettivo',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedGoal extends StatelessWidget {
  final Goal goal;
  final File? image;
  final String? pace;
  final double height;
  final VoidCallback onAdd;
  final VoidCallback onEdit;

  const _FeaturedGoal({
    required this.goal,
    required this.image,
    required this.pace,
    required this.height,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final done = goal.progress >= 1;
    final missing = (goal.targetAmount - goal.currentAmount)
        .clamp(0.0, double.infinity)
        .toDouble();

    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(34),
        boxShadow: [
          BoxShadow(
            color: _Ui.navy.withValues(alpha: 0.38),
            blurRadius: 50,
            offset: const Offset(0, 24),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Cover(iconKey: goal.iconKey, image: image, iconSize: 56),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000A1640), Color(0xC70A1640)],
                  stops: [0.28, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 18,
              child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.30),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Il tuo obiettivo',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 6),
                      Icon(Icons.edit_rounded, size: 13, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 18,
              top: 16,
              child: Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: Text(
                  '${(goal.progress * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 18,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      goal.title,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          _num(goal.currentAmount),
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            color: Colors.white,
                            fontFeatures: _Ui.numberFeatures,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '€ di ${_num(goal.targetAmount)} €',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: goal.progress),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOut,
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.25),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFF9BEFD3),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        done
                            ? 'Obiettivo raggiunto 🎉'
                            : 'Mancano ${_num(missing)} €',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                      if (pace != null) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            pace!,
                            textAlign: TextAlign.end,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: onAdd,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _Ui.navy,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text(
                        'Aggiungi risparmi',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  final Goal goal;
  final File? image;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const _GoalCard({
    required this.goal,
    required this.image,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final accent = _accentOf(goal);
    final pct = (goal.progress * 100).round();

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: _Ui.shadow(),
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                SizedBox(
                  width: 68,
                  height: 68,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: _Cover(
                      iconKey: goal.iconKey,
                      image: image,
                      iconSize: 30,
                      bigWatermark: false,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: _Ui.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_num(goal.currentAmount)} € / ${_num(goal.targetAmount)} €',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _Ui.mute,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _statusBg(goal),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _statusOf(goal),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: _statusFg(goal),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: onEdit,
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: _Ui.mute,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 56,
                  height: 56,
                  child: CustomPaint(
                    painter: _RingPainter(goal.progress, accent),
                    child: Center(
                      child: Text(
                        '$pct%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _Ui.ink,
                        ),
                      ),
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
}

// ---------------------------------------------------------------------------
// Fogli: nuovo / modifica obiettivo e aggiornamento risparmi
// ---------------------------------------------------------------------------

InputDecoration _field({
  required String hint,
  required IconData icon,
  required Color iconColor,
  required Color iconBg,
  String? suffix,
  bool focusedBorder = false,
}) {
  OutlineInputBorder b(Color c, [double w = 0]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
      );

  return InputDecoration(
    filled: true,
    fillColor: _Ui.bg,
    contentPadding: const EdgeInsets.symmetric(vertical: 18),
    border: b(Colors.transparent),
    enabledBorder: b(Colors.transparent),
    focusedBorder: b(const Color(0xFFD9E2FF), 1.5),
    errorBorder: b(_Ui.red, 1.5),
    focusedErrorBorder: b(_Ui.red, 1.5),
    hintText: hint,
    hintStyle: const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: Color(0xFF94A3B8),
    ),
    prefixIcon: Padding(
      padding: const EdgeInsets.only(left: 12, right: 10),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: iconBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 58),
    suffixText: suffix,
    suffixStyle: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: _Ui.mute,
    ),
  );
}

Widget _sheetFrame({required BuildContext context, required Widget child}) {
  final inset = MediaQuery.viewInsetsOf(context).bottom;
  return Padding(
    padding: EdgeInsets.only(bottom: inset),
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
  );
}

Widget _handle() => Center(
      child: Container(
        width: 44,
        height: 5,
        decoration: BoxDecoration(
          color: const Color(0xFFD5DCEB),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );

Widget _primaryButton({
  required String label,
  required VoidCallback onPressed,
}) {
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
      height: 60,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          shape: const StadiumBorder(),
        ),
        icon: const Icon(Icons.check_rounded, color: Colors.white, size: 22),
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

class _GoalSheet extends StatefulWidget {
  final AppState state;
  final Goal? existing;
  final double monthlySaving;

  const _GoalSheet({
    required this.state,
    required this.existing,
    required this.monthlySaving,
  });

  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _target;

  late String _iconKey;
  String? _imageRel; // foto attuale (percorso relativo)
  String? _pickedRel; // foto scelta in questo foglio (da pulire se non salvi)
  DateTime? _date;
  String? _docs;
  bool _saved = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    _title = TextEditingController(text: g?.title ?? '');
    _target = TextEditingController(
      text: g == null ? '' : _num(g.targetAmount).replaceAll('.', ''),
    );
    _iconKey = g?.iconKey ?? 'travel';
    _imageRel = g?.imagePath;
    _date = g?.targetDate;

    getApplicationDocumentsDirectory().then((d) {
      if (mounted) setState(() => _docs = d.path);
    });
  }

  @override
  void dispose() {
    // Foto scelta ma foglio chiuso senza salvare: non lasciare file orfani.
    if (_pickedRel != null && _docs != null && (!_saved || _imageRel != _pickedRel)) {
      final f = File('$_docs/$_pickedRel');
      f.exists().then((e) {
        if (e) f.delete();
      });
    }
    _title.dispose();
    _target.dispose();
    super.dispose();
  }

  File? get _imageFile {
    if (_imageRel == null || _docs == null) return null;
    final f = File('$_docs/$_imageRel');
    return f.existsSync() ? f : null;
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (x == null) return;

    final dir = await getApplicationDocumentsDirectory();
    final goalsDir = Directory('${dir.path}/goals');
    if (!await goalsDir.exists()) await goalsDir.create(recursive: true);

    final name = 'goal_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(x.path).copy('${goalsDir.path}/$name');

    if (!mounted) return;

    // Se avevo gia scelto un'altra foto in questo foglio, la tolgo.
    final previous = _pickedRel;
    if (previous != null) {
      final f = File('${dir.path}/$previous');
      if (await f.exists()) await f.delete();
    }

    setState(() {
      _docs = dir.path;
      _pickedRel = 'goals/$name';
      _imageRel = _pickedRel;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime(now.year, now.month + 6, now.day),
      firstDate: now,
      lastDate: DateTime(now.year + 15),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final old = widget.existing;
    final goal = Goal(
      id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      targetAmount: _parse(_target.text)!,
      currentAmount: old?.currentAmount ?? 0,
      iconKey: _iconKey,
      imagePath: _imageRel,
      targetDate: _date,
    );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    await widget.state.addGoal(goal);
    _saved = true;

    // La vecchia foto non serve piu se e stata cambiata o tolta.
    final oldRel = old?.imagePath;
    if (oldRel != null && oldRel.isNotEmpty && oldRel != _imageRel) {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/$oldRel');
      if (await f.exists()) await f.delete();
    }

    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(_isEdit ? 'Obiettivo aggiornato ✅' : 'Obiettivo creato ✅'),
      ),
    );
  }

  Future<void> _delete() async {
    final g = widget.existing!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminare l’obiettivo?'),
        content: Text('“${g.title}” verrà eliminato definitivamente.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _Ui.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final navigator = Navigator.of(context);
    final rel = g.imagePath;
    await widget.state.deleteGoal(g.id);
    _saved = true;

    if (rel != null && rel.isNotEmpty) {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/$rel');
      if (await f.exists()) await f.delete();
    }
    navigator.pop();
  }

  String? _needHint() {
    final target = _parse(_target.text);
    final date = _date;
    if (target == null || target <= 0 || date == null) return null;

    final missing = target - (widget.existing?.currentAmount ?? 0);
    if (missing <= 0) return null;
    if (date.isBefore(DateTime.now())) return null;

    final need = missing / _monthsUntil(date);
    return 'Per arrivarci entro ${_monthYear(date)} servono circa ${_num(need)} €/mese.';
  }

  @override
  Widget build(BuildContext context) {
    final hint = _needHint();

    return _sheetFrame(
      context: context,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _handle(),
            const SizedBox(height: 14),
            Text(
              _isEdit ? 'Modifica obiettivo' : 'Nuovo obiettivo',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Per cosa stai mettendo da parte?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _Ui.mute,
              ),
            ),
            const SizedBox(height: 16),

            // Foto
            SizedBox(
              height: 128,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Cover(
                      iconKey: _iconKey,
                      image: _imageFile,
                      iconSize: 40,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x000A1640), Color(0x8C0A1640)],
                          stops: [0.3, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 14,
                      bottom: 12,
                      child: GestureDetector(
                        onTap: _pickPhoto,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.photo_camera_rounded,
                                size: 18,
                                color: _Ui.navy,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _imageFile == null
                                    ? 'Scegli una tua foto'
                                    : 'Cambia foto',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _Ui.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_imageFile != null)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: GestureDetector(
                          onTap: () => setState(() => _imageRel = null),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: _Ui.red,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            Row(
              children: [
                for (final p in _presets)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _iconKey = p.key),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: p.key == _iconKey
                                  ? const Color(0xFFE6EDFF)
                                  : _Ui.bg,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: p.key == _iconKey
                                    ? _Ui.blue
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              p.icon,
                              size: 22,
                              color:
                                  p.key == _iconKey ? _Ui.blue : _Ui.mute,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              p.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color:
                                    p.key == _iconKey ? _Ui.blue : _Ui.mute,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              autofocus: !_isEdit,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _Ui.ink,
              ),
              decoration: _field(
                hint: 'Es. Vacanza in Giappone',
                icon: Icons.edit_note_rounded,
                iconColor: _Ui.blue,
                iconBg: const Color(0xFFE6EDFF),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Inserisci un titolo'
                  : null,
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _target,
                    textInputAction: TextInputAction.done,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                    ),
                    decoration: _field(
                      hint: 'Importo',
                      icon: Icons.euro_rounded,
                      iconColor: _Ui.green,
                      iconBg: const Color(0xFFDDF6E8),
                    ),
                    validator: (v) {
                      final x = _parse(v ?? '');
                      if (x == null || x <= 0) return 'Valore non valido';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: _pickDate,
                    child: Container(
                      height: 58,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: _Ui.bg,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE9E3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.calendar_month_rounded,
                              size: 20,
                              color: Color(0xFFF0512F),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Entro (facoltativo)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: _Ui.mute,
                                  ),
                                ),
                                Text(
                                  _date == null
                                      ? 'Nessuna'
                                      : DateFormat('MMM yyyy', 'it_IT')
                                          .format(_date!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: _Ui.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_date != null)
                            GestureDetector(
                              onTap: () => setState(() => _date = null),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: _Ui.mute,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (hint != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1EEFF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  hint,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: Color(0xFF5B4BD6),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _primaryButton(
              label: _isEdit ? 'Salva modifiche' : 'Crea obiettivo',
              onPressed: _submit,
            ),
            if (_isEdit) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: _delete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: _Ui.red,
                    size: 20,
                  ),
                  label: const Text(
                    'Elimina obiettivo',
                    style: TextStyle(
                      color: _Ui.red,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SavingsSheet extends StatefulWidget {
  final AppState state;
  final Goal goal;

  const _SavingsSheet({required this.state, required this.goal});

  @override
  State<_SavingsSheet> createState() => _SavingsSheetState();
}

class _SavingsSheetState extends State<_SavingsSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  bool _addMode = true; // true = aggiungi, false = imposta il totale

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _newTotal {
    final v = _parse(_amount.text);
    if (v == null || v < 0) return null;
    final total = _addMode ? widget.goal.currentAmount + v : v;
    return total < 0 ? 0 : total;
  }

  void _quick(double v) {
    final cur = _parse(_amount.text) ?? 0;
    final next = cur + v;
    _amount.text = _num(next).replaceAll('.', '');
    _amount.selection = TextSelection.collapsed(offset: _amount.text.length);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final total = _newTotal;
    if (total == null) return;

    final goal = widget.goal;
    final reached = goal.currentAmount < goal.targetAmount &&
        total >= goal.targetAmount;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    await widget.state.addGoal(goal.copyWith(currentAmount: total));

    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          reached ? 'Obiettivo raggiunto! 🎉' : 'Risparmi aggiornati ✅',
        ),
      ),
    );
  }

  Widget _mode(String label, bool add) {
    final selected = _addMode == add;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _addMode = add),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? _Ui.shadow(0.08) : const [],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: selected ? _Ui.navy : _Ui.mute,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.goal;
    final total = _newTotal;
    final newPct = total == null || g.targetAmount <= 0
        ? null
        : ((total / g.targetAmount).clamp(0.0, 1.0) * 100).round();

    return _sheetFrame(
      context: context,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _handle(),
            const SizedBox(height: 14),
            Text(
              g.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Finora ${_num(g.currentAmount)} € su ${_num(g.targetAmount)} €',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _Ui.mute,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _Ui.bg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  _mode('Aggiungi', true),
                  _mode('Imposta il totale', false),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _Ui.ink,
              ),
              decoration: _field(
                hint: _addMode ? 'Quanto aggiungi?' : 'Totale risparmiato',
                icon: Icons.savings_rounded,
                iconColor: _Ui.green,
                iconBg: const Color(0xFFDDF6E8),
                suffix: '€   ',
              ),
              validator: (v) {
                final x = _parse(v ?? '');
                if (x == null || x < 0) return 'Valore non valido';
                if (_addMode && x == 0) return 'Inserisci un importo';
                return null;
              },
            ),
            if (_addMode) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in const [20.0, 50.0, 100.0, 500.0])
                    GestureDetector(
                      onTap: () => _quick(v),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6EDFF),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '+${v.round()} €',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _Ui.blue,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (total != null && newPct != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1EEFF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'Nuovo totale: ${_num(total)} € ($newPct%)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF5B4BD6),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _primaryButton(label: 'Salva', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
