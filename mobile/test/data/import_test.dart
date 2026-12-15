import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/backup.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/import.dart';
import 'package:kasku_plus/data/photos.dart';
import 'package:kasku_plus/data/store.dart';

int at(int y, int m, int d, [int h = 12, int min = 0]) => DateTime(y, m, d, h, min).millisecondsSinceEpoch;

/// A one-sheet .xlsx with shared strings, a number and an inline string.
Uint8List xlsx() {
  final arc = Archive();
  void add(String name, String text) {
    final bytes = utf8.encode(text);
    arc.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('xl/sharedStrings.xml', '<sst xmlns="x"><si><t>Tanggal</t></si><si><t>Keterangan</t></si><si><t>Jumlah</t></si><si><r><t>Indo</t></r><r><t>maret</t></r></si></sst>');
  add(
    'xl/worksheets/sheet1.xml',
    '<worksheet xmlns="x"><sheetData>'
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>'
        '<row r="2"><c r="A2"><v>46336</v></c><c r="B2" t="s"><v>3</v></c><c r="C2"><v>-25000</v></c></row>'
        '<row r="3"><c r="A3" t="inlineStr"><is><t>02/11/2026</t></is></c><c r="C3"><v>5000</v></c></row>'
        '</sheetData></worksheet>',
  );
  return Uint8List.fromList(ZipEncoder().encode(arc));
}

// The rules of the import part of src/logic.js, with the cases of tests/data.test.js and fixes.test.js.
void main() {
  final records = defaultRecords();
  const settings = {'lang': 'id', 'currency': 'IDR', 'bookId': 'book-default', 'lastAccountId': 'acc-cash'};

  test('dates: ISO with a zone, day first, written months, spreadsheet days', () {
    expect(parseDate('2026-11-18 00:30'), at(2026, 11, 18, 0, 30));
    expect(parseDate(DateTime(2026, 11, 18, 0, 30).toUtc().toIso8601String()), at(2026, 11, 18, 0, 30));
    expect(parseDate('18/11/2026'), at(2026, 11, 18));
    expect(parseDate('18.11.26 09:15'), at(2026, 11, 18, 9, 15));
    expect(parseDate('18.11.2026', false), isNull); // free text keeps to - and /
    expect(parseDate('14 Nov 2026 pukul 19:05'), at(2026, 11, 14, 19, 5));
    expect(parseDate('3 Agt 2026'), at(2026, 8, 3));
    expect(parseDate(46336), at(2026, 11, 10)); // a spreadsheet serial day: 20767 days after 1 Jan 1970
    expect(parseDate('hello'), isNull);
  });

  test('CSV: the delimiter of the first line, quotes, a BOM and empty rows', () {
    expect(parseCsv('﻿a;b\n"x;y";"say ""hi"""\r\n\n1;2'), [
      ['a', 'b'],
      ['x;y', 'say "hi"'],
      ['1', '2'],
    ]);
  });

  test('BUG-005: CSV exported by the app imports back on the same date and time', () {
    final time = at(2026, 11, 18, 0, 30);
    final rows = [
      ['date', 'type', 'category', 'account', 'to_account', 'member', 'amount', 'note', 'tags'],
      [DateTime.fromMillisecondsSinceEpoch(time).toUtc().toIso8601String(), 'expense', 'Makan', 'Tunai', '', 'Diri sendiri', 25000, 'nasi', ''],
    ];
    final c = rowsToCandidates(rows, records, settings).list.single;
    expect((c['categoryId'], c['time'], c['accountId'], c['guessed']), ('cat-food', time, 'acc-cash', false));
  });

  test('BUG-006: a headerless row with the amount before the date', () {
    final c = rowsToCandidates([
      ['Kopi', 25000, '18/11/2026'],
    ], records, settings).list.single;
    expect((c['amount'], c['time'], c['note']), (25000.0, at(2026, 11, 18), 'Kopi'));
  });

  test('a bank layout with debit and credit columns', () {
    final rows = [
      ['Tanggal', 'Keterangan', 'Debit', 'Kredit'],
      ['01/11/2026', 'Indomaret', '25.000', ''],
      ['02/11/2026', 'Gaji', '', '5.000.000'],
    ];
    expect([for (final c in rowsToCandidates(rows, records, settings).list) (c['type'], c['amount'])], [('expense', 25000.0), ('income', 5000000.0)]);
  });

  test('Money+ bill export: header below the summary block, transfers between known accounts', () {
    final recs = {
      ...records,
      'acc-bca': <String, Object?>{'id': 'acc-bca', 'kind': 'account', 'name': 'bca', 'currency': 'IDR'},
      'acc-tab': <String, Object?>{'id': 'acc-tab', 'kind': 'account', 'name': 'tabungan', 'currency': 'IDR'},
    };
    const csv = '\uFEFFExport summary\nItem,Value\nLedger,utama\nExported at,2026-12-15 20:41:40\nBill count,4\n\n\nBill details\n'
        'Date,Category,Amount,Type,Account,Member,Currency,Ledger,Note,Transfer to\n'
        '2026-12-15 19:39:20,Food,14000,Expense,bca,Me,IDR,utama,makan malam,\n'
        '2026-12-07 08:25:18,Salary,15000,Income,tabungan,Me,IDR,utama,,\n'
        '2026-11-27 20:56:50,,2000000,Transfer,tabungan,,IDR,utama,,bca\n'
        '2026-11-22 18:38:03,,3000,Transfer,transport,,IDR,utama,,bca\n';
    final r = rowsToCandidates(parseCsv(csv), recs, settings);
    expect([for (final c in r.list) (c['type'], c['amount'], c['categoryId'], c['accountId'], c['toAccountId'])], [
      ('expense', 14000.0, 'cat-food', 'acc-bca', null),
      ('income', 15000.0, 'cat-wage', 'acc-tab', null),
      ('transfer', 2000000.0, null, 'acc-tab', 'acc-bca'),
    ]);
    expect(r.list.first['time'], at(2026, 12, 15, 19, 39));
    expect(r.skipped, 1); // "transport" is no account here
  });

  test('bad files give no rows instead of throwing; transfers are skipped', () {
    expect(rowsToCandidates(parseCsv('hello\nworld'), records, settings).list, isEmpty);
    expect(rowsToCandidates(const [], records, settings).list, isEmpty);
    final r = rowsToCandidates([
      ['date', 'type', 'amount'],
      ['01/11/2026', 'transfer', '5'],
    ], records, settings);
    expect((r.list.length, r.skipped), (0, 1));
  });

  test('xlsx: the first sheet, shared and inline strings, numbers and serial dates', () {
    final rows = readXlsx(xlsx());
    expect(rows.first, ['Tanggal', 'Keterangan', 'Jumlah']);
    expect(rows[1], [46336, 'Indomaret', -25000]);
    expect(rows[2], ['02/11/2026', '', 5000]);
    final list = rowsToCandidates(rows, records, settings).list;
    expect([for (final c in list) (c['type'], c['amount'])], [('expense', 25000.0), ('income', 5000.0)]);
  });

  test('pasted notifications: one bill per paragraph, the merchant as the note', () {
    final r = parseNotifText('Pembayaran Rp 25.000 ke KOPI KENANGAN pada 14/11/2026 berhasil\n\nDana masuk Rp1.500.000 dari BUDI SANTOSO\n\nHalo apa kabar', records, settings, at(2026, 11, 20));
    expect(r.skipped, 1);
    expect([for (final c in r.list) (c['type'], c['amount'], c['note'], c['time'])], [('expense', 25000.0, 'KOPI KENANGAN', at(2026, 11, 14)), ('income', 1500000.0, 'BUDI SANTOSO', at(2026, 11, 20))]);
  });

  test('duplicates: same day, type, amount, account and note, oldest first', () {
    Rec b(String id, int created, [String note = 'kopi']) => {'id': id, 'kind': 'bill', 'type': 'expense', 'amount': 25000, 'time': at(2026, 11, 18, 8), 'accountId': 'acc-cash', 'note': note, 'createdAt': created};
    final groups = findDuplicates([b('b', 2), b('a', 1), b('c', 3, 'teh')]);
    expect(groups.single.map((x) => x['id']), ['a', 'b']);
    expect(looseKey(b('x', 1)), '2026-11-18|expense|2500000');
  });

  test('backup: the web\'s version 3 file, and a restore that wins over later edits', () async {
    final store = RecordStore(MemoryDisk());
    final photos = MemoryPhotoStore();
    store.put({'id': 'b1', 'kind': 'bill', 'type': 'expense', 'amount': 5, 'time': 1, 'hasPhoto': true});
    await photos.put('b1', 'data:image/jpeg;base64,AAAA');
    final json = jsonDecode(await backupJson(store, photos, 42)) as Map;
    expect((json['app'], json['version'], json['exportedAt']), ('kasku-plus', 3, 42));
    expect(json['photos'], {'b1': 'data:image/jpeg;base64,AAAA'});
    expect((json['settings'] as Map).keys, backupSettings);

    // Later the bill is changed and its photo lost; restoring brings both back, stamped now.
    store.put({'id': 'b1', 'amount': 99});
    store.put({'id': 'new', 'kind': 'bill', 'type': 'expense', 'amount': 1, 'time': 2});
    final other = MemoryPhotoStore();
    await restoreBackup(store, other, jsonEncode(json), 9999999999999);
    expect(store.records['b1']!['amount'], 5);
    expect(store.records['b1']!['updatedAt'], 9999999999999);
    expect(store.records.containsKey('new'), isTrue); // made after the backup: kept
    expect(await other.get('b1'), 'data:image/jpeg;base64,AAAA');
    await expectLater(restoreBackup(store, other, '{"app":"x"}', 1), throwsFormatException);
    await expectLater(restoreBackup(store, other, 'not json', 1), throwsFormatException);
  });

  test('CSV export: oldest first, with a BOM and formulas kept as text', () {
    final recs = {
      ...defaultRecords(),
      'b2': {
        'id': 'b2',
        'kind': 'bill',
        'type': 'expense',
        'amount': 25000,
        'time': at(2026, 11, 18, 0, 30),
        'categoryId': 'cat-food',
        'accountId': 'acc-cash',
        'memberId': 'mem-me',
        'note': '=1+1',
        'tags': ['a', 'b'],
      },
      'b1': {'id': 'b1', 'kind': 'bill', 'type': 'transfer', 'amount': 5, 'time': at(2026, 11, 1), 'accountId': 'acc-cash', 'toAccountId': 'acc-bank', 'memberId': 'mem-me'},
    };
    final lines = exportCsv(recs, 'id').split('\n');
    expect(lines.first, '﻿"date","type","category","account","to_account","member","amount","note","tags"');
    expect(lines[1], '"2026-11-01 12:00","transfer","","Tunai","Kartu debit","Diri sendiri","5","",""');
    expect(lines[2], '"2026-11-18 00:30","expense","Makan","Tunai","","Diri sendiri","25000","\'=1+1","a b"');
    // And it reads back in, the transfer between its two accounts too.
    final back = rowsToCandidates(parseCsv(exportCsv(recs, 'id')), defaultRecords(), settings).list;
    expect([for (final c in back) (c['type'], c['time'], c['accountId'], c['toAccountId'])], [
      ('transfer', at(2026, 11, 1), 'acc-cash', 'acc-bank'),
      ('expense', at(2026, 11, 18, 0, 30), 'acc-cash', null),
    ]);
  });
}
