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
import '../widgets/pickers.dart';

Color budgetColor(double ratio) =>
    ratio >= 1 ? kExpense : (ratio >= 0.8 ? const Color(0xFFF59E0B) : kIncome);

class BudgetOverview extends ConsumerWidget {
  const BudgetOverview({super.key, required this.month, this.limit, this.editable = false});
  final DateTime month;
  final int? limit;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = [...(ref.watch(budgetsProvider).value ?? <Budget>[])];
    budgets.sort((a, b) => (a.categoryId == null ? 0 : 1).compareTo(b.categoryId == null ? 0 : 1));
    final txns = inMonth(ref.watch(txnsProvider).value ?? [], month);
    final spent = byCategory(txns, TxType.expense);
    final totalSpent = sumOf(txns, TxType.expense);
    final cats = ref.watch(categoryMapProvider);
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final shown = limit == null ? budgets : budgets.take(limit!).toList();

    return Column(children: [
      for (var i = 0; i < shown.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Builder(builder: (_) {
            final b = shown[i];
            final cat = cats[b.categoryId];
            final s = b.categoryId == null
                ? totalSpent
                : (spent[b.categoryId] ?? 0) +
                    cats.values.where((c) => c.parentId == b.categoryId).fold<double>(0, (a, c) => a + (spent[c.id] ?? 0));
            final ratio = b.amount <= 0 ? 0.0 : s / b.amount;
            final color = budgetColor(ratio);
            final remaining = b.amount - s;
            return AppCard(
              onTap: editable ? () => showBudgetEditor(context, edit: b) : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CatAvatar(
                    icon: b.categoryId == null ? Icons.account_balance_wallet_rounded : iconFor(cat?.icon ?? 'more'),
                    color: b.categoryId == null ? cs.primary : Color(cat?.color ?? 0xFF64748B),
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.categoryId == null ? context.tr('overall_budget') : cat == null ? '?' : catLabel(context.nm, cat, cats),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${fmt.money(s)} / ${fmt.money(b.amount)}',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                  Text(percent(ratio),
                      style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16)),
                ]),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: ratio.clamp(0, 1).toDouble()),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                        value: v, minHeight: 9, color: color, backgroundColor: cs.surfaceContainerHighest),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  remaining >= 0
                      ? context.tr('left', {'v': fmt.money(remaining)})
                      : context.tr('over_by', {'v': fmt.money(-remaining)}),
                  style: TextStyle(fontSize: 12.5, color: remaining >= 0 ? cs.onSurfaceVariant : kExpense, fontWeight: FontWeight.w600),
                ),
              ]),
            );
          }),
        ),
    ]);
  }
}

class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final budgets = ref.watch(budgetsProvider).value ?? [];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('budgets')), actions: const [MonthSwitcher()]),
      body: budgets.isEmpty
          ? EmptyView(
              icon: Icons.pie_chart_rounded,
              title: context.tr('no_budgets'),
              subtitle: context.tr('no_budgets_hint'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [BudgetOverview(month: month, editable: true)],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showBudgetEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add_budget')),
      ),
    );
  }
}

Future<void> showBudgetEditor(BuildContext context, {Budget? edit}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BudgetEditor(edit: edit),
    );

class _BudgetEditor extends ConsumerStatefulWidget {
  const _BudgetEditor({this.edit});
  final Budget? edit;
  @override
  ConsumerState<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<_BudgetEditor> {
  final amount = TextEditingController();
  int? categoryId;
  bool overall = false;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      amount.text = e.amount.toStringAsFixed(e.amount == e.amount.roundToDouble() ? 0 : 2);
      categoryId = e.categoryId;
      overall = e.categoryId == null;
    }
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final budgets = ref.watch(budgetsProvider).value ?? [];
    final used = budgets.map((b) => b.categoryId).toSet();
    final hasOverall = used.contains(null);
    final editing = widget.edit != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr(editing ? 'edit_budget' : 'add_budget'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters,
            decoration: InputDecoration(
                labelText: context.tr('monthly_limit'), prefixText: '${fmt.currency.symbol} '),
          ),
          if (!editing) ...[
            const SizedBox(height: 14),
            if (!hasOverall)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('overall_budget')),
                value: overall,
                onChanged: (v) => setState(() {
                  overall = v;
                  if (v) categoryId = null;
                }),
              ),
            if (!overall) ...[
              Text(context.tr('category'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Builder(builder: (_) {
                final cats = (ref.watch(categoriesProvider).value ?? [])
                    .where((c) => c.type == TxType.expense && !used.contains(c.id))
                    .toList();
                return Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final c in cats)
                    ChoiceChip(
                      avatar: Icon(iconFor(c.icon), size: 16, color: Color(c.color)),
                      label: Text(catLabel(context.nm, c, ref.watch(categoryMapProvider))),
                      selected: categoryId == c.id,
                      onSelected: (_) => setState(() => categoryId = c.id),
                    ),
                ]);
              }),
            ],
          ],
          const SizedBox(height: 20),
          Row(children: [
            if (editing)
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: kExpense,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  onPressed: () async {
                    await ref.read(opsProvider).deleteBudget(widget.edit!.id!);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(context.tr('delete')),
                ),
              ),
            if (editing) const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () async {
                  final v = parseAmount(amount.text);
                  if (v == null || v <= 0) {
                    snack(context, context.tr('err_amount'));
                    return;
                  }
                  if (!editing && !overall && categoryId == null) {
                    snack(context, context.tr('err_category'));
                    return;
                  }
                  await ref.read(opsProvider).saveBudget(
                      Budget(id: widget.edit?.id, categoryId: editing ? widget.edit!.categoryId : (overall ? null : categoryId), amount: v));
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(context.tr('save')),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
