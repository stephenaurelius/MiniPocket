import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import '../core/icons.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../state/providers.dart';
import 'common.dart';

class CategoryGrid extends ConsumerWidget {
  const CategoryGrid({super.key, required this.type, required this.selectedId, required this.onSelect});
  final TxType type;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final cats = (ref.watch(categoriesProvider).value ?? []).where((c) => c.type == type).toList();
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 0.82,
      children: [
        for (final c in cats)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onSelect(c.id!),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.all(3),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: selectedId == c.id ? Color(c.color).withValues(alpha: 0.14) : null,
                border: Border.all(
                    color: selectedId == c.id ? Color(c.color) : Colors.transparent, width: 1.5),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                CatAvatar(icon: iconFor(c.icon), color: Color(c.color), size: 42),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(context.nm(c.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: cs.onSurface)),
                ),
              ]),
            ),
          ),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            final id = await showCategoryEditor(context, type: type);
            if (id != null) onSelect(id);
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cs.outlineVariant, width: 1.5)),
              child: Icon(Icons.add_rounded, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Text(context.tr('new'), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          ]),
        ),
      ],
    );
  }
}

class AccountPicker extends ConsumerWidget {
  const AccountPicker(
      {super.key, required this.selectedId, required this.onSelect, this.excludeId, this.currency});
  final int? selectedId;
  final int? excludeId;
  final String? currency; // only show accounts in this currency
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curOf = ref.watch(accountCurrencyProvider);
    final accs = (ref.watch(accountsProvider).value ?? [])
        .where((a) => a.id != excludeId && (currency == null || curOf[a.id] == currency))
        .toList();
    final bal = ref.watch(balancesProvider);
    final fmtFor = ref.watch(fmtForProvider);
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final a = accs[i];
          final sel = a.id == selectedId;
          return GestureDetector(
            onTap: () => onSelect(a.id!),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: sel ? Color(a.color).withValues(alpha: 0.14) : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: sel ? Color(a.color) : Colors.transparent, width: 1.5),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                CatAvatar(icon: iconFor(a.icon), color: Color(a.color), size: 36),
                const SizedBox(width: 10),
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.nm(a.name), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(fmtFor(a.currency).money(bal[a.id] ?? 0),
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

final amountFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
];

Future<int?> showCategoryEditor(BuildContext context, {Category? edit, TxType type = TxType.expense}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CategoryEditor(edit: edit, type: type),
  );
}

class _CategoryEditor extends ConsumerStatefulWidget {
  const _CategoryEditor({this.edit, required this.type});
  final Category? edit;
  final TxType type;
  @override
  ConsumerState<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<_CategoryEditor> {
  final name = TextEditingController();
  late String icon;
  late int color;
  late TxType type;
  bool _init = false;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    icon = e?.icon ?? 'more';
    color = e?.color ?? palette[7];
    type = e?.type ?? widget.type;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      final e = widget.edit;
      name.text = e == null ? '' : L10n.of(context).name(e.name);
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return;
    final e = widget.edit;
    final shown = e == null ? '' : L10n.of(context).name(e.name);
    final id = await ref.read(opsProvider).saveCategory(Category(
        id: e?.id,
        name: (e != null && n == shown) ? e.name : n,
        type: type,
        icon: icon,
        color: color));
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr(widget.edit == null ? 'new_category' : 'edit_category'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Row(children: [
            CatAvatar(icon: iconFor(icon), color: Color(color), size: 52),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(hintText: context.tr('name')))),
          ]),
          if (widget.edit == null) ...[
            const SizedBox(height: 14),
            SegmentedButton<TxType>(
              segments: [
                ButtonSegment(value: TxType.expense, label: Text(context.tr('expense'))),
                ButtonSegment(value: TxType.income, label: Text(context.tr('income'))),
              ],
              selected: {type},
              onSelectionChanged: (s) => setState(() => type = s.first),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in palette)
              GestureDetector(
                onTap: () => setState(() => color = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: color == c ? cs.onSurface : Colors.transparent, width: 2.5),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in categoryIconKeys)
              GestureDetector(
                onTap: () => setState(() => icon = k),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: icon == k ? Color(color).withValues(alpha: 0.18) : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    border: Border.all(color: icon == k ? Color(color) : Colors.transparent, width: 1.5),
                  ),
                  child: Icon(iconFor(k), size: 22, color: icon == k ? Color(color) : cs.onSurfaceVariant),
                ),
              ),
          ]),
          const SizedBox(height: 20),
          FilledButton(onPressed: save, child: Text(context.tr('save'))),
        ]),
      ),
    );
  }
}

Future<void> showCurrencyPicker(BuildContext context, WidgetRef ref) {
  final current = ref.read(settingsProvider).currency;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ListView.builder(
        controller: scroll,
        itemCount: currencies.length,
        itemBuilder: (_, i) {
          final c = currencies[i];
          return ListTile(
            leading: CircleAvatar(
                backgroundColor: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                child: Text(c.symbol,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(ctx).colorScheme.primary))),
            title: Text(c.code, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(c.name),
            trailing: c.code == current ? const Icon(Icons.check_circle_rounded) : null,
            onTap: () {
              ref.read(settingsProvider.notifier).setCurrency(c.code);
              Navigator.pop(ctx);
            },
          );
        },
      ),
    ),
  );
}
