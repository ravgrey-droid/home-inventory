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
}
