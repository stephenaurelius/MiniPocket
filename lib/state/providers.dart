import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/money.dart';
import '../data/db.dart';
import '../data/mmbak.dart';
import '../data/models.dart';
import '../domain/calc.dart';

final prefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError());
final repoProvider = Provider<Repo>((_) => throw UnimplementedError());

// ---------------------------------------------------------------- settings

class Settings {
  final ThemeMode theme;
  final String lang;
  final String currency;
  final bool onboarded;
  final bool lockEnabled;
  final bool biometric;
  final bool hideAmounts;
  final int accent;
  final String? pinHash;
  final Map<String, double> rates; // custom USD value of 1 unit per currency
  final bool autoRates;
  final String backupFreq;
  final int ratesUpdated;

  const Settings({
    required this.theme,
    required this.lang,
    required this.currency,
    required this.onboarded,
    required this.lockEnabled,
    required this.biometric,
    this.hideAmounts = false,
    required this.accent,
    required this.pinHash,
    this.rates = const {},
    this.autoRates = true,
    this.backupFreq = 'change',
    this.ratesUpdated = 0,
  });
}

Map<String, double> _loadRates(String? raw) {
  if (raw == null) return const {};
  try {
    return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
  } catch (_) {
    return const {};
  }
}

String hashPin(String pin) => sha256.convert(utf8.encode('minipocket:$pin')).toString();

class SettingsNotifier extends Notifier<Settings> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  Settings build() {
    final device = ui.PlatformDispatcher.instance.locale.languageCode;
    final lang = _p.getString('lang') ?? (device == 'id' ? 'id' : 'en');
    return Settings(
      theme: ThemeMode.values[_p.getInt('theme') ?? 0],
      lang: lang,
      currency: _p.getString('currency') ?? (lang == 'id' ? 'IDR' : 'USD'),
      onboarded: _p.getBool('onboarded') ?? false,
      lockEnabled: _p.getBool('lock') ?? false,
      biometric: _p.getBool('biometric') ?? false,
      hideAmounts: _p.getBool('hideAmounts') ?? false,
      accent: _p.getInt('accent') ?? 0xFF0F9D7A,
      pinHash: _p.getString('pin'),
      rates: _loadRates(_p.getString('rates')),
      autoRates: _p.getBool('autoRates') ?? true,
      backupFreq: _p.getString('backupFreq') ?? 'change',
      ratesUpdated: _p.getInt('ratesUpdated') ?? 0,
    );
  }

  Settings _copy({
    ThemeMode? theme,
    String? lang,
    String? currency,
    bool? onboarded,
    bool? lockEnabled,
    bool? biometric,
    bool? hideAmounts,
    int? accent,
    String? pinHash,
    bool clearPin = false,
    Map<String, double>? rates,
    bool? autoRates,
    String? backupFreq,
    int? ratesUpdated,
  }) =>
      Settings(
        theme: theme ?? state.theme,
        lang: lang ?? state.lang,
        currency: currency ?? state.currency,
        onboarded: onboarded ?? state.onboarded,
        lockEnabled: lockEnabled ?? state.lockEnabled,
        biometric: biometric ?? state.biometric,
        hideAmounts: hideAmounts ?? state.hideAmounts,
        accent: accent ?? state.accent,
        pinHash: clearPin ? null : (pinHash ?? state.pinHash),
        rates: rates ?? state.rates,
        autoRates: autoRates ?? state.autoRates,
        backupFreq: backupFreq ?? state.backupFreq,
        ratesUpdated: ratesUpdated ?? state.ratesUpdated,
      );

  void setTheme(ThemeMode m) {
    _p.setInt('theme', m.index);
    state = _copy(theme: m);
  }

  void toggleHideAmounts() {
    _p.setBool('hideAmounts', !state.hideAmounts);
    state = _copy(hideAmounts: !state.hideAmounts);
  }

  void setLang(String l) {
    _p.setString('lang', l);
    state = _copy(lang: l);
  }

  void setCurrency(String c) {
    _p.setString('currency', c);
    state = _copy(currency: c);
  }

  void setRate(String code, double? usd) {
    final m = Map<String, double>.from(state.rates);
    if (usd == null) {
      m.remove(code);
    } else {
      m[code] = usd;
    }
    _p.setString('rates', jsonEncode(m));
    state = _copy(rates: m);
  }

  void setBackupFreq(String v) {
    _p.setString('backupFreq', v);
    state = _copy(backupFreq: v);
  }

  void setAutoRates(bool v) {
    _p.setBool('autoRates', v);
    state = _copy(autoRates: v);
    if (v) refreshRates(force: true);
  }

  /// Downloads current exchange rates (at most every 12h unless forced). Returns true on success.
  Future<bool> refreshRates({bool force = false}) async {
    if (!force) {
      if (!state.autoRates) return false;
      final age = DateTime.now().millisecondsSinceEpoch - state.ratesUpdated;
      if (age < const Duration(hours: 12).inMilliseconds) return false;
    }
    try {
      final r = await http.get(Uri.https('open.er-api.com', '/v6/latest/USD')).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return false;
      final data = jsonDecode(r.body) as Map;
      if (data['result'] != 'success') return false;
      final per = data['rates'] as Map;
      final m = Map<String, double>.from(state.rates);
      for (final code in defaultUsdRates.keys) {
        final v = (per[code] as num?)?.toDouble();
        if (v != null && v > 0) m[code] = 1 / v;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      _p.setString('rates', jsonEncode(m));
      _p.setInt('ratesUpdated', now);
      state = _copy(rates: m, ratesUpdated: now);
      return true;
    } catch (_) {
      return false;
    }
  }

  void setAccent(int c) {
    _p.setInt('accent', c);
    state = _copy(accent: c);
  }

  void finishOnboarding() {
    _p.setBool('onboarded', true);
    state = _copy(onboarded: true);
  }

  void enableLock(String pin) {
    _p.setBool('lock', true);
    _p.setString('pin', hashPin(pin));
    state = _copy(lockEnabled: true, pinHash: hashPin(pin));
  }

  void disableLock() {
    _p.setBool('lock', false);
    _p.setBool('biometric', false);
    _p.remove('pin');
    state = _copy(lockEnabled: false, biometric: false, clearPin: true);
  }

  void setBiometric(bool v) {
    _p.setBool('biometric', v);
    state = _copy(biometric: v);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

final fmtProvider = Provider<Fmt>((ref) {
  final s = ref.watch(settingsProvider);
  return Fmt(currencyByCode(s.currency), s.lang, hidden: s.hideAmounts);
});

/// Formatter for any currency code; an empty code means the default currency.
final fmtForProvider = Provider<Fmt Function(String)>((ref) {
  final s = ref.watch(settingsProvider);
  return (code) => Fmt(currencyByCode(code.isEmpty ? s.currency : code), s.lang, hidden: s.hideAmounts);
});

class LockedNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(settingsProvider).lockEnabled;
  void lock() {
    if (ref.read(settingsProvider).lockEnabled) state = true;
  }

  void unlock() => state = false;
}

final lockedProvider = NotifierProvider<LockedNotifier, bool>(LockedNotifier.new);

// -------------------------------------------------------------------- data

class _Version extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final dataVersionProvider = NotifierProvider<_Version, int>(_Version.new);

FutureProvider<List<T>> _load<T>(Future<List<T>> Function(Repo) f) =>
    FutureProvider<List<T>>((ref) {
      ref.watch(dataVersionProvider);
      return f(ref.watch(repoProvider));
    });

final accountsProvider = _load((r) => r.accounts());
final categoriesProvider = _load((r) => r.categories());

final budgetsProvider = _load((r) => r.budgets());
final recurringsProvider = _load((r) => r.recurrings());

/// Raw transactions with each account's currency and default-currency rate attached.
final txnsProvider = FutureProvider<List<Txn>>((ref) async {
  ref.watch(dataVersionProvider);
  final raw = await ref.watch(repoProvider).transactions();
  final accs = {for (final a in await ref.watch(accountsProvider.future)) a.id!: a};
  final s = ref.watch(settingsProvider);
  return [
    for (final t in raw)
      t.copyWith(
        currency: (accs[t.accountId]?.currency ?? '').isEmpty ? s.currency : accs[t.accountId]!.currency,
        rate: rateBetween(accs[t.accountId]?.currency ?? '', s.currency, s.rates, s.currency),
      ),
  ];
});

final accountMapProvider = Provider<Map<int, Account>>((ref) =>
    {for (final a in ref.watch(accountsProvider).value ?? <Account>[]) a.id!: a});

final categoryMapProvider = Provider<Map<int, Category>>((ref) =>
    {for (final c in ref.watch(categoriesProvider).value ?? <Category>[]) c.id!: c});

final balancesProvider = Provider<Map<int, double>>((ref) => accountBalances(
    ref.watch(accountsProvider).value ?? [], ref.watch(txnsProvider).value ?? []));

/// Currency code of every account (default currency when the account has none).
final accountCurrencyProvider = Provider<Map<int, String>>((ref) {
  final d = ref.watch(settingsProvider).currency;
  return {
    for (final a in ref.watch(accountsProvider).value ?? <Account>[])
      a.id!: a.currency.isEmpty ? d : a.currency,
  };
});

/// Balances converted into the default currency.
final baseBalancesProvider = Provider<Map<int, double>>((ref) {
  final s = ref.watch(settingsProvider);
  final cur = ref.watch(accountCurrencyProvider);
  final bal = ref.watch(balancesProvider);
  return {
    for (final e in bal.entries)
      e.key: e.value * rateBetween(cur[e.key] ?? s.currency, s.currency, s.rates, s.currency),
  };
});

class MonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => monthStart(DateTime.now());
  void set(DateTime d) => state = monthStart(d);
  void shift(int n) => state = addMonths(state, n);
}

final selectedMonthProvider = NotifierProvider<MonthNotifier, DateTime>(MonthNotifier.new);

final monthTxnsProvider = Provider<List<Txn>>((ref) =>
    inMonth(ref.watch(txnsProvider).value ?? [], ref.watch(selectedMonthProvider)));

class TabNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void set(int i) => state = i;
}

final tabProvider = NotifierProvider<TabNotifier, int>(TabNotifier.new);

// ----------------------------------------------------------------- actions

class DataOps {
  DataOps(this.ref);
  final Ref ref;
  Repo get _r => ref.read(repoProvider);
  void _bump() => ref.read(dataVersionProvider.notifier).bump();

  Future<int> saveTxn(Txn t) async {
    final id = await _r.saveTxn(t);
    _bump();
    return id;
  }

  Future<void> deleteTxn(int id) async {
    await _r.deleteTxn(id);
    _bump();
  }

  Future<int> saveAccount(Account a) async {
    final id = await _r.saveAccount(a);
    _bump();
    return id;
  }

  Future<void> deleteAccount(int id) async {
    await _r.deleteAccount(id);
    _bump();
  }

  Future<int> saveCategory(Category c) async {
    final id = await _r.saveCategory(c);
    _bump();
    return id;
  }

  Future<void> deleteCategory(int id) async {
    await _r.deleteCategory(id);
    _bump();
  }

  Future<void> saveBudget(Budget b) async {
    await _r.saveBudget(b);
    _bump();
  }

  Future<void> deleteBudget(int id) async {
    await _r.deleteBudget(id);
    _bump();
  }

  Future<void> saveRecurring(Recurring r) async {
    await _r.saveRecurring(r);
    _bump();
  }

  Future<void> deleteRecurring(int id) async {
    await _r.deleteRecurring(id);
    _bump();
  }

  /// Creates transactions for every recurring rule that is due. Returns how many were added.
  Future<int> processRecurring({DateTime? now}) async {
    final today = now ?? DateTime.now();
    final end = DateTime(today.year, today.month, today.day, 23, 59, 59);
    var added = 0;
    for (final r in await _r.recurrings()) {
      if (!r.active) continue;
      var next = r.next;
      var guard = 0;
      while (!next.isAfter(end) && guard++ < 1000) {
        await _r.saveTxn(Txn(
          type: r.type,
          amount: r.amount,
          accountId: r.accountId,
          categoryId: r.categoryId,
          note: r.note,
          date: DateTime(next.year, next.month, next.day, 9),
        ));
        added++;
        next = nextOccurrence(next, r.frequency, anchor: r.anchor);
      }
      if (next != r.next) await _r.saveRecurring(r.copyWith(next: next));
    }
    if (added > 0) _bump();
    return added;
  }

  Future<String> backupJson() async => const JsonEncoder.withIndent(' ').convert(await _r.dump());

  Future<void> restoreJson(String json) async {
    await _r.restore(jsonDecode(json) as Map<String, dynamic>);
    _bump();
  }

  /// Imports a Money Manager .mmbak backup, replacing all data. Returns the parsed plan.
  Future<MmbakPlan> importMmbak(Uint8List bytes) async {
    final plan = await readMmbak(bytes);
    await applyMmbakPlan(_r, plan);
    final s = ref.read(settingsProvider.notifier);
    if (plan.mainCurrency != null) s.setCurrency(plan.mainCurrency!);
    plan.usdRates.forEach(s.setRate);
    _bump();
    return plan;
  }

  Future<void> resetAll() async {
    await _r.reset();
    _bump();
  }
}

final opsProvider = Provider<DataOps>(DataOps.new);
