import 'package:material_ui/material_ui.dart';

import '../data/logic.dart';
import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../ui/icons.dart';
import '../ui/tokens.dart';
import '../widgets/account_stack.dart';
import 'account_editor.dart';

/// Assets and debts across accounts in the main currency, as netOf in src/Wallet.jsx: each balance
/// converts at the saved rate; positive balances are assets, negative ones debt.
({double asset, double debt}) netOf(Map<String, Rec> records, String base) {
  final bal = accountBalances(records, base);
  var asset = 0.0, debt = 0.0;
  for (final a in live(records, 'account')) {
    final v = (bal[a['id']] ?? 0) * rateOf(records, a['currency'] as String?, base);
    if (v >= 0) {
      asset += v;
    } else {
      debt += -v;
    }
  }
  return (asset: asset, debt: debt);
}

/// The Dompet tab of Settings (Wallet in src/Wallet.jsx): net assets with the eye and the new
/// account button, assets and debt, a warning when a rate is missing, then the account cards.
class WalletPage extends StatelessWidget {
  const WalletPage({super.key, required this.store, this.onRates});
  final RecordStore store;

  /// Opens the currencies tab, from the missing-rates warning.
  final VoidCallback? onRates;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final records = store.records;
      final settings = store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final base = '${settings['currency'] ?? 'IDR'}';
      final hidden = settings['hideBalance'] == true;
      String money(num v) => hidden ? maskMoney(base, lang) : formatMoney(v, base, lang);
      final (:asset, :debt) = netOf(records, base);
      final missing = missingRates(records, base);
      final row = TextStyle(fontSize: 14, color: k.body);
      final strong = TextStyle(fontWeight: FontWeight.w500, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(lang, 'netAsset'),
                        style: TextStyle(fontSize: 13, height: 16 / 13, letterSpacing: -0.13, color: k.body),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('newAccount'),
                      style: FilledButton.styleFrom(
                        backgroundColor: k.primary,
                        foregroundColor: k.onPrimary,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                        textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
                      ),
                      onPressed: () => showAccountEditor(context, store),
                      icon: AppIcon('plus', size: 16, color: k.onPrimary),
                      label: Text(tr(lang, 'newAccount')),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          money(asset - debt),
                          key: const Key('walletNet'),
                          style: TextStyle(fontSize: 40, height: 44 / 40, fontWeight: FontWeight.w600, letterSpacing: -2, color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('toggleBalanceWallet'),
                      tooltip: tr(lang, hidden ? 'showBalance' : 'hideBalance'),
                      icon: AppIcon(hidden ? 'eyeOff' : 'eye', size: 22, color: k.text),
                      onPressed: () => store.setSettings({'hideBalance': !hidden}),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 24,
                  runSpacing: 4,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: row,
                        children: [
                          TextSpan(text: '${tr(lang, 'asset')}  '),
                          TextSpan(text: money(asset), style: strong),
                        ],
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        style: row,
                        children: [
                          TextSpan(text: '${tr(lang, 'debt')}  '),
                          TextSpan(text: money(debt), style: strong),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (missing.isNotEmpty)
            InkWell(
              key: const Key('ratesMissing'),
              onTap: onRates,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  tr(lang, 'ratesMissingWarn').replaceAll('{codes}', missing.join(', ')),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: k.expText, decoration: TextDecoration.underline, decorationColor: k.expText),
                ),
              ),
            ),
          AccountStack(store: store, summary: false),
        ],
      );
    },
  );
}
