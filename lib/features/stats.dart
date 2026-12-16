import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../state/providers.dart';
import '../widgets/common.dart';

class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});
  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  bool yearMode = false;
  TxType type = TxType.expense;
  int touched = -1;

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final all = ref.watch(txnsProvider).value ?? [];
    final month = ref.watch(selectedMonthProvider);
    final cats = ref.watch(categoryMapProvider);

    final period = yearMode ? inYear(all, month.year) : inMonth(all, month);
    final byCat = byCategory(period, type).entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = byCat.fold(0.0, (s, e) => s + e.value);
    final income = sumOf(period, TxType.income);
    final expense = sumOf(period, TxType.expense);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('statistics')),
        actions: [
          if (yearMode)
            Row(children: [
              IconButton(
                  onPressed: () => ref.read(selectedMonthProvider.notifier).set(DateTime(month.year - 1, month.month)),
                  icon: const Icon(Icons.chevron_left_rounded)),
              Text('${month.year}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              IconButton(
                  onPressed: () => ref.read(selectedMonthProvider.notifier).set(DateTime(month.year + 1, month.month)),
                  icon: const Icon(Icons.chevron_right_rounded)),
            ])
          else
            const MonthSwitcher(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Row(children: [
            Expanded(
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(context.tr('monthly'))),
                  ButtonSegment(value: true, label: Text(context.tr('yearly'))),
                ],
                selected: {yearMode},
                onSelectionChanged: (s) => setState(() {
                  yearMode = s.first;
                  touched = -1;
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SegmentedButton<TxType>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: TxType.expense, label: Text(context.tr('expense'))),
                  ButtonSegment(value: TxType.income, label: Text(context.tr('income'))),
                ],
                selected: {type},
                onSelectionChanged: (s) => setState(() {
                  type = s.first;
                  touched = -1;
                }),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _Stat(context.tr('income'), fmt.money(income), kIncome)),
            const SizedBox(width: 10),
            Expanded(child: _Stat(context.tr('expense'), fmt.money(expense), kExpense)),
            const SizedBox(width: 10),
            Expanded(child: _Stat(context.tr('net'), fmt.money(income - expense), cs.primary)),
          ]),
          SectionTitle(context.tr(type == TxType.expense ? 'expense_by_category' : 'income_by_category')),
          AppCard(
            child: byCat.isEmpty
                ? SizedBox(
                    height: 160,
                    child: EmptyView(icon: Icons.donut_large_rounded, title: context.tr('no_data')))
                : Column(children: [
                    SizedBox(
                      height: 220,
                      child: Stack(alignment: Alignment.center, children: [
                        PieChart(
                          PieChartData(
                            sectionsSpace: 3,
                            centerSpaceRadius: 70,
                            pieTouchData: PieTouchData(touchCallback: (e, r) {
                              final i = r?.touchedSection?.touchedSectionIndex ?? -1;
                              if (e.isInterestedForInteractions && i != touched) {
                                setState(() => touched = i);
                              }
                            }),
                            sections: [
                              for (var i = 0; i < byCat.length; i++)
                                PieChartSectionData(
                                  value: byCat[i].value,
                                  color: Color(cats[byCat[i].key]?.color ?? 0xFF64748B),
                                  radius: i == touched ? 36 : 28,
                                  showTitle: false,
                                ),
                            ],
                          ),
                          duration: const Duration(milliseconds: 400),
                        ),
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                              touched >= 0 && touched < byCat.length
                                  ? (cats[byCat[touched].key] == null
                                      ? context.tr('uncategorized')
                                      : catLabel(context.nm, cats[byCat[touched].key]!, cats))
                                  : context.tr('total'),
                              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text(
                              fmt.compact(touched >= 0 && touched < byCat.length ? byCat[touched].value : total),
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    for (final e in byCat)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          CatAvatar(
                              icon: iconFor(cats[e.key]?.icon ?? 'more'),
                              color: Color(cats[e.key]?.color ?? 0xFF64748B),
                              size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(
                                  cats[e.key] == null ? context.tr('uncategorized') : catLabel(context.nm, cats[e.key]!, cats),
                                  style: const TextStyle(fontWeight: FontWeight.w600))),
                          Text(percent(total == 0 ? 0 : e.value / total, digits: 1),
                              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                          const SizedBox(width: 12),
                          Text(fmt.money(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                      ),
                  ]),
          ),
          SectionTitle(context.tr('income_vs_expense')),
          AppCard(
            child: Column(children: [
              SizedBox(height: 220, child: _TrendBars(all: all, month: month, year: yearMode)),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const ColorDot(kIncome),
                const SizedBox(width: 6),
                Text(context.tr('income')),
                const SizedBox(width: 18),
                const ColorDot(kExpense),
                const SizedBox(width: 6),
                Text(context.tr('expense')),
              ]),
            ]),
          ),
          SectionTitle(context.tr(yearMode ? 'monthly_trend' : 'daily_trend')),
          AppCard(
            child: SizedBox(
                height: 200,
                child: _TrendLine(all: all, month: month, year: yearMode, type: type)),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          const SizedBox(height: 2),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: color))),
        ]),
      );
}

class _TrendBars extends ConsumerWidget {
  const _TrendBars({required this.all, required this.month, required this.year});
  final List<Txn> all;
  final DateTime month;
  final bool year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final months = year
        ? [for (var i = 1; i <= 12; i++) DateTime(month.year, i)]
        : [for (var i = 5; i >= 0; i--) addMonths(month, -i)];
    final inc = [for (final m in months) sumOf(inMonth(all, m), TxType.income)];
    final exp = [for (final m in months) sumOf(inMonth(all, m), TxType.expense)];
    final maxV = [...inc, ...exp].fold(0.0, (a, b) => a > b ? a : b);
    return BarChart(
      BarChartData(
        maxY: maxV == 0 ? 1 : maxV * 1.15,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 0.7)),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 46,
              getTitlesWidget: (v, meta) => v == meta.max
                  ? const SizedBox()
                  : Text(fmt.compact(v), style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(fmt.monthShort(months[v.toInt()]),
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (g, gi, r, ri) => BarTooltipItem(
                fmt.money(r.toY), const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(x: i, barsSpace: 2, barRods: [
              BarChartRodData(
                  toY: inc[i],
                  color: kIncome,
                  width: year ? 6 : 12,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
              BarChartRodData(
                  toY: exp[i],
                  color: kExpense,
                  width: year ? 6 : 12,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
            ]),
        ],
      ),
      duration: const Duration(milliseconds: 500),
    );
  }
}

class _TrendLine extends ConsumerWidget {
  const _TrendLine({required this.all, required this.month, required this.year, required this.type});
  final List<Txn> all;
  final DateTime month;
  final bool year;
  final TxType type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final color = typeColor(type);
    final List<double> values;
    if (year) {
      values = [for (var i = 1; i <= 12; i++) sumOf(inMonth(all, DateTime(month.year, i)), type)];
    } else {
      final d = byDay(inMonth(all, month), type);
      values = [for (var i = 1; i <= daysInMonth(month); i++) d[i] ?? 0];
    }
    final maxV = values.fold(0.0, (a, b) => a > b ? a : b);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxV == 0 ? 1 : maxV * 1.2,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.5), strokeWidth: 0.7)),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 46,
              getTitlesWidget: (v, meta) => v == meta.max
                  ? const SizedBox()
                  : Text(fmt.compact(v), style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: year ? 1 : 5,
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(year ? fmt.monthShort(DateTime(month.year, v.toInt() + 1)) : '${v.toInt() + 1}',
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(fmt.money(s.y),
                    const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i])],
            isCurved: true,
            curveSmoothness: 0.25,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 3,
            dotData: FlDotData(show: year),
            belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.12)),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 500),
    );
  }
}
