import 'package:flutter/material.dart';

import '../db.dart';
import '../models.dart';

class ItemEditPage extends StatefulWidget {
  const ItemEditPage({super.key, required this.store, this.item, this.defaultLoc});
  final Store store;
  final Item? item;
  final String? defaultLoc;

  @override
  State<ItemEditPage> createState() => _ItemEditPageState();
}

class _ItemEditPageState extends State<ItemEditPage> {
  final form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> c;
  String? location;
  late String status;

  static const _fields = ['name', 'category', 'brand', 'model', 'serial', 'qty', 'unit', 'spot', 'bought', 'price', 'specs', 'notes'];

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    final m = i?.toMap() ?? {};
    c = {
      for (final f in _fields) f: TextEditingController(text: _fmt(m[f])),
    };
    if (i == null) {
      c['qty']!.text = '1';
      c['unit']!.text = 'шт.';
    }
    location = i?.location ?? widget.defaultLoc;
    if (location != null && !widget.store.locById.containsKey(location)) location = null;
    status = i?.status ?? defaultStatus;
  }

  static String _fmt(Object? v) {
    if (v == null) return '';
    if (v is double) return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return v.toString();
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    final t = {for (final e in c.entries) e.key: e.value.text.trim()};
    final item = Item(
      id: widget.item?.id ?? Store.newId(),
      name: t['name']!,
      category: t['category']!,
      brand: t['brand']!,
      model: t['model']!,
      serial: t['serial']!,
      qty: _num(t['qty']!) ?? 1,
      unit: t['unit']!.isEmpty ? 'шт.' : t['unit']!,
      location: location,
      spot: t['spot']!,
      status: status,
      specs: t['specs']!,
      notes: t['notes']!,
      bought: t['bought']!,
      price: _num(t['price']!),
    );
    await widget.store.saveItem(item);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Видалити річ?'),
        content: Text(widget.item!.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Скасувати')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Видалити')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.deleteItem(widget.item!.id);
    if (mounted) Navigator.pop(context);
  }

  Widget _field(String key, String label, {int lines = 1, TextInputType? kb, String? Function(String?)? v}) =>
      TextFormField(
        controller: c[key],
        maxLines: lines,
        minLines: 1,
        keyboardType: kb,
        validator: v,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final locs = [...s.locs]..sort((a, b) => s.pathOf(a.id).compareTo(s.pathOf(b.id)));
    final cats = s.categories;
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Нова річ' : 'Редагувати'),
        actions: [
          if (widget.item != null) IconButton(tooltip: 'Видалити', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          IconButton(tooltip: 'Зберегти', icon: const Icon(Icons.check), onPressed: _save),
        ],
      ),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _field('name', 'Назва *', v: (x) => (x ?? '').trim().isEmpty ? 'Вкажіть назву' : null),
          gap,
          Autocomplete<String>(
            initialValue: TextEditingValue(text: c['category']!.text),
            optionsBuilder: (v) => cats.where((x) => x.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (x) => c['category']!.text = x,
            fieldViewBuilder: (context, ctl, focus, onSubmit) {
              ctl.addListener(() => c['category']!.text = ctl.text);
              return TextFormField(
                controller: ctl,
                focusNode: focus,
                decoration: const InputDecoration(labelText: 'Категорія', border: OutlineInputBorder()),
              );
            },
          ),
          gap,
          Row(children: [
            Expanded(child: _field('brand', 'Виробник')),
            const SizedBox(width: 12),
            Expanded(child: _field('model', 'Модель')),
          ]),
          gap,
          _field('serial', 'Серійний №'),
          gap,
          Row(children: [
            Expanded(child: _field('qty', 'Кількість', kb: const TextInputType.numberWithOptions(decimal: true))),
            const SizedBox(width: 12),
            Expanded(child: _field('unit', 'Одиниця')),
          ]),
          gap,
          DropdownButtonFormField<String?>(
            value: location,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Локація', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => location = v),
            items: [
              const DropdownMenuItem(value: null, child: Text('не вказано')),
              for (final l in locs)
                DropdownMenuItem(value: l.id, child: Text(s.pathOf(l.id), overflow: TextOverflow.ellipsis)),
            ],
          ),
          gap,
          _field('spot', 'Місце (полиця, ящик)'),
          gap,
          DropdownButtonFormField<String>(
            value: status,
            decoration: const InputDecoration(labelText: 'Статус', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => status = v ?? defaultStatus),
            items: [for (final st in statuses) DropdownMenuItem(value: st, child: Text(st))],
          ),
          gap,
          Row(children: [
            Expanded(child: _field('bought', 'Дата купівлі (РРРР-ММ-ДД)')),
            const SizedBox(width: 12),
            Expanded(child: _field('price', 'Ціна, грн', kb: const TextInputType.numberWithOptions(decimal: true))),
          ]),
          gap,
          _field('specs', 'Характеристики', lines: 4),
          gap,
          _field('notes', 'Примітки', lines: 4),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Зберегти')),
        ]),
      ),
    );
  }
}
