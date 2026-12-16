import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import 'add_txn.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key, this.accountId, this.standalone = false});
  final int? accountId;
  final bool standalone;

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  bool calendar = false;
  bool searching = false;
  final search = TextEditingController();
  TxType? typeFilter;
  int? accountFilter;
  int? categoryFilter;
  DateTime selectedDay = DateTime.now();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool get hasFilter => typeFilter != null || accountFilter != null || categoryFilter != null;

  List<Txn> filtered(List<Txn> source) {
    final q = search.text.trim().toLowerCase();
    final cats = ref.read(categoryMapProvider);
    final accId = widget.accountId ?? accountFilter;
    return source.where((t) {
      if (typeFilter != null && t.type != typeFilter) return false;
      if (accId != null && t.accountId != accId && t.toAccountId != accId) return false;
      if (categoryFilter != null && t.categoryId != categoryFilter) return false;
      if (q.isNotEmpty) {
        final c = cats[t.categoryId];
        final hay = '${t.note} ${c == null ? '' : catLabel(context.nm, c, cats)} ${t.amount}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Future<void> openFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final cats = ref.read(categoriesProvider).value ?? [];
    final allCats = ref.read(categoryMapProvider);
        final accs = ref.read(accountsProvider).value ?? [];
        void both(VoidCallback f) {
          setState(f);
          set(() {});
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(ctx.tr('filters'),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                TextButton(
                    onPressed: () => both(() {
                          typeFilter = null;
                          accountFilter = null;
                          categoryFilter = null;
                        }),
                    child: Text(ctx.tr('clear'))),
              ]),
              const SizedBox(height: 8),
              Text(ctx.tr('type'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Wrap(spacing: 8, children: [
                for (final t in TxType.values)
                  ChoiceChip(
                    label: Text(ctx.tr(t.name)),
                    selected: typeFilter == t,
                    onSelected: (s) => both(() => typeFilter = s ? t : null),
                  ),
              ]),
              if (widget.accountId == null) ...[
                const SizedBox(height: 14),
                Text(ctx.tr('account'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Wrap(spacing: 8, children: [
                  for (final a in accs)
                    ChoiceChip(
                      label: Text(ctx.nm(a.name)),
                      selected: accountFilter == a.id,
                      onSelected: (s) => both(() => accountFilter = s ? a.id : null),
                    ),
                ]),
              ],
              const SizedBox(height: 14),
              Text(ctx.tr('category'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Wrap(spacing: 8, children: [
                for (final c in cats)
                  ChoiceChip(
                    label: Text(catLabel(ctx.nm, c, allCats)),
                    selected: categoryFilter == c.id,
                    onSelected: (s) => both(() => categoryFilter = s ? c.id : null),
                  ),
              ]),
              const SizedBox(height: 20),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('apply'))),
            ]),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final month = ref.watch(selectedMonthProvider);
    final all = ref.watch(txnsProvider).value ?? [];
    final searchingAll = search.text.trim().isNotEmpty;
    final base = searchingAll ? all : inMonth(all, month);
    final list = filtered(base);
    final income = sumOf(list, TxType.income);
    final expense = sumOf(list, TxType.expense);
    final cs = Theme.of(context).colorScheme;

    final body = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Expanded(
            child: _SummaryChip(label: context.tr('income'), value: fmt.money(income), color: kIncome),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryChip(label: context.tr('expense'), value: fmt.money(expense), color: kExpense),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryChip(
                label: context.tr('balance'),
                value: fmt.money(income - expense),
                color: income - expense >= 0 ? cs.primary : kExpense),
          ),
        ]),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: calendar
              ? _CalendarView(
                  key: const ValueKey('cal'),
                  month: month,
                  txns: list,
                  selected: selectedDay,
                  onSelect: (d) => setState(() => selectedDay = d),
                )
              : _ListView(key: ValueKey('list-$month-$searchingAll'), txns: list),
        ),
      ),
    ]);

    return Scaffold(
      appBar: AppBar(
        title: searching
            ? TextField(
                controller: search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    hintText: context.tr('search_hint'),
                    prefixIcon: const Icon(Icons.search_rounded)),
              )
            : widget.standalone
                ? Text(context.tr('transactions'))
                : const MonthSwitcher(),
        titleSpacing: widget.standalone ? null : 4,
        actions: [
          IconButton(
            tooltip: context.tr('search'),
            icon: Icon(searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              searching = !searching;
              if (!searching) search.clear();
            }),
          ),
          IconButton(
            tooltip: context.tr('filters'),
            icon: Badge(isLabelVisible: hasFilter, smallSize: 8, child: const Icon(Icons.tune_rounded)),
            onPressed: openFilters,
          ),
          IconButton(
            tooltip: context.tr(calendar ? 'list_view' : 'calendar_view'),
            icon: Icon(calendar ? Icons.view_list_rounded : Icons.calendar_month_rounded),
            onPressed: () => setState(() => calendar = !calendar),
          ),
        ],
      ),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => AddTxnPage(
                    initialAccountId: widget.accountId,
                    initialDate: calendar ? _combine(selectedDay) : null))),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add')),
      ),
    );
  }

  DateTime _combine(DateTime d) {
    final n = DateTime.now();
    return DateTime(d.year, d.month, d.day, n.hour, n.minute);
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.value, required this.color});
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color))),
      ]),
    );
  }
}

class _ListView extends ConsumerWidget {
  const _ListView({super.key, required this.txns});
  final List<Txn> txns;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    if (txns.isEmpty) {
      return EmptyView(
          icon: Icons.receipt_long_rounded,
          title: context.tr('no_transactions'),
          subtitle: context.tr('no_transactions_hint'));
    }
    final groups = <DateTime, List<Txn>>{};
    for (final t in txns) {
      groups.putIfAbsent(dayOnly(t.date), () => []).add(t);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    final cs = Theme.of(context).colorScheme;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: days.length,
      itemBuilder: (_, i) {
        final d = days[i];
        final items = groups[d]!;
        final net = sumOf(items, TxType.income) - sumOf(items, TxType.expense);
        return FadeIn(
          delay: i,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(children: [
                    Expanded(
                        child: Text(fmt.dayHeader(d),
                            style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurfaceVariant))),
                    Text(fmt.signed(net, negative: net < 0),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: net < 0 ? kExpense : kIncome,
                            fontSize: 13)),
                  ]),
                ),
                for (final t in items)
                  Dismissible(
                    key: ValueKey('tx-${t.id}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: kExpense,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      child: const Icon(Icons.delete_rounded, color: Colors.white),
                    ),
                    onDismissed: (_) {
                      final ops = ref.read(opsProvider);
                      ops.deleteTxn(t.id!);
                      snack(context, context.tr('deleted'),
                          action: context.tr('undo'),
                          onAction: () => ops.saveTxn(t));
                    },
                    child: TxnTile(t, onTap: () => showTxnDetail(context, t)),
                  ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _CalendarView extends ConsumerWidget {
  const _CalendarView({
    super.key,
    required this.month,
    required this.txns,
    required this.selected,
    required this.onSelect,
  });
  final DateTime month;
  final List<Txn> txns;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final income = byDay(txns, TxType.income);
    final expense = byDay(txns, TxType.expense);
    final first = DateTime(month.year, month.month);
    final offset = (first.weekday + 6) % 7; // Monday-first
    final total = daysInMonth(month);
    final cells = ((offset + total) / 7).ceil() * 7;
    final weekdays = [
      for (var i = 0; i < 7; i++) fmt.weekdayShort(DateTime(2024, 1, 1 + i)),
    ];
    final sel = sameMonth(selected, month) ? selected : first;
    final dayTxns = txns.where((t) => sameDay(t.date, sel)).toList();
    final today = DateTime.now();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Row(children: [
              for (final w in weekdays)
                Expanded(
                    child: Center(
                        child: Text(w,
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)))),
            ]),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.72,
              children: [
                for (var i = 0; i < cells; i++)
                  if (i < offset || i - offset >= total)
                    const SizedBox()
                  else
                    _DayCell(
                      day: i - offset + 1,
                      income: income[i - offset + 1],
                      expense: expense[i - offset + 1],
                      fmt: fmt,
                      selected: sameDay(sel, DateTime(month.year, month.month, i - offset + 1)),
                      isToday: sameDay(today, DateTime(month.year, month.month, i - offset + 1)),
                      onTap: () => onSelect(DateTime(month.year, month.month, i - offset + 1)),
                    ),
              ],
            ),
          ]),
        ),
      ),
      SectionTitle(fmt.dayHeader(sel)),
      if (dayTxns.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
              child: Text(context.tr('no_transactions'), style: TextStyle(color: cs.onSurfaceVariant))),
        )
      else
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (final t in dayTxns) TxnTile(t, onTap: () => showTxnDetail(context, t)),
          ]),
        ),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.income,
    required this.expense,
    required this.fmt,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });
  final int day;
  final double? income, expense;
  final Fmt fmt;
  final bool selected, isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected ? cs.primary.withValues(alpha: 0.16) : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: isToday ? cs.primary : Colors.transparent, width: 1.4),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('$day',
              style: TextStyle(
                  fontWeight: selected || isToday ? FontWeight.w800 : FontWeight.w500, fontSize: 14)),
          const SizedBox(height: 2),
          if (income != null)
            FittedBox(
                child: Text(fmt.compact(income!),
                    style: const TextStyle(fontSize: 9, color: kIncome, fontWeight: FontWeight.w700))),
          if (expense != null)
            FittedBox(
                child: Text(fmt.compact(expense!),
                    style: const TextStyle(fontSize: 9, color: kExpense, fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }
}
