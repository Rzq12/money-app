import 'package:intl/intl.dart';

String _locale(String lang) => lang == 'id' ? 'id_ID' : 'en_US';

/// Currency with 0 to 2 decimals, matching formatMoney in src/store.js (Intl.NumberFormat):
/// "Rp 1.234,5" in Indonesian, "$1,234.5" in English, minus sign before the symbol.
/// [whole] drops the decimals; [compact] shortens with one decimal: "Rp 1,3 jt", "$1.3M".
String formatMoney(num value, String currency, String lang, {bool whole = false, bool compact = false}) {
  final loc = _locale(lang);
  final v = value.isFinite ? value : 0;
  final symbol = NumberFormat.simpleCurrency(locale: loc, name: currency).currencySymbol;
  // id-ID puts a no-break space after the symbol; en-US only after a letter code such as "IDR".
  final gap = lang == 'id' || RegExp(r'[A-Za-z]$').hasMatch(symbol) ? ' ' : '';
  final digits = compact ? _compact(v.abs(), lang) : NumberFormat(whole ? '#,##0' : '#,##0.##', loc).format(v.abs());
  final negative = v < 0 && digits.replaceAll(RegExp(r'[^1-9]'), '').isNotEmpty;
  return '${negative ? '-' : ''}$symbol$gap$digits';
}

// Units of Intl's compact notation, largest first: id-ID "rb jt M T", en-US "K M B T".
const _compactUnits = {
  'id': [(1e12, 'T'), (1e9, 'M'), (1e6, 'jt'), (1e3, 'rb')],
  'en': [(1e12, 'T'), (1e9, 'B'), (1e6, 'M'), (1e3, 'K')],
};

String _compact(num v, String lang) {
  final units = _compactUnits[lang == 'id' ? 'id' : 'en']!;
  final fmt = NumberFormat('#,##0.#', _locale(lang));
  // One decimal, half away from zero (Intl rounds 34.65 jt to 34,7 jt); 999,96 rb becomes 1 jt.
  for (var i = 0; i < units.length; i++) {
    final (size, unit) = units[i];
    if (v < size) continue;
    final x = (v / size * 10).round() / 10;
    if (x >= 1000 && i > 0) return '${fmt.format((v / units[i - 1].$1 * 10).round() / 10)}${lang == 'id' ? ' ' : ''}${units[i - 1].$2}';
    return '${fmt.format(x)}${lang == 'id' ? ' ' : ''}$unit';
  }
  final small = (v * 10).round() / 10;
  if (small >= 1000) return '1${lang == 'id' ? ' rb' : 'K'}';
  return fmt.format(small);
}

/// An amount kept out of sight: the currency symbol stays, the digits become dots ("Rp ••••••").
String maskMoney(String currency, String lang) => formatMoney(0, currency, lang).replaceFirst('0', '••••••');
