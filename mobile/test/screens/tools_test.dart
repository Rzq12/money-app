import 'package:flutter/widgets.dart' show EditableText, Key, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/quotes.dart';
import 'package:kasku_plus/data/store.dart';

import '../data/quotes_test.dart' show fakeYahoo;
import 'ledger_screen_test.dart' show cur, offlineApp;

String nb(String s) => s.replaceAll(' ', ' ');

void main() {
  setUpAll(() => initializeDateFormatting());

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, String page, [List<Rec> recs = const [], Size size = const Size(400, 900)]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    if (recs.isNotEmpty) app.store.putMany(recs);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-more')));
    await tester.pumpAndSettle();
    final f = find.byKey(Key('hub-$page'));
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f); // it may still be half under the bottom bar
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
    return (store: app.store, done: app.engine.dispose);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, String k) => tap(tester, find.byKey(Key(k)));
  Future<void> type(WidgetTester tester, String k, String text) async {
    final inner = find.descendant(of: find.byKey(Key(k)), matching: find.byType(EditableText));
    final f = inner.evaluate().isEmpty ? find.byKey(Key(k)) : inner;
    await tester.ensureVisible(f);
    await tester.enterText(f, text);
    await tester.pumpAndSettle();
  }

  Finder shown(String s) => find.byWidgetPredicate((w) => w is Text && w.data != null && nb(w.data!) == s);
  String one(WidgetTester tester, String k) => nb(tester.widget<Text>(find.byKey(Key(k))).data!);
  List<Rec> all(RecordStore s, String kind) => live(s.records, kind);

  testWidgets('KPR: the monthly payment and the first year, following the inputs', (tester) async {
    final app = await open(tester, 'kpr');
    expect(shown('Rp 3.595.313'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('kprTable')), matching: shown('12')), findsOneWidget);
    await type(tester, 'kprPrice', '120.000.000');
    await type(tester, 'kprDp', '0');
    await type(tester, 'kprRate', '0');
    await type(tester, 'kprYears', '1');
    expect(shown('Rp 10.000.000'), findsWidgets);
    app.done();
  });

  testWidgets('PPh 21: Rp 10 juta is Rp 250.000 a month, and the PTKP follows the dependants', (tester) async {
    final app = await open(tester, 'pph');
    expect(shown('Rp 250.000'), findsOneWidget);
    expect(find.text('PTKP (TK/0)'), findsOneWidget);
    await key(tester, 'pphDeps');
    await key(tester, 'option-3');
    expect(find.text('PTKP (TK/3)'), findsOneWidget);
    await tap(tester, find.text('Kawin'));
    expect(find.text('PTKP (K/3)'), findsOneWidget);
    app.done();
  });

  testWidgets('split bill: people, items shared by who took part, paid switches', (tester) async {
    final app = await open(tester, 'split');
    await key(tester, 'toolAdd');
    await key(tester, 'toolSave');
    expect(find.text('Isi nama dulu.'), findsOneWidget);
    await type(tester, 'splitTitle', 'Makan malam');
    await key(tester, 'toolSave');
    expect(find.byKey(const Key('toolError')), findsOneWidget);
    expect(all(app.store, 'split'), isEmpty);

    await type(tester, 'splitPerson', 'Budi');
    await key(tester, 'addPerson');
    expect(find.byKey(const Key('person-1')), findsOneWidget);
    for (final (name, price) in [('Nasi', '30000'), ('Es teh', '10000')]) {
      await type(tester, 'splitItem', name);
      await type(tester, 'splitPrice', price);
      await key(tester, 'addItem');
    }
    await key(tester, 'who-1-0'); // the iced tea is Budi's alone
    expect(one(tester, 'shareAmount-0'), 'Rp 15.000');
    expect(one(tester, 'shareAmount-1'), 'Rp 25.000');
    await key(tester, 'paid-0');
    await key(tester, 'toolSave');

    final s = all(app.store, 'split').single;
    expect(s['title'], 'Makan malam');
    expect(s['people'], ['Saya', 'Budi']);
    expect(s['paid'], [true, false]);
    expect((s['items'] as List)[1], {
      'name': 'Es teh',
      'price': 10000,
      'who': [1],
    });
    expect(find.text('1/2 lunas'), findsOneWidget);
    expect(shown('Rp 40.000'), findsOneWidget);
    app.done();
  });

  testWidgets('portfolio: a fund typed by hand and a stock that follows the market', (tester) async {
    final old = Quotes.instance;
    addTearDown(() => Quotes.instance = old);
    Quotes.instance = Quotes(
      fakeYahoo(
        {'BBCA.JK': (9000, 'IDR', 8000)},
        search: [
          {'symbol': 'BBCA.JK', 'exchange': 'JKT', 'longname': 'Bank Central Asia', 'exchDisp': 'Jakarta'},
        ],
      ),
    );
    final app = await open(tester, 'portfolio');

    await key(tester, 'toolAdd');
    await tap(tester, find.text('Reksadana'));
    await key(tester, 'toolSave');
    expect(find.text('Isi nama dulu.'), findsOneWidget);
    await type(tester, 'pfName', 'Dana A');
    await type(tester, 'pfUnits', '100');
    await type(tester, 'pfBuy', '1000');
    await type(tester, 'pfPrice', '1200');
    await key(tester, 'toolSave');
    final fund = all(app.store, 'holding').single;
    expect((fund['type'], fund['name'], fund['symbol'], fund['units'], fund['buyPrice'], fund['price']), ('reksadana', 'Dana A', null, 100, 1000, 1200));
    expect(one(tester, 'pfValue'), 'Rp 120.000');
    expect(one(tester, 'pfPl'), '+Rp 20.000');
    expect(one(tester, 'pfPlPct'), '+20.0%');

    // A market code is picked from the search and checked before it is saved.
    await key(tester, 'toolAdd');
    await type(tester, 'pfSymbol', 'bca');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await key(tester, 'listing-BBCA');
    await type(tester, 'pfUnits', '100');
    await type(tester, 'pfBuy', '8000');
    await key(tester, 'toolSave');
    final stock = all(app.store, 'holding').firstWhere((h) => h['type'] == 'saham');
    expect((stock['symbol'], stock['name'], stock['price']), ('BBCA', 'Bank Central Asia', 9000));
    await tester.pumpAndSettle();
    expect(one(tester, 'holdingValue-${stock['id']}'), 'Rp 900.000');
    expect(one(tester, 'holdingSub-${stock['id']}'), contains('+12.5%'));
    expect(one(tester, 'pfLive'), isNot(contains('{time}')));

    // An unknown code is refused.
    await key(tester, 'toolAdd');
    await type(tester, 'pfSymbol', 'ZZZZ');
    await type(tester, 'pfUnits', '1');
    await type(tester, 'pfBuy', '1');
    await key(tester, 'toolSave');
    expect(find.textContaining('ZZZZ'), findsWidgets);
    expect(find.byKey(const Key('toolError')), findsOneWidget);
    expect(all(app.store, 'holding').length, 2);
    app.done();
  });

  final recs = <Rec>[
    {'id': 'h1', 'kind': 'holding', 'type': 'reksadana', 'name': 'Reksadana pasar uang dengan nama panjang', 'units': 123456.789, 'buyPrice': 1500, 'price': 1400, 'priceAt': cur(1)},
    {'id': 'h2', 'kind': 'holding', 'type': 'emas', 'name': 'Emas', 'units': 10, 'buyPrice': 1000000000, 'price': 1200000000, 'priceAt': cur(1)},
    {
      'id': 's1',
      'kind': 'split',
      'title': 'Liburan keluarga besar ke tempat yang jauh',
      'people': ['Saya', 'Seseorang bernama panjang', 'C'],
      'items': [
        {'name': 'Hotel', 'price': 123456789, 'who': []},
      ],
      'taxPct': 11,
      'servicePct': 5,
      'paid': [true],
      'time': cur(1),
    },
  ];
  for (final page in ['portfolio', 'split', 'kpr', 'pph']) {
    testWidgets('the $page page fits a 320-wide phone', (tester) async {
      final app = await open(tester, page, recs, const Size(320, 800));
      expect(tester.takeException(), isNull);
      app.done();
    });
  }
}
