import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/services/budget_math.dart';
import '../../services/salary_cycle.dart';
import 'package:quantoposso/data/models.dart';
import 'package:path_provider/path_provider.dart';
import 'pro_screen.dart';
import '../widgets/planned_section.dart';
import '../widgets/voice_entry.dart';
import '../widgets/guided_tour.dart';



class DashboardScreen extends StatelessWidget {
  final AppState state;
  final void Function(int index)? onNavigate;
  final VoidCallback? onQuickAddExpense;
  final VoidCallback? onQuickAddIncome;

  const DashboardScreen({
    super.key,
    required this.state,
    this.onNavigate,
    this.onQuickAddExpense,
    this.onQuickAddIncome,
  });

  String greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Buongiorno';
    if (hour < 18) return 'Buon pomeriggio';
    return 'Buonasera';
  }

  void _go(int idx) => onNavigate?.call(idx);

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

  final oldPath = state.settings.profileAvatarPath;

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final savedFile = File('${avatarDir.path}/avatar_$timestamp.jpg');

  await File(xfile.path).copy(savedFile.path);

  final updated = state.settings.copyWith(
    profileAvatarPath: savedFile.path,
  );

  await state.saveSettings(updated);
  await state.refresh();

  if (oldPath != null && oldPath.isNotEmpty && oldPath != savedFile.path) {
    final oldFile = File(oldPath);
    if (await oldFile.exists()) {
      await oldFile.delete();
    }
  }
}
  

    List<_WeekRange> _fourWeekRangesFromCycle({
  required DateTime cycleStart,
  required DateTime cycleEnd,
}) {
  final totalDays = SalaryCycleService.daysBetween(cycleStart, cycleEnd) + 1;
  final base = totalDays ~/ 4;
  final rem = totalDays % 4;

  final sizes = List<int>.generate(4, (i) => base + (i < rem ? 1 : 0));

  var cursor = DateTime(cycleStart.year, cycleStart.month, cycleStart.day);
  final out = <_WeekRange>[];

  for (int i = 0; i < 4; i++) {
    final start = cursor;
    final end = SalaryCycleService.addDays(cursor, sizes[i] - 1);

    out.add(
      _WeekRange(
        weekIndex: i,
        start: start,
        end: end,
      ),
    );

    cursor = SalaryCycleService.addDays(end, 1);
  }

  return out;
}

int _currentWeekIndexFromCycle(DateTime now, List<_WeekRange> ranges) {
  final day = DateTime(now.year, now.month, now.day);

  for (final r in ranges) {
    
    if (!day.isBefore(r.start) && !day.isAfter(r.end)) {
      return r.weekIndex;
    }
  }
  return 3;
}

String _rangeLabel(DateTime start, DateTime end) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(start.day)}/${two(start.month)}-${two(end.day)}/${two(end.month)}';
}

  
double _spentForWeekBox({
  required DateTime startInclusive,
  required DateTime endExclusive,
  required int totalWeekBoxes,
}) {
  return state.expenses.fold<double>(0.0, (sum, e) {
    switch (e.impact) {
      case ExpenseImpact.daily:
        final isInside =
            !e.date.isBefore(startInclusive) && e.date.isBefore(endExclusive);
        return isInside ? sum + e.amount : sum;

      case ExpenseImpact.weekly:
        final isInside =
            !e.date.isBefore(startInclusive) && e.date.isBefore(endExclusive);
        return isInside ? sum + (e.amount / 7.0) : sum;

      case ExpenseImpact.cycle:
        return sum + (e.amount / totalWeekBoxes);
    }
  });
}
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
        final budgetNum = NumberFormat('#,##0', 'it_IT');
        final profileName = _capitalizeWords((state.profile?.name ?? '').trim());
        final avatarPath = state.settings.profileAvatarPath;
final hasAvatar = avatarPath != null &&
    avatarPath.isNotEmpty &&
    File(avatarPath).existsSync();
        final now = DateTime.now();

final cycle = SalaryCycleService.estimateCycle(
  today: now,
  paydayDay: state.settings.paydayDay,
  lastSalaryDateIso: state.settings.lastSalaryDateIso,
  useRealSalaryCycle: state.settings.useRealSalaryCycle,
);

String two(int n) => n.toString().padLeft(2, '0');

final periodStartLabel = '${two(cycle.start.day)}/${two(cycle.start.month)}';
final periodEndLabel = '${two(cycle.end.day)}/${two(cycle.end.month)}';

// Il mese finisce il giorno prima dello stipendio: si dice quando riparte.
final nextCycleStart =
    DateTime(cycle.end.year, cycle.end.month, cycle.end.day + 1);
final nextCycleLabel =
    '${two(nextCycleStart.day)}/${two(nextCycleStart.month)}';

final cycleStart = DateTime(
  cycle.start.year,
  cycle.start.month,
  cycle.start.day,
);
final cycleEndExclusive = SalaryCycleService.addDays(cycle.end, 1);

       final incomeTotal = state.incomes
    .where(
      (i) =>
          !i.date.isBefore(cycleStart) &&
          i.date.isBefore(cycleEndExclusive),
    )
    .fold<double>(0.0, (sum, i) => sum + i.amount);

     final spentThisCycle = state.expenses
    .where(
      (e) =>
          !e.date.isBefore(cycleStart) &&
          e.date.isBefore(cycleEndExclusive),
    )
    .fold<double>(0.0, (sum, e) => sum + e.amount);

        final todayStart = DateTime(now.year, now.month, now.day);
        final remainingDaysInCycle =
            SalaryCycleService.daysBetween(todayStart, cycle.end) + 1;
        final cycleRemainingDays = remainingDaysInCycle <= 0 ? 1 : remainingDaysInCycle;

        final spentToday = BudgetMath.spentTodayWeighted(
          state.expenses,
          now,
          cycleRemainingDays,
        );

        final fixedTotal =
            state.fixed.fold<double>(0.0, (sum, f) => sum + f.amount);

        final saving = state.settings.monthlySaving.toDouble();

        final cycleTotalDays = SalaryCycleService.daysBetween(cycle.start, cycle.end) + 1;
        

       final snap = BudgetMath.compute(
  today: now,
  monthlyIncome: incomeTotal,
  fixedExpensesTotal: fixedTotal,
  goalMonthlySaving: saving,
  variableSpentThisMonth: spentThisCycle,
  cycleTotalDays: cycleTotalDays,
  cycleRemainingDays: cycleRemainingDays,
  variableSpentToday: spentToday,
  variableSpentTodayFull: BudgetMath.spentTodayFull(state.expenses, now),
  plannedReserved: state.plannedReservedUntil(cycleEndExclusive),
);

      final daysLeft = remainingDaysInCycle <= 0 ? 1 : remainingDaysInCycle;

        final remainingToday = snap.todayRemaining;

        final variableBudget = snap.monthBudget;
        final monthProgress = variableBudget <= 0
            ? 0.0
            : (spentThisCycle / variableBudget).clamp(0.0, 1.0);

        final noIncome = incomeTotal == 0;
        final isOver = remainingToday < 0;
        final low = !isOver && remainingToday <= 10;

        final List<Color> heroColors = noIncome
            ? const [Color(0xFF0F172A), Color(0xFF334155), Color(0xFF64748B)]
            : isOver
                ? const [Color(0xFF5B0F0F), Color(0xFFB91C1C), Color(0xFFEF4444)]
                : low
                    ? const [Color(0xFF7C2D12), Color(0xFFEA580C), Color(0xFFF59E0B)]
                    : const [Color(0xFF0B1E5B), Color(0xFF12349F), Color(0xFF2F5BFF)];

        final Color heroGlow = noIncome
            ? const Color(0x4D94A3B8)
            : isOver
                ? const Color(0x66FF8A8A)
                : low
                    ? const Color(0x66FFD27A)
                    : const Color(0x886D5BF6);

        final todayTitle = noIncome
            ? 'Inserisci un’entrata'
            : isOver
                ? 'Hai sforato oggi'
                : 'Oggi puoi spendere';

        final double todayAmount = noIncome
            ? 0.0
            : (isOver ? remainingToday.abs() : remainingToday);

        final pillText = noIncome
            ? 'Senza entrate non posso calcolare il budget'
            : isOver
                ? 'Sei oltre il budget di oggi'
                : low
                    ? 'Occhio: oggi sei al limite'
                    : '$daysLeft giorni rimasti al prossimo stipendio';

        final ctaText = (noIncome || isOver) ? 'Aggiungi entrata' : 'Aggiungi spesa';
        final ctaIcon = (noIncome || isOver) ? Icons.south_west : Icons.add;

       final ranges = _fourWeekRangesFromCycle(
  cycleStart: cycle.start,
  cycleEnd: cycle.end,
);

final currentWeek = _currentWeekIndexFromCycle(now, ranges);

final weeklyCards = <_WeekCardData>[];
double carryOver = 0.0;

final dailyBudgetBase =
    cycleTotalDays <= 0 ? 0.0 : (variableBudget / cycleTotalDays);

for (final r in ranges) {
  final start = DateTime(r.start.year, r.start.month, r.start.day);
  final endExclusive =
      SalaryCycleService.addDays(r.end, 1);

final isPast = r.weekIndex < currentWeek;
final isFuture = r.weekIndex > currentWeek;


  final weekDays = SalaryCycleService.daysBetween(r.start, r.end) + 1;
  final baseWeekBudget = dailyBudgetBase * weekDays;

  final spentWeek = _spentForWeekBox(
    startInclusive: start,
    endExclusive: endExclusive,
    totalWeekBoxes: ranges.length,
  );

  final dynamicBudget = baseWeekBudget + carryOver;
  final remainingWeek = dynamicBudget - spentWeek;

  String statusText;
  if (remainingWeek < 0) {
    statusText = 'Sforata';
  } else if (carryOver > 0 && r.weekIndex > 0) {
    statusText = 'Hai recuperato';
  } else if (remainingWeek > dynamicBudget * 0.25) {
    statusText = 'Ottimo margine';
  } else {
    statusText = 'In linea';
  }

  carryOver = remainingWeek;

  weeklyCards.add(
    _WeekCardData(
      label: 'Sett. ${r.weekIndex + 1}',
      rangeText: _rangeLabel(r.start, r.end),
      budget: dynamicBudget,
      spent: spentWeek,
      remaining: remainingWeek,
      carryOver: r.weekIndex == 0 ? 0.0 : (dynamicBudget - baseWeekBudget),
      statusText: statusText,
      isCurrent: r.weekIndex == currentWeek,
      isFuture: isFuture,
      isPast: isPast,
    ),
  );
}
        final recent = <_MoveRow>[];
        for (final e in state.expenses) {
          recent.add(
            _MoveRow(
              date: e.date,
              title: e.category,
              subtitle: e.note.isEmpty ? 'Spesa' : e.note,
              amount: -e.amount,
              icon: Icons.shopping_bag_outlined,
            ),
          );
        }
        for (final i in state.incomes) {
          recent.add(
            _MoveRow(
              date: i.date,
              title: i.category,
              subtitle: i.note.isEmpty ? 'Entrata' : i.note,
              amount: i.amount,
              icon: Icons.payments_outlined,
            ),
          );
        }
        recent.sort((a, b) => b.date.compareTo(a.date));
        final topRecent = recent.take(4).toList();

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: RefreshIndicator(
          onRefresh: () async {
            await state.refresh();
          },
          child: ColoredBox(
            color: _Ui.bg,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _HeroHeader(
                  colors: heroColors,
                  glow: heroGlow,
                  topInset: MediaQuery.of(context).padding.top,
                  greeting: greeting(),
                  profileName: profileName,
                  hasAvatar: hasAvatar,
                  avatarPath: avatarPath,
                  onAvatarTap: _pickAvatar,
                  periodText:
                      'Dal $periodStartLabel al $periodEndLabel · prossimo stipendio il $nextCycleLabel',
                  todayLabel: todayTitle,
                  todayAmount: todayAmount,
                  spentTodayText: euro.format(spentToday),
                  progressValue: monthProgress,
                  progressLabel: variableBudget <= 0
                      ? 'Budget del mese non disponibile'
                      : 'Budget del mese ${budgetNum.format(spentThisCycle)} / ${budgetNum.format(variableBudget)} €',
                  pillText: pillText,
                  ctaText: ctaText,
                  ctaIcon: ctaIcon,
                  state: state,
                  onAdd: () {
                    if (noIncome || isOver) {
                      (onQuickAddIncome ?? () => _go(2)).call();
                    } else {
                      (onQuickAddExpense ?? () => _go(2)).call();
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 30, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeader(
                        title: 'Azioni rapide',
                        actionText: 'Vedi tutti ›',
                        onTap: () => _go(1),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _QuickAction(
                              label: 'Spesa',
                              icon: Icons.shopping_cart_outlined,
                              iconColor: _Ui.coral,
                              iconBg: const Color(0xFFFFE9E3),
                              onTap: () {
                                if (onQuickAddExpense != null) {
                                  onQuickAddExpense!.call();
                                } else {
                                  _go(2);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _QuickAction(
                              label: 'Entrata',
                              icon: Icons.euro,
                              iconColor: _Ui.green,
                              iconBg: const Color(0xFFDDF6E8),
                              onTap: () {
                                if (onQuickAddIncome != null) {
                                  onQuickAddIncome!.call();
                                } else {
                                  _go(2);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _QuickAction(
                              label: state.isProActive ? 'PRO ATTIVO' : 'PRO',
                              icon: Icons.workspace_premium,
                              iconColor: const Color(0xFF6B4300),
                              iconBg: Colors.white.withValues(alpha: 0.55),
                              textColor: const Color(0xFF6B4300),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE48F), Color(0xFFF5B63D)],
                              ),
                              shadowColor: const Color(0xFFF5B63D),
                              onTap: () {
                                if (!state.isProActive) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ProScreen(state: state),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                PlannedSection(
                  state: state,
                  cycleEndExclusive: cycleEndExclusive,
                ),
                const SizedBox(height: 32),
                _WeeklySection(
                  weeklyCards: weeklyCards,
                  euro: euro,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StatsCard(
                        income: euro.format(incomeTotal),
                        spent: euro.format(spentThisCycle),
                        remaining: euro.format(snap.monthRemaining),
                      ),
                      const SizedBox(height: 30),
                      _SectionHeader(
                        title: 'Ultimi movimenti',
                        actionText: 'Vedi tutti ›',
                        onTap: () => _go(1),
                      ),
                      const SizedBox(height: 14),
                      _Card(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 6,
                        ),
                        child: topRecent.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: Text(
                                  'Ancora vuoto. Aggiungi una spesa o un’entrata.',
                                  style: TextStyle(
                                    color: _Ui.mute,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  for (int idx = 0;
                                      idx < topRecent.length;
                                      idx++) ...[
                                    _MovementTile(
                                      row: topRecent[idx],
                                      euro: euro,
                                    ),
                                    if (idx != topRecent.length - 1)
                                      const Divider(
                                        height: 1,
                                        color: _Ui.line,
                                      ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: 20),
                      _OverviewCard(
                        periodLabel: '$periodStartLabel – $periodEndLabel',
                        income: incomeTotal,
                        spent: spentThisCycle,
                        saving: saving,
                        remaining: snap.monthRemaining,
                        euro: euro,
                      ),
                      const SizedBox(height: 28),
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
  }
}

/// Colori e ombre condivisi dalla Home.
/// Prima lettera di ogni parola in maiuscolo ("daniele rossi" -> "Daniele Rossi").
String _capitalizeWords(String input) {
  return input
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

class _Ui {
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const bg = Color(0xFFF4F6FB);
  static const blue = Color(0xFF2F5BFF);
  static const line = Color(0xFFEDF1F8);
  static const green = Color(0xFF16A34A);
  static const greenDark = Color(0xFF15803D);
  static const red = Color(0xFFDC2626);
  static const coral = Color(0xFFF0512F);
  static const amber = Color(0xFFF59E0B);
  static const violet = Color(0xFF6D5BF6);

  static List<BoxShadow> shadow([double alpha = 0.07]) => [
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: alpha),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  static const numberFeatures = [FontFeature.tabularFigures()];
}

/// Icone delle categorie di spesa (stesse della schermata di inserimento).
const Map<String, IconData> _categoryIcons = {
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
};

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;
  final List<BoxShadow>? shadows;

  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 28,
    this.borderColor,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 1.5),
        boxShadow: shadows ?? _Ui.shadow(),
      ),
      child: child,
    );
  }
}

class _HeroHeader extends StatelessWidget {
  final List<Color> colors;
  final Color glow;
  final double topInset;
  final String greeting;
  final String profileName;
  final bool hasAvatar;
  final String? avatarPath;
  final VoidCallback onAvatarTap;
  final String periodText;
  final String todayLabel;
  final double todayAmount;
  final String spentTodayText;
  final double progressValue;
  final String progressLabel;
  final String pillText;
  final String ctaText;
  final IconData ctaIcon;
  final VoidCallback onAdd;
  final AppState state;

  const _HeroHeader({
    required this.colors,
    required this.glow,
    required this.topInset,
    required this.greeting,
    required this.profileName,
    required this.hasAvatar,
    required this.avatarPath,
    required this.onAvatarTap,
    required this.periodText,
    required this.todayLabel,
    required this.todayAmount,
    required this.spentTodayText,
    required this.progressValue,
    required this.progressLabel,
    required this.pillText,
    required this.ctaText,
    required this.ctaIcon,
    required this.onAdd,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final amountText = NumberFormat('#,##0.00', 'it_IT').format(todayAmount);
    final screen = MediaQuery.sizeOf(context);
    // Si adatta al telefono: schermi piccoli un po' piu compatti, Pro Max un po' piu ariosi.
    final scale = (screen.width / 390).clamp(0.85, 1.15).toDouble();
    final compact = screen.height < 720;
    final gapTop = compact ? 14.0 : 26.0;
    final gapMid = compact ? 18.0 : 30.0;
    final initial =
        profileName.isEmpty ? '?' : profileName[0].toUpperCase();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: const Alignment(-0.4, -1),
            end: const Alignment(0.6, 1),
            colors: colors,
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
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [glow, glow.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -90,
              bottom: 60,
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
            Positioned(
              left: -50,
              bottom: 100,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.06),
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
                      Builder(
                        builder: (ctx) => Semantics(
                          button: true,
                          label: 'Menu',
                          child: GestureDetector(
                            onTap: () => Scaffold.of(ctx).openDrawer(),
                            child: Container(
                              key: TourKeys.menu,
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
                                Icons.menu_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Center(
                          child: Text(
                            'Quanto Posso',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Profilo',
                        child: GestureDetector(
                          onTap: onAvatarTap,
                          child: Container(
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.55),
                                width: 1.5,
                              ),
                            ),
                            child: CircleAvatar(
                              backgroundColor: Colors.white,
                              backgroundImage: hasAvatar
                                  ? FileImage(File(avatarPath!))
                                  : null,
                              child: hasAvatar
                                  ? null
                                  : Text(
                                      initial,
                                      style: TextStyle(
                                        color: colors[1],
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: gapTop),
                  if (profileName.isNotEmpty)
                    Text(
                      '$greeting,',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  Text(
                    profileName.isEmpty ? greeting : profileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    key: TourKeys.cycle,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            periodText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: gapMid),
                  Center(
                    child: Text(
                      todayLabel.toUpperCase(),
                      textAlign: TextAlign.center,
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
                      key: TourKeys.amount,
                      fit: BoxFit.scaleDown,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (child, anim) =>
                            ScaleTransition(scale: anim, child: child),
                        child: Row(
                          key: ValueKey(amountText),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              amountText,
                              style: TextStyle(
                                fontSize: 72 * scale,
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
                                  fontSize: 30 * scale,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progressValue),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOut,
                      builder: (context, value, _) {
                        return LinearProgressIndicator(
                          value: value,
                          minHeight: 8,
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF9BEFD3),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Speso oggi $spentTodayText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            progressLabel,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              pillText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          key: TourKeys.cta,
                          height: 58,
                          child: ElevatedButton.icon(
                            onPressed: onAdd,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: colors[1],
                              elevation: 10,
                              shadowColor: Colors.black.withValues(alpha: 0.35),
                              shape: const StadiumBorder(),
                            ),
                            icon: Icon(ctaIcon, size: 22),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ctaText,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      KeyedSubtree(
                        key: TourKeys.mic,
                        child: VoiceMicButton(state: state),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  VoiceTrialCaption(state: state),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionText;
  final VoidCallback? onTap;

  const _SectionHeader({
    required this.title,
    required this.actionText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final action = Text(
      actionText,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: _Ui.blue,
      ),
    );

    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: _Ui.ink,
            ),
          ),
        ),
        if (onTap == null)
          action
        else
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: action,
            ),
          ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final Color textColor;
  final Gradient? gradient;
  final Color shadowColor;
  final VoidCallback onTap;

  const _QuickAction({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.onTap,
    this.textColor = _Ui.ink,
    this.gradient,
    this.shadowColor = const Color(0xFF0F172A),
  });

  @override
  Widget build(BuildContext context) {
    final isGradient = gradient != null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isGradient ? null : Colors.white,
        gradient: gradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withValues(alpha: isGradient ? 0.40 : 0.07),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: SizedBox(
            height: 98,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: textColor,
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

class _StatsCard extends StatelessWidget {
  final String income;
  final String spent;
  final String remaining;

  const _StatsCard({
    required this.income,
    required this.spent,
    required this.remaining,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _StatColumn(
              icon: Icons.calendar_month_rounded,
              color: _Ui.green,
              bg: const Color(0xFFDDF6E8),
              label: 'Entrate',
              value: income,
            ),
          ),
          Expanded(
            child: _StatColumn(
              icon: Icons.trending_down_rounded,
              color: _Ui.coral,
              bg: const Color(0xFFFFE9E3),
              label: 'Speso',
              value: spent,
              divider: true,
            ),
          ),
          Expanded(
            child: _StatColumn(
              icon: Icons.account_balance_wallet_rounded,
              color: _Ui.violet,
              bg: const Color(0xFFECE8FF),
              label: 'Residuo',
              value: remaining,
              divider: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bg;
  final String label;
  final String value;
  final bool divider;

  const _StatColumn({
    required this.icon,
    required this.color,
    required this.bg,
    required this.label,
    required this.value,
    this.divider = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: divider
            ? const Border(left: BorderSide(color: _Ui.line))
            : null,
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
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _Ui.mute,
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 16,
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

class _MovementTile extends StatelessWidget {
  final _MoveRow row;
  final NumberFormat euro;

  const _MovementTile({required this.row, required this.euro});

  @override
  Widget build(BuildContext context) {
    final isIncome = row.amount >= 0;
    final iconColor = isIncome ? _Ui.green : _Ui.coral;
    final iconBg =
        isIncome ? const Color(0xFFDDF6E8) : const Color(0xFFFFE9E3);
    final amountColor = isIncome ? _Ui.greenDark : const Color(0xFFE2452A);
    final sign = isIncome ? '+' : '−';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              isIncome ? row.icon : (_categoryIcons[row.title] ?? row.icon),
              color: iconColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.title,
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
                  '${DateFormat('dd/MM').format(row.date)} · ${row.subtitle}',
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
          const SizedBox(width: 8),
          Text(
            '$sign${euro.format(row.amount.abs())}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: amountColor,
              fontFeatures: _Ui.numberFeatures,
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final String periodLabel;
  final double income;
  final double spent;
  final double saving;
  final double remaining;
  final NumberFormat euro;

  const _OverviewCard({
    required this.periodLabel,
    required this.income,
    required this.spent,
    required this.saving,
    required this.remaining,
    required this.euro,
  });

  @override
  Widget build(BuildContext context) {
    final maxValue = [income, spent, saving, remaining]
        .reduce((a, b) => a > b ? a : b)
        .clamp(1.0, double.infinity);

    return _Card(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Expanded(
                child: Text(
                  'Panoramica del mese',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _Ui.ink,
                  ),
                ),
              ),
              Text(
                periodLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _Ui.mute,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _OverviewBar(
            label: 'Entrate',
            value: euro.format(income),
            fraction: income / maxValue,
            colors: const [Color(0xFF22C55E), Color(0xFF86EFAC)],
          ),
          const SizedBox(height: 16),
          _OverviewBar(
            label: 'Uscite',
            value: euro.format(spent),
            fraction: spent / maxValue,
            colors: const [Color(0xFFF0512F), Color(0xFFFF9A7E)],
          ),
          const SizedBox(height: 16),
          _OverviewBar(
            label: 'Risparmio',
            value: euro.format(saving),
            fraction: saving / maxValue,
            colors: const [Color(0xFF6D5BF6), Color(0xFFB2A8FF)],
          ),
          const SizedBox(height: 16),
          _OverviewBar(
            label: 'Rimanente',
            value: euro.format(remaining),
            fraction: remaining / maxValue,
            colors: const [Color(0xFF2F5BFF), Color(0xFF8FB0FF)],
          ),
        ],
      ),
    );
  }
}

class _OverviewBar extends StatelessWidget {
  final String label;
  final String value;
  final double fraction;
  final List<Color> colors;

  const _OverviewBar({
    required this.label,
    required this.value,
    required this.fraction,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    // Una barra a zero sparisce: se c'e un valore, resta almeno un filo visibile.
    final f = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0);
    final shown = (f > 0 && f < 0.03) ? 0.03 : f;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _Ui.ink,
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _Ui.ink,
                fontFeatures: _Ui.numberFeatures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 10,
            color: _Ui.line,
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: shown),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOut,
              builder: (context, v, _) {
                return FractionallySizedBox(
                  widthFactor: v,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(colors: colors),
                    ),
                    child: const SizedBox(height: 10),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _WeeksTimeline extends StatelessWidget {
  final List<_WeekCardData> weeks;

  const _WeeksTimeline({
    required this.weeks,
  });

  Color _colorForWeek(_WeekCardData w) {
    if (w.remaining < 0) return _Ui.red;
    if (w.remaining <= (w.budget * 0.12)) return _Ui.amber;
    return _Ui.green;
  }

  IconData _iconForWeek(_WeekCardData w) {
    if (w.remaining < 0) return Icons.close_rounded;
    if (w.remaining <= (w.budget * 0.12)) return Icons.priority_high_rounded;
    return Icons.check_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];

    for (int index = 0; index < weeks.length; index++) {
      final w = weeks[index];
      final color = _colorForWeek(w);
      final size = w.isCurrent ? 36.0 : 28.0;

      children.add(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 36,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: w.isCurrent ? color : color.withValues(alpha: 0.14),
                    border: Border.all(
                      color: w.isCurrent
                          ? color.withValues(alpha: 0.28)
                          : color,
                      width: w.isCurrent ? 4 : 2,
                    ),
                  ),
                  child: Icon(
                    _iconForWeek(w),
                    color: w.isCurrent ? Colors.white : color,
                    size: w.isCurrent ? 18 : 15,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'S${index + 1}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: w.isCurrent ? FontWeight.w800 : FontWeight.w600,
                color: w.isCurrent ? _Ui.blue : _Ui.mute,
              ),
            ),
          ],
        ),
      );

      if (index != weeks.length - 1) {
        children.add(
          Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.only(bottom: 20, left: 6, right: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: 0.45),
                    _colorForWeek(weeks[index + 1]).withValues(alpha: 0.25),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _WeekLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _WeekLegendDot({
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _Ui.mute,
          ),
        ),
      ],
    );
  }
}

class _WeeklySection extends StatefulWidget {
  final List<_WeekCardData> weeklyCards;
  final NumberFormat euro;

  const _WeeklySection({
    required this.weeklyCards,
    required this.euro,
  });

  @override
  State<_WeeklySection> createState() => _WeeklySectionState();
}

class _WeeklySectionState extends State<_WeeklySection> {
  late final ScrollController _scrollController;
  int _lastCurrentWeek = -1;

  static const double _cardGap = 12;

  // Larghezza delle card in base allo schermo (si adatta a tutti gli iPhone).
  double get _cardWidth =>
      (MediaQuery.sizeOf(context).width * 0.62).clamp(220.0, 300.0).toDouble();
  double get _futureCardWidth => _cardWidth * 0.82;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _jumpToCurrentWeek(animated: false);
    });
  }

  @override
  void didUpdateWidget(covariant _WeeklySection oldWidget) {
    super.didUpdateWidget(oldWidget);

    final newCurrentWeek = widget.weeklyCards.indexWhere((w) => w.isCurrent);
    if (newCurrentWeek != _lastCurrentWeek) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _jumpToCurrentWeek(animated: true);
      });
    }
  }

  void _jumpToCurrentWeek({required bool animated}) {
    if (!_scrollController.hasClients) return;

    final currentWeek = widget.weeklyCards.indexWhere((w) => w.isCurrent);
    if (currentWeek < 0) return;

    _lastCurrentWeek = currentWeek;

    // Prima della settimana corrente le carte hanno tutte la stessa larghezza.
    final targetOffset = currentWeek * (_cardWidth + _cardGap);
    final max = _scrollController.position.maxScrollExtent;
    final safeOffset = targetOffset.clamp(0.0, max);

    if (animated) {
      _scrollController.animateTo(
        safeOffset,
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(safeOffset);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(
                title: 'Settimane',
                actionText: 'Scorri ›',
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _WeeksTimeline(weeks: widget.weeklyCards),
              ),
              const SizedBox(height: 6),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _WeekLegendDot(color: _Ui.green, label: 'In linea'),
                  SizedBox(width: 16),
                  _WeekLegendDot(color: _Ui.amber, label: 'Al limite'),
                  SizedBox(width: 16),
                  _WeekLegendDot(color: _Ui.red, label: 'Sforata'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 322 *
              MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.25).toDouble(),
          child: ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            itemCount: widget.weeklyCards.length,
            separatorBuilder: (_, __) => const SizedBox(width: _cardGap),
            itemBuilder: (context, index) {
              final card = widget.weeklyCards[index];
              final width = card.isFuture ? _futureCardWidth : _cardWidth;

              final child = AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: card.isCurrent ? 1.0 : 0.94,
                child: SizedBox(
                  width: width,
                  child: _WeekBoxCompact(
                    data: card,
                    euro: widget.euro,
                  ),
                ),
              );

              if (card.isFuture) {
                return Align(alignment: Alignment.topLeft, child: child);
              }
              return child;
            },
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final Color? background;
  final IconData? icon;

  const _Pill({
    required this.text,
    required this.color,
    this.background,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekBoxCompact extends StatelessWidget {
  final _WeekCardData data;
  final NumberFormat euro;

  const _WeekBoxCompact({
    required this.data,
    required this.euro,
  });

  @override
  Widget build(BuildContext context) {
    final number = NumberFormat('#,##0.00', 'it_IT');

    // Settimana futura: solo il budget previsto.
    if (data.isFuture) {
      return _Card(
        radius: 28,
        shadows: const [],
        borderColor: const Color(0xFFE2E8F5),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              data.label,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _Ui.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              data.rangeText,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: _Ui.mute,
              ),
            ),
            const SizedBox(height: 10),
            const _Pill(text: 'Prevista', color: _Ui.blue),
            const SizedBox(height: 10),
            _BigAmount(
              text: number.format(data.budget),
              color: _Ui.blue,
            ),
            const SizedBox(height: 6),
            const Text(
              'Budget previsto',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _Ui.mute,
              ),
            ),
          ],
        ),
      );
    }

    final isOver = data.remaining < 0;
    final isLow = !isOver && data.remaining <= (data.budget * 0.12);
    final isGreat = data.remaining > (data.budget * 0.25);

    final mainColor = isOver
        ? _Ui.red
        : isLow
            ? _Ui.amber
            : _Ui.green;

    final progressValue = data.budget <= 0
        ? 0.0
        : (data.spent / data.budget).clamp(0.0, 1.0);

    final String? hint = isGreat
        ? 'Stai gestendo bene la settimana'
        : isOver
            ? 'La prossima settimana parte più bassa'
            : isLow
                ? 'Margine basso, attenzione'
                : null;

    return _Card(
      radius: 28,
      borderColor: data.isCurrent
          ? _Ui.blue.withValues(alpha: 0.35)
          : const Color(0xFFE8EDF7),
      shadows: data.isCurrent
          ? [
              BoxShadow(
                color: _Ui.blue.withValues(alpha: 0.16),
                blurRadius: 34,
                offset: const Offset(0, 16),
              ),
            ]
          : _Ui.shadow(0.05),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _Ui.ink,
                  ),
                ),
              ),
              if (data.isCurrent)
                const _Pill(
                  text: 'Ora',
                  color: _Ui.blue,
                  background: Color(0xFFE6EDFF),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            data.rangeText,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: _Ui.mute,
            ),
          ),
          const SizedBox(height: 10),
          _Pill(text: data.statusText, color: mainColor),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _BigAmount(
              key: ValueKey(data.remaining.toStringAsFixed(2)),
              text: number.format(data.remaining),
              color: mainColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Speso ${euro.format(data.spent)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Budget ${euro.format(data.budget)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF475569),
            ),
          ),
          if (data.carryOver != 0) ...[
            const SizedBox(height: 8),
            _Pill(
              text: data.carryOver > 0
                  ? 'Trascinati +${euro.format(data.carryOver)}'
                  : 'Trascinati ${euro.format(data.carryOver)}',
              color: data.carryOver > 0 ? _Ui.greenDark : _Ui.red,
              background: const Color(0xFFF1F5F9),
              icon: data.carryOver > 0
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
            ),
          ],
          const Spacer(),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: progressValue),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOut,
              builder: (context, value, _) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 6,
                  backgroundColor: _Ui.line,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isOver
                        ? _Ui.red
                        : isLow
                            ? _Ui.amber
                            : _Ui.blue,
                  ),
                );
              },
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: mainColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BigAmount extends StatelessWidget {
  final String text;
  final Color color;

  const _BigAmount({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
              color: color,
              fontFeatures: _Ui.numberFeatures,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '€',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}


class _MoveRow {
  final DateTime date;
  final String title;
  final String subtitle;
  final double amount;
  final IconData icon;

  _MoveRow({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
  });
}

class _WeekCardData {
  final String label;
  final String rangeText;
  final double budget;
  final double spent;
  final double remaining;
  final double carryOver;
  final String statusText;
  final bool isCurrent;
  final bool isFuture;
  final bool isPast;

  const _WeekCardData({
    required this.label,
    required this.rangeText,
    required this.budget,
    required this.spent,
    required this.remaining,
    required this.carryOver,
    required this.statusText,
    required this.isCurrent,
    required this.isFuture,
    required this.isPast,
  });
}

class _WeekRange {
  final int weekIndex;
  final DateTime start;
  final DateTime end;

  const _WeekRange({
    required this.weekIndex,
    required this.start,
    required this.end,
  });
}