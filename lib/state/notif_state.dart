import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../data/notif_parser.dart';
import 'providers.dart';

const _channel = MethodChannel('minipocket/notif');

class NotifState {
  const NotifState({this.pending = const [], this.auto = false, this.accountId, this.enabled = false});
  final List<PendingNotif> pending;
  final bool auto;
  final int? accountId;
  final bool enabled; // notification access granted

  NotifState copy({List<PendingNotif>? pending, bool? auto, int? accountId, bool? enabled}) => NotifState(
        pending: pending ?? this.pending,
        auto: auto ?? this.auto,
        accountId: accountId ?? this.accountId,
        enabled: enabled ?? this.enabled,
      );
}

class NotifNotifier extends Notifier<NotifState> {
  @override
  NotifState build() {
    final p = ref.read(prefsProvider);
    var pending = <PendingNotif>[];
    try {
      pending = (jsonDecode(p.getString('notif_pending') ?? '[]') as List)
          .map((e) => PendingNotif.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {}
    return NotifState(
      pending: pending,
      auto: p.getBool('notif_auto') ?? false,
      accountId: p.getInt('notif_account'),
    );
  }

  void _persist() => ref
      .read(prefsProvider)
      .setString('notif_pending', jsonEncode(state.pending.map((e) => e.toJson()).toList()));

  /// Account used for auto-add and as the default for review: one named like BCA, else the first.
  int? defaultAccount() {
    final accs = ref.read(accountsProvider).value ?? [];
    if (accs.isEmpty) return null;
    if (state.accountId != null && accs.any((a) => a.id == state.accountId)) return state.accountId;
    final bca = accs.where((a) => a.name.toLowerCase().contains('bca'));
    return (bca.isEmpty ? accs.first : bca.first).id;
  }

  /// Persists the resolved account so the native service can auto-add while the app is closed.
  void _rememberAccount() {
    final acc = defaultAccount();
    final p = ref.read(prefsProvider);
    if (acc != null && p.getInt('notif_account') != acc) p.setInt('notif_account', acc);
  }

  void setAuto(bool v) {
    ref.read(prefsProvider).setBool('notif_auto', v);
    if (v) _rememberAccount();
    state = state.copy(auto: v);
    if (v) sync();
  }

  void setAccount(int id) {
    ref.read(prefsProvider).setInt('notif_account', id);
    state = state.copy(accountId: id);
  }

  void remove(String id) {
    state = state.copy(pending: state.pending.where((e) => e.id != id).toList());
    _persist();
  }

  void clear() {
    state = state.copy(pending: []);
    _persist();
  }

  Future<void> openAccessSettings() async {
    if (Platform.isAndroid) await _channel.invokeMethod('openSettings');
  }

  Future<void> openAppInfo() async {
    if (Platform.isAndroid) await _channel.invokeMethod('openAppInfo');
  }

  bool _busy = false;
  Timer? _poll;

  /// Checks for new captures every few seconds while the app process is alive.
  void startPolling() {
    _poll ??= Timer.periodic(const Duration(seconds: 6), (_) => sync());
    ref.onDispose(() => _poll?.cancel());
  }

  /// Pulls captured notifications from the native service and queues or adds them.
  Future<void> sync() async {
    if (!Platform.isAndroid || _busy) return;
    _busy = true;
    try {
      final enabled = await _channel.invokeMethod<bool>('isEnabled') ?? false;
      await ref.read(accountsProvider.future);
      if (state.auto) _rememberAccount();
      final added = await _channel.invokeMethod<int>('added') ?? 0;
      if (added > 0) ref.read(dataVersionProvider.notifier).bump();
      final raw = await _channel.invokeMethod<String>('drain') ?? '[]';
      final known = state.pending.map((e) => e.id).toSet();
      final queue = [...state.pending];
      for (final e in jsonDecode(raw) as List) {
        final m = e as Map<String, dynamic>;
        final id = m['id'] as String;
        if (known.contains(id)) continue;
        final n = parseBankNotification(id, (m['title'] ?? '') as String, (m['text'] ?? '') as String,
            DateTime.fromMillisecondsSinceEpoch((m['time'] as num).toInt()));
        if (n != null) queue.add(n);
      }
      // Persist first so nothing is lost if saving fails part-way.
      state = state.copy(pending: queue, enabled: enabled);
      _persist();
      final acc = defaultAccount();
      if (state.auto && acc != null) {
        for (final n in [...queue]) {
          try {
            await ref.read(opsProvider).saveTxn(Txn(
                  type: n.type,
                  amount: n.amount,
                  accountId: acc,
                  note: n.note,
                  date: n.time,
                ));
          } catch (_) {
            continue;
          }
          state = state.copy(pending: state.pending.where((e) => e.id != n.id).toList());
          _persist();
        }
      }
    } catch (_) {
    } finally {
      _busy = false;
    }
  }
}

final notifProvider = NotifierProvider<NotifNotifier, NotifState>(NotifNotifier.new);
