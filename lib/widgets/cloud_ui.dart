import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../state/cloud_state.dart';
import 'common.dart';

/// Signs in to Google, offers to restore an existing cloud backup, then enables auto backup.
Future<void> googleSignInFlow(BuildContext context, WidgetRef ref) async {
  final n = ref.read(cloudProvider.notifier);
  if (n.clientId.isEmpty) {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('cloud_cid')),
        content: TextField(
          controller: c,
          decoration: const InputDecoration(hintText: '123456-abc.apps.googleusercontent.com'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    await n.setClientId(c.text);
  }
  try {
    final has = await n.signIn();
    var restored = false;
    if (has && context.mounted) {
      restored = await confirm(context, context.tr('cloud_found'), context.tr('cloud_found_desc'),
          okLabel: context.tr('restore'));
      if (restored) await n.restore();
    }
    await n.enable();
    if (context.mounted) snack(context, context.tr(restored ? 'cloud_restored' : 'cloud_on'));
  } catch (e) {
    if (context.mounted) snack(context, '${context.tr('cloud_fail')}: $e');
  }
}
