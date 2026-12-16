import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class Currency {
  final String code;
  final String symbol;
  final String name;
  final int decimals;
  const Currency(this.code, this.symbol, this.name, [this.decimals = 2]);
}

const currencies = <Currency>[
  Currency('IDR', 'Rp', 'Indonesian Rupiah', 0),
  Currency('USD', '\$', 'US Dollar'),
  Currency('EUR', '€', 'Euro'),
  Currency('GBP', '£', 'British Pound'),
  Currency('JPY', '¥', 'Japanese Yen', 0),
  Currency('SGD', 'S\$', 'Singapore Dollar'),
  Currency('MYR', 'RM', 'Malaysian Ringgit'),
  Currency('AUD', 'A\$', 'Australian Dollar'),
  Currency('CAD', 'C\$', 'Canadian Dollar'),
  Currency('CNY', 'CN¥', 'Chinese Yuan'),
  Currency('INR', '₹', 'Indian Rupee'),
  Currency('KRW', '₩', 'South Korean Won', 0),
  Currency('THB', '฿', 'Thai Baht'),
  Currency('PHP', '₱', 'Philippine Peso'),
  Currency('VND', '₫', 'Vietnamese Dong', 0),
  Currency('CHF', 'CHF', 'Swiss Franc'),
  Currency('HKD', 'HK\$', 'Hong Kong Dollar'),
  Currency('NZD', 'NZ\$', 'New Zealand Dollar'),
  Currency('AED', 'AED', 'UAE Dirham'),
  Currency('SAR', 'SAR', 'Saudi Riyal'),
  Currency('BRL', 'R\$', 'Brazilian Real'),
  Currency('MXN', 'MX\$', 'Mexican Peso'),
  Currency('TRY', '₺', 'Turkish Lira'),
  Currency('ZAR', 'R', 'South African Rand'),
];

/// Approximate USD value of one unit of each currency. Users can override these in Settings.
const defaultUsdRates = <String, double>{
  'USD': 1,
  'IDR': 0.000061,
  'EUR': 1.08,
  'GBP': 1.27,
  'JPY': 0.0065,
  'SGD': 0.74,
  'MYR': 0.22,
  'AUD': 0.65,
  'CAD': 0.73,
  'CNY': 0.138,
  'INR': 0.012,
  'KRW': 0.00073,
  'THB': 0.028,
  'PHP': 0.0175,
  'VND': 0.00004,
  'CHF': 1.13,
  'HKD': 0.128,
  'NZD': 0.6,
  'AED': 0.272,
  'SAR': 0.267,
  'BRL': 0.19,
  'MXN': 0.055,
  'TRY': 0.03,
  'ZAR': 0.055,
};

double _usd(String code, Map<String, double> overrides) =>
    overrides[code] ?? defaultUsdRates[code] ?? 1;

/// Multiplier that turns an amount in [from] into [to]. An empty code means [defaultCode].
double rateBetween(String from, String to, Map<String, double> overrides, String defaultCode) {
  final f = from.isEmpty ? defaultCode : from;
  final t = to.isEmpty ? defaultCode : to;
  if (f == t) return 1;
  return _usd(f, overrides) / _usd(t, overrides);
}
Currency currencyByCode(String code) =>
    currencies.firstWhere((c) => c.code == code, orElse: () => Currency(code, code, code));

/// Formats money for a currency and UI locale.
class Fmt {
  final Currency currency;
  final String locale;
  final bool hidden;
  static const mask = '\u2022\u2022\u2022\u2022\u2022\u2022';
  final NumberFormat _full;
  final NumberFormat _compact;

  Fmt(this.currency, this.locale, {this.hidden = false})
      : _full = NumberFormat.currency(
            locale: locale, symbol: '${currency.symbol} ', decimalDigits: currency.decimals),
        _compact = NumberFormat.compactCurrency(
            locale: locale, symbol: currency.symbol, decimalDigits: currency.decimals == 0 ? 0 : 1);

  String money(double v) => hidden ? '${currency.symbol} $mask' : _full.format(v);

  String compact(double v) => hidden ? mask : v.abs() < 1000 ? NumberFormat.currency(
          locale: locale, symbol: currency.symbol, decimalDigits: currency.decimals == 0 ? 0 : 0)
      .format(v) : _compact.format(v);

  String signed(double v, {bool negative = false}) =>
      '${negative ? '-' : '+'}${money(v.abs())}';

  String number(double v) =>
      NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: currency.decimals)
          .format(v);

  String date(DateTime d) => DateFormat.yMMMd(locale).format(d);
  String dayHeader(DateTime d) => DateFormat('EEEE, d MMM', locale).format(d);
  String month(DateTime d) => DateFormat.yMMMM(locale).format(d);
  String monthShort(DateTime d) => DateFormat.MMM(locale).format(d);
  String weekdayShort(DateTime d) => DateFormat.E(locale).format(d);
  String time(DateTime d) => DateFormat.Hm(locale).format(d);
}

String percent(double v, {int digits = 0}) => '${(v * 100).toStringAsFixed(digits)}%';

Color amountColor(int typeIndex) => switch (typeIndex) {
      0 => const Color(0xFFEF4444),
      1 => const Color(0xFF16A34A),
      _ => const Color(0xFF3B82F6),
    };
