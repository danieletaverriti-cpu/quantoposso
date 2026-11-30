import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/state.dart';
import '../../data/models.dart';

const Color _ink = Color(0xFF0F172A);
const Color _mute = Color(0xFF64748B);
const Color _line = Color(0xFFEDF1F8);
const Color _violet = Color(0xFF6D5BF6);
const Color _violetTint = Color(0xFFEEEBFF);
const Color _red = Color(0xFFDC2626);
const Color _green = Color(0xFF16A34A);

/// Icona della categoria per le uscite programmate.
IconData plannedIcon(String category) {
  switch (category) {
    case 'Salute':
    case 'Farmacia':
      return Icons.favorite_rounded;
    case 'Cura Personale':
      return Icons.spa_rounded;
    case 'Auto':
      return Icons.directions_car_rounded;
    case 'Bollette':
      return Icons.receipt_long_rounded;
    case 'Ristorante':
      return Icons.restaurant_rounded;
    case 'Regali':
      return Icons.card_giftcard_rounded;
    case 'Viaggi':
      return Icons.flight_rounded;
    case 'Abbigliamento':
      return Icons.checkroom_rounded;
    case 'Tasse':
      return Icons.account_balance_rounded;
    case 'Casa':
      return Icons.home_rounded;
    default:
      return Icons.event_rounded;
  }
}

int _daysFromToday(DateTime d, DateTime today) {
  final a = DateTime.utc(d.year, d.month, d.day);
  final b = DateTime.utc(today.year, today.month, today.day);
  return a.difference(b).inDays;
}

String plannedDateLabel(DateTime d, DateTime today) {
  final diff = _daysFromToday(d, today);
  if (diff == 0) return 'Oggi';
  if (diff == 1) return 'Domani';
  if (diff < 0) {
    return 'Scaduta · ${DateFormat('d MMM', 'it_IT').format(d)}';
  }
  final s = DateFormat('EEE d MMM', 'it_IT').format(d);
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Sezione "Prossime uscite" della Home: le spese gia' previste, che il
/// budget ha riservato da subito.
class PlannedSection extends StatelessWidget {
  final AppState state;
  final DateTime cycleEndExclusive;
  final String title;
  final EdgeInsetsGeometry padding;
  final int maxItems;

  const PlannedSection({
    super.key,
    required this.state,
    required this.cycleEndExclusive,
    this.title = 'Prossime uscite',
    this.padding = const EdgeInsets.fromLTRB(20, 30, 20, 0),
    this.maxItems = 4,
  });

  @override
  Widget build(BuildContext context) {
    final items = [...state.planned]..sort((a, b) => a.date.compareTo(b.date));
    if (items.isEmpty) return const SizedBox.shrink();

    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
    final today = DateTime.now();
    final reserved = state.plannedReservedUntil(cycleEndExclusive);
    final shown = items.take(maxItems).toList();
    final more = items.length - shown.length;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (reserved > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _violetTint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${euro.format(reserved)} già prenotati',
                    style: const TextStyle(
                      color: _violet,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.07),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              children: [
                for (int i = 0; i < shown.length; i++) ...[
                  _PlannedRow(
                    item: shown[i],
                    euro: euro,
                    today: today,
                    cycleEndExclusive: cycleEndExclusive,
                    onTap: () => _openSheet(context, shown[i]),
                  ),
                  if (i != shown.length - 1)
                    const Divider(height: 1, color: _line, indent: 14),
                ],
              ],
            ),
          ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 6),
              child: Text(
                '+ altre $more uscite programmate',
                style: const TextStyle(
                  color: _mute,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openEdit(BuildContext context, PlannedExpense p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PlannedEditSheet(state: state, item: p),
    );
  }

  void _openSheet(BuildContext context, PlannedExpense p) {
    final messenger = ScaffoldMessenger.of(context);
    final euro = NumberFormat.currency(locale: 'it_IT', symbol: '€');
    final today = DateTime.now();
    final inCycle = p.date.isBefore(cycleEndExclusive);
    final due = _daysFromToday(p.date, today) <= 0;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${euro.format(p.amount)} · ${plannedDateLabel(p.date, today)} · ${p.category}',
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  inCycle
                      ? 'Questi soldi sono già tolti dal tuo budget.'
                      : 'Cade dopo il ciclo in corso: entrerà nel budget dal nuovo stipendio.',
                  style: const TextStyle(
                    color: _violet,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: due ? _green : _violet,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await state.confirmPlanned(p);
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Spesa registrata ✅'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text(
                      'L\'ho pagata',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _openEdit(context, p);
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Modifica'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          shape: const StadiumBorder(),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await state.deletePlanned(p.id);
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Uscita eliminata'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Elimina'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlannedRow extends StatelessWidget {
  final PlannedExpense item;
  final NumberFormat euro;
  final DateTime today;
  final DateTime cycleEndExclusive;
  final VoidCallback onTap;

  const _PlannedRow({
    required this.item,
    required this.euro,
    required this.today,
    required this.cycleEndExclusive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final due = _daysFromToday(item.date, today) <= 0;
    final inCycle = item.date.isBefore(cycleEndExclusive);

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: due ? const Color(0xFFFEE9E7) : _violetTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                plannedIcon(item.category),
                color: due ? _red : _violet,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    due
                        ? '${plannedDateLabel(item.date, today)} · da confermare'
                        : (inCycle
                            ? plannedDateLabel(item.date, today)
                            : '${plannedDateLabel(item.date, today)} · dopo il ciclo'),
                    style: TextStyle(
                      color: due ? _red : _mute,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              euro.format(item.amount),
              style: const TextStyle(
                color: _ink,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const List<String> _editCategories = [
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

/// Modifica nome, importo, data e categoria di una uscita programmata.
class _PlannedEditSheet extends StatefulWidget {
  final AppState state;
  final PlannedExpense item;

  const _PlannedEditSheet({required this.state, required this.item});

  @override
  State<_PlannedEditSheet> createState() => _PlannedEditSheetState();
}

class _PlannedEditSheetState extends State<_PlannedEditSheet> {
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late DateTime _date;
  late String _category;

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    _title = TextEditingController(text: it.title);
    _amount = TextEditingController(
      text: it.amount.toStringAsFixed(it.amount == it.amount.roundToDouble() ? 0 : 2),
    );
    _date = it.date;
    _category = it.category;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first,
      lastDate: DateTime(today.year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final amount = double.tryParse(
      _amount.text.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.'),
    );
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inserisci un importo valido')),
      );
      return;
    }
    final title = _title.text.trim();

    await widget.state.addPlanned(
      widget.item.copyWith(
        title: title.isEmpty ? _category : title,
        amount: amount,
        date: DateTime(_date.year, _date.month, _date.day),
        category: _category,
      ),
    );

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(22, 14, 22, 18 + bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Modifica uscita',
                style: TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Importo (€)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  alignment: Alignment.centerLeft,
                ),
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_month_rounded),
                label: Text(DateFormat('dd/MM/yyyy').format(_date)),
              ),
              const SizedBox(height: 14),
              const Text(
                'Categoria',
                style: TextStyle(
                  color: _mute,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in _editCategories)
                    ChoiceChip(
                      label: Text(c),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _violet,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _save,
                  child: const Text(
                    'Salva modifiche',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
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
