import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cloud.dart';
import 'providers.dart';

const _prefOn = 'cloud_on';
const _prefLast = 'cloud_last';
const _prefEmail = 'cloud_email';
const prefClientId = 'cloud_cid';
const defaultClientId = '582547453322-g6p1kjqu4rhqjlaovabvj7hrp15olp5q.apps.googleusercontent.com';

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
    final saved = (ref.read(prefsProvider).getBool(_prefOn) ?? false) ? ref.read(prefsProvider).getString(_prefEmail) : null;
    return CloudState(email: saved, lastSync: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last));
  }

  String get clientId => ref.read(prefsProvider).getString(prefClientId) ?? defaultClientId;

  Future<void> setClientId(String id) async {
    await ref.read(prefsProvider).setString(prefClientId, id.trim());
    _svc.serverClientId = id.trim();
  }

  /// Signs in. Returns true when the cloud already holds a backup.
  Future<bool> signIn() async {
    state = CloudState(lastSync: state.lastSync, busy: true);
    _svc.allowUi = true;
    try {
      final email = await _svc.signIn();
      await ref.read(prefsProvider).setString(_prefEmail, email);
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
    await ref.read(prefsProvider).remove(_prefEmail);
    _svc.user = null;
    try {
      await _svc.signOut();
    } catch (_) {}
    state = CloudState(lastSync: state.lastSync);
  }

  /// Replaces local data with the cloud copy. Returns false if there is none.
  Future<bool> restore() async {
    state = CloudState(email: state.email, lastSync: state.lastSync, busy: true);
    _svc.allowUi = true;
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

  static const _every = {
    'hour': Duration(hours: 1),
    'day': Duration(days: 1),
    'week': Duration(days: 7),
    'month': Duration(days: 30),
    'year': Duration(days: 365),
  };

  bool _due() {
    final freq = ref.read(settingsProvider).backupFreq;
    if (freq == 'never') return false;
    final gap = _every[freq];
    if (gap == null) return true;
    final last = state.lastSync;
    return last == null || DateTime.now().difference(last) >= gap;
  }

  /// Called after data changes: backs up shortly after, if the chosen schedule allows.
  void schedule() {
    if (!state.signedIn || !(ref.read(prefsProvider).getBool(_prefOn) ?? false)) return;
    if (!_due()) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 8), uploadNow);
  }

  /// Called on launch/resume: backs up when the scheduled interval has elapsed.
  void checkDue() {
    if (!state.signedIn || state.busy || !(ref.read(prefsProvider).getBool(_prefOn) ?? false)) return;
    final freq = ref.read(settingsProvider).backupFreq;
    if (freq == 'change' || !_due()) return;
    uploadNow();
  }

  Future<void> uploadNow({bool manual = false}) async {
    if (!state.signedIn) return;
    state = CloudState(email: state.email, lastSync: state.lastSync, busy: true);
    _svc.allowUi = manual;
    try {
      await _svc.upload(await ref.read(opsProvider).backupJson());
      final now = DateTime.now();
      await ref.read(prefsProvider).setInt(_prefLast, now.millisecondsSinceEpoch);
      state = CloudState(email: state.email, lastSync: now);
    } catch (e) {
      final quiet = !manual && e is StateError && e.message == 'needs-auth';
      state = CloudState(email: state.email, lastSync: state.lastSync, error: quiet ? null : '$e');
    }
  }
}

final cloudProvider = NotifierProvider<CloudNotifier, CloudState>(CloudNotifier.new);
