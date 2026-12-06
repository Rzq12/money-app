// The expectations of tests/data.test.js, tests/fixes.test.js and tests/money.test.js for the
// logic ported to lib/data/logic.dart. Bug ids match the QA report.
import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/logic.dart';
import 'package:kasku_plus/data/store.dart';

int T(int y, int m, int d, [int h = 12, int mi = 0]) => DateTime(y, m, d, h, mi).millisecondsSinceEpoch;
const settings = <String, Object?>{'lang': 'id', 'currency': 'IDR', 'lastAccountId': 'acc-cash', 'bookId': 'book-default'};
Rec rec(Rec x) => {'id': 'r1', 'kind': 'recurring', 'type': 'expense', 'amount': 50000, 'categoryId': 'cat-food', 'accountId': 'acc-cash', 'bookId': 'book-default', 'active': true, ...x};

void main() {
  group('runRecurring', () {
    test('monthly on the 31st: Feb 28, never twice when run again', () {
      final store = RecordStore(MemoryDisk());
      store.put(rec({'freq': 'monthly', 'next': T(2026, 1, 31, 9), 'day': 31}));
      expect(runRecurring(store, T(2026, 11, 18)), 10);
      expect(runRecurring(store, T(2026, 11, 18)), 0);
      final days = live(store.records, 'bill').map((b) => dayKeyOf(b['time']! as num)).toList();
      expect(days, containsAll(['2026-02-28', '2026-03-31', '2026-04-30']));
    });

    test('leap year: Jan 31 2028 -> Feb 29 2028', () {
      final store = RecordStore(MemoryDisk());
      store.put(rec({'freq': 'monthly', 'next': T(2028, 1, 31, 9), 'day': 31}));
      runRecurring(store, T(2028, 3, 1));
      expect(live(store.records, 'bill').map((b) => dayKeyOf(b['time']! as num)), contains('2028-02-29'));
    });

    test('BUG-014: a daily schedule not opened for 500 days catches up in one go', () {
      final store = RecordStore(MemoryDisk());
      final now = T(2026, 11, 18, 10);
      store.put(rec({'freq': 'daily', 'next': now - 500 * 86400000}));
      expect(runRecurring(store, now), 501);
    });

    test('BUG-002: a bill deleted on another device stays deleted when a stale device runs the schedule', () {
      final store = RecordStore(MemoryDisk());
      store.put(rec({'freq': 'monthly', 'next': T(2026, 11, 1, 9), 'day': 1}));
      runRecurring(store, T(2026, 11, 18));
      store.merge([
        {'id': 'r1@2026-11-01', 'kind': 'bill', 'type': 'expense', 'amount': 50000, 'deleted': true, 'updatedAt': DateTime.now().millisecondsSinceEpoch - 60000},
      ]);
      expect(store.records['r1@2026-11-01']!['deleted'], true);
    });

    test('BUG-002: a pause made on another device wins over the schedule moving on here', () {
      final store = RecordStore(MemoryDisk());
      store.put({'id': 'r1', 'kind': 'recurring', 'type': 'expense', 'amount': 1, 'categoryId': 'cat-food', 'accountId': 'acc-cash', 'bookId': 'book-default', 'freq': 'monthly', 'day': 1, 'next': T(2026, 11, 1, 9), 'active': true}, at: 1000);
      runRecurring(store, T(2026, 11, 18));
      store.merge([
        {...store.records['r1']!, 'next': T(2026, 11, 1, 9), 'active': false, 'updatedAt': 5000},
      ]);
      expect(store.records['r1']!['active'], false);
    });

    test('BUG-015: resuming a paused schedule waits for its next date', () {
      expect(nextAfter(T(2026, 9, 5, 9), 'monthly', 5, T(2026, 11, 18)), T(2026, 12, 5, 9));
    });

    test('a made bill copies the schedule and the schedule moves on', () {
      final store = RecordStore(MemoryDisk());
      store.put(rec({'freq': 'weekly', 'next': T(2026, 11, 2, 9), 'note': 'kos', 'memberId': 'mem-partner'}));
      runRecurring(store, T(2026, 11, 10));
      final b = store.records['r1@2026-11-02']!;
      expect([b['type'], b['amount'], b['note'], b['categoryId'], b['memberId'], b['recurringId'], b['updatedAt']], ['expense', 50000, 'kos', 'cat-food', 'mem-partner', 'r1', T(2026, 11, 2, 9)]);
      expect(store.records['r1@2026-11-09'], isNotNull);
      expect(store.records['r1']!['next'], T(2026, 11, 16, 9));
    });
  });

  group('quick entry', () {
    test('parseNumber understands Indonesian and English separators', () {
      expect(parseNumber('1.250.000'), 1250000);
      expect(parseNumber('Rp 25.000,50'), 25000.5);
      expect(parseNumber('1,5'), 1.5);
      expect(parseNumber('(25.000)'), -25000);
      expect(parseNumber('1,250,000.75'), 1250000.75);
      expect(parseNumber('').isNaN, true);
    });

    test('BUG-016: a unit or Rp beats a bare number; otherwise the largest number wins', () {
      expect(parseAmount('makan 2 porsi 25rb')?.value, 25000);
      expect(parseAmount('gaji 5 juta tanggal 25')?.value, 5e6);
      expect(parseAmount('beli 3 kopi 45000')?.value, 45000);
      expect(parseAmount('Rp 12.500 parkir 2 jam')?.value, 12500);
      expect(parseAmount('tidak ada angka'), isNull);
    });

    test('parseQuick finds the type, category and note', () {
      final store = RecordStore(MemoryDisk());
      final q = parseQuick('makan siang 25rb', store.records)!;
      expect([q.type, q.amount, q.note, q.category?['id'], q.how], ['expense', 25000, 'makan siang', 'cat-food', 'name']);
      final g = parseQuick('gajian 5 juta', store.records)!;
      expect([g.type, g.category?['id'], g.how], ['income', 'cat-other-in', 'fallback']);
      store.put({'id': 'rule1', 'kind': 'rule', 'keyword': 'kopi', 'categoryId': 'cat-food'});
      expect(parseQuick('kopi susu 18rb', store.records)!.how, 'rule');
    });
  });

  group('rates and budgets', () {
    test('missingRates and billBase use the saved rates', () {
      final store = RecordStore(MemoryDisk());
      store.put({'id': 'acc-usd', 'kind': 'account', 'type': 'debit', 'name': 'USD', 'currency': 'USD'});
      expect(missingRates(store.records, 'IDR'), ['USD']);
      store.put({'id': 'rate-USD', 'kind': 'rate', 'code': 'USD', 'rate': 16000});
      expect(missingRates(store.records, 'IDR'), isEmpty);
      expect(billBase({'amount': 5, 'accountId': 'acc-usd'}, store.records, 'IDR'), 80000);
    });

    test('budgetSpent counts only this month, this book, this category, in the main currency', () {
      final store = RecordStore(MemoryDisk());
      store.put({'id': 'acc-usd', 'kind': 'account', 'type': 'debit', 'name': 'USD', 'currency': 'USD'});
      store.put({'id': 'rate-USD', 'kind': 'rate', 'code': 'USD', 'rate': 16000});
      void bill(String id, Rec x) => store.put({'id': id, 'kind': 'bill', 'type': 'expense', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'bookId': 'book-default', ...x});
      bill('a', {'amount': 30000, 'time': T(2026, 11, 2)});
      bill('b', {'amount': 20000, 'time': T(2026, 10, 31, 23, 59)});
      bill('c', {'amount': 10000, 'time': T(2026, 11, 3), 'categoryId': 'cat-daily'});
      bill('d', {'amount': 99999, 'time': T(2026, 11, 3), 'bookId': 'other'});
      bill('e', {'amount': 5, 'time': T(2026, 11, 4), 'accountId': 'acc-usd'});
      final b = {'bookId': 'book-default', 'categoryId': 'cat-food', 'period': 'month'};
      expect(budgetSpent(b, store.records, settings, T(2026, 11, 18)).spent, 30000 + 80000);
    });

    test('custom range includes the whole last day', () {
      final store = RecordStore(MemoryDisk());
      void bill(String id, int time) => store.put({'id': id, 'kind': 'bill', 'type': 'expense', 'amount': 1, 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'bookId': 'book-default', 'time': time});
      bill('in1', T(2026, 11, 1, 0, 0));
      bill('in2', T(2026, 11, 30, 23, 59));
      bill('out', T(2026, 12, 1, 0, 0));
      final b = {'bookId': 'book-default', 'period': 'custom', 'start': fromDateInput('2026-11-01', 0), 'end': fromDateInput('2026-11-30', 0)};
      expect(budgetSpent(b, store.records, settings, T(2026, 11, 18)).spent, 2);
    });

    test('week starts on Sunday 00:00; month and leap-year edges (MECHANICS #4)', () {
      final (s, e) = rangeOf('week', T(2026, 11, 18), 'id');
      expect(DateTime.fromMillisecondsSinceEpoch(s).weekday, DateTime.sunday);
      expect(e - s, 7 * 86400000);
      expect(rangeOf('week', T(2026, 11, 15, 0, 0), 'id').$1, T(2026, 11, 15, 0, 0));
      expect(rangeOf('week', T(2026, 11, 21, 23, 59), 'id').$1, T(2026, 11, 15, 0, 0));
      expect(rangeOf('month', T(2026, 12, 31, 23, 59), 'id'), (T(2026, 12, 1, 0), T(2027, 1, 1, 0)));
      final (ls, le) = rangeOf('month', T(2028, 2, 29), 'id');
      expect((le - ls) / 86400000, 29);
    });

    test('mainBudget is the monthly budget without a category', () {
      final store = RecordStore(MemoryDisk());
      store.put({'id': 'bu1', 'kind': 'budget', 'bookId': 'book-default', 'categoryId': 'cat-food', 'amount': 1});
      store.put({'id': 'bu2', 'kind': 'budget', 'bookId': 'book-default', 'period': 'year', 'amount': 2});
      expect(mainBudget(store.records, 'book-default'), isNull);
      store.put({'id': 'bu3', 'kind': 'budget', 'bookId': 'book-default', 'amount': 3000000});
      expect(mainBudget(store.records, 'book-default')?['id'], 'bu3');
    });
  });
}
