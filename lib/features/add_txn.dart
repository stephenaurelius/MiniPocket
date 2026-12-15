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

class AddTxnPage extends ConsumerStatefulWidget {
  const AddTxnPage({super.key, this.edit, this.initialDate, this.initialType, this.initialAccountId});
  final Txn? edit;
  final DateTime? initialDate;
  final TxType? initialType;
  final int? initialAccountId;

  @override
  ConsumerState<AddTxnPage> createState() => _AddTxnPageState();
}

class _AddTxnPageState extends ConsumerState<AddTxnPage> {
  final amount = TextEditingController();
  final note = TextEditingController();
  late TxType type;
  int? accountId;
  int? toAccountId;
  int? categoryId;
  late DateTime date;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    type = e?.type ?? widget.initialType ?? TxType.expense;
    accountId = e?.accountId ?? widget.initialAccountId;
    toAccountId = e?.toAccountId;
    categoryId = e?.categoryId;
    date = e?.date ?? widget.initialDate ?? DateTime.now();
    if (e != null) {
      amount.text = e.amount == e.amount.roundToDouble() ? e.amount.toStringAsFixed(0) : e.amount.toString();
      note.text = e.note;
    }
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final d = await showDatePicker(
        context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(date));
    setState(() => date = DateTime(d.year, d.month, d.day, t?.hour ?? date.hour, t?.minute ?? date.minute));
  }

  Future<void> save() async {
    final v = parseAmount(amount.text);
    if (v == null || v <= 0) {
      snack(context, context.tr('err_amount'));
      return;
    }
    if (accountId == null) {
      snack(context, context.tr('err_account'));
      return;
    }
    if (type == TxType.transfer && toAccountId == null) {
      snack(context, context.tr('err_to_account'));
      return;
    }
    final t = Txn(
      id: widget.edit?.id,
      type: type,
      amount: v,
      accountId: accountId!,
      toAccountId: type == TxType.transfer ? toAccountId : null,
      categoryId: type == TxType.transfer ? null : categoryId,
      note: note.text.trim(),
      date: date,
    );
    await ref.read(opsProvider).saveTxn(t);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final accounts = ref.watch(accountsProvider).value ?? [];
    accountId ??= accounts.isEmpty ? null : accounts.first.id;
    final color = typeColor(type);
    final parsed = parseAmount(amount.text);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(widget.edit == null ? 'add_transaction' : 'edit_transaction')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
        children: [
          SegmentedButton<TxType>(
            showSelectedIcon: false,
            segments: [
              for (final t in TxType.values)
                ButtonSegment(value: t, label: Text(context.tr(t.name))),
            ],
            selected: {type},
            onSelectionChanged: (s) => setState(() {
              type = s.first;
              categoryId = null;
            }),
          ),
          const SizedBox(height: 20),
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(children: [
              Text(context.tr('amount'), style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              TextField(
                controller: amount,
                autofocus: widget.edit == null,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: amountFormatters,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: color),
                decoration: InputDecoration(
                  filled: false,
                  hintText: '0',
                  prefixText: '${fmt.currency.symbol} ',
                  prefixStyle: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color),
                  border: InputBorder.none,
                ),
              ),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: parsed == null ? 0 : 1,
                child: Text(parsed == null ? ' ' : fmt.money(parsed),
                    style: TextStyle(color: cs.onSurfaceVariant)),
              ),
            ]),
          ),
          const SizedBox(height: 22),
          Text(context.tr(type == TxType.transfer ? 'from_account' : 'account'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          AccountPicker(selectedId: accountId, onSelect: (i) => setState(() => accountId = i)),
          if (type == TxType.transfer) ...[
            const SizedBox(height: 18),
            Text(context.tr('to_account'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            AccountPicker(
                selectedId: toAccountId,
                excludeId: accountId,
                onSelect: (i) => setState(() => toAccountId = i)),
          ] else ...[
            const SizedBox(height: 18),
            Text(context.tr('category'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            CategoryGrid(
                type: type, selectedId: categoryId, onSelect: (i) => setState(() => categoryId = i)),
          ],
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: pickDate,
            child: InputDecorator(
              decoration: InputDecoration(
                  labelText: context.tr('date'),
                  prefixIcon: const Icon(Icons.event_rounded)),
              child: Text('${fmt.date(date)}  ${fmt.time(date)}'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
                labelText: context.tr('note'), prefixIcon: const Icon(Icons.notes_rounded)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: save,
            child: Text(context.tr('save')),
          ),
        ),
      ),
    );
  }
}

Future<void> showTxnDetail(BuildContext context, Txn t) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TxnDetail(t),
  );
}

class _TxnDetail extends ConsumerWidget {
  const _TxnDetail(this.t);
  final Txn t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cat = ref.watch(categoryMapProvider)[t.categoryId];
    final accs = ref.watch(accountMapProvider);
    final cs = Theme.of(context).colorScheme;
    final color = typeColor(t.type);
    final isTransfer = t.type == TxType.transfer;

    Widget row(IconData i, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Icon(i, size: 20, color: cs.onSurfaceVariant),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: cs.onSurfaceVariant)),
            const Spacer(),
            Flexible(
                child: Text(value,
                    textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CatAvatar(
            icon: isTransfer ? Icons.swap_horiz_rounded : iconFor(cat?.icon ?? 'more'),
            color: isTransfer ? kTransfer : Color(cat?.color ?? 0xFF64748B),
            size: 64,
          ),
          const SizedBox(height: 12),
          Text(
            isTransfer ? context.tr('transfer') : (cat == null ? context.tr('uncategorized') : context.nm(cat.name)),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          Text(fmt.money(t.amount),
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 12),
          const Divider(),
          row(Icons.swap_vert_rounded, context.tr('type'), context.tr(t.type.name)),
          row(Icons.event_rounded, context.tr('date'), '${fmt.date(t.date)}  ${fmt.time(t.date)}'),
          row(Icons.account_balance_wallet_rounded, context.tr(isTransfer ? 'from_account' : 'account'),
              context.nm(accs[t.accountId]?.name ?? '-')),
          if (isTransfer)
            row(Icons.arrow_forward_rounded, context.tr('to_account'),
                context.nm(accs[t.toAccountId]?.name ?? '-')),
          if (t.note.isNotEmpty) row(Icons.notes_rounded, context.tr('note'), t.note),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => AddTxnPage(edit: t.copyWith(clearId: true, date: DateTime.now()))));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(context.tr('duplicate')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => AddTxnPage(edit: t)));
                },
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: Text(context.tr('edit')),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: kExpense, minimumSize: const Size.fromHeight(44)),
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await confirm(context, context.tr('delete_transaction'), context.tr('delete_confirm'))) {
                await ref.read(opsProvider).deleteTxn(t.id!);
                nav.pop();
              }
            },
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(context.tr('delete')),
          ),
        ]),
      ),
    );
  }
}
