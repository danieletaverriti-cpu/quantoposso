import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import '../../services/ai_service.dart';
import '../../services/category_guesser.dart';
import '../../services/fixed_term.dart';
import '../widgets/format.dart';
import '../widgets/planned_section.dart';

// ---------------------------------------------------------------------------
// Colori e categorie (le stesse delle spese, cosi tutta l'app e coerente)
// ---------------------------------------------------------------------------

class _Ui {
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const bg = Color(0xFFF4F6FB);
  static const blue = Color(0xFF2F5BFF);
  static const line = Color(0xFFEDF1F8);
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

const List<String> _allCategories = [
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

/// Categorie piu tipiche per una spesa fissa: sono le prime che si vedono.
const List<String> _commonCategories = [
  'Casa',
  'Bollette',
  'Auto',
  'Svago',
  'Sport',
  'Salute',
  'Tasse',
  'Varie',
];

const Map<String, IconData> _catIcons = {
  'Abbigliamento': Icons.checkroom,
  'Animali': Icons.pets,
  'Auto': Icons.directions_car,
  'Bar': Icons.local_cafe,
  'Bollette': Icons.bolt_rounded,
  'Casa': Icons.home_rounded,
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
};

const Map<String, Color> _catColors = {
  'Abbigliamento': Color(0xFFEC4899),
  'Animali': Color(0xFFA16207),
  'Auto': Color(0xFFF0512F),
  'Bar': Color(0xFF92400E),
  'Bollette': Color(0xFFD97706),
  'Casa': Color(0xFF2F5BFF),
  'Cura Personale': Color(0xFFDB2777),
  'Hobby': Color(0xFF0D9488),
  'Farmacia': Color(0xFF10B981),
  'Regali': Color(0xFFE11D48),
  'Ristorante': Color(0xFFEA580C),
  'Salute': Color(0xFFEF4444),
  'Spesa alimentare': Color(0xFF65A30D),
  'Sport': Color(0xFF16A34A),
  'Svago': Color(0xFF6D5BF6),
  'Tasse': Color(0xFF475569),
  'Tecnologia': Color(0xFF0EA5E9),
  'Trasporti': Color(0xFF0891B2),
  'Varie': Color(0xFF64748B),
  'Viaggi': Color(0xFF7C3AED),
};

IconData _iconFor(String category) => _catIcons[category] ?? Icons.category;
Color _colorFor(String category) =>
    _catColors[category] ?? const Color(0xFF64748B);

/// Categoria di una spesa fissa. Le voci salvate prima di questa versione non
/// ne hanno una: si ricava dal nome (tutto in locale), altrimenti "Varie".
String _categoryOf(FixedExpense e) {
  if (e.category.isNotEmpty) return e.category;
  return CategoryGuesser.guess(e.name, const <Expense>[])?.category ?? 'Varie';
}

/// Testo sotto il nome: "ogni mese" oppure, per le spese a termine, quante
/// rate restano e quando finiscono.
String _subtitleOf(FixedExpense e, AppState state) {
  if (e.endDate == null) return 'ogni mese';
  final s = state.settings;
  final left = FixedTerm.remainingInstallments(
    expense: e,
    today: DateTime.now(),
    paydayDay: s.paydayDay,
    lastSalaryDateIso: s.lastSalaryDateIso,
    useRealSalaryCycle: s.useRealSalaryCycle,
  );
  if (left == null) return 'ogni mese';
  if (left <= 0) return 'rate finite · da rimuovere';
  if (left == 1) return 'ultima rata · entro il ${dateLabel(e.endDate!)}';
  return 'ancora $left rate · fino al ${dateLabel(e.endDate!)}';
}

String _percentLabel(double v) {
  final p = v * 100;
  if (p > 0 && p < 1) return '<1%';
  return '${p.round()}%';
}

// ---------------------------------------------------------------------------
// Schermata
// ---------------------------------------------------------------------------

class FixedScreen extends StatelessWidget {
  final AppState state;
  const FixedScreen({super.key, required this.state});

  Future<void> _openSheet(BuildContext context, {FixedExpense? existing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FixedSheet(
        state: state,
        existing: existing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final total = state.fixed.fold<double>(0, (s, e) => s + e.amount);
        final incomeTotal =
            state.incomes.fold<double>(0, (s, i) => s + i.amount);
        final percent =
            incomeTotal <= 0 ? 0.0 : (total / incomeTotal).clamp(0.0, 1.0);

        // Raggruppo per categoria: la piu pesante per prima.
        final groups = <String, List<FixedExpense>>{};
        for (final e in state.fixed) {
          groups.putIfAbsent(_categoryOf(e), () => []).add(e);
        }
        double sumOf(List<FixedExpense> l) =>
            l.fold<double>(0, (s, e) => s + e.amount);
        final cats = groups.keys.toList()
          ..sort((a, b) => sumOf(groups[b]!).compareTo(sumOf(groups[a]!)));
        for (final l in groups.values) {
          l.sort((a, b) => b.amount.compareTo(a.amount));
        }

        final topInset = MediaQuery.paddingOf(context).top;
        final screen = MediaQuery.sizeOf(context);
        final scale = (screen.width / 390).clamp(0.85, 1.15).toDouble();
        final compact = screen.height < 720;
        final count = state.fixed.length;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: _Ui.bg,
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                _FixedHero(
                  topInset: topInset,
                  scale: scale,
                  compact: compact,
                  count: count,
                  total: total,
                  percent: percent,
                  hasIncome: incomeTotal > 0,
                  onAdd: () => _openSheet(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.fixed.isEmpty)
                        ...[
                          const _EmptyCard(),
                          if (state.planned.isNotEmpty)
                            PlannedSection(
                              state: state,
                              cycleEndExclusive:
                                  state.currentCycleEndExclusive,
                              title: 'Programmate',
                              padding: const EdgeInsets.only(top: 28),
                              maxItems: 50,
                            ),
                        ]
                      else ...[
                        _BreakdownCard(
                          cats: cats,
                          totals: {
                            for (final c in cats) c: sumOf(groups[c]!),
                          },
                          total: total,
                        ),
                        for (final c in cats) ...[
                          const SizedBox(height: 22),
                          _CategoryGroup(
                            category: c,
                            items: groups[c]!,
                            subtotal: sumOf(groups[c]!),
                            onEdit: (e) => _openSheet(context, existing: e),
                            onDelete: state.deleteFixed,
                            subtitleOf: (e) => _subtitleOf(e, state),
                          ),
                        ],
                        if (state.planned.isNotEmpty)
                          PlannedSection(
                            state: state,
                            cycleEndExclusive: state.currentCycleEndExclusive,
                            title: 'Programmate',
                            padding: const EdgeInsets.only(top: 28),
                            maxItems: 50,
                          ),
                        const SizedBox(height: 18),
                        const Center(
                          child: Text(
                            'Tocca una voce per modificarla · scorri a sinistra per eliminarla',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Blocco blu in alto
// ---------------------------------------------------------------------------

class _FixedHero extends StatelessWidget {
  final double topInset;
  final double scale;
  final bool compact;
  final int count;
  final double total;
  final double percent;
  final bool hasIncome;
  final VoidCallback onAdd;

  const _FixedHero({
    required this.topInset,
    required this.scale,
    required this.compact,
    required this.count,
    required this.total,
    required this.percent,
    required this.hasIncome,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final amountText = euro(total).replaceAll('€', '').trim();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.4, -1),
            end: Alignment(0.6, 1),
            colors: [Color(0xFF0A1640), Color(0xFF12349F), Color(0xFF2F5BFF)],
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
                    colors: [Color(0x886D5BF6), Color(0x006D5BF6)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -90,
              bottom: 40,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 28),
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
                          Icons.lock_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Uscite fisse',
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Text(
                          count == 1 ? '1 voce' : '$count voci',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Le spese ricorrenti che pesano ogni mese.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                  SizedBox(height: compact ? 16 : 26),
                  Center(
                    child: Text(
                      'TOTALE AL MESE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            amountText,
                            style: TextStyle(
                              fontSize: 68 * scale,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -3,
                              height: 1.05,
                              color: Colors.white,
                              fontFeatures: _Ui.numberFeatures,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '€',
                              style: TextStyle(
                                fontSize: 28 * scale,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: percent),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOut,
                      builder: (context, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFF9BEFD3),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      hasIncome
                          ? 'Occupano il ${(percent * 100).round()}% delle tue entrate'
                          : 'Aggiungi le entrate per vedere quanto pesano',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 58,
                    child: ElevatedButton.icon(
                      onPressed: onAdd,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF12349F),
                        elevation: 10,
                        shadowColor: Colors.black.withValues(alpha: 0.35),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 24),
                      label: const Text(
                        'Aggiungi uscita fissa',
                        style: TextStyle(
                          fontSize: 16,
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

// ---------------------------------------------------------------------------
// Elenco
// ---------------------------------------------------------------------------

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: _Ui.shadow(),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFE6EDFF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.lock_rounded,
              color: _Ui.blue,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Nessuna uscita fissa',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Affitto, bollette, abbonamenti: aggiungili una volta sola e '
            'Quanto Posso li considera ogni mese.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: _Ui.mute,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  final List<String> cats;
  final Map<String, double> totals;
  final double total;

  const _BreakdownCard({
    required this.cats,
    required this.totals,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: _Ui.shadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'Dove vanno i soldi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _Ui.ink,
                  ),
                ),
              ),
              Text(
                'per categoria',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _Ui.mute,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (int i = 0; i < cats.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: ((totals[cats[i]]! / (total <= 0 ? 1 : total)) *
                                  1000)
                              .round()
                              .clamp(8, 1000)
                              .toInt(),
                      child: ColoredBox(color: _colorFor(cats[i])),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (final c in cats)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _colorFor(c),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$c ',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _Ui.mute,
                      ),
                    ),
                    Text(
                      _percentLabel(
                        total <= 0 ? 0 : totals[c]! / total,
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _Ui.ink,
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

class _CategoryGroup extends StatelessWidget {
  final String category;
  final List<FixedExpense> items;
  final double subtotal;
  final void Function(FixedExpense e) onEdit;
  final void Function(String id) onDelete;
  final String Function(FixedExpense e) subtitleOf;

  const _CategoryGroup({
    required this.category,
    required this.items,
    required this.subtotal,
    required this.onEdit,
    required this.onDelete,
    required this.subtitleOf,
  });

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(_iconFor(category), color: color, size: 16),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: _Ui.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                items.length == 1 ? '1 voce' : '${items.length} voci',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _Ui.mute,
                ),
              ),
              const Spacer(),
              Text(
                euro(subtotal),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: _Ui.numberFeatures,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: _Ui.shadow(),
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 18, endIndent: 18, color: _Ui.line),
                  _FixedRow(
                    expense: items[i],
                    category: category,
                    onEdit: () => onEdit(items[i]),
                    onDelete: () => onDelete(items[i].id),
                    subtitle: subtitleOf(items[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FixedRow extends StatelessWidget {
  final FixedExpense expense;
  final String category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final String subtitle;

  const _FixedRow({
    required this.expense,
    required this.category,
    required this.onEdit,
    required this.onDelete,
    this.subtitle = 'ogni mese',
  });

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(category);

    return Dismissible(
      key: ValueKey('fixed_${expense.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.centerRight,
        color: _Ui.red.withValues(alpha: 0.12),
        child: const Icon(Icons.delete_outline_rounded, color: _Ui.red),
      ),
      onDismissed: (_) => onDelete(),
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(_iconFor(category), color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _Ui.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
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
              const SizedBox(width: 8),
              Text(
                euro(expense.amount),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _Ui.ink,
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

// ---------------------------------------------------------------------------
// Foglio "Nuova / Modifica uscita fissa" con categoria automatica
// ---------------------------------------------------------------------------

class _FixedSheet extends StatefulWidget {
  final AppState state;
  final FixedExpense? existing;

  const _FixedSheet({required this.state, this.existing});

  @override
  State<_FixedSheet> createState() => _FixedSheetState();
}

class _FixedSheetState extends State<_FixedSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _amount;

  late String _category;
  bool _categoryTouched = false;
  bool _autoGuessed = false;
  bool _autoFromAi = false;
  bool _aiBusy = false;
  bool _showAll = false;
  Timer? _aiTimer;

  // spesa a termine (finanziamento, rate)
  late final TextEditingController _rates;
  bool _hasEnd = false;
  bool _termSuggested = false;
  bool _termDismissed = false;
  Timer? _termTimer;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _name = TextEditingController(text: ex?.name ?? '');
    _amount = TextEditingController(
      text: ex == null
          ? ''
          : ex.amount
              .toStringAsFixed(ex.amount == ex.amount.roundToDouble() ? 0 : 2)
              .replaceAll('.', ','),
    );
    _category = ex == null ? 'Varie' : _categoryOf(ex);

    _rates = TextEditingController();
    if (ex != null && ex.endDate != null) {
      _hasEnd = true;
      final left = _remainingOf(ex);
      if (left != null && left > 0) _rates.text = left.toString();
    }
  }

  int? _remainingOf(FixedExpense e) {
    final s = widget.state.settings;
    return FixedTerm.remainingInstallments(
      expense: e,
      today: DateTime.now(),
      paydayDay: s.paydayDay,
      lastSalaryDateIso: s.lastSalaryDateIso,
      useRealSalaryCycle: s.useRealSalaryCycle,
    );
  }

  @override
  void dispose() {
    _aiTimer?.cancel();
    _termTimer?.cancel();
    _name.dispose();
    _amount.dispose();
    _rates.dispose();
    super.dispose();
  }

  double? _parseAmount(String raw) =>
      double.tryParse(raw.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.'));

  // --- categoria automatica ------------------------------------------------

  /// Mentre scrivi il nome propone la categoria: prima le regole locali, poi
  /// (solo Pro e con consenso) l'AI. In modifica non cambia nulla da sola.
  void _onNameChanged(String text) {
    if (!_isEdit) _checkTerm(text);
    if (_isEdit || _categoryTouched) return;

    _aiTimer?.cancel();
    if (_aiBusy) setState(() => _aiBusy = false);

    final guess = CategoryGuesser.guess(text, const <Expense>[]);
    if (guess != null) {
      setState(() {
        _category = guess.category;
        _autoGuessed = true;
        _autoFromAi = false;
      });
      return;
    }

    if (_autoGuessed) setState(() => _autoGuessed = false);
    _scheduleAi(text);
  }

  /// Mentre scrivi il nome capisce se sembra un finanziamento / una spesa a
  /// rate: prima parole chiave (locale), poi, solo Pro e con consenso gia'
  /// dato, l'AI (si invia solo il nome). Propone soltanto: decidi tu.
  void _checkTerm(String text) {
    _termTimer?.cancel();
    if (_hasEnd || _termDismissed) return;

    if (FixedTermGuesser.looksLikeTermExpense(text)) {
      if (!_termSuggested) setState(() => _termSuggested = true);
      return;
    }
    if (_termSuggested) setState(() => _termSuggested = false);

    if (!widget.state.isProActive) return;
    if (CategoryGuesser.normalize(text).length < 3) return;

    _termTimer = Timer(const Duration(milliseconds: 1100), () async {
      if (!mounted) return;
      final r = await AiService.instance.looksLikeTermExpense(text);
      if (!mounted) return;
      // Nome cambiato nel frattempo, o scelta gia' fatta: risposta vecchia.
      if (_name.text != text || _hasEnd || _termDismissed) return;
      if (r == true) setState(() => _termSuggested = true);
    });
  }

  Future<bool> _askAiConsent() async {
    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Analisi AI delle note'),
        content: const SingleChildScrollView(
          child: Text(
            'Quando il testo non viene riconosciuto, Quanto Posso puo chiedere '
            'a un\'intelligenza artificiale di proporre la categoria.\n\n'
            'Verranno inviati il testo scritto e l\'importo, senza nome ne '
            'altri tuoi dati, a un nostro server e ad Anthropic (Claude). '
            'Non scrivere informazioni che non vuoi condividere, come dati '
            'sulla salute.\n\n'
            'Puoi cambiare idea in ogni momento da Impostazioni > Privacy.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, grazie'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Acconsento'),
          ),
        ],
      ),
    );
    return res ?? false;
  }

  void _scheduleAi(String text) {
    if (!widget.state.isProActive) return;
    if (CategoryGuesser.normalize(text).length < 4) return;

    _aiTimer = Timer(const Duration(milliseconds: 900), () async {
      if (!mounted) return;

      var consent = await AiService.instance.consentDecision();
      if (!mounted) return;
      if (consent == null) {
        consent = await _askAiConsent();
        await AiService.instance.setConsent(consent);
      }
      if (!mounted || consent != true) return;
      if (_name.text != text || _categoryTouched) return;

      setState(() => _aiBusy = true);

      final guess = await AiService.instance.categorize(
        text,
        amount: _parseAmount(_amount.text),
      );

      if (!mounted) return;
      // Nel frattempo il nome e cambiato: risposta vecchia, si ignora.
      if (_name.text != text) return;

      if (guess == null || !_allCategories.contains(guess.category)) {
        setState(() => _aiBusy = false);
        return;
      }

      setState(() {
        _category = guess.category;
        _autoGuessed = true;
        _autoFromAi = true;
        _aiBusy = false;
      });
    });
  }

  // --- salvataggio ---------------------------------------------------------

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final settings = widget.state.settings;
    final ex = widget.existing;

    DateTime? endDate;
    DateTime? endAskAfter;
    if (_hasEnd) {
      final n = int.parse(_rates.text.trim());
      // Rate non toccate in modifica: si tiene la data com'e', senza farla
      // "slittare" ogni volta che si salva.
      if (ex != null && ex.endDate != null && n == _remainingOf(ex)) {
        endDate = ex.endDate;
        endAskAfter = ex.endAskAfter;
      } else {
        endDate = FixedTerm.endDateFor(
          remaining: n,
          today: DateTime.now(),
          paydayDay: settings.paydayDay,
          lastSalaryDateIso: settings.lastSalaryDateIso,
          useRealSalaryCycle: settings.useRealSalaryCycle,
        );
      }
    }

    final fixed = FixedExpense(
      id: ex?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: _name.text.trim(),
      amount: _parseAmount(_amount.text)!,
      category: _category,
      endDate: endDate,
      endAskAfter: endAskAfter,
    );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    await widget.state.addFixed(fixed);

    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _isEdit ? 'Uscita fissa aggiornata ✅' : 'Uscita fissa aggiunta ✅',
        ),
      ),
    );
  }

  // --- grafica -------------------------------------------------------------

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    String? suffix,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder border(Color c, [double w = 0]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
        );

    return InputDecoration(
      filled: true,
      fillColor: _Ui.bg,
      contentPadding: const EdgeInsets.symmetric(vertical: 20),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(const Color(0xFFD9E2FF), 1.5),
      errorBorder: border(_Ui.red, 1.5),
      focusedErrorBorder: border(_Ui.red, 1.5),
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: Color(0xFF94A3B8),
      ),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 12, right: 10),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 60),
      suffixText: suffix,
      suffixStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: _Ui.mute,
      ),
      suffixIcon: suffixIcon,
    );
  }

  Widget _chip(String c) {
    final selected = c == _category;
    final color = _colorFor(c);

    return GestureDetector(
      onTap: () => setState(() {
        _category = c;
        _categoryTouched = true;
        _autoGuessed = false;
        _aiTimer?.cancel();
        _aiBusy = false;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : _Ui.bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_iconFor(c), size: 16, color: selected ? color : _Ui.mute),
            const SizedBox(width: 8),
            Text(
              c,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? color : _Ui.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _termSection() {
    final suggestion = (!_hasEnd && _termSuggested && !_termDismissed)
        ? Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4DD),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sembra un finanziamento o una spesa a rate. '
                  'Vuoi indicare quante rate mancano? A fine rate ti '
                  'chiedo se rimuoverla.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: Color(0xFF92580A),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _termSuggested = false;
                        _termDismissed = true;
                      }),
                      child: const Text('No'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _hasEnd = true;
                        _termSuggested = false;
                      }),
                      child: const Text('Indica le rate'),
                    ),
                  ],
                ),
              ],
            ),
          )
        : const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        suggestion,
        Container(
          decoration: BoxDecoration(
            color: _Ui.bg,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              SwitchListTile(
                value: _hasEnd,
                onChanged: (v) => setState(() {
                  _hasEnd = v;
                  if (v) _termSuggested = false;
                }),
                title: const Text(
                  'Ha una fine?',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                  ),
                ),
                subtitle: const Text(
                  'Finanziamento, rate, noleggio',
                  style: TextStyle(fontSize: 12, color: _Ui.mute),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              if (_hasEnd)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                  child: TextFormField(
                    controller: _rates,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Rate ancora da pagare',
                      helperText:
                          'Conta anche quella di questo mese, se deve ancora '
                          'essere pagata.',
                      helperMaxLines: 2,
                      suffixText: 'rate   ',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (v) {
                      if (!_hasEnd) return null;
                      final n = int.tryParse((v ?? '').trim());
                      if (n == null || n < 1) return 'Inserisci le rate (almeno 1)';
                      if (n > FixedTerm.maxInstallments) {
                        return 'Massimo ${FixedTerm.maxInstallments} rate';
                      }
                      return null;
                    },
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
    final inset = MediaQuery.viewInsetsOf(context).bottom;

    String? aiStatus;
    if (!_isEdit) {
      if (_aiBusy) {
        aiStatus = 'Sto cercando la categoria con l\'AI...';
      } else if (_autoGuessed && !_categoryTouched) {
        aiStatus = _autoFromAi
            ? 'Scelta con l\'AI: $_category. Puoi cambiarla.'
            : 'Categoria scelta in automatico: $_category. Puoi cambiarla.';
      } else {
        aiStatus = 'Scrivi il nome: la categoria si sceglie da sola';
      }
    }

    // Prima le categorie piu tipiche (piu quella scelta), poi tutte.
    final shown = _showAll
        ? _allCategories
        : <String>{..._commonCategories, _category}.toList();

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
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD5DCEB),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isEdit ? 'Modifica uscita fissa' : 'Nuova uscita fissa',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: _Ui.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Si ripete ogni mese e riduce il tuo budget.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: _Ui.mute,
                    ),
                  ),
                  const SizedBox(height: 18),

                  TextFormField(
                    controller: _name,
                    autofocus: !_isEdit,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: _onNameChanged,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _Ui.ink,
                    ),
                    decoration: _fieldDecoration(
                      hint: 'Nome (es. Affitto, Netflix)',
                      icon: Icons.edit_note_rounded,
                      iconColor: _Ui.blue,
                      iconBg: const Color(0xFFE6EDFF),
                      suffixIcon: _aiBusy
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Inserisci un nome'
                        : null,
                  ),

                  if (aiStatus != null) ...[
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
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            size: 16,
                            color: Color(0xFF6D5BF6),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              aiStatus,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                                color: Color(0xFF5B4BD6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _amount,
                    textInputAction: TextInputAction.done,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                    ),
                    decoration: _fieldDecoration(
                      hint: 'Importo, es. 19,99',
                      icon: Icons.euro_rounded,
                      iconColor: const Color(0xFF16A34A),
                      iconBg: const Color(0xFFDDF6E8),
                      suffix: '€ / mese   ',
                    ),
                    validator: (v) {
                      final x = (v ?? '').trim();
                      if (x.isEmpty) return 'Inserisci un importo';
                      final parsed = _parseAmount(x);
                      if (parsed == null) return 'Formato non valido';
                      if (parsed <= 0) return 'Deve essere maggiore di zero';
                      return null;
                    },
                  ),

                  const SizedBox(height: 14),
                  _termSection(),

                  const SizedBox(height: 18),
                  const Text(
                    'Categoria',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: _Ui.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in shown) _chip(c),
                      GestureDetector(
                        onTap: () => setState(() => _showAll = !_showAll),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: _Ui.bg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _showAll ? 'meno' : '+ altre',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _Ui.mute,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),
                  DecoratedBox(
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
                          color: const Color(0xFF2F5BFF).withValues(alpha: 0.40),
                        ),
                      ],
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 60,
                      child: ElevatedButton.icon(
                        onPressed: _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                        label: Text(
                          _isEdit ? 'Salva modifiche' : 'Salva uscita fissa',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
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
      ),
    );
  }
}
