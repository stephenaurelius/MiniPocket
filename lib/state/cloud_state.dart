import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cloud.dart';
import 'providers.dart';

const _prefOn = 'cloud_on';
const _prefLast = 'cloud_last';
const prefClientId = 'cloud_cid';
const defaultClientId = '582547453322-dddd7kvaf07p45go0dl04asrbkic4e9i.apps.googleusercontent.com';

class CloudState {
  final String? email;
  final bool busy;
  final DateTime? lastSync;
  final String? error;
  const CloudState({this.email, this.busy = false, this.lastSync, this.error});
  bool get signedIn => email != null;
}

class CloudNotifier extends Notifier<CloudState> {
  final _svc = CloudService();
  Timer? _timer;

  @override
  CloudState build() {
    ref.onDispose(() => _timer?.cancel());
    final last = ref.read(prefsProvider).getInt(_prefLast);
    _svc.serverClientId = clientId;
    Future.microtask(_resume);
    return CloudState(lastSync: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last));
  }

  Future<void> _resume() async {
    if (!(ref.read(prefsProvider).getBool(_prefOn) ?? false)) return;
    try {
      final email = await _svc.silent();
      if (email != null) state = CloudState(email: email, lastSync: state.lastSync);
    } catch (_) {}
  }

  String get clientId => ref.read(prefsProvider).getString(prefClientId) ?? defaultClientId;

  Future<void> setClientId(String id) async {
    await ref.read(prefsProvider).setString(prefClientId, id.trim());
    _svc.serverClientId = id.trim();
  }

  /// Signs in. Returns true when the cloud already holds a backup.
  Future<bool> signIn() async {
    state = CloudState(lastSync: state.lastSync, busy: true);
    try {
      final email = await _svc.signIn();
      state = CloudState(email: email, lastSync: state.lastSync, busy: true);
      final has = await _svc.hasBackup();
      state = CloudState(email: email, lastSync: state.lastSync);
      return has;
    } catch (e) {
      state = CloudState(lastSync: state.lastSync, error: '$e');
      rethrow;
    }
  }

  /// Marks the account as active so automatic uploads begin.
  Future<void> enable() async {
    await ref.read(prefsProvider).setBool(_prefOn, true);
    await uploadNow();
  }

  Future<void> signOut() async {
    _timer?.cancel();
    await ref.read(prefsProvider).setBool(_prefOn, false);
    try {
      await _svc.signOut();
    } catch (_) {}
    state = CloudState(lastSync: state.lastSync);
  }

  /// Replaces local data with the cloud copy. Returns false if there is none.
  Future<bool> restore() async {
    state = CloudState(email: state.email, lastSync: state.lastSync, busy: true);
    try {
      final json = await _svc.download();
      if (json != null) await ref.read(opsProvider).restoreJson(json);
      state = CloudState(email: state.email, lastSync: state.lastSync);
      return json != null;
    } catch (e) {
      state = CloudState(email: state.email, lastSync: state.lastSync, error: '$e');
      rethrow;
    }
  }

  void schedule() {
    if (!state.signedIn || !(ref.read(prefsProvider).getBool(_prefOn) ?? false)) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 8), uploadNow);
  }

  Future<void> uploadNow() async {
    if (!state.signedIn) return;
    state = CloudState(email: state.email, lastSync: state.lastSync, busy: true);
    try {
      await _svc.upload(await ref.read(opsProvider).backupJson());
      final now = DateTime.now();
      await ref.read(prefsProvider).setInt(_prefLast, now.millisecondsSinceEpoch);
      state = CloudState(email: state.email, lastSync: now);
    } catch (e) {
      state = CloudState(email: state.email, lastSync: state.lastSync, error: '$e');
    }
  }
}

final cloudProvider = NotifierProvider<CloudNotifier, CloudState>(CloudNotifier.new);
