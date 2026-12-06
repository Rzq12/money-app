import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../widgets/account_stack.dart' show accountIcon, hexColor;
import '../widgets/bill_rows.dart';
import 'account_editor.dart';
import 'bill_editor.dart';

/// One account: its balance on a card in the account's colour, then its latest 100 transactions
/// (every book, transfers in and out included), newest first, as AccountDetail in src/Wallet.jsx.
/// The eye in the app bar hides the amounts like the one on the ledger; a transaction opens in the editor.
/// Ubah opens the account editor; after a delete the screen closes.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.store, required this.accountId});
  final RecordStore store;
  final String accountId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final theme = Theme.of(context);
      final records = store.records;
      final settings = store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final base = '${settings['currency'] ?? 'IDR'}';
      final hidden = settings['hideBalance'] == true;
      final acc = records[accountId];
      // Deleted on another device while open: there is nothing left to show.
      if (acc == null || acc['deleted'] == true) {
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const AppIcon('chevL', size: 22)),
          ),
          body: Center(child: Text(tr(lang, 'noBillAcc'))),
        );
      }
      final currency = (acc['currency'] as String?) ?? base;
      final balance = accountBalances(records, base)[accountId] ?? 0;
      final bills = live(records, 'bill').where((b) => b['accountId'] == accountId || b['toAccountId'] == accountId).toList()
        ..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0));
      final color = hexColor(acc['color'] as String?) ?? theme.colorScheme.primary;
      final ink = color.computeLuminance() > 0.55 ? const Color(0xff171717) : Colors.white;
      final type = '${acc['type'] ?? 'other'}';
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: MaterialLocalizations.of(context).backButtonTooltip, onPressed: () => Navigator.of(context).maybePop(), icon: const AppIcon('chevL', size: 22)),
          title: Text(nameOf(acc, lang)),
          actions: [
            TextButton(
              key: const Key('editAccount'),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurface,
                textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w600),
              ),
              onPressed: () async {
                final nav = Navigator.of(context);
                if (await showAccountEditor(context, store, acc: acc)) nav.maybePop();
              },
              child: Text(tr(lang, 'edit')),
            ),
            IconButton(
              key: const Key('toggleBalanceDetail'),
              tooltip: tr(lang, hidden ? 'showBalance' : 'hideBalance'),
              icon: AppIcon(hidden ? 'eyeOff' : 'eye', size: 22),
              onPressed: () => store.setSettings({'hideBalance': !hidden}),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, Color.lerp(color, Colors.black, 0.25)!]),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(lang, 'balance'), style: theme.textTheme.labelLarge?.copyWith(color: ink.withValues(alpha: 0.75))),
                  const SizedBox(height: 4),
                  Text(
                    hidden ? maskMoney(currency, lang) : formatMoney(balance, currency, lang),
                    key: const Key('accountBalance'),
                    style: theme.textTheme.headlineMedium?.copyWith(color: ink, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      CatIcon(accountIcon(acc), color: Colors.white, size: 32, iconColor: ink),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(tr(lang, 'type_$type'), style: theme.textTheme.bodyMedium?.copyWith(color: ink.withValues(alpha: 0.85))),
                      ),
                      Text(currency, style: theme.textTheme.labelLarge?.copyWith(color: ink.withValues(alpha: 0.85), letterSpacing: 1)),
                    ],
                  ),
                ],
              ),
            ),
            if (bills.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  tr(lang, 'noBillAcc'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else
              ...billRows(
                bills.take(100).toList(),
                records,
                lang: lang,
                base: base,
                hidden: hidden,
                account: accountId,
                onOpen: (b) => showBillEditor(context, store, bill: b),
              ),
          ],
        ),
      );
    },
  );
}
