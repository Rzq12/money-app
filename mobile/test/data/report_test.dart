import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/period.dart';
import 'package:kasku_plus/data/report.dart';
import 'package:kasku_plus/data/store.dart';

int at(int y, int m, int d, [int h = 12]) => DateTime(y, m, d, h).millisecondsSinceEpoch;

// The rules of src/Analysis.jsx.
void main() {
  Map<String, Rec> recs(List<Rec> extra) => {...defaultRecords(), for (final r in extra) r['id'] as String: r};
  Rec bill(String id, String type, num amount, int time, [Rec x = const {}]) => {
    'id': id,
    'kind': 'bill',
    'type': type,
    'amount': amount,
    'time': time,
    'bookId': 'book-default',
    'accountId': 'acc-cash',
    'categoryId': 'cat-food',
    'memberId': 'mem-me',
    ...x,
  };

  test('the period\'s bills of one type in the current book', () {
    final r = recs([
      bill('a', 'expense', 10, at(2026, 3, 1)),
      bill('b', 'income', 20, at(2026, 3, 2)),
      bill('c', 'expense', 30, at(2026, 4, 1)),
      bill('d', 'expense', 40, at(2026, 3, 5), {'bookId': 'other'}),
      bill('e', 'expense', 50, at(2026, 3, 9), {'deleted': true}),
    ]);
    final got = reportBills(r, const {'bookId': 'book-default'}, 'expense', DateTime(2026, 3), DateTime(2026, 4));
    expect(got.map((b) => b['id']), ['a']);
  });

  test('parts: grouped, largest first, counted, in the main currency', () {
    final r = recs([
      {'id': 'acc-usd', 'kind': 'account', 'name': 'USD', 'currency': 'USD', 'type': 'cash'},
      {'id': 'rate-USD', 'kind': 'rate', 'code': 'USD', 'rate': 16000},
      bill('a', 'expense', 10000, at(2026, 3, 1)),
      bill('b', 'expense', 5000, at(2026, 3, 2), {'categoryId': 'cat-daily'}),
      bill('c', 'expense', 1, at(2026, 3, 3), {'categoryId': 'cat-daily', 'accountId': 'acc-usd'}),
    ]);
    final bills = r.values.where((x) => x['kind'] == 'bill').toList();
    final byCat = reportParts(bills, r, 'IDR', 'category', 'id');
    expect([for (final p in byCat) (p.key, p.value, p.n)], [('cat-daily', 21000.0, 2), ('cat-food', 10000.0, 1)]);
    expect(byCat.first.name, 'Harian');
    final byAcc = reportParts(bills, r, 'IDR', 'account', 'id');
    expect(byAcc.map((p) => p.key), ['acc-usd', 'acc-cash']);
  });

  test('a slice keeps its colour unless it is too close to one already used', () {
    expect(tooClose('#f5a623', '#f5a623'), isTrue);
    expect(tooClose('#0070f3', '#ff0080'), isFalse);
    final r = recs([
      bill('a', 'expense', 100, at(2026, 3, 1)),
      bill('b', 'expense', 50, at(2026, 3, 1), {'categoryId': 'cat-x'}),
      {'id': 'cat-x', 'kind': 'category', 'type': 'expense', 'name': 'X', 'color': '#f5a623'},
    ]);
    final bills = r.values.where((x) => x['kind'] == 'bill').toList();
    final parts = reportParts(bills, r, 'IDR', 'category', 'id');
    expect(parts[0].color, '#f5a623'); // cat-food's own colour
    expect(parts[1].color, '#0070f3'); // the same colour again: the first palette colour not close to one in use
    // Members never use their own colour.
    expect(reportParts(bills, r, 'IDR', 'member', 'id').single.color, '#0070f3');
  });

  test('trend: days of a month, weekdays of a week, months of a year', () {
    final r = recs([bill('a', 'expense', 10, at(2026, 2, 3)), bill('b', 'expense', 5, at(2026, 2, 3, 20)), bill('c', 'expense', 7, at(2026, 2, 28))]);
    final bills = r.values.where((x) => x['kind'] == 'bill').toList();
    final month = reportTrend(bills, r, 'IDR', PeriodUnit.month, DateTime(2026, 2), DateTime(2026, 3), 'id');
    expect(month.length, 28);
    expect(month[2], (label: '3', v: 15.0));
    expect(month.last.v, 7);

    final (ws, we) = periodRange(PeriodUnit.week, DateTime(2026, 2, 3), 'id');
    final week = reportTrend(bills, r, 'IDR', PeriodUnit.week, ws, we, 'id');
    expect(week.map((x) => x.label), ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab']);
    expect(week[2].v, 15); // Tuesday 3 February

    final year = reportTrend(bills, r, 'IDR', PeriodUnit.year, DateTime(2026), DateTime(2027), 'en');
    expect(year.length, 12);
    expect(year[1], (label: 'Feb', v: 22.0));
  });

  test('daily average counts the days so far, today included', () {
    final now = DateTime(2026, 3, 10, 15);
    expect(reportDays(DateTime(2026, 3), DateTime(2026, 4), now), 10); // a running month
    expect(reportDays(DateTime(2026, 2), DateTime(2026, 3), now), 28); // a past month, whole
    expect(reportDays(DateTime(2026, 5), DateTime(2026, 6), now), 1); // a future month
  });
}
