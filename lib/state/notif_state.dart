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

  void setAuto(bool v) {
    ref.read(prefsProvider).setBool('notif_auto', v);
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

  /// Pulls captured notifications from the native service and queues or adds them.
  Future<void> sync() async {
    if (!Platform.isAndroid) return;
    try {
      final enabled = await _channel.invokeMethod<bool>('isEnabled') ?? false;
      final raw = await _channel.invokeMethod<String>('drain') ?? '[]';
      final known = state.pending.map((e) => e.id).toSet();
      final found = <PendingNotif>[];
      for (final e in jsonDecode(raw) as List) {
        final m = e as Map<String, dynamic>;
        final id = m['id'] as String;
        if (known.contains(id)) continue;
        final n = parseBankNotification(id, (m['title'] ?? '') as String, (m['text'] ?? '') as String,
            DateTime.fromMillisecondsSinceEpoch((m['time'] as num).toInt()));
        if (n != null) found.add(n);
      }
      var queue = [...state.pending];
      final acc = defaultAccount();
      for (final n in found) {
        if (state.auto && acc != null) {
          await ref.read(opsProvider).saveTxn(Txn(
                type: n.type,
                amount: n.amount,
                accountId: acc,
                note: n.note,
                date: n.time,
              ));
        } else {
          queue.add(n);
        }
      }
      queue.sort((a, b) => b.time.compareTo(a.time));
      state = state.copy(pending: queue, enabled: enabled);
      _persist();
    } catch (_) {}
  }
}

final notifProvider = NotifierProvider<NotifNotifier, NotifState>(NotifNotifier.new);
