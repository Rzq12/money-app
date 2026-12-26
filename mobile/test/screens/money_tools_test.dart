import 'package:flutter/widgets.dart' show EditableText, Key, Scrollable, Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/logic.dart' show debtPaid;
import 'package:kasku_plus/data/store.dart';
import 'package:material_ui/material_ui.dart' show Dialog;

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
    final f = find.descendant(of: find.byKey(Key(k)), matching: find.byType(EditableText));
    await tester.ensureVisible(f);
    await tester.enterText(f, text);
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, Finder f) => nb(tester.widgetList<Text>(find.descendant(of: f, matching: find.byType(Text))).map((t) => t.data ?? '').join('|'));
  String one(WidgetTester tester, String k) => nb(tester.widget<Text>(find.byKey(Key(k))).data!);
  List<Rec> all(RecordStore s, String kind) => live(s.records, kind);

  testWidgets('Lainnya lists the tools, and each opens with its empty state', (tester) async {
    final app = await open(tester, 'budget');
    expect(find.text('Belum ada anggaran.'), findsOneWidget);
    await key(tester, 'toolBack');
    for (final (page, empty) in [('goals', 'Belum ada tujuan.'), ('debts', 'Belum ada hutang atau piutang.'), ('recurring', 'Belum ada transaksi berulang.'), ('rules', 'Belum ada aturan.')]) {
      await key(tester, 'hub-$page');
      expect(find.text(empty), findsOneWidget);
      await key(tester, 'toolBack');
    }
    expect(find.byKey(const Key('hubSettings')), findsOneWidget);
    app.done();
  });

  testWidgets('a budget: the amount is checked, the overall monthly one gets its fixed id, spending fills it', (tester) async {
    final app = await open(tester, 'budget', [
      {'id': 'b1', 'kind': 'bill', 'type': 'expense', 'amount': 250000, 'time': cur(1), 'bookId': 'book-default', 'accountId': 'acc-cash', 'categoryId': 'cat-food'},
    ]);
    await key(tester, 'toolAdd');
    await key(tester, 'toolSave');
    expect(find.text('Masukkan jumlah'), findsOneWidget);
    await type(tester, 'budgetAmount', '1.000.000');
    await key(tester, 'toolSave');
    final b = app.store.records['budget-book-default']!;
    expect((b['amount'], b['period'], b['categoryId']), (1000000, 'month', null));
    final row = find.byKey(const Key('budget-budget-book-default'));
    expect(text(tester, row), contains('Semua kategori'));
    expect(text(tester, row), contains('Rp 250.000 / Rp 1.000.000'));
    expect(text(tester, row), contains('Sisa Anggaran Rp 750.000'));

    // One per category and period: a second food budget for the month updates the first.
    for (final amount in ['100000', '200000']) {
      await key(tester, 'toolAdd');
      await key(tester, 'categorySelect');
      await key(tester, 'pickCat-cat-food');
      await type(tester, 'budgetAmount', amount);
      await key(tester, 'toolSave');
    }
    final food = all(app.store, 'budget').where((x) => x['categoryId'] == 'cat-food').toList();
    expect(food.single['amount'], 200000);
    expect(text(tester, find.byKey(Key('budget-${food.single['id']}'))), contains('Melebihi anggaran Rp 50.000'));

    // A custom range keeps its two days.
    await key(tester, 'toolAdd');
    await type(tester, 'budgetAmount', '5');
    await tap(tester, find.text('Khusus'));
    expect(find.byKey(const Key('budgetFrom')), findsOneWidget);
    await key(tester, 'toolSave');
    final custom = all(app.store, 'budget').where((x) => x['period'] == 'custom').single;
    expect(custom['end'] as int, greaterThan(custom['start'] as int));

    // Delete asks first.
    await key(tester, 'budget-budget-book-default');
    await key(tester, 'toolDelete');
    await tap(tester, find.descendant(of: find.byType(Dialog), matching: find.text('Hapus')));
    expect(app.store.records['budget-book-default']!['deleted'], true);
    app.done();
  });

  testWidgets('a goal and a deposit: a real transfer that carries the goal id', (tester) async {
    final app = await open(tester, 'goals');
    await key(tester, 'toolAdd');
    await type(tester, 'goalTarget', '5000000');
    await key(tester, 'toolSave');
    expect(find.text('Isi nama dulu.'), findsOneWidget);
    await type(tester, 'goalName', 'Liburan');
    await key(tester, 'toolSave');
    final g = all(app.store, 'goal').single;
    expect((g['name'], g['target'], g['accountId'], g['due']), ('Liburan', 5000000, 'acc-cash', null));

    await key(tester, 'deposit-${g['id']}');
    expect(find.text('Uang dipindahkan ke Tunai dan tercatat sebagai transfer.'), findsOneWidget);
    await type(tester, 'depositAmount', '1000000');
    await key(tester, 'toolSave');
    final t = all(app.store, 'bill').single;
    expect((t['type'], t['amount'], t['accountId'], t['toAccountId'], t['goalId'], t['note']), ('transfer', 1000000, 'acc-bank', 'acc-cash', g['id'], 'Setor: Liburan'));
    expect(text(tester, find.byKey(Key('goalSaved-${g['id']}'))), 'Rp 1.000.000 / Rp 5.000.000');
    expect(find.text(nb('Kurang Rp 4.000.000')).evaluate().isNotEmpty || find.textContaining('4.000.000').evaluate().isNotEmpty, isTrue);

    await key(tester, 'deposit-${g['id']}');
    await type(tester, 'depositAmount', '4000000');
    await key(tester, 'toolSave');
    expect(find.text('Tercapai'), findsOneWidget);
    app.done();
  });

  testWidgets('a debt: payments up to what is left, the sums, and paid off', (tester) async {
    final app = await open(tester, 'debts');
    await key(tester, 'toolAdd');
    await type(tester, 'debtPerson', 'Budi');
    await type(tester, 'debtAmount', '100000');
    await key(tester, 'toolSave');
    final d = all(app.store, 'debt').single;
    expect((d['dir'], d['person'], d['amount'], (d['payments'] as List).length), ('owe', 'Budi', 100000, 0));
    expect(one(tester, 'debtOweSum'), 'Rp 100.000');

    await key(tester, 'debt-${d['id']}');
    await type(tester, 'debtPayAmount', '40000');
    await key(tester, 'debtPay');
    expect(one(tester, 'debtOweSum'), 'Rp 60.000');
    expect(text(tester, find.byKey(Key('debtLeft-${d['id']}'))), 'Rp 60.000');

    // More than is left pays only what is left.
    await key(tester, 'debt-${d['id']}');
    await type(tester, 'debtPayAmount', '999999');
    await key(tester, 'debtPay');
    expect(debtPaid(app.store.records[d['id']]!), 100000);
    expect(text(tester, find.byKey(Key('debtLeft-${d['id']}'))), 'Lunas');

    // A lent one goes in its own group.
    await key(tester, 'toolAdd');
    await tap(tester, find.text('Saya meminjamkan').last);
    await type(tester, 'debtPerson', 'Sari');
    await type(tester, 'debtAmount', '5000');
    await key(tester, 'toolSave');
    expect(one(tester, 'debtLentSum'), 'Rp 5.000');
    app.done();
  });

  testWidgets('a recurring schedule: saved with its day, paused and resumed by its switch', (tester) async {
    final app = await open(tester, 'recurring');
    await key(tester, 'toolAdd');
    await type(tester, 'recAmount', '50000');
    await type(tester, 'recNote', 'Netflix');
    await key(tester, 'toolSave');
    final r = all(app.store, 'recurring').single;
    expect((r['type'], r['amount'], r['categoryId'], r['accountId'], r['freq'], r['note']), ('expense', 50000, 'cat-food', 'acc-cash', 'monthly', 'Netflix'));
    expect(r['day'], DateTime.fromMillisecondsSinceEpoch(r['next'] as int).day);

    await key(tester, 'recActive-${r['id']}');
    expect(app.store.records[r['id']]!['active'], false);
    expect(one(tester, 'recSub-${r['id']}'), 'Bulanan · Dijeda');
    await key(tester, 'recActive-${r['id']}');
    expect(app.store.records[r['id']]!['active'], true);
    expect(app.store.records[r['id']]!['next'] as int, greaterThan(DateTime.now().millisecondsSinceEpoch)); // moved past today

    // A transfer needs two different accounts.
    await key(tester, 'toolAdd');
    await tap(tester, find.text('Transfer').last);
    await type(tester, 'recAmount', '10');
    await key(tester, 'recTo');
    await key(tester, 'option-acc-cash');
    await key(tester, 'toolSave');
    expect(find.byKey(const Key('toolError')), findsOneWidget);
    expect(all(app.store, 'recurring').length, 1);
    app.done();
  });

  testWidgets('a rule needs two letters and shows its category', (tester) async {
    final app = await open(tester, 'rules');
    await key(tester, 'toolAdd');
    await type(tester, 'ruleKeyword', 'g');
    await key(tester, 'toolSave');
    expect(find.text('Kata kunci minimal 2 huruf.'), findsOneWidget);
    await type(tester, 'ruleKeyword', 'gojek');
    await key(tester, 'categorySelect');
    await key(tester, 'pickCat-cat-wage');
    await key(tester, 'toolSave');
    final r = all(app.store, 'rule').single;
    expect((r['keyword'], r['categoryId']), ('gojek', 'cat-wage'));
    expect(text(tester, find.byKey(Key('rule-${r['id']}'))), '“gojek”|Pemasukan · Gaji');
    app.done();
  });

  final recs = <Rec>[
    {'id': 'budget-book-default', 'kind': 'budget', 'bookId': 'book-default', 'categoryId': null, 'amount': 123456789012, 'period': 'month'},
    {'id': 'g', 'kind': 'goal', 'name': 'Rumah impian di tepi pantai yang sangat jauh', 'target': 999999999999, 'accountId': 'acc-cash', 'due': cur(28)},
    {'id': 'd', 'kind': 'debt', 'dir': 'owe', 'person': 'Seseorang dengan nama panjang sekali', 'amount': 123456789012, 'time': cur(1), 'due': cur(2), 'payments': []},
    {
      'id': 'r',
      'kind': 'recurring',
      'type': 'transfer',
      'amount': 123456789012,
      'accountId': 'acc-cash',
      'toAccountId': 'acc-bank',
      'freq': 'monthly',
      'next': cur(28),
      'day': 28,
      'active': true,
      'note': 'Catatan yang panjang',
    },
    {'id': 'u', 'kind': 'rule', 'keyword': 'kata kunci yang panjang sekali', 'categoryId': 'cat-food'},
  ];
  for (final page in ['budget', 'goals', 'debts', 'recurring', 'rules']) {
    testWidgets('the $page page fits a 320-wide phone', (tester) async {
      final app = await open(tester, page, recs, const Size(320, 800));
      expect(tester.takeException(), isNull);
      app.done();
    });
  }
}
