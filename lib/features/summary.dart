import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import 'export.dart';

class SummaryPage extends ConsumerWidget {
  const SummaryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final all = ref.watch(txnsProvider).value ?? [];
    final month = ref.watch(selectedMonthProvider);
    final cats = ref.watch(categoryMapProvider);
    final s = summarize(all, month);
    final txns = inMonth(all, month);
    final top = byCategory(txns, TxType.expense).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    String catName(int? id) => cats[id] == null ? context.tr('uncategorized') : catLabel(context.nm, cats[id]!, cats);

    String shareText() {
      final b = StringBuffer()
        ..writeln('MiniPocket — ${fmt.month(month)}')
        ..writeln('${context.tr('income')}: ${fmt.money(s.income)}')
        ..writeln('${context.tr('expense')}: ${fmt.money(s.expense)}')
        ..writeln('${context.tr('net')}: ${fmt.money(s.net)}')
        ..writeln('${context.tr('savings_rate')}: ${percent(s.savingsRate)}');
      if (top.isNotEmpty) {
        b.writeln('\n${context.tr('top_spending')}:');
        for (final e in top.take(5)) {
          b.writeln('• ${catName(e.key == -1 ? null : e.key)}: ${fmt.money(e.value)}');
        }
      }
      return b.toString();
    }

    // History: months that have data, newest first.
    final months = <DateTime>{for (final t in all) monthStart(t.date)}.toList()
      ..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('summary')),
        actions: [
          const MonthSwitcher(),
          IconButton(
            tooltip: context.tr('share'),
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => SharePlus.instance.share(ShareParams(text: shareText())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          FadeIn(
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(colors: [
                  s.net >= 0 ? cs.primary : kExpense,
                  Color.lerp(s.net >= 0 ? cs.primary : kExpense, Colors.black, 0.35)!,
                ]),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('net_this_month'),
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(fmt.money(s.net),
                        style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800))),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _Mini(context.tr('income'), fmt.money(s.income))),
                  Expanded(child: _Mini(context.tr('expense'), fmt.money(s.expense))),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.9,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              _Tile(Icons.savings_rounded, context.tr('savings_rate'), percent(s.savingsRate), kIncome),
              _Tile(Icons.today_rounded, context.tr('avg_daily'), fmt.money(s.avgDailyExpense), const Color(0xFFF59E0B)),
              _Tile(
                  s.expenseChange != null && s.expenseChange! > 0
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  context.tr('vs_last_month'),
                  s.expenseChange == null
                      ? '—'
                      : '${s.expenseChange! > 0 ? '+' : ''}${percent(s.expenseChange!, digits: 1)}',
                  s.expenseChange != null && s.expenseChange! > 0 ? kExpense : kIncome),
              _Tile(Icons.receipt_long_rounded, context.tr('transactions'), '${s.count}', kTransfer),
            ],
          ),
          if (s.biggestExpense != null) ...[
            SectionTitle(context.tr('biggest_expense')),
            Card(
              clipBehavior: Clip.antiAlias,
              child: TxnTile(s.biggestExpense!, showDate: true),
            ),
          ],
          if (top.isNotEmpty) ...[
            SectionTitle(context.tr('top_spending')),
            AppCard(
              child: Column(children: [
                for (final e in top.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      CatAvatar(
                          icon: iconFor(cats[e.key]?.icon ?? 'more'),
                          color: Color(cats[e.key]?.color ?? 0xFF64748B),
                          size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(catName(e.key == -1 ? null : e.key),
                              style: const TextStyle(fontWeight: FontWeight.w600))),
                      Text(fmt.money(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ]),
            ),
          ],
          SectionTitle(context.tr('month_history')),
          if (months.isEmpty)
            AppCard(child: Center(child: Text(context.tr('no_data'))))
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final m in months)
                  Builder(builder: (_) {
                    final mt = inMonth(all, m);
                    final inc = sumOf(mt, TxType.income);
                    final exp = sumOf(mt, TxType.expense);
                    return ListTile(
                      selected: sameMonth(m, month),
                      selectedTileColor: cs.primary.withValues(alpha: 0.08),
                      onTap: () => ref.read(selectedMonthProvider.notifier).set(m),
                      title: Text(fmt.month(m), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('+${fmt.compact(inc)}   -${fmt.compact(exp)}'),
                      trailing: Text(fmt.money(inc - exp),
                          style: TextStyle(fontWeight: FontWeight.w800, color: inc - exp >= 0 ? kIncome : kExpense)),
                    );
                  }),
              ]),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExportPage())),
            icon: const Icon(Icons.file_download_rounded),
            label: Text(context.tr('export_excel')),
          ),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        CatAvatar(icon: icon, color: color, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          ]),
        ),
      ]),
    );
  }
}
