import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/expr.dart';
import '../data/logic.dart';
import '../data/photos.dart';
import '../data/receipt_camera.dart';
import '../data/store.dart';
import '../data/voice.dart';
import '../i18n.dart';
import '../ui/confirm.dart';
import '../ui/icons.dart';
import '../ui/segmented.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../widgets/account_stack.dart' show accountIcon, hexColor;

/// Opens the bill editor in a full sheet, like BillEditor in src/BillEditor.jsx: a new transaction, or
/// [bill] to change or delete one. [defaultTime] dates a new one (a day picked on the calendar), and
/// [draft] fills one in (read from a notification); it is saved under the draft's id.
Future<void> showBillEditor(BuildContext context, RecordStore store, {Rec? bill, Rec? draft, int? defaultTime}) {
  final lang = '${store.settings['lang'] ?? 'id'}';
  return showKaskuSheet<void>(
    context,
    title: tr(lang, bill == null ? 'record' : 'edit'),
    full: true,
    scroll: false,
    lang: lang,
    actions: [
      if (bill != null)
        Builder(
          builder: (context) => TextButton(
            key: const Key('deleteBill'),
            style: TextButton.styleFrom(
              foregroundColor: KaskuTokens.of(context).expText,
              textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
            ),
            onPressed: () async {
              final nav = Navigator.of(context);
              if (!await confirmAsk(context, tr(lang, 'deleteBillQ'), lang: lang, okLabel: tr(lang, 'delete'), danger: true)) return;
              nav.pop();
              store.remove(bill['id']! as String);
              PhotoStore.instance.remove(bill['id']! as String).ignore();
            },
            child: Text(tr(lang, 'delete')),
          ),
        ),
    ],
    child: BillEditor(store: store, bill: bill ?? draft, defaultTime: defaultTime),
  );
}

/// The editor's body: the type, the category grid (or the two accounts of a transfer), and at the
/// bottom the note, the amount, the date / account / member / tag chips and the keypad.
/// Photos, receipt reading, voice and AI category suggestions come with Phase 4.
class BillEditor extends StatefulWidget {
  const BillEditor({super.key, required this.store, this.bill, this.defaultTime});
  final RecordStore store;
  final Rec? bill;
  final int? defaultTime;

  @override
  State<BillEditor> createState() => _BillEditorState();
}

class _BillEditorState extends State<BillEditor> {
  late String _type;
  String? _categoryId;
  late bool _manual; // the user picked the category, so rules stop overriding it
  late String _expr;
  late final TextEditingController _note;
  late final TextEditingController _tags;
  late int _time;
  String? _accountId, _toAccountId;
  late String _memberId;
  String _err = '';

  /// The receipt photo as a data URL, kept on this device only; [_photoDirty] once it was changed.
  String? _photo;
  bool _photoDirty = false;

  /// A line under the amount saying what AI filled in, with the AI tag (.ai-note).
  String _aiNote = '';
  bool _reading = false, _listening = false;
  Timer? _suggest;

  RecordStore get _store => widget.store;

  List<Rec> _accounts(Map<String, Rec> records) => live(records, 'account').where((a) => a['archived'] != true).toList();

  @override
  void initState() {
    super.initState();
    final b = widget.bill;
    final records = _store.records;
    final accounts = _accounts(records);
    _type = '${b?['type'] ?? 'expense'}';
    _categoryId = b?['categoryId'] as String?;
    _manual = _categoryId != null;
    _expr = b == null ? '' : numText((b['amount'] as num?) ?? 0);
    _note = TextEditingController(text: '${b?['note'] ?? ''}');
    _tags = TextEditingController(text: ((b?['tags'] as List?) ?? const []).join(' '));
    _time = ((b?['time'] as num?) ?? widget.defaultTime ?? DateTime.now().millisecondsSinceEpoch).toInt();
    final last = _store.settings['lastAccountId'] as String?;
    _accountId = b?['accountId'] as String? ?? (accounts.any((a) => a['id'] == last) ? last : accounts.firstOrNull?['id'] as String?);
    _toAccountId = b?['toAccountId'] as String? ?? accounts.where((a) => a['id'] != _accountId).firstOrNull?['id'] as String?;
    _memberId = b?['memberId'] as String? ?? 'mem-me';
    if (b?['hasPhoto'] == true) {
      PhotoStore.instance.get(b!['id'] as String).then((url) {
        if (url != null && mounted && !_photoDirty) setState(() => _photo = url);
      }, onError: (_) {});
    }
  }

  Future<void> _takePhoto() async {
    try {
      final url = await ReceiptCamera.instance.take();
      if (url == null || !mounted) return;
      setState(() {
        _photo = url;
        _photoDirty = true;
      });
    } catch (_) {
      if (mounted) setState(() => _err = tr(_lang, 'photoErr'));
    }
  }

  void _showPhoto() => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: InteractiveViewer(child: Image.memory(base64Decode(_photo!.split(',').last), key: const Key('photoFull'))),
    ),
  );

  @override
  void dispose() {
    _suggest?.cancel();
    if (_listening) Voice.instance.stop().ignore();
    _note.dispose();
    _tags.dispose();
    super.dispose();
  }

  String get _lang => '${_store.settings['lang'] ?? 'id'}';
  String get _catType => _type == 'income' ? 'income' : 'expense';

  Rec? _cat(Map<String, Rec> records) {
    final c = records[_categoryId];
    return c != null && c['type'] == _catType ? c : null;
  }

  void _press(String k) => setState(() {
    _err = '';
    _expr = pressKey(_expr, k);
  });

  // Auto-category rules: a keyword in the note picks the category until the user picks one by hand.
  void _changeNote(String v) {
    if (_manual || _type == 'transfer') return;
    final c = matchRule(v, _store.records, _catType);
    if (c != null) return setState(() => _categoryId = c['id'] as String?);
    // No rule matched: ask AI once the user stops typing; a category picked by hand always wins.
    _suggest?.cancel();
    if (v.trim().length < 3) return;
    final type = _catType;
    _suggest = Timer(const Duration(milliseconds: 600), () async {
      final ai = Ai.instance;
      if (ai == null) return;
      try {
        final r = await ai.call('categorize', {
          'notes': [
            {'note': v.trim(), 'type': type},
          ],
          'categories': ai.context()['categories'],
        });
        final ids = r is Map ? r['ids'] as List? : null;
        final id = ids != null && ids.isNotEmpty ? ids.first as String? : null;
        if (id != null && mounted && !_manual && _store.records[id]?['type'] == _catType) {
          setState(() {
            _categoryId = id;
            _aiNote = tr(_lang, 'aiSuggested');
          });
        }
      } catch (_) {
        // The keyword fallback already applied.
      }
    });
  }

  /// Fills the form from the receipt photo with AI: total, merchant, date and category.
  Future<void> _readReceipt() async {
    final lang = _lang;
    final ai = Ai.instance;
    setState(() {
      _err = '';
      _reading = true;
    });
    try {
      if (ai == null) throw const AiError('not_configured');
      final r = await ai.call('receipt', {'image': _photo, ...ai.context()}) as Map;
      if (!mounted) return;
      if (r['readable'] != true) return setState(() => _err = tr(lang, 'receiptUnreadable'));
      setState(() {
        _type = 'expense';
        _expr = numText((r['total'] as num?) ?? 0);
        if (r['merchant'] is String && (r['merchant'] as String).isNotEmpty) _note.text = r['merchant'] as String;
        if (r['date'] is String) {
          final d = DateTime.fromMillisecondsSinceEpoch(_time);
          _time = fromDateInput(r['date'] as String, d.hour) + d.minute * 60000;
        }
        if (r['categoryId'] is String && !_manual && _store.records[r['categoryId']] != null) _categoryId = r['categoryId'] as String;
        _aiNote = tr(lang, 'receiptFilled');
      });
    } catch (e) {
      if (mounted) setState(() => _err = tr(lang, aiReasonKey(e)));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  /// Speaks a transaction: "makan siang 25rb" fills the type, amount, note and category.
  Future<void> _listen() async {
    final lang = _lang;
    if (_listening) return Voice.instance.stop();
    setState(() {
      _err = '';
      _listening = true;
    });
    await Voice.instance.listen(
      lang: lang,
      onWords: (said) {
        if (!mounted) return;
        final p = parseQuick(said, _store.records);
        if (p == null) {
          return setState(() {
            _note.text = said;
            _err = tr(lang, 'voiceNoAmount');
          });
        }
        setState(() {
          _err = '';
          _type = p.type;
          _expr = numText(cleanNum(p.amount));
          _note.text = p.note;
          if (p.category != null) {
            _categoryId = p.category!['id'] as String?;
            _manual = p.how != 'fallback';
          }
        });
      },
      onError: (e) {
        if (mounted) setState(() => _err = tr(lang, e == VoiceError.denied ? 'voiceDenied' : 'voiceErr'));
      },
      onDone: () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  void _save() {
    final records = _store.records;
    final settings = _store.settings;
    final lang = _lang;
    final amount = evalExpr(_expr);
    void fail(String msg) => setState(() => _err = msg);
    // "5-10" is worked out first; a negative result says so instead of a plain "enter an amount".
    if (hasOp(_expr)) {
      if (amount < 0) return fail(tr(lang, 'exprNegative'));
      return setState(() => _expr = numText(cleanNum(amount)));
    }
    if (!(amount > 0)) return fail(tr(lang, 'enterAmount'));
    final cat = _cat(records);
    if (_type != 'transfer' && cat == null) return fail(tr(lang, 'pickCategory'));
    if (_type == 'transfer') {
      final to = records[_toAccountId];
      if (to == null || to['deleted'] == true) return fail(tr(lang, 'needToAccount'));
      if (_accountId == _toAccountId) return fail(tr(lang, 'sameAccount'));
      final a = records[_accountId]?['currency'] as String?, b = to['currency'] as String?;
      if (a != b) {
        final base = '${settings['currency'] ?? 'IDR'}';
        final miss = [a, b].where((c) => !hasRate(records, c, base)).firstOrNull;
        if (miss != null) return fail(tr(lang, 'needRate').replaceAll('{code}', miss));
      }
    }
    final b = widget.bill;
    final saved = _store.put({
      'id': b?['id'] ?? newId(),
      'kind': 'bill',
      'type': _type,
      'amount': cleanNum(amount),
      'note': _note.text.trim(),
      'time': _time,
      'bookId': b?['bookId'] ?? settings['bookId'] ?? 'book-default',
      'accountId': _accountId,
      'toAccountId': _type == 'transfer' ? _toAccountId : null,
      'categoryId': _type == 'transfer' ? null : cat!['id'],
      'memberId': _memberId,
      'tags': parseTags(_tags.text),
      // Photos stay on the device that took them, so a bill can have one that is not here: the flag
      // changes only when the photo is changed in this editor.
      'hasPhoto': _photoDirty ? _photo != null : (b?['hasPhoto'] == true || _photo != null),
      'createdAt': b?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    });
    if (saved == null) return; // storage full: the sheet stays open with the entry, a notice explains why
    if (_photoDirty) {
      final id = saved['id'] as String;
      (_photo != null ? PhotoStore.instance.put(id, _photo!) : PhotoStore.instance.remove(id)).ignore();
    }
    _store.setSettings({'lastAccountId': _accountId});
    Navigator.of(context).maybePop();
  }

  Future<void> _pickTime() async {
    final d = DateTime.fromMillisecondsSinceEpoch(_time);
    final day = await showDatePicker(context: context, initialDate: d, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (day == null || !mounted) return;
    final tod = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(d));
    if (!mounted) return;
    final t = tod ?? TimeOfDay.fromDateTime(d);
    setState(() => _time = DateTime(day.year, day.month, day.day, t.hour, t.minute).millisecondsSinceEpoch);
  }

  /// A list of accounts ('account', 'to') or members ('member') in a sheet; the one tapped is chosen.
  Future<void> _pick(String which) async {
    final records = _store.records;
    final lang = _lang;
    final list = which == 'member' ? live(records, 'member') : _accounts(records);
    final current = which == 'member'
        ? _memberId
        : which == 'to'
        ? _toAccountId
        : _accountId;
    final id = await showKaskuSheet<String>(
      context,
      title: tr(lang, which == 'member' ? 'member' : 'account'),
      lang: lang,
      child: Builder(
        builder: (context) {
          final k = KaskuTokens.of(context);
          return ColoredBox(
            color: k.surface,
            child: Column(
              children: [
                for (final x in list)
                  InkWell(
                    key: Key('pick-${x['id']}'),
                    onTap: () => Navigator.of(context).pop(x['id'] as String),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          CatIcon(which == 'member' ? x['icon'] as String? : accountIcon(x), color: hexColor(x['color'] as String?), size: 34),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(nameOf(x, lang), style: TextStyle(color: k.text)),
                          ),
                          if (x['id'] == current) AppIcon('check', size: 18, color: k.text),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
    if (id == null || !mounted) return;
    setState(() {
      _err = '';
      if (which == 'member') {
        _memberId = id;
      } else if (which == 'to') {
        _toAccountId = id;
      } else {
        _accountId = id;
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final records = _store.records;
      final lang = _lang;
      final cat = _cat(records);
      final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Center(
              child: Segmented<String>(
                label: tr(lang, 'type'),
                value: _type,
                options: [SegmentOption('expense', tr(lang, 'expShort')), SegmentOption('income', tr(lang, 'incShort')), SegmentOption('transfer', tr(lang, 'transfer'))],
                onChanged: (v) => setState(() {
                  _type = v;
                  _err = '';
                }),
              ),
            ),
          ),
          // The category grid starts at the top; the two accounts of a transfer sit in the middle.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => AnimatedSwitcher(
                duration: motionOf(context, KaskuTokens.dur2),
                layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                child: SingleChildScrollView(
                  key: ValueKey(_type == 'transfer' ? 'transfer' : _catType),
                  child: _type == 'transfer'
                      ? ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Center(child: _transferBox(records, lang)),
                        )
                      : _catGrid(records, lang, cat),
                ),
              ),
            ),
          ),
          // The pad grows with the photo and AI rows; on a short screen it scrolls rather than
          // pushing the type switch and the grid out of the sheet.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: math.max(0, MediaQuery.sizeOf(context).height * 0.75)),
            child: SingleChildScrollView(clipBehavior: Clip.none, child: _pad(k, records, lang, cat, typing)),
          ),
        ],
      );
    },
  );

  Widget _catGrid(Map<String, Rec> records, String lang, Rec? cat) {
    final cats = live(records, 'category').where((c) => c['type'] == _catType).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final k = KaskuTokens.of(context);
        // Columns of at least 76px, as grid-template-columns: repeat(auto-fill, minmax(76px, 1fr)).
        final cols = ((box.maxWidth - 24 + 4) / 80).floor().clamp(3, 8);
        return Semantics(
          label: tr(lang, 'category'),
          container: true,
          child: GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 0.92,
            children: [
              for (final c in cats)
                Builder(
                  builder: (context) {
                    final on = cat?['id'] == c['id'];
                    return Semantics(
                      inMutuallyExclusiveGroup: true,
                      checked: on,
                      child: InkWell(
                        key: Key('cat-${c['id']}'),
                        borderRadius: BorderRadius.circular(KaskuTokens.rMd),
                        onTap: () => setState(() {
                          _categoryId = c['id'] as String?;
                          _manual = true;
                          _err = '';
                        }),
                        child: AnimatedContainer(
                          duration: motionOf(context, KaskuTokens.dur1),
                          padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
                          decoration: BoxDecoration(
                            color: on ? k.surface : null,
                            borderRadius: BorderRadius.circular(KaskuTokens.rMd),
                            border: Border.all(color: on ? k.primary : const Color(0x00000000), width: 1.5),
                          ),
                          child: Column(
                            children: [
                              CatIcon(c['icon'] as String?, color: hexColor(c['color'] as String?), size: 46),
                              const SizedBox(height: 6),
                              Text(
                                nameOf(c, lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, height: 16 / 12, color: on ? k.text : k.body, fontWeight: on ? FontWeight.w500 : null),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _transferBox(Map<String, Rec> records, String lang) {
    final k = KaskuTokens.of(context);
    final e2 = [BoxShadow(color: k.ring, spreadRadius: 1), const BoxShadow(color: Color(0x0a000000), blurRadius: 2, offset: Offset(0, 2))];
    // Both sides share the width equally, up to 200px each, like flex: 1; max-width: 200px.
    Widget side(String which, String label, Rec? acc) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(KaskuTokens.rMd), boxShadow: e2),
        child: Material(
          color: k.surface,
          borderRadius: BorderRadius.circular(KaskuTokens.rMd),
          child: InkWell(
            key: Key('transfer-$which'),
            borderRadius: BorderRadius.circular(KaskuTokens.rMd),
            onTap: () => _pick(which),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Column(
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 13, height: 16 / 13, color: k.muted),
                  ),
                  const SizedBox(height: 8),
                  CatIcon(acc == null ? null : accountIcon(acc), color: hexColor(acc?['color'] as String?), size: 36),
                  const SizedBox(height: 8),
                  Text(
                    nameOf(acc, lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w500, color: k.text),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200 * 2 + 12 * 2 + 48),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            side('account', tr(lang, 'from'), records[_accountId]),
            const SizedBox(width: 12),
            DecoratedBox(
              decoration: BoxDecoration(color: k.surface, shape: BoxShape.circle, boxShadow: e2),
              child: IconButton(
                key: const Key('swapAcc'),
                tooltip: tr(lang, 'swapAcc'),
                icon: AppIcon('swap', size: 18, color: k.text),
                onPressed: () => setState(() {
                  final a = _accountId;
                  _accountId = _toAccountId;
                  _toAccountId = a;
                }),
              ),
            ),
            const SizedBox(width: 12),
            side('to', tr(lang, 'to'), records[_toAccountId]),
          ],
        ),
      ),
    );
  }

  Widget _pad(KaskuTokens k, Map<String, Rec> records, String lang, Rec? cat, bool typing) {
    final acc = records[_accountId], mem = records[_memberId];
    final d = DateTime.fromMillisecondsSinceEpoch(_time);
    String two(int n) => n.toString().padLeft(2, '0');
    final dateLabel = '${d.day} ${monthName(lang, d.month).substring(0, 3)} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
    final op = hasOp(_expr);
    return Container(
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(KaskuTokens.rLg)),
        boxShadow: [
          BoxShadow(color: k.ring, offset: const Offset(0, -1)),
          const BoxShadow(color: Color(0x0f000000), blurRadius: 16, offset: Offset(0, -8), spreadRadius: -8),
        ],
      ),
      padding: EdgeInsets.fromLTRB(12, 12, 12, 4 + (typing ? 0 : MediaQuery.paddingOf(context).bottom)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: k.line)),
            ),
            child: Row(
              children: [
                if (_type != 'transfer' && cat != null)
                  CatIcon(cat['icon'] as String?, color: hexColor(cat['color'] as String?), size: 34)
                else
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(KaskuTokens.rMd)),
                    child: AppIcon(_type == 'transfer' ? 'swap' : 'question', size: 16, color: k.muted),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('noteField'),
                    controller: _note,
                    maxLength: 120,
                    onChanged: _changeNote,
                    style: TextStyle(fontSize: 14, color: k.text),
                    decoration: InputDecoration(
                      hintText: tr(lang, 'notePh'),
                      hintStyle: TextStyle(color: k.muted),
                      counterText: '',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      semanticCounterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // The amount pops a little on every key press; a long sum shrinks to fit.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.55),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(_expr),
                      tween: Tween(begin: _expr.isEmpty ? 1 : 1.04, end: 1),
                      duration: motionOf(context, const Duration(milliseconds: 120)),
                      curve: Curves.easeOut,
                      builder: (context, s, child) => Transform.scale(scale: s, alignment: Alignment.centerRight, child: child),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _expr.isEmpty ? '0' : formatExpr(_expr, lang),
                          key: const Key('amount'),
                          style: TextStyle(
                            fontSize: 32,
                            height: 40 / 32,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -1.28,
                            color: _type == 'income' ? k.incText : k.text,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _err,
                  key: const Key('editorError'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: k.expText),
                ),
              ),
            ),
          if (_aiNote.isNotEmpty && _err.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(999)),
                      child: Text(tr(lang, 'aiLabel'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: k.body)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(_aiNote, key: const Key('aiNote'), style: TextStyle(fontSize: 13, color: k.muted)),
                    ),
                  ],
                ),
              ),
            ),
          if (_photo != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  InkWell(
                    key: const Key('photoThumb'),
                    onTap: _showPhoto,
                    borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                      child: Semantics(
                        image: true,
                        label: tr(lang, 'receipt'),
                        child: Image.memory(base64Decode(_photo!.split(',').last), width: 48, height: 48, fit: BoxFit.cover, gaplessPlayback: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr(lang, 'photoLocal'), style: TextStyle(fontSize: 12, color: k.muted)),
                  ),
                  TextButton.icon(
                    key: const Key('receiptRead'),
                    style: TextButton.styleFrom(foregroundColor: k.text, textStyle: const TextStyle(fontFamily: 'Geist', fontSize: 13)),
                    onPressed: _reading ? null : _readReceipt,
                    icon: AppIcon('receipt', size: 14, color: _reading ? k.muted : k.text),
                    label: Text(tr(lang, _reading ? 'receiptReading' : 'receiptRead')),
                  ),
                  TextButton(
                    key: const Key('photoDelete'),
                    style: TextButton.styleFrom(foregroundColor: k.expText, textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500)),
                    onPressed: () => setState(() {
                      _photo = null;
                      _photoDirty = true;
                    }),
                    child: Text(tr(lang, 'delete')),
                  ),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
            child: Row(
              children: [
                _Chip(key: const Key('dateChip'), icon: 'calendar', label: dateLabel, tooltip: tr(lang, 'date'), onTap: _pickTime),
                if (_type != 'transfer')
                  _Chip(key: const Key('accountChip'), icon: acc == null ? null : accountIcon(acc), label: nameOf(acc, lang), tooltip: tr(lang, 'account'), onTap: () => _pick('account')),
                _Chip(key: const Key('memberChip'), icon: mem?['icon'] as String?, label: nameOf(mem, lang), tooltip: tr(lang, 'member'), onTap: () => _pick('member')),
                _Chip(
                  icon: 'tag',
                  tooltip: tr(lang, 'tags'),
                  field: SizedBox(
                    width: 120,
                    child: TextField(
                      key: const Key('tagsField'),
                      controller: _tags,
                      maxLength: 60,
                      style: TextStyle(fontSize: 13, color: k.text),
                      decoration: InputDecoration(
                        hintText: tr(lang, 'tagsPh'),
                        hintStyle: TextStyle(color: k.muted),
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        semanticCounterText: '',
                      ),
                    ),
                  ),
                ),
                _Chip(key: const Key('photoChip'), icon: 'camera', label: tr(lang, _photo != null ? 'photoChange' : 'photoAdd'), tooltip: tr(lang, 'receipt'), onTap: _takePhoto),
                _Chip(key: const Key('voiceChip'), icon: 'mic', label: tr(lang, _listening ? 'voiceStop' : 'voice'), tooltip: tr(lang, 'voice'), onTap: _listen, on: _listening),
              ],
            ),
          ),
          // While the keyboard is up for the note or the tags, the keypad steps aside.
          if (!typing)
            Column(
              children: [
                for (final row in const [
                  ['7', '8', '9', 'date'],
                  ['4', '5', '6', '+'],
                  ['1', '2', '3', '-'],
                  ['.', '0', 'del', 'ok'],
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        for (final (i, key) in row.indexed) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: switch (key) {
                              'date' => _Key(id: 'date', label: tr(lang, 'today'), fn: true, onTap: () => setState(() => _time = DateTime.now().millisecondsSinceEpoch)),
                              'ok' => _Key(id: 'ok', label: op ? '=' : tr(lang, 'done'), ok: true, onTap: _save),
                              'del' => _Key(id: 'del', icon: 'backspace', tooltip: tr(lang, 'backspace'), fn: true, onTap: () => _press('del')),
                              _ => _Key(id: key, label: key == '.' ? decimalMark(lang) : key, fn: key == '+' || key == '-', onTap: () => _press(key)),
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A rounded chip in the editor's row: an icon and a label, or an icon and a text field.
class _Chip extends StatelessWidget {
  const _Chip({super.key, this.icon, this.label, this.field, this.tooltip, this.onTap, this.on = false});
  final String? icon, label, tooltip;
  final Widget? field;
  final VoidCallback? onTap;

  /// Lit while it is active (listening), like .chip.on.
  final bool on;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final body = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: on ? k.primary : k.ring),
        color: on ? k.primary : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: on ? k.onPrimary : k.body),
          const SizedBox(width: 6),
          field ?? Text(label ?? '', style: TextStyle(fontSize: 13, color: on ? k.onPrimary : k.body)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: k.surface,
        borderRadius: BorderRadius.circular(999),
        child: onTap == null
            ? Semantics(label: tooltip, child: body)
            : Semantics(
                button: true,
                label: tooltip,
                child: InkWell(borderRadius: BorderRadius.circular(999), onTap: onTap, child: body),
              ),
      ),
    );
  }
}

/// One key of the keypad: digits on the page colour, functions in body text, Done in the primary colour.
class _Key extends StatelessWidget {
  const _Key({required this.id, required this.onTap, this.label, this.icon, this.tooltip, this.fn = false, this.ok = false});
  final String id;
  final String? label, icon, tooltip;
  final bool fn, ok;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final color = ok
        ? k.onPrimary
        : fn
        ? k.body
        : k.text;
    final child = icon != null
        ? AppIcon(icon, size: 20, color: color, semanticLabel: tooltip)
        : AnimatedSwitcher(
            duration: motionOf(context, KaskuTokens.dur1),
            child: Text(
              label ?? '',
              key: ValueKey(label),
              style: TextStyle(
                fontSize: ok
                    ? 16
                    : fn
                    ? 14
                    : 20,
                letterSpacing: ok
                    ? -0.32
                    : fn
                    ? -0.28
                    : -0.6,
                fontWeight: FontWeight.w500,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          );
    return Material(
      color: ok ? k.primary : k.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KaskuTokens.rMd),
        side: ok ? BorderSide.none : BorderSide(color: k.ring),
      ),
      child: InkWell(
        key: Key('key-$id'),
        borderRadius: BorderRadius.circular(KaskuTokens.rMd),
        onTap: onTap,
        child: SizedBox(height: 52, child: Center(child: child)),
      ),
    );
  }
}
