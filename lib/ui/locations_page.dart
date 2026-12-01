import 'package:flutter/material.dart';

import '../db.dart';
import '../models.dart';

class LocationsPage extends StatelessWidget {
  const LocationsPage({super.key, required this.store, required this.onShow});
  final Store store;
  final void Function(String id) onShow;

  Future<void> _edit(BuildContext context, Loc? loc) async {
    final s = store;
    final name = TextEditingController(text: loc?.name ?? '');
    String? parent = loc?.parent;
    final banned = loc == null ? <String>{} : descendants(loc.id, s.locs);
    final options = [...s.locs.where((l) => !banned.contains(l.id))]
      ..sort((a, b) => s.pathOf(a.id).compareTo(s.pathOf(b.id)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(loc == null ? 'Нова локація' : 'Змінити локацію'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Назва', hintText: 'Гараж, стелаж 2'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: parent,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Всередині'),
                onChanged: (v) => set(() => parent = v),
                items: [
                  const DropdownMenuItem(value: null, child: Text('— верхній рівень —')),
                  for (final l in options)
                    DropdownMenuItem(value: l.id, child: Text(s.pathOf(l.id), overflow: TextOverflow.ellipsis)),
                ],
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Скасувати')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Зберегти')),
          ],
        ),
      ),
    );
    final n = name.text.trim();
    if (ok != true || n.isEmpty) return;
    await s.saveLoc(Loc(id: loc?.id ?? Store.newId(), name: n, parent: parent));
  }

  Future<void> _delete(BuildContext context, Loc loc) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await store.deleteLoc(loc.id);
    if (!ok) {
      messenger.showSnackBar(const SnackBar(content: Text('Спершу приберіть речі й вкладені локації.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = store;
    final locs = [...s.locs]..sort((a, b) => s.pathOf(a.id).compareTo(s.pathOf(b.id)));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Локація'),
      ),
      body: locs.isEmpty
          ? const Center(child: Text('Локацій ще немає.'))
          : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
              for (final l in locs)
                Builder(builder: (context) {
                  final inside = descendants(l.id, s.locs);
                  final n = s.items.where((i) => inside.contains(i.location)).length;
                  final depth = s.pathOf(l.id).split(' › ').length - 1;
                  return ListTile(
                    contentPadding: EdgeInsets.only(left: 16.0 + depth * 20, right: 8),
                    title: Text(l.name),
                    subtitle: Text('$n позицій'),
                    onTap: () => onShow(l.id),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) => v == 'edit' ? _edit(context, l) : _delete(context, l),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Змінити')),
                        PopupMenuItem(value: 'delete', child: Text('Видалити')),
                      ],
                    ),
                  );
                }),
            ]),
    );
  }
}
