import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import 'add_txn.dart';
import 'budgets.dart';
import 'export.dart';
import 'recurring.dart';
import 'summary.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final all = ref.watch(txnsProvider).value ?? [];
    final month = ref.watch(selectedMonthProvider);
    final txns = ref.watch(monthTxnsProvider);
    final balances = ref.watch(baseBalancesProvider);
    final total = balances.values.fold(0.0, (a, b) => a + b);
    final income = sumOf(txns, TxType.income);
    final expense = sumOf(txns, TxType.expense);
    final cats = ref.watch(categoryMapProvider);
    final budgets = ref.watch(budgetsProvider).value ?? [];

    final spent = byCategory(txns, TxType.expense);
    final topCats = spent.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          const Text('MiniPocket'),
        ]),
        actions: const [HideAmountsButton(), MonthSwitcher(), SizedBox(width: 4)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          FadeIn(
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [cs.primary, Color.lerp(cs.primary, Colors.black, 0.35)!],
                ),
                boxShadow: [
                  BoxShadow(
                      color: cs.primary.withValues(alpha: 0.30),
                      blurRadius: 24,
                      offset: const Offset(0, 10)),
                ],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('total_balance'),
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: total),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(fmt.money(v),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(
                      child: _Flow(
                          icon: Icons.south_west_rounded,
                          label: context.tr('income'),
                          value: fmt.money(income))),
                  Expanded(
                      child: _Flow(
                          icon: Icons.north_east_rounded,
                          label: context.tr('expense'),
                          value: fmt.money(expense))),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          FadeIn(
            delay: 1,
            child: Row(children: [
              _Quick(Icons.pie_chart_rounded, context.tr('budgets'), const Color(0xFFF59E0B),
                  () => _push(context, const BudgetsPage())),
              _Quick(Icons.event_repeat_rounded, context.tr('recurring'), const Color(0xFF8B5CF6),
                  () => _push(context, const RecurringPage())),
              _Quick(Icons.summarize_rounded, context.tr('summary'), const Color(0xFF0EA5E9),
                  () => _push(context, const SummaryPage())),
              _Quick(Icons.file_download_rounded, context.tr('export'), const Color(0xFF16A34A),
                  () => _push(context, const ExportPage())),
            ]),
          ),
          SectionTitle(context.tr('last_7_days')),
          FadeIn(delay: 2, child: AppCard(child: SizedBox(height: 150, child: _WeekChart(all: all)))),
          if (topCats.isNotEmpty) ...[
            SectionTitle(context.tr('top_spending'), trailing: context.tr('see_all'),
                onTrailing: () => ref.read(tabProvider.notifier).set(2)),
            FadeIn(
              delay: 3,
              child: AppCard(
                child: Column(children: [
                  for (final e in topCats.take(4))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(children: [
                        CatAvatar(
                            icon: iconFor(cats[e.key]?.icon ?? 'more'),
                            color: Color(cats[e.key]?.color ?? 0xFF64748B),
                            size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                  child: Text(
                                      cats[e.key] == null
                                          ? context.tr('uncategorized')
                                          : catLabel(context.nm, cats[e.key]!, cats),
                                      style: const TextStyle(fontWeight: FontWeight.w600))),
                              Text(fmt.money(e.value),
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ]),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: expense == 0 ? 0 : e.value / expense),
                                duration: const Duration(milliseconds: 700),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, _) => LinearProgressIndicator(
                                  value: v,
                                  minHeight: 7,
                                  color: Color(cats[e.key]?.color ?? 0xFF64748B),
                                  backgroundColor: cs.surfaceContainerHighest,
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
          ],
          if (budgets.isNotEmpty) ...[
            SectionTitle(context.tr('budgets'),
                trailing: context.tr('see_all'), onTrailing: () => _push(context, const BudgetsPage())),
            FadeIn(delay: 4, child: BudgetOverview(month: month, limit: 3)),
          ],
          SectionTitle(context.tr('recent'),
              trailing: context.tr('see_all'), onTrailing: () => ref.read(tabProvider.notifier).set(1)),
          if (txns.isEmpty)
            AppCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: EmptyView(
                    icon: Icons.add_card_rounded,
                    title: context.tr('no_transactions'),
                    subtitle: context.tr('no_transactions_hint')),
              ),
            )
          else
            FadeIn(
              delay: 5,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (final t in txns.take(5)) TxnTile(t, showDate: true, onTap: () => showTxnDetail(context, t)),
                ]),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _push(context, const AddTxnPage()),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add')),
      ),
    );
  }
}

void _push(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

class _Flow extends StatelessWidget {
  const _Flow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: Colors.white, size: 16),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
        ]),
      ),
    ]);
  }
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            CatAvatar(icon: icon, color: color, size: 52),
            const SizedBox(height: 6),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

class _WeekChart extends ConsumerWidget {
  const _WeekChart({required this.all});
  final List<Txn> all;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final today = dayOnly(DateTime.now());
    final days = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
    final values = [
      for (final d in days)
        all.where((t) => t.type == TxType.expense && sameDay(t.date, d)).fold(0.0, (s, t) => s + t.converted)
    ];
    final maxV = values.fold(0.0, (a, b) => a > b ? a : b);
    return BarChart(
      BarChartData(
        maxY: maxV == 0 ? 1 : maxV * 1.2,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(fmt.weekdayShort(days[v.toInt()]),
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (g, gi, r, ri) => BarTooltipItem(
                fmt.money(r.toY), const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ),
        barGroups: [
          for (var i = 0; i < 7; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: values[i],
                width: 18,
                color: i == 6 ? cs.primary : cs.primary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(6),
              ),
            ]),
        ],
      ),
      duration: const Duration(milliseconds: 500),
    );
  }
}
