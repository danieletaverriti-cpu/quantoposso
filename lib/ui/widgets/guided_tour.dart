import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Chiavi degli elementi che il giro guidato può evidenziare.
///
/// Ogni chiave va assegnata a un solo widget alla volta (la Home e la barra
/// in basso ne esistono una sola copia).
class TourKeys {
  TourKeys._();

  static final GlobalKey menu = GlobalKey(debugLabel: 'tour_menu');
  static final GlobalKey cycle = GlobalKey(debugLabel: 'tour_cycle');
  static final GlobalKey amount = GlobalKey(debugLabel: 'tour_amount');
  static final GlobalKey cta = GlobalKey(debugLabel: 'tour_cta');
  static final GlobalKey mic = GlobalKey(debugLabel: 'tour_mic');
  static final GlobalKey fab = GlobalKey(debugLabel: 'tour_fab');
  static final GlobalKey fisse = GlobalKey(debugLabel: 'tour_fisse');
  static final GlobalKey premi = GlobalKey(debugLabel: 'tour_premi');
}

class TourStep {
  /// Elemento da evidenziare. Se null il passo è una scheda al centro.
  final GlobalKey? target;
  final String title;
  final String text;

  /// Il "perché": una riga che spiega a cosa serve.
  final String? why;
  final String nextLabel;
  final double radius;

  /// Se true il pulsante principale non passa al passo successivo: avvisa
  /// chi ha creato il giro (che fa partire l'azione vera, ad esempio aprire
  /// la schermata Entrata) e il giro si mette in pausa.
  final bool pausesTour;

  const TourStep({
    this.target,
    required this.title,
    required this.text,
    this.why,
    this.nextLabel = 'Avanti',
    this.radius = 18,
    this.pausesTour = false,
  });
}

/// Giro guidato a schermo intero: scurisce tutto, lascia un "buco" sull'elemento
/// evidenziato e mostra un fumetto con cosa fare e perché.
class GuidedTour extends StatefulWidget {
  final List<TourStep> steps;
  final int initialIndex;

  /// Chiamata quando il giro finisce o viene saltato.
  final VoidCallback onFinish;

  /// Chiamata con l'indice del passo quando il suo pulsante fa partire
  /// un'azione ([TourStep.pausesTour]).
  final ValueChanged<int> onPause;

  const GuidedTour({
    super.key,
    required this.steps,
    required this.onFinish,
    required this.onPause,
    this.initialIndex = 0,
  });

  @override
  State<GuidedTour> createState() => _GuidedTourState();
}

class _GuidedTourState extends State<GuidedTour>
    with TickerProviderStateMixin {
  late final AnimationController _move;
  late final AnimationController _pulse;

  late int _index;
  Rect? _from;
  Rect? _to;
  bool _swapping = false;

  static const Color _blue = Color(0xFF2563EB);
  static const Color _violet = Color(0xFF7C3AED);

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.steps.length - 1);

    _move = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyStep(animate: false);
    });
  }

  @override
  void dispose() {
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  TourStep get _step => widget.steps[_index];

  Rect? _measure(TourStep step) {
    final key = step.target;
    if (key == null) return null;

    final ctx = key.currentContext;
    if (ctx == null) return null;

    // Se l'elemento è dentro una lista, lo porta in vista.
    try {
      Scrollable.ensureVisible(
        ctx,
        duration: Duration.zero,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    } catch (_) {}

    final ro = ctx.findRenderObject();
    final me = context.findRenderObject();
    if (ro is! RenderBox || me is! RenderBox || !ro.attached || !ro.hasSize) {
      return null;
    }

    final topLeft = me.globalToLocal(ro.localToGlobal(Offset.zero));
    return Rect.fromLTWH(
      topLeft.dx,
      topLeft.dy,
      ro.size.width,
      ro.size.height,
    ).inflate(8);
  }

  Rect _emptyAtCenter() {
    final size = MediaQuery.sizeOf(context);
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.42),
      width: 0,
      height: 0,
    );
  }

  void _applyStep({required bool animate}) {
    final measured = _measure(_step);
    final target = measured ?? _emptyAtCenter();

    setState(() {
      _from = animate ? (_current ?? target) : target;
      _to = target;
      _swapping = false;
    });

    if (animate) {
      _move.forward(from: 0);
    } else {
      _move.value = 1;
    }
    _remeasureNextFrame();
  }

  /// Se la lista si è spostata per portare l'elemento in vista, riallinea.
  void _remeasureNextFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _to == null) return;
      final m = _measure(_step);
      if (m == null) return;
      final t = _to!;
      if ((m.top - t.top).abs() > 1 || (m.left - t.left).abs() > 1) {
        setState(() {
          _from = m;
          _to = m;
        });
        _move.value = 1;
      }
    });
  }

  Rect? get _current {
    if (_to == null) return null;
    final from = _from ?? _to!;
    final t = Curves.easeOutCubic.transform(_move.value);
    return Rect.lerp(from, _to, t);
  }

  Future<void> _goTo(int i) async {
    if (i < 0 || i >= widget.steps.length) return;
    final from = _current;
    setState(() => _swapping = true);
    await Future<void>.delayed(const Duration(milliseconds: 110));
    if (!mounted) return;
    _index = i;
    final measured = _measure(_step);
    final target = measured ?? _emptyAtCenter();
    setState(() {
      _from = from ?? target;
      _to = target;
      _swapping = false;
    });
    _move.forward(from: 0);
    _remeasureNextFrame();
  }

  void _next() {
    final step = _step;
    if (step.pausesTour) {
      widget.onPause(_index);
      return;
    }
    if (_index >= widget.steps.length - 1) {
      widget.onFinish();
      return;
    }
    _goTo(_index + 1);
  }

  void _back() {
    if (_index > 0) _goTo(_index - 1);
  }

  @override
  Widget build(BuildContext context) {
    // Prima misura: niente da mostrare, evita un lampo della scheda al centro.
    if (_to == null) return const SizedBox.expand();

    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final step = _step;
    final last = _index == widget.steps.length - 1;
    final first = _index == 0;
    final hasTarget = step.target != null && (_to?.width ?? 0) > 0;

    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: Listenable.merge([_move, _pulse]),
        builder: (context, _) {
          final hole = _current;

          return Stack(
            fit: StackFit.expand,
            children: [
              // Il fondo scuro assorbe i tocchi: sotto non si preme nulla.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: CustomPaint(
                  painter: _HolePainter(
                    hole: hasTarget ? hole : null,
                    radius: step.radius,
                    pulse: _pulse.value,
                  ),
                  size: Size.infinite,
                ),
              ),
              _buildTip(
                context: context,
                size: size,
                pad: pad,
                step: step,
                hole: _to,
                hasTarget: hasTarget,
                first: first,
                last: last,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTip({
    required BuildContext context,
    required Size size,
    required EdgeInsets pad,
    required TourStep step,
    required Rect? hole,
    required bool hasTarget,
    required bool first,
    required bool last,
  }) {
    final middle = widget.steps.length - 2;
    final label = (first || last) ? 'AVVIO GUIDATO' : 'PASSO $_index DI $middle';

    final card = Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 36,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              letterSpacing: 0.9,
              fontWeight: FontWeight.w900,
              color: _blue,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            step.title,
            style: const TextStyle(
              fontSize: 19,
              height: 1.2,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            step.text,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: Color(0xFF334155),
            ),
          ),
          if (step.why != null) ...[
            const SizedBox(height: 11),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF3FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Perché: ',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    TextSpan(text: step.why),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF1E3A8A),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_index + 1) / widget.steps.length,
              minHeight: 4,
              backgroundColor: const Color(0xFFE5EAF4),
              valueColor: const AlwaysStoppedAnimation<Color>(_blue),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!last)
                TextButton(
                  onPressed: widget.onFinish,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF64748B),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Salta',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              const Spacer(),
              if (!first)
                TextButton(
                  onPressed: _back,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF334155),
                    backgroundColor: const Color(0xFFEEF1F8),
                    shape: const StadiumBorder(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: const Text(
                    'Indietro',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [_blue, _violet]),
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                ),
                child: TextButton(
                  onPressed: _next,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  ),
                  child: Text(
                    step.nextLabel,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final animated = AnimatedOpacity(
      opacity: _swapping ? 0 : 1,
      duration: const Duration(milliseconds: 120),
      child: card,
    );

    const side = 16.0;

    // Scheda al centro (intro e fine).
    if (!hasTarget || hole == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: side),
          child: animated,
        ),
      );
    }

    final below = hole.center.dy < size.height * 0.55;

    // Freccia che punta all'elemento.
    final caretX = (hole.center.dx - side - 9)
        .clamp(26.0, math.max(26.0, size.width - side * 2 - 26.0 - 18))
        .toDouble();

    final caret = Positioned(
      left: caretX,
      top: below ? -7 : null,
      bottom: below ? null : -7,
      child: Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );

    final withCaret = Stack(
      clipBehavior: Clip.none,
      children: [animated, caret],
    );

    if (below) {
      return Positioned(
        left: side,
        right: side,
        top: math.max(pad.top + 8, hole.bottom + 16),
        child: withCaret,
      );
    }

    return Positioned(
      left: side,
      right: side,
      bottom: math.max(pad.bottom + 8, size.height - hole.top + 16),
      child: withCaret,
    );
  }
}

class _HolePainter extends CustomPainter {
  final Rect? hole;
  final double radius;
  final double pulse;

  _HolePainter({
    required this.hole,
    required this.radius,
    required this.pulse,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);

    RRect? rr;
    final h = hole;
    if (h != null && h.width > 0 && h.height > 0) {
      final r = math.min(radius + 4, h.shortestSide / 2);
      rr = RRect.fromRectAndRadius(h, Radius.circular(r));
      path.addRRect(rr);
    }

    canvas.drawPath(path, Paint()..color = const Color(0xAD080C1E));

    if (rr != null) {
      canvas.drawRRect(
        rr.inflate(2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Colors.white,
      );

      canvas.drawRRect(
        rr.inflate(2 + 12 * pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: 0.55 * (1 - pulse)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HolePainter old) =>
      old.hole != hole || old.radius != radius || old.pulse != pulse;
}
