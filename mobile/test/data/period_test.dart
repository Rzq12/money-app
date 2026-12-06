import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/period.dart';

// Same expectations as tests/money.test.js > week starts on Sunday, month and leap-year edges.
void main() {
  test('week starts on Sunday 00:00 for id and en (MECHANICS #4)', () {
    expect(firstDayOfWeek('id'), 0);
    expect(firstDayOfWeek('en'), 0);
    final (s, e) = periodRange(PeriodUnit.week, DateTime(2026, 11, 18, 12), 'id'); // Wednesday
    expect(s, DateTime(2026, 11, 15));
    expect(e, DateTime(2026, 11, 22));
    expect(periodRange(PeriodUnit.week, DateTime(2026, 11, 15), 'id').$1, DateTime(2026, 11, 15)); // Sunday opens its week
    expect(periodRange(PeriodUnit.week, DateTime(2026, 11, 21, 23, 59), 'id').$1, DateTime(2026, 11, 15)); // Saturday 23:59
  });

  test('month and year ranges, including leap February and the year end', () {
    expect(periodRange(PeriodUnit.month, DateTime(2028, 2, 29, 23), 'id'), (DateTime(2028, 2), DateTime(2028, 3)));
    expect(periodRange(PeriodUnit.month, DateTime(2026, 12, 31), 'id'), (DateTime(2026, 12), DateTime(2027)));
    expect(periodRange(PeriodUnit.year, DateTime(2026, 6, 1), 'id'), (DateTime(2026), DateTime(2027)));
  });

  test('shiftPeriod moves by whole periods without skipping short months', () {
    expect(shiftPeriod(PeriodUnit.month, DateTime(2026, 1, 31), 1), DateTime(2026, 2));
    expect(shiftPeriod(PeriodUnit.month, DateTime(2026, 1, 15), -1), DateTime(2025, 12));
    expect(shiftPeriod(PeriodUnit.week, DateTime(2026, 12, 30), 1), DateTime(2027, 1, 6));
    expect(shiftPeriod(PeriodUnit.year, DateTime(2026, 5, 9), -1), DateTime(2025, 5));
  });

  test('periodLabel reads like the web', () {
    expect(periodLabel(PeriodUnit.month, DateTime(2026, 12, 6), 'id'), 'Desember 2026');
    expect(periodLabel(PeriodUnit.month, DateTime(2026, 12, 6), 'en'), 'December 2026');
    expect(periodLabel(PeriodUnit.year, DateTime(2026, 12, 6), 'id'), '2026');
    expect(periodLabel(PeriodUnit.week, DateTime(2026, 12, 30), 'id'), '27 Des – 2 Jan');
  });
}
