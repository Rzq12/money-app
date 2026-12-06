// The sums behind the split bill and the two calculators, ported from src/logic.js with the same
// rules and tested against the same hand calculations (tests/money.test.js).
import 'dart:math' as math;

import 'store.dart';

num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

/// A split bill's sums: service on the subtotal, tax on subtotal + service, and each person's share
/// of the items they took part in plus the same share of service and tax. An item with no one
/// picked is shared by everyone.
({double subtotal, double service, double tax, double total, List<double> per}) splitTotals(Rec s) {
  final people = (s['people'] as List?) ?? const [];
  final n = people.length;
  final per = List<double>.filled(n, 0);
  var subtotal = 0.0;
  for (final it in (s['items'] as List?) ?? const []) {
    final item = it as Map;
    final price = _n(item['price']).toDouble();
    final picked = ((item['who'] as List?) ?? const []).map((x) => _n(x).toInt()).where((i) => i < n).toList();
    final who = picked.isNotEmpty ? picked : List.generate(n, (i) => i);
    if (who.isEmpty) continue;
    subtotal += price;
    for (final i in who) {
      per[i] += price / who.length;
    }
  }
  final service = subtotal * _n(s['servicePct']) / 100;
  final tax = (subtotal + service) * _n(s['taxPct']) / 100;
  final extra = service + tax;
  return (subtotal: subtotal, service: service, tax: tax, total: subtotal + extra, per: [for (final v in per) subtotal != 0 ? v + extra * (v / subtotal) : 0.0]);
}

/// One month of the mortgage schedule.
typedef KprRow = ({int k, double interest, double principal, double balance});

/// A fixed-rate mortgage (annuity): the monthly payment, totals, and the first 12 months.
({double loan, double dp, int n, double pay, double total, double interest, List<KprRow> rows}) kpr({required double price, required double dpPct, required double ratePct, required double years}) {
  final loan = math.max(0.0, price * (1 - dpPct / 100));
  final n = math.max(1, (years * 12).round());
  final i = ratePct / 1200;
  final pay = i > 0 ? loan * i / (1 - math.pow(1 + i, -n)) : loan / n;
  final rows = <KprRow>[];
  var bal = loan;
  for (var k = 1; k <= math.min(n, 12); k++) {
    final interest = bal * i;
    final principal = pay - interest;
    bal -= principal;
    rows.add((k: k, interest: interest, principal: principal, balance: math.max(0, bal)));
  }
  return (loan: loan, dp: price - loan, n: n, pay: pay, total: pay * n, interest: pay * n - loan, rows: rows);
}

/// The PPh 21 brackets of UU HPP Pasal 17: (upper bound of the yearly taxable income, rate).
const pphBrackets = [(60e6, 0.05), (250e6, 0.15), (500e6, 0.25), (5e9, 0.3), (double.infinity, 0.35)];

/// One bracket's part of the tax.
typedef PphPart = ({double rate, double slice, double tax});

/// Yearly PPh 21 of an employee: 5% job cost up to Rp 6 juta a year, PTKP Rp 54 juta + Rp 4,5 juta if
/// married + Rp 4,5 juta per dependant (at most 3), taxable income rounded down to thousands.
({double annual, double jabatan, double iuran, double neto, double ptkp, double pkp, double tax, double monthly, List<PphPart> parts, double takeHome}) pph21({
  required double gross,
  double bonus = 0,
  double pension = 0,
  bool married = false,
  int deps = 0,
}) {
  final annual = gross * 12 + bonus;
  final jabatan = math.min(annual * 0.05, 6e6);
  final iuran = pension * 12;
  final neto = annual - jabatan - iuran;
  final ptkp = 54e6 + (married ? 4.5e6 : 0) + deps.clamp(0, 3) * 4.5e6;
  final pkp = (math.max(0.0, neto - ptkp) / 1000).floorToDouble() * 1000;
  var tax = 0.0;
  var prev = 0.0;
  final parts = <PphPart>[];
  for (final (cap, rate) in pphBrackets) {
    if (pkp <= prev) break;
    final slice = math.min(pkp, cap) - prev;
    parts.add((rate: rate, slice: slice, tax: slice * rate));
    tax += slice * rate;
    prev = cap;
  }
  return (annual: annual, jabatan: jabatan, iuran: iuran, neto: neto, ptkp: ptkp, pkp: pkp, tax: tax, monthly: tax / 12, parts: parts, takeHome: gross - pension - tax / 12);
}
