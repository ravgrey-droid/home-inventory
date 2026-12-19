import 'package:flutter/material.dart';

import '../db.dart';
import '../models.dart';
import 'item_edit_page.dart';

const _noLoc = '-';

class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key, required this.store, required this.onImport});
  final Store store;
  final VoidCallback onImport;

  @override
  State<ItemsPage> createState() => ItemsPageState();
}

class ItemsPageState extends State<ItemsPage> {
  final q = TextEditingController();
  String? loc; // null = усі, '-' = без локації
  String? status;

  void filterLocation(String id) => setState(() => loc = id);

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  List<Item> _filtered() {
    final s = widget.store;
    final words = q.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final inLoc = loc != null && loc != _noLoc ? descendants(loc!, s.locs) : null;
    final out = s.items.where((i) {
      if (loc == _noLoc && i.location != null) return false;
      if (inLoc != null && !inLoc.contains(i.location)) return false;
      if (status != null && i.status != status) return false;
      if (words.isNotEmpty) {
        final who = (s.openByItem[i.id] ?? const <Loan>[]).map((l) => l.person).join(' ');
        final h = '${i.haystack} ${s.pathOf(i.location)} $who'.toLowerCase();
        if (!words.every(h.contains)) return false;
      }
      return true;
    }).toList();
    out.sort((a, b) {
      final c = (a.category.isEmpty ? 'яяя' : a.category).compareTo(b.category.isEmpty ? 'яяя' : b.category);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
    return out;
  }

  Future<void> _open(Item? item) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => ItemEditPage(store: widget.store, item: item, defaultLoc: loc == _noLoc ? null : loc)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final rows = _filtered();
    final locIds = s.locs.map((l) => l.id).toSet();
    if (loc != null && loc != _noLoc && !locIds.contains(loc)) loc = null;
    final sortedLocs = [...s.locs]..sort((a, b) => s.pathOf(a.id).compareTo(s.pathOf(b.id)));

    final today = todayYmd();
    final children = <Widget>[];
    String? cur;
    for (final i in rows) {
      if (i.category != cur || children.isEmpty) {
        cur = i.category;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(cur.isEmpty ? 'Без категорії' : cur,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
        ));
      }
      final sub = [
        [i.brand, i.model].where((x) => x.isNotEmpty).join(' '),
        i.location == null ? 'локація не вказана' : s.pathOf(i.location),
        if (i.spot.isNotEmpty) i.spot,
      ].where((x) => x.isNotEmpty).join(' · ');
      final open = s.openByItem[i.id] ?? const <Loan>[];
      final loaned = open.fold<double>(0, (a, l) => a + l.qty);
      final isLate = open.any((l) => l.overdue(today));
      final who = open.map((l) => l.person).toSet().join(', ');
      children.add(ListTile(
        title: Text(i.name),
        subtitle: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(i.qtyText),
          if (i.status != defaultStatus && !(i.status == 'позичено' && open.isNotEmpty))
            Text(i.status, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.tertiary)),
          if (open.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                loaned >= i.qty ? 'позичено: $who' : 'позичено ${fmtQty(loaned)}: $who',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: isLate ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.tertiary,
                ),
              ),
            ),
        ]),
        onTap: () => _open(i),
      ));
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null),
        icon: const Icon(Icons.add),
        label: const Text('Додати'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Пошук: назва, модель, серійний №…',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: q.text.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(q.clear)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: loc,
                onChanged: (v) => setState(() => loc = v),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Усі локації')),
                  const DropdownMenuItem(value: _noLoc, child: Text('Без локації')),
                  for (final l in sortedLocs)
                    DropdownMenuItem(value: l.id, child: Text(s.pathOf(l.id), overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: status,
                onChanged: (v) => setState(() => status = v),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Усі статуси')),
                  for (final st in statuses) DropdownMenuItem(value: st, child: Text(st)),
                ],
              ),
            ),
          ]),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: s.items.isEmpty
                        ? Column(mainAxisSize: MainAxisSize.min, children: [
                            const Text(
                              'База на цьому пристрої ще порожня.\n'
                              'В артефакті «Домашній інвентар» натисніть «Копіювати все як JSON», '
                              'потім — кнопку нижче.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: widget.onImport,
                              icon: const Icon(Icons.download),
                              label: const Text('Імпортувати з артефакту'),
                            ),
                          ])
                        : const Text('Нічого не знайдено.', textAlign: TextAlign.center),
                  ),
                )
              : ListView(padding: const EdgeInsets.only(bottom: 88), children: children),
        ),
      ]),
    );
  }
}
