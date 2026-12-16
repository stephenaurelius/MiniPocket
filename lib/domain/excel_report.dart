import 'dart:typed_data';

import '../core/xlsx.dart';
import '../data/models.dart';
import 'calc.dart';

class ReportLabels {
  final String Function(String key) tr;
  final String Function(String name) nm;
  const ReportLabels(this.tr, this.nm);
}

String _ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Builds an .xlsx report (summary, transactions, monthly trend, accounts) with native Excel charts.
Uint8List buildExcelReport({
  required List<Txn> txns,
  required List<Account> accounts,
  required List<Category> categories,
  required Map<int, double> balances,
  required String periodLabel,
  required String currencyCode,
  required ReportLabels l,
}) {
  final tr = l.tr;
  final catMap = {for (final c in categories) c.id!: c};
  final accMap = {for (final a in accounts) a.id!: a};
  String catName(int? id) => catMap[id] == null ? tr('uncategorized') : catLabel(l.nm, catMap[id]!, catMap);
  String accName(int? id) => accMap[id] == null ? '' : l.nm(accMap[id]!.name);

  final sorted = [...txns]..sort((a, b) => a.date.compareTo(b.date));
  final income = sumOf(sorted, TxType.income);
  final expense = sumOf(sorted, TxType.expense);

  // ---------------------------------------------------------------- Summary
  final sumName = tr('sheet_summary');
  final sumRef = XSheet(sumName, const []);
  final rows = <List<Object?>>[
    [XCell('MiniPocket — ${tr('report')}', XStyle.title)],
    [XCell(periodLabel, XStyle.bold)],
    [XCell('${tr('currency')}: $currencyCode')],
    [],
    [XCell(tr('metric'), XStyle.header), XCell(tr('value'), XStyle.header)],
    [tr('income'), XCell(income, XStyle.money)],
    [tr('expense'), XCell(expense, XStyle.money)],
    [XCell(tr('net'), XStyle.bold), XCell(income - expense, XStyle.moneyBold)],
    [tr('savings_rate'), XCell(income <= 0 ? 0.0 : (income - expense) / income, XStyle.percent)],
    [tr('transactions'), XCell(sorted.length, XStyle.integer)],
    [],
  ];
  final charts = <XChart>[];

  void categoryTable(TxType type, String title, String color) {
    final entries = byCategory(sorted, type).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) return;
    final total = entries.fold(0.0, (s, e) => s + e.value);
    final header = rows.length;
    rows.add([
      XCell(title, XStyle.header),
      XCell(tr('amount'), XStyle.header),
      XCell(tr('share'), XStyle.header),
    ]);
    for (final e in entries) {
      rows.add([
        catName(e.key == -1 ? null : e.key),
        XCell(e.value, XStyle.money),
        XCell(total == 0 ? 0.0 : e.value / total, XStyle.percent),
      ]);
    }
    final last = rows.length - 1;
    charts.add(XChart(
      type: XChartType.pie,
      title: title,
      catRef: sumRef.range(0, header + 1, 0, last),
      series: [XSeries(sumRef.cell(1, header), sumRef.range(1, header + 1, 1, last))],
      fromCol: 4,
      fromRow: type == TxType.expense ? 3 : 22,
      toCol: 12,
      toRow: type == TxType.expense ? 21 : 40,
    ));
    rows.add([]);
  }

  categoryTable(TxType.expense, tr('expense_by_category'), 'EF4444');
  categoryTable(TxType.income, tr('income_by_category'), '16A34A');

  final summary = XSheet(sumName, rows, colWidths: [30, 18, 12, 3], charts: charts);

  // ------------------------------------------------------------ Transactions
  final txRows = <List<Object?>>[
    [
      for (final h in ['date', 'type', 'category', 'account', 'to_account', 'amount', 'currency', 'original_amount', 'note'])
        XCell(tr(h), XStyle.header)
    ],
    for (final t in sorted)
      [
        XCell(t.date, XStyle.dateTime),
        tr(t.type.name),
        t.type == TxType.transfer ? '' : catName(t.categoryId),
        accName(t.accountId),
        accName(t.toAccountId),
        XCell(t.type == TxType.expense ? -t.converted : t.converted, XStyle.money),
        t.currency,
        XCell(t.type == TxType.expense ? -t.amount : t.amount, XStyle.money),
        t.note,
      ],
  ];
  final transactions = XSheet(tr('sheet_transactions'), txRows, colWidths: [18, 12, 22, 18, 18, 16, 10, 16, 36]);

  // ----------------------------------------------------------------- Monthly
  final monthlyName = tr('sheet_monthly');
  final monthlyRef = XSheet(monthlyName, const []);
  final months = <DateTime>[];
  if (sorted.isNotEmpty) {
    var m = monthStart(sorted.first.date);
    final end = monthStart(sorted.last.date);
    while (!m.isAfter(end)) {
      months.add(m);
      m = addMonths(m, 1);
    }
  }
  final mRows = <List<Object?>>[
    [
      XCell(tr('month'), XStyle.header),
      XCell(tr('income'), XStyle.header),
      XCell(tr('expense'), XStyle.header),
      XCell(tr('net'), XStyle.header),
    ],
    for (final m in months)
      () {
        final mt = inMonth(sorted, m);
        final i = sumOf(mt, TxType.income);
        final e = sumOf(mt, TxType.expense);
        return <Object?>[_ym(m), XCell(i, XStyle.money), XCell(e, XStyle.money), XCell(i - e, XStyle.money)];
      }(),
  ];
  final mCharts = <XChart>[];
  if (months.isNotEmpty) {
    final last = months.length;
    mCharts.add(XChart(
      type: XChartType.column,
      title: tr('income_vs_expense'),
      catRef: monthlyRef.range(0, 1, 0, last),
      series: [
        XSeries(monthlyRef.cell(1, 0), monthlyRef.range(1, 1, 1, last), color: '16A34A'),
        XSeries(monthlyRef.cell(2, 0), monthlyRef.range(2, 1, 2, last), color: 'EF4444'),
      ],
      fromCol: 5,
      fromRow: 1,
      toCol: 14,
      toRow: 19,
    ));
    mCharts.add(XChart(
      type: XChartType.line,
      title: tr('net_trend'),
      catRef: monthlyRef.range(0, 1, 0, last),
      series: [XSeries(monthlyRef.cell(3, 0), monthlyRef.range(3, 1, 3, last), color: '0F9D7A')],
      fromCol: 5,
      fromRow: 20,
      toCol: 14,
      toRow: 38,
    ));
  }
  final monthly = XSheet(monthlyName, mRows, colWidths: [14, 16, 16, 16], charts: mCharts);

  // ---------------------------------------------------------------- Accounts
  final accName0 = tr('sheet_accounts');
  final accRef = XSheet(accName0, const []);
  final aRows = <List<Object?>>[
    [XCell(tr('account'), XStyle.header), XCell(tr('type'), XStyle.header), XCell(tr('balance'), XStyle.header)],
    for (final a in accounts) [l.nm(a.name), tr('acctype_${a.type}'), XCell(balances[a.id] ?? 0.0, XStyle.money)],
    if (accounts.isNotEmpty)
      [
        XCell(tr('total'), XStyle.bold),
        '',
        XCell(accounts.fold<double>(0.0, (s, a) => s + (balances[a.id] ?? 0)), XStyle.moneyBold),
      ],
  ];
  final accountsSheet = XSheet(accName0, aRows, colWidths: [24, 14, 18], charts: [
    if (accounts.isNotEmpty)
      XChart(
        type: XChartType.bar,
        title: tr('balance_by_account'),
        catRef: accRef.range(0, 1, 0, accounts.length),
        series: [XSeries(accRef.cell(2, 0), accRef.range(2, 1, 2, accounts.length), color: '2563EB')],
        fromCol: 4,
        fromRow: 1,
        toCol: 12,
        toRow: 18,
      ),
  ]);

  return XWorkbook([summary, transactions, monthly, accountsSheet]).build();
}
