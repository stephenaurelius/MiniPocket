import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minipocket/data/notif_parser.dart';
import 'package:minipocket/core/strings_en.dart';
import 'package:minipocket/core/strings_id.dart';
import 'package:minipocket/core/xlsx.dart';
import 'package:minipocket/core/money.dart';
import 'package:minipocket/data/mmbak.dart';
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

  group('bank notifications', () {
    test('BCA mobile financial diary', () {
      final e = parseBankNotification('1', 'BCA mobile', 'Financial Diary: Pengeluaran sebesar IDR 10,000.00 di kategori Transfer Rekening.', DateTime(2026));
      expect(e!.type, TxType.expense);
      expect(e.amount, 10000);
      final i = parseBankNotification('2', 'BCA mobile', 'Financial Diary: Pemasukan sebesar IDR 202,500.00 dari ****HEN di kategori Transfer Rekening.', DateTime(2026));
      expect(i!.type, TxType.income);
      expect(i.amount, 202500);
    });
    final t = DateTime(2026, 12, 17);
    test('income and expense are detected with Indonesian amounts', () {
      final inc = parseBankNotification('1', 'myBCA', 'Dana masuk Rp1.500.000,00 dari BUDI', t)!;
      expect(inc.type, TxType.income);
      expect(inc.amount, 1500000);
      final exp = parseBankNotification('2', 'Pembayaran berhasil', 'QRIS Rp 25.000 di Kopi Kenangan.', t)!;
      expect(exp.type, TxType.expense);
      expect(exp.amount, 25000);
    });
    test('non-money notifications are ignored', () {
      expect(parseBankNotification('3', 'BCA', 'Kode OTP Rp 10.000', t), isNull);
      expect(parseBankNotification('4', 'BCA', 'Update aplikasi tersedia', t), isNull);
    });
  });

  group('mmbak import', () {
    test('maps accounts, currencies, categories and transfers', () {
      final plan = planMmbak({
        'CURRENCY': [
          {'uid': 'c1', 'ISO': 'IDR', 'RATE': 1, 'IS_MAIN_CURRENCY': 1, 'IS_DEL': 0},
          {'uid': 'c2', 'ISO': 'USD', 'RATE': 15000, 'IS_MAIN_CURRENCY': 0, 'IS_DEL': 0},
        ],
        'ASSETGROUP': [
          {'uid': 'g1', 'ACC_GROUP_NAME': 'Cash', 'TYPE': 11},
          {'uid': 'g2', 'ACC_GROUP_NAME': 'Bank', 'TYPE': 1},
        ],
        'ASSETS': [
          {'uid': 'a1', 'NIC_NAME': 'Dollar', 'groupUid': 'g1', 'currencyUid': 'c2', 'IS_DEL': 0},
          {'uid': 'a2', 'NIC_NAME': 'BCA', 'groupUid': 'g2', 'currencyUid': 'c1', 'IS_DEL': 0},
        ],
        'ZCATEGORY': [
          {'uid': 'k1', 'NAME': 'Food', 'TYPE': 1, 'pUid': '0', 'C_IS_DEL': 0},
        ],
        'INOUTCOME': [
          {
            'uid': 't1', 'assetUid': 'a2', 'ctgUid': 'k1', 'toAssetUid': '', 'DO_TYPE': '1',
            'ZMONEY': 50000, 'AMOUNT_ACCOUNT': 50000, 'ZDATE': 1700000000, 'WDATE': '2023-11-14 10:00:00',
            'ZCONTENT': 'lunch', 'IS_DEL': 0,
          },
        ],
      });
      expect(plan.mainCurrency, 'IDR');
      expect(plan.accounts.map((a) => a.currency).toSet(), {'USD', 'IDR'});
      expect(plan.accounts.firstWhere((a) => a.name == 'Dollar').type, 'cash');
      expect(plan.txns.single.type, TxType.expense);
      expect(plan.txns.single.amount, 50000);
    });

    test('subcategories keep their parent link and deleted unused ones are dropped', () {
      final plan = planMmbak({
        'ASSETS': [],
        'INOUTCOME': [
          {'uid': 'x', 'assetUid': 'none', 'ctgUid': 's1', 'DO_TYPE': '1', 'IS_DEL': 0},
        ],
        'ZCATEGORY': [
          {'uid': 'p', 'NAME': 'Food', 'TYPE': 1, 'pUid': '0'},
          {'uid': 's1', 'NAME': 'Lunch', 'TYPE': 1, 'pUid': 'p'},
          {'uid': 's2', 'NAME': 'Dinner', 'TYPE': 1, 'pUid': 'p'},
          {'uid': 's3', 'NAME': 'Old', 'TYPE': 1, 'pUid': 'p', 'C_IS_DEL': 1},
        ],
      });
      expect(plan.categories.map((c) => c.name), ['Food', 'Lunch', 'Dinner']);
      expect(plan.categories.map((c) => c.parentUid), [null, 'p', 'p']);
    });

    test('hidden accounts are skipped and transfers to them become plain entries', () {
      final plan = planMmbak({
        'ASSETS': [
          {'uid': 'a', 'NIC_NAME': 'Visible', 'groupUid': 'g', 'ZDATA': '0'},
          {'uid': 'h', 'NIC_NAME': 'Old', 'groupUid': 'g', 'ZDATA': '1'},
        ],
        'INOUTCOME': [
          {'uid': '1', 'assetUid': 'a', 'toAssetUid': 'h', 'DO_TYPE': '3', 'ZMONEY': '100', 'AMOUNT_ACCOUNT': 100.0, 'ZDATE': '1700000000000', 'txUidTrans': 't'},
          {'uid': '2', 'assetUid': 'h', 'toAssetUid': 'a', 'DO_TYPE': '4', 'ZMONEY': '100', 'AMOUNT_ACCOUNT': 100.0, 'ZDATE': '1700000000000', 'txUidTrans': 't'},
          {'uid': '3', 'assetUid': 'h', 'ctgUid': '', 'DO_TYPE': '1', 'ZMONEY': '5', 'AMOUNT_ACCOUNT': 5.0, 'ZDATE': '1700000000000'},
        ],
      });
      expect(plan.accounts.map((a) => a.name), ['Visible']);
      expect(plan.txns.single.type, TxType.expense);
      expect(plan.txns.single.amount, 100);
    });

    test('rateBetween converts through USD rates', () {
      expect(rateBetween('USD', 'USD', {}, 'USD'), 1);
      expect(rateBetween('', 'USD', {}, 'USD'), 1);
      final r = rateBetween('USD', 'IDR', {'IDR': 0.0001}, 'IDR');
      expect(r, closeTo(10000, 1e-6));
    });
  });
}
