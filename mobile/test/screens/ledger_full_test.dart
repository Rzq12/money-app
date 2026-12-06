import 'package:flutter/widgets.dart' show Key, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/logic.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/i18n.dart';

import 'ledger_screen_test.dart' show cur, offlineApp, tall;

String nb(String s) => s.replaceAll('\u00a0', ' ');

void main() {
  setUpAll(() => initializeDateFormatting());

  Rec bill(String id, int time, Rec x) => {'id': id, 'kind': 'bill', 'type': 'expense', 'amount': 10000, 'time': time, 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', ...x};

  testWidgets('the head shows the month\'s expense, income, balance and budget; the arrows change month', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 15, 12).millisecondsSinceEpoch;
    app.store.putMany([
      bill('a', cur(1), {'amount': 30000, 'note': 'bulan ini'}),
      bill('b', cur(2), {'type': 'income', 'amount': 100000, 'categoryId': 'cat-wage'}),
      bill('c', lastMonth, {'amount': 7000, 'note': 'bulan lalu'}),
      {'id': 'bu', 'kind': 'budget', 'bookId': 'book-default', 'amount': 50000},
    ]);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    String shown(String key) => nb(tester.widget<Text>(find.byKey(Key(key))).data!);
    expect(find.text('${monthName('id', now.month)} ${now.year}'), findsOneWidget);
    expect(shown('heroExpense'), 'Rp 30.000');
    expect(shown('budgetLeft'), 'Rp 20.000');
    expect(find.textContaining(' · bulan ini'), findsOneWidget);
    expect(find.textContaining(' · bulan lalu'), findsNothing);

    await tester.tap(find.byTooltip('Sebelumnya'));
    await tester.pumpAndSettle();
    expect(shown('heroExpense'), 'Rp 7.000');
    expect(find.textContaining(' · bulan lalu'), findsOneWidget);
    expect(find.textContaining(' · bulan ini'), findsNothing);
    app.engine.dispose();
  });

  testWidgets('over budget turns the label and amount to over-budget', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.putMany([bill('a', cur(1), {'amount': 80000}), {'id': 'bu', 'kind': 'budget', 'bookId': 'book-default', 'amount': 50000}]);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    expect(find.text('Melebihi anggaran'), findsOneWidget);
    expect(nb(tester.widget<Text>(find.byKey(const Key('budgetLeft'))).data!), 'Rp 30.000');
    app.engine.dispose();
  });

  testWidgets('calendar view shows day totals and the chosen day\'s transactions', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.putMany([bill('a', cur(3), {'amount': 25000, 'note': 'kopi'}), bill('b', cur(4), {'amount': 1250000, 'note': 'sewa'})]);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kalender'));
    await tester.pumpAndSettle();
    expect(find.text('Rp\u00a025\u00a0rb'), findsOneWidget);
    expect(find.text('Rp\u00a01,3\u00a0jt'), findsOneWidget);
    expect(find.textContaining(' · kopi'), findsNothing);
    await tester.tap(find.byKey(const Key('cal-3')));
    await tester.pumpAndSettle();
    expect(find.textContaining(' · kopi'), findsOneWidget);
    expect(find.textContaining(' · sewa'), findsNothing);
    await tester.tap(find.byKey(const Key('cal-5')));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada transaksi di tanggal ini.'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('search finds by note and by amount across months', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    final now = DateTime.now();
    app.store.putMany([
      bill('a', cur(1), {'amount': 25000, 'note': 'kopi susu'}),
      bill('b', DateTime(now.year, now.month - 2, 10, 12).millisecondsSinceEpoch, {'amount': 99000, 'note': 'buku tulis'}),
    ]);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cari transaksi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('searchField')), 'tulis');
    await tester.pump();
    expect(find.textContaining(' · buku tulis'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('searchField')), 'tidak ada');
    await tester.pump();
    expect(find.text('Transaksi tidak ditemukan.'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('recurring bills that came due are made when the app opens', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.put({'id': 'r1', 'kind': 'recurring', 'type': 'expense', 'amount': 1500000, 'categoryId': 'cat-home', 'accountId': 'acc-cash', 'bookId': 'book-default', 'freq': 'monthly', 'day': 1, 'next': cur(1, 9), 'active': true, 'note': 'kos'});
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    expect(app.store.records['r1@${dayKeyOf(cur(1, 9))}'], isNull); // waits for the first sync attempt
    await tester.runAsync(app.engine.syncNow); // offline: the attempt fails and releases the wait
    await tester.pumpAndSettle();
    expect(app.store.records['r1@${dayKeyOf(cur(1, 9))}'], isNotNull);
    expect(find.textContaining(' · kos'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('a small phone (320 wide) lays the ledger out without overflow, in both views', (tester) async {
    tester.view.physicalSize = const Size(320, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.putMany([
      bill('a', cur(1), {'type': 'income', 'amount': 123456789, 'categoryId': 'cat-wage'}),
      bill('b', cur(1, 9), {'amount': 98765432}),
      {'id': 'bu', 'kind': 'budget', 'bookId': 'book-default', 'amount': 50000},
    ]);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kalender'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cal-1')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    app.engine.dispose();
  });

  group('logic behind the ledger', () {
    final store = RecordStore(MemoryDisk());
    test('weeklyPulse sums this week\'s expense per day, Sunday first', () {
      final now = DateTime(2026, 11, 18, 15); // Wednesday
      final bills = [
        bill('a', DateTime(2026, 11, 15, 8).millisecondsSinceEpoch, {'amount': 1000}), // Sunday
        bill('b', DateTime(2026, 11, 18, 9).millisecondsSinceEpoch, {'amount': 2000}),
        bill('c', DateTime(2026, 11, 18, 10).millisecondsSinceEpoch, {'type': 'income', 'amount': 9}),
        bill('d', DateTime(2026, 11, 14, 23).millisecondsSinceEpoch, {'amount': 5}), // last week
      ];
      final p = weeklyPulse(bills, store.records, 'IDR', 'id', now);
      expect(p.weekStart, DateTime(2026, 11, 15));
      expect(p.vals, [1000, 0, 0, 2000, 0, 0, 0]);
      expect([p.todayIdx, p.today, p.week], [3, 2000, 3000]);
    });

    test('searchBills: >, <, written amounts, notes, accounts and tags', () {
      final bills = [
        bill('a', 1, {'amount': 25000, 'note': 'kopi', 'tags': ['kantor']}),
        bill('b', 2, {'amount': 1500, 'note': 'parkir'}),
        bill('c', 3, {'amount': 250000, 'note': 'belanja', 'accountId': 'acc-bank'}),
      ];
      List<String> ids(String q) => searchBills(q, bills, store.records, 'id').map((b) => '${b['id']}').toList();
      expect(ids('>1.000'), ['a', 'b', 'c']);
      expect(ids('>30.000'), ['c']);
      expect(ids('<2000'), ['b']);
      expect(ids('25.000'), ['a', 'c']);
      expect(ids('KOPI'), ['a']);
      expect(ids('#kantor'), ['a']);
      expect(ids('kartu debit'), ['c']);
      expect(ids('makan'), ['a', 'b', 'c']); // category name
      expect(ids('  '), isEmpty);
    });
  });
}
