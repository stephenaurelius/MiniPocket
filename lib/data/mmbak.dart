import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../core/icons.dart';
import '../core/money.dart';
import 'db.dart';
import 'models.dart';

typedef Rows = List<Map<String, Object?>>;

class MmbakFormatException implements Exception {
  const MmbakFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PlanAccount {
  PlanAccount(this.uid, this.name, this.type, this.currency);
  final String uid, name, type, currency;
}

class PlanCategory {
  PlanCategory(this.uid, this.name, this.type, this.icon, this.color, {this.parentUid});
  final String uid, name, icon;
  final String? parentUid;
  final TxType type;
  final int color;
}

class PlanTxn {
  PlanTxn({
    required this.type,
    required this.amount,
    required this.accountUid,
    required this.date,
    this.toAmount,
    this.toAccountUid,
    this.categoryUid,
    this.note = '',
  });
  final TxType type;
  final double amount;
  final double? toAmount;
  final String accountUid;
  final String? toAccountUid, categoryUid;
  final String note;
  final DateTime date;
}

class PlanBudget {
  PlanBudget(this.categoryUid, this.amount);
  final String? categoryUid;
  final double amount;
}

/// Everything read from a Money Manager (Realbyte) backup, mapped to MiniPocket concepts.
class MmbakPlan {
  String? mainCurrency;
  final Map<String, double> usdRates = {};
  final accounts = <PlanAccount>[];
  final categories = <PlanCategory>[];
  final txns = <PlanTxn>[];
  final budgets = <PlanBudget>[];
  final warnings = <String>[];
}

double _num(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
String _str(Object? v) => v == null ? '' : '$v';
bool _truthy(Object? v) => v != null && _str(v) != '0' && _str(v).isNotEmpty;

const _balanceCorrectionCategory = '-4';

String _accountType(int group, String groupName) {
  final n = groupName.toLowerCase();
  if (n.contains('invest') || n.contains('saham') || n.contains('reksa')) return 'invest';
  return switch (group) {
    1 || 5 || 9 => 'bank',
    2 || 3 => 'card',
    4 || 10 => 'savings',
    6 => 'ewallet',
    8 => 'invest',
    _ => 'cash',
  };
}

const _iconKeywords = <String, List<String>>{
  'restaurant': ['food', 'meal', 'makan', 'dining', 'restaurant', 'lunch', 'dinner', 'breakfast'],
  'coffee': ['coffee', 'kopi', 'cafe', 'drink', 'snack'],
  'groceries': ['grocer', 'market', 'belanja', 'supermarket'],
  'bus': ['transport', 'bus', 'taxi', 'grab', 'gojek', 'train', 'ojek'],
  'car': ['car', 'mobil', 'vehicle', 'parking'],
  'fuel': ['fuel', 'gas', 'bensin', 'petrol'],
  'shopping': ['shop', 'cloth', 'fashion'],
  'receipt': ['bill', 'tagihan', 'utilit'],
  'movie': ['movie', 'cinema', 'entertain', 'hiburan'],
  'game': ['game'],
  'music': ['music'],
  'health': ['health', 'medic', 'doctor', 'kesehatan'],
  'fitness': ['fitness', 'gym', 'sport'],
  'beauty': ['beauty', 'salon'],
  'school': ['school', 'educ', 'pendidikan', 'course', 'kuliah'],
  'book': ['book', 'buku'],
  'home': ['home', 'house', 'rent', 'rumah', 'kost'],
  'tools': ['repair', 'tool'],
  'wifi': ['internet', 'wifi'],
  'bolt': ['electric', 'listrik', 'power'],
  'flight': ['travel', 'trip', 'flight', 'holiday', 'liburan'],
  'gift': ['gift', 'hadiah'],
  'pets': ['pet'],
  'child': ['child', 'baby', 'kid', 'anak'],
  'insurance': ['insur', 'asuransi'],
  'charity': ['charity', 'donat', 'zakat', 'sedekah'],
  'tax': ['tax', 'pajak'],
  'salary': ['salary', 'gaji', 'wage', 'allowance', 'bonus'],
  'work': ['business', 'work', 'usaha'],
  'laptop': ['freelance'],
  'trending': ['invest', 'dividend', 'interest', 'bunga'],
  'savings': ['saving', 'tabung'],
  'phone': ['phone', 'pulsa', 'mobile'],
};

String _iconForName(String name) {
  final n = name.toLowerCase();
  for (final e in _iconKeywords.entries) {
    if (e.value.any(n.contains)) return e.key;
  }
  return 'more';
}

DateTime _date(Map<String, Object?> r) {
  final z = _num(r['ZDATE']);
  if (z > 1e11) return DateTime.fromMillisecondsSinceEpoch(z.toInt());
  if (z > 0) return DateTime.fromMillisecondsSinceEpoch((z * 1000).toInt());
  final w = _str(r['WDATE']);
  return DateTime.tryParse(w.replaceFirst(' ', 'T')) ?? DateTime.now();
}
/// Pure conversion of raw table rows (table name -> rows) into a [MmbakPlan].
MmbakPlan planMmbak(Map<String, Rows> t) {
  for (final req in ['INOUTCOME', 'ASSETS']) {
    if (!t.containsKey(req)) {
      throw MmbakFormatException('Not a Money Manager backup: table $req is missing.');
    }
  }
  final plan = MmbakPlan();
  Rows rows(String n) => t[n] ?? const [];

  // currencies
  final isoByUid = <String, String>{};
  final rateByIso = <String, double>{};
  for (final r in rows('CURRENCY')) {
    if (_truthy(r['IS_DEL'])) continue;
    final iso = _str(r['ISO']).toUpperCase();
    if (iso.isEmpty) continue;
    isoByUid[_str(r['uid'])] = iso;
    rateByIso[iso] = _num(r['RATE']);
    if (_truthy(r['IS_MAIN_CURRENCY'])) plan.mainCurrency = iso;
  }
  final main = plan.mainCurrency;
  if (main != null) {
    final mainUsd = defaultUsdRates[main] ?? 1;
    for (final e in rateByIso.entries) {
      if (e.key == main || e.value <= 0 || e.value == 1) continue;
      plan.usdRates[e.key] = e.value * mainUsd;
    }
  }

  // accounts
  final groups = {
    for (final g in rows('ASSETGROUP'))
      _str(g['uid']): (_num(g['TYPE']).toInt(), _str(g['ACC_GROUP_NAME']))
  };
  final accountUids = <String>{};
  final hiddenUids = <String, String>{};
  for (final a in rows('ASSETS')) {
    if (_truthy(a['IS_DEL'])) continue;
    final uid = _str(a['uid']);
    // Money Manager flags hidden accounts with ZDATA = 1; they are excluded from its totals.
    if (_str(a['ZDATA']) == '1') {
      hiddenUids[uid] = _str(a['NIC_NAME']).trim();
      continue;
    }
    final g = groups[_str(a['groupUid'])];
    final type = _accountType(g?.$1 ?? 11, g?.$2 ?? '');
    final iso = isoByUid[_str(a['currencyUid'])] ?? main ?? '';
    final name = _str(a['NIC_NAME']).trim();
    plan.accounts.add(PlanAccount(uid, name.isEmpty ? uid : name, type, iso));
    accountUids.add(uid);
  }

  // categories
  final catRows = rows('ZCATEGORY');
  final usedCats = <String>{
    for (final r in rows('INOUTCOME')) _str(r['ctgUid']),
  };
  final catName = {for (final c in catRows) _str(c['uid']): _str(c['NAME']).trim()};
  bool isSubRow(Map<String, Object?> c) {
    final p = _str(c['pUid']);
    return p.isNotEmpty && p != '0' && catName.containsKey(p);
  }

  final parentsWithUsedChild = <String>{
    for (final c in catRows)
      if (isSubRow(c) && usedCats.contains(_str(c['uid']))) _str(c['pUid']),
  };
  // Parents first so that children can reference them.
  final ordered = [...catRows.where((c) => !isSubRow(c)), ...catRows.where(isSubRow)];
  final keptParents = <String>{};
  for (final c in ordered) {
    final uid = _str(c['uid']);
    final isSub = isSubRow(c);
    final parentUid = _str(c['pUid']);
    final used = usedCats.contains(uid);
    final deleted = _truthy(c['C_IS_DEL']);
    final keep = isSub
        ? (used || !deleted) && keptParents.contains(parentUid)
        : (used || !deleted || parentsWithUsedChild.contains(uid));
    if (!keep) continue;
    final name = _str(c['NAME']).trim();
    if (name.isEmpty) continue;
    if (!isSub) keptParents.add(uid);
    final type = _num(c['TYPE']) == 0 ? TxType.income : TxType.expense;
    final idx = plan.categories.length;
    plan.categories.add(PlanCategory(
        uid, name, type, _iconForName(name), palette[idx % palette.length],
        parentUid: isSub ? parentUid : null));
  }
  // transactions
  final accountCurrency = {for (final a in plan.accounts) a.uid: a.currency};
  final catUids = {for (final c in plan.categories) c.uid};
  double inAccount(Map<String, Object?> r, String accUid) {
    final amount = _num(r['ZMONEY']).abs();
    final conv = _num(r['AMOUNT_ACCOUNT']).abs();
    return conv > 0 ? conv : amount;
  }

  final halves = <String, ({Map<String, Object?>? out, Map<String, Object?>? inc})>{};
  var skipped = 0;
  for (final r in rows('INOUTCOME')) {
    if (_truthy(r['IS_DEL'])) continue;
    final doType = _str(r['DO_TYPE']);
    if (doType == '3' || doType == '4') {
      final key = _str(r['txUidTrans']).isEmpty ? _str(r['uid']) : _str(r['txUidTrans']);
      final cur = halves[key];
      halves[key] = (
        out: doType == '3' ? r : cur?.out,
        inc: doType == '4' ? r : cur?.inc,
      );
      continue;
    }
    final type = switch (doType) {
      '0' || '7' => TxType.income,
      '1' || '8' => TxType.expense,
      _ => null,
    };
    final acc = _str(r['assetUid']);
    if (type == null || !accountUids.contains(acc)) {
      if (!hiddenUids.containsKey(acc)) skipped++;
      continue;
    }
    final rawCat = _str(r['ctgUid']);
    final isAdjust = doType == '7' || doType == '8' || rawCat == _balanceCorrectionCategory;
    var note = _str(r['ZCONTENT']).trim();
    if (note.isEmpty && isAdjust) note = 'Balance adjustment';
    plan.txns.add(PlanTxn(
      type: type,
      amount: inAccount(r, acc),
      accountUid: acc,
      categoryUid: !isAdjust && catUids.contains(rawCat) ? rawCat : null,
      note: note,
      date: _date(r),
    ));
  }
  for (final h in halves.values) {
    final base = h.out ?? h.inc!;
    final from = h.out != null ? _str(h.out!['assetUid']) : _str(base['toAssetUid']);
    final to = h.out != null ? _str(h.out!['toAssetUid']) : _str(base['assetUid']);
    final fromOk = accountUids.contains(from), toOk = accountUids.contains(to);
    if (from == to || (!fromOk && !toOk)) {
      if (!hiddenUids.containsKey(from) && !hiddenUids.containsKey(to)) skipped++;
      continue;
    }
    if (!fromOk || !toOk) {
      // The other side is a hidden account: keep this account's balance correct as a plain entry.
      final out = fromOk;
      final other = hiddenUids[out ? to : from] ?? '';
      final half = out ? (h.out ?? base) : (h.inc ?? base);
      final own = out ? from : to;
      plan.txns.add(PlanTxn(
        type: out ? TxType.expense : TxType.income,
        amount: inAccount(half, own),
        accountUid: own,
        note: [out ? '→ $other' : '← $other', _str(base['ZCONTENT']).trim()].where((s) => s.isNotEmpty).join(' '),
        date: _date(base),
      ));
      continue;
    }
    final amount = inAccount(h.out ?? base, from);
    final received = h.inc != null ? inAccount(h.inc!, to) : amount;
    final cross = accountCurrency[from] != accountCurrency[to];
    plan.txns.add(PlanTxn(
      type: TxType.transfer,
      amount: amount,
      toAmount: cross ? received : null,
      accountUid: from,
      toAccountUid: to,
      note: _str(base['ZCONTENT']).trim(),
      date: _date(base),
    ));
  }
  if (skipped > 0) plan.warnings.add('$skipped entries were skipped (unknown type or missing account).');

  // budgets
  final amounts = {
    for (final r in rows('BUDGET_AMOUNT'))
      if (!_truthy(r['IS_DEL'])) _str(r['budgetUid']): _num(r['AMOUNT'])
  };
  final seen = <String?>{};
  for (final b in rows('BUDGET')) {
    if (_truthy(b['IS_DEL'])) continue;
    final amount = amounts[_str(b['uid'])] ?? 0;
    if (amount <= 0) continue;
    final cat = _truthy(b['IS_TOTAL']) ? null : _str(b['targetUid']);
    if (cat != null && !catUids.contains(cat)) continue;
    if (!seen.add(cat)) continue;
    plan.budgets.add(PlanBudget(cat, amount));
  }
  return plan;
}

bool _isSqlite(Uint8List b) =>
    b.length > 16 && String.fromCharCodes(b.sublist(0, 15)) == 'SQLite format 3';

/// Whether the bytes look like a Money Manager backup (SQLite, possibly zipped) rather than JSON.
bool looksLikeMmbak(Uint8List b) => _isSqlite(b) || (b.length > 4 && b[0] == 0x50 && b[1] == 0x4B);

Future<MmbakPlan> readMmbak(Uint8List bytes) async {
  var data = bytes;
  if (!_isSqlite(data) && data.length > 4 && data[0] == 0x50 && data[1] == 0x4B) {
    final zip = ZipDecoder().decodeBytes(data);
    ArchiveFile? found;
    for (final f in zip) {
      if (!f.isFile) continue;
      final c = f.content;
      if (c.length > 16 && _isSqlite(Uint8List.fromList(c))) {
        found = f;
        break;
      }
    }
    if (found == null) throw const MmbakFormatException('No database found in this backup.');
    data = Uint8List.fromList(found.content);
  }
  if (!_isSqlite(data)) {
    throw const MmbakFormatException('Not a Money Manager backup: not a SQLite database.');
  }
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, 'import_${DateTime.now().microsecondsSinceEpoch}.db'));
  await file.writeAsBytes(data, flush: true);
  Database? db;
  try {
    db = await openDatabase(file.path, readOnly: true, singleInstance: false);
    final names = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
        .map((r) => r['name'] as String)
        .toList();
    final tables = <String, Rows>{};
    for (final n in names) {
      if (n.startsWith('sqlite_') || n.startsWith('android_')) continue;
      tables[n] = await db.query('"$n"');
    }
    return planMmbak(tables);
  } finally {
    await db?.close();
    if (await file.exists()) await file.delete();
  }
}

/// Replaces all MiniPocket data with the contents of [plan].
Future<void> applyMmbakPlan(Repo repo, MmbakPlan plan) async {
  await repo.db.transaction((t) async {
    for (final n in ['transactions', 'recurrings', 'budgets', 'categories', 'accounts']) {
      await t.delete(n);
    }
    final accIds = <String, int>{};
    var i = 0;
    for (final a in plan.accounts) {
      accIds[a.uid] = await t.insert(
          'accounts',
          Account(
                  name: a.name,
                  type: a.type,
                  color: palette[(i++ * 3) % palette.length],
                  icon: a.type,
                  currency: a.currency)
              .toMap());
    }
    final catIds = <String, int>{};
    for (final c in plan.categories) {
      catIds[c.uid] = await t.insert(
          'categories',
          Category(
                  name: c.name,
                  type: c.type,
                  icon: c.icon,
                  color: c.color,
                  parentId: c.parentUid == null ? null : catIds[c.parentUid])
              .toMap());
    }
    final batch = t.batch();
    for (final x in plan.txns) {
      batch.insert(
          'transactions',
          Txn(
            type: x.type,
            amount: x.amount,
            toAmount: x.toAmount,
            accountId: accIds[x.accountUid]!,
            toAccountId: x.toAccountUid == null ? null : accIds[x.toAccountUid],
            categoryId: x.categoryUid == null ? null : catIds[x.categoryUid],
            note: x.note,
            date: x.date,
          ).toMap());
    }
    for (final b in plan.budgets) {
      batch.insert('budgets',
          Budget(categoryId: b.categoryUid == null ? null : catIds[b.categoryUid], amount: b.amount).toMap());
    }
    await batch.commit(noResult: true);
  });
}
