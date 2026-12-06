import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/tools.dart';

// The hand calculations of tests/money.test.js.
void main() {
  test('kpr: Rp 500 jt, DP 20%, 7%, 15 years', () {
    final r = kpr(price: 500e6, dpPct: 20, ratePct: 7, years: 15);
    const i = 0.07 / 12, n = 180, loan = 400e6;
    final pay = loan * i * math.pow(1 + i, n) / (math.pow(1 + i, n) - 1);
    expect((r.loan, r.dp, r.n), (loan, 100e6, 180));
    expect(r.pay.round(), 3595313);
    expect(r.pay, closeTo(pay, 1e-6));
    var bal = loan;
    for (var k = 0; k < n; k++) {
      bal = bal * (1 + i) - r.pay;
    }
    expect(bal.abs(), lessThan(1));
    expect(r.rows.first.interest, closeTo(loan * i, 1e-6));
    expect(r.rows.length, 12);
  });

  test('kpr: 0% interest and 100% DP', () {
    expect(kpr(price: 120e6, dpPct: 0, ratePct: 0, years: 1).pay, 10e6);
    expect(kpr(price: 120e6, dpPct: 100, ratePct: 7, years: 1).pay, 0);
  });

  test('pph21: Rp 10 jt/bulan TK/0 is Rp 250.000 a month', () {
    final r = pph21(gross: 10e6);
    expect([r.annual, r.jabatan, r.neto, r.ptkp, r.pkp, r.tax, r.monthly], [120e6, 6e6, 114e6, 54e6, 60e6, 3e6, 250000]);
  });

  test('pph21: Rp 20 jt/bulan K/1 and four brackets at Rp 60 jt', () {
    final r = pph21(gross: 20e6, married: true, deps: 1);
    expect((r.ptkp, r.pkp), (63e6, 171e6));
    expect(r.tax, closeTo(19.65e6, 0.01));
    expect(pph21(gross: 60e6).tax, closeTo(142e6, 0.01));
  });

  test('pph21: PKP rounded down to thousands, dependants capped at 3', () {
    expect(pph21(gross: 5000100).pkp % 1000, 0);
    expect(pph21(gross: 10e6, deps: 5).ptkp, 54e6 + 3 * 4.5e6);
  });

  test('splitTotals: service, then tax on subtotal + service; shares add up', () {
    final r = splitTotals({
      'people': ['A', 'B', 'C'],
      'items': [
        {'price': 100000, 'who': []},
      ],
      'servicePct': 5,
      'taxPct': 10,
    });
    expect([r.subtotal, r.service, r.tax, r.total], [100000, 5000, 10500, 115500]);
    expect(r.per.fold(0.0, (a, v) => a + v), closeTo(115500, 1e-6));
  });

  test('splitTotals: an item goes only to the people picked for it', () {
    final r = splitTotals({
      'people': ['A', 'B'],
      'items': [
        {'price': 30000, 'who': [0]},
        {'price': 20000, 'who': []},
      ],
    });
    expect(r.per, [40000, 10000]);
  });
}
