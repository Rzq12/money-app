import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/money.dart';
import 'package:kasku_plus/i18n.dart';

String nb(String s) => s.replaceAll(' ', ' ');

void main() {
  test('id and en have the same keys', () {
    expect(dict['id']!.keys.toSet(), dict['en']!.keys.toSet());
  });

  test('tr falls back to Indonesian for an unknown language', () {
    expect(tr('fr', 'signIn'), 'Masuk');
    expect(tr('en', 'signIn'), 'Sign in');
  });

  // Same expectations as tests/money.test.js > formatMoney.
  test('formatMoney: min 0, max 2 decimals', () {
    expect(nb(formatMoney(1234.5, 'IDR', 'id')), 'Rp 1.234,5');
    expect(nb(formatMoney(1234.567, 'IDR', 'id')), 'Rp 1.234,57');
    expect(nb(formatMoney(25000, 'IDR', 'id')), 'Rp 25.000');
    expect(formatMoney(1234.5, 'USD', 'en'), r'$1,234.5');
  });

  test('formatMoney: zero, negative, huge, float noise', () {
    expect(nb(formatMoney(0, 'IDR', 'id')), 'Rp 0');
    expect(nb(formatMoney(-5000, 'IDR', 'id')), '-Rp 5.000');
    expect(nb(formatMoney(1e15, 'IDR', 'id')), 'Rp 1.000.000.000.000.000');
    expect(nb(formatMoney(0.1 + 0.2, 'IDR', 'id')), 'Rp 0,3');
  });

  // Same output as Intl.NumberFormat with notation 'compact' (whole, 1 decimal) on the web.
  test('formatMoney compact and whole', () {
    expect(nb(formatMoney(25000, 'IDR', 'id', compact: true)), 'Rp 25 rb');
    expect(nb(formatMoney(1250000, 'IDR', 'id', compact: true)), 'Rp 1,3 jt');
    expect(nb(formatMoney(34650000, 'IDR', 'id', compact: true)), 'Rp 34,7 jt');
    expect(nb(formatMoney(999960, 'IDR', 'id', compact: true)), 'Rp 1 jt');
    expect(nb(formatMoney(1e9, 'IDR', 'id', compact: true)), 'Rp 1 M');
    expect(nb(formatMoney(2.5e12, 'IDR', 'id', compact: true)), 'Rp 2,5 T');
    expect(nb(formatMoney(850, 'IDR', 'id', compact: true)), 'Rp 850');
    expect(nb(formatMoney(12.34, 'IDR', 'id', compact: true)), 'Rp 12,3');
    expect(formatMoney(1250000, 'USD', 'en', compact: true), r'$1.3M');
    expect(formatMoney(1e9, 'USD', 'en', compact: true), r'$1B');
    expect(nb(formatMoney(1234.56, 'IDR', 'id', whole: true)), 'Rp 1.235');
  });
}
