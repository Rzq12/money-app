// Calendar periods, as periodRange / shiftPeriod / periodLabel in src/ui.jsx and rangeOf in
// src/logic.js. Periods are local time, from 00:00 on the first day to 00:00 after the last.
import '../i18n.dart';

enum PeriodUnit { week, month, year }

/// First day of the week, 0 = Sunday ... 6 = Saturday. Indonesian and US English both start on
/// Sunday (MECHANICS #4), and those are the app's two languages.
int firstDayOfWeek(String lang) => 0;

/// [start, end) of the period holding [anchor].
(DateTime, DateTime) periodRange(PeriodUnit unit, DateTime anchor, String lang) {
  switch (unit) {
    case PeriodUnit.year:
      return (DateTime(anchor.year), DateTime(anchor.year + 1));
    case PeriodUnit.week:
      final back = (anchor.weekday % 7 - firstDayOfWeek(lang) + 7) % 7;
      final s = DateTime(anchor.year, anchor.month, anchor.day - back);
      return (s, DateTime(s.year, s.month, s.day + 7));
    case PeriodUnit.month:
      return (DateTime(anchor.year, anchor.month), DateTime(anchor.year, anchor.month + 1));
  }
}

/// An anchor [dir] periods before (negative) or after (positive) [anchor].
DateTime shiftPeriod(PeriodUnit unit, DateTime anchor, int dir) => switch (unit) {
      PeriodUnit.year => DateTime(anchor.year + dir, anchor.month),
      PeriodUnit.week => DateTime(anchor.year, anchor.month, anchor.day + 7 * dir),
      PeriodUnit.month => DateTime(anchor.year, anchor.month + dir),
    };

/// "Desember 2026", "2026", or "13 Des – 19 Des" for a week.
String periodLabel(PeriodUnit unit, DateTime anchor, String lang) {
  final (s, e) = periodRange(unit, anchor, lang);
  switch (unit) {
    case PeriodUnit.year:
      return '${s.year}';
    case PeriodUnit.week:
      final end = DateTime(e.year, e.month, e.day - 1);
      return '${s.day} ${monthName(lang, s.month).substring(0, 3)} – ${end.day} ${monthName(lang, end.month).substring(0, 3)}';
    case PeriodUnit.month:
      return '${monthName(lang, s.month)} ${s.year}';
  }
}
