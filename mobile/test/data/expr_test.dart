import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/expr.dart';

String typed(List<String> keys, [String from = '']) => keys.fold(from, pressKey);

// The same rules as press / evalExpr / formatExpr in src/BillEditor.jsx.
void main() {
  test('digits, sums and the result', () {
    expect(typed(['2', '5', '0', '0', '0']), '25000');
    expect(typed(['5', '+', '1', '0']), '5+10');
    expect(evalExpr('5+10'), 15);
    expect(evalExpr('5-10'), -5);
    expect(evalExpr('8999.5+1200'), 10199.5);
    expect(evalExpr('0.1+0.2'), 0.3);
    expect(evalExpr(''), 0);
    expect(evalExpr('1.'), 1);
  });

  test('an operator needs a number before it, and a second one replaces the first', () {
    expect(typed(['+']), '');
    expect(typed(['5', '+', '-']), '5-');
    expect(hasOp('5'), isFalse);
    expect(hasOp('5+'), isTrue);
    expect(hasOp('5+1'), isTrue);
  });

  test('decimals: one mark, two places, a leading 0 when the number starts with it', () {
    expect(typed(['.']), '0.');
    expect(typed(['1', '.', '.', '5']), '1.5');
    expect(typed(['1', '.', '2', '5', '9']), '1.25');
    expect(typed(['1', '+', '.']), '1+0.');
  });

  test('no leading zeros, twelve digits per number, delete', () {
    expect(typed(['0', '0', '7']), '7');
    expect(typed(List.filled(13, '9')), '999999999999');
    expect(typed(['9', '+', '1', '2']), '9+12');
    expect(typed(['1', '2', 'del']), '1');
    expect(typed(['del']), '');
  });

  test('the expression reads in the language style', () {
    expect(formatExpr('8999.5+1200', 'id'), '8.999,5+1.200');
    expect(formatExpr('8999.5+1200', 'en'), '8,999.5+1,200');
    expect(formatExpr('1000000', 'id'), '1.000.000');
    expect(decimalMark('id'), ',');
    expect(decimalMark('en'), '.');
  });

  test('numbers are written and saved as on the web', () {
    expect(numText(25000), '25000');
    expect(numText(25000.0), '25000');
    expect(numText(12.5), '12.5');
    expect(cleanNum(25000.0), isA<int>());
    expect(cleanNum(12.5), 12.5);
  });

  test('tags split on spaces, commas and #, without repeats, at most six', () {
    expect(parseTags('#liburan bali, liburan'), ['liburan', 'bali']);
    expect(parseTags('  '), isEmpty);
    expect(parseTags('a b c d e f g'), ['a', 'b', 'c', 'd', 'e', 'f']);
  });
}
