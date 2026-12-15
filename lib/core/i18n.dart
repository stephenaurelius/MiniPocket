import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'strings_en.dart';
import 'strings_id.dart';

class L10n {
  final String code;
  const L10n(this.code);

  static const supported = [Locale('en'), Locale('id')];
  static const delegate = _L10nDelegate();

  static L10n of(BuildContext c) => Localizations.of<L10n>(c, L10n) ?? const L10n('en');

  Map<String, String> get _m => code == 'id' ? stringsId : stringsEn;

  String t(String key, [Map<String, String>? args]) {
    var s = _m[key] ?? stringsEn[key] ?? key;
    if (args != null) {
      args.forEach((k, v) => s = s.replaceAll('{$k}', v));
    }
    return s;
  }

  /// Translates seeded default names (e.g. `cat.food`) and leaves custom names untouched.
  String name(String n) =>
      (n.startsWith('cat.') || n.startsWith('acc.')) ? t(n) : n;
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();
  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en' || locale.languageCode == 'id';
  @override
  Future<L10n> load(Locale locale) =>
      SynchronousFuture(L10n(locale.languageCode == 'id' ? 'id' : 'en'));
  @override
  bool shouldReload(_L10nDelegate old) => false;
}

extension TrX on BuildContext {
  String tr(String key, [Map<String, String>? args]) => L10n.of(this).t(key, args);
  String nm(String name) => L10n.of(this).name(name);
}
