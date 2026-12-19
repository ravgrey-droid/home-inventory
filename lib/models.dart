/// Моделі даних. Поля збігаються зі схемою `inventory-db-schema.md`
/// і з JSON-експортом артефакту «Домашній інвентар».
library;

const statuses = ['в наявності', 'встановлено', 'позичено', 'на ремонті', 'списано'];
const defaultStatus = 'в наявності';

String _s(Object? v) => v == null ? '' : v.toString();
String? _opt(Object? v) {
  final s = _s(v).trim();
  return s.isEmpty ? null : s;
}

double? _num(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '.'));
}

class Loc {
  Loc({required this.id, required this.name, this.parent});
  final String id;
  String name;
  String? parent;

  factory Loc.fromMap(Map<String, Object?> m) =>
      Loc(id: _s(m['id']), name: _s(m['name']), parent: _opt(m['parent']));

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'parent': parent};
}

class Item {
  Item({
    required this.id,
    required this.name,
    this.category = '',
    this.brand = '',
    this.model = '',
    this.serial = '',
    this.qty = 1,
    this.unit = 'шт.',
    this.location,
    this.spot = '',
    this.status = defaultStatus,
    this.specs = '',
    this.notes = '',
    this.bought = '',
    this.price,
    this.updated = '',
  });

  final String id;
  String name, category, brand, model, serial, unit, spot, status, specs, notes, bought, updated;
  double qty;
  double? price;
  String? location;

  factory Item.fromMap(Map<String, Object?> m) => Item(
        id: _s(m['id']),
        name: _s(m['name']),
        category: _s(m['category']),
        brand: _s(m['brand']),
        model: _s(m['model']),
        serial: _s(m['serial']),
        qty: _num(m['qty']) ?? 1,
        unit: _opt(m['unit']) ?? 'шт.',
        location: _opt(m['location']),
        spot: _s(m['spot']),
        status: statuses.contains(m['status']) ? m['status'] as String : defaultStatus,
        specs: _s(m['specs']),
        notes: _s(m['notes']),
        bought: _s(m['bought']),
        price: _num(m['price']),
        updated: _s(m['updated']),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'brand': brand,
        'model': model,
        'serial': serial,
        'qty': qty,
        'unit': unit,
        'location': location,
        'spot': spot,
        'status': status,
        'specs': specs,
        'notes': notes,
        'bought': bought,
        'price': price,
        'updated': updated,
      };

  /// Рядок для пошуку: усі текстові поля разом.
  String get haystack =>
      [name, category, brand, model, serial, spot, specs, notes].join(' ').toLowerCase();

  String get qtyText => '${fmtQty(qty)} $unit';
}

class Loan {
  Loan({
    required this.id,
    required this.item,
    required this.person,
    this.qty = 1,
    required this.given,
    this.due = '',
    this.returned = '',
    this.notes = '',
  });
  final String id, item;
  String person, given, due, returned, notes;
  double qty;

  bool get open => returned.isEmpty;

  /// Прострочено: ще не повернули, а дата «до» вже минула.
  bool overdue(String today) => open && due.isNotEmpty && due.compareTo(today) < 0;

  int daysOverdue(String today) {
    final d = parseYmd(due), t = parseYmd(today);
    if (d == null || t == null) return 0;
    return t.difference(d).inDays;
  }

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
        id: _s(m['id']),
        item: _s(m['item']),
        person: _s(m['person']),
        qty: _num(m['qty']) ?? 1,
        given: _s(m['given']),
        due: _s(m['due']),
        returned: _s(m['returned']),
        notes: _s(m['notes']),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'item': item,
        'person': person,
        'qty': qty,
        'given': given,
        'due': due,
        'returned': returned,
        'notes': notes,
      };
}

// ---- Дати: у базі РРРР-ММ-ДД, на екрані ДД.ММ.РРРР ----

String _two(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
String todayYmd() => ymd(DateTime.now());

DateTime? parseYmd(String s) {
  final t = s.trim();
  if (t.length < 10) return null;
  return DateTime.tryParse(t.substring(0, 10));
}

String dmy(String s) {
  final d = parseYmd(s);
  return d == null ? s : '${_two(d.day)}.${_two(d.month)}.${d.year}';
}

String fmtQty(double q) => q == q.roundToDouble() ? q.toInt().toString() : q.toString();

/// Статус речі після зміни позичань: «позичено», коли видано всю кількість;
/// назад «в наявності», коли повернули хоч частину. Інші статуси не чіпаємо.
String statusAfterLoans(String status, double itemQty, double loaned) {
  if (status == defaultStatus && loaned > 0 && loaned >= itemQty) return 'позичено';
  if (status == 'позичено' && (loaned == 0 || loaned < itemQty)) return defaultStatus;
  return status;
}

/// Порядок позичань: спершу не повернені (прострочені, далі за датою «до»,
/// без терміну — в кінці), потім повернені — найсвіжіші зверху.
int compareLoans(Loan a, Loan b, String today) {
  if (a.open != b.open) return a.open ? -1 : 1;
  if (!a.open) return b.returned.compareTo(a.returned);
  final ao = a.overdue(today), bo = b.overdue(today);
  if (ao != bo) return ao ? -1 : 1;
  final c = (a.due.isEmpty ? '9999' : a.due).compareTo(b.due.isEmpty ? '9999' : b.due);
  return c != 0 ? c : a.given.compareTo(b.given);
}

/// Повний шлях локації: «Квартира › Коридор, шафа». Захищено від циклів.
String locPath(String? id, Map<String, Loc> locs) {
  final parts = <String>[];
  var cur = id == null ? null : locs[id];
  var guard = 0;
  while (cur != null && guard++ < 10) {
    parts.insert(0, cur.name);
    cur = cur.parent == null ? null : locs[cur.parent];
  }
  return parts.join(' › ');
}

/// Локація разом з усіма вкладеними.
Set<String> descendants(String id, Iterable<Loc> locs) {
  final out = {id};
  var changed = true;
  while (changed) {
    changed = false;
    for (final l in locs) {
      if (l.parent != null && out.contains(l.parent) && !out.contains(l.id)) {
        out.add(l.id);
        changed = true;
      }
    }
  }
  return out;
}

/// Розбір JSON-експорту артефакту: {locations: [...], items: [...], loans: [...]}.
class ImportData {
  ImportData(this.locs, this.items, this.loans);
  final List<Loc> locs;
  final List<Item> items;
  final List<Loan> loans;

  factory ImportData.fromJson(Map<String, Object?> j) {
    List<Map<String, Object?>> list(String k) => ((j[k] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, Object?>())
        .where((m) => _s(m['id']).isNotEmpty)
        .toList();
    return ImportData(
      list('locations').map(Loc.fromMap).toList(),
      list('items').where((m) => _s(m['name']).isNotEmpty).map(Item.fromMap).toList(),
      list('loans').map(Loan.fromMap).toList(),
    );
  }
}
