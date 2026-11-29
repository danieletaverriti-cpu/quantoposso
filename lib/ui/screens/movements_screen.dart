import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/category_guesser.dart';
import 'package:quantoposso/services/salary_cycle.dart';
import 'add_movement_screen.dart' as add;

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
  static const line = Color(0xFFEDF1F8);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFEF4444);
  static const gold = Color(0xFFF5B63D);

  static List<BoxShadow> shadow([double alpha = 0.06]) => [
        BoxShadow(
          color: ink.withValues(alpha: alpha),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  static const numberFeatures = [FontFeature.tabularFigures()];
}

enum _MoveTypeFilter { all, expense, income }

enum _PeriodFilter {
  cycle,
  thisMonth,
  lastMonth,
  last7Days,
  last30Days,
  thisYear,
  custom,
}

enum _Sort { recent, amountDesc, amountAsc }

String _periodName(_PeriodFilter p) {
  switch (p) {
    case _PeriodFilter.cycle:
      return 'Ciclo attuale';
    case _PeriodFilter.thisMonth:
      return 'Questo mese';
    case _PeriodFilter.lastMonth:
      return 'Mese scorso';
    case _PeriodFilter.last7Days:
      return 'Ultimi 7 giorni';
    case _PeriodFilter.last30Days:
      return 'Ultimi 30 giorni';
    case _PeriodFilter.thisYear:
      return 'Quest’anno';
    case _PeriodFilter.custom:
      return 'Personalizzato';
  }
}

String _impactLabel(ExpenseImpact i) {
  switch (i) {
    case ExpenseImpact.daily:
      return 'Giornaliera';
    case ExpenseImpact.weekly:
      return 'Settimanale';
    case ExpenseImpact.cycle:
      return 'Straordinaria';
  }
}

final NumberFormat _cents = NumberFormat('#,##0.00', 'it_IT');

/// Importo sempre con due decimali: 1.234,50
String _money(double v) => _cents.format(v);

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// I filtri scelti nel foglio, applicati tutti insieme.
class _Filters {
  final _PeriodFilter period;
  final DateTime? from;
  final DateTime? to;
  final String category;
  final _Sort sort;

  const _Filters({
    required this.period,
    required this.from,
    required this.to,
    required this.category,
    required this.sort,
  });

  _Filters copyWith({
    _PeriodFilter? period,
    DateTime? from,
    DateTime? to,
    String? category,
    _Sort? sort,
    bool clearDates = false,
  }) {
    return _Filters(
      period: period ?? this.period,
      from: clearDates ? null : (from ?? this.from),
      to: clearDates ? null : (to ?? this.to),
      category: category ?? this.category,
      sort: sort ?? this.sort,
    );
  }

  static const initial = _Filters(
    period: _PeriodFilter.cycle,
    from: null,
    to: null,
    category: 'Tutte',
    sort: _Sort.recent,
  );
}

// ---------------------------------------------------------------------------
// Schermata
// ---------------------------------------------------------------------------

class MovementsScreen extends StatefulWidget {
  final AppState state;
  const MovementsScreen({super.key, required this.state});

  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends State<MovementsScreen> {
  _MoveTypeFilter _type = _MoveTypeFilter.all;
  _Filters _f = _Filters.initial;

  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _filtersActive =>
      _f.category != 'Tutte' ||
      _f.period != _PeriodFilter.cycle ||
      _f.sort != _Sort.recent;

  bool get _anythingActive =>
      _filtersActive || _query.isNotEmpty || _type != _MoveTypeFilter.all;

  void _resetAll() {
    setState(() {
      _f = _Filters.initial;
      _type = _MoveTypeFilter.all;
      _query = '';
      _searchCtrl.clear();
    });
  }

  // ----------------------------- dati -----------------------------

  List<_MoveItem> _allItems() {
    final all = <_MoveItem>[];
    for (final e in widget.state.expenses) {
      all.add(_MoveItem.expense(
        id: e.id,
        amount: e.amount,
        category: e.category,
        date: e.date,
        note: e.note,
        impact: e.impact,
      ));
    }
    for (final i in widget.state.incomes) {
      all.add(_MoveItem.income(
        id: i.id,
        amount: i.amount,
        category: i.category,
        date: i.date,
        note: i.note,
      ));
    }
    all.sort((a, b) => b.date.compareTo(a.date));
    return all;
  }

  /// Inizio e fine (esclusa) del periodo scelto.
  (DateTime, DateTime) _range(_Filters f) {
    final now = DateTime.now();
    final today0 = DateTime(now.year, now.month, now.day);

    DateTime firstOfMonth(DateTime d) => DateTime(d.year, d.month, 1);
    DateTime firstOfNextMonth(DateTime d) => (d.month == 12)
        ? DateTime(d.year + 1, 1, 1)
        : DateTime(d.year, d.month + 1, 1);

    switch (f.period) {
      case _PeriodFilter.cycle:
        final st = widget.state.settings;
        final cycle = SalaryCycleService.estimateCycle(
          today: now,
          paydayDay: st.paydayDay,
          lastSalaryDateIso: st.lastSalaryDateIso,
          useRealSalaryCycle: st.useRealSalaryCycle,
        );
        return (
          DateTime(cycle.start.year, cycle.start.month, cycle.start.day),
          SalaryCycleService.addDays(cycle.end, 1),
        );
      case _PeriodFilter.thisMonth:
        return (firstOfMonth(now), firstOfNextMonth(now));
      case _PeriodFilter.lastMonth:
        final last = DateTime(now.year, now.month - 1, 1);
        return (firstOfMonth(last), firstOfNextMonth(last));
      case _PeriodFilter.last7Days:
        return (
          SalaryCycleService.addDays(today0, -6),
          DateTime(now.year, now.month, now.day + 1),
        );
      case _PeriodFilter.last30Days:
        return (
          SalaryCycleService.addDays(today0, -29),
          DateTime(now.year, now.month, now.day + 1),
        );
      case _PeriodFilter.thisYear:
        return (DateTime(now.year, 1, 1), DateTime(now.year + 1, 1, 1));
      case _PeriodFilter.custom:
        final a = f.from ?? firstOfMonth(now);
        final b = f.to ?? now;
        return (
          DateTime(a.year, a.month, a.day),
          SalaryCycleService.addDays(DateTime(b.year, b.month, b.day), 1),
        );
    }
  }

  List<_MoveItem> _apply(
    List<_MoveItem> all,
    _Filters f,
    _MoveTypeFilter type,
    String rawQuery,
  ) {
    final (start, endExclusive) = _range(f);
    final query = CategoryGuesser.normalize(rawQuery);

    final out = all.where((m) {
      if (type == _MoveTypeFilter.expense && m.isIncome) return false;
      if (type == _MoveTypeFilter.income && !m.isIncome) return false;
      if (f.category != 'Tutte' && m.category != f.category) return false;

      if (query.isNotEmpty) {
        final hay = CategoryGuesser.normalize('${m.note} ${m.category}');
        if (!hay.contains(query)) return false;
      }

      if (m.date.isBefore(start)) return false;
      if (!m.date.isBefore(endExclusive)) return false;
      return true;
    }).toList();

    switch (f.sort) {
      case _Sort.recent:
        out.sort((a, b) => b.date.compareTo(a.date));
        break;
      case _Sort.amountDesc:
        out.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case _Sort.amountAsc:
        out.sort((a, b) => a.amount.compareTo(b.amount));
        break;
    }
    return out;
  }

  // ----------------------------- azioni -----------------------------

  Future<void> _openEdit(_MoveItem m) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => add.AddMovementScreen(
          state: widget.state,
          onDone: () {},
          editing: add.EditingMovement(
            isIncome: m.isIncome,
            id: m.id,
            amount: m.amount,
            category: m.category,
            date: m.date,
            note: m.note,
            impact: m.impact,
          ),
        ),
      ),
    );
  }

  Future<void> _deleteWithUndo(_MoveItem m) async {
    final messenger = ScaffoldMessenger.of(context);
    final state = widget.state;

    if (m.isIncome) {
      await state.deleteIncome(m.id);
    } else {
      await state.deleteExpense(m.id);
    }

    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Movimento eliminato ✅'),
        action: SnackBarAction(
          label: 'ANNULLA',
          onPressed: () async {
            if (m.isIncome) {
              await state.addIncome(
                Income(
                  id: m.id,
                  amount: m.amount,
                  category: m.category,
                  date: m.date,
                  note: m.note,
                ),
              );
            } else {
              await state.addExpense(
                Expense(
                  id: m.id,
                  amount: m.amount,
                  category: m.category,
                  date: m.date,
                  note: m.note,
                  impact: m.impact,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _openFilters(List<_MoveItem> all) async {
    final cats = <String>{};
    for (final m in all) {
      cats.add(m.category);
    }
    final catList = cats.toList()..sort();

    final result = await showModalBottomSheet<_Filters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        initial: _f,
        categories: ['Tutte', ...catList],
        countFor: (f) => _apply(all, f, _type, _query).length,
      ),
    );

    if (result != null) setState(() => _f = result);
  }

  // ----------------------------- interfaccia -----------------------------

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final all = _allItems();

        // categorie disponibili in base al tipo scelto
        final cats = <String>{};
        for (final m in all) {
          if (_type == _MoveTypeFilter.expense && m.isIncome) continue;
          if (_type == _MoveTypeFilter.income && !m.isIncome) continue;
          cats.add(m.category);
        }
        final catList = cats.toList()..sort();
        final chipCats = ['Tutte', ...catList];
        if (_f.category != 'Tutte' && !cats.contains(_f.category)) {
          _f = _f.copyWith(category: 'Tutte');
        }

        final filtered = _apply(all, _f, _type, _query);
        final (start, endExclusive) = _range(_f);
        final end = SalaryCycleService.addDays(endExclusive, -1);

        double spent = 0;
        double inc = 0;
        for (final m in filtered) {
          if (m.isIncome) {
            inc += m.amount;
          } else {
            spent += m.amount;
          }
        }

        // Con il ciclo attuale e nessun filtro, il numero in alto e' quello che
        // ti resta davvero: entrate - risparmio - spese fisse - spese
        // (come in Home e in Statistiche). Con altri periodi o filtri resta il
        // saldo semplice: entrate - spese.
        final isBudgetView = _f.period == _PeriodFilter.cycle &&
            _f.category == 'Tutte' &&
            _type == _MoveTypeFilter.all &&
            _query.isEmpty;
        final saving = widget.state.settings.monthlySaving.toDouble();
        final fixedTotal =
            widget.state.fixed.fold<double>(0.0, (sum, f) => sum + f.amount);
        final balance =
            isBudgetView ? inc - saving - fixedTotal - spent : inc - spent;
        final noteParts = <String>[];
        if (saving > 0) noteParts.add('risparmio ${_money(saving)} €');
        if (fixedTotal > 0) noteParts.add('spese fisse ${_money(fixedTotal)} €');
        final heroNote = (isBudgetView && noteParts.isNotEmpty)
            ? 'Dopo ${noteParts.join(' e ')}'
            : null;

        // statistiche
        final today = DateTime.now();
        final today0 = DateTime(today.year, today.month, today.day);
        var lastDay = end.isAfter(today0) ? today0 : end;
        if (lastDay.isBefore(start)) lastDay = start;
        final days = (lastDay.difference(start).inDays + 1).clamp(1, 4000).toInt();
        final avg = spent / days;

        final byCat = <String, double>{};
        for (final m in filtered) {
          if (!m.isIncome) {
            byCat[m.category] = (byCat[m.category] ?? 0) + m.amount;
          }
        }
        String topCat = '—';
        String topShare = 'nessuna spesa';
        if (byCat.isNotEmpty && spent > 0) {
          final top = byCat.entries.reduce((a, b) => a.value >= b.value ? a : b);
          topCat = top.key;
          topShare = '${(top.value / spent * 100).round()}% delle spese';
        }
        final nSpese = filtered.where((m) => !m.isIncome).length;
        final nEntrate = filtered.length - nSpese;

        final dFmt = DateFormat('d MMM', 'it_IT');
        final rangeText = '${dFmt.format(start)} – ${dFmt.format(end)}';
        final periodText = _f.period == _PeriodFilter.cycle
            ? 'Ciclo attuale · $rangeText'
            : '${_periodName(_f.period)} · $rangeText';

        final topInset = MediaQuery.paddingOf(context).top;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: _Ui.bg,
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                _Hero(
                  topInset: topInset,
                  periodText: periodText,
                  title: isBudgetView ? 'RIMANENTE DEL PERIODO' : 'SALDO DEL PERIODO',
                  note: heroNote,
                  balance: balance,
                  income: inc,
                  spent: spent,
                  filterActive: _filtersActive,
                  onFilters: () => _openFilters(all),
                ),
                Transform.translate(
                  offset: const Offset(0, -36),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SearchCard(
                          controller: _searchCtrl,
                          query: _query,
                          type: _type,
                          categories: chipCats,
                          selectedCategory: _f.category,
                          onQuery: (v) => setState(() => _query = v),
                          onClear: () => setState(() {
                            _query = '';
                            _searchCtrl.clear();
                          }),
                          onType: (t) => setState(() => _type = t),
                          onCategory: (c) =>
                              setState(() => _f = _f.copyWith(category: c)),
                        ),
                        if (filtered.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _StatsRow(
                            avg: avg,
                            days: days,
                            count: filtered.length,
                            nSpese: nSpese,
                            nEntrate: nEntrate,
                            topCat: topCat,
                            topShare: topShare,
                          ),
                        ],
                        const SizedBox(height: 4),
                        if (filtered.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: _EmptyState(
                              hasAny: all.isNotEmpty,
                              canReset: _anythingActive,
                              onReset: _resetAll,
                            ),
                          )
                        else
                          ..._buildGroups(filtered),
                        if (filtered.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 18),
                            child: Center(
                              child: Text(
                                'Tocca per modificare · scorri a sinistra per eliminare',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _Ui.faint,
                                ),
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
        );
      },
    );
  }

  List<Widget> _buildGroups(List<_MoveItem> filtered) {
    final widgets = <Widget>[];

    if (_f.sort != _Sort.recent) {
      // ordinati per importo: un solo elenco, senza giorni
      var net = 0.0;
      for (final m in filtered) {
        net += m.isIncome ? m.amount : -m.amount;
      }
      widgets.add(_DayGroup(
        label: _f.sort == _Sort.amountDesc
            ? 'Dal più alto al più basso'
            : 'Dal più basso al più alto',
        net: net,
        items: filtered,
        onTap: _openEdit,
        onDelete: _deleteWithUndo,
        showDate: true,
      ));
      return widgets;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final groups = <String, List<_MoveItem>>{};
    for (final m in filtered) {
      final key = DateFormat('yyyy-MM-dd').format(m.date);
      groups.putIfAbsent(key, () => []).add(m);
    }
    final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));

    String dayLabel(String key) {
      final d = DateTime.parse(key);
      final dd = DateTime(d.year, d.month, d.day);
      if (dd == today) return 'Oggi';
      if (dd == SalaryCycleService.addDays(today, -1)) return 'Ieri';
      return _capitalize(DateFormat('EEEE d MMMM', 'it_IT').format(d));
    }

    for (final key in keys) {
      final items = groups[key]!;
      var net = 0.0;
      for (final m in items) {
        net += m.isIncome ? m.amount : -m.amount;
      }
      widgets.add(_DayGroup(
        label: dayLabel(key),
        net: net,
        items: items,
        onTap: _openEdit,
        onDelete: _deleteWithUndo,
        showDate: false,
      ));
    }
    return widgets;
  }
}

// ---------------------------------------------------------------------------
// Testata
// ---------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  final double topInset;
  final String periodText;
  final String title;
  final String? note;
  final double balance;
  final double income;
  final double spent;
  final bool filterActive;
  final VoidCallback onFilters;

  const _Hero({
    required this.topInset,
    required this.periodText,
    required this.title,
    required this.note,
    required this.balance,
    required this.income,
    required this.spent,
    required this.filterActive,
    required this.onFilters,
  });

  Widget _pill(IconData icon, Color bg, Color fg, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 17, color: fg),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$value €',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: _Ui.numberFeatures,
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

  @override
  Widget build(BuildContext context) {
    final sign = balance >= 0 ? '+' : '−';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 62),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Movimenti',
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
                  GestureDetector(
                    onTap: onFilters,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(Icons.tune_rounded,
                              color: Colors.white, size: 22),
                          if (filterActive)
                            Positioned(
                              right: 9,
                              top: 9,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _Ui.gold,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF1B3FB0),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: onFilters,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.20),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_month_rounded,
                          size: 15, color: Colors.white),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          periodText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down_rounded,
                          size: 18, color: Colors.white),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Center(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$sign ${_money(balance.abs())}',
                        style: const TextStyle(
                          fontSize: 50,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -2,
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
              ),
              if (note != null) ...[
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    note!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  _pill(
                    Icons.arrow_upward_rounded,
                    const Color(0x4034D399),
                    const Color(0xFF6EE7B7),
                    'Entrate',
                    _money(income),
                  ),
                  const SizedBox(width: 10),
                  _pill(
                    Icons.arrow_downward_rounded,
                    const Color(0x47FB9278),
                    const Color(0xFFFDBA9F),
                    'Spese',
                    _money(spent),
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

// ---------------------------------------------------------------------------
// Ricerca, tipo e categorie
// ---------------------------------------------------------------------------

class _SearchCard extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final _MoveTypeFilter type;
  final List<String> categories;
  final String selectedCategory;
  final ValueChanged<String> onQuery;
  final VoidCallback onClear;
  final ValueChanged<_MoveTypeFilter> onType;
  final ValueChanged<String> onCategory;

  const _SearchCard({
    required this.controller,
    required this.query,
    required this.type,
    required this.categories,
    required this.selectedCategory,
    required this.onQuery,
    required this.onClear,
    required this.onType,
    required this.onCategory,
  });

  Widget _seg(String label, _MoveTypeFilter t) {
    final selected = type == t;
    return Expanded(
      child: GestureDetector(
        onTap: () => onType(t),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? _Ui.shadow(0.10) : const [],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
              color: selected ? _Ui.navy : _Ui.mute,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: _Ui.shadow(0.10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            onChanged: onQuery,
            textInputAction: TextInputAction.search,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _Ui.ink,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: _Ui.bg,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              hintText: 'Cerca per nota o categoria',
              hintStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _Ui.faint,
              ),
              prefixIcon:
                  const Icon(Icons.search_rounded, color: _Ui.faint, size: 22),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: _Ui.mute, size: 20),
                      onPressed: onClear,
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: _Ui.bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                _seg('Tutti', _MoveTypeFilter.all),
                _seg('Spese', _MoveTypeFilter.expense),
                _seg('Entrate', _MoveTypeFilter.income),
              ],
            ),
          ),
          if (categories.length > 1) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final c = categories[i];
                  final sel = c == selectedCategory;
                  return GestureDetector(
                    onTap: () => onCategory(c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sel ? _Ui.blue : _Ui.bg,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: sel
                            ? [
                                BoxShadow(
                                  color: _Ui.blue.withValues(alpha: 0.30),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ]
                            : const [],
                      ),
                      child: Text(
                        c,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w700,
                          color: sel ? Colors.white : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Riepilogo
// ---------------------------------------------------------------------------

class _StatsRow extends StatelessWidget {
  final double avg;
  final int days;
  final int count;
  final int nSpese;
  final int nEntrate;
  final String topCat;
  final String topShare;

  const _StatsRow({
    required this.avg,
    required this.days,
    required this.count,
    required this.nSpese,
    required this.nEntrate,
    required this.topCat,
    required this.topShare,
  });

  Widget _tile({
    required Color bg,
    required Color fg,
    required IconData icon,
    required String label,
    required String value,
    required String sub,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: _Ui.shadow(),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _Ui.mute,
              ),
            ),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: _Ui.ink,
                ),
              ),
            ),
            const SizedBox(height: 1),
            Text(
              sub,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _Ui.faint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tile(
            bg: const Color(0xFFFFE9E3),
            fg: const Color(0xFFF0512F),
            icon: Icons.bar_chart_rounded,
            label: 'Media al giorno',
            value: '${_money(avg)} €',
            sub: days == 1 ? 'su 1 giorno' : 'su $days giorni',
          ),
          const SizedBox(width: 10),
          _tile(
            bg: const Color(0xFFE6EDFF),
            fg: _Ui.blue,
            icon: Icons.swap_vert_rounded,
            label: 'Movimenti',
            value: '$count',
            sub: '$nSpese spese · $nEntrate entrate',
          ),
          const SizedBox(width: 10),
          _tile(
            bg: const Color(0xFFDDF6E8),
            fg: _Ui.green,
            icon: Icons.sell_rounded,
            label: 'Categoria top',
            value: topCat,
            sub: topShare,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Giorni e righe
// ---------------------------------------------------------------------------

class _DayGroup extends StatelessWidget {
  final String label;
  final double net;
  final List<_MoveItem> items;
  final ValueChanged<_MoveItem> onTap;
  final ValueChanged<_MoveItem> onDelete;
  final bool showDate;

  const _DayGroup({
    required this.label,
    required this.net,
    required this.items,
    required this.onTap,
    required this.onDelete,
    required this.showDate,
  });

  @override
  Widget build(BuildContext context) {
    final sign = net >= 0 ? '+' : '−';
    final netColor = net > 0 ? _Ui.green : _Ui.mute;

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _Ui.ink,
                    ),
                  ),
                ),
                Text(
                  '$sign ${_money(net.abs())} €',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: netColor,
                    fontFeatures: _Ui.numberFeatures,
                  ),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              boxShadow: _Ui.shadow(),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Material(
                color: Colors.white,
                child: Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      _MovementRow(
                        key: ValueKey(items[i].id),
                        item: items[i],
                        showDate: showDate,
                        onTap: () => onTap(items[i]),
                        onDelete: () => onDelete(items[i]),
                      ),
                      if (i != items.length - 1)
                        const Divider(
                          height: 1,
                          indent: 72,
                          endIndent: 14,
                          color: _Ui.line,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  final _MoveItem item;
  final bool showDate;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _MovementRow({
    super.key,
    required this.item,
    required this.showDate,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final style = _CategoryStyle.from(item.category, isIncome: item.isIncome);
    final note = item.note.trim();
    final title = note.isEmpty ? item.category : note;

    final parts = <String>[];
    if (note.isNotEmpty) parts.add(item.category);
    if (!item.isIncome) parts.add(_impactLabel(item.impact));
    if (showDate) parts.add(DateFormat('d MMM', 'it_IT').format(item.date));
    final subtitle = parts.isEmpty ? 'Entrata' : parts.join(' · ');

    final sign = item.isIncome ? '+' : '−';
    final amountColor = item.isIncome ? _Ui.green : _Ui.ink;

    return Dismissible(
      key: ValueKey('dis_${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        color: _Ui.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text(
              'Elimina',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(style.icon, color: style.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: _Ui.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _Ui.mute,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$sign ${_money(item.amount)} €',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: amountColor,
                      fontFeatures: _Ui.numberFeatures,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('HH:mm').format(item.date),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _Ui.faint,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool hasAny;
  final bool canReset;
  final VoidCallback onReset;

  const _EmptyState({
    required this.hasAny,
    required this.canReset,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: _Ui.shadow(),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFE6EDFF),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              hasAny ? Icons.search_off_rounded : Icons.receipt_long_rounded,
              size: 34,
              color: _Ui.blue,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            hasAny ? 'Nessun movimento trovato' : 'Ancora nessun movimento',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _Ui.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasAny
                ? 'Prova a cambiare periodo o categoria,\noppure azzera i filtri.'
                : 'Quando aggiungerai spese ed entrate\ncompariranno qui.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.4,
              color: _Ui.mute,
            ),
          ),
          if (hasAny && canReset) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onReset,
              style: ElevatedButton.styleFrom(
                backgroundColor: _Ui.blue,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Azzera i filtri',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Foglio dei filtri
// ---------------------------------------------------------------------------

class _FilterSheet extends StatefulWidget {
  final _Filters initial;
  final List<String> categories;
  final int Function(_Filters) countFor;

  const _FilterSheet({
    required this.initial,
    required this.categories,
    required this.countFor,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late _Filters _f = widget.initial;

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(
          t.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: _Ui.mute,
          ),
        ),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _Ui.blue : _Ui.bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _sortSeg(String label, _Sort s) {
    final selected = _f.sort == s;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _f = _f.copyWith(sort: s)),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? _Ui.shadow(0.10) : const [],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                color: selected ? _Ui.navy : _Ui.mute,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate({required bool from}) async {
    final now = DateTime.now();
    final current = from ? _f.from : _f.to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null) return;
    setState(() {
      _f = from ? _f.copyWith(from: picked) : _f.copyWith(to: picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.countFor(_f);
    final maxH = MediaQuery.sizeOf(context).height * 0.92;
    final dFmt = DateFormat('dd/MM/yyyy');

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD5DCEB),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Filtri',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: _Ui.ink,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _f = _Filters.initial),
                      child: const Text(
                        'Azzera',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _Ui.blue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Periodo'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final p in _PeriodFilter.values)
                            _chip(
                              p == _PeriodFilter.custom
                                  ? 'Personalizzato…'
                                  : _periodName(p),
                              _f.period == p,
                              () => setState(() => _f = _f.copyWith(period: p)),
                            ),
                        ],
                      ),
                      if (_f.period == _PeriodFilter.custom) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(from: true),
                                icon: const Icon(Icons.calendar_month_rounded,
                                    size: 18),
                                label: Text(_f.from == null
                                    ? 'Da'
                                    : dFmt.format(_f.from!)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(from: false),
                                icon: const Icon(Icons.calendar_month_rounded,
                                    size: 18),
                                label: Text(
                                    _f.to == null ? 'A' : dFmt.format(_f.to!)),
                              ),
                            ),
                          ],
                        ),
                      ],
                      _label('Categoria'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in widget.categories)
                            _chip(
                              c,
                              _f.category == c,
                              () => setState(
                                  () => _f = _f.copyWith(category: c)),
                            ),
                        ],
                      ),
                      _label('Ordina per'),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _Ui.bg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            _sortSeg('Più recenti', _Sort.recent),
                            _sortSeg('Importo ↓', _Sort.amountDesc),
                            _sortSeg('Importo ↑', _Sort.amountAsc),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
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
                    width: double.infinity,
                    height: 58,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(_f),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        count == 1
                            ? 'Mostra 1 movimento'
                            : 'Mostra $count movimenti',
                        style: const TextStyle(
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
        ),
      ),
    );
  }
}

/* -------------------- MODELS -------------------- */

class _MoveItem {
  final bool isIncome;
  final String id;
  final double amount;
  final String category;
  final DateTime date;
  final String note;
  final ExpenseImpact impact;

  const _MoveItem._({
    required this.isIncome,
    required this.id,
    required this.amount,
    required this.category,
    required this.date,
    required this.note,
    this.impact = ExpenseImpact.daily,
  });

 factory _MoveItem.expense({
  required String id,
  required double amount,
  required String category,
  required DateTime date,
  required String note,
  ExpenseImpact impact = ExpenseImpact.daily,
}) {
  return _MoveItem._(
    isIncome: false,
    id: id,
    amount: amount,
    category: category,
    date: date,
    note: note,
    impact: impact,
  );
}

  factory _MoveItem.income({
    required String id,
    required double amount,
    required String category,
    required DateTime date,
    required String note,
  }) {
    return _MoveItem._(
      isIncome: true,
      id: id,
      amount: amount,
      category: category,
      date: date,
      note: note,
    );
  }
}

class _CategoryStyle {
  final IconData icon;
  final Color color;

  const _CategoryStyle(this.icon, this.color);

  static _CategoryStyle from(String category, {required bool isIncome}) {
    if (isIncome) {
      switch (category) {
        case 'Stipendio':
          return const _CategoryStyle(Icons.badge_outlined, Colors.green);
        case 'Straordinari':
          return const _CategoryStyle(Icons.more_time, Colors.green);
        case 'Bonus':
          return const _CategoryStyle(Icons.card_giftcard, Colors.green);
        case 'Rimborso':
          return const _CategoryStyle(Icons.receipt_long, Colors.green);
        default:
          return const _CategoryStyle(Icons.payments_outlined, Colors.green);
      }
    }

    switch (category) {
      case 'Spesa alimentare':
        return const _CategoryStyle(Icons.shopping_basket_outlined, Colors.orange);
      case 'Casa':
        return const _CategoryStyle(Icons.home_outlined, Colors.indigo);
      case 'Bollette':
        return const _CategoryStyle(Icons.receipt_outlined, Colors.blueGrey);
      case 'Auto':
        return const _CategoryStyle(Icons.directions_car_outlined, Colors.teal);
      case 'Trasporti':
        return const _CategoryStyle(Icons.directions_bus_outlined, Colors.teal);
      case 'Bar':
        return const _CategoryStyle(Icons.local_cafe_outlined, Colors.brown);
      case 'Ristorante':
        return const _CategoryStyle(Icons.restaurant_outlined, Colors.deepOrange);
      case 'Salute':
        return const _CategoryStyle(Icons.health_and_safety_outlined, Colors.redAccent);
      case 'Svago':
        return const _CategoryStyle(Icons.sports_esports_outlined, Colors.purple);
      case 'Viaggi':
        return const _CategoryStyle(Icons.flight_takeoff_outlined, Colors.blue);
      case 'Abbigliamento':
        return const _CategoryStyle(Icons.checkroom_outlined, Colors.pink);
      case 'Sport':
        return const _CategoryStyle(Icons.fitness_center_outlined, Colors.deepPurple);
      case 'Tasse':
        return const _CategoryStyle(Icons.account_balance_outlined, Colors.blueGrey);
      case 'Regali':
        return const _CategoryStyle(Icons.redeem_outlined, Colors.pinkAccent);
      case 'Animali':
        return const _CategoryStyle(Icons.pets_outlined, Colors.brown);
      case 'Cura Personale':
        return const _CategoryStyle(Icons.spa_outlined, Colors.pink);
      case 'Hobby':
        return const _CategoryStyle(Icons.palette_outlined, Colors.amber);
      case 'Farmacia':
        return const _CategoryStyle(Icons.local_pharmacy_outlined, Colors.green);
      case 'Tecnologia':
        return const _CategoryStyle(Icons.devices_outlined, Colors.cyan);
      default:
        return const _CategoryStyle(Icons.category_outlined, Colors.grey);
    }
  }
}
