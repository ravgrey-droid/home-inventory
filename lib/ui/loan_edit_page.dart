import 'package:flutter/material.dart';

import '../db.dart';
import '../models.dart';

/// Вибір речі, яку позичаємо. Списані не показуються, речі без вільної кількості — неактивні.
Future<Item?> pickItem(BuildContext context, Store store) =>
    showDialog<Item>(context: context, builder: (_) => _ItemPicker(store: store));

class _ItemPicker extends StatefulWidget {
  const _ItemPicker({required this.store});
  final Store store;

  @override
  State<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends State<_ItemPicker> {
  final q = TextEditingController();

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final words = q.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final list = s.items.where((i) {
      if (i.status == 'списано') return false;
      if (words.isEmpty) return true;
      final h = '${i.haystack} ${s.pathOf(i.location).toLowerCase()}';
      return words.every(h.contains);
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return AlertDialog(
      title: const Text('Що позичаєте?'),
      content: SizedBox(
        width: 520,
        height: 440,
        child: Column(children: [
          TextField(
            controller: q,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Пошук речі', border: OutlineInputBorder(), isDense: true),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Нічого не знайдено.'))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, n) {
                      final i = list[n];
                      final free = i.qty - s.loanedQty(i.id);
                      return ListTile(
                        dense: true,
                        enabled: free > 0,
                        title: Text(i.name),
                        subtitle: Text(
                          i.location == null ? 'локація не вказана' : s.pathOf(i.location),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(free > 0 ? 'вільно ${fmtQty(free)} ${i.unit}' : 'усе позичено'),
                        onTap: () => Navigator.pop(context, i),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Скасувати'))],
    );
  }
}

/// Нове позичання (loan == null) або редагування наявного.
class LoanEditPage extends StatefulWidget {
  const LoanEditPage({super.key, required this.store, required this.item, this.loan});
  final Store store;
  final Item item;
  final Loan? loan;

  @override
  State<LoanEditPage> createState() => _LoanEditPageState();
}

class _LoanEditPageState extends State<LoanEditPage> {
  final form = GlobalKey<FormState>();
  late final TextEditingController qty, notes;
  late String person, given, due, returned;

  @override
  void initState() {
    super.initState();
    final l = widget.loan;
    person = l?.person ?? '';
    qty = TextEditingController(text: fmtQty(l?.qty ?? 1));
    notes = TextEditingController(text: l?.notes ?? '');
    given = l?.given.isNotEmpty == true ? l!.given : todayYmd();
    due = l?.due ?? '';
    returned = l?.returned ?? '';
  }

  @override
  void dispose() {
    qty.dispose();
    notes.dispose();
    super.dispose();
  }

  /// Скільки можна видати (без цього позичання, якщо редагуємо).
  double get free => widget.item.qty - widget.store.loanedQty(widget.item.id, except: widget.loan?.id);

  double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    if (due.isNotEmpty && due.compareTo(given) < 0) {
      _snack('Термін повернення раніше за дату видачі.');
      return;
    }
    if (returned.isNotEmpty && returned.compareTo(given) < 0) {
      _snack('Дата повернення раніше за дату видачі.');
      return;
    }
    final loan = Loan(
      id: widget.loan?.id ?? Store.newId(),
      item: widget.item.id,
      person: person.trim(),
      qty: _num(qty.text)!,
      given: given,
      due: due,
      returned: returned,
      notes: notes.text.trim(),
    );
    await widget.store.saveLoan(loan);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Видалити запис про позичання?'),
        content: const Text('Запис зникне з історії. Якщо річ просто повернули — краще позначити «Повернули».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Скасувати')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Видалити')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.deleteLoan(widget.loan!);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate(String cur, void Function(String) set) async {
    final d = await showDatePicker(
      context: context,
      initialDate: parseYmd(cur) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => set(ymd(d)));
  }

  void _dueIn(int days) {
    final base = parseYmd(given) ?? DateTime.now();
    setState(() => due = ymd(base.add(Duration(days: days))));
  }

  Widget _date(String label, String value, void Function(String) set, {bool clearable = false}) => InkWell(
        onTap: () => _pickDate(value, set),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            suffixIcon: clearable && value.isNotEmpty
                ? IconButton(tooltip: 'Очистити', icon: const Icon(Icons.clear), onPressed: () => setState(() => set('')))
                : const Icon(Icons.calendar_today_outlined),
          ),
          child: Text(value.isEmpty ? 'не вказано' : dmy(value)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final i = widget.item;
    final persons = s.persons;
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.loan == null ? 'Позичити' : 'Позичання'),
        actions: [
          if (widget.loan != null)
            IconButton(tooltip: 'Видалити запис', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          IconButton(tooltip: 'Зберегти', icon: const Icon(Icons.check), onPressed: _save),
        ],
      ),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(i.name),
              subtitle: Text([
                if (i.location != null) s.pathOf(i.location),
                'усього ${i.qtyText}, вільно ${fmtQty(free)}',
              ].join('\n')),
            ),
          ),
          gap,
          Autocomplete<String>(
            initialValue: TextEditingValue(text: person),
            optionsBuilder: (v) => v.text.isEmpty
                ? const Iterable<String>.empty()
                : persons.where((x) => x.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (x) => person = x,
            fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
              controller: ctl,
              focusNode: focus,
              onChanged: (v) => person = v,
              validator: (x) => (x ?? '').trim().isEmpty ? 'Кому позичаєте?' : null,
              decoration: const InputDecoration(labelText: 'Кому *', border: OutlineInputBorder()),
            ),
          ),
          gap,
          TextFormField(
            controller: qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (x) {
              final q = _num(x ?? '');
              if (q == null || q <= 0) return 'Вкажіть кількість';
              if (returned.isEmpty && q > free + 1e-9) return 'Вільно лише ${fmtQty(free)} ${i.unit}';
              return null;
            },
            decoration: InputDecoration(labelText: 'Кількість', suffixText: i.unit, border: const OutlineInputBorder()),
          ),
          gap,
          Row(children: [
            Expanded(child: _date('Видано', given, (v) => given = v.isEmpty ? todayYmd() : v)),
            const SizedBox(width: 12),
            Expanded(child: _date('Повернути до', due, (v) => due = v, clearable: true)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            ActionChip(label: const Text('+1 тиждень'), onPressed: () => _dueIn(7)),
            ActionChip(label: const Text('+2 тижні'), onPressed: () => _dueIn(14)),
            ActionChip(label: const Text('+1 місяць'), onPressed: () => _dueIn(30)),
            ActionChip(label: const Text('без терміну'), onPressed: () => setState(() => due = '')),
          ]),
          gap,
          TextFormField(
            controller: notes,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Примітки', border: OutlineInputBorder()),
          ),
          if (widget.loan != null) ...[
            gap,
            _date('Повернули', returned, (v) => returned = v, clearable: true),
            if (returned.isEmpty) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => returned = todayYmd()),
                icon: const Icon(Icons.assignment_return_outlined),
                label: const Text('Повернули сьогодні'),
              ),
            ],
          ],
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Зберегти')),
        ]),
      ),
    );
  }
}
