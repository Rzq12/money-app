import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/logic.dart';
import 'package:kasku_plus/data/store.dart';

// goalSaved in src/logic.js and paidOf in src/Money.jsx.
void main() {
  Map<String, Rec> recs(List<Rec> extra) => {...defaultRecords(), for (final r in extra) r['id'] as String: r};
  Rec move(String id, num amount, String from, String to, [String goal = 'g1']) => {
    'id': id,
    'kind': 'bill',
    'type': 'transfer',
    'amount': amount,
    'accountId': from,
    'toAccountId': to,
    'goalId': goal,
    'time': 1,
  };

  test('a goal holds its deposits, less what was taken out', () {
    final goal = {'id': 'g1', 'kind': 'goal', 'accountId': 'acc-bank', 'target': 100};
    final r = recs([
      goal,
      move('a', 30, 'acc-cash', 'acc-bank'),
      move('b', 20, 'acc-ewallet', 'acc-bank'),
      move('c', 5, 'acc-bank', 'acc-cash'),
      move('d', 99, 'acc-cash', 'acc-bank', 'other'), // another goal's deposit
      {...move('e', 99, 'acc-cash', 'acc-bank'), 'deleted': true},
      {...move('f', 99, 'acc-cash', 'acc-bank'), 'type': 'expense'},
    ]);
    expect(goalSaved(goal, r, 'IDR'), 45);
  });

  test('a deposit from another currency is counted in the goal account\'s currency', () {
    final goal = {'id': 'g1', 'kind': 'goal', 'accountId': 'acc-bank'};
    final r = recs([
      goal,
      {'id': 'acc-usd', 'kind': 'account', 'currency': 'USD', 'name': 'USD'},
      {'id': 'rate-USD', 'kind': 'rate', 'code': 'USD', 'rate': 16000},
      move('a', 2, 'acc-usd', 'acc-bank'),
    ]);
    expect(goalSaved(goal, r, 'IDR'), 32000);
  });

  test('a debt\'s payments add up', () {
    expect(debtPaid({'payments': []}), 0);
    expect(debtPaid({}), 0);
    expect(
      debtPaid({
        'payments': [
          {'amount': 10, 'time': 1},
          {'amount': 2.5, 'time': 2},
        ],
      }),
      12.5,
    );
  });
}
