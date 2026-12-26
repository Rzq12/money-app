import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/logic.dart';
import '../data/notif_reader.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../sync/session.dart';
import '../sync/sync.dart';
import '../ui/confirm.dart';
import '../ui/icon_picker.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/segmented.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../widgets/account_stack.dart' show hexColor;
import '../widgets/sync_badge.dart';
import 'wallet_page.dart';

/// The settings page of src/Settings.jsx with its three tabs: Umum (account and sync, ledgers,
/// categories, members, theme, dark mode, language, erase), Dompet (the accounts) and Mata uang (the
/// main currency and the manual rates). The AI and install sections come with Phase 4 / do not apply.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store, required this.engine, required this.auth, this.initialTab = 'umum'});
  final RecordStore store;
  final SyncEngine engine;
  final Auth auth;
  final String initialTab;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = '${widget.store.settings['lang'] ?? 'id'}';
      final canPop = Navigator.of(context).canPop();
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                child: Row(
                  children: [
                    if (canPop)
                      IconButton(
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: AppIcon('chevL', size: 22, color: k.text),
                      )
                    else
                      const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          tr(lang, 'settings'),
                          style: TextStyle(fontSize: 24, height: 32 / 24, letterSpacing: -0.96, fontWeight: FontWeight.w600, color: k.text),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Segmented<String>(
                    label: tr(lang, 'settings'),
                    value: _tab,
                    options: [SegmentOption('umum', tr(lang, 'general')), SegmentOption('dompet', tr(lang, 'wallet')), SegmentOption('mata-uang', tr(lang, 'rates'))],
                    onChanged: (v) => setState(() => _tab = v),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: motionOf(context, KaskuTokens.dur2),
                child: KeyedSubtree(
                  key: ValueKey(_tab),
                  child: switch (_tab) {
                    'dompet' => WalletPage(store: widget.store, onRates: () => setState(() => _tab = 'mata-uang')),
                    'mata-uang' => _Rates(store: widget.store),
                    _ => _General(store: widget.store, engine: widget.engine, auth: widget.auth),
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

// ---------- Umum ----------

class _General extends StatelessWidget {
  const _General({required this.store, required this.engine, required this.auth});
  final RecordStore store;
  final SyncEngine engine;
  final Auth auth;

  Future<void> _reset(BuildContext context, String lang) async {
    final pending = engine.status.pending;
    final q = auth.session == null
        ? tr(lang, 'resetQ')
        : pending > 0
        ? tr(lang, 'resetQSyncPending').replaceAll('{n}', '$pending')
        : tr(lang, 'resetQSync');
    if (await confirmAsk(context, q, lang: lang, okLabel: tr(lang, 'reset'), danger: true)) await engine.resetLocal();
  }

  @override
  Widget build(BuildContext context) {
    final records = store.records;
    final settings = store.settings;
    final lang = '${settings['lang'] ?? 'id'}';
    void list(String kind, String title) => showNamedList(context, store, kind: kind, title: title);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListCard(
          children: [
            NavRow(
              key: const Key('rowAccount'),
              icon: 'cloud',
              label: tr(lang, 'account'),
              value: SyncBadge(engine: engine, lang: lang),
              onTap: () => showSyncSheet(context, store: store, engine: engine, auth: auth),
            ),
          ],
        ),
        SecTitle(tr(lang, 'ledger')),
        ListCard(
          children: [
            NavRow(key: const Key('rowBooks'), icon: 'ledger', label: tr(lang, 'myLedgers'), value: Text(nameOf(records[settings['bookId']], lang)), onTap: () => list('book', tr(lang, 'myLedgers'))),
            NavRow(key: const Key('rowCategories'), icon: 'tag', label: tr(lang, 'categories'), onTap: () => list('category', tr(lang, 'categories'))),
            NavRow(key: const Key('rowMembers'), icon: 'users', label: tr(lang, 'members'), onTap: () => list('member', tr(lang, 'members'))),
          ],
        ),
        SecTitle(tr(lang, 'display')),
        ListCard(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NavRow(icon: 'drop', label: tr(lang, 'theme')),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 16, 12),
                  child: Semantics(
                    label: tr(lang, 'theme'),
                    container: true,
                    child: ColorSwatches(colors: accents, value: settings['theme'] as String?, onChanged: (c) => store.setSettings({'theme': c})),
                  ),
                ),
              ],
            ),
            NavRow(
              icon: 'moon',
              label: tr(lang, 'darkMode'),
              onTap: () => store.setSettings({'dark': settings['dark'] != true}),
              trailing: KaskuSwitch(key: const Key('darkSwitch'), value: settings['dark'] == true, onChanged: (v) => store.setSettings({'dark': v})),
            ),
            NavRow(
              key: const Key('rowLanguage'),
              icon: 'globe',
              label: tr(lang, 'language'),
              value: Text(lang == 'en' ? 'English' : 'Bahasa Indonesia'),
              onTap: () async {
                final v = await pickOption<String>(context, title: tr(lang, 'language'), options: const [('id', 'Bahasa Indonesia'), ('en', 'English')], current: lang, lang: lang);
                if (v != null) store.setSettings({'lang': v});
              },
            ),
          ],
        ),
        SecTitle(tr(lang, 'aiTitle')),
        _AiSection(lang: lang),
        const SizedBox(height: 24),
        ListCard(
          children: [NavRow(key: const Key('rowReset'), icon: 'trash', label: tr(lang, 'reset'), danger: true, onTap: () => _reset(context, lang))],
        ),
      ],
    );
  }
}

/// The account and sync sheet (SyncSheet in src/More.jsx): the email, the sync state and last sync,
/// Sinkron sekarang, and Keluar (asking first when changes are not sent yet).
Future<void> showSyncSheet(BuildContext context, {required RecordStore store, required SyncEngine engine, required Auth auth}) {
  final lang = '${store.settings['lang'] ?? 'id'}';
  return showKaskuSheet<void>(
    context,
    title: tr(lang, 'account'),
    full: true,
    lang: lang,
    child: ListenableBuilder(
      listenable: engine,
      builder: (context, _) {
        final k = KaskuTokens.of(context);
        final s = engine.status;
        Widget kv(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(color: k.body)),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontWeight: FontWeight.w600, color: k.text),
                  textAlign: TextAlign.right,
                  child: value,
                ),
              ),
            ],
          ),
        );
        final last = s.lastSync == null ? tr(lang, 'never') : DateFormat.yMMMd(lang).add_Hm().format(s.lastSync!);
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: k.surface,
                  borderRadius: BorderRadius.circular(KaskuTokens.rLg),
                  border: Border.all(color: k.ring),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    kv(tr(lang, 'email'), Text(auth.session?.email ?? '—', key: const Key('syncEmail'))),
                    kv(tr(lang, 'sync'), SyncBadge(engine: engine, lang: lang)),
                    kv(tr(lang, 'lastSync'), Text(last)),
                    if (s.phase == SyncPhase.error && s.error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          s.error,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: k.expText),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          key: const Key('syncNow'),
                          style: FilledButton.styleFrom(
                            backgroundColor: k.primary,
                            foregroundColor: k.onPrimary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                          ),
                          onPressed: s.phase == SyncPhase.syncing ? null : engine.syncNow,
                          child: Text(tr(lang, 'syncNow')),
                        ),
                        OutlinedButton(
                          key: const Key('signOut'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: k.text,
                            side: BorderSide(color: k.ring),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                          ),
                          onPressed: () async {
                            final nav = Navigator.of(context);
                            final n = engine.status.pending;
                            if (n > 0 && !await confirmAsk(context, tr(lang, 'signOutUnsent').replaceAll('{n}', '$n'), lang: lang, okLabel: tr(lang, 'signOut'), danger: true)) return;
                            // Back to the first screen; it turns into the sign-in screen once signed out.
                            nav.popUntil((r) => r.isFirst);
                            await engine.signOut();
                            await NotifReader.instance.clear();
                          },
                          child: Text(tr(lang, 'signOut')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(tr(lang, 'syncIntro'), style: TextStyle(fontSize: 13, color: k.muted)),
            ],
          ),
        );
      },
    ),
  );
}

/// Ledgers, categories or members in a sheet (NamedListSheet in src/More.jsx): each opens its
/// editor; the plus adds one. Categories have an expense / income switch.
Future<void> showNamedList(BuildContext context, RecordStore store, {required String kind, required String title}) {
  final lang = '${store.settings['lang'] ?? 'id'}';
  final list = GlobalKey<_NamedListState>();
  return showKaskuSheet<void>(
    context,
    title: title,
    full: true,
    lang: lang,
    actions: [
      Builder(
        builder: (context) => IconButton(
          key: const Key('addNamed'),
          tooltip: tr(lang, 'add'),
          icon: AppIcon('plus', size: 18, color: KaskuTokens.of(context).text),
          onPressed: () => list.currentState?._edit(null),
        ),
      ),
    ],
    child: _NamedList(key: list, store: store, kind: kind),
  );
}

class _NamedList extends StatefulWidget {
  const _NamedList({super.key, required this.store, required this.kind});
  final RecordStore store;
  final String kind;

  @override
  State<_NamedList> createState() => _NamedListState();
}

class _NamedListState extends State<_NamedList> {
  String _ctype = 'expense';

  List<Rec> _items() {
    final items = live(widget.store.records, widget.kind);
    return widget.kind == 'category' ? items.where((c) => c['type'] == _ctype).toList() : items;
  }

  void _edit(Rec? item) => showNamedEditor(context, widget.store, kind: widget.kind, item: item, ctype: _ctype, count: _items().length);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final settings = widget.store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final items = _items();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.kind == 'category')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Segmented<String>(
                  value: _ctype,
                  options: [SegmentOption('expense', tr(lang, 'expense')), SegmentOption('income', tr(lang, 'income'))],
                  onChanged: (v) => setState(() => _ctype = v),
                ),
              ),
            ),
          const SizedBox(height: 16),
          ListCard(
            children: [
              for (final x in items)
                InkWell(
                  key: Key('named-${x['id']}'),
                  onTap: () => _edit(x),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        CatIcon(x['icon'] as String?, color: hexColor(x['color'] as String?) ?? const Color(0xffff0080), size: 36),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(nameOf(x, lang), style: TextStyle(color: k.text)),
                        ),
                        if (widget.kind == 'book' && settings['bookId'] == x['id']) ...[AppIcon('check', size: 18, color: k.text), const SizedBox(width: 8)],
                        AppIcon('chevR', size: 16, color: k.muted),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

/// One ledger, category or member (NamedEditor in src/More.jsx): name, icon and colour; delete
/// while more than one is left; a ledger that is not the current one can be switched to.
Future<void> showNamedEditor(BuildContext context, RecordStore store, {required String kind, Rec? item, required String ctype, required int count}) {
  final lang = '${store.settings['lang'] ?? 'id'}';
  final editor = GlobalKey<_NamedEditorState>();
  final title = item != null
      ? tr(lang, 'edit')
      : kind == 'book'
      ? tr(lang, 'newLedger')
      : kind == 'member'
      ? tr(lang, 'newMember')
      : tr(lang, 'newCategory');
  return showKaskuSheet<void>(
    context,
    title: title,
    lang: lang,
    actions: [
      if (item != null && count > 1) deleteAction(lang, () => editor.currentState?._delete(), key: const Key('deleteNamed')),
      saveAction(lang, () => editor.currentState?._save(), key: const Key('saveNamed')),
    ],
    child: _NamedEditor(key: editor, store: store, kind: kind, item: item, ctype: ctype, count: count),
  );
}

class _NamedEditor extends StatefulWidget {
  const _NamedEditor({super.key, required this.store, required this.kind, this.item, required this.ctype, required this.count});
  final RecordStore store;
  final String kind, ctype;
  final Rec? item;
  final int count;

  @override
  State<_NamedEditor> createState() => _NamedEditorState();
}

class _NamedEditorState extends State<_NamedEditor> {
  late final TextEditingController _name;
  late String _icon, _color;

  String get _lang => '${widget.store.settings['lang'] ?? 'id'}';

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item == null ? '' : nameOf(item, _lang));
    _icon =
        '${item?['icon'] ?? (widget.kind == 'book'
                ? 'notebook'
                : widget.kind == 'member'
                ? 'person'
                : 'cart')}';
    _color = '${item?['color'] ?? '#ff0080'}';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    final item = widget.item;
    final rec = widget.store.put({
      'id': item?['id'] ?? newId(),
      'kind': widget.kind,
      'name': _name.text.trim(),
      'icon': _icon,
      'color': _color,
      'order': item?['order'] ?? DateTime.now().millisecondsSinceEpoch,
      if (widget.kind == 'category') 'type': item?['type'] ?? widget.ctype,
    });
    if (rec == null) return;
    if (widget.kind == 'book' && item == null) widget.store.setSettings({'bookId': rec['id']});
    Navigator.of(context).maybePop();
  }

  Future<void> _delete() async {
    final lang = _lang;
    final store = widget.store;
    final item = widget.item!;
    final nav = Navigator.of(context);
    if (widget.count <= 1) return;
    if (!await confirmAsk(context, '${tr(lang, 'delete')}?', lang: lang, okLabel: tr(lang, 'delete'), danger: true)) return;
    store.remove(item['id']! as String);
    if (widget.kind == 'book' && store.settings['bookId'] == item['id']) {
      store.setSettings({'bookId': live(store.records, 'book').where((b) => b['id'] != item['id']).firstOrNull?['id']});
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final lang = _lang;
    final store = widget.store;
    final item = widget.item;
    final label = widget.kind == 'book'
        ? tr(lang, 'ledgerName')
        : widget.kind == 'category'
        ? tr(lang, 'categoryName')
        : tr(lang, 'member');
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KaskuField(
            label: label,
            child: TextField(
              key: const Key('namedName'),
              controller: _name,
              autofocus: item == null,
              maxLength: 30,
              decoration: kaskuInput(context),
              style: TextStyle(color: k.text),
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'icon'),
            child: IconPicker(icon: _icon, color: _color, lang: lang, onIcon: (v) => setState(() => _icon = v), onColor: (v) => setState(() => _color = v)),
          ),
          if (widget.kind == 'book' && item != null && store.settings['bookId'] != item['id']) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('useBook'),
              style: FilledButton.styleFrom(
                backgroundColor: k.primary,
                foregroundColor: k.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
              ),
              onPressed: () {
                store.setSettings({'bookId': item['id']});
                Navigator.of(context).maybePop();
              },
              icon: AppIcon('check', size: 16, color: k.onPrimary),
              label: Text(nameOf(item, lang)),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Mata uang ----------

class _Rates extends StatelessWidget {
  const _Rates({required this.store});
  final RecordStore store;

  /// Rates are "1 CODE = rate base". A new base keeps every rate meaningful by dividing through the
  /// new base's old rate; the old base becomes 1 / that rate. Without that rate they cannot be kept.
  Future<void> _changeBase(BuildContext context, String next) async {
    final records = store.records;
    final base = '${store.settings['currency'] ?? 'IDR'}';
    final lang = '${store.settings['lang'] ?? 'id'}';
    if (next == base) return;
    final r = records['rate-$next'];
    final rv = r == null || r['deleted'] == true ? 0 : ((r['rate'] as num?) ?? 0);
    final k = rv > 0 ? rv.toDouble() : null;
    if (!await confirmAsk(context, tr(lang, k != null ? 'baseChangeQ' : 'baseChangeNoRate').replaceAll('{code}', next), lang: lang, okLabel: tr(lang, 'yes'))) return;
    final recs = <Rec>[
      for (final x in live(records, 'rate').where((x) => x['code'] != next && x['code'] != base))
        {'id': x['id'], 'rate': k != null && ((x['rate'] as num?) ?? 0) > 0 ? (((x['rate'] as num) / k) * 1e6).round() / 1e6 : 0},
      {'id': 'rate-$base', 'kind': 'rate', 'code': base, 'rate': k != null ? ((1 / k) * 1e8).round() / 1e8 : 0, 'deleted': false},
      if (r != null) {'id': r['id'], 'deleted': true},
    ];
    if (store.putMany(recs)) store.setSettings({'currency': next});
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final records = store.records;
    final settings = store.settings;
    final lang = '${settings['lang'] ?? 'id'}';
    final base = '${settings['currency'] ?? 'IDR'}';
    final used = {...live(records, 'account').map((a) => a['currency'] as String?), ...live(records, 'rate').map((r) => r['code'] as String?)}.whereType<String>().where((c) => c != base).toList();
    final free = currencies.where((c) => c != base && !used.contains(c)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListCard(
          children: [
            NavRow(
              key: const Key('rowBase'),
              icon: 'coin',
              label: tr(lang, 'baseCurrency'),
              value: Text(base),
              onTap: () async {
                final c = await pickOption<String>(context, title: tr(lang, 'baseCurrency'), options: [for (final c in currencies) (c, c)], current: base, lang: lang);
                if (c != null && context.mounted) await _changeBase(context, c);
              },
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(tr(lang, 'ratesHint').replaceAll('{base}', base), style: TextStyle(fontSize: 13, color: k.muted)),
        ),
        SecTitle(tr(lang, 'ratesTitle')),
        if (used.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(tr(lang, 'ratesEmpty'), style: TextStyle(color: k.muted)),
          )
        else
          ListCard(
            children: [for (final c in used) _RateRow(key: ValueKey('rate-$c-${records['rate-$c']?['updatedAt'] ?? 0}'), store: store, code: c, base: base, lang: lang)],
          ),
        if (free.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('rateAdd'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: k.text,
                  backgroundColor: k.surface,
                  side: BorderSide(color: k.ring),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                ),
                onPressed: () async {
                  final c = await pickOption<String>(context, title: tr(lang, 'rateAdd'), options: [for (final c in free) (c, c)], lang: lang);
                  if (c != null) store.put({'id': 'rate-$c', 'kind': 'rate', 'code': c, 'rate': 0, 'deleted': false});
                },
                icon: AppIcon('plus', size: 16, color: k.text),
                label: Text(tr(lang, 'rateAdd')),
              ),
            ),
          ),
      ],
    );
  }
}

/// "1 USD = [rate] IDR": the rate is saved when the field loses focus or is submitted.
class _RateRow extends StatefulWidget {
  const _RateRow({super.key, required this.store, required this.code, required this.base, required this.lang});
  final RecordStore store;
  final String code, base, lang;

  @override
  State<_RateRow> createState() => _RateRowState();
}

class _RateRowState extends State<_RateRow> {
  late final TextEditingController _c;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    final r = widget.store.records['rate-${widget.code}'];
    final v = (r?['rate'] as num?) ?? 0;
    _c = TextEditingController(text: v > 0 ? '$v'.replaceFirst(RegExp(r'\.0$'), '') : '');
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  void _save() {
    final v = numOf(_c.text);
    final cur = (widget.store.records['rate-${widget.code}']?['rate'] as num?) ?? 0;
    if (v == cur && widget.store.records['rate-${widget.code}'] != null) return;
    widget.store.put({'id': 'rate-${widget.code}', 'kind': 'rate', 'code': widget.code, 'rate': v == v.truncateToDouble() ? v.toInt() : v, 'deleted': false});
  }

  @override
  void dispose() {
    _focus.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final missing = !hasRate(widget.store.records, widget.code, widget.base);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(color: k.text),
                children: [
                  TextSpan(text: '1 ${widget.code} ='),
                  if (missing)
                    TextSpan(
                      text: ' ${tr(widget.lang, 'rateMissing')}',
                      style: TextStyle(fontSize: 12, color: k.expText),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 120,
            child: Semantics(
              label: '1 ${widget.code} = ? ${widget.base}',
              child: TextField(
                key: Key('rateField-${widget.code}'),
                controller: _c,
                focusNode: _focus,
                textAlign: TextAlign.right,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _save(),
                decoration: kaskuInput(context, hint: '0'),
                style: TextStyle(color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(widget.base, style: TextStyle(color: k.muted)),
        ],
      ),
    );
  }
}

/// The AI switch, what is left of today's allowance, and what each feature sends (src/Settings.jsx).
class _AiSection extends StatelessWidget {
  const _AiSection({required this.lang});
  final String lang;

  @override
  Widget build(BuildContext context) {
    final ai = Ai.instance;
    if (ai == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) {
        final k = KaskuTokens.of(context);
        final hint = TextStyle(fontSize: 13, color: k.muted);
        return ListCard(
          children: [
            NavRow(
              icon: 'chat',
              label: tr(lang, 'aiUse'),
              trailing: KaskuSwitch(key: const Key('aiSwitch'), value: !ai.off, onChanged: (v) => ai.setOff(!v)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ai.configured == false) ...[Text(tr(lang, 'aiErr_not_configured'), style: TextStyle(fontSize: 13, color: k.expText)), const SizedBox(height: 8)],
                  if (ai.remaining != null && !ai.off) ...[Text(tr(lang, 'aiLeft').replaceAll('{n}', '${ai.remaining}'), key: const Key('aiLeft'), style: hint), const SizedBox(height: 8)],
                  Text(tr(lang, 'aiSendsIntro'), style: hint),
                  const SizedBox(height: 6),
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('•  ', style: hint),
                          Expanded(child: Text(tr(lang, 'aiSends_$i'), style: hint)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
