import 'package:flutter/material.dart';

import '../db.dart';
import '../models.dart';
import 'loan_edit_page.dart';

/// Екран «Позичання»: видані (прострочені зверху) і повернені.
class LoansPage extends StatefulWidget {
  const LoansPage({super.key, required this.store});
  final Store store;

  @override
  State<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends State<LoansPage> {
  final q = TextEditingController();
  bool showReturned = false;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  Future<void> _new() async {
    final item = await pickItem(context, widget.store);
    if (item == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LoanEditPage(store: widget.store, item: item)));
  }

  Future<void> _open(Loan l, Item item) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => LoanEditPage(store: widget.store, item: item, loan: l)));

  Future<void> _return(Loan l, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    l.returned = todayYmd();
    await widget.store.saveLoan(l);
    messenger.showSnackBar(SnackBar(
      content: Text('Повернули: $name (${l.person})'),
      action: SnackBarAction(
        label: 'Скасувати',
        onPressed: () {
          l.returned = '';
          widget.store.saveLoan(l);
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final cs = Theme.of(context).colorScheme;
    final today = todayYmd();
    final words = q.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final openCount = s.loans.where((l) => l.open).length;
    final overdue = s.overdueCount(today);
    final rows = s.loans.where((l) {
      if (l.open == showReturned) return false;
      if (words.isEmpty) return true;
      final h = '${l.person} ${s.itemById[l.item]?.name ?? ''} ${l.notes}'.toLowerCase();
      return words.every(h.contains);
    }).toList()
      ..sort((a, b) => compareLoans(a, b, today));

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        icon: const Icon(Icons.outbox_outlined),
        label: const Text('Позичити'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            controller: q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Пошук: кому, що…',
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
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                    value: false,
                    label: Text(overdue > 0 ? 'Видані ($openCount, прострочено $overdue)' : 'Видані ($openCount)')),
                const ButtonSegment(value: true, label: Text('Повернені')),
              ],
              selected: {showReturned},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => showReturned = v.first),
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      words.isNotEmpty
                          ? 'Нічого не знайдено.'
                          : showReturned
                              ? 'Повернених позичань ще немає.'
                              : 'Зараз нічого не позичено.\nЩоб записати, натисніть «Позичити».',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 88),
                  itemCount: rows.length,
                  itemBuilder: (context, n) {
                    final l = rows[n];
                    final item = s.itemById[l.item];
                    final name = item?.name ?? 'річ не знайдено';
                    final od = l.overdue(today);
                    final lines = [
                      '${l.person} · ${fmtQty(l.qty)} ${item?.unit ?? 'шт.'}',
                      [
                        'видано ${dmy(l.given)}',
                        if (l.due.isNotEmpty) 'до ${dmy(l.due)}',
                        if (!l.open) 'повернули ${dmy(l.returned)}',
                      ].join(' · '),
                      if (od) 'прострочено на ${l.daysOverdue(today)} дн.',
                      if (l.notes.isNotEmpty) l.notes,
                    ];
                    return ListTile(
                      leading: Icon(
                        od ? Icons.warning_amber_rounded : (l.open ? Icons.outbox_outlined : Icons.check_circle_outline),
                        color: od ? cs.error : null,
                      ),
                      title: Text(name),
                      subtitle: Text(lines.join('\n'),
                          maxLines: 4, overflow: TextOverflow.ellipsis, style: od ? TextStyle(color: cs.error) : null),
                      trailing: l.open
                          ? IconButton(
                              tooltip: 'Повернули',
                              icon: const Icon(Icons.assignment_return_outlined),
                              onPressed: () => _return(l, name),
                            )
                          : null,
                      onTap: item == null ? null : () => _open(l, item),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
