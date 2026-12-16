import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'default_subs.dart';
import 'models.dart';

const _expenseDefaults = [
  ('cat.food', 'restaurant', 0xFFF97316),
  ('cat.transport', 'bus', 0xFF3B82F6),
  ('cat.shopping', 'shopping', 0xFFEC4899),
  ('cat.bills', 'receipt', 0xFF8B5CF6),
  ('cat.entertainment', 'movie', 0xFFEF4444),
  ('cat.health', 'health', 0xFF14B8A6),
  ('cat.education', 'school', 0xFF6366F1),
  ('cat.home', 'home', 0xFFA16207),
  ('cat.travel', 'flight', 0xFF0EA5E9),
  ('cat.gifts', 'gift', 0xFFD946EF),
  ('cat.pets', 'pets', 0xFF84CC16),
  ('cat.other', 'more', 0xFF64748B),
];

const _incomeDefaults = [
  ('cat.salary', 'salary', 0xFF16A34A),
  ('cat.business', 'work', 0xFF0D9488),
  ('cat.freelance', 'laptop', 0xFF2563EB),
  ('cat.investment', 'trending', 0xFF7C3AED),
  ('cat.gift_in', 'gift', 0xFFDB2777),
  ('cat.other_in', 'more', 0xFF64748B),
];

class Repo {
  Repo(this.db);
  final Database db;

  static Future<Repo> open({String? path}) async {
    final file = path ?? p.join(await getDatabasesPath(), 'minipocket.db');
    final db = await openDatabase(file, version: 3,
        onUpgrade: (db, from, to) async {
          if (from < 2) {
            await db.execute("ALTER TABLE accounts ADD COLUMN currency TEXT NOT NULL DEFAULT ''");
            await db.execute('ALTER TABLE transactions ADD COLUMN to_amount REAL');
          }
          if (from < 3) {
            await db.execute('ALTER TABLE categories ADD COLUMN parent_id INTEGER');
            await _splitPrefixedCategories(db);
            await _seedSubs(db);
          }
        },
        onCreate: (db, v) async {
      await db.execute('''CREATE TABLE accounts(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type TEXT NOT NULL,
        initial REAL NOT NULL DEFAULT 0, color INTEGER NOT NULL, icon TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT '')''');
      await db.execute('''CREATE TABLE categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type INTEGER NOT NULL,
        icon TEXT NOT NULL, color INTEGER NOT NULL, parent_id INTEGER)''');
      await db.execute('''CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT, type INTEGER NOT NULL, amount REAL NOT NULL,
        account_id INTEGER NOT NULL, to_account_id INTEGER, to_amount REAL, category_id INTEGER,
        note TEXT NOT NULL DEFAULT '', date INTEGER NOT NULL)''');
      await db.execute('CREATE INDEX idx_tx_date ON transactions(date)');
      await db.execute('''CREATE TABLE budgets(
        id INTEGER PRIMARY KEY AUTOINCREMENT, category_id INTEGER, amount REAL NOT NULL)''');
      await db.execute('''CREATE TABLE recurrings(
        id INTEGER PRIMARY KEY AUTOINCREMENT, type INTEGER NOT NULL, amount REAL NOT NULL,
        account_id INTEGER NOT NULL, category_id INTEGER, note TEXT NOT NULL DEFAULT '',
        frequency INTEGER NOT NULL, next INTEGER NOT NULL, anchor INTEGER NOT NULL,
        active INTEGER NOT NULL DEFAULT 1)''');
      await _seed(db);
    });
    return Repo(db);
  }

  /// Turns older "Parent / Child" category names into real subcategories.
  static Future<void> _splitPrefixedCategories(DatabaseExecutor db) async {
    final rows = await db.query('categories', orderBy: 'id');
    for (final r in rows) {
      final name = r['name'] as String;
      final i = name.indexOf(' / ');
      if (i <= 0 || r['parent_id'] != null) continue;
      final parentName = name.substring(0, i);
      final childName = name.substring(i + 3);
      final existing = await db.query('categories',
          where: 'name = ? AND type = ? AND parent_id IS NULL', whereArgs: [parentName, r['type']]);
      final parentId = existing.isNotEmpty
          ? existing.first['id'] as int
          : await db.insert('categories',
              {'name': parentName, 'type': r['type'], 'icon': r['icon'], 'color': r['color']});
      await db.update('categories', {'name': childName, 'parent_id': parentId},
          where: 'id = ?', whereArgs: [r['id']]);
    }
  }

  /// Adds the default subcategories under each untouched default category.
  static Future<void> _seedSubs(DatabaseExecutor db) async {
    for (final e in defaultSubcategories.entries) {
      final parents = await db.query('categories', where: 'name = ? AND parent_id IS NULL', whereArgs: [e.key]);
      if (parents.isEmpty) continue;
      final p = parents.first;
      final has = await db.query('categories', where: 'parent_id = ?', whereArgs: [p['id']], limit: 1);
      if (has.isNotEmpty) continue;
      for (final s in e.value) {
        await db.insert('categories', {
          'name': s,
          'type': p['type'],
          'icon': p['icon'],
          'color': p['color'],
          'parent_id': p['id'],
        });
      }
    }
  }

  static Future<void> _seed(DatabaseExecutor db) async {
    for (final c in _expenseDefaults) {
      await db.insert('categories',
          Category(name: c.$1, type: TxType.expense, icon: c.$2, color: c.$3).toMap());
    }
    for (final c in _incomeDefaults) {
      await db.insert('categories',
          Category(name: c.$1, type: TxType.income, icon: c.$2, color: c.$3).toMap());
    }
    await _seedSubs(db);
    await db.insert('accounts',
        const Account(name: 'acc.cash', type: 'cash', color: 0xFF16A34A, icon: 'cash').toMap());
    await db.insert('accounts',
        const Account(name: 'acc.bank', type: 'bank', color: 0xFF2563EB, icon: 'bank').toMap());
  }

  Future<List<Account>> accounts() async =>
      (await db.query('accounts', orderBy: 'id')).map(Account.fromMap).toList();

  Future<List<Category>> categories() async =>
      (await db.query('categories', orderBy: 'id')).map(Category.fromMap).toList();

  Future<List<Txn>> transactions() async =>
      (await db.query('transactions', orderBy: 'date DESC, id DESC')).map(Txn.fromMap).toList();

  Future<List<Budget>> budgets() async =>
      (await db.query('budgets', orderBy: 'id')).map(Budget.fromMap).toList();

  Future<List<Recurring>> recurrings() async =>
      (await db.query('recurrings', orderBy: 'next')).map(Recurring.fromMap).toList();

  Future<int> _save(String table, int? id, Map<String, Object?> map) async {
    if (id == null) return db.insert(table, map);
    await db.update(table, map, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<int> saveAccount(Account a) => _save('accounts', a.id, a.toMap());
  Future<int> saveCategory(Category c) => _save('categories', c.id, c.toMap());
  Future<int> saveTxn(Txn t) => _save('transactions', t.id, t.toMap());
  Future<int> saveBudget(Budget b) => _save('budgets', b.id, b.toMap());
  Future<int> saveRecurring(Recurring r) => _save('recurrings', r.id, r.toMap());

  Future<void> deleteTxn(int id) => db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  Future<void> deleteBudget(int id) => db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  Future<void> deleteRecurring(int id) =>
      db.delete('recurrings', where: 'id = ?', whereArgs: [id]);

  Future<void> deleteAccount(int id) async {
    await db.transaction((t) async {
      await t.delete('transactions',
          where: 'account_id = ? OR to_account_id = ?', whereArgs: [id, id]);
      await t.delete('recurrings', where: 'account_id = ?', whereArgs: [id]);
      await t.delete('accounts', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteCategory(int id) async {
    await db.transaction((t) async {
      await t.update('transactions', {'category_id': null},
          where: 'category_id = ?', whereArgs: [id]);
      await t.update('recurrings', {'category_id': null},
          where: 'category_id = ?', whereArgs: [id]);
      await t.delete('budgets', where: 'category_id = ?', whereArgs: [id]);
      await t.update('categories', {'parent_id': null}, where: 'parent_id = ?', whereArgs: [id]);
      await t.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  static const _tables = ['accounts', 'categories', 'transactions', 'budgets', 'recurrings'];

  Future<Map<String, Object?>> dump() async => {
        'app': 'MiniPocket',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        for (final t in _tables) t: await db.query(t),
      };

  Future<void> restore(Map<String, dynamic> data) async {
    if (data['app'] != 'MiniPocket') {
      throw const FormatException('Not a MiniPocket backup');
    }
    await db.transaction((t) async {
      for (final name in _tables) {
        await t.delete(name);
        final rows = (data[name] as List?) ?? const [];
        for (final r in rows) {
          await t.insert(name, Map<String, Object?>.from(r as Map));
        }
      }
    });
  }

  Future<void> reset() async {
    await db.transaction((t) async {
      for (final name in _tables) {
        await t.delete(name);
      }
      await _seed(t);
    });
  }
}
