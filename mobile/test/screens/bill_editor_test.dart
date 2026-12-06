import 'package:flutter/widgets.dart' show Key, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:material_ui/material_ui.dart' show Dialog;

import 'ledger_screen_test.dart' show cur, offlineApp;

/// A phone-sized screen, tall enough that the editor's grid and keypad are both on it.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => initializeDateFormatting());

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, [List<Rec> recs = const []]) async {
    phone(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    if (recs.isNotEmpty) app.store.putMany(recs);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    return (store: app.store, done: app.engine.dispose);
  }

  Future<void> keys(WidgetTester tester, String seq) async {
    for (final k in seq.split('')) {
      await tester.tap(find.byKey(Key('key-$k')));
      await tester.pump();
    }
  }

  Future<void> del(WidgetTester tester, int times) async {
    for (var i = 0; i < times; i++) {
      await tester.tap(find.byKey(const Key('key-del')));
      await tester.pump();
    }
  }

  Future<void> ok(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('key-ok')));
    await tester.pumpAndSettle();
  }

  Future<void> record(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('recordButton')));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String field, String id) async {
    await tester.tap(find.byKey(Key(field)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('pick-$id')));
    await tester.pumpAndSettle();
  }

  /// Scrolls the ledger until [f] is built and on screen.
  Future<void> reveal(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  List<Rec> bills(RecordStore s) => live(s.records, 'bill');
  String amountShown(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('amount'))).data!;
  String error(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('editorError'))).data!;

  testWidgets('the record button opens the editor and saves an expense like the web does', (tester) async {
    final app = await open(tester);
    await record(tester);
    await tester.tap(find.byKey(const Key('cat-cat-food')));
    await keys(tester, '25000');
    expect(amountShown(tester), '25.000');
    await tester.enterText(find.byKey(const Key('noteField')), '  nasi goreng ');
    await tester.enterText(find.byKey(const Key('tagsField')), '#makan siang, makan');
    await ok(tester);

    final saved = bills(app.store).single;
    expect(saved['type'], 'expense');
    expect(saved['amount'], 25000);
    expect(saved['amount'], isA<int>());
    expect(saved['note'], 'nasi goreng');
    expect(saved['tags'], ['makan', 'siang']);
    expect(saved['categoryId'], 'cat-food');
    expect(saved['accountId'], 'acc-cash');
    expect(saved['toAccountId'], isNull);
    expect(saved['memberId'], 'mem-me');
    expect(saved['bookId'], 'book-default');
    expect(saved['hasPhoto'], false);
    expect(app.store.settings['lastAccountId'], 'acc-cash');
    expect(find.byKey(const Key('key-ok')), findsNothing); // the sheet closed
    await reveal(tester, find.textContaining(' · nasi goreng · #makan · #siang'));
    expect(find.textContaining(' · nasi goreng · #makan · #siang'), findsOneWidget);
    app.done();
  });

  testWidgets('a sum is worked out first; Done then saves the result', (tester) async {
    final app = await open(tester);
    await record(tester);
    await tester.tap(find.byKey(const Key('cat-cat-food')));
    await keys(tester, '8999.5+1200');
    expect(amountShown(tester), '8.999,5+1.200');
    expect(find.text('='), findsOneWidget);
    await ok(tester);
    expect(amountShown(tester), '10.199,5');
    expect(bills(app.store), isEmpty);
    await ok(tester);
    expect(bills(app.store).single['amount'], 10199.5);
    app.done();
  });

  testWidgets('it says what is missing: an amount, a category, a sum that is negative', (tester) async {
    final app = await open(tester);
    await record(tester);
    await ok(tester);
    expect(error(tester), 'Masukkan jumlah');
    await keys(tester, '5-10');
    expect(find.byKey(const Key('editorError')), findsNothing); // a key press clears it
    await ok(tester);
    expect(error(tester), 'Hasil hitungan negatif. Periksa angkanya.');
    await del(tester, 4);
    await keys(tester, '7');
    await ok(tester);
    expect(error(tester), 'Pilih kategori');
    expect(bills(app.store), isEmpty);
    app.done();
  });

  testWidgets('a keyword rule picks the category from the note', (tester) async {
    final app = await open(tester, [
      {'id': 'r1', 'kind': 'rule', 'keyword': 'kopi', 'categoryId': 'cat-food'},
    ]);
    await record(tester);
    await keys(tester, '18000');
    await tester.enterText(find.byKey(const Key('noteField')), 'kopi susu');
    await tester.pump();
    await ok(tester);
    expect(bills(app.store).single['categoryId'], 'cat-food');
    app.done();
  });

  testWidgets('a transfer needs two different accounts, and a rate across currencies', (tester) async {
    final app = await open(tester, [
      {'id': 'acc-usd', 'kind': 'account', 'name': 'Dolar', 'type': 'cash', 'currency': 'USD', 'order': 9, 'initBalance': 0},
    ]);
    await record(tester);
    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accountChip')), findsNothing); // the two accounts are picked above instead
    await keys(tester, '100');

    await pick(tester, 'transfer-to', 'acc-cash'); // the same account as From
    await ok(tester);
    expect(error(tester), 'Rekening transfer tidak boleh sama');

    await pick(tester, 'transfer-to', 'acc-usd'); // dollars, and no USD rate saved
    await ok(tester);
    expect(error(tester), contains('kurs USD'));

    await pick(tester, 'transfer-to', 'acc-bank');
    await tester.tap(find.byKey(const Key('swapAcc')));
    await tester.pump();
    await ok(tester);
    final t = bills(app.store).single;
    expect(t['type'], 'transfer');
    expect(t['accountId'], 'acc-bank');
    expect(t['toAccountId'], 'acc-cash');
    expect(t['categoryId'], isNull);
    expect(t['amount'], 100);
    app.done();
  });

  testWidgets('tapping a row edits it in place, and Hapus deletes it after asking', (tester) async {
    final app = await open(tester, [
      {
        'id': 'b1',
        'kind': 'bill',
        'type': 'expense',
        'amount': 15000,
        'time': cur(2),
        'bookId': 'book-default',
        'accountId': 'acc-cash',
        'categoryId': 'cat-food',
        'note': 'nasi uduk',
        'tags': ['pagi'],
        'hasPhoto': true,
        'createdAt': 1,
      },
    ]);
    await reveal(tester, find.textContaining(' · nasi uduk'));
    await tester.tap(find.textContaining(' · nasi uduk'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah'), findsOneWidget);
    expect(amountShown(tester), '15.000');
    await del(tester, 1);
    await keys(tester, '9');
    await ok(tester);
    final edited = app.store.records['b1']!;
    expect(edited['amount'], 15009);
    expect(edited['note'], 'nasi uduk');
    expect(edited['tags'], ['pagi']);
    expect(edited['hasPhoto'], true); // a photo attached on the web is kept
    expect(edited['createdAt'], 1);
    expect(bills(app.store), hasLength(1));

    await tester.tap(find.textContaining(' · nasi uduk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deleteBill')));
    await tester.pumpAndSettle();
    expect(find.text('Hapus transaksi ini?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(app.store.records['b1']!['deleted'], isNot(true));
    await tester.tap(find.byKey(const Key('deleteBill')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Hapus')));
    await tester.pumpAndSettle();
    expect(app.store.records['b1']!['deleted'], true);
    expect(find.byKey(const Key('key-ok')), findsNothing);
    expect(find.textContaining(' · nasi uduk'), findsNothing);
    app.done();
  });

  testWidgets('Catat on a calendar day records on that day', (tester) async {
    final app = await open(tester);
    await reveal(tester, find.text('Kalender'));
    await tester.tap(find.text('Kalender'));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('cal-3')));
    await tester.tap(find.byKey(const Key('cal-3')));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('addOnDay')));
    await tester.tap(find.byKey(const Key('addOnDay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cat-cat-food')));
    await keys(tester, '5000');
    await ok(tester);
    expect(bills(app.store).single['time'], cur(3));
    app.done();
  });

  testWidgets('the editor fits a 320-wide phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    await record(tester);
    await keys(tester, '999999999999+999999999999');
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    app.engine.dispose();
  });
}
