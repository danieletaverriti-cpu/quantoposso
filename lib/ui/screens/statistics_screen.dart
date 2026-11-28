import 'dart:ui' show ImageFilter;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/ui/screens/pro_screen.dart';

// ---------------------------------------------------------------------------
// Stile
// ---------------------------------------------------------------------------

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
  static const red = Color(0xFFEF4444);
  static const line = Color(0xFFEDF1F8);

  static const numberFeatures = [FontFeature.tabularFigures()];

  static List<BoxShadow> shadow([double alpha = 0.06]) => [
        BoxShadow(
          color: ink.withValues(alpha: alpha),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  static final NumberFormat _money = NumberFormat('#,##0.00', 'it_IT');

  /// 1234.5 -> "1.234,50"
  static String money(double v) => _money.format(v);

  /// 1234.5 -> "1.234,50 €"
  static String eur(double v) => '${money(v)} €';

  /// 11.63 -> "11,6%"
  static String pct(double v) =>
      '${v.abs().toStringAsFixed(1).replaceAll('.', ',')}%';

  static String cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

// ---------------------------------------------------------------------------
// Schermata
// ---------------------------------------------------------------------------

class StatisticsScreen extends StatefulWidget {
  final AppState state;
  const StatisticsScreen({super.key, required this.state});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  bool get _canGoNext {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    return !next.isAfter(DateTime(now.year, now.month));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final data = _buildStats();
        final topInset = MediaQuery.paddingOf(context).top;
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final isPro = widget.state.isProActive;

        final prevMonth =
            DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
        final prevName =
            DateFormat('MMMM', 'it_IT').format(prevMonth).toLowerCase();
        final prevShort =
            DateFormat('MMM', 'it_IT').format(prevMonth).toLowerCase();

        return Scaffold(
          backgroundColor: _Ui.bg,
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              _Hero(
                topInset: topInset,
                monthLabel: _Ui.cap(
                  DateFormat('MMMM yyyy', 'it_IT').format(_selectedMonth),
                ),
                canGoNext: _canGoNext,
                onPrev: _previousMonth,
                onNext: _nextMonth,
                onBack: () => Navigator.of(context).maybePop(),
                isPro: isPro,
                data: data,
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 18, 16, 28 + bottomInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopTiles(data: data, prevShort: prevShort),
                    const SizedBox(height: 14),
                    _MonthComparisonCard(data: data, prevName: prevName),
                    if (isPro) ...[
                      if (data.hasPrevious) ...[
                        const SizedBox(height: 14),
                        _TrendInsightCard(data: data, prevName: prevName),
                      ],
                      const SizedBox(height: 14),
                      _TrendChartCard(data: data),
                      const SizedBox(height: 14),
                      _CategoryDonutCard(data: data),
                      const SizedBox(height: 14),
                      _InsightsCard(data: data),
                    ] else ...[
                      const SizedBox(height: 14),
                      _ProLockedCard(state: widget.state),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _nextMonth() {
    if (!_canGoNext) return;
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    });
  }

  _StatsData _buildStats() {
    final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final monthEnd = (_selectedMonth.month == 12)
        ? DateTime(_selectedMonth.year + 1, 1, 1)
        : DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);

    final incomes = widget.state.incomes.where((i) {
      return !i.date.isBefore(monthStart) && i.date.isBefore(monthEnd);
    }).toList();

    final expenses = widget.state.expenses.where((e) {
      return !e.date.isBefore(monthStart) && e.date.isBefore(monthEnd);
    }).toList();

    final income = incomes.fold<double>(0, (s, i) => s + i.amount);
    final spentOnly = expenses.fold<double>(0, (s, e) => s + e.amount);
    final fixed = widget.state.fixed.fold<double>(0, (s, f) => s + f.amount);
    final monthlySaving = widget.state.settings.monthlySaving;

    final spent = spentOnly + fixed;
    final saved = (income - spent).clamp(0.0, double.infinity).toDouble();
    final budget =
        (income - monthlySaving).clamp(0.0, double.infinity).toDouble();
    final remaining =
        (income - spent - monthlySaving).clamp(0.0, double.infinity).toDouble();
    final budgetPercent = budget <= 0
        ? (spent > 0 ? 100.0 : 0.0)
        : ((spent / budget) * 100).clamp(0.0, 100.0).toDouble();

    final categoryMap = <String, double>{};
    for (final e in expenses) {
      categoryMap[e.category] = (categoryMap[e.category] ?? 0) + e.amount;
    }

    final topCategories = categoryMap.entries
        .map((e) => _CategoryStat(category: e.key, amount: e.value))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    final categoryTotal =
        topCategories.fold<double>(0, (s, c) => s + c.amount);

    final now = DateTime.now();
    final daysInMonth =
        DateUtils.getDaysInMonth(_selectedMonth.year, _selectedMonth.month);
    final today =
        (_selectedMonth.year == now.year && _selectedMonth.month == now.month)
            ? now.day
            : daysInMonth;

    final remainingDays = (daysInMonth - today + 1).clamp(1, 31).toDouble();
    final dailyAllowance = (remaining / remainingDays).toDouble();

    // Mese precedente. Le spese fisse si contano solo se quel mese ha
    // davvero dei movimenti, altrimenti il confronto sarebbe falso.
    final prevMonthStart =
        DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
    final prevMonthEnd = DateTime(_selectedMonth.year, _selectedMonth.month, 1);

    final prevExpenses = widget.state.expenses
        .where((e) =>
            !e.date.isBefore(prevMonthStart) && e.date.isBefore(prevMonthEnd))
        .toList();
    final prevIncomes = widget.state.incomes
        .where((i) =>
            !i.date.isBefore(prevMonthStart) && i.date.isBefore(prevMonthEnd))
        .toList();

    final hasPrevious = prevExpenses.isNotEmpty || prevIncomes.isNotEmpty;
    final previousMonthSpent = hasPrevious
        ? prevExpenses.fold<double>(0, (s, e) => s + e.amount) + fixed
        : 0.0;
    final previousMonthIncome =
        prevIncomes.fold<double>(0, (s, i) => s + i.amount);

    final monthlyTrend = <_MonthlyPoint>[];
    for (int offset = 5; offset >= 0; offset--) {
      final d = DateTime(_selectedMonth.year, _selectedMonth.month - offset, 1);
      final start = DateTime(d.year, d.month, 1);
      final end = DateTime(d.year, d.month + 1, 1);

      final mIncomes = widget.state.incomes
          .where((i) => !i.date.isBefore(start) && i.date.isBefore(end))
          .toList();
      final mExpenses = widget.state.expenses
          .where((e) => !e.date.isBefore(start) && e.date.isBefore(end))
          .toList();

      final mIncome = mIncomes.fold<double>(0, (s, i) => s + i.amount);
      final hasData = mIncomes.isNotEmpty || mExpenses.isNotEmpty;
      final mSpent = mExpenses.fold<double>(0, (s, e) => s + e.amount) +
          ((offset == 0 || hasData) ? fixed : 0.0);

      monthlyTrend.add(
        _MonthlyPoint(
          label: _Ui.cap(DateFormat('MMM', 'it_IT').format(d)),
          income: mIncome,
          spent: mSpent,
        ),
      );
    }

    return _StatsData(
      income: income.toDouble(),
      spent: spent.toDouble(),
      saved: saved,
      remaining: remaining,
      budget: budget,
      budgetPercent: budgetPercent,
      expenseCount: expenses.length,
      topCategories: topCategories,
      categoryTotal: categoryTotal,
      topCategory: topCategories.isEmpty ? null : topCategories.first,
      dailyAllowance: dailyAllowance,
      previousMonthSpent: previousMonthSpent.toDouble(),
      previousMonthIncome: previousMonthIncome.toDouble(),
      hasPrevious: hasPrevious,
      monthlyTrend: monthlyTrend,
    );
  }
}

// ---------------------------------------------------------------------------
// Dati
// ---------------------------------------------------------------------------

class _StatsData {
  final double income;
  final double spent;
  final double saved;
  final double remaining;
  final double budget;
  final double budgetPercent;
  final int expenseCount;
  final List<_CategoryStat> topCategories;
  final double categoryTotal;
  final _CategoryStat? topCategory;
  final double dailyAllowance;
  final double previousMonthSpent;
  final double previousMonthIncome;
  final bool hasPrevious;
  final List<_MonthlyPoint> monthlyTrend;

  _StatsData({
    required this.income,
    required this.spent,
    required this.saved,
    required this.remaining,
    required this.budget,
    required this.budgetPercent,
    required this.expenseCount,
    required this.topCategories,
    required this.categoryTotal,
    required this.topCategory,
    required this.dailyAllowance,
    required this.previousMonthSpent,
    required this.previousMonthIncome,
    required this.hasPrevious,
    required this.monthlyTrend,
  });
}

class _MonthlyPoint {
  final String label;
  final double income;
  final double spent;

  _MonthlyPoint({
    required this.label,
    required this.income,
    required this.spent,
  });
}

class _CategoryStat {
  final String category;
  final double amount;

  _CategoryStat({
    required this.category,
    required this.amount,
  });
}

// ---------------------------------------------------------------------------
// Componenti comuni
// ---------------------------------------------------------------------------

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
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: _Ui.shadow(),
      ),
      child: child,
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

// ---------------------------------------------------------------------------
// Hero
// ---------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  final double topInset;
  final String monthLabel;
  final bool canGoNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final bool isPro;
  final _StatsData data;

  const _Hero({
    required this.topInset,
    required this.monthLabel,
    required this.canGoNext,
    required this.onPrev,
    required this.onNext,
    required this.onBack,
    required this.isPro,
    required this.data,
  });

  Color get _barColor {
    if (data.budgetPercent >= 95) return const Color(0xFFFF8A6B);
    if (data.budgetPercent >= 75) return _Ui.gold;
    return const Color(0xFF6EE7B7);
  }

  Widget _round(IconData icon, VoidCallback? onTap) {
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overBudget = data.spent > data.budget && data.income > 0;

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
                  _round(Icons.arrow_back_rounded, onBack),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Statistiche',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (!isPro)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _Ui.gold,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'PRO',
                        style: TextStyle(
                          color: Color(0xFF5A3A00),
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                child: Row(
                  children: [
                    _round(Icons.chevron_left_rounded, onPrev),
                    Expanded(
                      child: Center(
                        child: Text(
                          monthLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _round(Icons.chevron_right_rounded, canGoNext ? onNext : null),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'BUDGET RIMANENTE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _Ui.money(data.remaining),
                      style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -2,
                        height: 1.1,
                        color: Colors.white,
                        fontFeatures: _Ui.numberFeatures,
                      ),
                    ),
                    const SizedBox(width: 6),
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
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Stack(
                    children: [
                      Container(
                        height: 10,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      FractionallySizedBox(
                        widthFactor: (data.budgetPercent / 100).clamp(0.0, 1.0),
                        child: Container(height: 10, color: _barColor),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Spesi ${_Ui.eur(data.spent)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.8),
                            fontFeatures: _Ui.numberFeatures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Budget ${_Ui.eur(data.budget)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.8),
                            fontFeatures: _Ui.numberFeatures,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (overBudget) ...[
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _Ui.coral.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Budget superato di ${_Ui.eur(data.spent - data.budget)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Entrate / Spese / Risparmio
// ---------------------------------------------------------------------------

class _TopTiles extends StatelessWidget {
  final _StatsData data;
  final String prevShort;

  const _TopTiles({required this.data, required this.prevShort});

  String _vs(double now, double before) {
    if (!data.hasPrevious || before <= 0) return 'nessun confronto';
    final change = (now - before) / before * 100;
    if (change.abs() < 0.05) return 'come $prevShort';
    final sign = change > 0 ? '+' : '−';
    return '$sign${_Ui.pct(change)} vs $prevShort';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _MiniTile(
            label: 'Entrate',
            value: data.income,
            sub: _vs(data.income, data.previousMonthIncome),
            icon: Icons.arrow_upward_rounded,
            bg: const Color(0xFFDDF6E8),
            fg: _Ui.green,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MiniTile(
            label: 'Spese',
            value: data.spent,
            sub: _vs(data.spent, data.previousMonthSpent),
            icon: Icons.arrow_downward_rounded,
            bg: const Color(0xFFFFE9E3),
            fg: _Ui.coral,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MiniTile(
            label: 'Risparmio',
            value: data.saved,
            sub: 'avanzo del mese',
            icon: Icons.savings_outlined,
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
          ),
        ),
      ],
    );
  }
}

class _MiniTile extends StatelessWidget {
  final String label;
  final double value;
  final String sub;
  final IconData icon;
  final Color bg;
  final Color fg;

  const _MiniTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _Ui.shadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconTile(icon: icon, bg: bg, fg: fg, size: 34),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _Ui.mute,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${_Ui.money(value)} €',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: _Ui.ink,
                fontFeatures: _Ui.numberFeatures,
              ),
            ),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              sub,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _Ui.faint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Confronto con il mese scorso
// ---------------------------------------------------------------------------

class _MonthComparisonCard extends StatelessWidget {
  final _StatsData data;
  final String prevName;

  const _MonthComparisonCard({required this.data, required this.prevName});

  Widget _row({
    required String label,
    required double now,
    required double before,
    required bool positiveIsGood,
  }) {
    Widget? chip;
    if (data.hasPrevious && before > 0) {
      final change = (now - before) / before * 100;
      if (change.abs() < 0.05) {
        chip = _deltaChip(
          text: '= invariato',
          color: _Ui.mute,
          bg: const Color(0xFFF1F5F9),
        );
      } else {
        final isUp = change > 0;
        final good = positiveIsGood ? isUp : !isUp;
        chip = _deltaChip(
          text: '${isUp ? '↑' : '↓'} ${_Ui.pct(change)}',
          color: good ? _Ui.green : _Ui.red,
          bg: good ? const Color(0xFFDDF6E8) : const Color(0xFFFEE2E2),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _Ui.mute,
                  ),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _Ui.eur(now),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                      fontFeatures: _Ui.numberFeatures,
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  data.hasPrevious
                      ? '${_Ui.eur(before)} a $prevName'
                      : 'Nessun dato a $prevName',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _Ui.faint,
                  ),
                ),
              ],
            ),
          ),
          if (chip != null) ...[const SizedBox(width: 10), chip],
        ],
      ),
    );
  }

  Widget _deltaChip({
    required String text,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle('Confronto con $prevName'),
          _row(
            label: 'Spese',
            now: data.spent,
            before: data.previousMonthSpent,
            positiveIsGood: false,
          ),
          const Divider(height: 1, thickness: 1, color: _Ui.line),
          _row(
            label: 'Entrate',
            now: data.income,
            before: data.previousMonthIncome,
            positiveIsGood: true,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pro: trend
// ---------------------------------------------------------------------------

class _TrendInsightCard extends StatelessWidget {
  final _StatsData data;
  final String prevName;

  const _TrendInsightCard({required this.data, required this.prevName});

  @override
  Widget build(BuildContext context) {
    final spentDelta = data.spent - data.previousMonthSpent;
    final incomeDelta = data.income - data.previousMonthIncome;

    final spendingImproved = spentDelta <= 0;
    final incomeImproved = incomeDelta >= 0;
    final overallGood = spendingImproved && incomeImproved;

    final title = overallGood
        ? 'Stai migliorando'
        : spendingImproved
            ? 'Buon controllo delle spese'
            : 'Occhio al trend del mese';

    final subtitle = overallGood
        ? (spentDelta < 0
            ? 'Spendi ${_Ui.eur(spentDelta.abs())} in meno rispetto a $prevName.'
            : 'Le tue spese sono stabili e le entrate stanno reggendo bene.')
        : spendingImproved
            ? 'Hai speso ${_Ui.eur(spentDelta.abs())} in meno rispetto a $prevName, continua così.'
            : 'Questo mese stai spendendo ${_Ui.eur(spentDelta.abs())} in più rispetto a $prevName.';

    final accent = overallGood
        ? _Ui.green
        : spendingImproved
            ? _Ui.blue
            : _Ui.red;

    final bg = overallGood
        ? const Color(0xFFDDF6E8)
        : spendingImproved
            ? const Color(0xFFE6EDFF)
            : const Color(0xFFFEE2E2);

    final icon = overallGood
        ? Icons.trending_up_rounded
        : spendingImproved
            ? Icons.verified_rounded
            : Icons.warning_amber_rounded;

    return _Card(
      child: Row(
        children: [
          _IconTile(icon: icon, bg: bg, fg: accent, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    color: _Ui.mute,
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

class _TrendChartCard extends StatelessWidget {
  final _StatsData data;
  const _TrendChartCard({required this.data});

  static String _compact(double v) {
    if (v >= 1000) {
      final k = v / 1000;
      return '${k.toStringAsFixed(k >= 10 ? 0 : 1).replaceAll('.', ',')}k';
    }
    return v.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final maxValue = [
      ...data.monthlyTrend.map((e) => e.income),
      ...data.monthlyTrend.map((e) => e.spent),
      100.0,
    ].reduce((a, b) => a > b ? a : b);

    final interval = maxValue / 4;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _CardTitle('Ultimi 6 mesi')),
              const _MiniLegend(color: _Ui.blue, label: 'Entrate'),
              const SizedBox(width: 12),
              const _MiniLegend(color: _Ui.coral, label: 'Spese'),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: maxValue * 1.15,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(enabled: false),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: _Ui.line,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: interval,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          _compact(value),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: _Ui.faint,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= data.monthlyTrend.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            data.monthlyTrend[i].label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                              color: _Ui.mute,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(data.monthlyTrend.length, (i) {
                  final p = data.monthlyTrend[i];
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      BarChartRodData(
                        toY: p.income,
                        width: 12,
                        color: _Ui.blue,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      BarChartRodData(
                        toY: p.spent,
                        width: 12,
                        color: _Ui.coral,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniLegend extends StatelessWidget {
  final Color color;
  final String label;
  const _MiniLegend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: _Ui.mute,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Pro: categorie
// ---------------------------------------------------------------------------

class _CategoryDonutCard extends StatelessWidget {
  final _StatsData data;
  const _CategoryDonutCard({required this.data});

  static const _colors = [
    _Ui.blue,
    _Ui.violet,
    _Ui.coral,
    _Ui.green,
    _Ui.gold,
  ];
  static const _otherColor = Color(0xFF94A3B8);

  @override
  Widget build(BuildContext context) {
    final all = data.topCategories;
    final total = data.categoryTotal;

    // Le prime 4 categorie + "Altre" se ce ne sono piu di 5.
    final items = <_CategoryStat>[];
    final colors = <Color>[];
    if (all.length <= 5) {
      for (var i = 0; i < all.length; i++) {
        items.add(all[i]);
        colors.add(_colors[i % _colors.length]);
      }
    } else {
      for (var i = 0; i < 4; i++) {
        items.add(all[i]);
        colors.add(_colors[i]);
      }
      final others = all.skip(4).fold<double>(0, (s, c) => s + c.amount);
      items.add(_CategoryStat(category: 'Altre', amount: others));
      colors.add(_otherColor);
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle(
            'Dove vanno i soldi',
            subtitle: 'Spese registrate nel mese, per categoria',
          ),
          const SizedBox(height: 16),
          if (items.isEmpty || total <= 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Nessuna spesa nel mese selezionato.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _Ui.mute,
                ),
              ),
            )
          else ...[
            Center(
              child: SizedBox(
                width: 190,
                height: 190,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        centerSpaceRadius: 58,
                        sectionsSpace: 3,
                        borderData: FlBorderData(show: false),
                        sections: List.generate(items.length, (i) {
                          return PieChartSectionData(
                            value: items[i].amount <= 0 ? 0.001 : items[i].amount,
                            title: '',
                            radius: 26,
                            color: colors[i],
                          );
                        }),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Totale',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _Ui.mute,
                          ),
                        ),
                        SizedBox(
                          width: 100,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _Ui.eur(total),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: _Ui.ink,
                                fontFeatures: _Ui.numberFeatures,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < items.length; i++)
              _CategoryLegendRow(
                color: colors[i],
                title: items[i].category,
                amount: items[i].amount,
                percent: total <= 0 ? 0 : items[i].amount / total * 100,
              ),
          ],
        ],
      ),
    );
  }
}

class _CategoryLegendRow extends StatelessWidget {
  final Color color;
  final String title;
  final double amount;
  final double percent;

  const _CategoryLegendRow({
    required this.color,
    required this.title,
    required this.amount,
    required this.percent,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _Ui.eur(amount),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _Ui.mute,
              fontFeatures: _Ui.numberFeatures,
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              '${percent.toStringAsFixed(0)}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _Ui.ink,
                fontFeatures: _Ui.numberFeatures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pro: insight
// ---------------------------------------------------------------------------

class _InsightsCard extends StatelessWidget {
  final _StatsData data;
  const _InsightsCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle('Insight'),
          const SizedBox(height: 6),
          _InsightTile(
            icon: Icons.account_balance_wallet_rounded,
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
            text:
                'Puoi spendere ancora ${_Ui.eur(data.dailyAllowance)} al giorno fino a fine mese.',
          ),
          if (data.topCategory != null)
            _InsightTile(
              icon: Icons.pie_chart_rounded,
              bg: const Color(0xFFF1EEFF),
              fg: _Ui.violet,
              text:
                  'La categoria più pesante è "${data.topCategory!.category}" con ${_Ui.eur(data.topCategory!.amount)}.',
            ),
          _InsightTile(
            icon: Icons.calendar_month_rounded,
            bg: const Color(0xFFFFE9E3),
            fg: _Ui.coral,
            text: 'Hai registrato ${data.expenseCount} spese nel mese selezionato.',
          ),
        ],
      ),
    );
  }
}

class _InsightTile extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String text;

  const _InsightTile({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _IconTile(icon: icon, bg: bg, fg: fg, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
                color: Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Versione gratuita: blocco Pro
// ---------------------------------------------------------------------------

class _ProLockedCard extends StatelessWidget {
  final AppState state;
  const _ProLockedCard({required this.state});

  Widget _bar(double f, Color c) {
    return Expanded(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          heightFactor: f,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 130,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                    child: Container(
                      color: _Ui.bg,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _bar(0.5, _Ui.blue),
                          _bar(0.7, _Ui.coral),
                          _bar(0.4, _Ui.blue),
                          _bar(0.85, _Ui.coral),
                          _bar(0.6, _Ui.blue),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF5B63D), Color(0xFFF59E0B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.lock_rounded,
                      color: Color(0xFF5A3A00),
                      size: 26,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Sblocca le statistiche complete',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: _Ui.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Andamento degli ultimi mesi, grafico per categoria e consigli su come spendere meglio.',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: _Ui.mute,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [_Ui.blue, _Ui.navy],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: _Ui.blue.withValues(alpha: 0.40),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProScreen(state: state),
                    ),
                  );
                },
                child: const Center(
                  child: Text(
                    'Scopri Pro',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
