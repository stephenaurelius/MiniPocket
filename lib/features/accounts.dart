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
import 'transactions.dart';

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final cs = Theme.of(context).colorScheme;
    final accounts = ref.watch(accountsProvider).value ?? <Account>[];
    final balances = ref.watch(balancesProvider);
    final fmtFor = ref.watch(fmtForProvider);
    final base = ref.watch(baseBalancesProvider);
    final total = accounts.fold(0.0, (s, a) => s + (base[a.id] ?? 0));
    final assets = accounts.fold(0.0, (s, a) => s + ((base[a.id] ?? 0) > 0 ? base[a.id]! : 0));
    final debts = accounts.fold(0.0, (s, a) => s + ((base[a.id] ?? 0) < 0 ? -base[a.id]! : 0));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('accounts')), actions: const [HideAmountsButton(), SizedBox(width: 4)]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAccountEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add_account')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          FadeIn(
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('net_worth'), style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(fmt.money(total), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800))),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _Stat(context.tr('assets'), fmt.money(assets), kIncome)),
                  Expanded(child: _Stat(context.tr('liabilities'), fmt.money(debts), kExpense)),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          if (accounts.isEmpty)
            EmptyView(icon: Icons.account_balance_wallet_rounded, title: context.tr('no_accounts')),
          for (final k in accountTypes.keys)
            if (accounts.any((a) => a.type == k)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                child: Row(children: [
                  Icon(iconFor(k), size: 18, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(context.tr('acctype_$k'),
                          style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurfaceVariant))),
                  Text(fmt.money(accounts.where((x) => x.type == k).fold(0.0, (s, x) => s + (base[x.id] ?? 0))),
                      style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                ]),
              ),
              for (final a in accounts.where((x) => x.type == k))
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CatAvatar(icon: iconFor(a.icon), color: Color(a.color)),
                    title: Text(context.nm(a.name), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.currency.isEmpty ? fmt.currency.code : a.currency),
                    trailing: Text(fmtFor(a.currency).money(balances[a.id] ?? 0),
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: (balances[a.id] ?? 0) < 0 ? kExpense : null)),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => AccountDetailPage(account: a))),
                  ),
                ),
            ],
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
  Widget build(BuildContext context) => Row(children: [
        ColorDot(color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
      ]);
}

class AccountDetailPage extends ConsumerWidget {
  const AccountDetailPage({super.key, required this.account});
  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(accountMapProvider)[account.id] ?? account;
    final bal = ref.watch(balancesProvider)[account.id] ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.nm(current.name)),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => showAccountEditor(context, edit: current),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final ok = await confirm(context, context.tr('delete_account'), context.tr('delete_account_confirm'),
                  okLabel: context.tr('delete'));
              if (!ok) return;
              await ref.read(opsProvider).deleteAccount(account.id!);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: AppCard(
            child: Row(children: [
              CatAvatar(icon: iconFor(current.icon), color: Color(current.color), size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('balance'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(ref.watch(fmtForProvider)(current.currency).money(bal), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                ]),
              ),
            ]),
          ),
        ),
        Expanded(child: TransactionsPage(accountId: account.id, standalone: true)),
      ]),
    );
  }
}

Future<void> showAccountEditor(BuildContext context, {Account? edit}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AccountEditor(edit: edit),
  );
}

class _AccountEditor extends ConsumerStatefulWidget {
  const _AccountEditor({this.edit});
  final Account? edit;
  @override
  ConsumerState<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends ConsumerState<_AccountEditor> {
  late final name = TextEditingController();
  late final initial = TextEditingController();
  String type = 'cash';
  String currency = '';
  String icon = 'cash';
  int color = palette[7];
  bool inited = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (inited) return;
    inited = true;
    final e = widget.edit;
    if (e != null) {
      name.text = context.nm(e.name);
      initial.text = e.initial == 0 ? '' : ref.read(fmtForProvider)(e.currency).number(e.initial);
      type = e.type;
      currency = e.currency;
      icon = e.icon;
      color = e.color;
    }
  }

  @override
  void dispose() {
    name.dispose();
    initial.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final n = name.text.trim();
    if (n.isEmpty) {
      snack(context, context.tr('err_name'));
      return;
    }
    final amt = (parseAmount(initial.text) ?? 0);
    final e = widget.edit;
    final ops = ref.read(opsProvider);
    final nav = Navigator.of(context);
    final keepName = e != null && e.name.startsWith('acc.') && n == context.nm(e.name) ? e.name : n;
    await ops.saveAccount(Account(id: e?.id, name: keepName, type: type, currency: currency, initial: amt, color: color, icon: icon));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr(widget.edit == null ? 'add_account' : 'edit_account'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: context.tr('name')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: initial,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: InputDecoration(labelText: context.tr('initial_balance')),
          ),
          const SizedBox(height: 16),
          Text(context.tr('currency'), style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: currency.isEmpty ? ref.watch(fmtProvider).currency.code : currency,
            items: [
              for (final c in currencies)
                DropdownMenuItem(value: c.code, child: Text('${c.code}  - ${c.name}')),
            ],
            onChanged: (v) => setState(() {
              currency = v == ref.read(fmtProvider).currency.code ? '' : (v ?? '');
            }),
          ),
          const SizedBox(height: 16),
          Text(context.tr('type'), style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in accountTypes.keys)
              ChoiceChip(
                avatar: Icon(iconFor(k), size: 18),
                label: Text(context.tr('acctype_$k')),
                selected: type == k,
                onSelected: (_) => setState(() {
                  type = k;
                  icon = k;
                }),
              ),
          ]),
          const SizedBox(height: 16),
          Text(context.tr('color'), style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in palette)
              GestureDetector(
                onTap: () => setState(() => color = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: color == c ? cs.onSurface : Colors.transparent, width: 3),
                  ),
                  child: color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(context.tr('save')))),
        ]),
      ),
    );
  }
}


