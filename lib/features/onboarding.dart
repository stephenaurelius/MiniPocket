import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../widgets/cloud_ui.dart';
import '../core/money.dart';
import '../state/providers.dart';
import '../widgets/pickers.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});
  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final controller = PageController();
  int page = 0;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _next() {
    if (page == 2) {
      ref.read(settingsProvider.notifier).finishOnboarding();
    } else {
      controller.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ref.watch(settingsProvider);
    final cur = currencies.firstWhere((c) => c.code == s.currency, orElse: () => currencies.first);

    Widget hero(IconData icon, String title, String body, [Widget? extra]) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [cs.primary, cs.tertiary]),
              ),
              child: Icon(icon, size: 56, color: Colors.white),
            ),
            const SizedBox(height: 32),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(body,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
            if (extra != null) ...[const SizedBox(height: 28), extra],
          ]),
        );

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView(
              controller: controller,
              onPageChanged: (i) => setState(() => page = i),
              children: [
                hero(Icons.account_balance_wallet_rounded, context.tr('ob_title_1'), context.tr('ob_body_1')),
                hero(Icons.insights_rounded, context.tr('ob_title_2'), context.tr('ob_body_2')),
                hero(
                  Icons.tune_rounded,
                  context.tr('ob_title_3'),
                  context.tr('ob_body_3'),
                  Column(children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'en', label: Text('English')),
                        ButtonSegment(value: 'id', label: Text('Indonesia')),
                      ],
                      selected: {s.lang},
                      onSelectionChanged: (v) => ref.read(settingsProvider.notifier).setLang(v.first),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () => showCurrencyPicker(context, ref),
                      icon: const Icon(Icons.payments_rounded),
                      label: Text('${cur.code} (${cur.symbol})'),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => googleSignInFlow(context, ref),
                      icon: const Icon(Icons.cloud_download_rounded),
                      label: Text(context.tr('cloud_restore_google')),
                    ),
                  ]),
                ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 3; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.all(4),
                width: page == i ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: page == i ? cs.primary : cs.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: _next,
                child: Text(context.tr(page == 2 ? 'get_started' : 'next')),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
