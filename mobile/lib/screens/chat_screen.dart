// The chat logger, a port of Chat in src/Tools.jsx: AI understands sentences ("kemarin bakso 25rb sama
// parkir 5rb") and questions ("berapa pengeluaran makan bulan ini?"); keyword rules take over when AI
// is unavailable. Transactions come back as proposals to save, edit or dismiss. The history stays on
// this device (the last 60 messages), as the web keeps it in localStorage.
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/logic.dart';
import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/rows.dart' show kaskuInput;
import '../ui/tokens.dart';
import '../ui/tool_page.dart';
import 'bill_editor.dart';

final _question = RegExp(r'\?\s*$|^(berapa|apa|kapan|mana|bagaimana|gimana|apakah|bandingkan|tampilkan|how|what|when|which|compare|show)\b', caseSensitive: false);

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.store, this.ask, this.focus = false});
  final RecordStore store;

  /// A message to send on arrival (a pill of the chat bubble).
  final String? ask;

  /// Opens the keyboard on arrival.
  final bool focus;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _input = FocusNode();
  final _scroll = ScrollController();
  late List<Map<String, Object?>> _msgs = [
    for (final m in (widget.store.settings['chat'] as List?) ?? const [])
      if (m is Map) _copy(m),
  ];
  bool _busy = false;

  RecordStore get _store => widget.store;
  String get _lang => '${_store.settings['lang'] ?? 'id'}';
  Ai? get _ai => Ai.instance;

  static Map<String, Object?> _copy(Map m) => {
    ...m.cast<String, Object?>(),
    if (m['proposals'] is List) 'proposals': [for (final p in m['proposals'] as List) (p as Map).cast<String, Object?>()],
  };

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ask = widget.ask?.trim();
      if (ask != null && ask.isNotEmpty) {
        _submit(ask.length > 400 ? ask.substring(0, 400) : ask);
      } else if (widget.focus) {
        _input.requestFocus();
      }
      _toEnd();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  /// Keeps the last 60 messages on this device.
  void _set(List<Map<String, Object?>> msgs) {
    if (!mounted) return;
    setState(() => _msgs = msgs);
    _store.setSettings({'chat': msgs.length > 60 ? msgs.sublist(msgs.length - 60) : msgs});
    _toEnd();
  }

  void _add(Map<String, Object?> m) => _set([..._msgs, m]);

  String? get _lastAcc {
    final records = _store.records;
    final last = _store.settings['lastAccountId'];
    final a = records[last];
    return a != null && a['deleted'] != true ? last as String : live(records, 'account').firstOrNull?['id'] as String?;
  }

  Map<String, Object?> _proposal(Map x) => {...x.cast<String, Object?>(), 'id': newId(), 'accountId': x['accountId'] ?? _lastAcc, 'check': x['accountId'] == null, 'state': 'open'};

  Rec _asBill(Map<String, Object?> p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final date = '${p['date'] ?? dayKeyOf(now)}';
    final note = '${p['note'] ?? ''}';
    return {
      'id': p['id'],
      'kind': 'bill',
      'type': p['type'],
      'amount': p['amount'],
      'note': note.length > 120 ? note.substring(0, 120) : note,
      'tags': p['tags'] ?? const [],
      'time': date == dayKeyOf(now) ? now : fromDateInput(date, 12),
      'bookId': _store.settings['bookId'] ?? 'book-default',
      'accountId': p['accountId'],
      'toAccountId': p['type'] == 'transfer' ? p['toAccountId'] : null,
      'categoryId': p['type'] == 'transfer' ? null : p['categoryId'],
      'memberId': 'mem-me',
      'createdAt': now,
    };
  }

  bool _valid(Map<String, Object?> p) {
    final r = _store.records;
    final acc = r[p['accountId']];
    if (!(((p['amount'] as num?) ?? 0) > 0) || acc == null || acc['deleted'] == true) return false;
    if (p['type'] == 'transfer') return r[p['toAccountId']] != null && p['toAccountId'] != p['accountId'];
    final c = r[p['categoryId']];
    return c != null && c['deleted'] != true;
  }

  void _setState(int mi, Iterable<Object?> ids, String state) => _set([
    for (final (i, m) in _msgs.indexed)
      if (i != mi)
        m
      else
        {
          ...m,
          'proposals': [
            for (final p in m['proposals']! as List<Map<String, Object?>>) ids.contains(p['id']) ? {...p, 'state': state} : p,
          ],
        },
  ]);

  void _save(int mi, List<Map<String, Object?>> list) {
    final ok = list.where(_valid).toList();
    if (ok.isNotEmpty) _store.putMany([for (final p in ok) _asBill(p)]);
    _setState(mi, ok.map((p) => p['id']), 'saved');
  }

  Future<void> _submit(String said) async {
    if (said.isEmpty || _busy) return;
    final lang = _lang;
    _text.clear();
    _add({'me': said});
    setState(() => _busy = true);
    final isQuestion = _question.hasMatch(said);
    try {
      final ai = _ai;
      if (ai == null) throw const AiError('not_configured');
      if (isQuestion) {
        final r = await ai.call('ask', {'text': said, 'lang': lang, 'today': dayKeyOf(DateTime.now().millisecondsSinceEpoch)}) as Map;
        _add(r['unsupported'] == true ? {'bot': tr(lang, 'chatCannot')} : {'bot': '${r['answer'] ?? ''}', 'ai': true});
      } else {
        final r = await ai.call('parse', {'text': said, ...ai.context()}) as Map;
        final txs = (r['transactions'] as List?) ?? const [];
        _add(
          txs.isNotEmpty
              ? {
                  'proposals': [for (final x in txs) _proposal(x as Map)],
                  'ai': true,
                }
              : {'bot': r['question'] ?? tr(lang, 'chatNoAmount'), 'ai': r['question'] != null},
        );
      }
    } catch (e) {
      final why = tr(lang, aiReasonKey(e));
      if (isQuestion) {
        _add({'bot': '${tr(lang, 'chatNeedsAi')} $why'});
      } else {
        final p = parseQuick(said, _store.records);
        _add(
          p != null && p.category != null
              ? {
                  'proposals': [
                    _proposal({
                      'type': p.type,
                      'amount': p.amount,
                      'categoryId': p.category!['id'],
                      'accountId': null,
                      'toAccountId': null,
                      'date': dayKeyOf(DateTime.now().millisecondsSinceEpoch),
                      'note': p.note,
                      'tags': <String>[],
                    }),
                  ],
                  'note': '${tr(lang, 'chatKeywords')} $why',
                }
              : {'bot': tr(lang, 'chatNoAmount'), 'note': why},
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  String _line(Map<String, Object?> p) {
    final r = _store.records;
    final lang = _lang;
    final cur = '${r[p['accountId']]?['currency'] ?? _store.settings['currency'] ?? 'IDR'}';
    final what = p['type'] == 'transfer' ? '${nameOf(r[p['accountId']], lang)} → ${nameOf(r[p['toAccountId']], lang)}' : '${nameOf(r[p['categoryId']], lang)} · ${nameOf(r[p['accountId']], lang)}';
    final day = fromDateInput('${p['date'] ?? dayKeyOf(DateTime.now().millisecondsSinceEpoch)}');
    final date = DateFormat.MMMd(lang == 'id' ? 'id_ID' : 'en_US').format(DateTime.fromMillisecondsSinceEpoch(day));
    return [tr(lang, '${p['type']}'), formatMoney((p['amount'] as num?) ?? 0, cur, lang), what, date].join(' · ');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_store, ?_ai]),
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang;
      final records = _store.records;
      Widget bubble({required Widget child, bool me = false, bool wide = false, Key? key}) => Align(
        key: key,
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 520 : 320),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: me ? k.primary : k.surface, borderRadius: BorderRadius.circular(KaskuTokens.rLg), boxShadow: me ? null : e2Of(k)),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 14, height: 20 / 14, color: me ? k.onPrimary : k.text),
              child: child,
            ),
          ),
        ),
      );
      Widget aiTag() => Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(999)),
        child: Text(tr(lang, 'aiLabel'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: k.body)),
      );
      Widget hint(String s, {Color? color}) => Text(s, style: TextStyle(fontSize: 12, color: color ?? k.muted));
      final items = <Widget>[bubble(child: Text(tr(lang, 'chatHello')))];
      for (final (mi, m) in _msgs.indexed) {
        if (m['me'] != null) {
          items.add(bubble(me: true, key: Key('msg-$mi'), child: Text('${m['me']}')));
          continue;
        }
        final props = m['proposals'] as List<Map<String, Object?>>?;
        if (props == null) {
          items.add(
            bubble(
              key: Key('msg-$mi'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (m['ai'] == true) aiTag(),
                  Text('${m['bot']}'),
                  if (m['note'] != null) ...[const SizedBox(height: 4), hint('${m['note']}')],
                ],
              ),
            ),
          );
          continue;
        }
        final open = props.where((p) => p['state'] == 'open' && records[p['id']] == null).toList();
        items.add(
          bubble(
            wide: true,
            key: Key('msg-$mi'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (m['ai'] == true) Align(alignment: Alignment.centerLeft, child: aiTag()),
                if (m['note'] != null) hint('${m['note']}'),
                for (final p in props)
                  () {
                    final saved = p['state'] == 'saved' || records[p['id']] != null;
                    final gone = saved && (records[p['id']] == null || records[p['id']]!['deleted'] == true);
                    final note = '${p['note'] ?? ''}';
                    return Padding(
                      key: Key('proposal-${p['id']}'),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${_line(p)}${note.isNotEmpty ? ' · $note' : ''}'),
                          if (p['check'] == true && !saved) hint(tr(lang, 'chatCheckWallet')),
                          if (!_valid(p) && p['state'] == 'open') hint(tr(lang, 'chatFix'), color: k.expText),
                          const SizedBox(height: 6),
                          if (p['state'] == 'dismissed')
                            hint(tr(lang, 'chatDismissed'))
                          else if (gone)
                            hint(tr(lang, 'chatUndone'))
                          else if (saved)
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                hint(tr(lang, 'chatSaved'), color: k.incText),
                                KaskuButton(key: Key('undo-${p['id']}'), label: tr(lang, 'chatUndo'), primary: false, small: true, onPressed: () => _store.remove(p['id']! as String)),
                              ],
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                KaskuButton(key: Key('save-${p['id']}'), label: tr(lang, 'save'), small: true, onPressed: _valid(p) ? () => _save(mi, [p]) : null),
                                KaskuButton(key: Key('edit-${p['id']}'), label: tr(lang, 'edit'), primary: false, small: true, onPressed: () => showBillEditor(context, _store, bill: _asBill(p))),
                                KaskuButton(key: Key('dismiss-${p['id']}'), label: tr(lang, 'chatDismiss'), primary: false, small: true, onPressed: () => _setState(mi, [p['id']], 'dismissed')),
                              ],
                            ),
                        ],
                      ),
                    );
                  }(),
                if (open.length > 1)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KaskuButton(key: Key('saveAll-$mi'), label: tr(lang, 'chatSaveAll').replaceAll('{n}', '${open.where(_valid).length}'), small: true, onPressed: () => _save(mi, open)),
                  ),
              ],
            ),
          ),
        );
      }
      if (_busy) {
        items.add(
          bubble(
            key: const Key('chatTyping'),
            child: Semantics(label: tr(lang, 'chatThinking'), child: const _Dots()),
          ),
        );
      }
      final empty = _text.text.trim().isEmpty;
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ToolHead(
                title: tr(lang, 'chat'),
                sub: tr(lang, (_ai?.off ?? false) ? 'chatSubOff' : 'chatSub'),
                lang: lang,
                action: _msgs.isEmpty ? null : KaskuButton(key: const Key('chatClear'), label: tr(lang, 'chatClear'), primary: false, small: true, onPressed: () => _set([])),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: items),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                decoration: BoxDecoration(
                  color: k.bg,
                  border: Border(top: BorderSide(color: k.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('chatInput'),
                        controller: _text,
                        focusNode: _input,
                        maxLength: 400,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (v) => _submit(v.trim()),
                        style: TextStyle(fontSize: 14, color: k.text),
                        decoration: kaskuInput(context, hint: tr(lang, 'chatPh')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('chatSend'),
                      tooltip: tr(lang, 'chatSend'),
                      style: IconButton.styleFrom(
                        backgroundColor: k.primary,
                        disabledBackgroundColor: k.track,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                      ),
                      onPressed: empty || _busy ? null : () => _submit(_text.text.trim()),
                      icon: AppIcon('send', size: 16, color: empty || _busy ? k.muted : k.onPrimary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Three dots that breathe while the answer is on its way (.typing on the web).
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // No looping animation when the system asks for less motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: k.muted.withValues(alpha: (_c.value * 3).floor() % 3 == i ? 1 : 0.4),
              ),
            ),
        ],
      ),
    );
  }
}
