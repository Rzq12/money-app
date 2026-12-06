import 'package:flutter/widgets.dart' show Key, Offset, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/money.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/i18n.dart';
import 'package:kasku_plus/ui/segmented.dart';

import 'ledger_screen_test.dart' show cur, offlineApp;

String nb(String s) => s.replaceAll(' ', ' ');

void main() {
  setUpAll(() => initializeDateFormatting());

  Rec bill(String id, String type, num amount, int time, [Rec x = const {}]) =>
      {'id': id, 'kind': 'bill', 'type': type, 'amount': amount, 'time': time, 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'memberId': 'mem-me', ...x};

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, [List<Rec> recs = const [], Size size = const Size(400, 1600)]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    if (recs.isNotEmpty) app.store.putMany(recs);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-analysis')));
    await tester.pumpAndSettle();
    return (store: app.store, done: app.engine.dispose);
  }

  String text(WidgetTester tester, String key) => nb(tester.widget<Text>(find.byKey(Key(key))).data!);
  Future<void> seg(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byType(Segmented<String>), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  testWidgets('Laporan sits in the bar and says when there is nothing to show', (tester) async {
    final app = await open(tester);
    expect(find.text('Laporan'), findsWidgets);
    expect(find.text('Belum ada pengeluaran di periode ini.'), findsOneWidget);
    app.done();
  });

  testWidgets('the month\'s total, daily average, count, share list and donut', (tester) async {
    final day = DateTime.now().day;
    final app = await open(tester, [
      bill('a', 'expense', 30000, cur(1)),
      bill('b', 'expense', 10000, cur(1, 9), {'categoryId': 'cat-daily'}),
      bill('c', 'income', 999, cur(1), {'categoryId': 'cat-wage'}),
    ]);
    expect(text(tester, 'reportTotal'), 'Rp 40.000');
    expect(text(tester, 'reportCount'), '2');
    expect(text(tester, 'reportAvg'), nb(formatMoney(40000 / day, 'IDR', 'id'))); // days so far, today included
    expect(text(tester, 'donutValue'), 'Rp 40 rb');
    expect(find.text('75.0%'), findsOneWidget);
    expect(find.text('25.0%'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const Key('rank-cat-food'))).dy, lessThan(tester.getTopLeft(find.byKey(const Key('rank-cat-daily'))).dy));

    // A row highlights its slice: the centre shows it; a second tap clears it.
    await tester.tap(find.byKey(const Key('rank-cat-daily')));
    await tester.pumpAndSettle();
    expect(text(tester, 'donutValue'), 'Rp 10 rb');
    expect(find.descendant(of: find.byKey(const Key('donut')), matching: find.text('Harian')), findsOneWidget);
    await tester.tap(find.byKey(const Key('rank-cat-daily')));
    await tester.pumpAndSettle();
    expect(text(tester, 'donutValue'), 'Rp 40 rb');

    // A tap on the ring just right of the top lands on the first (largest) slice.
    final c = tester.getCenter(find.byKey(const Key('donut')));
    await tester.tapAt(c + const Offset(10, -70));
    await tester.pumpAndSettle();
    expect(text(tester, 'donutValue'), 'Rp 30 rb');
    app.done();
  });

  testWidgets('income, grouping by account and member, and the period switch', (tester) async {
    final app = await open(tester, [
      bill('a', 'expense', 30000, cur(DateTime.now().day)),
      bill('c', 'income', 5000000, cur(DateTime.now().day), {'categoryId': 'cat-wage', 'accountId': 'acc-bank'}),
    ]);
    await seg(tester, 'Pemasukan');
    expect(text(tester, 'reportTotal'), 'Rp 5.000.000');
    await seg(tester, 'Akun');
    expect(find.byKey(const Key('rank-acc-bank')), findsOneWidget);
    await seg(tester, 'Anggota');
    expect(find.byKey(const Key('rank-mem-me')), findsOneWidget);

    await tester.tap(find.text('Tahun'));
    await tester.pumpAndSettle();
    expect(find.text('${DateTime.now().year}'), findsOneWidget); // the period label
    expect(find.text(monthName('id', 1).substring(0, 3)), findsOneWidget); // a bar per month
    await tester.tap(find.text('Minggu'));
    await tester.pumpAndSettle();
    expect(find.text('Sen'), findsOneWidget); // a bar per weekday
    app.done();
  });

  testWidgets('the reports fit a 320-wide phone', (tester) async {
    final app = await open(tester, [
      bill('a', 'expense', 123456789012, cur(1)),
      bill('b', 'expense', 5, cur(2), {'categoryId': 'cat-daily'}),
    ], const Size(320, 2000));
    expect(tester.takeException(), isNull);
    app.done();
  });
}
