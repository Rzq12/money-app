// Portfolio with live prices, split bill, and the KPR and PPh 21 calculators: a port of src/Tools.jsx
// with the same records, checks and wording.
import 'dart:async';

import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/expr.dart' show cleanNum, numText;
import '../data/money.dart';
import '../data/quotes.dart';
import '../data/receipt_camera.dart';
import '../data/store.dart';
import '../data/tools.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/segmented.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart';
import '../widgets/bill_rows.dart' show KaskuCard;
import '../widgets/ledger_parts.dart' show ProgressBar;

String _lang(RecordStore s) => '${s.settings['lang'] ?? 'id'}';
String _base(RecordStore s) => '${s.settings['currency'] ?? 'IDR'}';
int _now() => DateTime.now().millisecondsSinceEpoch;
double _cents(double v) => (v * 100).roundToDouble() / 100;
String _pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}%';

/// A number that counts to each new value (Count in src/ui.jsx).
class _Count extends StatelessWidget {
  const _Count(this.value, this.format, {this.style, super.key});
  final double value;
  final String Function(num) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: motionOf(context, KaskuTokens.dur3),
    curve: KaskuTokens.ease,
    builder: (context, v, _) => Text(format(v.round()), style: style, maxLines: 1),
  );
}

/// Opens an editor in a full sheet with Hapus (when [onDelete]) and Simpan in its head.
Future<void> _sheet<S extends State>(
  BuildContext context,
  RecordStore store, {
  required String title,
  required GlobalKey<S> key,
  required Widget child,
  required void Function(S) onSave,
  void Function(S)? onDelete,
}) {
  final lang = _lang(store);
  void run(void Function(S) f) {
    final s = key.currentState;
    if (s != null) f(s);
  }

  return showKaskuSheet<void>(
    context,
    title: title,
    full: true,
    lang: lang,
    actions: [
      if (onDelete != null) deleteAction(lang, () => run(onDelete), key: const Key('toolDelete')),
      saveAction(lang, () => run(onSave), key: const Key('toolSave')),
    ],
    child: child,
  );
}

/// A pill like .chip: [on] fills it with the primary colour; [onRemove] adds a cross.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, this.on = false, this.onTap, this.onRemove, this.removeLabel});
  final String label;
  final bool on;
  final VoidCallback? onTap, onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Semantics(
      button: onTap != null,
      toggled: onTap != null ? on : null,
      child: Material(
        color: on ? k.primary : k.surface,
        shape: StadiumBorder(side: BorderSide(color: on ? k.primary : k.ring)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(left: 12, right: onRemove != null ? 4 : 12, top: 6, bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(fontSize: 13, color: on ? k.onPrimary : k.text)),
                if (onRemove != null)
                  InkResponse(
                    onTap: onRemove,
                    radius: 14,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Semantics(
                        label: removeLabel,
                        child: AppIcon('close', size: 12, color: on ? k.onPrimary : k.muted),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text fields with an add button beside them (.inline-add).
class _InlineAdd extends StatelessWidget {
  const _InlineAdd({required this.fields, required this.label, required this.onAdd, this.buttonKey});
  final List<Widget> fields;
  final String label;
  final Key? buttonKey;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final f in fields) ...[f, const SizedBox(width: 8)],
      KaskuButton(key: buttonKey, label: label, primary: false, onPressed: onAdd),
    ],
  );
}

/// Rows of (label, amount, strong) in a card, counting to each new result (Result in Tools.jsx).
class _Result extends StatelessWidget {
  const _Result({required this.rows, required this.money});
  final List<(String, double, bool)> rows;
  final String Function(num) money;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return KaskuCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (final (label, v, strong) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                // The amount keeps its width, up to 60% of the row; the label takes the rest.
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      Expanded(
                        child: Text(label, style: TextStyle(fontSize: strong ? 15 : 14, color: strong ? k.text : k.body, fontWeight: strong ? FontWeight.w500 : FontWeight.w400)),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: _Count(
                            v,
                            money,
                            key: Key('result-$label'),
                            style: TextStyle(fontSize: strong ? 18 : 14, fontWeight: strong ? FontWeight.w600 : FontWeight.w500, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A grey note under a card (.hint.gut).
Widget _note(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
  child: Text(text, style: TextStyle(fontSize: 13, color: KaskuTokens.of(context).muted)),
);

// ---------- KPR ----------

class KprScreen extends StatefulWidget {
  const KprScreen({super.key, required this.store});
  final RecordStore store;

  @override
  State<KprScreen> createState() => _KprScreenState();
}

class _KprScreenState extends State<KprScreen> {
  final _price = TextEditingController(text: '500.000.000');
  final _dp = TextEditingController(text: '20');
  final _rate = TextEditingController(text: '7');
  final _years = TextEditingController(text: '15');

  @override
  void dispose() {
    for (final c in [_price, _dp, _rate, _years]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, _price, _dp, _rate, _years]),
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang(widget.store);
      String money(num v) => formatMoney(v, _base(widget.store), lang);
      final years = numOf(_years.text);
      final r = kpr(price: numOf(_price.text), dpPct: numOf(_dp.text), ratePct: numOf(_rate.text), years: years == 0 ? 1 : years);
      Widget field(String label, TextEditingController c) => KaskuField(
        label: tr(lang, label),
        child: KaskuInput(key: Key(label), controller: c, number: true),
      );
      final head = TextStyle(fontSize: 12, color: k.muted);
      final cell = TextStyle(fontSize: 13, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]);
      Widget td(String s, TextStyle st, {bool right = true}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(s, textAlign: right ? TextAlign.right : TextAlign.left, style: st),
      );
      return ToolPage(
        title: tr(lang, 'kpr'),
        sub: tr(lang, 'kprSub'),
        lang: lang,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field('kprPrice', _price),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: field('kprDp', _dp)),
                    const SizedBox(width: 12),
                    Expanded(child: field('kprRate', _rate)),
                  ],
                ),
                const SizedBox(height: 16),
                field('kprYears', _years),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _Result(
            money: money,
            rows: [
              (tr(lang, 'kprPay'), r.pay.roundToDouble(), true),
              (tr(lang, 'kprLoan'), r.loan, false),
              (tr(lang, 'kprDpAmt'), r.dp, false),
              (tr(lang, 'kprInterest'), r.interest.roundToDouble(), false),
              (tr(lang, 'kprTotal'), r.total.roundToDouble(), false),
            ],
          ),
          _note(context, tr(lang, 'kprNote')),
          SecTitle(tr(lang, 'kprSchedule')),
          KaskuCard(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                key: const Key('kprTable'),
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder(horizontalInside: BorderSide(color: k.line)),
                children: [
                  TableRow(children: [td(tr(lang, 'month'), head, right: false), td(tr(lang, 'kprPrin'), head), td(tr(lang, 'kprInt'), head), td(tr(lang, 'kprBal'), head)]),
                  for (final x in r.rows)
                    TableRow(children: [td('${x.k}', cell, right: false), td(money(x.principal.round()), cell), td(money(x.interest.round()), cell), td(money(x.balance.round()), cell)]),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

// ---------- PPh 21 ----------

class PphScreen extends StatefulWidget {
  const PphScreen({super.key, required this.store});
  final RecordStore store;

  @override
  State<PphScreen> createState() => _PphScreenState();
}

class _PphScreenState extends State<PphScreen> {
  final _gross = TextEditingController(text: '10.000.000');
  final _bonus = TextEditingController();
  final _pension = TextEditingController();
  bool _married = false;
  int _deps = 0;

  @override
  void dispose() {
    for (final c in [_gross, _bonus, _pension]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, _gross, _bonus, _pension]),
    builder: (context, _) {
      final lang = _lang(widget.store);
      String money(num v) => formatMoney(v, _base(widget.store), lang);
      final r = pph21(gross: numOf(_gross.text), bonus: numOf(_bonus.text), pension: numOf(_pension.text), married: _married, deps: _deps);
      Widget field(String label, TextEditingController c) => KaskuField(
        label: tr(lang, label),
        child: KaskuInput(key: Key(label), controller: c, number: true),
      );
      return ToolPage(
        title: tr(lang, 'pph'),
        sub: tr(lang, 'pphSub'),
        lang: lang,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field('pphGross', _gross),
                const SizedBox(height: 16),
                field('pphBonus', _bonus),
                const SizedBox(height: 16),
                field('pphPension', _pension),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: KaskuField(
                        label: tr(lang, 'pphStatus'),
                        child: Segmented<String>(
                          label: tr(lang, 'pphStatus'),
                          value: _married ? 'k' : 'tk',
                          options: [SegmentOption('tk', tr(lang, 'pphSingle')), SegmentOption('k', tr(lang, 'pphMarried'))],
                          onChanged: (v) => setState(() => _married = v == 'k'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      child: KaskuField(
                        label: tr(lang, 'pphDeps'),
                        child: PickBox(
                          key: const Key('pphDeps'),
                          label: '$_deps',
                          onTap: () async {
                            final v = await pickOption<int>(context, title: tr(lang, 'pphDeps'), lang: lang, current: _deps, options: [for (var n = 0; n <= 3; n++) (n, '$n')]);
                            if (v != null) setState(() => _deps = v);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _Result(
            money: money,
            rows: [
              (tr(lang, 'pphMonthly'), r.monthly.roundToDouble(), true),
              (tr(lang, 'pphTakeHome'), r.takeHome.roundToDouble(), false),
              (tr(lang, 'pphYearly'), r.tax.roundToDouble(), false),
              (tr(lang, 'pphAnnual'), r.annual, false),
              (tr(lang, 'pphJabatan'), r.jabatan, false),
              ('PTKP (${_married ? 'K' : 'TK'}/$_deps)', r.ptkp, false),
              ('PKP', r.pkp, false),
            ],
          ),
          if (r.parts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Result(money: money, rows: [for (final p in r.parts) ('${cleanNum(p.rate * 100)}% × ${money(p.slice)}', p.tax.roundToDouble(), false)]),
          ],
          _note(context, tr(lang, 'pphNote')),
        ],
      );
    },
  );
}

// ---------- split bill ----------

class SplitScreen extends StatelessWidget {
  const SplitScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang(store);
      String money(num v) => formatMoney(v, _base(store), lang);
      final list = live(store.records, 'split')..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0));
      return ToolPage(
        title: tr(lang, 'split'),
        sub: tr(lang, 'splitSub'),
        lang: lang,
        onAdd: () => showSplitEditor(context, store),
        children: [
          if (list.isEmpty)
            EmptyState(icon: 'receipt', title: tr(lang, 'splitEmpty'), hint: tr(lang, 'splitEmptyHint'))
          else
            ListCard(
              children: [
                for (final s in list)
                  () {
                    final tot = splitTotals(s);
                    final people = [for (final p in (s['people'] as List?) ?? const []) '$p'];
                    final paidList = (s['paid'] as List?) ?? const [];
                    final paid = [for (var i = 0; i < people.length; i++) i < paidList.length && paidList[i] == true].where((x) => x).length;
                    return InkWell(
                      key: Key('split-${s['id']}'),
                      onTap: () => showSplitEditor(context, store, item: s),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SplitLine(left: '${s['title'] ?? ''}', right: _Count(tot.total, money), rightKey: Key('splitTotal-${s['id']}')),
                            const SizedBox(height: 6),
                            ProgressBar(value: paid.toDouble(), max: people.length.toDouble()),
                            const SizedBox(height: 6),
                            SplitLine(
                              sub: true,
                              left: people.join(', '),
                              right: Text(paid == people.length ? tr(lang, 'paidOff') : '$paid/${people.length} ${tr(lang, 'paidOff').toLowerCase()}'),
                              rightColor: k.muted,
                            ),
                          ],
                        ),
                      ),
                    );
                  }(),
              ],
            ),
        ],
      );
    },
  );
}

Future<void> showSplitEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_SplitEditorState>();
  return _sheet<_SplitEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'splitNew' : 'splitEdit'),
    key: key,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _SplitEditor(key: key, store: store, item: item),
  );
}

class _SplitEditor extends StatefulWidget {
  const _SplitEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_SplitEditor> createState() => _SplitEditorState();
}

class _SplitEditorState extends State<_SplitEditor> {
  late final _title = TextEditingController(text: '${widget.item?['title'] ?? ''}');
  late List<String> _people = [
    for (final p in (widget.item?['people'] as List?) ?? [tr(_lang(widget.store), 'splitMe')]) '$p',
  ];
  late List<Map<String, Object?>> _items = [
    for (final it in (widget.item?['items'] as List?) ?? const [])
      {
        ...(it as Map).cast<String, Object?>(),
        'who': [...((it['who'] as List?) ?? const [])],
      },
  ];
  late final _service = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['servicePct'] as num?) ?? 0));
  late final _tax = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['taxPct'] as num?) ?? 0));
  late List<bool> _paid = [for (final p in (widget.item?['paid'] as List?) ?? const []) p == true];
  final _person = TextEditingController(), _iname = TextEditingController(), _iprice = TextEditingController();
  String _err = '';
  bool _reading = false;

  /// Photographs a receipt and adds its items with AI; service and tax become percentages.
  Future<void> _readReceipt() async {
    final lang = _lang(widget.store);
    setState(() => _err = '');
    String? image;
    try {
      image = await ReceiptCamera.instance.take();
    } catch (_) {
      return setState(() => _err = tr(lang, 'photoErr'));
    }
    if (image == null || !mounted) return;
    setState(() => _reading = true);
    try {
      final ai = Ai.instance;
      if (ai == null) throw const AiError('not_configured');
      final r = await ai.call('receipt', {'image': image, ...ai.context()}) as Map;
      final items = (r['items'] as List?) ?? const [];
      if (!mounted) return;
      if (r['readable'] != true || items.isEmpty) return setState(() => _err = tr(lang, 'receiptUnreadable'));
      final sub = items.fold<double>(0, (a, it) => a + (((it as Map)['price'] as num?) ?? 0));
      final svc = (r['service'] as num?) ?? 0, tax = (r['tax'] as num?) ?? 0;
      final service = svc != 0 && sub != 0 ? (svc / sub * 1000).round() / 10 : null;
      final taxPct = tax != 0 && sub != 0 ? (tax / (sub + svc) * 1000).round() / 10 : null;
      setState(() {
        if (_title.text.trim().isEmpty && r['merchant'] is String) _title.text = r['merchant'] as String;
        _items = [
          ..._items,
          for (final it in items) {'name': '${(it as Map)['name'] ?? ''}', 'price': it['price'], 'who': <int>[]},
        ];
        if (service != null) _service.text = numText(service);
        if (taxPct != null) _tax.text = numText(taxPct);
      });
    } catch (e) {
      if (mounted) setState(() => _err = tr(lang, aiReasonKey(e)));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Rec get _split => {'people': _people, 'items': _items, 'servicePct': numOf(_service.text), 'taxPct': numOf(_tax.text)};
  bool _paidAt(int i) => i < _paid.length && _paid[i];

  @override
  void dispose() {
    for (final c in [_title, _service, _tax, _person, _iname, _iprice]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addPerson() {
    if (_person.text.trim().isEmpty) return;
    setState(() => _people = [..._people, _person.text.trim()]);
    _person.clear();
  }

  void _addItem() {
    if (_iname.text.trim().isEmpty || !(numOf(_iprice.text) > 0)) return;
    setState(
      () => _items = [
        ..._items,
        {'name': _iname.text.trim(), 'price': cleanNum(numOf(_iprice.text)), 'who': <int>[]},
      ],
    );
    _iname.clear();
    _iprice.clear();
  }

  void _removePerson(int i) => setState(() {
    _people = [
      for (final (j, p) in _people.indexed)
        if (j != i) p,
    ];
    _paid = [
      for (final (j, p) in _paid.indexed)
        if (j != i) p,
    ];
    _items = [
      for (final it in _items)
        {
          ...it,
          'who': [
            for (final j in (it['who'] as List).cast<num>())
              if (j != i) j > i ? j - 1 : j,
          ],
        },
    ];
  });

  /// An empty list means everyone shares the item, so the first tap on a lit chip takes that person
  /// out. The last person cannot be taken out; with everyone back in, the list is empty again.
  void _toggleWho(int k, int i) => setState(() {
    final all = List.generate(_people.length, (x) => x);
    final who = (_items[k]['who'] as List).cast<num>().map((x) => x.toInt()).toList();
    final cur = who.isNotEmpty ? who : all;
    final next = cur.contains(i) ? cur.where((x) => x != i).toList() : ([...cur, i]..sort());
    if (next.isEmpty) return;
    _items[k] = {..._items[k], 'who': next.length == all.length ? <int>[] : next};
  });

  void _save() {
    final lang = _lang(widget.store);
    if (_title.text.trim().isEmpty) return setState(() => _err = tr(lang, 'needName'));
    if (_items.isEmpty) return setState(() => _err = tr(lang, 'splitNeedItem'));
    final saved = widget.store.put({
      'id': widget.item?['id'] ?? newId(),
      'kind': 'split',
      'title': _title.text.trim(),
      'people': _people,
      'items': _items,
      'taxPct': cleanNum(numOf(_tax.text)),
      'servicePct': cleanNum(numOf(_service.text)),
      'paid': _paid,
      'time': widget.item?['time'] ?? _now(),
    });
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final lang = _lang(widget.store);
    String money(num v) => formatMoney(v, _base(widget.store), lang);
    final totals = splitTotals(_split);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KaskuField(
            label: tr(lang, 'splitTitle'),
            child: KaskuInput(key: const Key('splitTitle'), controller: _title, maxLength: 40, autofocus: widget.item == null),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'splitPeople'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (i, p) in _people.indexed) _Chip(key: Key('person-$i'), label: p, onRemove: _people.length > 1 ? () => _removePerson(i) : null, removeLabel: '${tr(lang, 'delete')} $p'),
                  ],
                ),
                const SizedBox(height: 8),
                _InlineAdd(
                  label: tr(lang, 'add'),
                  onAdd: _addPerson,
                  buttonKey: const Key('addPerson'),
                  fields: [
                    Expanded(
                      child: KaskuInput(key: const Key('splitPerson'), controller: _person, hint: tr(lang, 'splitPersonPh'), maxLength: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'splitItems'),
            hint: tr(lang, 'splitWhoHint'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (n, it) in _items.indexed)
                  Padding(
                    key: Key('item-$n'),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: KaskuCard(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SplitLine(left: '${it['name']}', right: Text(money((it['price'] as num?) ?? 0))),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final (i, p) in _people.indexed)
                                        () {
                                          final who = (it['who'] as List).cast<num>();
                                          return _Chip(key: Key('who-$n-$i'), label: p, on: who.isEmpty || who.contains(i), onTap: () => _toggleWho(n, i));
                                        }(),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: Key('removeItem-$n'),
                                  tooltip: '${tr(lang, 'delete')} ${it['name']}',
                                  onPressed: () => setState(
                                    () => _items = [
                                      for (final (j, x) in _items.indexed)
                                        if (j != n) x,
                                    ],
                                  ),
                                  icon: AppIcon('trash', size: 16, color: k.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                _InlineAdd(
                  label: tr(lang, 'add'),
                  onAdd: _addItem,
                  buttonKey: const Key('addItem'),
                  fields: [
                    Expanded(
                      child: KaskuInput(key: const Key('splitItem'), controller: _iname, hint: tr(lang, 'splitItemPh'), maxLength: 30),
                    ),
                    SizedBox(
                      width: 96,
                      child: KaskuInput(key: const Key('splitPrice'), controller: _iprice, hint: tr(lang, 'splitPricePh'), number: true),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: KaskuButton(
                    key: const Key('splitReceipt'),
                    icon: 'receipt',
                    label: tr(lang, _reading ? 'receiptReading' : 'receiptRead'),
                    primary: false,
                    small: true,
                    onPressed: _reading ? null : _readReceipt,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KaskuField(
                  label: tr(lang, 'splitService'),
                  child: KaskuInput(key: const Key('splitService'), controller: _service, number: true, hint: '0', onChanged: (_) => setState(() {})),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KaskuField(
                  label: tr(lang, 'splitTax'),
                  child: KaskuInput(key: const Key('splitTax'), controller: _tax, number: true, hint: '0', onChanged: (_) => setState(() {})),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListCard(
            margin: EdgeInsets.zero,
            children: [
              for (final (i, p) in _people.indexed)
                NavRow(
                  key: Key('share-$i'),
                  label: p,
                  value: Text(
                    money(i < totals.per.length ? totals.per[i] : 0),
                    key: Key('shareAmount-$i'),
                    style: TextStyle(color: k.text),
                  ),
                  trailing: Semantics(
                    label: '$p: ${tr(lang, 'paidOff')}',
                    child: KaskuSwitch(key: Key('paid-$i'), value: _paidAt(i), onChanged: (v) => setState(() => _paid = [for (var j = 0; j < _people.length; j++) j == i ? v : _paidAt(j)])),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tr(lang, 'subtotal')} ${money(totals.subtotal)} · ${tr(lang, 'splitService')} ${money(totals.service)} · ${tr(lang, 'splitTax')} ${money(totals.tax)}',
                        style: TextStyle(fontSize: 12, color: k.body),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _Count(
                      totals.total,
                      money,
                      key: const Key('splitSum'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: k.text),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(tr(lang, 'splitPaidHint'), style: TextStyle(fontSize: 13, color: k.muted)),
          FormError(_err, key: const Key('toolError')),
        ],
      ),
    );
  }
}

// ---------- portfolio ----------

const _kinds = ['saham', 'saham_luar', 'kripto', 'reksadana', 'emas'];
bool _isLive(String type, bool gold) => type == 'emas' ? gold : liveKinds.contains(type);

/// How often prices refresh while the page is open, and at most how often a live price is written
/// to the synced record.
const _refreshEvery = Duration(minutes: 1);
const _saveEvery = 5 * 60000;

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key, required this.store});
  final RecordStore store;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> with WidgetsBindingObserver {
  Map<String, HoldingQuote> _quotes = {};
  bool _busy = false, _failed = false;
  int? _at;
  Timer? _timer;
  String _key = '';

  RecordStore get _store => widget.store;
  List<Rec> get _tracked => live(_store.records, 'holding').where((h) => yahooSymbol(h) != null).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_onStore);
    _onStore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_onStore);
    _timer?.cancel();
    super.dispose();
  }

  /// A new or changed market code fetches at once and restarts the minute timer.
  void _onStore() {
    final hs = _tracked;
    final key = hs.map((h) => '${h['id']}:${yahooSymbol(h)}').join('|');
    if (key == _key) return;
    _key = key;
    _timer?.cancel();
    if (hs.isEmpty) return;
    Future.microtask(() => _refresh(false));
    _timer = Timer.periodic(_refreshEvery, (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) _refresh(false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _tracked.isNotEmpty) _refresh(false);
  }

  /// Fetches the prices. The synced record keeps the last price, written at most every five
  /// minutes (or now when [force]) and without a new updatedAt, so an edit elsewhere still wins.
  Future<void> _refresh(bool force) async {
    final hs = _tracked;
    if (!mounted || hs.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final q = await Quotes.instance.quoteHoldings(hs, _base(_store));
      if (!mounted) return;
      final now = _now();
      final save = [
        for (final h in hs)
          if (q[h['id']] != null && _cents(q[h['id']]!.price) != (h['price'] as num?) && (force || now - ((h['priceAt'] as num?) ?? 0) >= _saveEvery))
            {'id': h['id'], 'price': _cents(q[h['id']]!.price), 'priceAt': now, if ((h['symbol'] as String?)?.isNotEmpty != true) 'symbol': cleanSymbol('saham', h['name'])},
      ];
      setState(() {
        _quotes = q;
        _busy = false;
        _failed = false;
        _at = now;
      });
      if (save.isNotEmpty) _store.putMany(save, keepTime: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = _lang(_store);
      final base = _base(_store);
      final loc = lang == 'id' ? 'id_ID' : 'en_US';
      String money(num v, {bool whole = false, bool compact = false}) => formatMoney(v, base, lang, whole: whole, compact: compact);
      // The three stat boxes are a third of a phone wide: from 10 million on, "Rp 42,2 jt".
      String stat(num v) => money(v, whole: true, compact: v.abs() >= 1e7);
      final list = live(_store.records, 'holding');
      double priceOf(Rec h) => _quotes[h['id']]?.price ?? ((h['price'] as num?) ?? 0).toDouble();
      double units(Rec h) => ((h['units'] as num?) ?? 0).toDouble();
      double buy(Rec h) => ((h['buyPrice'] as num?) ?? 0).toDouble();
      final cost = list.fold(0.0, (a, h) => a + units(h) * buy(h));
      final value = list.fold(0.0, (a, h) => a + units(h) * priceOf(h));
      final pl = value - cost;
      final tracked = list.any((h) => yahooSymbol(h) != null);
      Widget statBox(String label, String text, Key key, {Color? color, bool last = false, String? extra}) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            border: last ? null : Border(right: BorderSide(color: k.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, height: 16 / 12, color: k.body),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  key: key,
                  style: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: -0.32, fontWeight: FontWeight.w600, color: color ?? k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              if (extra != null)
                Text(
                  extra,
                  key: Key('${(key as ValueKey).value}Pct'),
                  style: TextStyle(fontSize: 12, color: color ?? k.body, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
            ],
          ),
        ),
      );
      return ToolPage(
        title: tr(lang, 'portfolio'),
        sub: tr(lang, 'pfSub'),
        lang: lang,
        onAdd: () => showHoldingEditor(context, _store),
        children: [
          if (list.isEmpty)
            EmptyState(icon: 'trend', title: tr(lang, 'pfEmpty'), hint: tr(lang, 'pfEmptyHint'))
          else ...[
            KaskuCard(
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    statBox(tr(lang, 'pfValue'), stat(value), const Key('pfValue')),
                    statBox(tr(lang, 'pfCost'), stat(cost), const Key('pfCost')),
                    statBox(
                      tr(lang, 'pfPl'),
                      // The percentage goes on its own line: a third of a phone is too narrow for both.
                      '${pl >= 0 ? '+' : ''}${stat(pl)}',
                      const Key('pfPl'),
                      extra: cost > 0 ? _pct(pl / cost * 100) : null,
                      color: pl < 0 ? k.expText : null,
                      last: true,
                    ),
                  ],
                ),
              ),
            ),
            if (tracked)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: _failed ? k.exp : (_at != null ? k.inc : k.muted)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _failed
                              ? tr(lang, 'pfLiveFailed')
                              : _at != null
                              ? tr(lang, 'pfLiveAt').replaceAll('{time}', DateFormat.Hm(loc).format(DateTime.fromMillisecondsSinceEpoch(_at!)))
                              : tr(lang, 'pfLiveLoading'),
                          key: const Key('pfLive'),
                          style: TextStyle(fontSize: 12, color: k.muted),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('pfRefresh'),
                      style: TextButton.styleFrom(
                        foregroundColor: k.text,
                        textStyle: const TextStyle(fontFamily: 'Geist', fontSize: 13),
                      ),
                      onPressed: _busy ? null : () => _refresh(true),
                      icon: AppIcon('repeat', size: 14, color: _busy ? k.muted : k.text),
                      label: Text(tr(lang, _busy ? 'pfLiveLoading' : 'pfRefresh')),
                    ),
                  ],
                ),
              ),
            for (final kind in _kinds)
              if (list.any((h) => h['type'] == kind)) ...[
                SecTitle(tr(lang, 'pfKinds_$kind')),
                ListCard(
                  children: [
                    for (final h in list.where((h) => h['type'] == kind))
                      () {
                        final q = _quotes[h['id']];
                        final p = priceOf(h);
                        final v = units(h) * p;
                        final cst = units(h) * buy(h);
                        final d = v - cst;
                        final sym = h['symbol'] as String?;
                        final title = '${h['name'] ?? ''}${sym != null && sym != gold && sym != h['name'] ? ' · $sym' : ''}';
                        // The price per unit in the market's own currency (US$352,78) when it is not the main one.
                        final unitText = q != null && q.currency != base ? formatMoney(q.native, q.currency, lang) : money(p, whole: p >= 100);
                        final dayText = q?.changePct != null ? ' · ${_pct(q!.changePct!)} ${tr(lang, 'pfToday')}' : '';
                        return InkWell(
                          key: Key('holding-${h['id']}'),
                          onTap: () => showHoldingEditor(context, _store, item: h),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 14, color: k.text),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${unitsText(units(h), loc)} × $unitText$dayText',
                                        key: Key('holdingSub-${h['id']}'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: k.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 150),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          money(v, whole: true),
                                          key: Key('holdingValue-${h['id']}'),
                                          style: TextStyle(fontSize: 14, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                                        ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '${d >= 0 ? '+' : ''}${money(d, whole: true)} (${_pct(cst != 0 ? d / cst * 100 : 0)})',
                                          style: TextStyle(fontSize: 12, color: d < 0 ? k.expText : k.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }(),
                  ],
                ),
              ],
          ],
        ],
      );
    },
  );
}

/// Units with up to 8 decimals in the locale's style: "1.500", "0,25" (toLocaleString on the web).
String unitsText(double v, String loc) {
  final f = NumberFormat.decimalPattern(loc)..maximumFractionDigits = 8;
  return f.format(v);
}

Future<void> showHoldingEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_HoldingEditorState>();
  return _sheet<_HoldingEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'pfNew' : 'pfEdit'),
    key: key,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _HoldingEditor(key: key, store: store, item: item),
  );
}

class _HoldingEditor extends StatefulWidget {
  const _HoldingEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_HoldingEditor> createState() => _HoldingEditorState();
}

class _HoldingEditorState extends State<_HoldingEditor> {
  late String _type = '${widget.item?['type'] ?? 'saham'}';
  late final _symbol = TextEditingController(text: _initialSymbol());
  late bool _gold = widget.item == null || widget.item!['symbol'] == gold;
  late final _name = TextEditingController(text: '${widget.item?['name'] ?? ''}');
  late final _units = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['units'] as num?) ?? 0));
  late final _buy = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['buyPrice'] as num?) ?? 0));
  late final _price = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['price'] as num?) ?? 0));
  String _err = '';
  bool _busy = false;

  /// The name filled from the last pick, replaced when another listing is picked.
  String _autoName = '';

  // The code picker's suggestions.
  List<Listing> _list = const [];
  String _status = 'idle'; // idle | loading | empty | failed
  Timer? _debounce;
  int _seq = 0;

  String _initialSymbol() {
    final it = widget.item;
    final sym = it?['symbol'] as String?;
    if (sym != null && sym.isNotEmpty && sym != gold) return sym;
    final name = '${it?['name'] ?? ''}';
    return it?['type'] == 'saham' && RegExp(r'^[A-Za-z]{4}$').hasMatch(name) ? name.toUpperCase() : '';
  }

  bool get _auto => _isLive(_type, _gold);
  bool get _coded => _auto && _type != 'emas';

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_symbol, _name, _units, _buy, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  void _search(String text) {
    _debounce?.cancel();
    final n = ++_seq;
    if (text.trim().length < 2) {
      setState(() {
        _list = const [];
        _status = 'idle';
      });
      return;
    }
    setState(() => _status = 'loading');
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final found = await Quotes.instance.searchSymbols(_type, text);
        if (!mounted || n != _seq) return;
        setState(() {
          _list = found;
          _status = found.isEmpty ? 'empty' : 'idle';
        });
      } catch (_) {
        if (mounted && n == _seq) {
          setState(() {
            _list = const [];
            _status = 'failed';
          });
        }
      }
    });
  }

  void _pick(Listing x) {
    _seq++;
    setState(() {
      _symbol.text = x.symbol;
      _err = '';
      if (x.name.isNotEmpty && (_name.text.trim().isEmpty || _name.text == _autoName)) {
        _name.text = x.name;
        _autoName = x.name;
      }
      _list = const [];
      _status = 'idle';
    });
  }

  void _setType(String v) => setState(() {
    if (v != _type) {
      // A code means nothing in another market: start over, keeping a name the user typed.
      _symbol.clear();
      _seq++;
      _list = const [];
      _status = 'idle';
      if (_name.text == _autoName) {
        _name.clear();
        _autoName = '';
      }
    }
    _type = v;
    _err = '';
  });

  Future<void> _save() async {
    if (_busy) return;
    final store = widget.store;
    final lang = _lang(store);
    final sym = _type == 'emas' ? (_gold ? gold : '') : (_coded ? cleanSymbol(_type, _symbol.text) : '');
    if (_coded && sym.isEmpty) return setState(() => _err = tr(lang, 'pfNeedSymbol'));
    if (!_auto && _name.text.trim().isEmpty) return setState(() => _err = tr(lang, 'needName'));
    final units = numOf(_units.text), buy = numOf(_buy.text);
    if (!(units > 0) || !(buy > 0)) return setState(() => _err = tr(lang, 'pfNeedNumbers'));
    HoldingQuote? q;
    if (_auto) {
      setState(() {
        _busy = true;
        _err = '';
      });
      try {
        q = (await Quotes.instance.quoteHoldings([
          {'id': 'new', 'type': _type, 'symbol': sym},
        ], _base(store)))['new'];
        if (!mounted) return;
        if (q == null) {
          return setState(() {
            _busy = false;
            _err = tr(lang, 'pfNoSymbol').replaceAll('{code}', sym);
          });
        }
      } catch (_) {
        q = null; // offline: keep the code; the price follows on the next refresh
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    final item = widget.item;
    final name = _name.text.trim();
    final saved = store.put({
      'id': item?['id'] ?? newId(),
      'kind': 'holding',
      'type': _type,
      'symbol': sym.isEmpty ? null : sym,
      'name': name.isNotEmpty ? name : (_coded ? (q?.name ?? sym) : tr(lang, 'pfKinds_$_type')),
      'units': cleanNum(units),
      'buyPrice': cleanNum(buy),
      'price': q != null
          ? cleanNum(_cents(q.price))
          : _auto
          ? (item?['price'] ?? cleanNum(buy))
          : cleanNum(numOf(_price.text) > 0 ? numOf(_price.text) : buy),
      'priceAt': _now(),
      'order': item?['order'] ?? _now(),
    });
    if (saved != null && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final store = widget.store;
    final lang = _lang(store);
    Widget hint(String text, {Key? key}) => Text(
      text,
      key: key,
      style: TextStyle(fontSize: 13, color: k.muted),
    );
    final children = <Widget>[
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Segmented<String>(label: tr(lang, 'type'), value: _type, options: [for (final kind in _kinds) SegmentOption(kind, tr(lang, 'pfKinds_$kind'))], onChanged: _setType),
      ),
      if (_coded)
        KaskuField(
          label: tr(lang, 'pfSymbol'),
          hint: tr(lang, 'pfSymbolHint_$_type'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('pfSymbol'),
                controller: _symbol,
                maxLength: 40,
                autofocus: widget.item == null,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: _search,
                style: TextStyle(fontSize: 14, color: k.text),
                decoration: kaskuInput(context),
              ),
              if (_list.isNotEmpty || _status != 'idle')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: KaskuCard(
                    margin: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final x in _list)
                          InkWell(
                            key: Key('listing-${x.symbol}'),
                            onTap: () => _pick(x),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Text(
                                    x.symbol,
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: k.text),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      x.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13, color: k.body),
                                    ),
                                  ),
                                  if (x.exchange.isNotEmpty) Text(x.exchange, style: TextStyle(fontSize: 12, color: k.muted)),
                                ],
                              ),
                            ),
                          ),
                        if (_list.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: hint(
                              tr(lang, switch (_status) {
                                'loading' => 'pfSearching',
                                'empty' => 'pfSearchNone',
                                _ => 'pfSearchFailed',
                              }),
                              key: const Key('pfSearchStatus'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (_type == 'emas')
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(lang, 'pfGold'),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: k.text),
                  ),
                  hint(tr(lang, 'pfGoldHint')),
                ],
              ),
            ),
            KaskuSwitch(key: const Key('pfGold'), value: _gold, onChanged: (v) => setState(() => _gold = v)),
          ],
        ),
      KaskuField(
        label: tr(lang, _auto ? 'pfNameOptional' : 'pfName'),
        hint: _coded ? tr(lang, 'pfNameAuto') : tr(lang, 'pfNameHint_$_type'),
        child: KaskuInput(key: const Key('pfName'), controller: _name, maxLength: 40, autofocus: widget.item == null && !_coded),
      ),
      KaskuField(
        label: tr(lang, 'pfUnits_$_type'),
        child: KaskuInput(key: const Key('pfUnits'), controller: _units, number: true, hint: '0'),
      ),
      KaskuField(
        label: tr(lang, 'pfBuy').replaceAll('{cur}', _base(store)),
        child: KaskuInput(key: const Key('pfBuy'), controller: _buy, number: true, hint: '0', onChanged: (_) => setState(() {})),
      ),
      if (!_auto)
        KaskuField(
          label: tr(lang, 'pfPrice'),
          hint: tr(lang, 'pfPriceHint'),
          child: KaskuInput(key: const Key('pfPrice'), controller: _price, number: true, hint: _buy.text.isEmpty ? '0' : _buy.text),
        ),
      if (_auto) hint(tr(lang, 'pfAutoPrice')),
      if (_busy) hint(tr(lang, 'pfChecking'), key: const Key('pfChecking')),
      if (_err.isNotEmpty) FormError(_err, key: const Key('toolError')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 16), c],
        ],
      ),
    );
  }
}
