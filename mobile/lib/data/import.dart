// Import from CSV / XLSX / pasted notification text, and duplicate detection: a port of the import
// part of src/logic.js with the same rules (tests/*.test.js → test/data/import_test.dart).
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'logic.dart';
import 'store.dart';

const _mon = {'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5, 'jun': 6, 'jul': 7, 'agu': 8, 'agt': 8, 'aug': 8, 'sep': 9, 'okt': 10, 'oct': 10, 'nov': 11, 'des': 12, 'dec': 12};

int _ms(int y, int m, int d, [int h = 12, int min = 0]) => DateTime(y, m, d, h, min).millisecondsSinceEpoch;

/// A date in a cell or text, day first as written in Indonesia, as epoch ms; null when there is none.
/// [loose] allows dots as separators (spreadsheet cells); free text keeps to - and / so that
/// "1.250.000" is never read as a date.
int? parseDate(Object? v, [bool loose = true]) {
  if (v == null || v == '') return null;
  // A full ISO time with a zone ("…T17:30:00.000Z", as older CSV exports wrote) names one exact moment.
  if (v is String && RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$').hasMatch(v.trim())) {
    final t = DateTime.tryParse(v.trim());
    if (t != null) return t.millisecondsSinceEpoch;
  }
  final n = v is num ? v.toDouble() : (RegExp(r'^\d{5}(\.\d+)?$').hasMatch('$v'.trim()) ? double.parse('$v'.trim()) : double.nan);
  if (n > 20000 && n < 80000) {
    // A spreadsheet serial day.
    final d = DateTime.fromMillisecondsSinceEpoch(((n - 25569) * 86400000).round(), isUtc: true);
    return _ms(d.year, d.month, d.day, d.hour == 0 ? 12 : d.hour, d.minute);
  }
  final s = '$v';
  final sep = loose ? '[-/.]' : '[-/]';
  var m = RegExp('\\b(\\d{4})$sep(\\d{1,2})$sep(\\d{1,2})(?:[T ,]+(\\d{1,2})[:.](\\d{2}))?').firstMatch(s);
  if (m != null) return _ms(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4] ?? '12'), int.parse(m[5] ?? '0'));
  m = RegExp('\\b(\\d{1,2})$sep(\\d{1,2})$sep(\\d{4}|\\d{2})\\b(?:[ ,]+(\\d{1,2})[:.](\\d{2}))?').firstMatch(s);
  if (m != null && int.parse(m[2]!) <= 12 && int.parse(m[1]!) <= 31) {
    final y = m[3]!.length == 2 ? 2000 + int.parse(m[3]!) : int.parse(m[3]!);
    return _ms(y, int.parse(m[2]!), int.parse(m[1]!), int.parse(m[4] ?? '12'), int.parse(m[5] ?? '0'));
  }
  m = RegExp(r'\b(\d{1,2})\s+([A-Za-z]{3})[A-Za-z]*\.?\s+(\d{4})(?:[ ,]+(?:pukul\s+)?(\d{1,2})[:.](\d{2}))?').firstMatch(s);
  if (m != null && _mon[m[2]!.toLowerCase()] != null) return _ms(int.parse(m[3]!), _mon[m[2]!.toLowerCase()]!, int.parse(m[1]!), int.parse(m[4] ?? '12'), int.parse(m[5] ?? '0'));
  return null;
}

/// The rows of a CSV text, with the delimiter (, ; or tab) the first line uses most. Empty rows go.
List<List<Object?>> parseCsv(String input) {
  final text = input.startsWith('﻿') ? input.substring(1) : input;
  final first = text.split(RegExp(r'\r?\n')).first;
  final delim = ([',', ';', '\t']..sort((a, b) => first.split(b).length.compareTo(first.split(a).length))).first;
  final rows = <List<Object?>>[];
  var row = <Object?>[];
  final cur = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (q) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        cur.write(c);
      }
    } else if (c == '"') {
      q = true;
    } else if (c == delim) {
      row.add(cur.toString());
      cur.clear();
    } else if (c == '\n') {
      row.add(cur.toString());
      rows.add(row);
      row = [];
      cur.clear();
    } else if (c != '\r') {
      cur.write(c);
    }
  }
  if (cur.isNotEmpty || row.isNotEmpty) {
    row.add(cur.toString());
    rows.add(row);
  }
  return rows.where((r) => r.any((x) => '$x'.trim().isNotEmpty)).toList();
}

/// The first worksheet of an .xlsx file as rows of cells: values only, no formulas or styles.
List<List<Object?>> readXlsx(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  // Not a zip at all (unzipSync throws on the web): the file cannot be read.
  if (zip.isEmpty) throw const FormatException('not an xlsx file');
  XmlDocument? xml(String name) {
    final f = zip.findFile(name);
    return f == null ? null : XmlDocument.parse(utf8.decode(f.content));
  }

  final shared = [for (final si in xml('xl/sharedStrings.xml')?.findAllElements('si') ?? const <XmlElement>[]) si.findAllElements('t').map((t) => t.innerText).join()];
  final sheets = zip.files.map((f) => f.name).where((n) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(n)).toList()
    ..sort((a, b) => a.length != b.length ? a.length.compareTo(b.length) : a.compareTo(b));
  final doc = sheets.isEmpty ? null : xml(sheets.first);
  if (doc == null) return [];
  final rows = <List<Object?>>[];
  for (final r in doc.findAllElements('row')) {
    final out = <Object?>[];
    for (final c in r.findElements('c')) {
      var col = 0;
      for (final ch in (c.getAttribute('r') ?? '').replaceAll(RegExp(r'\d+'), '').codeUnits) {
        col = col * 26 + (ch - 64);
      }
      final t = c.getAttribute('t');
      final v = c.findElements('v').firstOrNull?.innerText;
      final Object? val = t == 's'
          ? shared[int.parse(v!)]
          : t == 'inlineStr'
          ? c.findAllElements('t').firstOrNull?.innerText
          : t == 'str'
          ? v
          : v == null
          ? ''
          : num.parse(v);
      final at = (col == 0 ? out.length + 1 : col) - 1;
      while (out.length <= at) {
        out.add('');
      }
      out[at] = val ?? '';
    }
    rows.add(out);
  }
  return rows.where((r) => r.any((x) => '$x'.trim().isNotEmpty)).toList();
}

final _head = {
  'date': RegExp(r'^(date|tanggal|tgl|waktu|time)', caseSensitive: false),
  'amount': RegExp(r'^(amount|jumlah|nominal|nilai|total)', caseSensitive: false),
  'debit': RegExp(r'(debit|debet|keluar|pengeluaran|withdraw)', caseSensitive: false),
  'credit': RegExp(r'(kredit|credit|masuk|pemasukan|deposit)', caseSensitive: false),
  'note': RegExp(r'(note|catatan|keterangan|deskripsi|description|uraian|memo|berita|remark)', caseSensitive: false),
  'type': RegExp(r'^(type|tipe|jenis)', caseSensitive: false),
  'category': RegExp(r'(categor|kategori)', caseSensitive: false),
  'account': RegExp(r'^(account|akun|dompet|rekening)', caseSensitive: false),
  'tags': RegExp(r'^tag', caseSensitive: false),
  'to': RegExp(r'^(to.?account|transfer.?to|ke.?akun|akun.?tujuan|tujuan)', caseSensitive: false),
};

/// The columns a header row names, or null when it names no date and no amount.
Map<String, int>? _headCols(List<Object?> row) {
  final head = row.map((x) => '$x'.trim()).toList();
  final col = <String, int>{};
  for (final MapEntry(:key, :value) in _head.entries) {
    for (var j = 0; j < head.length; j++) {
      if (value.hasMatch(head[j]) && !col.values.contains(j)) {
        col[key] = j;
        break;
      }
    }
  }
  return col['date'] != null && (col['amount'] != null || col['debit'] != null || col['credit'] != null) ? col : null;
}

Rec? _byName(Map<String, Rec> records, String kind, Object? text) {
  final low = '${text ?? ''}'.trim().toLowerCase();
  if (low.isEmpty) return null;
  for (final r in live(records, kind)) {
    final names = r['names'] is Map ? r['names'] as Map : const {};
    if ([r['name'], names['id'], names['en']].any((n) => n is String && n.toLowerCase() == low)) return r;
  }
  return null;
}

Rec _candidate(Map<String, Rec> records, Map<String, Object?> settings, {required int time, required String type, required double amount, Object? note, Object? catName, Object? accName, List<String> tags = const []}) {
  final noteText = '${note ?? ''}';
  final named = catName == null ? null : _byName(records, 'category', catName);
  final known = (named != null && named['type'] == type ? named : null) ?? matchRule(noteText, records, type) ?? catByName(noteText, records, type);
  final cat = known ?? fallbackCat(records, type);
  final acc = _byName(records, 'account', accName) ?? records[settings['lastAccountId']] ?? live(records, 'account').firstOrNull;
  final trimmed = noteText.trim();
  return {
    'time': time,
    'type': type,
    'amount': (amount.abs() * 100).roundToDouble() / 100,
    'note': trimmed.length > 120 ? trimmed.substring(0, 120) : trimmed,
    'categoryId': cat?['id'],
    'accountId': acc?['id'],
    'tags': tags,
    'guessed': known == null,
  };
}

Object? _at(List<Object?> r, int? i) => i == null || i < 0 || i >= r.length ? null : r[i];

/// Turns spreadsheet rows into bill candidates. Understands this app's own CSV export, Money+ bill
/// exports and the usual bank layouts (date + description + amount, or date + description + debit + credit).
({List<Rec> list, int skipped}) rowsToCandidates(List<List<Object?>> rows, Map<String, Rec> records, Map<String, Object?> settings) {
  if (rows.isEmpty) return (list: const [], skipped: 0);
  // The header may sit below a summary block (Money+ exports start with "Export summary").
  final at = rows.take(20).toList().indexWhere((r) => _headCols(r) != null);
  final col = at >= 0 ? _headCols(rows[at])! : <String, int>{};
  var body = rows.sublist(at + 1);
  if (at < 0) {
    // No usable header: guess from the first row.
    body = rows;
    final r = rows.first;
    // A written date wins over a bare number, which may be an amount that only looks like a spreadsheet day.
    final written = r.indexWhere((x) => x is String && !RegExp(r'^\s*[\d.,]+\s*$').hasMatch(x) && parseDate(x) != null);
    col['date'] = written >= 0 ? written : r.indexWhere((x) => parseDate(x) != null);
    var amount = -1;
    for (var i = 0; i < r.length; i++) {
      if (i != col['date'] && !parseNumber(r[i]).isNaN && '${r[i]}'.trim().isNotEmpty) {
        amount = i;
        break;
      }
    }
    col['amount'] = amount;
    var best = -1;
    for (var i = 0; i < r.length; i++) {
      if (i != col['date'] && i != col['amount'] && '${r[i]}'.length > '${best >= 0 ? r[best] : ''}'.length) best = i;
    }
    col['note'] = best;
    if (col['date']! < 0 || col['amount']! < 0) return (list: const [], skipped: rows.length);
  }
  final anyNeg = col['amount'] != null && body.any((r) => parseNumber(_at(r, col['amount'])) < 0);
  final list = <Rec>[];
  var skipped = 0;
  for (final r in body) {
    final time = parseDate(_at(r, col['date']));
    final kind = '${_at(r, col['type']) ?? ''}'.toLowerCase();
    double n;
    if (col['amount'] != null) {
      n = parseNumber(_at(r, col['amount']));
    } else {
      final dv = parseNumber(_at(r, col['debit'])), cv = parseNumber(_at(r, col['credit']));
      final d = dv.isNaN ? 0.0 : dv, c = cv.isNaN ? 0.0 : cv;
      n = c > 0 ? c : -d.abs();
    }
    if (time == null || n == 0 || n.isNaN) {
      skipped++;
      continue;
    }
    if (RegExp(r'transfer|pindah').hasMatch(kind)) {
      // Kept only when both accounts are known and differ.
      final from = _byName(records, 'account', _at(r, col['account'])), to = _byName(records, 'account', _at(r, col['to']));
      if (from == null || to == null || from['id'] == to['id']) {
        skipped++;
        continue;
      }
      final note = '${_at(r, col['note']) ?? ''}'.trim();
      list.add({
        'time': time,
        'type': 'transfer',
        'amount': (n.abs() * 100).roundToDouble() / 100,
        'note': note.length > 120 ? note.substring(0, 120) : note,
        'categoryId': null,
        'accountId': from['id'],
        'toAccountId': to['id'],
        'tags': <String>[],
        'guessed': false,
      });
      continue;
    }
    final String type;
    if (RegExp(r'income|masuk|pemasukan|kredit|credit').hasMatch(kind)) {
      type = 'income';
    } else if (RegExp(r'expense|keluar|pengeluaran|debit').hasMatch(kind)) {
      type = 'expense';
    } else if (col['amount'] == null) {
      type = n > 0 ? 'income' : 'expense';
    } else {
      type = n < 0 ? 'expense' : (anyNeg ? 'income' : 'expense');
    }
    list.add(
      _candidate(
        records,
        settings,
        time: time,
        type: type,
        amount: n,
        note: _at(r, col['note']) ?? '',
        catName: _at(r, col['category']),
        accName: _at(r, col['account']),
        tags: '${_at(r, col['tags']) ?? ''}'.split(RegExp(r'[,;#\s]+')).where((x) => x.isNotEmpty).toList(),
      ),
    );
  }
  return (list: list, skipped: skipped);
}

/// Pasted bank or e-wallet notifications or e-mail text: one candidate per paragraph (or line, when
/// there are no blank lines) that names an amount.
({List<Rec> list, int skipped}) parseNotifText(String text, Map<String, Rec> records, Map<String, Object?> settings, int now) {
  final blocks = RegExp(r'\n\s*\n').hasMatch(text) ? text.split(RegExp(r'\n\s*\n')) : text.split('\n');
  final list = <Rec>[];
  var skipped = 0;
  for (final raw in blocks) {
    final block = raw.trim();
    if (block.isEmpty) continue;
    final m = RegExp(r'(?:rp\.?|idr)\s*([\d.,]*\d)', caseSensitive: false).firstMatch(block);
    final amount = m == null ? double.nan : parseNumber(m[1]);
    if (!(amount > 0)) {
      skipped++;
      continue;
    }
    final type = RegExp(r'(masuk|diterima|menerima|received|credited|dana masuk|transfer dari|top ?up ke saldo)', caseSensitive: false).hasMatch(block) ? 'income' : 'expense';
    final who = RegExp(r'\b(?:di|ke|kepada|dari|at|to|from|merchant:?)\s+([A-Z0-9][^\n,.;]{2,40})').firstMatch(block);
    // The merchant or person, without the trailing date ("... pada 14/11/2026 berhasil").
    var note = who != null
        ? who[1]!.replaceAll(RegExp(r'\s+(pada|on|tanggal|tgl)\b.*$', caseSensitive: false), '').replaceAll(RegExp(r'\s+\d{1,2}[-/]\d{1,2}[-/]\d{2,4}.*$'), '')
        : block.replaceAll(RegExp(r'\s+'), ' ');
    note = note.trim();
    if (note.length > 60) note = note.substring(0, 60);
    list.add(_candidate(records, settings, time: parseDate(block, false) ?? now, type: type, amount: amount, note: note));
  }
  return (list: list, skipped: skipped);
}

/// Day, type and amount: two bills with the same key may be one transaction entered twice.
String looseKey(Rec b) => '${dayKeyOf((b['time'] as num?) ?? 0)}|${b['type']}|${(((b['amount'] as num?) ?? 0) * 100).round()}';

/// Groups of saved bills that look like the same transaction entered twice, oldest first in each.
List<List<Rec>> findDuplicates(Iterable<Rec> bills) {
  final m = <String, List<Rec>>{};
  for (final b in bills) {
    final k = '${looseKey(b)}|${b['accountId']}|${'${b['note'] ?? ''}'.trim().toLowerCase()}';
    (m[k] ??= []).add(b);
  }
  num at(Rec b) => (b['createdAt'] as num?) ?? (b['time'] as num?) ?? 0;
  return [
    for (final g in m.values)
      if (g.length > 1) g..sort((a, b) => at(a).compareTo(at(b))),
  ];
}
