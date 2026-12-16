import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/providers.dart';

Color typeColor(TxType t) => switch (t) {
      TxType.expense => kExpense,
      TxType.income => kIncome,
      TxType.transfer => kTransfer,
    };

/// Fades and slides its child in; used for list items and cards.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay; // item index; each step adds ~40ms

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + (delay.clamp(0, 8)) * 40),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: c),
      ),
      child: child,
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.onTrailing});
  final String text;
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(children: [
        Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700))),
        if (trailing != null)
          TextButton(onPressed: onTrailing, child: Text(trailing!)),
      ]),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.icon, required this.title, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(icon, size: 38, color: cs.primary),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ]),
      ),
    );
  }
}

class CatAvatar extends StatelessWidget {
  const CatAvatar({super.key, required this.icon, required this.color, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

class MonthSwitcher extends ConsumerWidget {
  const MonthSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(selectedMonthProvider);
    final fmt = ref.watch(fmtProvider);
    final n = ref.read(selectedMonthProvider.notifier);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => n.shift(-1),
          icon: const Icon(Icons.chevron_left_rounded)),
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final picked = await showMonthPicker(context, m, ref.read(fmtProvider));
          if (picked != null) n.set(picked);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Text(fmt.month(m),
                key: ValueKey(m),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => n.shift(1),
          icon: const Icon(Icons.chevron_right_rounded)),
    ]);
  }
}

Future<DateTime?> showMonthPicker(BuildContext context, DateTime current, Fmt fmt) {
  var year = current.year;
  return showModalBottomSheet<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                  onPressed: () => set(() => year--),
                  icon: const Icon(Icons.chevron_left_rounded)),
              Text('$year', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              IconButton(
                  onPressed: () => set(() => year++),
                  icon: const Icon(Icons.chevron_right_rounded)),
            ]),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (var i = 1; i <= 12; i++)
                  ChoiceChip(
                    showCheckmark: false,
                    label: SizedBox(
                        width: double.infinity,
                        child: Text(fmt.monthShort(DateTime(year, i)),
                            textAlign: TextAlign.center)),
                    selected: current.year == year && current.month == i,
                    onSelected: (_) => Navigator.pop(ctx, DateTime(year, i)),
                  ),
              ],
            ),
          ]),
        ),
      );
    }),
  );
}

class TxnTile extends ConsumerWidget {
  const TxnTile(this.t, {super.key, this.showDate = false, this.onTap});
  final Txn t;
  final bool showDate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoryMapProvider);
    final accs = ref.watch(accountMapProvider);
    final fmt = ref.watch(fmtProvider);
    final cat = cats[t.categoryId];
    final acc = accs[t.accountId];
    final to = accs[t.toAccountId];
    final isTransfer = t.type == TxType.transfer;
    final title = isTransfer
        ? context.tr('transfer')
        : cat == null
            ? context.tr('uncategorized')
            : catLabel(context.nm, cat, cats);
    final sub = [
      if (showDate) fmt.date(t.date),
      if (isTransfer) '${context.nm(acc?.name ?? '?')} → ${context.nm(to?.name ?? '?')}'
      else if (acc != null) context.nm(acc.name),
      if (t.note.isNotEmpty) t.note,
    ].join(' • ');
    final color = typeColor(t.type);
    final sign = switch (t.type) {
      TxType.expense => '-',
      TxType.income => '+',
      TxType.transfer => '',
    };
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: CatAvatar(
        icon: isTransfer ? Icons.swap_horiz_rounded : iconFor(cat?.icon ?? 'more'),
        color: isTransfer ? kTransfer : Color(cat?.color ?? 0xFF64748B),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text('$sign${ref.watch(fmtForProvider)(t.currency).money(t.amount)}',
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15)),
    );
  }
}

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.size = 10});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

void snack(BuildContext context, String msg, {String? action, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
  ));
}

Future<bool> confirm(BuildContext context, String title, String message, {String? okLabel}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(okLabel ?? ctx.tr('delete')),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Eye button that hides or reveals all amounts.
class HideAmountsButton extends ConsumerWidget {
  const HideAmountsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideAmounts));
    return IconButton(
      tooltip: context.tr(hidden ? 'show_amounts' : 'hide_amounts'),
      icon: Icon(hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded),
      onPressed: () => ref.read(settingsProvider.notifier).toggleHideAmounts(),
    );
  }
}
