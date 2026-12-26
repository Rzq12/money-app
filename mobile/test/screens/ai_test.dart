import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter/widgets.dart' show Key, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/ai.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/logic.dart' show dayKeyOf;
import 'package:kasku_plus/data/photos.dart';
import 'package:kasku_plus/data/receipt_camera.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/data/voice.dart';
import 'package:kasku_plus/sync/api.dart';
import 'package:kasku_plus/widgets/chat_bubble.dart';

import 'import_backup_test.dart' show FakeCamera;
import 'ledger_screen_test.dart' show cur, offlineApp;

/// A fake `ai` Edge Function: answers per task, and counts the calls.
class FakeAiServer {
  final calls = <String>[];
  bool down = false;
  Map<String, Object?> Function(String task, Map payload)? answer;
  String? summaryText;

  http.Client get client => MockClient((req) async {
    if (down) throw const SocketException('offline');
    if (req.url.path == '/rest/v1/ai_summaries') {
      return http.Response(
        jsonEncode(
          summaryText == null
              ? []
              : [
                  {'text': summaryText, 'generated_at': '2026-12-01T08:00:00Z'},
                ],
        ),
        200,
      );
    }
    final body = jsonDecode(req.body) as Map;
    final task = body['task'] as String;
    calls.add(task);
    final result = answer?.call(task, body['payload'] as Map) ?? {};
    return http.Response(jsonEncode({'ok': true, 'result': result, 'remaining': 41}), 200);
  });
}

class FakeVoice implements Voice {
  @override
  Future<void> listen({required String lang, required void Function(String) onWords, required void Function(VoiceError) onError, required void Function() onDone}) async {
    onWords('makan siang 25rb');
    onDone();
  }

  @override
  Future<void> stop() async {}
}

void main() {
  setUpAll(() => initializeDateFormatting());
  late FakeAiServer server;
  setUp(() {
    server = FakeAiServer();
    Ai.make = (store) => Ai(store: store, api: Api(server.client, baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => 't'));
    ChatBubble.teased = true; // no automatic unfold in these tests
    PhotoStore.instance = MemoryPhotoStore();
    ReceiptCamera.instance = FakeCamera();
    Voice.instance = FakeVoice();
  });
  tearDown(() => Ai.make = null);

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, {String? page, List<Rec> recs = const [], Size size = const Size(400, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = offlineApp();
    await tester.runAsync(app.auth.load);
    if (recs.isNotEmpty) app.store.putMany(recs);
    await tester.pumpWidget(KaskuApp(store: app.store, auth: app.auth, engine: app.engine));
    await tester.pumpAndSettle();
    if (page != null) {
      await tester.tap(find.byKey(const Key('nav-more')));
      await tester.pumpAndSettle();
      final f = find.byKey(Key('hub-$page'));
      await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(f); // it may still be half under the bottom bar
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    return (store: app.store, done: app.engine.dispose);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, String k) => tap(tester, find.byKey(Key(k)));
  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('chatInput')), text);
    await tester.pumpAndSettle();
    await key(tester, 'chatSend');
  }

  List<Rec> bills(RecordStore s) => live(s.records, 'bill');
  String today() => dayKeyOf(DateTime.now().millisecondsSinceEpoch);

  group('the AI client', () {
    Ai client(http.Client c, [RecordStore? store]) => Ai(store: store ?? RecordStore(MemoryDisk()), api: Api(c, baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => 't'));
    Matcher code(String c) => throwsA(isA<AiError>().having((e) => e.code, 'code', c));

    test('a result, the allowance left, and the error codes', () async {
      var reply = http.Response(
        jsonEncode({
          'ok': true,
          'result': {
            'ids': ['cat-food'],
          },
          'remaining': 7,
        }),
        200,
      );
      final ai = client(MockClient((_) async => reply));
      expect(await ai.call('categorize', {}), {
        'ids': ['cat-food'],
      });
      expect((ai.remaining, ai.configured), (7, true));

      reply = http.Response(jsonEncode({'ok': false, 'error': 'limit'}), 429);
      await expectLater(ai.call('x', {}), code('limit'));
      expect(ai.remaining, 0);
      reply = http.Response('', 404);
      await expectLater(ai.call('x', {}), code('not_configured'));
      expect(ai.configured, false);
      expect(aiReasonKey(const AiError('weird')), 'aiErr_provider');
    });

    test('offline, switched off, or no server', () async {
      await expectLater(client(MockClient((_) => throw const SocketException('x'))).call('x', {}), code('offline'));
      final store = RecordStore(MemoryDisk());
      final ai = client(MockClient((_) async => http.Response('{}', 200)), store)..setOff(true);
      expect(store.settings['aiOff'], true);
      await expectLater(ai.call('x', {}), code('off'));
      store.setSettings({'aiOff': false});
      await expectLater(Ai(store: store).call('x', {}), code('not_configured'));
    });

    test('the context names only the user\'s own categories and live wallets', () {
      final store = RecordStore(MemoryDisk());
      store.put({'id': 'acc-old', 'kind': 'account', 'name': 'Lama', 'archived': true});
      final c = client(MockClient((_) async => http.Response('{}', 200)), store).context();
      expect(c['today'], today());
      expect((c['categories'] as List).first, containsPair('id', isA<String>()));
      expect((c['accounts'] as List).map((a) => (a as Map)['id']), isNot(contains('acc-old')));
    });
  });

  testWidgets('chat: a sentence becomes proposals to save one by one, undo and dismiss', (tester) async {
    server.answer = (task, p) => {
      'transactions': [
        {'type': 'expense', 'amount': 25000, 'categoryId': 'cat-food', 'accountId': null, 'toAccountId': null, 'date': today(), 'note': 'bakso', 'tags': []},
        {'type': 'expense', 'amount': 5000, 'categoryId': 'cat-traffic', 'accountId': 'acc-bank', 'toAccountId': null, 'date': today(), 'note': 'parkir', 'tags': []},
        {'type': 'expense', 'amount': 1000, 'categoryId': 'cat-food', 'accountId': 'acc-cash', 'toAccountId': null, 'date': today(), 'note': 'permen', 'tags': []},
      ],
    };
    final app = await open(tester, page: 'chat');
    await say(tester, 'bakso 25rb sama parkir 5rb');
    expect(server.calls, ['parse']);
    expect(find.text('Dompet belum disebut; dipakai dompet terakhir. Periksa dulu.'), findsOneWidget); // only the first named no wallet
    expect(find.byKey(const Key('saveAll-1')), findsOneWidget);
    final ids = [for (final p in ((app.store.settings['chat'] as List).last as Map)['proposals'] as List) (p as Map)['id'] as String];
    await key(tester, 'save-${ids[0]}');
    expect((bills(app.store).single['note'], bills(app.store).single['accountId']), ('bakso', 'acc-cash')); // the last-used wallet
    await key(tester, 'undo-${ids[0]}');
    expect(bills(app.store), isEmpty);
    await key(tester, 'dismiss-${ids[2]}');
    expect(find.text('Diabaikan.'), findsOneWidget);
    await key(tester, 'save-${ids[1]}');
    expect(bills(app.store).single['accountId'], 'acc-bank');

    await key(tester, 'chatClear');
    expect(app.store.settings['chat'], isEmpty);
    app.done();
  });

  testWidgets('chat: a question gets an answer; with AI down, keywords take over', (tester) async {
    server.answer = (task, p) => {'answer': 'Rp 1,2 jt, paling banyak Makan.'};
    final app = await open(tester, page: 'chat');
    await say(tester, 'berapa pengeluaranku bulan ini?');
    expect(server.calls, ['ask']);
    expect(find.text('Rp 1,2 jt, paling banyak Makan.'), findsOneWidget);

    server.down = true;
    await say(tester, 'berapa sisa uangku?');
    expect(find.textContaining('Sedang offline.'), findsOneWidget);
    await say(tester, 'makan siang 25rb');
    final last = (app.store.settings['chat'] as List).last as Map;
    final p = (last['proposals'] as List).single as Map;
    expect((p['type'], p['amount'], p['categoryId']), ('expense', 25000.0, 'cat-food'));
    expect('${last['note']}', contains('Sedang offline.'));
    app.done();
  });

  testWidgets('the chat bubble on the ledger: a pill opens the chat with its question', (tester) async {
    server.answer = (task, p) => {'answer': 'Banyak.'};
    final app = await open(tester);
    await key(tester, 'chatBubble');
    await key(tester, 'cbSpend');
    expect(server.calls, ['ask']);
    expect(find.text('Banyak.'), findsOneWidget);
    expect(find.byKey(const Key('chatInput')), findsOneWidget);
    app.done();
  });

  testWidgets('bill editor: AI suggests the category of a note no rule knows, and reads a receipt', (tester) async {
    server.answer = (task, p) => task == 'categorize'
        ? {
            'ids': ['cat-traffic'],
          }
        : {'readable': true, 'total': 48500, 'merchant': 'Indomaret', 'date': '2026-11-03', 'categoryId': 'cat-daily'};
    final app = await open(tester);
    await key(tester, 'recordButton');
    await tester.enterText(find.byKey(const Key('noteField')), 'ojol ke kantor');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(server.calls, ['categorize']);
    expect(tester.widget<Text>(find.byKey(const Key('aiNote'))).data, 'Kategori disarankan dari catatanmu.');

    await key(tester, 'photoChip');
    await key(tester, 'receiptRead');
    expect(server.calls.last, 'receipt');
    expect(tester.widget<Text>(find.byKey(const Key('amount'))).data, '48.500');
    expect(tester.widget<Text>(find.byKey(const Key('aiNote'))).data, 'Diisi dari struk. Periksa sebelum menyimpan.');
    await key(tester, 'key-ok');
    final b = bills(app.store).single;
    expect((b['amount'], b['note'], b['categoryId'], b['hasPhoto']), (48500, 'Indomaret', 'cat-daily', true));
    expect(DateTime.fromMillisecondsSinceEpoch(b['time'] as int).day, 3);
    app.done();
  });

  testWidgets('bill editor: speaking "makan siang 25rb" fills it in', (tester) async {
    final app = await open(tester);
    await key(tester, 'recordButton');
    await key(tester, 'voiceChip');
    expect(tester.widget<Text>(find.byKey(const Key('amount'))).data, '25.000');
    await key(tester, 'key-ok');
    expect((bills(app.store).single['amount'], bills(app.store).single['categoryId']), (25000, 'cat-food'));
    app.done();
  });

  testWidgets('import: guessed rows take the category AI picks', (tester) async {
    server.answer = (task, p) => {
      'ids': [for (final _ in p['notes'] as List) 'cat-traffic'],
    };
    final app = await open(tester, page: 'import');
    await tester.enterText(find.byKey(const Key('impText')), 'Pembayaran Rp 12.000 ke XYZ123 pada 14/11/2026');
    await tester.pumpAndSettle();
    await key(tester, 'impRead');
    expect(server.calls, ['categorize']);
    expect(tester.widget<Text>(find.byKey(const Key('candSub-0'))).data, contains('kategori dari AI'));
    app.done();
  });

  testWidgets('reports: the stored monthly summary, and making a new one', (tester) async {
    server.summaryText = 'Bulan ini kamu paling banyak makan di luar.';
    server.answer = (task, p) => {'text': 'Ringkasan baru.', 'generatedAt': '2026-12-06T10:00:00Z'};
    final app = await open(
      tester,
      recs: [
        {'id': 'a', 'kind': 'bill', 'type': 'expense', 'amount': 30000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food'},
      ],
      size: const Size(400, 1600),
    );
    await key(tester, 'nav-analysis');
    expect(find.text('Bulan ini kamu paling banyak makan di luar.'), findsOneWidget);
    await key(tester, 'summaryMake');
    expect(server.calls, ['summary']);
    expect(find.text('Ringkasan baru.'), findsOneWidget);
    app.done();
  });

  testWidgets('settings: switching AI off hides the summary and the question pills', (tester) async {
    final app = await open(
      tester,
      recs: [
        {'id': 'a', 'kind': 'bill', 'type': 'expense', 'amount': 30000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food'},
      ],
      size: const Size(400, 1600),
    );
    await key(tester, 'nav-more');
    await key(tester, 'hubSettings');
    await key(tester, 'aiSwitch');
    expect(app.store.settings['aiOff'], true);
    await tap(tester, find.byTooltip('Kembali').first); // the app runs in Indonesian
    await key(tester, 'nav-analysis');
    expect(find.byKey(const Key('summaryMake')), findsNothing);
    await key(tester, 'nav-ledger');
    await key(tester, 'chatBubble');
    expect(find.byKey(const Key('cbAsk')), findsOneWidget);
    expect(find.byKey(const Key('cbSpend')), findsNothing);
    app.done();
  });

  testWidgets('the chat page fits a 320-wide phone', (tester) async {
    final app = await open(tester, page: 'chat', size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    app.done();
  });
}
