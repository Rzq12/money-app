import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Key, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/files.dart';
import 'package:kasku_plus/data/photos.dart';
import 'package:kasku_plus/data/receipt_camera.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/widgets/bill_rows.dart' show BillRow;
import 'package:material_ui/material_ui.dart' show Dialog;

import 'ledger_screen_test.dart' show cur, offlineApp;

/// Hands out [next] when a file is picked, and keeps what was shared.
class FakeFiles implements FileIO {
  PickedFile? next;
  final shared = <(String, String, String)>[]; // name, text, mime

  @override
  Future<PickedFile?> pick(List<String> extensions) async => next;

  @override
  Future<void> share(String name, Uint8List bytes, String mime) async => shared.add((name, utf8.decode(bytes), mime));
}

class FakeCamera implements ReceiptCamera {
  @override
  Future<String?> take() async => 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
}

void main() {
  setUpAll(() => initializeDateFormatting());
  late FakeFiles files;
  late MemoryPhotoStore photos;
  setUp(() {
    files = FakeFiles();
    photos = MemoryPhotoStore();
    FileIO.instance = files;
    PhotoStore.instance = photos;
    ReceiptCamera.instance = FakeCamera();
  });

  Future<({RecordStore store, void Function() done})> open(WidgetTester tester, String? page, [List<Rec> recs = const [], Size size = const Size(400, 900)]) async {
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
  Future<void> ok(WidgetTester tester) => tap(tester, find.descendant(of: find.byType(Dialog), matching: find.text('OK')));
  String one(WidgetTester tester, String k) => tester.widget<Text>(find.byKey(Key(k))).data!;
  List<Rec> bills(RecordStore s) => live(s.records, 'bill');

  testWidgets('pasted notifications: a preview with a duplicate unticked, then the import', (tester) async {
    final app = await open(tester, 'import', [
      {'id': 'old', 'kind': 'bill', 'type': 'expense', 'amount': 25000, 'time': DateTime(2026, 11, 14, 8).millisecondsSinceEpoch, 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food'},
    ]);
    expect(find.text('Tidak ada transaksi ganda.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('impText')), 'Pembayaran Rp 25.000 ke KOPI KENANGAN pada 14/11/2026\n\nDana masuk Rp 1.500.000 dari BUDI');
    await tester.pumpAndSettle();
    await key(tester, 'impRead');
    expect(one(tester, 'impStatus'), '2 transaksi terbaca, 0 baris dilewati.');
    expect(one(tester, 'candSub-0'), contains('mungkin ganda'));
    expect(find.text('Impor 1 transaksi'), findsOneWidget); // the possible duplicate starts unticked

    await key(tester, 'impDo');
    expect(one(tester, 'impStatus'), '1 transaksi diimpor.');
    final added = bills(app.store).where((b) => b['id'] != 'old').single;
    expect((added['type'], added['amount'], added['note'], added['bookId'], added['memberId'], added['kind']), ('income', 1500000.0, 'BUDI', 'book-default', 'mem-me', 'bill'));
    expect(added.containsKey('guessed'), isFalse);
    app.done();
  });

  testWidgets('a CSV file, an old .xls, a broken file, and cleaning up duplicates', (tester) async {
    Rec dup(String id, int created) => {'id': id, 'kind': 'bill', 'type': 'expense', 'amount': 9000, 'time': cur(3), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'note': 'kopi', 'createdAt': created};
    final app = await open(tester, 'import', [dup('d1', 1), dup('d2', 2), dup('d3', 3)]);
    files.next = (name: 'bank.csv', bytes: Uint8List.fromList(utf8.encode('Tanggal;Keterangan;Debit;Kredit\n01/11/2026;Indomaret;25.000;\n02/11/2026;Gaji;;5.000.000')));
    await key(tester, 'impPick');
    expect(one(tester, 'impStatus'), '2 transaksi terbaca, 0 baris dilewati.');
    await key(tester, 'impCancel');
    expect(find.byKey(const Key('impDo')), findsNothing);

    files.next = (name: 'old.XLS', bytes: Uint8List(0));
    await key(tester, 'impPick');
    expect(one(tester, 'impStatus'), contains('.xls'));
    files.next = (name: 'x.xlsx', bytes: Uint8List.fromList([1, 2, 3]));
    await key(tester, 'impPick');
    expect(one(tester, 'impStatus'), 'File tidak bisa dibaca.');

    await key(tester, 'dupClean-d1');
    await tap(tester, find.descendant(of: find.byType(Dialog), matching: find.text('Hapus')));
    expect(bills(app.store).map((b) => b['id']), ['d1']); // the first one stays
    app.done();
  });

  testWidgets('backup: export through the share sheet, restore after asking, and the CSV', (tester) async {
    final app = await open(tester, 'backup', [
      {'id': 'b1', 'kind': 'bill', 'type': 'expense', 'amount': 5, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food', 'memberId': 'mem-me', 'hasPhoto': true},
    ]);
    await tester.runAsync(() => photos.put('b1', 'data:image/jpeg;base64,AAAA'));
    await key(tester, 'exportBackup');
    final (name, text, mime) = files.shared.single;
    expect(name, startsWith('kasku-backup-'));
    expect(mime, 'application/json');
    final json = jsonDecode(text) as Map;
    expect((json['app'], json['version']), ('kasku-plus', 3));
    expect((json['photos'] as Map).keys, ['b1']);

    // Restoring brings back a bill deleted since.
    app.store.remove('b1');
    files.next = (name: name, bytes: Uint8List.fromList(utf8.encode(text)));
    await key(tester, 'importBackup');
    await ok(tester);
    expect(find.text('Cadangan dipulihkan.'), findsOneWidget);
    await ok(tester);
    expect(app.store.records['b1']!['deleted'], isNot(true));

    files.next = (name: 'x.json', bytes: Uint8List.fromList(utf8.encode('{}')));
    await key(tester, 'importBackup');
    await ok(tester);
    expect(find.text('Pilih file cadangan yang valid'), findsOneWidget);
    await ok(tester);

    await key(tester, 'exportCsv');
    expect(files.shared.last.$1, endsWith('.csv'));
    expect(files.shared.last.$2, contains('"Makan","Tunai"'));
    app.done();
  });

  testWidgets('a receipt photo: taken in the editor, kept on the device, removed again', (tester) async {
    final app = await open(tester, null);
    await key(tester, 'recordButton');
    await key(tester, 'cat-cat-food');
    await key(tester, 'photoChip');
    expect(find.byKey(const Key('photoThumb')), findsOneWidget);
    expect(find.text('Ganti foto'), findsOneWidget);
    await key(tester, 'key-5');
    await key(tester, 'key-ok');
    final b = bills(app.store).single;
    expect(b['hasPhoto'], true);
    expect(photos.photos[b['id']], startsWith('data:image/'));

    // Opening it again shows the photo; deleting the photo clears the flag.
    await tester.scrollUntilVisible(find.byType(BillRow), 200, scrollable: find.byType(Scrollable).first);
    await tap(tester, find.byType(BillRow).first);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero)); // the photo is read back
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photoThumb')), findsOneWidget);
    await key(tester, 'photoDelete');
    await key(tester, 'key-ok');
    expect(app.store.records[b['id']]!['hasPhoto'], false);
    expect(photos.photos.containsKey(b['id']), isFalse);
    app.done();
  });

  for (final page in ['import', 'backup']) {
    testWidgets('the $page page fits a 320-wide phone', (tester) async {
      final app = await open(tester, page, const [], const Size(320, 700));
      expect(tester.takeException(), isNull);
      app.done();
    });
  }
}
