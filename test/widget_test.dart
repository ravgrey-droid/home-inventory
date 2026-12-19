import 'package:flutter_test/flutter_test.dart';
import 'package:home_inventory/models.dart';

void main() {
  final locs = {
    'kv': Loc(id: 'kv', name: 'Квартира'),
    'kv-shafa': Loc(id: 'kv-shafa', name: 'Коридор, шафа', parent: 'kv'),
    'loop': Loc(id: 'loop', name: 'Цикл', parent: 'loop'),
  };

  test('шлях локації будується від кореня', () {
    expect(locPath('kv-shafa', locs), 'Квартира › Коридор, шафа');
    expect(locPath(null, locs), '');
  });

  test('цикл у локаціях не зависає', () {
    expect(locPath('loop', locs).split(' › ').length, 10);
  });

  test('вкладені локації входять у фільтр', () {
    expect(descendants('kv', locs.values), {'kv', 'kv-shafa'});
  });

  test('імпорт JSON з артефакту', () {
    final d = ImportData.fromJson({
      'exported': '2026-12-01T20:40:00Z',
      'locations': [
        {'id': 'kv', 'name': 'Квартира', 'parent': null},
      ],
      'items': [
        {'id': 'a', 'name': 'Дриль', 'qty': 2, 'location': '', 'status': 'встановлено', 'price': null},
        {'id': 'b', 'name': 'Х', 'status': 'щось інше', 'qty': '1,5'},
        {'id': '', 'name': 'без id'},
      ],
      'loans': [
        {'id': 'l1', 'item': 'a', 'person': 'Петро', 'given': '2026-12-01', 'returned': ''},
      ],
    });
    expect(d.locs.single.parent, null);
    expect(d.items.length, 2);
    expect(d.items.first.location, null);
    expect(d.items.first.status, 'встановлено');
    expect(d.items.first.qtyText, '2 шт.');
    expect(d.items.last.status, defaultStatus);
    expect(d.items.last.qty, 1.5);
    expect(d.loans.single.open, true);
  });

  test('дати: збереження і показ', () {
    expect(ymd(DateTime(2026, 1, 5)), '2026-01-05');
    expect(dmy('2026-01-05'), '05.01.2026');
    expect(dmy(''), '');
    expect(parseYmd('2026-12-20T10:00:00Z'), DateTime(2026, 12, 20));
  });

  test('прострочене позичання', () {
    final l = Loan(id: 'x', item: 'a', person: 'Петро', given: '2026-12-01', due: '2026-12-10');
    expect(l.overdue('2026-12-10'), false);
    expect(l.overdue('2026-12-12'), true);
    expect(l.daysOverdue('2026-12-12'), 2);
    l.returned = '2026-12-11';
    expect(l.overdue('2026-12-12'), false);
    expect(Loan(id: 'y', item: 'a', person: 'П', given: '2026-12-01').overdue('2030-01-01'), false);
  });

  test('статус речі за позичаннями', () {
    expect(statusAfterLoans('в наявності', 1, 1), 'позичено');
    expect(statusAfterLoans('в наявності', 25, 2), 'в наявності');
    expect(statusAfterLoans('позичено', 25, 2), 'в наявності');
    expect(statusAfterLoans('позичено', 1, 0), 'в наявності');
    expect(statusAfterLoans('на ремонті', 1, 1), 'на ремонті');
  });

  test('порядок позичань: прострочені, за терміном, без терміну, повернені', () {
    Loan l(String id, {String due = '', String ret = ''}) =>
        Loan(id: id, item: 'a', person: 'П', given: '2026-12-01', due: due, returned: ret);
    final list = [
      l('ret', due: '2026-12-02', ret: '2026-12-05'),
      l('nodue'),
      l('later', due: '2026-12-30'),
      l('late', due: '2026-12-15'),
    ]..sort((a, b) => compareLoans(a, b, '2026-12-20'));
    expect(list.map((x) => x.id), ['late', 'later', 'nodue', 'ret']);
  });
}
