import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/notif_parser.dart';
import '../state/notif_state.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import 'add_txn.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});
  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(notifProvider.notifier).sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) ref.read(notifProvider.notifier).sync();
  }

  Future<void> review(PendingNotif n) async {
    final notifier = ref.read(notifProvider.notifier);
    final acc = notifier.defaultAccount();
    if (acc == null) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddTxnPage(
          edit: Txn(type: n.type, amount: n.amount, accountId: acc, note: n.note, date: n.time),
        ),
      ),
    );
    if (ok == true) notifier.remove(n.id);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(notifProvider);
    final notifier = ref.read(notifProvider.notifier);
    final accounts = ref.watch(accountsProvider).value ?? [];
    final curOf = ref.watch(accountCurrencyProvider);
    final fmtFor = ref.watch(fmtForProvider);
    final cs = Theme.of(context).colorScheme;
    final accId = notifier.defaultAccount();
    final cur = curOf[accId] ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('bank_notifications'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(st.enabled ? Icons.check_circle_rounded : Icons.notifications_off_rounded,
                    color: st.enabled ? const Color(0xFF16A34A) : cs.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.tr(st.enabled ? 'notif_access_on' : 'notif_access_off'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(context.tr('notif_desc'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                FilledButton.tonal(
                    onPressed: notifier.openAccessSettings, child: Text(context.tr('notif_open_settings'))),
                TextButton(onPressed: notifier.openAppInfo, child: Text(context.tr('notif_restricted_help'))),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(children: [
            if (accounts.isNotEmpty)
              ListTile(
                title: Text(context.tr('notif_account')),
                trailing: DropdownButton<int>(
                  value: accId,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(value: a.id, child: Text(context.nm(a.name))),
                  ],
                  onChanged: (v) {
                    if (v != null) notifier.setAccount(v);
                  },
                ),
              ),
            SwitchListTile(
              title: Text(context.tr('notif_auto')),
              subtitle: Text(context.tr('notif_auto_desc')),
              value: st.auto,
              onChanged: notifier.setAuto,
            ),
          ]),
        ),
        SectionTitle(context.tr('notif_detected'),
            trailing: st.pending.isEmpty ? null : context.tr('notif_clear'), onTrailing: notifier.clear),
        if (st.pending.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(context.tr('notif_none'),
                  textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          ),
        for (final n in st.pending)
          Card(
            child: ListTile(
              onTap: () => review(n),
              leading: CircleAvatar(
                backgroundColor: amountColor(n.type.index).withValues(alpha: 0.14),
                child: Icon(n.type == TxType.income ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: amountColor(n.type.index)),
              ),
              title: Text('${n.type == TxType.income ? '+' : '-'}${fmtFor(cur).money(n.amount)}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: amountColor(n.type.index))),
              subtitle: Text('${n.note}\n${fmtFor(cur).date(n.time)} ${fmtFor(cur).time(n.time)}',
                  maxLines: 3, overflow: TextOverflow.ellipsis),
              isThreeLine: true,
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: context.tr('notif_dismiss'),
                onPressed: () => notifier.remove(n.id),
              ),
            ),
          ),
      ]),
    );
  }
}
