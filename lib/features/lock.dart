import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../core/i18n.dart';
import '../state/providers.dart';

Future<bool> authenticateBiometric(String reason) async {
  try {
    final auth = LocalAuthentication();
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(localizedReason: reason);
  } catch (_) {
    return false;
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({required this.length, required this.filled, required this.onDigit, required this.onBack, this.extra});
  final int length, filled;
  final ValueChanged<String> onDigit;
  final VoidCallback onBack;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget key(Widget child, VoidCallback? onTap) => Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            width: 72,
            height: 72,
            child: onTap == null
                ? const SizedBox()
                : InkResponse(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTap();
                    },
                    radius: 40,
                    child: Center(child: child)),
          ),
        );
    Widget digit(String d) => key(Text(d, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)), () => onDigit(d));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.all(8),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < filled ? cs.primary : Colors.transparent,
              border: Border.all(color: cs.primary, width: 2),
            ),
          ),
      ]),
      const SizedBox(height: 24),
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9']
      ])
        Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) digit(d)]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        key(extra ?? const SizedBox(), extra == null ? null : () {}),
        digit('0'),
        key(const Icon(Icons.backspace_outlined), onBack),
      ]),
    ]);
  }
}

/// Full-screen lock gate.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});
  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String pin = '';
  bool error = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(settingsProvider).biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
    }
  }

  Future<void> _bio() async {
    final ok = await authenticateBiometric(context.tr('unlock_reason'));
    if (ok && mounted) ref.read(lockedProvider.notifier).unlock();
  }

  void _digit(String d) {
    if (pin.length >= 4) return;
    setState(() {
      pin += d;
      error = false;
    });
    if (pin.length == 4) {
      final ok = hashPin(pin) == ref.read(settingsProvider).pinHash;
      if (ok) {
        ref.read(lockedProvider.notifier).unlock();
      } else {
        HapticFeedback.heavyImpact();
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) {
            setState(() {
              pin = '';
              error = true;
            });
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bio = ref.watch(settingsProvider).biometric;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_rounded, size: 48, color: cs.primary),
              const SizedBox(height: 12),
              Text('MiniPocket', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(error ? context.tr('wrong_pin') : context.tr('enter_pin'),
                  style: TextStyle(color: error ? cs.error : cs.onSurfaceVariant)),
              const SizedBox(height: 28),
              _PinPad(
                length: 4,
                filled: pin.length,
                onDigit: _digit,
                onBack: () => setState(() => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1)),
                extra: bio ? const Icon(Icons.fingerprint_rounded, size: 32) : null,
              ),
              if (bio)
                TextButton.icon(onPressed: _bio, icon: const Icon(Icons.fingerprint_rounded), label: Text(context.tr('use_biometric'))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sets up a new PIN (enter + confirm). Returns the PIN or null.
Future<String?> showPinSetup(BuildContext context) {
  return Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _PinSetup()));
}

class _PinSetup extends StatefulWidget {
  const _PinSetup();
  @override
  State<_PinSetup> createState() => _PinSetupState();
}

class _PinSetupState extends State<_PinSetup> {
  String pin = '';
  String? first;
  bool mismatch = false;

  void _digit(String d) {
    if (pin.length >= 4) return;
    setState(() {
      pin += d;
      mismatch = false;
    });
    if (pin.length == 4) {
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        if (first == null) {
          setState(() {
            first = pin;
            pin = '';
          });
        } else if (first == pin) {
          Navigator.pop(context, pin);
        } else {
          setState(() {
            first = null;
            pin = '';
            mismatch = true;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(context.tr(first == null ? 'create_pin' : 'confirm_pin'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(mismatch ? context.tr('pin_mismatch') : '',
                style: TextStyle(color: cs.error)),
            const SizedBox(height: 22),
            _PinPad(
              length: 4,
              filled: pin.length,
              onDigit: _digit,
              onBack: () => setState(() => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1)),
            ),
          ]),
        ),
      ),
    );
  }
}
