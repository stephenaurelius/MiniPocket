import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/money.dart';
import '../data/mmbak.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../state/cloud_state.dart';
import '../widgets/cloud_ui.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';
import 'budgets.dart';
import 'export.dart';
import 'lock.dart';
import 'notifications.dart';
import '../state/notif_state.dart';
import 'recurring.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final cur = currencies.firstWhere((c) => c.code == s.currency, orElse: () => currencies.first);

    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        SectionTitle(context.tr('appearance')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('theme'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: ThemeMode.system, label: Text(context.tr('theme_system')), icon: const Icon(Icons.brightness_auto_rounded)),
                    ButtonSegment(value: ThemeMode.light, label: Text(context.tr('theme_light')), icon: const Icon(Icons.light_mode_rounded)),
                    ButtonSegment(value: ThemeMode.dark, label: Text(context.tr('theme_dark')), icon: const Icon(Icons.dark_mode_rounded)),
                  ],
                  selected: {s.theme},
                  onSelectionChanged: (v) => notifier.setTheme(v.first),
                ),
              ),
              const SizedBox(height: 16),
              Text(context.tr('accent_color'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final c in palette)
                  GestureDetector(
                    onTap: () => notifier.setAccent(c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(color: s.accent == c ? cs.onSurface : Colors.transparent, width: 3),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
        SectionTitle(context.tr('general')),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.language_rounded),
              title: Text(context.tr('language')),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'en', label: Text('EN')),
                  ButtonSegment(value: 'id', label: Text('ID')),
                ],
                selected: {s.lang},
                onSelectionChanged: (v) => notifier.setLang(v.first),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.payments_rounded),
              title: Text(context.tr('currency')),
              subtitle: Text('${cur.code} · ${cur.name}'),
              trailing: Text(cur.symbol, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              onTap: () => showCurrencyPicker(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.currency_exchange_rounded),
              title: Text(context.tr('exchange_rates')),
              subtitle: Text(context.tr('exchange_rates_desc')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExchangeRatesPage())),
            ),
          ]),
        ),
        SectionTitle(context.tr('manage')),
        Card(
          child: Column(children: [
            ListTile(
                leading: const Icon(Icons.notifications_active_rounded),
                title: Text(context.tr('bank_notifications')),
                subtitle: Text(ref.watch(notifProvider).pending.isEmpty
                    ? context.tr('notif_subtitle')
                    : '${ref.watch(notifProvider).pending.length} ${context.tr('notif_detected').toLowerCase()}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(const NotificationsPage())),
            ListTile(
                leading: const Icon(Icons.category_rounded),
                title: Text(context.tr('categories')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(const CategoriesPage())),
            ListTile(
                leading: const Icon(Icons.pie_chart_rounded),
                title: Text(context.tr('budgets')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(const BudgetsPage())),
            ListTile(
                leading: const Icon(Icons.repeat_rounded),
                title: Text(context.tr('recurring')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(const RecurringPage())),
            ListTile(
                leading: const Icon(Icons.table_chart_rounded),
                title: Text(context.tr('export_excel')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(const ExportPage())),
          ]),
        ),
        SectionTitle(context.tr('security')),
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: const Icon(Icons.lock_rounded),
              title: Text(context.tr('app_lock')),
              subtitle: Text(context.tr('app_lock_desc')),
              value: s.lockEnabled,
              onChanged: (v) async {
                if (v) {
                  final pin = await showPinSetup(context);
                  if (pin != null) notifier.enableLock(pin);
                } else {
                  notifier.disableLock();
                }
              },
            ),
            if (s.lockEnabled)
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint_rounded),
                title: Text(context.tr('biometric')),
                value: s.biometric,
                onChanged: (v) async {
                  if (v) {
                    final ok = await authenticateBiometric(context.tr('unlock_reason'));
                    if (!ok) {
                      if (context.mounted) snack(context, context.tr('biometric_unavailable'));
                      return;
                    }
                  }
                  notifier.setBiometric(v);
                },
              ),
          ]),
        ),
        SectionTitle(context.tr('cloud')),
        Card(child: _CloudTile()),
        SectionTitle(context.tr('data')),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.backup_rounded),
              title: Text(context.tr('backup')),
              subtitle: Text(context.tr('backup_desc')),
              onTap: () => _backup(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.restore_rounded),
              title: Text(context.tr('restore')),
              subtitle: Text(context.tr('restore_desc')),
              onTap: () => _restore(context, ref),
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_rounded, color: cs.error),
              title: Text(context.tr('reset_data'), style: TextStyle(color: cs.error)),
              onTap: () async {
                final ok = await confirm(context, context.tr('reset_data'), context.tr('reset_confirm'),
                    okLabel: context.tr('delete'));
                if (!ok) return;
                await ref.read(opsProvider).resetAll();
                if (context.mounted) snack(context, context.tr('done'));
              },
            ),
          ]),
        ),
        SectionTitle(context.tr('about')),
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_balance_wallet_rounded),
            title: const Text('MiniPocket'),
            subtitle: Text('${context.tr('version')} 1.5.2 · ${context.tr('offline_note')}'),
          ),
        ),
      ]),
    );
  }

  Future<void> _backup(BuildContext context, WidgetRef ref) async {
    try {
      final json = await ref.read(opsProvider).backupJson();
      final dir = await getTemporaryDirectory();
      final d = DateTime.now();
      final name =
          'minipocket_backup_${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.json';
      final f = File('${dir.path}/$name');
      await f.writeAsString(json, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/json')]));
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(context, context.tr('restore'), context.tr('restore_confirm'),
        okLabel: context.tr('restore'));
    if (!ok) return;
    try {
      final pf = await FilePicker.pickFile();
      if (pf == null || pf.path == null) return;
      final bytes = await File(pf.path!).readAsBytes();
      if (looksLikeMmbak(bytes)) {
        await ref.read(opsProvider).importMmbak(bytes);
      } else {
        await ref.read(opsProvider).restoreJson(utf8.decode(bytes));
      }
      if (context.mounted) snack(context, context.tr('restore_done'));
    } catch (e) {
      if (context.mounted) snack(context, context.tr('restore_failed'));
    }
  }
}

class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});
  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  TxType type = TxType.expense;

  @override
  Widget build(BuildContext context) {
    final cats = (ref.watch(categoriesProvider).value ?? <Category>[]).where((c) => c.type == type).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('categories'))),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showCategoryEditor(context, type: type),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<TxType>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: TxType.expense, label: Text(context.tr('expense'))),
                ButtonSegment(value: TxType.income, label: Text(context.tr('income'))),
              ],
              selected: {type},
              onSelectionChanged: (v) => setState(() => type = v.first),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
            children: [
              for (final c in cats.where((c) => c.parentId == null))
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: CatAvatar(icon: iconFor(c.icon), color: Color(c.color), size: 40),
                    title: Text(context.nm(c.name), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${cats.where((k) => k.parentId == c.id).length} ${context.tr('subcategories').toLowerCase()}',
                        style: const TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => CategoryDetailPage(categoryId: c.id!))),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class CategoryDetailPage extends ConsumerWidget {
  const CategoryDetailPage({super.key, required this.categoryId});
  final int categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(categoriesProvider).value ?? <Category>[];
    final c = all.where((k) => k.id == categoryId).firstOrNull;
    if (c == null) return const Scaffold();
    final subs = all.where((k) => k.parentId == c.id).toList();
    Future<void> remove(Category x, {bool pop = false}) async {
      final ok = await confirm(context, context.tr('delete'), context.tr('delete_category_confirm'),
          okLabel: context.tr('delete'));
      if (!ok) return;
      await ref.read(opsProvider).deleteCategory(x.id!);
      if (pop && context.mounted) Navigator.pop(context);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.nm(c.name)),
        actions: [
          IconButton(
              icon: const Icon(Icons.edit_rounded),
              tooltip: context.tr('edit'),
              onPressed: () => showCategoryEditor(context, edit: c, type: c.type)),
          IconButton(
              icon: const Icon(Icons.delete_outline_rounded), onPressed: () => remove(c, pop: true)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCategoryEditor(context, type: c.type, parentId: c.id),
        icon: const Icon(Icons.add_rounded),
        label: Text(context.tr('add_subcategory')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(context.tr('subcategories'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          for (final s in subs)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: CatAvatar(icon: iconFor(s.icon), color: Color(s.color), size: 36),
                title: Text(context.nm(s.name), style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => showCategoryEditor(context, edit: s, type: s.type),
                trailing: IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => remove(s)),
              ),
            ),
        ],
      ),
    );
  }
}

class ExchangeRatesPage extends ConsumerWidget {
  const ExchangeRatesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final accounts = ref.watch(accountsProvider).value ?? [];
    final used = <String>{
      for (final a in accounts)
        if (a.currency.isNotEmpty && a.currency != s.currency) a.currency,
    }.toList()
      ..sort();
    final def = currencyByCode(s.currency);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('exchange_rates'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Column(children: [
            SwitchListTile(
              title: Text(context.tr('auto_rates')),
              subtitle: Text(s.ratesUpdated == 0
                  ? context.tr('exchange_rates_hint')
                  : '${context.tr('rates_updated')}: ${DateTime.fromMillisecondsSinceEpoch(s.ratesUpdated).toString().substring(0, 16)}'),
              value: s.autoRates,
              onChanged: ref.read(settingsProvider.notifier).setAutoRates,
            ),
            ListTile(
              leading: const Icon(Icons.refresh_rounded),
              title: Text(context.tr('update_rates_now')),
              onTap: () async {
                final ok = await ref.read(settingsProvider.notifier).refreshRates(force: true);
                if (context.mounted) snack(context, context.tr(ok ? 'rates_ok' : 'rates_fail'));
              },
            ),
          ]),
        ),
        const SizedBox(height: 12),
        const SizedBox(height: 12),
        if (used.isEmpty) EmptyView(icon: Icons.currency_exchange_rounded, title: context.tr('no_foreign_accounts')),
        for (final code in used)
          Card(
            child: ListTile(
              title: Text('1 $code'),
              subtitle: Text(context.tr('tap_to_edit')),
              trailing: Text(
                  '${Fmt(def, s.lang).number(rateBetween(code, def.code, s.rates, def.code))} ${def.code}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => _edit(context, ref, code, def.code, rateBetween(code, def.code, s.rates, def.code)),
            ),
          ),
      ]),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, String code, String defCode, double current) async {
    final c = TextEditingController(text: current.toString());
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('1 $code = ? $defCode'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, double.tryParse(c.text.replaceAll(',', '.'))),
              child: Text(context.tr('save'))),
        ],
      ),
    );
    if (v == null || v <= 0) return;
    final s = ref.read(settingsProvider);
    final defUsd = s.rates[defCode] ?? defaultUsdRates[defCode] ?? 1.0;
    ref.read(settingsProvider.notifier).setRate(code, v * defUsd);
  }
}
class _CloudTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(cloudProvider);
    final n = ref.read(cloudProvider.notifier);
    if (!c.signedIn) {
      return ListTile(
        leading: c.busy
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.cloud_sync_rounded),
        title: Text(context.tr('cloud_signin')),
        subtitle: Text(c.error == null ? context.tr('cloud_desc') : '${context.tr('cloud_fail')}: ${c.error}'),
        onTap: c.busy ? null : () => googleSignInFlow(context, ref),
      );
    }
    final last = c.lastSync == null ? '-' : c.lastSync.toString().substring(0, 16);
    return Column(children: [
      ListTile(
        leading: const Icon(Icons.cloud_done_rounded),
        title: Text(c.email!),
        subtitle: Text(c.error != null
            ? '${context.tr('cloud_fail')}: ${c.error}'
            : '${context.tr('cloud_last')}: $last'),
        trailing: c.busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
      ),
      ListTile(
        leading: const Icon(Icons.cloud_upload_rounded),
        title: Text(context.tr('cloud_now')),
        onTap: c.busy
            ? null
            : () async {
                await n.uploadNow(manual: true);
                if (context.mounted) snack(context, context.tr('done'));
              },
      ),
      ListTile(
        leading: const Icon(Icons.schedule_rounded),
        title: Text(context.tr('backup_schedule')),
        subtitle: Text(context.tr('freq_${ref.watch(settingsProvider).backupFreq}')),
        onTap: () async {
          final cur = ref.read(settingsProvider).backupFreq;
          final v = await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text(context.tr('backup_schedule')),
              children: [
                for (final f in ['change', 'hour', 'day', 'week', 'month', 'year', 'never'])
                  ListTile(
                    title: Text(context.tr('freq_$f')),
                    trailing: f == cur ? const Icon(Icons.check_rounded) : null,
                    onTap: () => Navigator.pop(ctx, f),
                  ),
              ],
            ),
          );
          if (v != null) ref.read(settingsProvider.notifier).setBackupFreq(v);
        },
      ),
      ListTile(
        leading: const Icon(Icons.cloud_download_rounded),
        title: Text(context.tr('cloud_restore')),
        onTap: c.busy
            ? null
            : () async {
                final ok = await confirm(context, context.tr('restore'), context.tr('restore_confirm'),
                    okLabel: context.tr('restore'));
                if (!ok) return;
                try {
                  final found = await n.restore();
                  if (context.mounted) snack(context, context.tr(found ? 'cloud_restored' : 'cloud_none'));
                } catch (e) {
                  if (context.mounted) snack(context, '$e');
                }
              },
      ),
      ListTile(
        leading: const Icon(Icons.logout_rounded),
        title: Text(context.tr('cloud_signout')),
        onTap: n.signOut,
      ),
    ]);
  }
}
