import 'dart:io';

import 'package:flutter/widgets.dart' show Key, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/money.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/sync/api.dart';
import 'package:kasku_plus/sync/session.dart';
import 'package:kasku_plus/sync/sync.dart';

int at(int y, int m, int d, [int h = 12]) => DateTime(y, m, d, h).millisecondsSinceEpoch;

/// Day [d] of the month the ledger opens on (the current one).
int cur(int d, [int h = 12]) => DateTime(DateTime.now().year, DateTime.now().month, d, h).millisecondsSinceEpoch;

/// A tall screen, so the whole ledger (head, cards, pulse, list) is built at once.
void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

({RecordStore store, Auth auth, SyncEngine engine}) offlineApp({bool signedIn = true}) {
  final disk = MemoryDisk();
  final store = RecordStore(disk);
  late Auth auth;
  final api = Api(MockClient((r) async => throw const SocketException('offline')), baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => auth.session?.accessToken);
  auth = Auth(api, MemorySessionStore(signedIn ? Session(accessToken: 'a', refreshToken: 'r', expiresAt: at(2100, 1, 1), userId: 'u1') : null));
  return (store: store, auth: auth, engine: SyncEngine(store, api, auth, disk));
}

void main() {
  setUpAll(() => initializeDateFormatting());

  testWidgets('ledger shows bills of the current book newest first', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.put({'id': 'old', 'kind': 'bill', 'type': 'expense', 'amount': 15000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'nasi uduk'});
    app.store.put({'id': 'new', 'kind': 'bill', 'type': 'income', 'amount': 5000000, 'time': cur(2), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-wage', 'note': 'gaji'});
    app.store.put({'id': 'other', 'kind': 'bill', 'type': 'expense', 'amount': 1, 'time': cur(2), 'bookId': 'book-2', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'buku lain'});
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));

    expect(find.textContaining(' · gaji'), findsOneWidget);
    expect(find.textContaining(' · nasi uduk'), findsOneWidget);
    expect(find.textContaining(' · buku lain'), findsNothing);
    expect(tester.getTopLeft(find.textContaining(' · gaji')).dy, lessThan(tester.getTopLeft(find.textContaining(' · nasi uduk')).dy));
    expect(find.text('Gaji'), findsOneWidget);
    expect(find.text('+Rp 5.000.000'), findsOneWidget); // the row; the head and the day total show it too
    app.engine.dispose();
  });

  testWidgets('empty book shows the empty state', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    expect(find.text('Belum ada transaksi di periode ini.'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('ledger opens with cached data while offline', (tester) async {
    tall(tester);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.put({'id': 'b', 'kind': 'bill', 'type': 'expense', 'amount': 25000, 'time': cur(2), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'kopi'});
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.runAsync(app.engine.syncNow);
    await tester.pump();
    expect(find.textContaining(' · kopi'), findsOneWidget);
    expect(find.text('Offline · 1 belum terkirim'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('signed out shows the sign-in screen', (tester) async {
    final app = offlineApp(signedIn: false);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    expect(find.text('Masuk ke Kasku+'), findsOneWidget);
    expect(find.text('Kata sandi'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('sign-in with a full disk says so and stays signed out', (tester) async {
    final disk = MemoryDisk();
    final store = RecordStore(disk);
    late Auth auth;
    final api = Api(MockClient((r) async => http.Response('{"access_token":"u1","refresh_token":"r","expires_in":3600,"user":{"id":"u1"}}', 200)),
        baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => auth.session?.accessToken);
    auth = Auth(api, MemorySessionStore());
    final engine = SyncEngine(store, api, auth, disk);
    await tester.pumpWidget(KaskuApp(store: store, auth: auth, engine: engine));
    disk.full = true;
    await tester.enterText(find.byKey(const Key('email')), 'a@b.c');
    await tester.enterText(find.byKey(const Key('password')), 'long enough');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('submit')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(auth.session, isNull);
    expect(find.textContaining('Penyimpanan perangkat penuh'), findsOneWidget);
    engine.dispose();
  });

  testWidgets('a TLS failure at sign-in reads as offline', (tester) async {
    final store = RecordStore(MemoryDisk());
    final api = Api(MockClient((r) async => throw const HandshakeException('CERTIFICATE_VERIFY_FAILED')), baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => null);
    final auth = Auth(api, MemorySessionStore());
    final engine = SyncEngine(store, api, auth, MemoryDisk());
    await tester.pumpWidget(KaskuApp(store: store, auth: auth, engine: engine));
    await tester.enterText(find.byKey(const Key('email')), 'a@b.c');
    await tester.enterText(find.byKey(const Key('password')), 'long enough');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('submit')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Butuh koneksi internet untuk masuk pertama kali.'), findsOneWidget);
    engine.dispose();
  });

  testWidgets('a failed save is reported on any screen, not only the ledger', (tester) async {
    final app = offlineApp(signedIn: false);
    final disk = MemoryDisk();
    final store = RecordStore(disk);
    final engine = SyncEngine(store, app.engine.api, app.auth, disk);
    await tester.pumpWidget(KaskuApp(store: store, auth: app.auth, engine: engine));
    disk.full = true;
    store.put({'id': 'x', 'kind': 'bill', 'amount': 1});
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Penyimpanan perangkat penuh'), findsOneWidget);
    engine.dispose();
    app.engine.dispose();
  });

  testWidgets('short password is refused before any request', (tester) async {
    final requests = <Object>[];
    final store = RecordStore(MemoryDisk());
    final api = Api(MockClient((r) async {
      requests.add(r);
      throw const SocketException('offline');
    }), baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => null);
    final auth = Auth(api, MemorySessionStore());
    final engine = SyncEngine(store, api, auth, MemoryDisk());
    await tester.pumpWidget(KaskuApp(store: store, auth: auth, engine: engine));
    await tester.enterText(find.byKey(const Key('email')), 'a@b.c');
    await tester.enterText(find.byKey(const Key('password')), 'short');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pump();
    expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);
    expect(requests, isEmpty);
    engine.dispose();
  });

  testWidgets('each account has a card with its balance, and the eye hides every amount', (tester) async {
    String nb(String s) => s.replaceAll('\u00a0', ' ');
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    app.store.put({'id': 'acc-bank', 'initBalance': 2000000});
    app.store.put({'id': 'acc-usd', 'kind': 'account', 'type': 'invest', 'name': 'Wise', 'color': '#f5a623', 'currency': 'USD', 'initBalance': 10, 'order': 5});
    app.store.put({'id': 'rate-USD', 'kind': 'rate', 'rate': 16000});
    app.store.put({'id': 'b', 'kind': 'bill', 'type': 'expense', 'amount': 25000, 'time': at(2026, 11, 18), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'kopi'});
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));

    for (final name in ['Tunai', 'Kartu debit', 'Dompet digital', 'Wise']) {
      expect(find.text(name), findsOneWidget);
    }
    String shown(Finder f) => nb(tester.widget<Text>(f).data!);
    expect(find.textContaining('-Rp').evaluate().map((e) => nb((e.widget as Text).data!)), contains('-Rp 25.000'));
    expect(find.text(formatMoney(10, 'USD', 'id')), findsOneWidget);
    // 2.000.000 - 25.000 + 10 USD at 16.000
    expect(shown(find.byKey(const Key('netAsset'))), 'Rp 2.135.000');

    await tester.tap(find.byKey(const Key('toggleBalance')));
    await tester.pump();
    expect(app.store.settings['hideBalance'], true);
    expect(shown(find.byKey(const Key('netAsset'))), 'Rp ••••••');
    expect(find.text(maskMoney('USD', 'id')), findsOneWidget);
    expect(find.textContaining('2.000.000'), findsNothing);
    // The transaction amount is masked too.
    expect(find.textContaining('25.000'), findsNothing);
    expect(find.text('-Rp ••••••').evaluate().length + find.text('Rp ••••••').evaluate().length, greaterThan(0));

    await tester.tap(find.byKey(const Key('toggleBalance')));
    await tester.pump();
    expect(shown(find.byKey(const Key('netAsset'))), 'Rp 2.135.000');
    app.engine.dispose();
  });

  testWidgets('tapping a card pushes the cards under it down; tapping it again opens the account', (tester) async {
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    final cash = top('Tunai'), bank = top('Kartu debit'), wallet = top('Dompet digital');
    await tester.tap(find.text('Kartu debit'));
    await tester.pumpAndSettle();
    expect(top('Tunai'), moreOrLessEquals(cash, epsilon: 1));
    expect(top('Kartu debit'), moreOrLessEquals(bank, epsilon: 4));
    expect(top('Dompet digital'), greaterThan(wallet + 50));
    // Another card moves the push to it.
    await tester.tap(find.text('Tunai'));
    await tester.pumpAndSettle();
    expect(top('Kartu debit'), greaterThan(bank + 50));
    await tester.tap(find.text('Tunai'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo'), findsOneWidget);
    expect(find.text('Belum ada transaksi di akun ini.'), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali')); // the back button, in the app's language
    await tester.pumpAndSettle();
    expect(find.text('Aset Bersih'), findsOneWidget);
    app.engine.dispose();
  });

  testWidgets('account screen lists the account\'s transactions with its balance, and the eye hides them', (tester) async {
    String nb(String s) => s.replaceAll('\u00a0', ' ');
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    final s = app.store;
    s.put({'id': 'acc-cash', 'initBalance': 100000});
    s.put({'id': 'b1', 'kind': 'bill', 'type': 'expense', 'amount': 15000, 'time': at(2026, 11, 17), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'nasi uduk'});
    s.put({'id': 'b2', 'kind': 'bill', 'type': 'transfer', 'amount': 50000, 'time': at(2026, 11, 18), 'bookId': 'book-2', 'accountId': 'acc-bank', 'toAccountId': 'acc-cash', 'note': 'tarik tunai'});
    s.put({'id': 'b3', 'kind': 'bill', 'type': 'transfer', 'amount': 20000, 'time': at(2026, 11, 19), 'bookId': 'book-default', 'accountId': 'acc-cash', 'toAccountId': 'acc-ewallet', 'note': 'isi gopay'});
    s.put({'id': 'b4', 'kind': 'bill', 'type': 'expense', 'amount': 9999, 'time': at(2026, 11, 19), 'bookId': 'book-default', 'accountId': 'acc-bank', 'categoryId': 'cat-food', 'note': 'bukan tunai'});
    await tester.pumpWidget(KaskuApp(store: s, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    final card = find.text('Tunai').first;
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    String shown(Finder f) => nb(tester.widget<Text>(f).data!);
    // 100.000 - 15.000 + 50.000 - 20.000
    expect(shown(find.byKey(const Key('accountBalance'))), 'Rp 115.000');
    expect(find.textContaining(' · nasi uduk'), findsOneWidget);
    expect(find.textContaining(' · tarik tunai'), findsOneWidget); // from another book, still this account's money
    expect(find.textContaining(' · isi gopay'), findsOneWidget);
    expect(find.textContaining(' · bukan tunai'), findsNothing);
    expect(find.text('+Rp\u00a050.000'), findsOneWidget);
    expect(find.text('-Rp\u00a020.000'), findsOneWidget);
    expect(tester.getTopLeft(find.textContaining(' · isi gopay')).dy, lessThan(tester.getTopLeft(find.textContaining(' · nasi uduk')).dy));

    await tester.tap(find.byKey(const Key('toggleBalanceDetail')));
    await tester.pump();
    expect(shown(find.byKey(const Key('accountBalance'))), 'Rp ••••••');
    expect(find.textContaining('50.000'), findsNothing);
    app.engine.dispose();
  });
}
