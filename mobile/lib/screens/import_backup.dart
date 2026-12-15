// Import from CSV / XLSX / pasted notification text, duplicate clean-up, and backup: a port of
// src/Import.jsx. Rows no rule or name explained ask AI for a category, in batches of 50; when AI is
// unavailable they keep the default category.
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/backup.dart';
import '../data/files.dart';
import '../data/import.dart';
import '../data/money.dart';
import '../data/photos.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../sync/sync.dart';
import '../ui/confirm.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart';
import '../widgets/bill_rows.dart' show KaskuCard;

String _lang(RecordStore s) => '${s.settings['lang'] ?? 'id'}';
String _book(RecordStore s) => '${s.settings['bookId'] ?? 'book-default'}';

String _billTitle(Rec b, Map<String, Rec> records, String lang) =>
    b['type'] == 'transfer' ? '${nameOf(records[b['accountId']], lang)} → ${nameOf(records[b['toAccountId']], lang)}' : nameOf(records[b['categoryId']], lang);

/// A line that says how the last read went: a check or an alert, and the message.
class _Status extends StatelessWidget {
  const _Status({required this.text, required this.error});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final color = error ? k.expText : k.incText;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: AppIcon(error ? 'alert' : 'check', size: 14, color: color),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text, key: const Key('impStatus'), style: TextStyle(fontSize: 14, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.store});
  final RecordStore store;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  List<Rec>? _cands; // bill fields plus key, on and dup
  ({String text, bool error})? _info;

  /// Each preview gets a run number; AI answers for an older preview (imported or cancelled) are dropped.
  int _run = 0;

  RecordStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<Rec> get _bills => live(_store.records, 'bill').where((b) => (b['bookId'] ?? 'book-default') == _book(_store)).toList();

  void _show(({List<Rec> list, int skipped}) found, String source) {
    final me = ++_run;
    final lang = _lang(_store);
    final seen = _bills.map(looseKey).toSet();
    final rows = <Rec>[];
    for (final c in found.list) {
      if ((c['categoryId'] == null && c['type'] != 'transfer') || c['accountId'] == null || !(((c['amount'] as num?) ?? 0) > 0)) continue;
      final k = looseKey(c);
      final dup = seen.contains(k);
      seen.add(k);
      rows.add({...c, 'key': rows.length, 'dup': dup, 'on': !dup});
    }
    setState(() {
      _cands = rows.isEmpty ? null : rows;
      _info = rows.isNotEmpty
          ? (text: tr(lang, 'impFound').replaceAll('{n}', '${rows.length}').replaceAll('{s}', '${found.skipped + found.list.length - rows.length}'), error: false)
          : (text: tr(lang, source == 'text' ? 'impNoText' : 'impNoRows'), error: true);
    });
    _categorize(rows.where((c) => c['guessed'] == true).toList(), me);
  }

  /// Asks AI for the categories of guessed rows, 50 at a time. Answers only change the category of
  /// rows still on screen, never the user's ticks; a failure keeps the default category.
  Future<void> _categorize(List<Rec> guessed, int me) async {
    final ai = Ai.instance;
    if (ai == null) return;
    for (var i = 0; i < guessed.length; i += 50) {
      final part = guessed.sublist(i, i + 50 > guessed.length ? guessed.length : i + 50);
      List? ids;
      try {
        final r = await ai.call('categorize', {
          'notes': [
            for (final c in part) {'note': c['note'], 'type': c['type']},
          ],
          'categories': ai.context()['categories'],
        });
        ids = r is Map ? r['ids'] as List? : null;
      } catch (_) {
        break;
      }
      if (!mounted || _run != me || ids == null) return;
      setState(() {
        for (final (j, c) in part.indexed) {
          final id = j < ids!.length ? ids[j] : null;
          if (id is String && _store.records[id] != null) {
            c['categoryId'] = id;
            c['ai'] = true;
          }
        }
      });
    }
  }

  Future<void> _pickFile() async {
    final lang = _lang(_store);
    final f = await FileIO.instance.pick(['csv', 'txt', 'xlsx', 'xls']);
    if (f == null || !mounted) return;
    final name = f.name.toLowerCase();
    if (name.endsWith('.xls')) return setState(() => _info = (text: tr(lang, 'impXls'), error: true));
    try {
      final rows = name.endsWith('.xlsx') ? readXlsx(f.bytes) : parseCsv(utf8.decode(f.bytes, allowMalformed: true));
      _show(rowsToCandidates(rows, _store.records, _store.settings), 'file');
    } catch (_) {
      setState(() {
        _cands = null;
        _info = (text: tr(lang, 'impBadFile'), error: true);
      });
    }
  }

  void _import() {
    final lang = _lang(_store);
    final now = DateTime.now().millisecondsSinceEpoch;
    final picked = _cands!.where((c) => c['on'] == true).toList();
    _run++;
    final ok = _store.putMany([
      for (final c in picked)
        {
          for (final MapEntry(:key, :value) in c.entries)
            if (!const {'on', 'dup', 'guessed', 'ai', 'key'}.contains(key)) key: value,
          'id': newId(),
          'kind': 'bill',
          'bookId': _book(_store),
          'memberId': 'mem-me',
          'toAccountId': c['toAccountId'],
          'createdAt': now,
        },
    ]);
    if (!ok) return;
    _text.clear();
    setState(() {
      _cands = null;
      _info = (text: tr(lang, 'impDone').replaceAll('{n}', '${picked.length}'), error: false);
    });
  }

  Future<void> _clean(List<Rec> group) async {
    final lang = _lang(_store);
    final extra = group.sublist(1);
    if (!await confirmAsk(context, tr(lang, 'dupAsk').replaceAll('{n}', '${extra.length}'), lang: lang, okLabel: tr(lang, 'delete'), danger: true)) return;
    _store.putMany([
      for (final b in extra) {'id': b['id'], 'deleted': true},
    ]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang(_store);
      final records = _store.records;
      final base = '${_store.settings['currency'] ?? 'IDR'}';
      final groups = findDuplicates(_bills);
      final cands = _cands;
      final picked = cands?.where((c) => c['on'] == true).length ?? 0;
      String money(Rec b) => formatMoney((b['amount'] as num?) ?? 0, '${records[b['accountId']]?['currency'] ?? base}', lang);
      final sub = TextStyle(fontSize: 12, color: k.muted);
      return ToolPage(
        title: tr(lang, 'import'),
        sub: tr(lang, 'impSub'),
        lang: lang,
        children: [
          KaskuCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(lang, 'impFileHint'), style: TextStyle(fontSize: 13, color: k.body)),
                  const SizedBox(height: 12),
                  KaskuButton(key: const Key('impPick'), icon: 'upload', label: tr(lang, 'impPick'), onPressed: _pickFile),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          KaskuCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KaskuField(
                    label: tr(lang, 'impPaste'),
                    child: TextField(
                      key: const Key('impText'),
                      controller: _text,
                      minLines: 5,
                      maxLines: 8,
                      style: TextStyle(fontSize: 14, color: k.text),
                      decoration: kaskuInput(context, hint: tr(lang, 'impPastePh')),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KaskuButton(
                      key: const Key('impRead'),
                      label: tr(lang, 'impRead'),
                      primary: false,
                      onPressed: _text.text.trim().isEmpty ? null : () => _show(parseNotifText(_text.text, records, _store.settings, DateTime.now().millisecondsSinceEpoch), 'text'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_info != null) _Status(text: _info!.text, error: _info!.error),
          if (cands != null) ...[
            SecTitle(tr(lang, 'impPreview')),
            ListCard(
              children: [
                for (final c in cands)
                  InkWell(
                    key: Key('cand-${c['key']}'),
                    onTap: () => setState(() => c['on'] = c['on'] != true),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                      child: Row(
                        children: [
                          Checkbox(value: c['on'] == true, activeColor: k.primary, checkColor: k.onPrimary, onChanged: (v) => setState(() => c['on'] = v == true)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${c['note'] ?? ''}'.isNotEmpty ? '${c['note']}' : _billTitle(c, records, lang),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, color: k.text),
                                ),
                                Text(
                                  '${fmtDate(c['time'] as num, lang)} · ${c['type'] == 'transfer' ? _billTitle(c, records, lang) : '${nameOf(records[c['categoryId']], lang)} · ${nameOf(records[c['accountId']], lang)}'}${c['dup'] == true ? ' · ${tr(lang, 'impDup')}' : ''}${c['ai'] == true ? ' · ${tr(lang, 'impAiCat')}' : ''}',
                                  key: Key('candSub-${c['key']}'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: sub,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${c['type'] == 'expense' ? '-' : c['type'] == 'income' ? '+' : ''}${money(c)}',
                                style: TextStyle(fontSize: 14, color: c['type'] == 'income' ? k.incText : k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  KaskuButton(key: const Key('impDo'), label: tr(lang, 'impDo').replaceAll('{n}', '$picked'), onPressed: picked > 0 ? _import : null),
                  KaskuButton(
                    key: const Key('impCancel'),
                    label: tr(lang, 'cancel'),
                    primary: false,
                    onPressed: () => setState(() {
                      _run++;
                      _cands = null;
                      _info = null;
                    }),
                  ),
                ],
              ),
            ),
          ],
          SecTitle(tr(lang, 'dupTitle')),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr(lang, 'dupNone'), textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: k.body)),
            )
          else
            ListCard(
              children: [
                for (final g in groups)
                  Padding(
                    key: Key('dup-${g.first['id']}'),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${'${g.first['note'] ?? ''}'.isNotEmpty ? g.first['note'] : _billTitle(g.first, records, lang)} × ${g.length}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, color: k.text),
                              ),
                              Text('${fmtDate(g.first['time'] as num, lang)} · ${nameOf(records[g.first['accountId']], lang)} · ${money(g.first)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        KaskuButton(key: Key('dupClean-${g.first['id']}'), label: tr(lang, 'dupClean').replaceAll('{n}', '${g.length - 1}'), primary: false, small: true, onPressed: () => _clean(g)),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key, required this.store, required this.engine});
  final RecordStore store;
  final SyncEngine engine;

  String get _stamp => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  Future<void> _export() async {
    final json = await backupJson(store, PhotoStore.instance, DateTime.now().millisecondsSinceEpoch);
    await FileIO.instance.share('kasku-backup-$_stamp.json', Uint8List.fromList(utf8.encode(json)), 'application/json');
  }

  Future<void> _restore(BuildContext context) async {
    final lang = _lang(store);
    final f = await FileIO.instance.pick(['json']);
    if (f == null || !context.mounted) return;
    if (!await confirmAsk(context, tr(lang, 'restoreQ'), lang: lang)) return;
    if (!context.mounted) return;
    try {
      await restoreBackup(store, PhotoStore.instance, utf8.decode(f.bytes), DateTime.now().millisecondsSinceEpoch);
      if (context.mounted) await notify(context, tr(lang, 'restoreDone'), lang: lang);
      engine.syncNow();
    } catch (_) {
      if (context.mounted) await notify(context, tr(lang, 'badBackup'), lang: lang);
    }
  }

  Future<void> _csv() => FileIO.instance.share('kasku-$_stamp.csv', Uint8List.fromList(utf8.encode(exportCsv(store.records, _lang(store)))), 'text/csv');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang(store);
      Widget row(String key, String icon, String label, String hint, VoidCallback onTap) => InkWell(
        key: Key(key),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(width: 20, child: AppIcon(icon, size: 18, color: k.body)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 14, color: k.text)),
                    Text(hint, style: TextStyle(fontSize: 12, color: k.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      return ToolPage(
        title: tr(lang, 'backup'),
        sub: tr(lang, 'backupSub'),
        lang: lang,
        children: [
          ListCard(
            children: [
              row('exportBackup', 'download', tr(lang, 'exportBackup'), tr(lang, 'exportBackupHint'), _export),
              row('importBackup', 'upload', tr(lang, 'importBackup'), tr(lang, 'importBackupHint'), () => _restore(context)),
              row('exportCsv', 'file', tr(lang, 'exportCsv'), tr(lang, 'exportCsvHint'), _csv),
            ],
          ),
        ],
      );
    },
  );
}
