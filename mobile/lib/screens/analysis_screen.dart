import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/money.dart';
import '../data/period.dart';
import '../data/report.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/period_nav.dart';
import '../ui/rows.dart';
import '../ui/segmented.dart';
import '../ui/tokens.dart';
import '../widgets/account_stack.dart' show hexColor;
import '../widgets/bill_rows.dart' show KaskuCard;
import '../widgets/month_summary.dart';

typedef _Money = String Function(num v, {bool compact});

/// The reports page, like src/Analysis.jsx: a week, month or year of expense or income, with the
/// total, daily average and count, the share as a donut, the trend as bars, and the share list by
/// category, account or member. Tapping a slice or a row highlights it in both; tapping it again
/// clears it. The AI summary of a month comes with Phase 4.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.store});
  final RecordStore store;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  PeriodUnit _unit = PeriodUnit.month;
  DateTime _anchor = DateTime.now();
  String _kind = 'expense';
  String _dim = 'category';
  bool _hasHi = false;
  String? _hi; // the highlighted slice's key (a bill without a category groups under null)

  void _toggle(String? key) => setState(() {
    if (_hasHi && _hi == key) {
      _hasHi = false;
    } else {
      _hasHi = true;
      _hi = key;
    }
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final records = widget.store.records;
      final settings = widget.store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final base = '${settings['currency'] ?? 'IDR'}';
      String money(num v, {bool compact = false}) => formatMoney(v, base, lang, compact: compact);
      final (s, e) = periodRange(_unit, _anchor, lang);
      final bills = reportBills(records, settings, _kind, s, e);
      final parts = reportParts(bills, records, base, _dim, lang);
      final total = parts.fold<double>(0, (a, p) => a + p.value);
      final days = reportDays(s, e, DateTime.now());
      final kindLabel = tr(lang, _kind == 'expense' ? 'expense' : 'income');
      final picked = _hasHi ? parts.where((p) => p.key == _hi).firstOrNull : null;
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                // The period switch moves under the title on a narrow phone.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        header: true,
                        child: Text(
                          tr(lang, 'analysis'),
                          style: TextStyle(fontSize: 24, height: 32 / 24, letterSpacing: -0.96, fontWeight: FontWeight.w600, color: k.text),
                        ),
                      ),
                    ),
                    Segmented<PeriodUnit>(
                      label: tr(lang, 'period'),
                      value: _unit,
                      options: [SegmentOption(PeriodUnit.week, tr(lang, 'week')), SegmentOption(PeriodUnit.month, tr(lang, 'month')), SegmentOption(PeriodUnit.year, tr(lang, 'year'))],
                      onChanged: (v) => setState(() => _unit = v),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PeriodNav(unit: _unit, anchor: _anchor, lang: lang, onChanged: (d) => setState(() => _anchor = d)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Segmented<String>(
                    label: tr(lang, 'type'),
                    value: _kind,
                    options: [SegmentOption('expense', tr(lang, 'expense')), SegmentOption('income', tr(lang, 'income'))],
                    onChanged: (v) => setState(() => _kind = v),
                  ),
                ),
              ),
              if (bills.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
                  child: Column(
                    children: [
                      AppIcon('analysis', size: 28, color: k.muted),
                      const SizedBox(height: 12),
                      Text(
                        tr(lang, 'noData').replaceAll('{kind}', kindLabel.toLowerCase()),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: k.text),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr(lang, 'noDataHint'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: k.body),
                      ),
                    ],
                  ),
                )
              else ...[
                KaskuCard(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      _Stat(
                        label: tr(lang, 'total'),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: total),
                          duration: motionOf(context, KaskuTokens.dur3),
                          curve: KaskuTokens.ease,
                          builder: (context, v, _) => Text(money(v), key: const Key('reportTotal')),
                        ),
                      ),
                      _Stat(
                        divider: true,
                        label: tr(lang, 'dailyAvg'),
                        child: Text(money(total / days), key: const Key('reportAvg')),
                      ),
                      _Stat(
                        divider: true,
                        label: tr(lang, 'count'),
                        child: Text('${bills.length}', key: const Key('reportCount')),
                      ),
                    ],
                  ),
                ),
                if (_unit == PeriodUnit.month && !(Ai.instance?.off ?? true)) MonthSummary(anchor: _anchor, lang: lang),
                SecTitle(tr(lang, 'share')),
                KaskuCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    child: Center(
                      child: _Donut(parts: parts, total: total, label: kindLabel, money: money, picked: picked, onTap: _toggle),
                    ),
                  ),
                ),
                SecTitle(tr(lang, 'trend')),
                KaskuCard(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 20, 12, 10),
                    child: _Trend(trend: reportTrend(bills, records, base, _unit, s, e, lang), kind: _kind, label: '${tr(lang, 'trend')}: $kindLabel'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Segmented<String>(
                      label: tr(lang, 'groupBy'),
                      value: _dim,
                      options: [SegmentOption('category', tr(lang, 'category')), SegmentOption('account', tr(lang, 'account')), SegmentOption('member', tr(lang, 'member'))],
                      onChanged: (v) => setState(() {
                        _dim = v;
                        _hasHi = false;
                      }),
                    ),
                  ),
                ),
                ListCard(
                  children: [for (final p in parts) _RankRow(part: p, total: total, money: money, dimmed: picked != null && picked != p, picked: picked == p, onTap: () => _toggle(p.key))],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.child, this.divider = false});
  final String label;
  final Widget child;

  /// A hairline on the left, between this figure and the one before.
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Expanded(
      child: Container(
        decoration: divider
            ? BoxDecoration(
                border: Border(left: BorderSide(color: k.line)),
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: -0.32, fontWeight: FontWeight.w600, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The share as a ring of slices with the total (or the picked slice) in the middle.
class _Donut extends StatelessWidget {
  const _Donut({required this.parts, required this.total, required this.label, required this.money, required this.picked, required this.onTap});
  final List<ReportPart> parts;
  final double total;
  final String label;
  final _Money money;
  final ReportPart? picked;
  final ValueChanged<String?> onTap;

  static const _size = 180.0;

  /// The slice under [pos] (in the 180px box), or null when the tap is off the ring.
  ReportPart? _hit(Offset pos) {
    final c = pos - const Offset(_size / 2, _size / 2);
    final r = c.distance * 200 / _size;
    if (r < 60 || r > 96 || total <= 0) return null;
    var a = math.atan2(c.dy, c.dx) + math.pi / 2;
    if (a < 0) a += 2 * math.pi;
    var off = 0.0;
    for (final p in parts) {
      off += p.value / total * 2 * math.pi;
      if (a <= off) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Semantics(
      label: '$label: ${money(total)}',
      image: true,
      child: GestureDetector(
        key: const Key('donut'),
        onTapUp: (d) {
          final p = _hit(d.localPosition);
          if (p != null) onTap(p.key);
        },
        child: SizedBox.square(
          dimension: _size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: motionOf(context, KaskuTokens.dur3),
            curve: KaskuTokens.ease,
            builder: (context, sweep, _) => CustomPaint(
              painter: _DonutPainter(parts: parts, total: total, picked: picked, track: k.track, sweep: sweep),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(
                        picked?.name ?? label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: k.body),
                      ),
                    ),
                    const SizedBox(height: 2),
                    // The centre counts to the new value (M21).
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: picked?.value ?? total),
                      duration: motionOf(context, KaskuTokens.dur3),
                      curve: KaskuTokens.ease,
                      builder: (context, v, _) => Text(
                        money(v, compact: true),
                        key: const Key('donutValue'),
                        style: TextStyle(fontSize: 22, letterSpacing: -0.88, fontWeight: FontWeight.w600, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.parts, required this.total, required this.picked, required this.track, required this.sweep});
  final List<ReportPart> parts;
  final double total, sweep;
  final ReportPart? picked;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    const center = Offset(100, 100);
    const r = 78.0;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = track,
    );
    if (total <= 0) return;
    var off = 0.0;
    for (final p in parts) {
      final len = p.value / total * 2 * math.pi * sweep;
      final on = p == picked;
      final color = hexColor(p.color) ?? const Color(0xff888888);
      // A 2px gap between slices, as strokeDasharray len - 2 on the web.
      canvas.drawArc(
        rect,
        -math.pi / 2 + off,
        math.max(len - 2 / r, 0.0001),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = on ? 18 : 14
          ..color = picked != null && !on ? color.withValues(alpha: 0.35) : color,
      );
      off += len;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.parts != parts || old.total != total || old.picked != picked || old.sweep != sweep || old.track != track;
}

/// The trend as bars from the bottom, a label under every bar (every fifth on long months).
class _Trend extends StatelessWidget {
  const _Trend({required this.trend, required this.kind, required this.label});
  final List<({String label, double v})> trend;
  final String kind, label;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final maxV = trend.fold<double>(1, (a, x) => math.max(a, x.v));
    final mono = TextStyle(fontFamily: 'GeistMono', fontSize: 10, height: 12 / 10, color: k.muted);
    return Semantics(
      label: label,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 160,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, x) in trend.indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: x.v / maxV),
                            duration: motionOf(context, const Duration(milliseconds: 350)),
                            curve: KaskuTokens.ease,
                            builder: (context, f, _) => FractionallySizedBox(
                              heightFactor: f,
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 20, minHeight: 2),
                                decoration: BoxDecoration(
                                  color: kind == 'income' ? k.inc : k.text,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 12,
                        child: OverflowBox(maxWidth: 40, child: Text(trend.length > 12 && i % 5 != 0 && i != trend.length - 1 ? '' : x.label, maxLines: 1, softWrap: false, style: mono)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One group in the share list: icon, name and count, amount, a bar of its share and the percent.
class _RankRow extends StatelessWidget {
  const _RankRow({required this.part, required this.total, required this.money, required this.dimmed, required this.picked, required this.onTap});
  final ReportPart part;
  final double total;
  final _Money money;
  final bool dimmed, picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final share = total <= 0 ? 0.0 : part.value / total;
    final color = hexColor(part.color) ?? const Color(0xff888888);
    return Semantics(
      selected: picked,
      child: InkWell(
        key: Key('rank-${part.key}'),
        onTap: onTap,
        child: AnimatedOpacity(
          duration: motionOf(context, KaskuTokens.dur1),
          opacity: dimmed ? 0.5 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                CatIcon(part.icon, color: color, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The amount takes up to 60% of the line and shrinks past that; the name fills the rest.
                      LayoutBuilder(
                        builder: (context, box) => Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: part.name,
                                      style: const TextStyle(fontWeight: FontWeight.w500),
                                    ),
                                    TextSpan(
                                      text: '  ${part.n}×',
                                      style: TextStyle(color: k.muted, fontSize: 12),
                                    ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: k.text),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  money(part.value),
                                  style: TextStyle(fontWeight: FontWeight.w500, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 6,
                          child: Stack(
                            children: [
                              Positioned.fill(child: ColoredBox(color: k.track)),
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: share),
                                duration: motionOf(context, KaskuTokens.dur3),
                                curve: KaskuTokens.ease,
                                builder: (context, f, _) => FractionallySizedBox(
                                  widthFactor: f,
                                  heightFactor: 1,
                                  child: ColoredBox(color: color),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${(share * 100).toStringAsFixed(1)}%',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontFamily: 'GeistMono', fontSize: 12, height: 16 / 12, color: k.body),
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
