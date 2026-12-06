// Budgets, goals, debts, recurring transactions and auto-category rules: a port of src/Money.jsx with
// the same records, checks and wording. Each page lists its records; Tambah or a tap opens the
// editor in a sheet.
import 'package:material_ui/material_ui.dart';

import '../data/expr.dart' show cleanNum, numText;
import '../data/logic.dart';
import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/segmented.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart';
import '../widgets/account_stack.dart' show hexColor;
import '../widgets/bill_rows.dart' show KaskuCard;
import '../widgets/ledger_parts.dart' show ProgressBar;

String _lang(RecordStore s) => '${s.settings['lang'] ?? 'id'}';
String _base(RecordStore s) => '${s.settings['currency'] ?? 'IDR'}';
String _book(RecordStore s) => '${s.settings['bookId'] ?? 'book-default'}';
int _now() => DateTime.now().millisecondsSinceEpoch;

/// [ms]'s day at [hour] (fromDateInput(toDateInput(ms), hour) on the web).
int _at(int ms, int hour) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return DateTime(d.year, d.month, d.day, hour).millisecondsSinceEpoch;
}

/// A page that redraws with the store.
Widget _live(RecordStore store, Widget Function(BuildContext, String lang) build) => ListenableBuilder(listenable: store, builder: (context, _) => build(context, _lang(store)));

/// Opens an editor in a sheet whose head holds Hapus (when [onDelete] is given) and Simpan (or
/// [saveLabel]), both wired to the editor's state through [key].
Future<void> _editor<S extends State>(
  BuildContext context,
  RecordStore store, {
  required String title,
  required GlobalKey<S> key,
  required Widget child,
  required void Function(S) onSave,
  void Function(S)? onDelete,
  bool full = false,
  String? saveLabel,
}) {
  final lang = _lang(store);
  void run(void Function(S) f) {
    final s = key.currentState;
    if (s != null) f(s);
  }

  return showKaskuSheet<void>(
    context,
    title: title,
    full: full,
    lang: lang,
    actions: [
      if (onDelete != null) deleteAction(lang, () => run(onDelete), key: const Key('toolDelete')),
      if (saveLabel == null)
        saveAction(lang, () => run(onSave), key: const Key('toolSave'))
      else
        Builder(
          builder: (context) => TextButton(
            key: const Key('toolSave'),
            style: TextButton.styleFrom(
              foregroundColor: KaskuTokens.of(context).text,
              textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w600),
            ),
            onPressed: () => run(onSave),
            child: Text(saveLabel),
          ),
        ),
    ],
    child: child,
  );
}

/// The form inside an editor sheet: fields with room between them.
class _Form extends StatelessWidget {
  const _Form({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 16), c],
      ],
    ),
  );
}

/// A tall list row: an optional icon, then lines (.row.tall), and an optional trailing widget.
class _TallRow extends StatelessWidget {
  const _TallRow({super.key, this.icon, required this.lines, this.onTap, this.trailing});
  final Widget? icon, trailing;
  final List<Widget> lines;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, l) in lines.indexed) ...[if (i > 0) const SizedBox(height: 6), l],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    ),
  );
}

Widget _catIcon(BuildContext context, Rec? c, {String fallback = 'grid'}) =>
    CatIcon(c?['icon'] as String? ?? fallback, color: hexColor(c?['color'] as String?) ?? KaskuTokens.of(context).muted, size: 36);

// ---------- budgets ----------

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => _live(store, (context, lang) {
    final k = KaskuTokens.of(context);
    final records = store.records;
    final base = _base(store);
    String money(num v) => formatMoney(v, base, lang);
    final list = live(records, 'budget').where((b) => b['bookId'] == _book(store)).toList();
    return ToolPage(
      title: tr(lang, 'budget'),
      sub: tr(lang, 'budgetSub'),
      lang: lang,
      onAdd: () => showBudgetEditor(context, store),
      children: [
        if (list.isEmpty)
          EmptyState(icon: 'target', title: tr(lang, 'budgetEmpty'), hint: tr(lang, 'budgetEmptyHint'))
        else
          ListCard(
            children: [
              for (final b in list)
                () {
                  final (:spent, :start, :end) = budgetSpent(b, records, store.settings, _now());
                  final c = records[b['categoryId']];
                  final amount = (b['amount'] as num?) ?? 0;
                  final left = amount - spent;
                  return _TallRow(
                    key: Key('budget-${b['id']}'),
                    onTap: () => showBudgetEditor(context, store, item: b),
                    icon: c == null ? _catIcon(context, null, fallback: 'target') : _catIcon(context, c),
                    lines: [
                      SplitLine(left: c == null ? tr(lang, 'allCategories') : nameOf(c, lang), right: Text('${money(spent)} / ${money(amount)}')),
                      ProgressBar(value: spent, max: amount.toDouble(), over: left < 0),
                      SplitLine(
                        sub: true,
                        left: '${tr(lang, 'periods_${b['period'] ?? 'month'}')} · ${fmtDate(start, lang)} – ${fmtDate(end - 1, lang)}',
                        right: Text(left < 0 ? '${tr(lang, 'overBudget')} ${money(-left)}' : '${tr(lang, 'budgetLeft')} ${money(left)}'),
                        rightColor: left < 0 ? k.expText : null,
                      ),
                    ],
                  );
                }(),
            ],
          ),
      ],
    );
  });
}

Future<void> showBudgetEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_BudgetEditorState>();
  return _editor<_BudgetEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'budgetNew' : 'budgetEdit'),
    key: key,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _BudgetEditor(key: key, store: store, item: item),
  );
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late String _cat = '${widget.item?['categoryId'] ?? ''}';
  late final _amount = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['amount'] as num?) ?? 0));
  late String _period = '${widget.item?['period'] ?? 'month'}';
  late int _start = ((widget.item?['start'] as num?) ?? _now()).toInt();
  late int _end = ((widget.item?['end'] as num?) ?? _now() + 29 * 86400000).toInt();
  String _err = '';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final store = widget.store;
    final lang = _lang(store);
    final n = numOf(_amount.text);
    if (!(n > 0)) return setState(() => _err = tr(lang, 'enterAmount'));
    final custom = _period == 'custom';
    if (custom && _at(_end, 0) < _at(_start, 0)) return setState(() => _err = tr(lang, 'badRange'));
    // One budget per category and period: saving the same pair again updates it.
    final book = _book(store);
    final same = custom ? null : live(store.records, 'budget').where((b) => b['bookId'] == book && '${b['categoryId'] ?? ''}' == _cat && '${b['period'] ?? 'month'}' == _period).firstOrNull;
    final id = widget.item?['id'] ?? same?['id'] ?? (_cat.isEmpty && _period == 'month' ? 'budget-$book' : newId());
    final saved = store.put({
      'id': id,
      'kind': 'budget',
      'bookId': book,
      'categoryId': _cat.isEmpty ? null : _cat,
      'amount': cleanNum(n),
      'period': _period,
      'deleted': false,
      'start': custom ? _at(_start, 0) : null,
      'end': custom ? _at(_end, 0) : null,
    });
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final lang = _lang(store);
    return _Form(
      children: [
        KaskuField(
          label: tr(lang, 'category'),
          child: CategorySelect(store: store, value: _cat, type: 'expense', all: tr(lang, 'allCategories'), onChanged: (v) => setState(() => _cat = v)),
        ),
        KaskuField(
          label: tr(lang, 'budgetAmount'),
          child: KaskuInput(key: const Key('budgetAmount'), controller: _amount, hint: '0', number: true, autofocus: widget.item == null),
        ),
        KaskuField(
          label: tr(lang, 'period'),
          child: Segmented<String>(
            label: tr(lang, 'period'),
            value: _period,
            options: [
              for (final p in ['week', 'month', 'year', 'custom']) SegmentOption(p, tr(lang, 'periods_$p')),
            ],
            onChanged: (v) => setState(() => _period = v),
          ),
        ),
        if (_period == 'custom')
          Row(
            children: [
              Expanded(
                child: KaskuField(
                  label: tr(lang, 'from'),
                  child: DateBox(key: const Key('budgetFrom'), value: _start, lang: lang, onChanged: (v) => setState(() => _start = v!)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KaskuField(
                  label: tr(lang, 'until'),
                  child: DateBox(key: const Key('budgetUntil'), value: _end, lang: lang, onChanged: (v) => setState(() => _end = v!)),
                ),
              ),
            ],
          ),
        FormError(_err, key: const Key('toolError')),
      ],
    );
  }
}

// ---------- goals ----------

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => _live(store, (context, lang) {
    final k = KaskuTokens.of(context);
    final records = store.records;
    final list = live(records, 'goal');
    return ToolPage(
      title: tr(lang, 'goals'),
      sub: tr(lang, 'goalsSub'),
      lang: lang,
      onAdd: () => showGoalEditor(context, store),
      children: [
        if (list.isEmpty)
          EmptyState(icon: 'flag', title: tr(lang, 'goalEmpty'), hint: tr(lang, 'goalEmptyHint'))
        else
          for (final g in list)
            () {
              final acc = records[g['accountId']];
              final cur = '${acc?['currency'] ?? _base(store)}';
              final saved = goalSaved(g, records, _base(store));
              final target = ((g['target'] as num?) ?? 0).toDouble();
              String fm(num v) => formatMoney(v, cur, lang);
              final done = saved >= target;
              final due = g['due'] as num?;
              return Padding(
                key: Key('goal-${g['id']}'),
                padding: const EdgeInsets.only(bottom: 12),
                child: KaskuCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SplitLine(left: '${g['name'] ?? ''}', right: Text('${fm(saved)} / ${fm(target)}'), rightKey: Key('goalSaved-${g['id']}')),
                        const SizedBox(height: 6),
                        ProgressBar(value: saved, max: target),
                        const SizedBox(height: 6),
                        SplitLine(
                          sub: true,
                          left: '${nameOf(acc, lang)}${due != null ? ' · ${tr(lang, 'goalDue')} ${fmtDate(due, lang)}' : ''}',
                          right: done
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    AppIcon('check', size: 12, color: k.muted),
                                    const SizedBox(width: 4),
                                    Text(tr(lang, 'goalReached')),
                                  ],
                                )
                              : Text('${tr(lang, 'goalLeft')} ${fm(target - saved)}'),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            KaskuButton(key: Key('deposit-${g['id']}'), label: tr(lang, 'goalDeposit'), onPressed: () => showGoalDeposit(context, store, g)),
                            KaskuButton(
                              key: Key('editGoal-${g['id']}'),
                              label: tr(lang, 'edit'),
                              primary: false,
                              onPressed: () => showGoalEditor(context, store, item: g),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }(),
      ],
    );
  });
}

Future<void> showGoalEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_GoalEditorState>();
  return _editor<_GoalEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'goalNew' : 'goalEdit'),
    key: key,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _GoalEditor(key: key, store: store, item: item),
  );
}

class _GoalEditor extends StatefulWidget {
  const _GoalEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _name = TextEditingController(text: '${widget.item?['name'] ?? ''}');
  late final _target = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['target'] as num?) ?? 0));
  late String? _acc = widget.item?['accountId'] as String? ?? live(widget.store.records, 'account').firstOrNull?['id'] as String?;
  late int? _due = (widget.item?['due'] as num?)?.toInt();
  String _err = '';

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save() {
    final lang = _lang(widget.store);
    if (_name.text.trim().isEmpty) return setState(() => _err = tr(lang, 'needName'));
    if (!(numOf(_target.text) > 0)) return setState(() => _err = tr(lang, 'enterAmount'));
    final saved = widget.store.put({
      'id': widget.item?['id'] ?? newId(),
      'kind': 'goal',
      'name': _name.text.trim(),
      'target': cleanNum(numOf(_target.text)),
      'accountId': _acc,
      'due': _due == null ? null : _at(_due!, 12),
      'order': widget.item?['order'] ?? _now(),
    });
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final lang = _lang(store);
    return _Form(
      children: [
        KaskuField(
          label: tr(lang, 'goalName'),
          child: KaskuInput(key: const Key('goalName'), controller: _name, maxLength: 40, autofocus: widget.item == null),
        ),
        KaskuField(
          label: tr(lang, 'goalTarget'),
          child: KaskuInput(key: const Key('goalTarget'), controller: _target, hint: '0', number: true),
        ),
        KaskuField(
          label: tr(lang, 'goalAccount'),
          hint: tr(lang, 'goalAccountHint'),
          child: AccountSelect(key: const Key('goalAccount'), store: store, value: _acc, onChanged: (v) => setState(() => _acc = v)),
        ),
        KaskuField(
          label: tr(lang, 'goalDue'),
          child: DateBox(key: const Key('goalDue'), value: _due, lang: lang, clearable: true, onChanged: (v) => setState(() => _due = v)),
        ),
        FormError(_err, key: const Key('toolError')),
      ],
    );
  }
}

Future<void> showGoalDeposit(BuildContext context, RecordStore store, Rec goal) {
  final key = GlobalKey<_GoalDepositState>();
  final lang = _lang(store);
  return _editor<_GoalDepositState>(
    context,
    store,
    title: '${tr(lang, 'goalDeposit')}: ${goal['name']}',
    key: key,
    saveLabel: tr(lang, 'goalDeposit'),
    onSave: (s) => s._save(),
    child: _GoalDeposit(key: key, store: store, goal: goal),
  );
}

class _GoalDeposit extends StatefulWidget {
  const _GoalDeposit({super.key, required this.store, required this.goal});
  final RecordStore store;
  final Rec goal;

  @override
  State<_GoalDeposit> createState() => _GoalDepositState();
}

class _GoalDepositState extends State<_GoalDeposit> {
  late final List<Rec> _sources = live(widget.store.records, 'account').where((a) => a['id'] != widget.goal['accountId']).toList();
  late String? _from = (_sources.where((a) => a['id'] == widget.store.settings['lastAccountId']).firstOrNull ?? _sources.firstOrNull)?['id'] as String?;
  final _amount = TextEditingController();
  String _err = '';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final store = widget.store;
    final lang = _lang(store);
    if (_from == null) return setState(() => _err = tr(lang, 'goalNeedSource'));
    if (!(numOf(_amount.text) > 0)) return setState(() => _err = tr(lang, 'enterAmount'));
    final now = _now();
    final saved = store.put({
      'id': newId(),
      'kind': 'bill',
      'type': 'transfer',
      'amount': cleanNum(numOf(_amount.text)),
      'note': '${tr(lang, 'goalDeposit')}: ${widget.goal['name']}',
      'time': now,
      'bookId': _book(store),
      'accountId': _from,
      'toAccountId': widget.goal['accountId'],
      'categoryId': null,
      'memberId': 'mem-me',
      'goalId': widget.goal['id'],
      'createdAt': now,
    });
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final store = widget.store;
    final lang = _lang(store);
    return _Form(
      children: [
        Text(tr(lang, 'goalDepositIntro').replaceAll('{acc}', nameOf(store.records[widget.goal['accountId']], lang)), style: TextStyle(fontSize: 14, color: k.body)),
        if (_sources.isNotEmpty)
          KaskuField(
            label: tr(lang, 'from'),
            child: AccountSelect(store: store, value: _from, exclude: widget.goal['accountId'] as String?, onChanged: (v) => setState(() => _from = v)),
          )
        else
          FormError(tr(lang, 'goalNeedSource')),
        KaskuField(
          label: tr(lang, 'amount'),
          child: KaskuInput(key: const Key('depositAmount'), controller: _amount, hint: '0', number: true, autofocus: true),
        ),
        FormError(_err, key: const Key('toolError')),
      ],
    );
  }
}

// ---------- debts ----------

class DebtsScreen extends StatelessWidget {
  const DebtsScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => _live(store, (context, lang) {
    final k = KaskuTokens.of(context);
    final base = _base(store);
    String money(num v) => formatMoney(v, base, lang);
    final list = live(store.records, 'debt')..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0));
    double sum(String dir) => list.where((d) => d['dir'] == dir).fold(0.0, (a, d) {
      final left = ((d['amount'] as num?) ?? 0) - debtPaid(d);
      return a + (left > 0 ? left : 0);
    });
    Widget stat(String label, String value, Key key, {bool last = false}) => Expanded(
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
                value,
                key: key,
                style: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: -0.32, fontWeight: FontWeight.w600, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      ),
    );
    List<Widget> group(String dir, String title) {
      final items = list.where((d) => d['dir'] == dir).toList();
      if (items.isEmpty) return const [];
      return [
        SecTitle(title),
        ListCard(
          children: [
            for (final d in items)
              () {
                final amount = ((d['amount'] as num?) ?? 0).toDouble();
                final paid = debtPaid(d);
                final left = amount - paid;
                final due = d['due'] as num?;
                final late = due != null && left > 0 && due < _now();
                final note = '${d['note'] ?? ''}';
                return _TallRow(
                  key: Key('debt-${d['id']}'),
                  onTap: () => showDebtEditor(context, store, item: d),
                  lines: [
                    SplitLine(left: '${d['person'] ?? ''}', right: Text(left > 0 ? money(left) : tr(lang, 'paidOff')), rightKey: Key('debtLeft-${d['id']}')),
                    ProgressBar(value: paid, max: amount),
                    SplitLine(
                      sub: true,
                      left: note.isNotEmpty ? note : fmtDate((d['time'] as num?) ?? 0, lang),
                      right: Text(due != null ? '${tr(lang, 'goalDue')} ${fmtDate(due, lang)}' : '${tr(lang, 'total')} ${money(amount)}'),
                      rightColor: late ? k.expText : null,
                    ),
                  ],
                );
              }(),
          ],
        ),
      ];
    }

    return ToolPage(
      title: tr(lang, 'debts'),
      sub: tr(lang, 'debtsSub'),
      lang: lang,
      onAdd: () => showDebtEditor(context, store),
      children: [
        if (list.isEmpty)
          EmptyState(icon: 'swapV', title: tr(lang, 'debtEmpty'), hint: tr(lang, 'debtEmptyHint'))
        else ...[
          KaskuCard(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [stat(tr(lang, 'debtOweSum'), money(sum('owe')), const Key('debtOweSum')), stat(tr(lang, 'debtLentSum'), money(sum('lent')), const Key('debtLentSum'), last: true)],
              ),
            ),
          ),
          ...group('owe', tr(lang, 'debtOwe')),
          ...group('lent', tr(lang, 'debtLent')),
        ],
      ],
    );
  });
}

Future<void> showDebtEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_DebtEditorState>();
  return _editor<_DebtEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'debtNew' : 'debtEdit'),
    key: key,
    full: true,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _DebtEditor(key: key, store: store, item: item),
  );
}

class _DebtEditor extends StatefulWidget {
  const _DebtEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_DebtEditor> createState() => _DebtEditorState();
}

class _DebtEditorState extends State<_DebtEditor> {
  late String _dir = '${widget.item?['dir'] ?? 'owe'}';
  late final _person = TextEditingController(text: '${widget.item?['person'] ?? ''}');
  late final _amount = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['amount'] as num?) ?? 0));
  late final _note = TextEditingController(text: '${widget.item?['note'] ?? ''}');
  late int? _due = (widget.item?['due'] as num?)?.toInt();
  final _pay = TextEditingController();
  String _err = '';

  double get _left => widget.item == null ? 0 : ((widget.item!['amount'] as num?) ?? 0) - debtPaid(widget.item!);

  @override
  void dispose() {
    for (final c in [_person, _amount, _note, _pay]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final lang = _lang(widget.store);
    if (_person.text.trim().isEmpty) return setState(() => _err = tr(lang, 'needName'));
    if (!(numOf(_amount.text) > 0)) return setState(() => _err = tr(lang, 'enterAmount'));
    final item = widget.item;
    final saved = widget.store.put({
      'id': item?['id'] ?? newId(),
      'kind': 'debt',
      'dir': _dir,
      'person': _person.text.trim(),
      'amount': cleanNum(numOf(_amount.text)),
      'note': _note.text.trim(),
      'due': _due == null ? null : _at(_due!, 12),
      'time': item?['time'] ?? _now(),
      'payments': item?['payments'] ?? const [],
    });
    if (saved != null) Navigator.of(context).pop();
  }

  /// Adds a payment of [v], at most what is left.
  void _addPay(double v) {
    final n = v < _left ? v : _left;
    if (!(n > 0)) return;
    final item = widget.item!;
    final saved = widget.store.put({
      'id': item['id'],
      'payments': [
        ...((item['payments'] as List?) ?? const []),
        {'amount': cleanNum(n), 'time': _now()},
      ],
    });
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang(widget.store);
    final left = _left;
    return _Form(
      children: [
        Segmented<String>(
          label: tr(lang, 'debts'),
          value: _dir,
          options: [SegmentOption('owe', tr(lang, 'debtOwe')), SegmentOption('lent', tr(lang, 'debtLent'))],
          onChanged: (v) => setState(() => _dir = v),
        ),
        KaskuField(
          label: tr(lang, 'debtPerson'),
          child: KaskuInput(key: const Key('debtPerson'), controller: _person, maxLength: 40, autofocus: widget.item == null),
        ),
        KaskuField(
          label: tr(lang, 'amount'),
          child: KaskuInput(key: const Key('debtAmount'), controller: _amount, hint: '0', number: true),
        ),
        KaskuField(
          label: tr(lang, 'goalDue'),
          child: DateBox(key: const Key('debtDue'), value: _due, lang: lang, clearable: true, onChanged: (v) => setState(() => _due = v)),
        ),
        KaskuField(
          label: tr(lang, 'note'),
          child: KaskuInput(key: const Key('debtNote'), controller: _note, maxLength: 80),
        ),
        FormError(_err, key: const Key('toolError')),
        if (widget.item != null && left > 0)
          KaskuCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KaskuField(
                    label: tr(lang, 'debtPay'),
                    child: KaskuInput(key: const Key('debtPayAmount'), controller: _pay, hint: numText(left), number: true, onChanged: (_) => setState(() {})),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      KaskuButton(key: const Key('debtPay'), label: tr(lang, 'debtPay'), onPressed: numOf(_pay.text) > 0 ? () => _addPay(numOf(_pay.text)) : null),
                      KaskuButton(key: const Key('debtPayAll'), label: tr(lang, 'debtPayAll'), primary: false, onPressed: () => _addPay(left)),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------- recurring ----------

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => _live(store, (context, lang) {
    final k = KaskuTokens.of(context);
    final records = store.records;
    final list = live(records, 'recurring');
    return ToolPage(
      title: tr(lang, 'recurring'),
      sub: tr(lang, 'recSub'),
      lang: lang,
      onAdd: () => showRecurringEditor(context, store),
      children: [
        if (list.isEmpty)
          EmptyState(icon: 'repeat', title: tr(lang, 'recEmpty'), hint: tr(lang, 'recEmptyHint'))
        else
          ListCard(
            children: [
              for (final r in list)
                () {
                  final c = records[r['categoryId']];
                  final acc = records[r['accountId']];
                  final type = '${r['type']}';
                  final transfer = type == 'transfer';
                  final note = '${r['note'] ?? ''}';
                  final title = transfer ? '${nameOf(acc, lang)} → ${nameOf(records[r['toAccountId']], lang)}' : nameOf(c, lang);
                  final active = r['active'] == true;
                  final amount = formatMoney((r['amount'] as num?) ?? 0, '${acc?['currency'] ?? _base(store)}', lang);
                  return _TallRow(
                    key: Key('rec-${r['id']}'),
                    onTap: () => showRecurringEditor(context, store, item: r),
                    icon: transfer ? CatIcon('swap', color: k.muted, size: 36) : _catIcon(context, c),
                    lines: [
                      Text(
                        '$title${note.isNotEmpty ? ' · $note' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: k.text),
                      ),
                      Text(
                        '${tr(lang, 'freqs_${r['freq']}')} · ${active ? '${tr(lang, 'recNext')} ${fmtDate((r['next'] as num?) ?? 0, lang)}' : tr(lang, 'recPaused')}',
                        key: Key('recSub-${r['id']}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, height: 16 / 12, color: k.muted),
                      ),
                    ],
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 110),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${type == 'expense'
                                  ? '-'
                                  : type == 'income'
                                  ? '+'
                                  : ''}$amount',
                              style: TextStyle(fontSize: 14, color: type == 'income' ? k.incText : k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                          ),
                        ),
                        Semantics(
                          label: tr(lang, 'recActive'),
                          child: KaskuSwitch(
                            key: Key('recActive-${r['id']}'),
                            value: active,
                            onChanged: (on) {
                              final next = r['next'] as num?;
                              store.put({'id': r['id'], 'active': on, 'next': on && next != null ? nextAfter(next, r['freq'] as String?, (r['day'] as num?)?.toInt(), _now()) : next});
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }(),
            ],
          ),
      ],
    );
  });
}

Future<void> showRecurringEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_RecurringEditorState>();
  return _editor<_RecurringEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'recNew' : 'recEdit'),
    key: key,
    full: true,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _RecurringEditor(key: key, store: store, item: item),
  );
}

class _RecurringEditor extends StatefulWidget {
  const _RecurringEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<_RecurringEditor> {
  late final _accounts = live(widget.store.records, 'account');
  late String _type = '${widget.item?['type'] ?? 'expense'}';
  late final _amount = TextEditingController(text: widget.item == null ? '' : numText((widget.item!['amount'] as num?) ?? 0));
  late String _cat = '${widget.item?['categoryId'] ?? ''}';
  late String? _acc = widget.item?['accountId'] as String? ?? widget.store.settings['lastAccountId'] as String? ?? _accounts.firstOrNull?['id'] as String?;
  late String? _to = widget.item?['toAccountId'] as String? ?? _accounts.where((a) => a['id'] != _acc).firstOrNull?['id'] as String?;
  late final _note = TextEditingController(text: '${widget.item?['note'] ?? ''}');
  late String _freq = '${widget.item?['freq'] ?? 'monthly'}';
  late int _start = ((widget.item?['next'] as num?) ?? _now()).toInt();
  String _err = '';

  String get _catType => _type == 'income' ? 'income' : 'expense';

  /// The chosen category when it fits the type, else the type's first category.
  String? get _catOf {
    final records = widget.store.records;
    if (records[_cat]?['type'] == _catType) return _cat;
    return live(records, 'category').where((c) => c['type'] == _catType).firstOrNull?['id'] as String?;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final store = widget.store;
    final records = store.records;
    final lang = _lang(store);
    final base = _base(store);
    if (!(numOf(_amount.text) > 0)) return setState(() => _err = tr(lang, 'enterAmount'));
    final transfer = _type == 'transfer';
    if (transfer && (_to == null || records[_to] == null || records[_to]!['deleted'] == true)) return setState(() => _err = tr(lang, 'needToAccount'));
    if (transfer && _acc == _to) return setState(() => _err = tr(lang, 'sameAccount'));
    if (transfer) {
      final from = records[_acc]?['currency'] as String?, to = records[_to]?['currency'] as String?;
      final miss = [from, to].where((c) => !hasRate(records, c, base)).firstOrNull;
      if (miss != null && from != to) return setState(() => _err = tr(lang, 'needRate').replaceAll('{code}', miss));
    }
    final next = _at(_start, 9);
    final saved = store.put({
      'id': widget.item?['id'] ?? newId(),
      'kind': 'recurring',
      'type': _type,
      'amount': cleanNum(numOf(_amount.text)),
      'categoryId': transfer ? null : _catOf,
      'accountId': _acc,
      'toAccountId': transfer ? _to : null,
      'note': _note.text.trim(),
      'freq': _freq,
      'next': next,
      'day': DateTime.fromMillisecondsSinceEpoch(next).day,
      'bookId': _book(store),
      'active': widget.item?['active'] ?? true,
    });
    if (saved == null) return;
    runRecurring(store, _now());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final lang = _lang(store);
    final transfer = _type == 'transfer';
    return _Form(
      children: [
        Segmented<String>(
          label: tr(lang, 'type'),
          value: _type,
          options: [SegmentOption('expense', tr(lang, 'expShort')), SegmentOption('income', tr(lang, 'incShort')), SegmentOption('transfer', tr(lang, 'transfer'))],
          onChanged: (v) => setState(() => _type = v),
        ),
        KaskuField(
          label: tr(lang, 'amount'),
          child: KaskuInput(key: const Key('recAmount'), controller: _amount, hint: '0', number: true, autofocus: widget.item == null),
        ),
        if (!transfer)
          KaskuField(
            label: tr(lang, 'category'),
            child: CategorySelect(store: store, value: _catOf, type: _catType, onChanged: (v) => setState(() => _cat = v)),
          ),
        KaskuField(
          label: tr(lang, transfer ? 'from' : 'account'),
          child: AccountSelect(key: const Key('recAccount'), store: store, value: _acc, onChanged: (v) => setState(() => _acc = v)),
        ),
        if (transfer)
          KaskuField(
            label: tr(lang, 'to'),
            child: AccountSelect(key: const Key('recTo'), store: store, title: tr(lang, 'to'), value: _to, onChanged: (v) => setState(() => _to = v)),
          ),
        KaskuField(
          label: tr(lang, 'note'),
          child: KaskuInput(key: const Key('recNote'), controller: _note, maxLength: 80),
        ),
        KaskuField(
          label: tr(lang, 'recFreq'),
          child: Segmented<String>(
            label: tr(lang, 'recFreq'),
            value: _freq,
            options: [
              for (final f in ['daily', 'weekly', 'monthly']) SegmentOption(f, tr(lang, 'freqs_$f')),
            ],
            onChanged: (v) => setState(() => _freq = v),
          ),
        ),
        KaskuField(
          label: tr(lang, widget.item != null ? 'recNext' : 'recStart'),
          hint: tr(lang, 'recStartHint'),
          child: DateBox(key: const Key('recStart'), value: _start, lang: lang, onChanged: (v) => setState(() => _start = v!)),
        ),
        FormError(_err, key: const Key('toolError')),
      ],
    );
  }
}

// ---------- auto-category rules ----------

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key, required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => _live(store, (context, lang) {
    final k = KaskuTokens.of(context);
    final records = store.records;
    final list = live(records, 'rule');
    return ToolPage(
      title: tr(lang, 'rules'),
      sub: tr(lang, 'rulesSub'),
      lang: lang,
      onAdd: () => showRuleEditor(context, store),
      children: [
        if (list.isEmpty)
          EmptyState(icon: 'filter', title: tr(lang, 'ruleEmpty'), hint: tr(lang, 'ruleEmptyHint'))
        else
          ListCard(
            children: [
              for (final r in list)
                () {
                  final c = records[r['categoryId']];
                  final ok = c != null && c['deleted'] != true;
                  return _TallRow(
                    key: Key('rule-${r['id']}'),
                    onTap: () => showRuleEditor(context, store, item: r),
                    icon: _catIcon(context, ok ? c : null),
                    trailing: AppIcon('chevR', size: 16, color: k.muted),
                    lines: [
                      Text(
                        '“${r['keyword']}”',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: k.text),
                      ),
                      Text(
                        ok ? '${tr(lang, '${c['type']}')} · ${nameOf(c, lang)}' : tr(lang, 'ruleNoCat'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, height: 16 / 12, color: k.muted),
                      ),
                    ],
                  );
                }(),
            ],
          ),
      ],
    );
  });
}

Future<void> showRuleEditor(BuildContext context, RecordStore store, {Rec? item}) {
  final key = GlobalKey<_RuleEditorState>();
  return _editor<_RuleEditorState>(
    context,
    store,
    title: tr(_lang(store), item == null ? 'ruleNew' : 'ruleEdit'),
    key: key,
    onSave: (s) => s._save(),
    onDelete: item == null ? null : (s) => removeAfterAsk(s.context, store, item['id'] as String, _lang(store)),
    child: _RuleEditor(key: key, store: store, item: item),
  );
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({super.key, required this.store, this.item});
  final RecordStore store;
  final Rec? item;

  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final _keyword = TextEditingController(text: '${widget.item?['keyword'] ?? ''}');
  late String? _cat = widget.item?['categoryId'] as String? ?? live(widget.store.records, 'category').firstOrNull?['id'] as String?;
  String _err = '';

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  void _save() {
    final lang = _lang(widget.store);
    if (_keyword.text.trim().length < 2) return setState(() => _err = tr(lang, 'ruleNeedKeyword'));
    final saved = widget.store.put({'id': widget.item?['id'] ?? newId(), 'kind': 'rule', 'keyword': _keyword.text.trim(), 'categoryId': _cat, 'order': widget.item?['order'] ?? _now()});
    if (saved != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final lang = _lang(store);
    return _Form(
      children: [
        KaskuField(
          label: tr(lang, 'ruleKeyword'),
          hint: tr(lang, 'ruleKeywordHint'),
          child: KaskuInput(key: const Key('ruleKeyword'), controller: _keyword, maxLength: 30, autofocus: widget.item == null),
        ),
        KaskuField(
          label: tr(lang, 'category'),
          child: CategorySelect(store: store, value: _cat, onChanged: (v) => setState(() => _cat = v)),
        ),
        FormError(_err, key: const Key('toolError')),
      ],
    );
  }
}
