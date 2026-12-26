// Transactions from notifications (Android only, no web counterpart): the switch, the permissions it
// needs, the apps to read with their accounts, and the transactions waiting for an answer.
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/notif.dart';
import '../data/notif_reader.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart';
import '../widgets/account_stack.dart' show hexColor;
import 'bill_editor.dart';

class NotifScreen extends StatelessWidget {
  const NotifScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final reader = NotifReader.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, reader]),
      builder: (context, _) {
        final k = KaskuTokens.of(context);
        final lang = '${store.settings['lang'] ?? 'id'}';
        final waiting = reader.waiting;
        final small = TextStyle(fontSize: 13, height: 18 / 13, color: k.muted);
        return ToolPage(
          title: tr(lang, 'nrTitle'),
          sub: tr(lang, 'nrSub'),
          lang: lang,
          children: [
            ListCard(
              children: [
                NavRow(
                  icon: 'phone',
                  label: tr(lang, 'nrSwitch'),
                  onTap: () => reader.setEnabled(!reader.enabled),
                  trailing: KaskuSwitch(key: const Key('notifSwitch'), value: reader.enabled, onChanged: reader.setEnabled),
                ),
              ],
            ),
            if (reader.enabled && !reader.access)
              _Ask(
                title: tr(lang, 'nrAccess'),
                hint: '${tr(lang, 'nrAccessHint')}\n\n${tr(lang, 'nrBlocked')}',
                actions: [
                  KaskuButton(key: const Key('notifAccess'), label: tr(lang, 'nrAccessBtn'), onPressed: reader.openAccess),
                  KaskuButton(key: const Key('notifAppInfo'), label: tr(lang, 'nrAppInfo'), primary: false, onPressed: reader.openAppInfo),
                ],
              ),
            if (reader.enabled && !reader.canNotify)
              _Ask(
                title: tr(lang, 'nrAsk'),
                hint: tr(lang, 'nrAskHint'),
                actions: [KaskuButton(key: const Key('notifAsk'), label: tr(lang, 'nrAskBtn'), onPressed: reader.askNotify)],
              ),
            if (reader.enabled || waiting.isNotEmpty) ...[
              SecTitle(tr(lang, 'nrWaiting')),
              ListCard(
                children: [
                  if (waiting.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr(lang, 'nrEmpty'), style: small)),
                  for (final x in waiting) _Waiting(key: Key('wait-${x['id']}'), store: store, item: x, lang: lang),
                ],
              ),
            ],
            if (reader.enabled) ...[
              SecTitle(tr(lang, 'nrApps')),
              ListCard(
                children: [
                  if (reader.apps.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr(lang, 'nrAppsEmpty'), style: small)),
                  for (final a in reader.apps)
                    NavRow(
                      key: Key('notifApp-${a.pkg}'),
                      label: a.name,
                      value: Text(_accountName(store, a.accountId, lang)),
                      onTap: () => _linkApp(context, store, a, lang, linked: true),
                    ),
                  NavRow(key: const Key('notifAddApp'), icon: 'plus', label: tr(lang, 'nrAddApp'), onTap: () => _pickApp(context, store, lang)),
                ],
              ),
            ],
            Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: Text(tr(lang, 'nrPrivacy'), style: small)),
          ],
        );
      },
    );
  }
}

String _accountName(RecordStore store, String? id, String lang) {
  final a = store.records[id];
  return a == null || a['deleted'] == true ? '—' : nameOf(a, lang);
}

/// A permission that is missing: what it is for, and the way to Android's own page.
class _Ask extends StatelessWidget {
  const _Ask({required this.title, required this.hint, required this.actions});
  final String title, hint;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return ListCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: k.text)),
              const SizedBox(height: 4),
              Text(hint, style: TextStyle(fontSize: 13, height: 18 / 13, color: k.body)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ),
        ),
      ],
    );
  }
}

/// A transaction waiting for an answer, with the notification it was read from. A tap opens the
/// record form filled in, to correct it first.
class _Waiting extends StatelessWidget {
  const _Waiting({super.key, required this.store, required this.item, required this.lang});
  final RecordStore store;
  final Rec item;
  final String lang;

  Future<void> _edit(BuildContext context) async {
    await showBillEditor(context, store, draft: billOf(item, store.records, store.settings));
    if (store.records.containsKey(item['id'])) await NotifReader.instance.done(item);
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final income = item['type'] == 'income';
    final bill = billOf(item, store.records, store.settings);
    final cat = store.records[bill['categoryId']];
    final time = DateFormat('d MMM HH:mm', lang == 'id' ? 'id_ID' : 'en_US').format(DateTime.fromMillisecondsSinceEpoch(bill['time']! as int));
    final muted = TextStyle(fontSize: 12, height: 16 / 12, color: k.muted);
    return InkWell(
      onTap: () => _edit(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CatIcon(cat?['icon'] as String? ?? 'grid', color: hexColor(cat?['color'] as String?) ?? k.muted, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SplitLine(left: '${item['note']}', right: Text('${income ? '+' : '-'}${formatMoney(bill['amount']! as num, 'IDR', lang)}'), rightColor: income ? k.incText : k.expText),
                  const SizedBox(height: 4),
                  Text([if (cat != null) nameOf(cat, lang), _accountName(store, bill['accountId'] as String?, lang), time].join(' · '), style: muted),
                  const SizedBox(height: 4),
                  Text('${item['app']}: ${'${item['title']} ${item['text']}'.trim()}', maxLines: 3, overflow: TextOverflow.ellipsis, style: muted),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      KaskuButton(key: Key('skip-${item['id']}'), label: tr(lang, 'nrSkip'), primary: false, onPressed: () => NotifReader.instance.done(item)),
                      KaskuButton(key: Key('add-${item['id']}'), label: tr(lang, 'nrAdd'), onPressed: () => NotifReader.instance.add(item)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Picks the account for [app]; the amounts read are in rupiah, so only rupiah accounts are offered.
Future<void> _linkApp(BuildContext context, RecordStore store, NotifApp app, String lang, {bool linked = false}) async {
  final base = '${store.settings['currency'] ?? 'IDR'}';
  final accounts = live(store.records, 'account').where((a) => a['archived'] != true && (a['currency'] ?? base) == 'IDR').toList();
  if (accounts.isEmpty && !linked) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(lang, 'nrNoIdr'))));
    return;
  }
  final v = await pickOption<String>(
    context,
    title: '${app.name}: ${tr(lang, 'nrWhere')}',
    lang: lang,
    current: app.accountId,
    options: [for (final a in accounts) (a['id']! as String, nameOf(a, lang)), if (linked) ('', tr(lang, 'nrRemove'))],
  );
  if (v == null) return;
  if (v.isEmpty) return NotifReader.instance.unlink(app.pkg);
  await NotifReader.instance.link((pkg: app.pkg, name: app.name, accountId: v));
}

Future<void> _pickApp(BuildContext context, RecordStore store, String lang) async {
  final taken = {for (final a in NotifReader.instance.apps) a.pkg};
  final list = NotifReader.instance.installed().then((all) => all.where((a) => !taken.contains(a.pkg)).toList());
  final app = await showKaskuSheet<({String pkg, String name})>(
    context,
    title: tr(lang, 'nrAddApp'),
    full: true,
    scroll: false,
    lang: lang,
    child: _AppList(apps: list, lang: lang),
  );
  if (app != null && context.mounted) await _linkApp(context, store, (pkg: app.pkg, name: app.name, accountId: null), lang);
}

/// The installed apps with a search field.
class _AppList extends StatefulWidget {
  const _AppList({required this.apps, required this.lang});
  final Future<List<({String pkg, String name})>> apps;
  final String lang;

  @override
  State<_AppList> createState() => _AppListState();
}

class _AppListState extends State<_AppList> {
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.apps,
    builder: (context, snap) {
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final q = _find.text.trim().toLowerCase();
      final list = snap.data!.where((a) => a.name.toLowerCase().contains(q)).toList();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: KaskuInput(controller: _find, hint: tr(widget.lang, 'nrFind'), onChanged: (_) => setState(() {})),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) => NavRow(key: Key('app-${list[i].pkg}'), label: list[i].name, onTap: () => Navigator.of(context).pop(list[i])),
            ),
          ),
        ],
      );
    },
  );
}
