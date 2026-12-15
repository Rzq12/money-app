import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/logic.dart';
import '../data/money.dart';
import '../data/period.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/period_nav.dart';
import '../ui/tokens.dart';
import 'bill_rows.dart';

/// Money in the main currency, masked while the wallet's eye is closed.
typedef MoneyText = String Function(num value, {bool whole, bool compact});

MoneyText moneyText(Map<String, Object?> settings) {
  final base = '${settings['currency'] ?? 'IDR'}', lang = '${settings['lang'] ?? 'id'}';
  final hidden = settings['hideBalance'] == true;
  return (v, {whole = false, compact = false}) => hidden ? maskMoney(base, lang) : formatMoney(v, base, lang, whole: whole, compact: compact);
}

/// The ledger's head, like .hero in src/Ledger.jsx: the month with its arrows and the search
/// button, the month's expense in large type, income and balance under it, and what is left of the
/// book's monthly budget with a bar.
class LedgerHero extends StatelessWidget {
  const LedgerHero({
    super.key,
    required this.anchor,
    required this.onAnchor,
    required this.onSearch,
    required this.exp,
    required this.inc,
    required this.budget,
    required this.lang,
    required this.money,
    this.trailing,
  });
  final DateTime anchor;
  final ValueChanged<DateTime> onAnchor;
  final VoidCallback onSearch;
  final double exp, inc;

  /// The main budget's amount and this month's spending against it, or null without a budget.
  final ({double amount, double spent})? budget;
  final String lang;
  final MoneyText money;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = KaskuTokens.of(context);
    final label = TextStyle(fontSize: 13, height: 16 / 13, letterSpacing: -0.13, color: t.body);
    final strong = TextStyle(fontWeight: FontWeight.w500, color: t.text, fontFeatures: const [FontFeature.tabularFigures()]);
    final left = budget == null ? 0.0 : budget!.amount - budget!.spent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            // No Spacer here: a Spacer would take half the free width and squeeze the month label.
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Transform.translate(
                  offset: const Offset(-8, 0),
                  child: PeriodNav(unit: PeriodUnit.month, anchor: anchor, onChanged: onAnchor, lang: lang),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: t.surface,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: t.ring, spreadRadius: 1)],
                ),
                child: IconButton(tooltip: tr(lang, 'search'), onPressed: onSearch, icon: const AppIcon('search', size: 18)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // The sync status shares the label's line, so the month row keeps room on small phones.
          Row(
            children: [
              Text(tr(lang, 'expense'), style: label),
              const Spacer(),
              if (trailing != null)
                Flexible(
                  child: Align(alignment: Alignment.centerRight, child: trailing),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            money(exp),
            key: const Key('heroExpense'),
            style: TextStyle(fontSize: 40, height: 44 / 40, fontWeight: FontWeight.w600, letterSpacing: -2, color: t.text, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 24,
            runSpacing: 4,
            children: [
              Text.rich(
                TextSpan(
                  style: TextStyle(color: t.body),
                  children: [
                    TextSpan(text: '${tr(lang, 'income')}  '),
                    TextSpan(text: money(inc), style: strong),
                  ],
                ),
              ),
              Text.rich(
                TextSpan(
                  style: TextStyle(color: t.body),
                  children: [
                    TextSpan(text: '${tr(lang, 'balance')}  '),
                    TextSpan(text: money(inc - exp), style: strong),
                  ],
                ),
              ),
            ],
          ),
          if (budget != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(KaskuTokens.rMd),
                boxShadow: [BoxShadow(color: t.ring, spreadRadius: 1)],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr(lang, left < 0 ? 'overBudget' : 'budgetLeft'), style: TextStyle(color: t.body)),
                      ),
                      Text(
                        money(left.abs()),
                        key: const Key('budgetLeft'),
                        style: strong.copyWith(color: left < 0 ? t.expText : t.text),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ProgressBar(value: budget!.spent, max: budget!.amount, over: left < 0),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A thin bar filled to value/max, red when over (Progress in src/ui.jsx).
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, required this.max, this.over = false});
  final double value, max;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final t = KaskuTokens.of(context);
    final pct = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    return Semantics(
      value: '${(pct * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: 6,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: t.track)),
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: pct),
                  duration: motionOf(context, KaskuTokens.dur3),
                  curve: KaskuTokens.ease,
                  builder: (context, p, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: p,
                    child: ColoredBox(color: over ? t.exp : t.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The weekly pulse card (WeeklyPulse in src/Ledger.jsx): today's and this week's expense, and a
/// bar per day with the same drawing rules (400×200 box, minimum bar 6, today fully opaque).
class WeeklyPulseCard extends StatelessWidget {
  const WeeklyPulseCard({super.key, required this.pulse, required this.lang, required this.money});
  final ({DateTime weekStart, List<double> vals, int todayIdx, double today, double week}) pulse;
  final String lang;
  final MoneyText money;

  @override
  Widget build(BuildContext context) {
    final t = KaskuTokens.of(context);
    final small = TextStyle(fontSize: 13, height: 16 / 13, color: t.onPrimary.withValues(alpha: 0.72));
    final big = TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: t.onPrimary, fontFeatures: const [FontFeature.tabularFigures()]);
    final fmt = DateFormat('EEEEE', lang == 'id' ? 'id_ID' : 'en_US');
    final labels = [for (var i = 0; i < 7; i++) fmt.format(DateTime(pulse.weekStart.year, pulse.weekStart.month, pulse.weekStart.day + i))];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(color: t.primary, borderRadius: BorderRadius.circular(KaskuTokens.rLg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tr(lang, 'today')} · ${tr(lang, 'expense')}', style: small),
                    Text(money(pulse.today, whole: true), key: const Key('pulseToday'), style: big),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tr(lang, 'thisWeek'), style: small),
                  Text(money(pulse.week, whole: true), key: const Key('pulseWeek'), style: big),
                ],
              ),
            ],
          ),
          Semantics(
            label: '${tr(lang, 'week')}: ${money(pulse.week, whole: true)}',
            child: AspectRatio(aspectRatio: 2, child: CustomPaint(painter: _PulsePainter(pulse.vals, pulse.todayIdx, labels, t.onPrimary))),
          ),
        ],
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.vals, this.todayIdx, this.labels, this.color);
  final List<double> vals;
  final int todayIdx;
  final List<String> labels;
  final Color color;

  // The original widget's geometry (PULSE in src/Ledger.jsx), in a 400×200 box.
  static const w = 400.0, h = 200.0, pad = 16.0, gap = 12.0, bottom = 30.0, minBar = 6.0, radius = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / w, size.height / h);
    final maxV = vals.fold<double>(1, (a, v) => v > a ? v : a);
    const baseY = h - bottom, usable = baseY - pad;
    final bw = (w - 2 * pad - 6 * gap) / 7;
    for (var i = 0; i < 7; i++) {
      final v = vals[i];
      final bh = (usable * (v / maxV)).clamp(minBar, usable);
      final x = pad + i * (bw + gap);
      final isToday = i == todayIdx;
      final a = v > 0 ? (isToday ? 1.0 : 0xcc / 255) : 0x26 / 255;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, baseY - bh, bw, bh), const Radius.circular(radius)), Paint()..color = color.withValues(alpha: a));
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: color.withValues(alpha: isToday ? 1 : 0.5),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + bw / 2 - tp.width / 2, h - 8 - tp.height * 0.8));
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.vals != vals || old.todayIdx != todayIdx || old.color != color || old.labels.join() != labels.join();
}

/// The month as a calendar (Calendar in src/Ledger.jsx): per-day income and expense in short form,
/// today marked, and the chosen day's transactions under the grid with a button to record one on it.
class LedgerCalendar extends StatefulWidget {
  const LedgerCalendar({super.key, required this.anchor, required this.bills, required this.records, required this.settings, required this.money, this.onOpen, this.onAddDay});
  final DateTime anchor;
  final List<Rec> bills;
  final Map<String, Rec> records;
  final Map<String, Object?> settings;
  final MoneyText money;

  /// Opens a bill in the editor.
  final ValueChanged<Rec>? onOpen;

  /// Records a new bill at noon of the chosen day.
  final ValueChanged<int>? onAddDay;

  @override
  State<LedgerCalendar> createState() => _LedgerCalendarState();
}

class _LedgerCalendarState extends State<LedgerCalendar> {
  int? _sel;

  @override
  void didUpdateWidget(LedgerCalendar old) {
    super.didUpdateWidget(old);
    if (old.anchor.year != widget.anchor.year || old.anchor.month != widget.anchor.month) _sel = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = KaskuTokens.of(context);
    final lang = '${widget.settings['lang'] ?? 'id'}', base = '${widget.settings['currency'] ?? 'IDR'}';
    final y = widget.anchor.year, m = widget.anchor.month;
    final days = DateTime(y, m + 1, 0).day;
    final fd = firstDayOfWeek(lang);
    final lead = (DateTime(y, m).weekday % 7 - fd + 7) % 7;
    final byDay = <int, List<Rec>>{};
    for (final b in widget.bills) {
      byDay.putIfAbsent(DateTime.fromMillisecondsSinceEpoch(((b['time'] as num?) ?? 0).toInt()).day, () => []).add(b);
    }
    final now = DateTime.now();
    final tiny = TextStyle(fontSize: 10, height: 12 / 10, fontFeatures: const [FontFeature.tabularFigures()], color: t.body);
    final cells = <Widget>[
      for (var i = 0; i < 7; i++)
        Center(
          child: Text(weekdayName(lang, i + fd), style: TextStyle(fontSize: 12, color: t.muted)),
        ),
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var n = 1; n <= days; n++)
        Builder(
          builder: (context) {
            final s = sumOf(byDay[n] ?? const [], widget.records, base);
            final isToday = now.year == y && now.month == m && now.day == n;
            final on = _sel == n;
            return Semantics(
              selected: on,
              button: true,
              child: InkWell(
                key: Key('cal-$n'),
                borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                onTap: () => setState(() => _sel = n),
                child: Container(
                  decoration: BoxDecoration(
                    color: on ? t.track : null,
                    borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                    border: on ? Border.all(color: t.ring) : null,
                  ),
                  padding: const EdgeInsets.fromLTRB(1, 6, 1, 4),
                  child: Column(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: isToday ? BoxDecoration(color: t.accent, shape: BoxShape.circle) : null,
                        child: Text(
                          '$n',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: isToday ? t.onAccent : t.text),
                        ),
                      ),
                      if (s.inc > 0)
                        FittedBox(
                          child: Text(widget.money(s.inc, compact: true), style: tiny.copyWith(color: t.incText)),
                        ),
                      if (s.exp > 0) FittedBox(child: Text(widget.money(s.exp, compact: true), style: tiny)),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
    ];
    final sel = _sel;
    final selBills = sel == null ? <Rec>[] : (byDay[sel] ?? <Rec>[]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaskuCard(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 2, crossAxisSpacing: 2, childAspectRatio: 0.66, children: cells),
          ),
        ),
        if (sel != null) ...[
          // The chosen day's head, as in the web's calendar: the day, its weekday and month, and Catat.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 26),
                  child: Text(
                    '$sel',
                    style: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: t.text),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        weekdayName(lang, DateTime(y, m, sel).weekday % 7),
                        style: TextStyle(fontSize: 13, height: 16 / 13, fontWeight: FontWeight.w500, color: t.text),
                      ),
                      Text(
                        '${monthName(lang, m).substring(0, 3)} $y',
                        style: TextStyle(fontSize: 12, height: 16 / 12, color: t.muted),
                      ),
                    ],
                  ),
                ),
                if (widget.onAddDay != null)
                  TextButton.icon(
                    key: const Key('addOnDay'),
                    style: TextButton.styleFrom(
                      foregroundColor: t.text,
                      textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
                    ),
                    onPressed: () => widget.onAddDay!(DateTime(y, m, sel, 12).millisecondsSinceEpoch),
                    icon: AppIcon('plus', size: 14, color: t.text),
                    label: Text(tr(lang, 'record')),
                  ),
              ],
            ),
          ),
          if (selBills.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                tr(lang, 'noBillDay'),
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted),
              ),
            )
          else
            KaskuCard(
              child: Column(
                children: [
                  for (final b in [...selBills]..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0)))
                    BillRow(bill: b, records: widget.records, lang: lang, base: base, hidden: widget.settings['hideBalance'] == true, onTap: widget.onOpen == null ? null : () => widget.onOpen!(b)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// The search sheet's body: a field and the matching transactions as a day list.
class LedgerSearch extends StatefulWidget {
  const LedgerSearch({super.key, required this.store, this.onOpen});
  final RecordStore store;

  /// Opens a result in the editor; the search sheet closes first, as on the web.
  final ValueChanged<Rec>? onOpen;

  @override
  State<LedgerSearch> createState() => _LedgerSearchState();
}

class _LedgerSearchState extends State<LedgerSearch> {
  String _q = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final t = KaskuTokens.of(context);
      final records = widget.store.records, settings = widget.store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final bookId = settings['bookId'] ?? 'book-default';
      final all = live(records, 'bill').where((b) => (b['bookId'] ?? 'book-default') == bookId);
      final results = searchBills(_q, all, records, lang);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('searchField'),
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: tr(lang, 'searchHint'),
                prefixIcon: const Padding(padding: EdgeInsets.all(12), child: AppIcon('search', size: 18)),
                filled: true,
                fillColor: t.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KaskuTokens.rMd),
                  borderSide: BorderSide(color: t.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KaskuTokens.rMd),
                  borderSide: BorderSide(color: t.line),
                ),
              ),
            ),
          ),
          if (_q.trim().isNotEmpty && results.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                tr(lang, 'noResult'),
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted),
              ),
            ),
          ...billRows(
            results,
            records,
            lang: lang,
            base: '${settings['currency'] ?? 'IDR'}',
            hidden: settings['hideBalance'] == true,
            onOpen: widget.onOpen == null
                ? null
                : (b) {
                    Navigator.of(context).pop();
                    widget.onOpen!(b);
                  },
          ),
        ],
      );
    },
  );
}
