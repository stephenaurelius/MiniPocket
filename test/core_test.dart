import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minipocket/core/strings_en.dart';
import 'package:minipocket/core/strings_id.dart';
import 'package:minipocket/core/xlsx.dart';
import 'package:minipocket/data/models.dart';
import 'package:minipocket/domain/calc.dart';
import 'package:minipocket/domain/excel_report.dart';

Txn tx(TxType t, double a, int acc, DateTime d, {int? to, int? cat}) =>
    Txn(type: t, amount: a, accountId: acc, toAccountId: to, categoryId: cat, date: d);

void main() {
  group('parseAmount', () {
    test('plain and decimal', () {
      expect(parseAmount('12'), 12);
      expect(parseAmount('12.5'), 12.5);
      expect(parseAmount('12,5'), 12.5);
    });
    test('thousand separators', () {
      expect(parseAmount('1.500'), 1500);
      expect(parseAmount('1,500,000'), 1500000);
      expect(parseAmount('1.234,56'), 1234.56);
    });
    test('invalid', () {
      expect(parseAmount(''), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });

  test('nextOccurrence clamps month end and keeps anchor', () {
    final jan31 = DateTime(2025, 1, 31);
    final feb = nextOccurrence(jan31, Frequency.monthly, anchor: 31);
    expect(feb, DateTime(2025, 2, 28));
    expect(nextOccurrence(feb, Frequency.monthly, anchor: 31), DateTime(2025, 3, 31));
    expect(nextOccurrence(DateTime(2025, 1, 1), Frequency.weekly), DateTime(2025, 1, 8));
    expect(nextOccurrence(DateTime(2024, 2, 29), Frequency.yearly, anchor: 29), DateTime(2025, 2, 28));
  });

  test('account balances and summary', () {
    final accounts = [
      const Account(id: 1, name: 'a', type: 'cash', initial: 100, color: 0, icon: 'cash'),
      const Account(id: 2, name: 'b', type: 'bank', initial: 0, color: 0, icon: 'bank'),
    ];
    final d = DateTime(2025, 3, 10);
    final txns = [
      tx(TxType.income, 1000, 2, d),
      tx(TxType.expense, 250, 1, d, cat: 5),
      tx(TxType.transfer, 300, 2, d, to: 1),
      tx(TxType.expense, 50, 1, DateTime(2025, 2, 10), cat: 5),
    ];
    final b = accountBalances(accounts, txns);
    expect(b[1], 100 - 250 + 300 - 50);
    expect(b[2], 1000 - 300);

    final s = summarize(txns, DateTime(2025, 3), now: DateTime(2025, 4, 1));
    expect(s.income, 1000);
    expect(s.expense, 250);
    expect(s.net, 750);
    expect(s.savingsRate, 0.75);
    expect(s.expenseChange, closeTo(4.0, 1e-9));
    expect(byCategory(inMonth(txns, DateTime(2025, 3)), TxType.expense)[5], 250);
  });

  test('xlsx contains sheets, drawings and charts', () {
    final bytes = buildExcelReport(
      txns: [tx(TxType.expense, 10, 1, DateTime(2025, 3, 1), cat: 1), tx(TxType.income, 50, 1, DateTime(2025, 4, 1), cat: 2)],
      accounts: [const Account(id: 1, name: 'acc.cash', type: 'cash', initial: 0, color: 0, icon: 'cash')],
      categories: [
        const Category(id: 1, name: 'cat.food', type: TxType.expense, icon: 'restaurant', color: 0),
        const Category(id: 2, name: 'cat.salary', type: TxType.income, icon: 'salary', color: 0),
      ],
      balances: {1: 40},
      periodLabel: 'All',
      currencyCode: 'USD',
      l: ReportLabels((k) => stringsEn[k] ?? k, (n) => stringsEn[n] ?? n),
    );
    final ar = ZipDecoder().decodeBytes(bytes);
    final names = ar.files.map((f) => f.name).toSet();
    expect(names, containsAll(['[Content_Types].xml', 'xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet1.xml']));
    expect(names.where((n) => n.startsWith('xl/charts/chart')).length, greaterThanOrEqualTo(4));
    final wb = utf8.decode(ar.files.firstWhere((f) => f.name == 'xl/workbook.xml').content);
    expect(wb, contains('Summary'));
    expect(XWorkbook.col(27), 'AB');
  });

  test('en and id translations have identical keys and placeholders', () {
    expect(stringsId.keys.toSet(), stringsEn.keys.toSet());
    final ph = RegExp(r'\{\w+\}');
    stringsEn.forEach((k, v) {
      expect(ph.allMatches(stringsId[k]!).map((m) => m[0]).toSet(), ph.allMatches(v).map((m) => m[0]).toSet(), reason: k);
    });
  });
}
