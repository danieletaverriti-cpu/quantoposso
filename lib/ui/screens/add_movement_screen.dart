import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:ui';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import '../../services/ai_service.dart';
import '../../services/category_guesser.dart';
import '../widgets/qp_design.dart';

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
// Il ciclo reale si aggiorna da solo: vedi AppState._syncSalaryCycle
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

  static const Color _fieldFill = Color(0xFFF1F5F9);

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

  Widget _infoTile({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Material(
      color: _fieldFill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.black.withValues(alpha: 0.55),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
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

  Widget _impactPill({
    required ExpenseImpact impact,
    required String label,
    required Color accent,
  }) {
    final selected = _expenseImpact == impact;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() {
            _impactTouched = true;
            _expenseImpact = impact;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? accent.withValues(alpha: 0.12) : _fieldFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? accent : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? accent : Colors.black54,
                ),
              ),
            ),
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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? accent : Colors.white.withValues(alpha: 0.85),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? accent : Colors.white.withValues(alpha: 0.85),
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
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              blurRadius: 16,
              offset: const Offset(0, 8),
              color: Colors.black.withValues(alpha: 0.07),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.black.withValues(alpha: 0.55),
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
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
    final selectedMode = (_forcedMode ?? _mode);
    final isExpense = selectedMode == 0;
    final editing = widget.editing != null;
    final canChangeMode = !editing && _forcedMode == null;

    final accent =
        isExpense ? const Color(0xFFEF4444) : const Color(0xFF16A34A);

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
        aiStatus = 'Scrivi a cosa si riferisce: categoria e peso si compilano da soli';
      }
    }

    String impactCaption() {
      switch (_expenseImpact) {
        case ExpenseImpact.daily:
          return 'Pesa sul budget di oggi';
        case ExpenseImpact.weekly:
          return 'Distribuita sui giorni della settimana';
        case ExpenseImpact.cycle:
          return 'Distribuita su tutto il ciclo (spesa straordinaria)';
      }
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            const BlueHeaderBackground(),
            ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 14),

                // Spesa / Entrata
                if (canChangeMode)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      children: [
                        _modeSegment(
                          label: 'Spesa',
                          icon: Icons.arrow_downward,
                          selected: isExpense,
                          accent: const Color(0xFFEF4444),
                          onTap: () => setState(() => _mode = 0),
                        ),
                        _modeSegment(
                          label: 'Entrata',
                          icon: Icons.arrow_upward,
                          selected: !isExpense,
                          accent: const Color(0xFF16A34A),
                          onTap: () => setState(() => _mode = 1),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 22),

                // Importo in primo piano
                Center(
                  child: Text(
                    isExpense ? 'Quanto hai speso?' : 'Quanto hai incassato?',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextField(
                  controller: _amountCtrl,
                  autofocus: !editing,
                  textAlign: TextAlign.center,
                  textInputAction: TextInputAction.next,
                  cursorColor: Colors.white,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 56,
                    fontWeight: FontWeight.w900,
                  ),
                  decoration: InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    hintText: '0',
                    hintStyle: TextStyle(
                      color: Colors.white.withValues(alpha: 0.4),
                      fontSize: 56,
                      fontWeight: FontWeight.w900,
                    ),
                    prefixText: '€ ',
                    prefixStyle: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                GlassCard(
                  radius: 26,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Nota
                        TextField(
                          controller: _noteCtrl,
                          onChanged: _onNoteChanged,
                          textInputAction: TextInputAction.done,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: _fieldFill,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: accent, width: 1.5),
                            ),
                            prefixIcon: const Icon(Icons.edit_note),
                            labelText:
                                isExpense ? 'A cosa si riferisce?' : 'Nota (opzionale)',
                            hintText: isExpense
                                ? 'es. caffè, benzina, regalo per la nonna'
                                : null,
                            suffixIcon: _aiBusy
                                ? const Padding(
                                    padding: EdgeInsets.all(14),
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
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome,
                                size: 14,
                                color: accent.withValues(alpha: 0.9),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  aiStatus,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.black.withValues(alpha: 0.6),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 16),

                        // Categoria
                        _infoTile(
                          icon: _iconFor(category),
                          color: accent,
                          label: 'Categoria',
                          value: category,
                          trailing: const Icon(Icons.keyboard_arrow_down),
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
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _impactPill(
                                impact: ExpenseImpact.daily,
                                label: 'Giornaliera',
                                accent: accent,
                              ),
                              _impactPill(
                                impact: ExpenseImpact.weekly,
                                label: 'Settimanale',
                                accent: accent,
                              ),
                              _impactPill(
                                impact: ExpenseImpact.cycle,
                                label: 'Straordinaria',
                                accent: accent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              impactCaption(),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // Data
                        _infoTile(
                          icon: Icons.calendar_today,
                          color: const Color(0xFF2563EB),
                          label: 'Data',
                          value: DateFormat('dd/MM/yyyy').format(_date),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _pickDate,
                        ),

                        const SizedBox(height: 20),

                        // Salva
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                                color: const Color(0xFF1D4ED8)
                                    .withValues(alpha: 0.35),
                              ),
                            ],
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _save,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                              ),
                              icon: const Icon(Icons.check, color: Colors.white),
                              label: Text(
                                editing
                                    ? 'Salva modifiche'
                                    : (isExpense
                                        ? 'Salva spesa'
                                        : 'Salva entrata'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    _statTile(
                      icon: Icons.south_west,
                      color: const Color(0xFF16A34A),
                      label: 'Entrate del mese',
                      value: euro.format(monthIncome),
                    ),
                    const SizedBox(width: 12),
                    _statTile(
                      icon: Icons.north_east,
                      color: const Color(0xFFEF4444),
                      label: 'Spese del mese',
                      value: euro.format(monthSpent),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
