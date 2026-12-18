import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/i18n.dart';
import 'core/theme.dart';
import 'features/lock.dart';
import 'features/onboarding.dart';
import 'features/shell.dart';
import 'state/cloud_state.dart';
import 'state/notif_state.dart';
import 'state/providers.dart';

class MiniPocketApp extends ConsumerStatefulWidget {
  const MiniPocketApp({super.key});
  @override
  ConsumerState<MiniPocketApp> createState() => _MiniPocketAppState();
}

class _MiniPocketAppState extends ConsumerState<MiniPocketApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(opsProvider).processRecurring();
      ref.read(notifProvider.notifier).sync();
      ref.read(notifProvider.notifier).startPolling();
      ref.read(settingsProvider.notifier).refreshRates();
      ref.read(cloudProvider.notifier).checkDue();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && ref.read(settingsProvider).lockEnabled) {
      ref.read(lockedProvider.notifier).lock();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(opsProvider).processRecurring();
      ref.read(notifProvider.notifier).sync();
      ref.read(settingsProvider.notifier).refreshRates();
      ref.read(cloudProvider.notifier).checkDue();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataVersionProvider, (_, _) => ref.read(cloudProvider.notifier).schedule());
    ref.watch(cloudProvider);
    final s = ref.watch(settingsProvider);
    final locked = ref.watch(lockedProvider);
    final seed = Color(s.accent);
    final Widget home = !s.onboarded
        ? const OnboardingPage()
        : (s.lockEnabled && locked ? const LockScreen() : const Shell());
    return MaterialApp(
      title: 'MiniPocket',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, seed),
      darkTheme: buildTheme(Brightness.dark, seed),
      themeMode: s.theme,
      locale: Locale(s.lang),
      supportedLocales: L10n.supported,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: KeyedSubtree(key: ValueKey(home.runtimeType), child: home),
      ),
    );
  }
}
