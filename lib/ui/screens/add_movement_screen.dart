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

  @override
  Widget build(BuildContext context) {
    // categorie estese
    final selectedMode = (_forcedMode ?? _mode);
final isExpense = selectedMode == 0;

final Color activeColor = isExpense ? const Color(0xFFEF4444) : const Color(0xFF16A34A); // rosso / verde
    final expenseCategories = <String>[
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

    final incomeCategories = <String>[
      'Stipendio',
      'Straordinari',
      'Bonus',
      'Rimborso',
      'Altro',
    ];

    
    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');

    final now = DateTime.now();
    final monthIncome = widget.state.incomes
        .where((i) => i.date.year == now.year && i.date.month == now.month)
        .fold<double>(0, (s, i) => s + i.amount);

    final monthSpent = widget.state.expenses
        .where((e) => e.date.year == now.year && e.date.month == now.month)
        .fold<double>(0, (s, e) => s + e.amount);

    Widget kv(String k, String v) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
    }

    final canChangeMode = widget.editing == null && _forcedMode == null;
return Scaffold(
  body: SafeArea(child: Stack(
  children: [
    const BlueHeaderBackground(),
    ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(12),
      children: [
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(isExpense ? Icons.remove_circle_outline : Icons.add_circle_outline),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.editing == null ? 'Aggiungi movimento' : 'Modifica movimento',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Riepilogo mese',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                kv('Entrate registrate', euro.format(monthIncome)),
                kv('Spese registrate', euro.format(monthSpent)),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: 

SegmentedButton<int>(
  style: ButtonStyle(
    // colore quando SELEZIONATO
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return activeColor.withValues(alpha: 0.18);
      }
      return Colors.transparent;
    }),
    // bordo
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return BorderSide(color: activeColor.withValues(alpha: 0.55));
      }
      return BorderSide(color: Colors.black.withValues(alpha: 0.12));
    }),
    // testo + icona
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return activeColor;
      return Colors.black.withValues(alpha: 0.70);
    }),
  ),
  segments: const [
    ButtonSegment(value: 0, icon: Icon(Icons.remove), label: Text('Spesa')),
    ButtonSegment(value: 1, icon: Icon(Icons.add), label: Text('Entrata')),
  ],
  selected: {selectedMode},
  onSelectionChanged: canChangeMode ? (s) => setState(() => _mode = s.first) : null,
),
          ),
        ),

        const SizedBox(height: 12),

        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: isExpense ? 'Importo spesa' : 'Importo entrata',
                    prefixText: '€ ',
                  ),
                ),

                const SizedBox(height: 12),

                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'cat_${isExpense}_${isExpense ? _expenseCategory : _incomeCategory}',
                  ),
                  initialValue: isExpense ? _expenseCategory : _incomeCategory,
                  items: (isExpense ? expenseCategories : incomeCategories)
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    setState(() {
                      if (isExpense) {
                        _categoryTouched = true;
                        _expenseCategory = v ?? 'Varie';
                      } else {
                        _incomeCategory = v ?? 'Stipendio';
                      }
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Categoria',
                    helperText: !isExpense
                        ? null
                        : _aiBusy
                            ? 'Sto cercando la categoria con l\'AI...'
                            : (_autoGuessed && !_categoryTouched)
                                ? (_autoFromAi
                                    ? 'Scelta con l\'AI dalla nota: puoi cambiarla'
                                    : 'Scelta automatica dalla nota: puoi cambiarla')
                                : null,
                  ),
                ),
if (isExpense) ...[
  const SizedBox(height: 12),
  DropdownButtonFormField<ExpenseImpact>(
    key: ValueKey('impact_$_expenseImpact'),
    initialValue: _expenseImpact,
    items: const [
      DropdownMenuItem(
        value: ExpenseImpact.daily,
        child: Text('Giornaliera'),
      ),
      DropdownMenuItem(
        value: ExpenseImpact.weekly,
        child: Text('Settimanale'),
      ),
      DropdownMenuItem(
        value: ExpenseImpact.cycle,
        child: Text('Straordinaria (tutto il ciclo)'),
      ),
    ],
    onChanged: (v) {
      if (v == null) return;
      setState(() {
        _impactTouched = true;
        _expenseImpact = v;
      });
    },
    decoration: const InputDecoration(
      labelText: 'Come deve pesare sul budget?',
    ),
  ),
],
                const SizedBox(height: 12),

                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Data'),
                  subtitle: Text(DateFormat('dd/MM/yyyy').format(_date)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: _pickDate,
                ),

                const SizedBox(height: 12),

                TextField(
                  controller: _noteCtrl,
                  onChanged: _onNoteChanged,
                  decoration: const InputDecoration(labelText: 'Nota (opzionale)'),
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: DecoratedBox(
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(999),
    gradient: const LinearGradient(
      colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
    ),
  ),
  child: ElevatedButton.icon(
    onPressed: _save,
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
    ),
    icon: const Icon(Icons.save, color: Colors.white),
    label: Text(
      widget.editing == null ? 'Salva' : 'Salva modifiche',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
      ),
    ),
  ),
)
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    ],
  ),
),
);
  }
}