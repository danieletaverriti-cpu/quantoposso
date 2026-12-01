import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';

import '../../services/ai_service.dart';
import '../../services/category_guesser.dart';
import '../../services/import_parser.dart';
import '../../services/import_service.dart';
import 'pro_screen.dart';

const Color _ink = Color(0xFF0F172A);
const Color _mute = Color(0xFF64748B);
const Color _bg = Color(0xFFF4F6FB);
const Color _blue = Color(0xFF2F5BFF);
const Color _line = Color(0xFFEDF1F8);
const Color _green = Color(0xFF16A34A);
const Color _violet = Color(0xFF6D5BF6);
const Color _amber = Color(0xFFB45309);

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

enum _Stage { start, busy, period, preview }

class _Item {
  final ImportLine line;
  final bool isIncome;
  final double amount;
  String category;
  ExpenseImpact impact;
  bool savings;
  bool duplicate;
  bool selected;

  _Item({
    required this.line,
    required this.isIncome,
    required this.amount,
    required this.category,
    required this.impact,
    required this.savings,
    required this.duplicate,
    required this.selected,
  });
}

/// Importa un estratto conto (Excel o CSV): legge le righe, le categorizza
/// e mostra un'anteprima da controllare prima di salvare.
class ImportScreen extends StatefulWidget {
  final AppState state;

  const ImportScreen({super.key, required this.state});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _Stage _stage = _Stage.start;
  String _busyText = '';
  String? _error;
  String _fileName = '';
  ImportTable? _table;
  bool _positiveIsExpense = false;
  List<_Item> _items = [];
  String? _aiNote;
  int? _remainingFree;
  bool _saving = false;

  // Periodo scelto: si importa solo cio' che e' dentro (e solo questo
  // arriva all'AI). Date senza orario, estremi inclusi.
  DateTime? _pStart;
  DateTime? _pEnd;
  int _outside = 0;

  // Risposte dell'AI gia' ottenute, per non richiederle se si cambia il segno.
  final Map<String, ImportAiResult> _aiCache = {};

  final _euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
  final _dfShort = DateFormat('dd/MM/yy');

  DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);
  DateTime _addDays(DateTime x, int n) => DateTime(x.year, x.month, x.day + n);

  DateTime get _curStart => _d(widget.state.currentCycleStart);
  DateTime get _curEnd => _addDays(_d(widget.state.currentCycleEndExclusive), -1);

  DateTime get _prevStart {
    final c = _curStart;
    final pm = DateTime(c.year, c.month - 1, 1);
    final dim = DateTime(c.year, c.month, 0).day;
    return DateTime(pm.year, pm.month, c.day > dim ? dim : c.day);
  }

  DateTime get _prevEnd => _addDays(_curStart, -1);

  bool _inPeriod(DateTime x) {
    final d = _d(x);
    return !d.isBefore(_pStart!) && !d.isAfter(_pEnd!);
  }

  int _countIn(DateTime a, DateTime b) => _table!.lines.where((l) {
        final d = _d(l.date);
        return !d.isBefore(a) && !d.isAfter(b);
      }).length;

  DateTime get _fileMin => _d(_table!.lines
      .map((l) => l.date)
      .reduce((a, b) => a.isBefore(b) ? a : b));

  DateTime get _fileMax => _d(_table!.lines
      .map((l) => l.date)
      .reduce((a, b) => a.isAfter(b) ? a : b));

  @override
  void initState() {
    super.initState();
    _loadRemaining();
  }

  Future<void> _loadRemaining() async {
    if (widget.state.isProActive) return;
    final left = await ImportUsage.instance.remainingFree();
    if (mounted) setState(() => _remainingFree = left);
  }

  // ------------------------------------------------------------------
  // Scelta file e lettura
  // ------------------------------------------------------------------

  Future<void> _pick() async {
    final isPro = widget.state.isProActive;
    if (!isPro) {
      final left = await ImportUsage.instance.remainingFree();
      if (!mounted) return;
      if (left <= 0) {
        await _showLimitDialog();
        return;
      }
    }

    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'csv', 'txt'],
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'Non riesco ad aprire la selezione file.');
      return;
    }

    if (result == null || result.files.single.path == null) return;
    final path = result.files.single.path!;
    final name = result.files.single.name;

    setState(() {
      _stage = _Stage.busy;
      _busyText = 'Sto leggendo il file...';
      _error = null;
    });

    try {
      final bytes = await File(path).readAsBytes();
      final table = ImportParser.parseFile(name, bytes);

      // Subito dopo la lettura si cancella la copia temporanea del file che
      // il selettore ha messo nella cache del telefono.
      try {
        await FilePicker.platform.clearTemporaryFiles();
      } catch (_) {}

      _fileName = name;
      _table = table;
      _positiveIsExpense = !table.hasNegatives && !table.separateColumns;
      _aiCache.clear();
      _items = [];
      _aiNote = null;

      // Periodo di partenza: il ciclo in corso se nel file c'e' qualcosa,
      // altrimenti il ciclo precedente, altrimenti tutto il file.
      if (_countIn(_curStart, _curEnd) > 0) {
        _pStart = _curStart;
        _pEnd = _curEnd;
      } else if (_countIn(_prevStart, _prevEnd) > 0) {
        _pStart = _prevStart;
        _pEnd = _prevEnd;
      } else {
        _pStart = _fileMin;
        _pEnd = _fileMax;
      }

      if (!mounted) return;
      setState(() => _stage = _Stage.period);
    } on ImportException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.start;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.start;
        _error = 'Non sono riuscito a leggere il file. Riprova con un altro file.';
      });
    }
  }

  Future<void> _showLimitDialog() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import gratuiti finiti'),
        content: Text(
          'Hai usato i ${ImportUsage.freeMonthlyLimit} import gratuiti di questo mese. '
          'Con QuantoPosso PRO importi quanti file vuoi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Chiudi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Scopri PRO'),
          ),
        ],
      ),
    );

    if (go == true && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProScreen(state: widget.state)),
      );
    }
  }

  // ------------------------------------------------------------------
  // Classificazione
  // ------------------------------------------------------------------

  bool _isIncomeAmount(double a) => _positiveIsExpense ? a < 0 : a > 0;

  /// Costruisce le voci dalle righe del file e completa con l'AI quelle che
  /// le regole locali non riconoscono.
  Future<void> _prepare() async {
    final table = _table!;
    final history = widget.state.expenses;
    final existingExpenses = widget.state.expenses;
    final existingIncomes = widget.state.incomes;

    bool same(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;

    final items = <_Item>[];
    final needAi = <int>[]; // indici in items

    final inPeriod = table.lines.where((l) => _inPeriod(l.date)).toList();
    _outside = table.lines.length - inPeriod.length;

    for (final line in inPeriod) {
      final income = _isIncomeAmount(line.amount);
      final amount = line.amount.abs();
      final desc = line.description;

      final savings = ImportClassifier.looksSavings(desc);

      var category = income ? ImportClassifier.incomeCategory(desc) : 'Varie';
      var impact = ExpenseImpact.daily;
      var savingsFlag = savings;
      var unknown = false;

      if (!income && !savings) {
        final guess = CategoryGuesser.guess(desc, history);
        if (guess != null) {
          category = guess.category;
          impact = guess.impact;
        } else {
          final cached = _aiCache[ImportRedactor.clean(desc)];
          if (cached != null) {
            category = cached.category;
            impact = cached.impact;
            savingsFlag = cached.isSavings;
          } else {
            unknown = true;
          }
        }
      }

      final duplicate = income
          ? existingIncomes.any(
              (e) => same(e.date, line.date) && (e.amount - amount).abs() < 0.005)
          : existingExpenses.any(
              (e) => same(e.date, line.date) && (e.amount - amount).abs() < 0.005);

      items.add(_Item(
        line: line,
        isIncome: income,
        amount: amount,
        category: category,
        impact: impact,
        savings: savingsFlag,
        duplicate: duplicate,
        selected: !duplicate && !savingsFlag,
      ));

      if (unknown) needAi.add(items.length - 1);
    }

    _items = items;
    _aiNote = null;

    if (needAi.isNotEmpty) {
      await _runAi(needAi);
    }

    if (!mounted) return;
    setState(() => _stage = _Stage.preview);
  }

  Future<bool> _askAiConsent() async {
    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Analisi AI dell\'estratto conto'),
        content: const SingleChildScrollView(
          child: Text(
            'Per i movimenti che non riconosco, Quanto Posso può chiedere a '
            'un\'intelligenza artificiale di proporre la categoria.\n\n'
            'Vengono inviati solo il testo della descrizione, ripulito da IBAN, '
            'numeri di carta, telefoni, email e nomi dopo "a favore di", e '
            'l\'importo. Vanno a un nostro server e ad Anthropic (Claude). '
            'Il file e le date restano sul telefono.\n\n'
            'Puoi cambiare idea in ogni momento da Impostazioni > Privacy.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, usa solo le regole'),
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

  /// Mostra esattamente cosa verrebbe inviato all'AI e chiede conferma.
  Future<bool> _confirmSend(Map<int, String> preview) async {
    final rows = preview.entries.toList();

    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Cosa verrà inviato all\'AI'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Solo queste ${rows.length} righe, già ripulite da IBAN, numeri e nomi. '
                'Il resto del file e le date non escono dal telefono.',
                style: const TextStyle(
                  color: _mute,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (context, i) =>
                      const Divider(height: 1, color: _line),
                  itemBuilder: (context, i) {
                    final it = _items[rows[i].key];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              rows[i].value,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _euro.format(it.amount),
                            style: const TextStyle(
                              color: _mute,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Non inviare'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Invia e classifica'),
          ),
        ],
      ),
    );

    return res ?? false;
  }

  Future<void> _runAi(List<int> indexes) async {
    var consent = await AiService.instance.consentDecision();
    if (!mounted) return;

    if (consent == null) {
      consent = await _askAiConsent();
      await AiService.instance.setConsent(consent);
    }
    if (!mounted) return;

    if (consent != true) {
      _aiNote = '${indexes.length} movimenti non riconosciuti: li ho messi in "Varie". '
          'Puoi cambiarli toccando la categoria.';
      return;
    }

    // Testo ripulito che verrebbe inviato: lo si mostra prima di mandare.
    final preview = <int, String>{};
    for (final idx in indexes) {
      final c = ImportRedactor.clean(_items[idx].line.description);
      if (c.length >= 2) preview[idx] = c;
    }

    if (preview.isEmpty) {
      _aiNote = '${indexes.length} movimenti non riconosciuti: li ho messi in "Varie". '
          'Puoi cambiarli toccando la categoria.';
      return;
    }

    final ok = await _confirmSend(preview);
    if (!mounted) return;

    if (!ok) {
      _aiNote = 'Non ho inviato nulla all\'AI: ${indexes.length} movimenti sono in "Varie". '
          'Puoi cambiarli toccando la categoria.';
      return;
    }

    setState(() {
      _stage = _Stage.busy;
      _busyText = 'Sto classificando ${preview.length} movimenti con l\'AI...';
    });

    var done = 0;
    var failed = false;

    for (var start = 0; start < indexes.length; start += 50) {
      final end = start + 50 < indexes.length ? start + 50 : indexes.length;
      final chunk = indexes.sublist(start, end);

      final batch = <ImportAiItem>[];
      final cleanById = <int, String>{};
      for (final idx in chunk) {
        final clean = preview[idx];
        if (clean == null) continue;
        cleanById[idx] = clean;
        batch.add(ImportAiItem(id: idx, note: clean, amount: _items[idx].amount));
      }
      if (batch.isEmpty) continue;

      final res = await AiService.instance.categorizeBatch(batch);
      if (!mounted) return;

      if (res == null) {
        failed = true;
        break;
      }

      res.forEach((idx, r) {
        if (idx < 0 || idx >= _items.length) return;
        final it = _items[idx];
        it.category = r.category;
        it.impact = r.impact;
        if (r.isSavings) {
          it.savings = true;
          it.selected = false;
        }
        final clean = cleanById[idx];
        if (clean != null) _aiCache[clean] = r;
        done++;
      });
    }

    if (failed) {
      _aiNote = done > 0
          ? 'L\'AI ha classificato $done movimenti, gli altri sono in "Varie" '
              '(server non raggiungibile o limite giornaliero).'
          : 'L\'AI non ha risposto (rete o limite giornaliero): '
              'i movimenti non riconosciuti sono in "Varie".';
    } else {
      _aiNote = 'L\'AI ha classificato $done movimenti. Controlla le categorie.';
    }
  }

  // ------------------------------------------------------------------
  // Salvataggio
  // ------------------------------------------------------------------

  Future<void> _import() async {
    if (_saving) return;
    setState(() => _saving = true);

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final expenses = <Expense>[];
    final incomes = <Income>[];

    for (var i = 0; i < _items.length; i++) {
      final it = _items[i];
      if (!it.selected || it.savings) continue;

      // Si salva solo la descrizione ripulita: IBAN, numeri di carta, nomi
      // dopo "a favore di" ecc. non entrano mai nei dati dell'app.
      final cleaned = ImportRedactor.clean(it.line.description);
      final note = cleaned.isEmpty ? it.category : cleaned;

      if (it.isIncome) {
        incomes.add(Income(
          id: 'i_${stamp}_$i',
          amount: it.amount,
          category: it.category,
          date: it.line.date,
          note: note,
        ));
      } else {
        expenses.add(Expense(
          id: 'e_${stamp}_$i',
          amount: it.amount,
          category: it.category,
          date: it.line.date,
          note: note,
          impact: it.impact,
        ));
      }
    }

    try {
      await widget.state.importMovements(
        newExpenses: expenses,
        newIncomes: incomes,
      );
      if (!widget.state.isProActive) {
        await ImportUsage.instance.registerImport();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Errore durante l\'import. Riprova.')),
      );
      return;
    }

    if (!mounted) return;
    final n = expenses.length + incomes.length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Importati $n movimenti ✅')),
    );
    Navigator.of(context).pop();
  }

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Importa movimenti',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: switch (_stage) {
        _Stage.start => _buildStart(),
        _Stage.busy => _buildBusy(),
        _Stage.period => _buildPeriod(),
        _Stage.preview => _buildPreview(),
      },
    );
  }

  Future<void> _confirmPeriod() async {
    setState(() {
      _stage = _Stage.busy;
      _busyText = 'Sto preparando i movimenti...';
    });
    try {
      await _prepare();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.start;
        _error = 'Non sono riuscito a preparare i movimenti. Riprova.';
      });
    }
  }

  Future<void> _pickCustomPeriod() async {
    final min = _fileMin;
    final max = _fileMax;
    var s = _pStart ?? min;
    var e = _pEnd ?? max;
    if (s.isBefore(min)) s = min;
    if (e.isAfter(max)) e = max;
    if (e.isBefore(s)) e = s;

    final range = await showDateRangePicker(
      context: context,
      firstDate: min,
      lastDate: max,
      initialDateRange: DateTimeRange(start: s, end: e),
      helpText: 'Scegli il periodo da importare',
    );

    if (range != null && mounted) {
      setState(() {
        _pStart = _d(range.start);
        _pEnd = _d(range.end);
      });
    }
  }

  Widget _periodTile({
    required String title,
    required String subtitle,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE6EDFF) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? _blue : _line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? _blue : _mute,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _mute,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$count',
              style: TextStyle(
                color: count > 0 ? _ink : _mute,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriod() {
    final table = _table!;
    final min = _fileMin;
    final max = _fileMax;

    bool same(DateTime a, DateTime b) =>
        _pStart != null &&
        _pEnd != null &&
        _pStart == a &&
        _pEnd == b;

    final isCur = same(_curStart, _curEnd);
    final isPrev = same(_prevStart, _prevEnd);
    final isAll = same(min, max);
    final isCustom = !isCur && !isPrev && !isAll;

    final count = (_pStart == null || _pEnd == null)
        ? 0
        : _countIn(_pStart!, _pEnd!);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              const Text(
                'Quale periodo vuoi importare?',
                style: TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$_fileName contiene ${table.lines.length} movimenti dal '
                '${_dfShort.format(min)} al ${_dfShort.format(max)}. '
                'Quello che sta fuori dal periodo scelto non viene importato '
                'e non viene mai inviato all\'AI.',
                style: const TextStyle(
                  color: _mute,
                  fontSize: 13.5,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              _periodTile(
                title: 'Ciclo in corso',
                subtitle:
                    '${_dfShort.format(_curStart)} – ${_dfShort.format(_curEnd)}',
                count: _countIn(_curStart, _curEnd),
                selected: isCur,
                onTap: () => setState(() {
                  _pStart = _curStart;
                  _pEnd = _curEnd;
                }),
              ),
              _periodTile(
                title: 'Ciclo precedente',
                subtitle:
                    '${_dfShort.format(_prevStart)} – ${_dfShort.format(_prevEnd)}',
                count: _countIn(_prevStart, _prevEnd),
                selected: isPrev,
                onTap: () => setState(() {
                  _pStart = _prevStart;
                  _pEnd = _prevEnd;
                }),
              ),
              _periodTile(
                title: 'Tutto il file',
                subtitle: '${_dfShort.format(min)} – ${_dfShort.format(max)}',
                count: table.lines.length,
                selected: isAll,
                onTap: () => setState(() {
                  _pStart = min;
                  _pEnd = max;
                }),
              ),
              _periodTile(
                title: 'Date a scelta',
                subtitle: isCustom && _pStart != null && _pEnd != null
                    ? '${_dfShort.format(_pStart!)} – ${_dfShort.format(_pEnd!)}'
                    : 'Scegli inizio e fine',
                count: isCustom ? count : 0,
                selected: isCustom,
                onTap: _pickCustomPeriod,
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _line)),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  shape: const StadiumBorder(),
                ),
                onPressed: count == 0 ? null : _confirmPeriod,
                child: Text(
                  count == 0
                      ? 'Nessun movimento in questo periodo'
                      : 'Continua con $count movimenti',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBusy() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 18),
            Text(
              _busyText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bullet(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: _blue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: _ink,
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStart() {
    final isPro = widget.state.isProActive;
    final left = _remainingFree;

    String quota;
    if (isPro) {
      quota = 'Import illimitati con PRO ✓';
    } else if (left == null) {
      quota = '';
    } else {
      quota =
          'Import gratuiti questo mese: $left su ${ImportUsage.freeMonthlyLimit}';
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: _ink.withValues(alpha: 0.06),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Importa dall\'estratto conto',
                style: TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Carica il file Excel o CSV scaricato dalla tua banca: leggo data, '
                'descrizione e importo, assegno le categorie e ti mostro '
                'un\'anteprima da controllare prima di salvare.',
                style: TextStyle(
                  color: _mute,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              _bullet(Icons.phone_iphone_rounded,
                  'Il file viene letto sul tuo telefono e non viene caricato da nessuna parte.'),
              _bullet(Icons.date_range_rounded,
                  'Scegli tu il periodo (ciclo in corso, precedente o date a scelta): quello che sta fuori non viene importato.'),
              _bullet(Icons.auto_awesome_rounded,
                  'Per le voci che non riconosco posso usare l\'AI, solo con il tuo consenso e senza IBAN, numeri o nomi.'),
              _bullet(Icons.savings_outlined,
                  'Gli spostamenti sul salvadanaio o sui risparmi non vengono contati come spese.'),
              _bullet(Icons.fact_check_outlined,
                  'I movimenti già presenti vengono segnalati e non importati due volte.'),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _pick,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text(
                    'Scegli file (.xlsx o .csv)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              if (quota.isNotEmpty) ...[
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    quota,
                    style: const TextStyle(
                      color: _mute,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE9E7),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------- Anteprima ----------------------------

  Future<void> _pickCategory(_Item it) async {
    final list = it.isIncome ? _incomeCategories : _expenseCategories;

    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Categoria',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in list)
                    ChoiceChip(
                      label: Text(c),
                      selected: it.category == c,
                      onSelected: (_) => Navigator.pop(ctx, c),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (picked != null && mounted) setState(() => it.category = picked);
  }

  Widget _itemTile(_Item it) {
    final dateTxt = DateFormat('dd/MM/yy').format(it.line.date);
    final desc = it.line.description.isEmpty ? '(senza descrizione)' : it.line.description;

    final badges = <Widget>[];
    if (it.duplicate) {
      badges.add(_badge('Già presente', _amber, const Color(0xFFFEF3C7)));
    }
    if (it.savings) {
      badges.add(_badge('Risparmio · non è una spesa', _violet, const Color(0xFFEEEBFF)));
    }

    return InkWell(
      onTap: it.savings
          ? null
          : () => setState(() => it.selected = !it.selected),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
        child: Row(
          children: [
            Checkbox(
              value: it.selected,
              onChanged: it.savings
                  ? null
                  : (v) => setState(() => it.selected = v ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        dateTxt,
                        style: const TextStyle(
                          color: _mute,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!it.savings)
                        GestureDetector(
                          onTap: () => _pickCategory(it),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6EDFF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  it.category,
                                  style: const TextStyle(
                                    color: _blue,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Icon(Icons.arrow_drop_down_rounded,
                                    size: 16, color: _blue),
                              ],
                            ),
                          ),
                        ),
                      ...badges,
                    ],
                  ),
                  if (it.savings)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          it.savings = false;
                          it.selected = true;
                        }),
                        child: const Text(
                          'Importa comunque come spesa',
                          style: TextStyle(
                            color: _blue,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${it.isIncome ? '+' : '-'}${_euro.format(it.amount)}',
              style: TextStyle(
                color: it.isIncome ? _green : _ink,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: _ink,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final expenses = _items.where((e) => !e.isIncome && !e.savings).toList()
      ..sort((a, b) => b.line.date.compareTo(a.line.date));
    final incomes = _items.where((e) => e.isIncome && !e.savings).toList()
      ..sort((a, b) => b.line.date.compareTo(a.line.date));
    final savings = _items.where((e) => e.savings).toList()
      ..sort((a, b) => b.line.date.compareTo(a.line.date));

    final selectedExpenses = expenses.where((e) => e.selected).toList();
    final selectedIncomes = incomes.where((e) => e.selected).toList();
    final total = selectedExpenses.fold<double>(0, (s, e) => s + e.amount);
    final count = selectedExpenses.length + selectedIncomes.length;
    final dupCount = _items.where((e) => e.duplicate).length;
    final savingsTotal = savings.fold<double>(0, (s, e) => s + e.amount);

    final cycleStart = widget.state.currentCycleStart;
    final pastCount = [...selectedExpenses, ...selectedIncomes]
        .where((e) => e.line.date.isBefore(cycleStart))
        .length;

    final entries = <Object>[
      if (expenses.isNotEmpty) 'Spese (${expenses.length})',
      ...expenses,
      if (incomes.isNotEmpty) 'Entrate (${incomes.length})',
      ...incomes,
      if (savings.isNotEmpty) 'Spostamenti su risparmi (${savings.length})',
      ...savings,
    ];

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: entries.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _summaryCard(
                    expenseCount: expenses.length,
                    incomeCount: incomes.length,
                    savingsCount: savings.length,
                    savingsTotal: savingsTotal,
                    dupCount: dupCount,
                    total: total,
                    pastCount: pastCount,
                  ),
                );
              }

              final e = entries[index - 1];
              if (e is String) return _sectionHeader(e);

              final it = e as _Item;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: _line)),
                ),
                child: _itemTile(it),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _line)),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  shape: const StadiumBorder(),
                ),
                onPressed: (count == 0 || _saving) ? null : _import,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        count == 0
                            ? 'Nessun movimento selezionato'
                            : 'Importa $count movimenti',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _summaryCard({
    required int expenseCount,
    required int incomeCount,
    required int savingsCount,
    required double savingsTotal,
    required int dupCount,
    required double total,
    required int pastCount,
  }) {
    final table = _table;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _mute,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$expenseCount spese · ${_euro.format(total)} selezionati',
            style: const TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (incomeCount > 0) '$incomeCount entrate',
              if (savingsCount > 0)
                '$savingsCount spostamenti su risparmi (${_euro.format(savingsTotal)}) esclusi',
              if (dupCount > 0) '$dupCount già presenti',
              if (_outside > 0) '$_outside fuori periodo',
              if (table != null && table.skipped > 0)
                '${table.skipped} righe ignorate',
            ].join(' · '),
            style: const TextStyle(
              color: _mute,
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_pStart != null && _pEnd != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Periodo: ${_dfShort.format(_pStart!)} – ${_dfShort.format(_pEnd!)}',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _stage = _Stage.period),
                  child: const Text('Cambia'),
                ),
              ],
            ),
          ],
          if (_aiNote != null) ...[
            const SizedBox(height: 10),
            Text(
              _aiNote!,
              style: const TextStyle(
                color: _violet,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (pastCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              '$pastCount movimenti sono di cicli passati: compaiono in Movimenti '
              'e Statistiche ma non cambiano il budget di oggi.',
              style: const TextStyle(
                color: _mute,
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (table != null && !table.separateColumns) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Gli importi positivi sono spese',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Switch(
                  value: _positiveIsExpense,
                  onChanged: (v) async {
                    setState(() {
                      _positiveIsExpense = v;
                      _stage = _Stage.busy;
                      _busyText = 'Ricalcolo...';
                    });
                    await _prepare();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
