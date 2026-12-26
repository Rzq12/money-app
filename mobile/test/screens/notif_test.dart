import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, Scrollable, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/notif.dart';
import 'package:kasku_plus/data/notif_reader.dart';
import 'package:kasku_plus/data/store.dart';

import 'ledger_screen_test.dart' show offlineApp;

/// The Android side (MainActivity.kt and NotifStore.kt), kept in memory.
class FakeAndroid {
  Map<String, Object?> config = {};
  List<Rec> items = [];
  bool access = false, canNotify = false, opened = false;
  final calls = <String>[];

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'state':
        return {'access': access, 'canNotify': canNotify, 'config': jsonEncode(config), 'items': jsonEncode(items)};
      case 'setConfig':
        config = Map<String, Object?>.from(jsonDecode(call.arguments as String) as Map);
      case 'remove':
        items.removeWhere((x) => (call.arguments as List).contains(x['id']));
      case 'clear':
        config = {};
        items = [];
      case 'opened':
        final was = opened;
        opened = false;
        return was;
      case 'apps':
        return [
          {'pkg': 'com.example.camera', 'name': 'Kamera'},
          {'pkg': 'com.bca', 'name': 'BCA mobile'},
        ];
    }
    return null;
  }
}

void main() {
  setUpAll(() => initializeDateFormatting());

  late FakeAndroid android;
  setUp(() {
    android = FakeAndroid();
    NotifReader.instance = NotifReader();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(NotifReader.channel, android.handle);
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(NotifReader.channel, null));

  Rec caught(String id, String text, {String state = 'new'}) => {
    ...parseItem({'id': id, 'pkg': 'com.bca', 'app': 'BCA mobile', 'title': '', 'text': text, 'time': DateTime(2026, 12, 20, 9).millisecondsSinceEpoch}, defaultRecords(), const {}, 'acc-bank')!,
    'state': state,
  };

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, {bool page = true}) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    if (page) {
      await tester.tap(find.byKey(const Key('nav-more')));
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('hub-notif'));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    return (store: app.store, done: app.engine.dispose);
  }

  Future<void> key(WidgetTester tester, String k) async {
    await tester.ensureVisible(find.byKey(Key(k)));
    await tester.tap(find.byKey(Key(k)));
    await tester.pumpAndSettle();
  }

  List<Rec> bills(RecordStore s) => live(s.records, 'bill');

  testWidgets('switching it on asks for the missing permissions, and an app is linked to an account', (tester) async {
    final app = await open(tester);
    expect(find.byKey(const Key('notifAccess')), findsNothing);
    await key(tester, 'notifSwitch');
    await key(tester, 'notifAccess');
    await key(tester, 'notifAsk');
    expect(android.calls, containsAll(['openAccess', 'askNotify']));

    await key(tester, 'notifAddApp');
    // The bank comes before the camera.
    expect(tester.getTopLeft(find.text('BCA mobile')).dy, lessThan(tester.getTopLeft(find.text('Kamera')).dy));
    await key(tester, 'app-com.bca');
    await key(tester, 'option-acc-bank');
    expect(android.config, {
      'enabled': true,
      'owner': 'u1',
      'apps': {
        'com.bca': {'name': 'BCA mobile', 'accountId': 'acc-bank'},
      },
    });
    expect(find.text('Kartu debit'), findsOneWidget);

    await key(tester, 'notifApp-com.bca');
    await key(tester, 'option-');
    expect(android.config['apps'], isEmpty);
    app.done();
  });

  testWidgets('Tambahkan records a waiting transaction, Tidak drops it', (tester) async {
    android.items = [caught('a', 'Pembayaran Rp 1.000.000 di TOKOPEDIA berhasil'), caught('b', 'Transfer masuk Rp50.000 dari ANI')];
    final app = await open(tester);
    await key(tester, 'skip-b');
    expect(bills(app.store), isEmpty);
    await key(tester, 'add-a');
    final b = bills(app.store).single;
    expect((b['id'], b['type'], b['amount'], b['note'], b['accountId']), ('a', 'expense', 1000000, 'TOKOPEDIA', 'acc-bank'));
    expect(android.items, isEmpty);
    app.done();
  });

  testWidgets('one approved in the notification while the app was closed is recorded at start, once', (tester) async {
    final yes = caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil', state: 'add');
    android.items = [yes];
    final app = await open(tester, page: false);
    expect(bills(app.store).single['amount'], 25000);
    expect(android.items, isEmpty);

    // Android still has it (the app ended before the removal), and the user has corrected it since.
    app.store.put({'id': 'a', 'amount': 20000});
    android.items = [yes];
    await NotifReader.instance.refresh();
    await tester.pumpAndSettle();
    expect(bills(app.store).single['amount'], 20000);
    expect(android.items, isEmpty);
    app.done();
  });

  testWidgets('approved while the app runs: recorded as soon as Android says so', (tester) async {
    final app = await open(tester, page: false);
    android.items = [caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil', state: 'add')];
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage('kasku/notif', const StandardMethodCodec().encodeMethodCall(const MethodCall('changed')), (_) {});
    await tester.pumpAndSettle();
    expect(bills(app.store).single['id'], 'a');
    app.done();
  });

  testWidgets('a tap on the row opens the record form filled in; saving takes it off the list', (tester) async {
    android.items = [caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil')];
    final app = await open(tester);
    await key(tester, 'wait-a');
    expect(find.byKey(const Key('deleteBill')), findsNothing); // it is a new one
    // Closed without saving, it keeps waiting.
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect((bills(app.store).length, android.items.length), (0, 1));
    await key(tester, 'wait-a');
    await key(tester, 'key-ok');
    expect((bills(app.store).single['id'], bills(app.store).single['amount']), ('a', 25000));
    expect(android.items, isEmpty);
    app.done();
  });

  testWidgets('a tap on the notification opens the list', (tester) async {
    android
      ..opened = true
      ..items = [caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil')];
    final app = await open(tester, page: false);
    expect(find.byKey(const Key('add-a')), findsOneWidget);
    app.done();
  });

  testWidgets('another account does not get the settings or the queue', (tester) async {
    android
      ..config = {'enabled': true, 'owner': 'someone-else'}
      ..items = [caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil', state: 'add')];
    final app = await open(tester, page: false);
    expect(bills(app.store), isEmpty);
    expect(android.items, isEmpty);
    expect(android.config, isEmpty);
    app.done();
  });

  test('with the storage full, an approved transaction stays queued', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final disk = MemoryDisk();
    final store = RecordStore(disk);
    android.items = [caught('a', 'Pembayaran Rp 25.000 di KOPI berhasil', state: 'add')];
    disk.full = true;
    final reader = NotifReader.instance..attach(store, user: () => 'u1', onOpen: () {});
    await reader.refresh();
    expect((bills(store).length, android.items.length), (0, 1));
    expect(await reader.add(android.items.single), isFalse);
    disk.full = false;
    await reader.refresh();
    expect((bills(store).length, android.items.length), (1, 0));
    reader.detach(store);
  });

  testWidgets('iPhone: no row in the menu', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final app = await open(tester, page: false);
    await tester.tap(find.byKey(const Key('nav-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hub-rules')), findsOneWidget);
    expect(find.byKey(const Key('hub-notif')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
    app.done();
  });
}
