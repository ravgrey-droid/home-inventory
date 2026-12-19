import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../build_info.dart';
import '../db.dart';
import '../models.dart';
import 'items_page.dart';
import 'loans_page.dart';
import 'locations_page.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.store});
  final Store store;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  final itemsKey = GlobalKey<ItemsPageState>();

  void showLocation(String id) {
    setState(() => tab = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => itemsKey.currentState?.filterLocation(id));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('HomeInventory'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'import') _import(context);
              if (v == 'about') _about(context);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'import', child: Text('Імпорт JSON з артефакту')),
              PopupMenuItem(value: 'about', child: Text('Про програму')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => IndexedStack(index: tab, children: [
          ItemsPage(key: itemsKey, store: s, onImport: () => _import(context)),
          LocationsPage(store: s, onShow: showLocation),
          LoansPage(store: s),
        ]),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final overdue = s.overdueCount(todayYmd());
          return NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [
              const NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Речі'),
              const NavigationDestination(icon: Icon(Icons.place_outlined), label: 'Локації'),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: overdue > 0,
                  label: Text('$overdue'),
                  child: const Icon(Icons.outbox_outlined),
                ),
                label: 'Позичання',
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _import(BuildContext context) async {
    final ctl = TextEditingController();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text?.trimLeft().startsWith('{') ?? false) ctl.text = clip!.text!;
    if (!context.mounted) return;
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Імпорт з артефакту'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('В артефакті «Домашній інвентар» натисніть «Копіювати все як JSON» '
                'і вставте сюди. Записи з тим самим id буде замінено.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              maxLines: 8,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '{"locations": …}'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Скасувати')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Імпортувати')),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = ImportData.fromJson((jsonDecode(text) as Map).cast<String, Object?>());
      final (l, i, n) = await widget.store.import(data);
      messenger.showSnackBar(SnackBar(content: Text('Імпортовано: $l локацій, $i речей, $n позичань')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не вдалося розібрати JSON: $e')));
    }
  }

  void _about(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'HomeInventory',
      applicationVersion: 'v$appVersion, збірка $appBuild',
      children: [Text('База: ${widget.store.path}')],
    );
  }
}
