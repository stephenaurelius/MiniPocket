import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../domain/calc.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';

class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(recurringsProvider).value ?? [];
    final fmt = ref.watch(fmtProvider);
    final cats = ref.watch(categoryMapProvider);
    final accs = ref.watch(accountMapProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('recurring'))),
      body: list.isEmpty
          ? EmptyView(
              icon: Icons.event_repeat_rounded,
              title: context.tr('no_recurring'),
              subtitle: context.tr('no_recurring_hint'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final r = list[i];
                final cat = cats[r.categoryId];
                return FadeIn(
                  delay: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      onTap: () => showRecurringEditor(context, edit: r),
                      child: Opacity(
                        opacity: r.active ? 1 : 0.5,
                        child: Row(children: [
                          CatAvatar(
                              icon: iconFor(cat?.icon ?? 'more'),
                              color: Color(cat?.color ?? 0xFF64748B)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(
                                  r.note.isNotEmpty
                                      ? r.note
                                      : (cat == null ? context.tr('uncategorized') : catLabel(context.nm, cat, cats)),
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                  '${context.tr('freq_${r.frequency.name}')} • ${context.tr('next_on', {'d': fmt.date(r.next)})}'
                                  ' • ${context.nm(accs[r.accountId]?.name ?? '')}',
                                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          Text(
                              '${r.type == TxType.expense ? '-' : '+'}${ref.watch(fmtForProvider)(accs[r.accountId]?.currency ?? '').money(r.amount)}',
                              style: TextStyle(fontWeight: FontWeight.w700, color: typeColor(r.type))),
                          Switch(
                            value: r.active,
                            onChanged: (v) => ref.read(opsProvider).saveRecurring(r.copyWith(active: v)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showRecurringEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add')),
      ),
    );
  }
}

Future<void> showRecurringEditor(BuildContext context, {Recurring? edit}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecurringEditor(edit: edit),
    );

class _RecurringEditor extends ConsumerStatefulWidget {
  const _RecurringEditor({this.edit});
  final Recurring? edit;
  @override
  ConsumerState<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends ConsumerState<_RecurringEditor> {
  final amount = TextEditingController();
  final note = TextEditingController();
  TxType type = TxType.expense;
  int? accountId;
  int? categoryId;
  Frequency freq = Frequency.monthly;
  DateTime start = DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      type = e.type;
      accountId = e.accountId;
      categoryId = e.categoryId;
      freq = e.frequency;
      start = e.next;
      note.text = e.note;
      amount.text = e.amount.toStringAsFixed(e.amount == e.amount.roundToDouble() ? 0 : 2);
    }
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final fmtFor = ref.watch(fmtForProvider);
    final accounts = ref.watch(accountsProvider).value ?? [];
    accountId ??= accounts.isEmpty ? null : accounts.first.id;
    final accCurrency = accounts.where((a) => a.id == accountId).map((a) => a.currency).firstOrNull ?? '';
    final editing = widget.edit != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr(editing ? 'edit_recurring' : 'add_recurring'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          SegmentedButton<TxType>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: TxType.expense, label: Text(context.tr('expense'))),
              ButtonSegment(value: TxType.income, label: Text(context.tr('income'))),
            ],
            selected: {type},
            onSelectionChanged: (s) => setState(() {
              type = s.first;
              categoryId = null;
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters,
            decoration: InputDecoration(labelText: context.tr('amount'), prefixText: '${fmtFor(accCurrency).currency.symbol} '),
          ),
          const SizedBox(height: 14),
          Text(context.tr('account'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          AccountPicker(selectedId: accountId, onSelect: (i) => setState(() => accountId = i)),
          const SizedBox(height: 14),
          Text(context.tr('category'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          CategoryGrid(type: type, selectedId: categoryId, onSelect: (i) => setState(() => categoryId = i)),
          const SizedBox(height: 10),
          Text(context.tr('frequency'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final f in Frequency.values)
              ChoiceChip(
                label: Text(context.tr('freq_${f.name}')),
                selected: freq == f,
                onSelected: (_) => setState(() => freq = f),
              ),
          ]),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              final d = await showDatePicker(
                  context: context, initialDate: start, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => start = d);
            },
            child: InputDecorator(
              decoration: InputDecoration(
                  labelText: context.tr(editing ? 'next_date' : 'start_date'),
                  prefixIcon: const Icon(Icons.event_rounded)),
              child: Text(fmt.date(start)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: context.tr('note'), prefixIcon: const Icon(Icons.notes_rounded)),
          ),
          const SizedBox(height: 20),
          Row(children: [
            if (editing) ...[
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: kExpense,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  onPressed: () async {
                    await ref.read(opsProvider).deleteRecurring(widget.edit!.id!);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(context.tr('delete')),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () async {
                  final v = parseAmount(amount.text);
                  if (v == null || v <= 0) {
                    snack(context, context.tr('err_amount'));
                    return;
                  }
                  if (accountId == null) return;
                  final ops = ref.read(opsProvider);
                  final nav = Navigator.of(context);
                  await ops.saveRecurring(Recurring(
                    id: widget.edit?.id,
                    type: type,
                    amount: v,
                    accountId: accountId!,
                    categoryId: categoryId,
                    note: note.text.trim(),
                    frequency: freq,
                    next: DateTime(start.year, start.month, start.day),
                    anchor: start.day,
                    active: widget.edit?.active ?? true,
                  ));
                  await ops.processRecurring();
                  nav.pop();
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
