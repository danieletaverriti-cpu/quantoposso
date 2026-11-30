import 'dart:async';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import '../../services/ai_service.dart';
import '../../services/category_guesser.dart';
import '../widgets/voice_entry.dart';

/// Usato solo per la modalità modifica (edit da lista movimenti)
class EditingMovement {
  final bool isIncome;
  final String id;
  final double amount;
  final String category;
  final DateTime date;
  final String note;
  final ExpenseImpact impact;

  const EditingMovement({
    required this.isIncome,
    required this.id,
    required this.amount,
    required this.category,
    required this.date,
    required this.note,
    this.impact = ExpenseImpact.daily,
  });
}

class AddMovementScreen extends StatefulWidget {
  final AppState state;
  final VoidCallback onDone;

  /// Se presente → schermata in modalità modifica
  final EditingMovement? editing;

  /// ✅ 0 = Spesa, 1 = Entrata (solo quando NON stai modificando)
  final int? initialMode;

  /// ✅ Se valorizzato, forza SEMPRE la modalità e blocca lo switch UI.
  /// Utile quando arrivi da notifica (es: forceMode: 0 per aprire "Aggiungi Spesa").
  final int? forceMode;

  const AddMovementScreen({
    super.key,
    required this.state,
    required this.onDone,
    this.editing,
    this.initialMode,
    this.forceMode,
  });

  @override
  State<AddMovementScreen> createState() => _AddMovementScreenState();
}

class _AddMovementScreenState extends State<AddMovementScreen> {
  int _mode = 0; // 0 = Spesa, 1 = Entrata

  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();

  String _expenseCategory = 'Varie';
  String _incomeCategory = 'Stipendio';
  ExpenseImpact _expenseImpact = ExpenseImpact.daily;

  // Scelta automatica da nota: non si sovrascrive cio' che l'utente ha
  // scelto a mano.
  bool _categoryTouched = false;
  bool _impactTouched = false;
  bool _autoGuessed = false;
  bool _autoFromAi = false;
  bool _aiBusy = false;
  Timer? _aiTimer;

  int? get _forcedMode => widget.forceMode?.clamp(0, 1);

  void _applyInitialMode() {
    // Priorità:
    // 1) editing → decide lui
    // 2) forceMode → blocca
    // 3) initialMode → default
    final ed = widget.editing;
    if (ed != null) {
      _mode = ed.isIncome ? 1 : 0;
      return;
    }

    if (_forcedMode != null) {
      _mode = _forcedMode!;
      return;
    }

    if (widget.initialMode != null) {
      _mode = widget.initialMode!.clamp(0, 1);
      return;
    }

    _mode = 0;
  }

  @override
  void initState() {
    super.initState();

    _applyInitialMode();

    // ✅ se stai modificando, carica i valori
    final ed = widget.editing;
    if (ed != null) {
      _amountCtrl.text = ed.amount.toStringAsFixed(
        ed.amount == ed.amount.roundToDouble() ? 0 : 2,
      );
      _noteCtrl.text = ed.note;
      _date = ed.date;

      if (ed.isIncome) {
  _incomeCategory = ed.category;
} else {
  _expenseCategory = ed.category;
  _expenseImpact = ed.impact;
}
    }
  }

  @override
  void didUpdateWidget(covariant AddMovementScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Se cambia forceMode (o si entra/esce da editing) teniamo la UI coerente
    final oldForced = oldWidget.forceMode?.clamp(0, 1);
    final newForced = widget.forceMode?.clamp(0, 1);

    if (oldWidget.editing != widget.editing || oldForced != newForced) {
      setState(() {
        _applyInitialMode();
      });
    }
  }

  @override
  void dispose() {
    _aiTimer?.cancel();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double? _parseAmount(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll('€', '')
        .replaceAll(' ', '')
        .replaceAll(',', '.');
    return double.tryParse(cleaned);
  }

  /// Data dopo oggi: la spesa si programma invece di registrarla.
  bool get _isFutureDate {
    final n = DateTime.now();
    return DateTime(_date.year, _date.month, _date.day)
        .isAfter(DateTime(n.year, n.month, n.day));
  }

  Widget _plannedBox() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _amountCtrl,
      builder: (context, value, child) {
        final amount = _parseAmount(_amountCtrl.text) ?? 0;
        final st = widget.state;
        final d = DateTime(_date.year, _date.month, _date.day);
        final inCycle = d.isBefore(st.currentCycleEndExclusive);
        final days = st.budget.remainingDaysInMonth;
        final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');

        String text;
        if (!inCycle) {
          text = 'Cade dopo il ciclo in corso: entrerà nel budget dal nuovo '
              'stipendio.';
        } else if (amount <= 0 || days <= 0) {
          text = 'Sarà riservata dal budget da subito, così ogni giorno sai '
              'già quanto puoi spendere davvero.';
        } else {
          text = 'Riservata dal budget da subito: circa '
              '${euro.format(amount / days)} al giorno in meno fino a fine '
              'ciclo.';
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEEEBFF),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.event_available_rounded,
                color: Color(0xFF6D5BF6),
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(DateTime.now().year - 2),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// Mentre si scrive la nota propone categoria e peso sul budget.
  /// Prima le regole locali; se non bastano e il Pro e attivo, si chiede all'AI.
  void _onNoteChanged(String text) {
    if (widget.editing != null) return; // in modifica non si cambia nulla
    if ((_forcedMode ?? _mode) != 0) return; // solo per le spese

    _aiTimer?.cancel();
    if (_aiBusy) setState(() => _aiBusy = false);

    final guess = CategoryGuesser.guess(text, widget.state.expenses);
    if (guess != null) {
      _applyGuess(guess, fromAi: false);
      return;
    }

    _scheduleAi(text);
  }

  void _applyGuess(CategoryGuess guess, {required bool fromAi}) {
    setState(() {
      var applied = false;

      if (!_categoryTouched) {
        _expenseCategory = guess.category;
        applied = true;
      }
      if (!_impactTouched) {
        _expenseImpact = guess.impact;
        applied = true;
      }

      _autoGuessed = applied;
      _autoFromAi = applied && fromAi;
      _aiBusy = false;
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
            'Quando la nota non viene riconosciuta, Quanto Posso puo chiedere '
            'a un\'intelligenza artificiale di proporre categoria e peso della '
            'spesa.\n\n'
            'Verranno inviati il testo della nota e l\'importo, senza nome ne '
            'altri tuoi dati, a un nostro server e ad Anthropic (Claude). '
            'Non scrivere nelle note informazioni che non vuoi condividere, '
            'come dati sulla salute.\n\n'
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

  /// Chiede all'AI dopo una pausa di scrittura. Se non c'e rete o il server
  /// non risponde non succede nulla: restano categoria e peso attuali.
  void _scheduleAi(String text) {
    if (!widget.state.isProActive) return;
    if (_categoryTouched && _impactTouched) return;
    if (CategoryGuesser.normalize(text).length < 4) return;

    _aiTimer = Timer(const Duration(milliseconds: 900), () async {
      if (!mounted) return;

      // Primo utilizzo: serve il consenso esplicito dell'utente.
      var consent = await AiService.instance.consentDecision();
      if (!mounted) return;
      if (consent == null) {
        consent = await _askAiConsent();
        await AiService.instance.setConsent(consent);
      }
      if (!mounted) return;
      if (consent != true) return;
      if (_noteCtrl.text != text) return;

      setState(() => _aiBusy = true);

      final guess = await AiService.instance.categorize(
        text,
        amount: _parseAmount(_amountCtrl.text),
      );

      if (!mounted) return;
      // Nel frattempo la nota e cambiata: risposta vecchia, si ignora.
      if (_noteCtrl.text != text) return;

      if (guess == null) {
        setState(() => _aiBusy = false);
        return;
      }
      _applyGuess(guess, fromAi: true);
    });
  }

  void _resetForm() {
  _amountCtrl.clear();
  _noteCtrl.clear();
  _date = DateTime.now();
  _expenseImpact = ExpenseImpact.daily;
  _categoryTouched = false;
  _impactTouched = false;
  _autoGuessed = false;
  _autoFromAi = false;
  _aiBusy = false;
  _aiTimer?.cancel();
  setState(() {});
}

  Future<void> _save() async {
    final amount = _parseAmount(_amountCtrl.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inserisci un importo valido')),
      );
      return;
    }

    final ed = widget.editing;

    // Spesa con data futura: si programma, il budget la riserva da subito.
    if (ed == null && (_forcedMode ?? _mode) == 0 && _isFutureDate) {
      final note = _noteCtrl.text.trim();
      await widget.state.addPlanned(
        PlannedExpense(
          id: 'p_${DateTime.now().millisecondsSinceEpoch}',
          title: note.isEmpty ? _expenseCategory : note,
          amount: amount,
          date: DateTime(_date.year, _date.month, _date.day),
          category: _expenseCategory,
        ),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uscita programmata ✅')),
      );
      _resetForm();
      widget.onDone();
      return;
    }

    // Se stiamo modificando: elimina prima il vecchio
    if (ed != null) {
      if (ed.isIncome) {
        await widget.state.deleteIncome(ed.id);
      } else {
        await widget.state.deleteExpense(ed.id);
      }
    }

    // sicurezza: se forceMode è attivo, salva coerente a forceMode
    final effectiveMode = _forcedMode ?? _mode;

    final id = ed?.id ??
        (effectiveMode == 0
            ? 'e_${DateTime.now().millisecondsSinceEpoch}'
            : 'i_${DateTime.now().millisecondsSinceEpoch}');

    if (effectiveMode == 0) {
      final e = Expense(
        id: id,
        amount: amount,
        category: _expenseCategory,
        date: _date,
        note: _noteCtrl.text.trim(),
        impact: _expenseImpact,
      );
      await widget.state.addExpense(e);
    } else {
      final i = Income(
  id: id,
  amount: amount,
  category: _incomeCategory,
  date: _date,
  note: _noteCtrl.text.trim(),
);
await widget.state.addIncome(i);
// Il mese reale si aggiorna da solo: vedi AppState._syncSalaryCycle
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ed == null
              ? (effectiveMode == 0 ? 'Spesa salvata ✅' : 'Entrata salvata ✅')
              : 'Modifica salvata ✅',
        ),
      ),
    );

    if (ed == null) {
      _resetForm();
      widget.onDone();
    } else {
      Navigator.of(context).pop();
    }
  }

  static const List<String> _expenseCategories = [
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

  static const List<String> _incomeCategories = [
    'Stipendio',
    'Straordinari',
    'Bonus',
    'Rimborso',
    'Altro',
  ];

  static const Map<String, IconData> _categoryIcons = {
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
    'Rimborso': Icons.replay,
    'Altro': Icons.more_horiz,
  };

  IconData _iconFor(String category) =>
      _categoryIcons[category] ?? Icons.category;

  Future<void> _pickCategory({
    required bool isExpense,
    required Color accent,
  }) async {
    final cats = isExpense ? _expenseCategories : _incomeCategories;
    final current = isExpense ? _expenseCategory : _incomeCategory;

    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scegli la categoria',
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in cats)
                    ChoiceChip(
                      showCheckmark: false,
                      avatar: Icon(
                        _iconFor(c),
                        size: 18,
                        color: c == current ? accent : Colors.black54,
                      ),
                      label: Text(c),
                      selected: c == current,
                      selectedColor: accent.withValues(alpha: 0.14),
                      onSelected: (_) => Navigator.pop(ctx, c),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (res == null || !mounted) return;
    setState(() {
      if (isExpense) {
        _categoryTouched = true;
        _expenseCategory = res;
      } else {
        _incomeCategory = res;
      }
    });
  }

  // ---------- Grafica "premium" (stessa linea della Home) ----------

  static const Color _ink = Color(0xFF0F172A);
  static const Color _mute = Color(0xFF64748B);
  static const Color _pageBg = Color(0xFFF4F6FB);
  static const Color _blue = Color(0xFF2F5BFF);
  static const Color _coral = Color(0xFFF0512F);
  static const Color _green = Color(0xFF16A34A);

  Widget _infoTile({
    required IconData icon,
    required Color color,
    required Color tint,
    required String label,
    required String value,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Material(
      color: _pageBg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _mute,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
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

  Widget _impactTile({
    required ExpenseImpact impact,
    required IconData icon,
    required String title,
    required String sub,
    required Color accent,
  }) {
    final selected = _expenseImpact == impact;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _impactTouched = true;
          _expenseImpact = impact;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.08) : _pageBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accent : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.14),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : const [],
          ),
          child: Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: 0.16)
                      : const Color(0xFFE7ECF6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: selected ? accent : _mute,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? accent : _ink,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  sub,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _mute,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeSegment({
    required String label,
    required IconData icon,
    required bool selected,
    required Color accent,
    required VoidCallback? onTap,
  }) {
    final inactive = Colors.white.withValues(alpha: 0.85);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 46,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: const Color(0xFF050E3C).withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? accent : inactive),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                  color: selected ? accent : inactive,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statTile({
    required IconData icon,
    required Color color,
    required Color tint,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              blurRadius: 24,
              offset: const Offset(0, 10),
              color: _ink.withValues(alpha: 0.06),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _mute,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink,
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

  double _measureText(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  /// Importo grande, sempre dentro il blocco blu, con il simbolo € accanto.
  Widget _amountField({required bool editing}) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 76,
      fontWeight: FontWeight.w800,
      letterSpacing: -3,
      height: 1.05,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _amountCtrl,
      builder: (context, value, _) {
        final shown = value.text.isEmpty ? '0,00' : value.text;
        final width = _measureText(shown, style) + 16;

        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: width,
                  child: TextField(
                    controller: _amountCtrl,
                    autofocus: !editing,
                    textAlign: TextAlign.center,
                    textInputAction: TextInputAction.next,
                    cursorColor: Colors.white,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: style,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      hintText: '0,00',
                      hintStyle: style.copyWith(
                        color: Colors.white.withValues(alpha: 0.40),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '€',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.85),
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

  void _goBack() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.editing != null) {
      Navigator.of(context).pop();
    } else {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedMode = (_forcedMode ?? _mode);
    final isExpense = selectedMode == 0;
    final editing = widget.editing != null;
    final canChangeMode = !editing && _forcedMode == null;

    final accent = isExpense ? _coral : _green;
    final saveColors = isExpense
        ? const [Color(0xFF2F5BFF), Color(0xFF12349F)]
        : const [Color(0xFF22C55E), Color(0xFF15803D)];

    final category = isExpense ? _expenseCategory : _incomeCategory;
    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
    final now = DateTime.now();
    final monthIncome = widget.state.incomes
        .where((i) => i.date.year == now.year && i.date.month == now.month)
        .fold<double>(0, (s, i) => s + i.amount);
    final monthSpent = widget.state.expenses
        .where((e) => e.date.year == now.year && e.date.month == now.month)
        .fold<double>(0, (s, e) => s + e.amount);

    final title = editing
        ? (isExpense ? 'Modifica spesa' : 'Modifica entrata')
        : (isExpense ? 'Nuova spesa' : 'Nuova entrata');

    final isToday = _date.year == now.year &&
        _date.month == now.month &&
        _date.day == now.day;
    final dateChip = isToday ? 'Oggi' : DateFormat('dd/MM').format(_date);
    final planning = isExpense && !editing && _isFutureDate;

    // Riga di stato sotto la nota (solo spese nuove).
    String? aiStatus;
    if (isExpense && !editing) {
      if (_aiBusy) {
        aiStatus = 'Sto cercando la categoria con l\'AI...';
      } else if (_autoGuessed && !_categoryTouched) {
        aiStatus = _autoFromAi
            ? 'Scelta con l\'AI dalla nota: puoi cambiarla'
            : 'Scelta automatica dalla nota: puoi cambiarla';
      } else {
        aiStatus = 'Scrivilo qui: categoria e peso si compilano da soli';
      }
    }

    String impactCaption() {
      switch (_expenseImpact) {
        case ExpenseImpact.daily:
          return 'Pesa sul budget di oggi';
        case ExpenseImpact.weekly:
          return 'Distribuita sui giorni della settimana';
        case ExpenseImpact.cycle:
          return 'Distribuita su tutto il mese (spesa straordinaria)';
      }
    }

    final topInset = MediaQuery.paddingOf(context).top;
    final compact = MediaQuery.sizeOf(context).height < 720;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _pageBg,
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.zero,
          children: [
            // ---------- Blocco blu: titolo, Spesa/Entrata, importo ----------
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(40)),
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
                            colors: [Color(0x886D5BF6), Color(0x006D5BF6)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: -90,
                      bottom: 10,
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
                      padding: EdgeInsets.fromLTRB(
                        20,
                        topInset + 12,
                        20,
                        compact ? 52 : 64,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Semantics(
                                button: true,
                                label: 'Indietro',
                                child: GestureDetector(
                                  onTap: _goBack,
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.22),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.chevron_left_rounded,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _pickDate,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.18),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.calendar_month_rounded,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        dateChip,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Spesa / Entrata
                          if (canChangeMode) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                              ),
                              child: Row(
                                children: [
                                  _modeSegment(
                                    label: 'Spesa',
                                    icon: Icons.arrow_downward_rounded,
                                    selected: isExpense,
                                    accent: const Color(0xFFE2452A),
                                    onTap: () => setState(() => _mode = 0),
                                  ),
                                  _modeSegment(
                                    label: 'Entrata',
                                    icon: Icons.arrow_upward_rounded,
                                    selected: !isExpense,
                                    accent: const Color(0xFF15803D),
                                    onTap: () => setState(() => _mode = 1),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          SizedBox(height: compact ? 16 : 26),
                          Center(
                            child: Text(
                              (isExpense
                                      ? 'Quanto hai speso?'
                                      : 'Quanto hai incassato?')
                                  .toUpperCase(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.6,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _amountField(editing: editing),
                          const SizedBox(height: 8),
                          Center(
                            child: Container(
                              width: 140,
                              height: 3,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ---------- Scheda bianca che sale sul blu + riepilogo ----------
            Transform.translate(
              offset: const Offset(0, -36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: [
                          BoxShadow(
                            color: _ink.withValues(alpha: 0.10),
                            blurRadius: 40,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.editing == null) ...[
                            VoiceMicCard(state: widget.state),
                            const SizedBox(height: 14),
                          ],
                          // Nota
                          TextField(
                            controller: _noteCtrl,
                            onChanged: _onNoteChanged,
                            textInputAction: TextInputAction.done,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: _pageBg,
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 20),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: const BorderSide(
                                  color: Color(0xFFD9E2FF),
                                  width: 1.5,
                                ),
                              ),
                              hintText: isExpense
                                  ? 'A cosa si riferisce?'
                                  : 'Nota (opzionale)',
                              hintStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF94A3B8),
                              ),
                              prefixIcon: Padding(
                                padding:
                                    const EdgeInsets.only(left: 12, right: 10),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE6EDFF),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.edit_note_rounded,
                                    color: _blue,
                                    size: 22,
                                  ),
                                ),
                              ),
                              prefixIconConstraints:
                                  const BoxConstraints(minWidth: 60),
                              suffixIcon: _aiBusy
                                  ? const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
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

                          const SizedBox(height: 14),

                          // Categoria
                          _infoTile(
                            icon: _iconFor(category),
                            color: accent,
                            tint: accent.withValues(alpha: 0.12),
                            label: 'Categoria',
                            value: category,
                            trailing: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: _mute,
                            ),
                            onTap: () => _pickCategory(
                              isExpense: isExpense,
                              accent: accent,
                            ),
                          ),

                          if (isExpense) ...[
                            const SizedBox(height: 16),
                            const Text(
                              'Come deve pesare sul budget?',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _impactTile(
                                  impact: ExpenseImpact.daily,
                                  icon: Icons.wb_sunny_outlined,
                                  title: 'Giornaliera',
                                  sub: 'Oggi',
                                  accent: accent,
                                ),
                                const SizedBox(width: 10),
                                _impactTile(
                                  impact: ExpenseImpact.weekly,
                                  icon: Icons.date_range_rounded,
                                  title: 'Settimanale',
                                  sub: 'Questa settimana',
                                  accent: accent,
                                ),
                                const SizedBox(width: 10),
                                _impactTile(
                                  impact: ExpenseImpact.cycle,
                                  icon: Icons.show_chart_rounded,
                                  title: 'Straordinaria',
                                  sub: 'Tutto il mese',
                                  accent: accent,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Text(
                                impactCaption(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _mute,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 14),

                          // Data
                          _infoTile(
                            icon: Icons.calendar_month_rounded,
                            color: _blue,
                            tint: const Color(0xFFE6EDFF),
                            label: 'Data',
                            value: DateFormat('dd/MM/yyyy').format(_date),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: _mute,
                            ),
                            onTap: _pickDate,
                          ),

                          if (isExpense && !editing && !planning)
                            const Padding(
                              padding: EdgeInsets.only(top: 8, left: 6),
                              child: Text(
                                'Hai già una spesa prevista? Scegli una data futura e la programmi.',
                                style: TextStyle(
                                  color: _mute,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                          if (planning) ...[
                            const SizedBox(height: 14),
                            _plannedBox(),
                          ],

                          const SizedBox(height: 18),

                          // Salva
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: saveColors,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  blurRadius: 30,
                                  offset: const Offset(0, 16),
                                  color: saveColors.first
                                      .withValues(alpha: 0.40),
                                ),
                              ],
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              height: 60,
                              child: ElevatedButton.icon(
                                onPressed: _save,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  elevation: 0,
                                  shape: const StadiumBorder(),
                                ),
                                icon: Icon(
                                  planning
                                      ? Icons.event_available_rounded
                                      : Icons.check_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                label: Text(
                                  editing
                                      ? 'Salva modifiche'
                                      : (isExpense
                                          ? (planning
                                              ? 'Programma spesa'
                                              : 'Salva spesa')
                                          : 'Salva entrata'),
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

                    const SizedBox(height: 16),

                    Row(
                      children: [
                        _statTile(
                          icon: Icons.south_west_rounded,
                          color: _green,
                          tint: const Color(0xFFDDF6E8),
                          label: 'Entrate del mese',
                          value: euro.format(monthIncome),
                        ),
                        const SizedBox(width: 12),
                        _statTile(
                          icon: Icons.north_east_rounded,
                          color: _coral,
                          tint: const Color(0xFFFFE9E3),
                          label: 'Spese del mese',
                          value: euro.format(monthSpent),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
