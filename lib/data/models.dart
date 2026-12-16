enum TxType { expense, income, transfer }

enum Frequency { daily, weekly, monthly, yearly }

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

class Account {
  final int? id;
  final String name;
  final String type;
  final double initial;
  final int color;
  final String icon;
  final String currency; // empty = follows the default currency

  const Account({
    this.id,
    required this.name,
    required this.type,
    this.initial = 0,
    required this.color,
    required this.icon,
    this.currency = '',
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'type': type,
        'initial': initial,
        'color': color,
        'icon': icon,
        'currency': currency,
      };

  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as int?,
        name: m['name'] as String,
        type: m['type'] as String,
        initial: _d(m['initial']),
        color: m['color'] as int,
        icon: m['icon'] as String,
        currency: (m['currency'] as String?) ?? '',
      );
}

class Category {
  final int? id;
  final String name;
  final TxType type;
  final String icon;
  final int color;
  final int? parentId;

  const Category({
    this.id,
    required this.name,
    required this.type,
    required this.icon,
    required this.color,
    this.parentId,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'type': type.index,
        'icon': icon,
        'color': color,
        'parent_id': parentId,
      };

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int?,
        name: m['name'] as String,
        type: TxType.values[m['type'] as int],
        icon: m['icon'] as String,
        color: m['color'] as int,
        parentId: m['parent_id'] as int?,
      );
}

class Txn {
  final int? id;
  final TxType type;
  final double amount; // in the currency of [accountId]
  final int accountId;
  final int? toAccountId;
  final double? toAmount; // amount received when the transfer crosses currencies
  final int? categoryId;
  final String note;
  final DateTime date;
  final String currency; // runtime only: currency code of the account
  final double rate; // runtime only: multiplier into the default currency

  const Txn({
    this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.toAmount,
    this.categoryId,
    this.note = '',
    required this.date,
    this.currency = '',
    this.rate = 1,
  });

  /// [amount] expressed in the default currency (for totals and charts).
  double get converted => amount * rate;

  Txn copyWith({int? id, DateTime? date, bool clearId = false, String? currency, double? rate}) => Txn(
        id: clearId ? null : (id ?? this.id),
        type: type,
        amount: amount,
        accountId: accountId,
        toAccountId: toAccountId,
        toAmount: toAmount,
        categoryId: categoryId,
        note: note,
        date: date ?? this.date,
        currency: currency ?? this.currency,
        rate: rate ?? this.rate,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'type': type.index,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'to_amount': toAmount,
        'category_id': categoryId,
        'note': note,
        'date': date.millisecondsSinceEpoch,
      };

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int?,
        type: TxType.values[m['type'] as int],
        amount: _d(m['amount']),
        accountId: m['account_id'] as int,
        toAccountId: m['to_account_id'] as int?,
        toAmount: (m['to_amount'] as num?)?.toDouble(),
        categoryId: m['category_id'] as int?,
        note: (m['note'] as String?) ?? '',
        date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      );
}
class Budget {
  final int? id;
  final int? categoryId; // null = overall monthly budget
  final double amount;

  const Budget({this.id, this.categoryId, required this.amount});

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category_id': categoryId,
        'amount': amount,
      };

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as int?,
        categoryId: m['category_id'] as int?,
        amount: _d(m['amount']),
      );
}

class Recurring {
  final int? id;
  final TxType type;
  final double amount;
  final int accountId;
  final int? categoryId;
  final String note;
  final Frequency frequency;
  final DateTime next;
  final int anchor; // original day of month, keeps month-end schedules stable
  final bool active;

  const Recurring({
    this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    this.categoryId,
    this.note = '',
    required this.frequency,
    required this.next,
    required this.anchor,
    this.active = true,
  });

  Recurring copyWith({DateTime? next, bool? active}) => Recurring(
        id: id,
        type: type,
        amount: amount,
        accountId: accountId,
        categoryId: categoryId,
        note: note,
        frequency: frequency,
        next: next ?? this.next,
        anchor: anchor,
        active: active ?? this.active,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'type': type.index,
        'amount': amount,
        'account_id': accountId,
        'category_id': categoryId,
        'note': note,
        'frequency': frequency.index,
        'next': next.millisecondsSinceEpoch,
        'anchor': anchor,
        'active': active ? 1 : 0,
      };

  factory Recurring.fromMap(Map<String, Object?> m) => Recurring(
        id: m['id'] as int?,
        type: TxType.values[m['type'] as int],
        amount: _d(m['amount']),
        accountId: m['account_id'] as int,
        categoryId: m['category_id'] as int?,
        note: (m['note'] as String?) ?? '',
        frequency: Frequency.values[m['frequency'] as int],
        next: DateTime.fromMillisecondsSinceEpoch(m['next'] as int),
        anchor: m['anchor'] as int,
        active: (m['active'] as int) == 1,
      );
}

/// Display label of a category: "Parent / Child" for subcategories.
String catLabel(String Function(String) nm, Category c, Map<int, Category> all) {
  final p = c.parentId == null ? null : all[c.parentId];
  return p == null ? nm(c.name) : '${nm(p.name)} / ${nm(c.name)}';
}
