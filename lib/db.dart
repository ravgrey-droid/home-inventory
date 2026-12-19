import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';

const _schemaVersion = 1;
const _uuid = Uuid();

/// Сховище: SQLite-база + дані в пам'яті для екранів.
/// Після кожного запису перечитує таблиці й сповіщає слухачів.
class Store extends ChangeNotifier {
  Store._(this.db, this.path);
  final Database db;
  final String path;

  List<Loc> locs = [];
  List<Item> items = [];
  List<Loan> loans = [];
  Map<String, Loc> locById = {};
  Map<String, Item> itemById = {};

  /// Не повернені позичання за річчю.
  Map<String, List<Loan>> openByItem = {};

  static Future<Store> open() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final path = p.join(dir.path, 'home_inventory.db');
    final db = await openDatabase(path, version: _schemaVersion, onCreate: (db, v) async {
      await db.execute('''CREATE TABLE locations (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, parent TEXT)''');
      await db.execute('''CREATE TABLE items (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, category TEXT, brand TEXT, model TEXT,
        serial TEXT, qty REAL NOT NULL DEFAULT 1, unit TEXT NOT NULL DEFAULT 'шт.',
        location TEXT, spot TEXT, status TEXT NOT NULL DEFAULT 'в наявності',
        specs TEXT, notes TEXT, bought TEXT, price REAL, updated TEXT)''');
      await db.execute('''CREATE TABLE loans (
        id TEXT PRIMARY KEY, item TEXT NOT NULL, person TEXT NOT NULL,
        qty REAL NOT NULL DEFAULT 1, given TEXT NOT NULL, due TEXT, returned TEXT, notes TEXT)''');
      await db.execute('CREATE INDEX items_location ON items(location)');
      await db.execute('CREATE INDEX loans_item ON loans(item)');
    });
    final s = Store._(db, path);
    await s.reload();
    return s;
  }

  static String newId() => _uuid.v4();

  Future<void> reload() async {
    locs = (await db.query('locations')).map(Loc.fromMap).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    items = (await db.query('items')).map(Item.fromMap).toList();
    loans = (await db.query('loans')).map(Loan.fromMap).toList();
    locById = {for (final l in locs) l.id: l};
    itemById = {for (final i in items) i.id: i};
    openByItem = {};
    for (final l in loans.where((l) => l.open)) {
      (openByItem[l.item] ??= []).add(l);
    }
    notifyListeners();
  }

  String pathOf(String? locId) => locPath(locId, locById);

  List<String> get categories {
    final c = items.map((i) => i.category).where((c) => c.isNotEmpty).toSet().toList();
    c.sort();
    return c;
  }

  Future<void> saveItem(Item i) async {
    i.updated = DateTime.now().toUtc().toIso8601String();
    await db.insert('items', i.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await reload();
  }

  Future<void> deleteItem(String id) async {
    await db.delete('loans', where: 'item = ?', whereArgs: [id]);
    await db.delete('items', where: 'id = ?', whereArgs: [id]);
    await reload();
  }

  // ---- Позичання ----

  /// Скільки речі зараз у людей (без позичання [except] — для редагування).
  double loanedQty(String itemId, {String? except}) =>
      (openByItem[itemId] ?? const <Loan>[]).where((l) => l.id != except).fold(0.0, (a, l) => a + l.qty);

  List<Loan> loansOf(String itemId) => loans.where((l) => l.item == itemId).toList();

  int overdueCount(String today) => loans.where((l) => l.overdue(today)).length;

  /// Імена, кому вже позичали — для підказок.
  List<String> get persons {
    final p = loans.map((l) => l.person.trim()).where((x) => x.isNotEmpty).toSet().toList();
    p.sort();
    return p;
  }

  Future<void> saveLoan(Loan l) async {
    await db.insert('loans', l.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _syncStatus(l.item);
    await reload();
  }

  Future<void> deleteLoan(Loan l) async {
    await db.delete('loans', where: 'id = ?', whereArgs: [l.id]);
    await _syncStatus(l.item);
    await reload();
  }

  /// Статус речі за її не поверненими позичаннями.
  Future<void> _syncStatus(String itemId) async {
    final rows = await db.query('items', where: 'id = ?', whereArgs: [itemId]);
    if (rows.isEmpty) return;
    final item = Item.fromMap(rows.first);
    final open = await db.query('loans',
        where: "item = ? AND (returned IS NULL OR returned = '')", whereArgs: [itemId]);
    final loaned = open.fold<double>(0, (a, m) => a + Loan.fromMap(m).qty);
    final st = statusAfterLoans(item.status, item.qty, loaned);
    if (st != item.status) {
      await db.update('items', {'status': st, 'updated': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ?', whereArgs: [itemId]);
    }
  }

  Future<void> saveLoc(Loc l) async {
    await db.insert('locations', l.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await reload();
  }

  /// Видаляє локацію, лише якщо в ній немає речей і вкладених локацій.
  Future<bool> deleteLoc(String id) async {
    if (items.any((i) => i.location == id) || locs.any((l) => l.parent == id)) return false;
    await db.delete('locations', where: 'id = ?', whereArgs: [id]);
    await reload();
    return true;
  }

  /// Імпорт: записи з тим самим id замінюються, решта лишається.
  Future<(int, int, int)> import(ImportData d) async {
    await db.transaction((t) async {
      final b = t.batch();
      for (final l in d.locs) {
        b.insert('locations', l.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final i in d.items) {
        b.insert('items', i.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final l in d.loans) {
        b.insert('loans', l.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await b.commit(noResult: true);
    });
    await reload();
    return (d.locs.length, d.items.length, d.loans.length);
  }
}
