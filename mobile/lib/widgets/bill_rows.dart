import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/store.dart';
import '../ui/icons.dart';
import 'account_stack.dart' show hexColor;

/// Transactions grouped under a heading per day, in the order given (newest first in practice).
/// [account] is set on an account's own page: a transfer into it then shows as money in (+) and a
/// transfer out of it as money out (-).
List<Widget> billRows(List<Rec> bills, Map<String, Rec> records, {required String lang, required String base, required bool hidden, String? account}) {
  final dayFmt = DateFormat('EEEE, d MMMM yyyy', lang == 'id' ? 'id_ID' : 'en_US');
  final out = <Widget>[];
  String? lastDay;
  for (final b in bills) {
    final day = dayFmt.format(DateTime.fromMillisecondsSinceEpoch(((b['time'] as num?) ?? 0).toInt()));
    if (day != lastDay) {
      lastDay = day;
      out.add(Builder(builder: (context) {
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(day, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        );
      }));
    }
    out.add(BillRow(bill: b, records: records, lang: lang, base: base, hidden: hidden, account: account));
  }
  return out;
}

class BillRow extends StatelessWidget {
  const BillRow({super.key, required this.bill, required this.records, required this.lang, required this.base, required this.hidden, this.account});
  final Rec bill;
  final Map<String, Rec> records;
  final String lang, base;

  /// The wallet's eye is closed: the amount is masked like every balance.
  final bool hidden;

  /// The account whose page this row is on, if any (see [billRows]).
  final String? account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = bill['type'];
    final from = records[bill['accountId']];
    final category = records[bill['categoryId']];
    final title = type == 'transfer' ? '${nameOf(from, lang)} → ${nameOf(records[bill['toAccountId']], lang)}' : nameOf(category, lang);
    final note = '${bill['note'] ?? ''}'.trim();
    final currency = (from?['currency'] as String?) ?? base;
    final amount = hidden ? maskMoney(currency, lang) : formatMoney((bill['amount'] as num?) ?? 0, currency, lang);
    final incoming = type == 'income' || (type == 'transfer' && account != null && bill['toAccountId'] == account);
    final outgoing = type == 'transfer' && account != null && bill['accountId'] == account;
    final color = hexColor(category?['color'] as String?) ?? theme.colorScheme.outline;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        // The category's icon; a bank or e-wallet logo on the account sits in its corner, as on the web.
        SizedBox(
          width: 40,
          height: 40,
          child: Stack(clipBehavior: Clip.none, children: [
            CatIcon(type == 'transfer' ? 'swap' : category?['icon'] as String? ?? categoryIcons[bill['categoryId']], color: type == 'transfer' ? const Color(0xff888888) : color, size: 40),
            if (isBrand(from?['icon'] as String?))
              Positioned(
                right: -4,
                bottom: -4,
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2)),
                  child: CatIcon(from!['icon'] as String, size: 18, radius: 6),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: theme.textTheme.bodyLarge, overflow: TextOverflow.ellipsis),
            if (note.isNotEmpty) Text(note, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant), overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 12),
        Text(incoming ? '+$amount' : outgoing ? '-$amount' : amount, style: theme.textTheme.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}
