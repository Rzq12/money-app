import 'package:flutter/widgets.dart' show Key, Offset, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/sync/session.dart';
import 'package:kasku_plus/sync/sync.dart';
import 'package:kasku_plus/ui/segmented.dart';
import 'package:material_ui/material_ui.dart' show Dialog;

import 'ledger_screen_test.dart' show cur, offlineApp;

typedef App = ({RecordStore store, Auth auth, SyncEngine engine});

void main() {
  setUpAll(() => initializeDateFormatting());

  Future<App> open(WidgetTester tester, [List<Rec> recs = const [], Size size = const Size(400, 900)]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    if (recs.isNotEmpty) app.store.putMany(recs);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    return app;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, String k) => tap(tester, find.byKey(Key(k)));

  /// Scrolls the page (the first scrollable on screen) until [f] is built.
  Future<void> reveal(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String label) => tap(tester, find.descendant(of: find.byType(Dialog), matching: find.text(label)));

  testWidgets('the bottom bar: Buku, Catat, Dompet and Lainnya', (tester) async {
    final app = await open(tester);
    expect(find.text('Buku'), findsOneWidget);
    expect(find.text('Lainnya'), findsOneWidget);

    await key(tester, 'nav-wallet');
    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.byKey(const Key('newAccount')), findsOneWidget); // Settings opened on its Dompet tab
    expect(find.byKey(const Key('walletNet')), findsOneWidget);

    await key(tester, 'nav-more');
    expect(find.text('Kasku+'), findsOneWidget);
    await key(tester, 'hubSettings');
    expect(find.text('Tampilan'), findsOneWidget); // Settings opened on Umum, pushed over the Hub
    await tap(tester, find.byTooltip('Kembali'));

    await key(tester, 'nav-ledger');
    await key(tester, 'openWallet'); // the net assets above the cards
    expect(find.byKey(const Key('newAccount')), findsOneWidget);

    await key(tester, 'recordButton');
    expect(find.byKey(const Key('key-ok')), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('a new account is saved as the web saves it, logo colour included', (tester) async {
    final app = await open(tester);
    await key(tester, 'nav-wallet');
    await key(tester, 'newAccount');
    expect(find.text('Akun baru'), findsWidgets);
    await key(tester, 'saveAccount');
    expect(tester.widget<Text>(find.byKey(const Key('accountError'))).data, 'Nama Akun?');

    await key(tester, 'type-ewallet');
    expect(find.text('GoPay, OVO, DANA, e-money, kartu isi ulang'), findsOneWidget); // the type's description
    await tester.enterText(find.byKey(const Key('accountName')), ' GoPay ');
    await tester.enterText(find.byKey(const Key('initBalance')), '150.000');
    await key(tester, 'accountCurrency');
    await key(tester, 'option-USD');
    await key(tester, 'icon-ew-gopay');
    await key(tester, 'saveAccount');

    final acc = live(app.store.records, 'account').firstWhere((a) => a['name'] == 'GoPay');
    expect(acc['type'], 'ewallet');
    expect(acc['initBalance'], 150000);
    expect(acc['currency'], 'USD');
    expect(acc['icon'], 'ew-gopay');
    expect(acc['color'], '#00aed6');
    expect(find.text('GoPay'), findsWidgets); // its card is on the page
    // A USD account and no USD rate: the page says the totals are not accurate yet.
    await key(tester, 'ratesMissing');
    expect(find.text('Kurs manual'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('an account is edited from its screen; deleting takes its own bills and pauses its schedules', (tester) async {
    final app = await open(tester, [
      {'id': 'e1', 'kind': 'bill', 'type': 'expense', 'amount': 1000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-ewallet', 'categoryId': 'cat-food'},
      {'id': 't1', 'kind': 'bill', 'type': 'transfer', 'amount': 5000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'toAccountId': 'acc-ewallet'},
      {'id': 'r1', 'kind': 'recurring', 'type': 'expense', 'amount': 1, 'accountId': 'acc-ewallet', 'categoryId': 'cat-food', 'active': true, 'freq': 'monthly', 'next': cur(28)},
    ]);
    await key(tester, 'nav-wallet');
    await tap(tester, find.text('Dompet digital'));
    await tap(tester, find.text('Dompet digital'));
    await key(tester, 'editAccount');
    expect(find.text('Ubah akun'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('accountName')), 'OVO');
    await key(tester, 'saveAccount');
    expect(app.store.records['acc-ewallet']!['name'], 'OVO');
    expect(find.text('OVO'), findsWidgets); // the account screen's title follows

    await key(tester, 'editAccount');
    await key(tester, 'deleteAccount');
    expect(find.textContaining('Hapus akun ini? 1 transaksi'), findsOneWidget);
    expect(find.textContaining('1 transaksi berulang'), findsOneWidget);
    await answer(tester, 'Hapus');
    final r = app.store.records;
    expect(r['acc-ewallet']!['deleted'], true);
    expect(r['e1']!['deleted'], true);
    expect(r['t1']!['deleted'], isNot(true));
    expect(r['r1']!['active'], false);
    expect(find.byKey(const Key('editAccount')), findsNothing); // the account screen closed
    app.engine.dispose();
  });

  testWidgets('the last account cannot be deleted', (tester) async {
    final app = await open(tester, [
      {'id': 'acc-bank', 'deleted': true},
      {'id': 'acc-ewallet', 'deleted': true},
    ]);
    await key(tester, 'nav-wallet');
    await tap(tester, find.text('Tunai'));
    await tap(tester, find.text('Tunai'));
    await key(tester, 'editAccount');
    await key(tester, 'deleteAccount');
    expect(find.text('Simpan minimal satu akun.'), findsOneWidget);
    await answer(tester, 'OK');
    expect(app.store.records['acc-cash']!['deleted'], isNot(true));
    app.engine.dispose();
  });

  testWidgets('Umum: accent, dark mode and language', (tester) async {
    final app = await open(tester);
    await key(tester, 'nav-more');
    await key(tester, 'hubSettings');
    await key(tester, 'swatch-#0070f3');
    expect(app.store.settings['theme'], '#0070f3');
    await key(tester, 'darkSwitch');
    expect(app.store.settings['dark'], true);
    await key(tester, 'rowLanguage');
    await key(tester, 'option-en');
    expect(app.store.settings['lang'], 'en');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000)); // back to the top of the longer page
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Display'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('categories and ledgers: add, switch and delete', (tester) async {
    final app = await open(tester);
    await key(tester, 'nav-more');
    await key(tester, 'hubSettings');

    await key(tester, 'rowCategories');
    await tester.tap(find.descendant(of: find.byType(Segmented<String>), matching: find.text('Pemasukan'))); // the switch in the sheet
    await tester.pumpAndSettle();
    await key(tester, 'addNamed');
    expect(find.text('Kategori baru'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('namedName')), 'Bonus');
    await tester.pumpAndSettle(); // the field scrolls itself into view first
    await key(tester, 'icon-gift');
    await tap(tester, find.byKey(const Key('swatch-#f5a623')).last); // the picker's, not the accent behind the sheet
    await key(tester, 'saveNamed');
    final bonus = live(app.store.records, 'category').firstWhere((c) => c['name'] == 'Bonus');
    expect(bonus['type'], 'income');
    expect(bonus['icon'], 'gift');
    expect(bonus['color'], '#f5a623');
    await tap(tester, find.byTooltip('Tutup'));

    await key(tester, 'rowBooks');
    await key(tester, 'addNamed');
    await tester.enterText(find.byKey(const Key('namedName')), 'Usaha');
    await key(tester, 'saveNamed');
    final usaha = live(app.store.records, 'book').firstWhere((b) => b['name'] == 'Usaha');
    expect(app.store.settings['bookId'], usaha['id']); // a new ledger becomes the current one
    await key(tester, 'named-book-default');
    await key(tester, 'useBook');
    expect(app.store.settings['bookId'], 'book-default');
    await key(tester, 'named-book-default');
    await key(tester, 'deleteNamed');
    await answer(tester, 'Hapus');
    expect(app.store.records['book-default']!['deleted'], true);
    expect(app.store.settings['bookId'], usaha['id']); // the current ledger moved to the one left
    app.engine.dispose();
  });

  testWidgets('Mata uang: a new main currency recalculates the saved rates', (tester) async {
    final app = await open(tester, [
      {'id': 'rate-USD', 'kind': 'rate', 'code': 'USD', 'rate': 16000},
      {'id': 'rate-EUR', 'kind': 'rate', 'code': 'EUR', 'rate': 17000},
    ]);
    await key(tester, 'nav-wallet');
    await tap(tester, find.text('Mata uang'));
    expect(find.text('1 USD ='), findsOneWidget);
    await key(tester, 'rowBase');
    await key(tester, 'option-USD');
    expect(find.textContaining('Ganti mata uang utama ke USD?'), findsOneWidget);
    await answer(tester, 'Ya');
    final r = app.store.records;
    expect(app.store.settings['currency'], 'USD');
    expect(r['rate-EUR']!['rate'], 1.0625);
    expect(r['rate-IDR']!['rate'], 0.0000625);
    expect(r['rate-USD']!['deleted'], true);
    app.engine.dispose();
  });

  testWidgets('Mata uang: a rate is typed in, and a currency added', (tester) async {
    final app = await open(tester, [
      {'id': 'acc-usd', 'kind': 'account', 'name': 'Dolar', 'type': 'cash', 'currency': 'USD', 'order': 9, 'initBalance': 0},
    ]);
    await key(tester, 'nav-wallet');
    await tap(tester, find.text('Mata uang'));
    expect(find.textContaining('kurs belum diisi'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rateField-USD')), '16.250');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(app.store.records['rate-USD']!['rate'], 16250);
    expect(find.textContaining('kurs belum diisi'), findsNothing);
    await key(tester, 'rateAdd');
    await key(tester, 'option-SGD');
    expect(app.store.records['rate-SGD']!['rate'], 0);
    expect(find.textContaining('1 SGD ='), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('Hapus semua data asks, then empties this device', (tester) async {
    final app = await open(tester, [
      {'id': 'b1', 'kind': 'bill', 'type': 'expense', 'amount': 1000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food'},
    ]);
    await key(tester, 'nav-more');
    await key(tester, 'hubSettings');
    await reveal(tester, find.byKey(const Key('rowReset')));
    await key(tester, 'rowReset');
    expect(find.textContaining('data di perangkat ini'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Hapus semua data')));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(app.store.records['b1'], isNull);
    app.engine.dispose();
  });

  testWidgets('the account sheet signs out to the sign-in screen', (tester) async {
    final app = await open(tester);
    await key(tester, 'nav-more');
    await key(tester, 'hubSettings');
    await key(tester, 'rowAccount');
    expect(find.text('Belum pernah'), findsOneWidget); // never synced: offline in tests
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('signOut')));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(app.auth.session, isNull);
    expect(find.text('Masuk ke Kasku+'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('Lihat semua kartu lays the cards out, and a tap opens the account', (tester) async {
    final app = await open(tester, const [], const Size(400, 1400));
    await key(tester, 'stackToggle');
    expect(find.text('Ringkas kartu'), findsOneWidget);
    final cash = tester.getTopLeft(find.text('Tunai')).dy, bank = tester.getTopLeft(find.text('Kartu debit')).dy;
    expect(bank - cash, greaterThan(130)); // a whole card apart
    await tap(tester, find.text('Kartu debit'));
    expect(find.text('Saldo'), findsOneWidget);
    app.engine.dispose();
  });

  /// How far the second card sits under the first: 56 stacked, more when one is pulled out or all are laid out.
  double step(WidgetTester tester) => tester.getTopLeft(find.text('Kartu debit')).dy - tester.getTopLeft(find.text('Tunai')).dy;

  testWidgets('the cards fold back without Ringkas kartu: a tap outside, a swipe, a gap or back', (tester) async {
    final app = await open(tester, const [], const Size(400, 1400));
    final folds = <String, Future<void> Function()>{
      'tap outside': () => tester.tapAt(tester.getCenter(find.text('Detail'))),
      'swipe': () => tester.drag(find.text('Tunai'), const Offset(-150, 0)),
      'gap': () => tester.tapAt(tester.getTopLeft(find.text('Kartu debit')) - const Offset(0, 21)),
      'back': () => tester.binding.handlePopRoute(),
    };
    for (final e in folds.entries) {
      await key(tester, 'stackToggle');
      expect(step(tester), greaterThan(130), reason: e.key);
      await e.value();
      await tester.pumpAndSettle();
      expect(step(tester), closeTo(56, 3), reason: e.key);
      expect(find.text('Lihat semua kartu'), findsOneWidget, reason: e.key);
    }
    // One card pulled out of the stack goes back the same way.
    for (final e in folds.entries.where((e) => e.key != 'gap')) {
      await tap(tester, find.text('Tunai'));
      expect(step(tester), greaterThan(100), reason: e.key);
      await e.value();
      await tester.pumpAndSettle();
      expect(step(tester), closeTo(56, 3), reason: e.key);
    }
    app.engine.dispose();
  });

  testWidgets('scrolling the page or using a page above it leaves the cards laid out', (tester) async {
    final app = await open(tester, const [], const Size(400, 1400));
    await key(tester, 'stackToggle');
    await tester.dragFrom(tester.getCenter(find.text('Detail')), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(step(tester), greaterThan(130));
    await tap(tester, find.text('Kartu debit'));
    await tap(tester, find.byTooltip('Kembali'));
    expect(step(tester), greaterThan(130));
    app.engine.dispose();
  });

  testWidgets('Pilih kartu hides cards on the ledger only; the net assets still count them', (tester) async {
    final app = await open(tester, [
      {'id': 'acc-bank', 'initBalance': 50000},
    ], const Size(400, 1400));
    final net = tester.widget<Text>(find.byKey(const Key('netAsset'))).data;
    await key(tester, 'pickCards');
    await key(tester, 'card-acc-bank');
    expect(app.store.settings['hiddenCards'], ['acc-bank']);
    await tap(tester, find.byTooltip('Tutup'));
    expect(find.text('Kartu debit'), findsNothing);
    expect(find.text('Tunai'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('netAsset'))).data, net);

    await key(tester, 'nav-wallet');
    expect(find.text('Kartu debit'), findsOneWidget);
    await key(tester, 'nav-ledger');

    // With every card off, a button leads back to the list.
    await key(tester, 'pickCards');
    await key(tester, 'card-acc-cash');
    await key(tester, 'card-acc-ewallet');
    await tap(tester, find.byTooltip('Tutup'));
    expect(find.byKey(const Key('stackToggle')), findsNothing);
    await key(tester, 'noCards');
    await key(tester, 'card-acc-bank');
    await tap(tester, find.byTooltip('Tutup'));
    expect(find.text('Kartu debit'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('the balance sits at the right edge of its card, and a very long one still fits', (tester) async {
    final app = await open(tester, [
      {'id': 'acc-cash', 'initBalance': 1500},
      {'id': 'acc-bank', 'initBalance': 987654321987654},
    ]);
    await key(tester, 'stackToggle'); // straight cards, so the edges compare exactly
    final edge = tester.getTopRight(find.text('IDR').first).dx;
    for (final amount in ['1.500', '987.654.321.987.654']) {
      final balance = find.textContaining(amount).last; // the net assets come first
      expect(tester.getTopRight(balance).dx, closeTo(edge, 1.5), reason: amount);
      expect(tester.getTopLeft(balance).dx, greaterThan(200), reason: amount);
    }
    app.engine.dispose();
  });

  testWidgets('settings and the account editor fit a 320-wide phone', (tester) async {
    final app = await open(tester, const [], const Size(320, 640));
    await key(tester, 'nav-more');
    await reveal(tester, find.byKey(const Key('hubSettings'))); // below the tools on a short screen
    await key(tester, 'hubSettings');
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Mata uang'));
    await tap(tester, find.text('Dompet'));
    expect(tester.takeException(), isNull);
    await key(tester, 'newAccount');
    await key(tester, 'type-receivable');
    expect(tester.takeException(), isNull);
    app.engine.dispose();
  });
}
