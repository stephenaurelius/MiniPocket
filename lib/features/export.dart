import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/i18n.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../domain/excel_report.dart';
import '../state/providers.dart';
import '../widgets/common.dart';

enum _Range { month, year, all, custom }

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key});
  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  _Range range = _Range.month;
  DateTimeRange? custom;
  bool busy = false;

  Future<void> _export() async {
    final fmt = ref.read(fmtProvider);
    final settings = ref.read(settingsProvider);
    final month = ref.read(selectedMonthProvider);
    final all = ref.read(txnsProvider).value ?? <Txn>[];
    final accounts = ref.read(accountsProvider).value ?? <Account>[];
    final cats = ref.read(categoriesProvider).value ?? <Category>[];
    final balances = ref.read(baseBalancesProvider);
    final l10n = L10n.of(context);

    late List<Txn> data;
    late String label;
    switch (range) {
      case _Range.month:
        data = inMonth(all, month);
        label = fmt.month(month);
      case _Range.year:
        data = inYear(all, month.year);
        label = '${month.year}';
      case _Range.all:
        data = all;
        label = context.tr('all_time');
      case _Range.custom:
        final r = custom;
        if (r == null) return;
        final end = r.end.add(const Duration(days: 1));
        data = all.where((t) => !t.date.isBefore(r.start) && t.date.isBefore(end)).toList();
        label = '${fmt.date(r.start)} – ${fmt.date(r.end)}';
    }
    setState(() => busy = true);
    try {
      final bytes = buildExcelReport(
        txns: data,
        accounts: accounts,
        categories: cats,
        balances: balances,
        periodLabel: label,
        currencyCode: settings.currency,
        l: ReportLabels(l10n.t, l10n.name),
      );
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File('${dir.path}/MiniPocket_report_$stamp.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile(file.path,
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
        ],
        subject: 'MiniPocket $label',
      ));
    } catch (e) {
      if (mounted) snack(context, '${context.tr('export_failed')}: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final month = ref.watch(selectedMonthProvider);
    final cs = Theme.of(context).colorScheme;
    final labels = {
      _Range.month: '${context.tr('this_month')} (${fmt.month(month)})',
      _Range.year: '${context.tr('this_year')} (${month.year})',
      _Range.all: context.tr('all_time'),
      _Range.custom: custom == null
          ? context.tr('custom_range')
          : '${fmt.date(custom!.start)} – ${fmt.date(custom!.end)}',
    };
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('export_excel'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FadeIn(
          child: AppCard(
            child: Row(children: [
              Icon(Icons.table_chart_rounded, size: 40, color: cs.primary),
              const SizedBox(width: 14),
              Expanded(child: Text(context.tr('export_desc'))),
            ]),
          ),
        ),
        SectionTitle(context.tr('export_range')),
        Card(
          child: RadioGroup<_Range>(
            groupValue: range,
            onChanged: (v) async {
              if (v == _Range.custom) {
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  initialDateRange: custom,
                );
                if (r == null) return;
                setState(() {
                  custom = r;
                  range = v!;
                });
              } else {
                setState(() => range = v!);
              }
            },
            child: Column(children: [
              for (final r in _Range.values)
                RadioListTile<_Range>(
                  value: r,
                  title: Text(labels[r]!),
                  onFocusChange: null,
                ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy || (range == _Range.custom && custom == null) ? null : _export,
          icon: busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.file_download_rounded),
          label: Text(context.tr('export_share')),
        ),
      ]),
    );
  }
}
