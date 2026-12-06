import 'package:material_ui/material_ui.dart';

import '../data/logic.dart';
import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/tokens.dart';
import 'account_stack.dart' show hexColor;

/// Transactions grouped by day, newest first, like DayList in src/Ledger.jsx: a heading with the
/// day number, "Hari ini" / "Kemarin" / the weekday over the month and year, and the day's income
/// and expense in the main currency; then the day's rows in a card.
/// [account] is set on an account's own page: a transfer into it then shows as money in (+) and a
/// transfer out of it as money out (-). Tapping a row calls [onOpen] with its bill.
List<Widget> billRows(List<Rec> bills, Map<String, Rec> records, {required String lang, required String base, required bool hidden, String? account, DateTime? now, ValueChanged<Rec>? onOpen}) {
  final sorted = [...bills]..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0));
  final groups = <String, List<Rec>>{};
  for (final b in sorted) {
    groups.putIfAbsent(dayKeyOf((b['time'] as num?) ?? 0), () => []).add(b);
  }
  final today = now ?? DateTime.now();
  final todayK = dayKeyOf(today.millisecondsSinceEpoch);
  final yK = dayKeyOf(DateTime(today.year, today.month, today.day - 1, 12).millisecondsSinceEpoch);
  String money(num v) => hidden ? maskMoney(base, lang) : formatMoney(v, base, lang);
  return [
    for (final MapEntry(key: k, value: list) in groups.entries)
      Builder(
        builder: (context) {
          final t = KaskuTokens.of(context);
          final d = DateTime.fromMillisecondsSinceEpoch(((list.first['time'] as num?) ?? 0).toInt());
          final s = sumOf(list, records, base);
          final small = TextStyle(fontSize: 12, height: 16 / 12, color: t.body, fontFeatures: const [FontFeature.tabularFigures()]);
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 26),
                        child: Text(
                          '${d.day}',
                          style: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: t.text, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            k == todayK
                                ? tr(lang, 'today')
                                : k == yK
                                ? tr(lang, 'yesterday')
                                : weekdayName(lang, d.weekday % 7),
                            style: TextStyle(fontSize: 13, height: 16 / 13, fontWeight: FontWeight.w500, color: t.text),
                          ),
                          Text(
                            '${monthName(lang, d.month).substring(0, 3)} ${d.year}',
                            style: TextStyle(fontSize: 12, height: 16 / 12, color: t.muted),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      // Day totals wrap under each other when a long amount does not fit beside the date.
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 12,
                          runSpacing: 2,
                          children: [
                            if (s.inc > 0) Text('${tr(lang, 'incShort')} ${money(s.inc)}', style: small.copyWith(color: t.incText)),
                            if (s.exp > 0) Text('${tr(lang, 'expShort')} ${money(s.exp)}', style: small),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                KaskuCard(
                  child: Column(
                    children: [for (final b in list) BillRow(bill: b, records: records, lang: lang, base: base, hidden: hidden, account: account, onTap: onOpen == null ? null : () => onOpen(b))],
                  ),
                ),
              ],
            ),
          );
        },
      ),
  ];
}

/// A white card on the page with the hairline ring, like .card on the web.
class KaskuCard extends StatelessWidget {
  const KaskuCard({super.key, required this.child, this.margin = const EdgeInsets.symmetric(horizontal: 16)});
  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final t = KaskuTokens.of(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(KaskuTokens.rLg),
        boxShadow: [
          BoxShadow(color: t.ring, spreadRadius: 1),
          const BoxShadow(color: Color(0x0a000000), blurRadius: 2, offset: Offset(0, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class BillRow extends StatelessWidget {
  const BillRow({super.key, required this.bill, required this.records, required this.lang, required this.base, required this.hidden, this.account, this.onTap});
  final Rec bill;
  final Map<String, Rec> records;
  final String lang, base;

  /// The wallet's eye is closed: the amount is masked like every balance.
  final bool hidden;

  /// The account whose page this row is on, if any (see [billRows]).
  final String? account;

  /// Opens the bill in the editor.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = bill['type'];
    final from = records[bill['accountId']];
    final category = records[bill['categoryId']];
    final title = type == 'transfer' ? '${nameOf(from, lang)} → ${nameOf(records[bill['toAccountId']], lang)}' : nameOf(category, lang);
    // The line under the title, as on the web: the time, the account (not for a transfer), the note
    // and the tags.
    final tm = DateTime.fromMillisecondsSinceEpoch(((bill['time'] as num?) ?? 0).toInt());
    String two(int n) => n.toString().padLeft(2, '0');
    final sub = [
      '${two(tm.hour)}:${two(tm.minute)}',
      if (type != 'transfer' && from != null) nameOf(from, lang),
      '${bill['note'] ?? ''}'.trim(),
      for (final t in (bill['tags'] as List?) ?? const []) '#$t',
    ].where((x) => x.isNotEmpty).join(' · ');
    final currency = (from?['currency'] as String?) ?? base;
    final amount = hidden ? maskMoney(currency, lang) : formatMoney((bill['amount'] as num?) ?? 0, currency, lang);
    final incoming = type == 'income' || (type == 'transfer' && account != null && bill['toAccountId'] == account);
    final outgoing = type == 'expense' || (type == 'transfer' && account != null && bill['accountId'] == account);
    final color = hexColor(category?['color'] as String?) ?? theme.colorScheme.outline;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // The category's icon; a bank or e-wallet logo on the account sits in its corner, as on the web.
            SizedBox(
              width: 40,
              height: 40,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CatIcon(type == 'transfer' ? 'swap' : category?['icon'] as String? ?? categoryIcons[bill['categoryId']], color: type == 'transfer' ? const Color(0xff888888) : color, size: 40),
                  if (isBrand(from?['icon'] as String?))
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
                        ),
                        child: CatIcon(from!['icon'] as String, size: 18, radius: 6),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyLarge, overflow: TextOverflow.ellipsis),
                  Text(
                    sub,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // A very long amount shrinks to fit instead of pushing the row off the screen.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  incoming
                      ? '+$amount'
                      : outgoing
                      ? '-$amount'
                      : amount,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: type == 'income'
                        ? KaskuTokens.of(context).incText
                        : type == 'transfer' && account == null
                        ? KaskuTokens.of(context).muted
                        : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
