// Backup files, a port of backupBlob / restoreBackup in src/sync.js and exportCsv in src/Import.jsx.
// The JSON is the same version 3 file the web writes, so a backup made on one opens on the other.
import 'dart:convert';

import '../sync/kinds.dart' show sameContent;
import 'photos.dart';
import 'store.dart';

/// The settings a backup carries.
const backupSettings = ['lang', 'currency', 'theme', 'dark', 'bookId', 'lastAccountId'];

/// Records, settings and receipt photos (photos live only on this device, so the backup is their copy).
Future<String> backupJson(RecordStore store, PhotoStore photos, int now) async {
  final pics = <String, String>{};
  for (final r in store.records.values) {
    if (r['kind'] != 'bill' || r['hasPhoto'] != true || r['deleted'] == true) continue;
    try {
      final url = await photos.get(r['id'] as String);
      if (url != null) pics[r['id'] as String] = url;
    } catch (_) {
      // A photo that cannot be read is left out.
    }
  }
  return const JsonEncoder.withIndent(' ').convert({
    'app': 'kasku-plus',
    'version': 3,
    'exportedAt': now,
    'settings': {for (final k in backupSettings) k: store.settings[k]},
    'records': store.records.values.toList(),
    'photos': pics,
  });
}

/// Restores a backup. Every record that differs from the backup takes the backup's copy, stamped
/// [now] so it also wins over later edits and deletes, here and on the other devices. Records made
/// after the backup stay. Throws a [FormatException] for a file that is not a Kasku+ backup.
Future<void> restoreBackup(RecordStore store, PhotoStore photos, String text, int now) async {
  final Object? data;
  try {
    data = jsonDecode(text);
  } on FormatException {
    rethrow;
  }
  if (data is! Map || data['app'] != 'kasku-plus' || data['records'] is! List) throw const FormatException('not a Kasku+ backup');
  final cur = store.records;
  bool same(Rec? a, Rec b) => a != null && sameContent(a, b) && sameContent(b, a);
  final changed = <Rec>[
    for (final r in data['records'] as List)
      if (r is Map && r['id'] is String && r['kind'] is String && !same(cur[r['id']], r.cast<String, Object?>())) {...r.cast<String, Object?>(), 'updatedAt': now},
  ];
  store.merge(changed, markDirty: true);
  final settings = data['settings'];
  if (settings is Map) {
    store.setSettings({
      for (final k in backupSettings)
        if (settings[k] != null) k: settings[k],
    });
  }
  final pics = data['photos'];
  if (pics is Map) {
    for (final MapEntry(:key, :value) in pics.entries) {
      if (key is String && value is String && value.startsWith('data:image/')) {
        try {
          await photos.put(key, value);
        } catch (_) {
          // A photo that cannot be written is skipped; the records are already back.
        }
      }
    }
  }
}

/// Local wall-clock time, as the user saw it when recording ("2026-11-18 00:30").
String localStamp(num ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
  String p(int n) => '$n'.padLeft(2, '0');
  return '${d.year}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
}

/// Every live bill as a CSV that spreadsheets open, oldest first, with a BOM so Excel reads UTF-8.
String exportCsv(Map<String, Rec> records, String lang) {
  final rows = <List<Object?>>[
    ['date', 'type', 'category', 'account', 'to_account', 'member', 'amount', 'note', 'tags'],
  ];
  final bills = live(records, 'bill')..sort((a, b) => ((a['time'] as num?) ?? 0).compareTo((b['time'] as num?) ?? 0));
  for (final b in bills) {
    rows.add([
      localStamp((b['time'] as num?) ?? 0),
      b['type'],
      b['type'] == 'transfer' ? '' : nameOf(records[b['categoryId']], lang),
      nameOf(records[b['accountId']], lang),
      b['toAccountId'] != null ? nameOf(records[b['toAccountId']], lang) : '',
      nameOf(records[b['memberId']], lang),
      b['amount'],
      b['note'] ?? '',
      ((b['tags'] as List?) ?? const []).join(' '),
    ]);
  }
  // Text starting with = + - @ would run as a formula in a spreadsheet; a leading ' keeps it text.
  String cell(Object? c) {
    final v = c is String && RegExp(r'^[=+\-@\t\r]').hasMatch(c) ? "'$c" : '${c ?? ''}';
    return '"${v.replaceAll('"', '""')}"';
  }

  return '﻿${rows.map((r) => r.map(cell).join(',')).join('\n')}';
}
