// The numbers behind the reports page, ported from src/Analysis.jsx: the period's bills of one type,
// their share by category / account / member, the trend per day or month, and the daily average.
import 'dart:math' as math;

import '../i18n.dart';
import 'logic.dart';
import 'period.dart';
import 'store.dart';

/// Colours for slices whose own colour is missing or too close to one already used (PALETTE).
const reportPalette = ['#0070f3', '#7928ca', '#ff0080', '#f5a623', '#00dfd8', '#ff4d4d', '#29bc9b', '#eb367f', '#f9cb28', '#888888', '#ab570a', '#4c2889'];

List<int> _rgb(String hex) => [
  for (final i in [1, 3, 5]) int.parse(hex.substring(i, i + 2), radix: 16),
];

/// Two colours a reader could mistake for each other in the chart (closer than 70 in RGB).
bool tooClose(String a, String b) {
  final x = _rgb(a), y = _rgb(b);
  final d = math.sqrt(math.pow(x[0] - y[0], 2) + math.pow(x[1] - y[1], 2) + math.pow(x[2] - y[2], 2));
  return d < 70;
}

bool _isHex(Object? c) => c is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(c);

/// The bills of the current book of type [kind] ('expense' or 'income') in [start, end).
List<Rec> reportBills(Map<String, Rec> records, Map<String, Object?> settings, String kind, DateTime start, DateTime end) {
  final book = settings['bookId'] ?? 'book-default';
  final s = start.millisecondsSinceEpoch, e = end.millisecondsSinceEpoch;
  return live(records, 'bill').where((b) {
    final t = (b['time'] as num?) ?? 0;
    return (b['bookId'] ?? 'book-default') == book && b['type'] == kind && t >= s && t < e;
  }).toList();
}

/// One slice of the share chart and row of the list under it.
class ReportPart {
  const ReportPart({required this.key, required this.value, required this.n, required this.name, required this.icon, required this.color});
  final String? key;
  final double value;
  final int n;
  final String name;
  final String? icon;
  final String color;
}

/// The bills grouped by [dim] ('category', 'account' or 'member'), largest first, in the main
/// currency. A slice keeps its record's colour (members have none) unless that colour is too close to
/// one already in the chart; then it takes the first palette colour that is not.
List<ReportPart> reportParts(List<Rec> bills, Map<String, Rec> records, String base, String dim, String lang) {
  final sums = <String?, ({double value, int n})>{};
  for (final b in bills) {
    final key =
        (dim == 'category'
                ? b['categoryId']
                : dim == 'account'
                ? b['accountId']
                : b['memberId'])
            as String?;
    final cur = sums[key] ?? (value: 0.0, n: 0);
    sums[key] = (value: cur.value + billBase(b, records, base), n: cur.n + 1);
  }
  final sorted = sums.entries.toList()..sort((a, b) => b.value.value.compareTo(a.value.value));
  final used = <String>[];
  final parts = <ReportPart>[];
  for (final MapEntry(:key, :value) in sorted) {
    final r = records[key];
    var color = dim != 'member' && _isHex(r?['color']) ? r!['color'] as String : null;
    if (color == null || used.any((u) => tooClose(u, color!))) {
      color = reportPalette.firstWhere((c) => !used.any((u) => tooClose(u, c)), orElse: () => '#888888');
    }
    used.add(color);
    parts.add(ReportPart(key: key, value: value.value, n: value.n, name: nameOf(r, lang), icon: r?['icon'] as String?, color: color));
  }
  return parts;
}

/// Calendar days from [a] to [b] (by date), whatever the clock change in between.
int _days(DateTime a, DateTime b) => (DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inHours / 24).round();

/// The trend: one bar per month for a year, else one per day labelled with the weekday (a week) or
/// the day of the month.
List<({String label, double v})> reportTrend(List<Rec> bills, Map<String, Rec> records, String base, PeriodUnit unit, DateTime start, DateTime end, String lang) {
  final labels = <String>[];
  if (unit == PeriodUnit.year) {
    for (var i = 1; i <= 12; i++) {
      labels.add(monthName(lang, i).substring(0, 3));
    }
  } else {
    for (var i = 0; i < _days(start, end); i++) {
      final d = DateTime(start.year, start.month, start.day + i);
      labels.add(unit == PeriodUnit.week ? weekdayName(lang, d.weekday % 7) : '${d.day}');
    }
  }
  final v = List<double>.filled(labels.length, 0);
  for (final b in bills) {
    final d = DateTime.fromMillisecondsSinceEpoch(((b['time'] as num?) ?? 0).toInt());
    final i = unit == PeriodUnit.year ? d.month - 1 : _days(start, d);
    if (i >= 0 && i < v.length) v[i] += billBase(b, records, base);
  }
  return [for (var i = 0; i < labels.length; i++) (label: labels[i], v: v[i])];
}

/// Days of the period so far, today included: a period that is still running counts up to the end
/// of today. At least one.
int reportDays(DateTime start, DateTime end, DateTime now) {
  final endOfToday = DateTime(now.year, now.month, now.day + 1);
  final stop = end.isBefore(endOfToday) ? end : endOfToday;
  return math.max(1, _days(start, stop));
}
