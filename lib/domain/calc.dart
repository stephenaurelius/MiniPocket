import '../data/models.dart';

DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n);

bool sameMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

List<Txn> inMonth(Iterable<Txn> all, DateTime m) =>
    all.where((t) => sameMonth(t.date, m)).toList();

List<Txn> inYear(Iterable<Txn> all, int year) =>
    all.where((t) => t.date.year == year).toList();

double sumOf(Iterable<Txn> txns, TxType type) => txns
    .where((t) => t.type == type)
    .fold(0.0, (s, t) => s + t.converted);

/// category id (or -1 for uncategorised) -> total
Map<int, double> byCategory(Iterable<Txn> txns, TxType type) {
  final out = <int, double>{};
  for (final t in txns) {
    if (t.type != type) continue;
    final k = t.categoryId ?? -1;
    out[k] = (out[k] ?? 0) + t.converted;
  }
  return out;
}

/// day of month -> total for a type
Map<int, double> byDay(Iterable<Txn> txns, TxType type) {
  final out = <int, double>{};
  for (final t in txns) {
    if (t.type != type) continue;
    out[t.date.day] = (out[t.date.day] ?? 0) + t.converted;
  }
  return out;
}

Map<int, double> accountBalances(List<Account> accounts, Iterable<Txn> txns) {
  final b = <int, double>{for (final a in accounts) a.id!: a.initial};
  for (final t in txns) {
    switch (t.type) {
      case TxType.expense:
        b[t.accountId] = (b[t.accountId] ?? 0) - t.amount;
      case TxType.income:
        b[t.accountId] = (b[t.accountId] ?? 0) + t.amount;
      case TxType.transfer:
        b[t.accountId] = (b[t.accountId] ?? 0) - t.amount;
        if (t.toAccountId != null) {
          b[t.toAccountId!] = (b[t.toAccountId!] ?? 0) + (t.toAmount ?? t.amount);
        }
    }
  }
  return b;
}

DateTime _clampedMonth(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day > last ? last : day);
}

DateTime nextOccurrence(DateTime d, Frequency f, {int? anchor}) {
  switch (f) {
    case Frequency.daily:
      return DateTime(d.year, d.month, d.day + 1);
    case Frequency.weekly:
      return DateTime(d.year, d.month, d.day + 7);
    case Frequency.monthly:
      final first = DateTime(d.year, d.month + 1);
      return _clampedMonth(first.year, first.month, anchor ?? d.day);
    case Frequency.yearly:
      return _clampedMonth(d.year + 1, d.month, anchor ?? d.day);
  }
}

class MonthSummary {
  final double income;
  final double expense;
  final int count;
  final double avgDailyExpense;
  final Txn? biggestExpense;
  final double? expenseChange; // vs previous month, fraction (0.1 = +10%)

  const MonthSummary({
    required this.income,
    required this.expense,
    required this.count,
    required this.avgDailyExpense,
    required this.biggestExpense,
    required this.expenseChange,
  });

  double get net => income - expense;
  double get savingsRate => income <= 0 ? 0 : (income - expense) / income;
}

MonthSummary summarize(List<Txn> all, DateTime month, {DateTime? now}) {
  final m = inMonth(all, month);
  final income = sumOf(m, TxType.income);
  final expense = sumOf(m, TxType.expense);
  final today = now ?? DateTime.now();
  final days = sameMonth(month, today) ? today.day : daysInMonth(month);
  Txn? biggest;
  for (final t in m) {
    if (t.type == TxType.expense && (biggest == null || t.converted > biggest.converted)) {
      biggest = t;
    }
  }
  final prev = sumOf(inMonth(all, addMonths(month, -1)), TxType.expense);
  return MonthSummary(
    income: income,
    expense: expense,
    count: m.length,
    avgDailyExpense: days == 0 ? 0 : expense / days,
    biggestExpense: biggest,
    expenseChange: prev <= 0 ? null : (expense - prev) / prev,
  );
}

/// Parses user-typed amounts such as `1250.50`, `1,250.50`, `1.250,50`, `1.250` or `12,5`.
/// A single separator followed by exactly three digits is treated as a thousands separator.
double? parseAmount(String input) {
  final s = input.trim().replaceAll(RegExp(r'\s'), '');
  if (s.isEmpty) return null;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  if (lastDot < 0 && lastComma < 0) return double.tryParse(s);
  final sepIndex = lastDot > lastComma ? lastDot : lastComma;
  final sep = s[sepIndex];
  final count = sep.allMatches(s).length;
  final hasBoth = lastDot >= 0 && lastComma >= 0;
  final digitsAfter = s.length - sepIndex - 1;
  final intPart = s.substring(0, sepIndex);
  final thousandsOnly = !hasBoth &&
      (count > 1 || (digitsAfter == 3 && intPart.isNotEmpty && intPart != '0'));
  if (thousandsOnly) return double.tryParse(s.replaceAll(RegExp(r'[.,]'), ''));
  final whole = intPart.replaceAll(RegExp(r'[.,]'), '');
  final frac = s.substring(sepIndex + 1);
  return double.tryParse('${whole.isEmpty ? '0' : whole}.${frac.isEmpty ? '0' : frac}');
}
