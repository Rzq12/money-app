// The bill editor's amount keypad, ported from src/BillEditor.jsx: the typed expression ("8999.5+1200"),
// what each key does to it, its sum, and how it reads on screen.

final _part = RegExp(r'[+-]?[0-9.]+');
final _ops = RegExp(r'[+-]');

/// parseFloat for one part of the expression: "1." is 1, "." is 0.
double _float(String s) {
  final m = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)').firstMatch(s);
  return m == null ? 0 : double.parse(m.group(0)!);
}

/// The sum of the expression, rounded to cents like Math.round(x * 100) / 100.
double evalExpr(String s) {
  final sum = _part.allMatches(s).fold<double>(0, (a, m) => a + _float(m.group(0)!));
  return (sum * 100 + 0.5).floorToDouble() / 100;
}

/// True when the expression still holds a sum to work out ("5+10"), not just a number.
bool hasOp(String s) => RegExp(r'[0-9.][+-]').hasMatch(s);

/// The expression after key [k]: a digit, '.', '+', '-' or 'del'. The same limits as the web:
/// one decimal mark and two decimals per number, 12 digits per number, no leading zeros, an operator
/// only after a number (a second one replaces the first).
String pressKey(String e, String k) {
  String drop(String s) => s.isEmpty ? s : s.substring(0, s.length - 1);
  if (k == 'del') return drop(e);
  if (k == '+' || k == '-') return e.isEmpty ? e : (_ops.hasMatch(e[e.length - 1]) ? drop(e) + k : e + k);
  final last = e.split(_ops).last;
  if (k == '.') return last.contains('.') ? e : e + (last.isEmpty ? '0.' : '.');
  if (last.contains('.') && last.split('.')[1].length >= 2) return e;
  if (last.replaceFirst('.', '').length >= 12) return e;
  return last == '0' ? drop(e) + k : e + k;
}

/// The decimal mark of [lang]: a comma in Indonesian, a point in English.
String decimalMark(String lang) => lang == 'id' ? ',' : '.';

/// The expression with thousands grouped in the style of [lang]: "8999.5+1200" reads "8.999,5+1.200"
/// in Indonesian and "8,999.5+1,200" in English. Only the display changes.
String formatExpr(String s, String lang) {
  final group = lang == 'id' ? '.' : ',';
  return s.replaceAllMapped(RegExp(r'[0-9.]+'), (m) {
    final parts = m.group(0)!.split('.');
    final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => group);
    return parts.length == 1 ? grouped : grouped + decimalMark(lang) + parts[1];
  });
}

/// A number as JavaScript's String(n) writes it: 25000, not 25000.0.
String numText(num v) => v == v.truncateToDouble() && v.abs() < 1e15 ? '${v.toInt()}' : '$v';

/// A whole amount as an int, so the saved JSON matches the web's (25000, not 25000.0).
num cleanNum(double v) => v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt() : v;

/// The tags typed in the editor: split on spaces, commas and '#', without repeats, at most six.
List<String> parseTags(String s) => s.split(RegExp(r'[,\s#]+')).where((t) => t.isNotEmpty).toSet().take(6).toList();
