import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';

/// Net assets and one card per account, stacked like a wallet: collapsed, each card shows only its
/// top strip (name and balance); a tap fans the stack out so every card is seen whole. The eye
/// button hides every amount here, and the choice stays on this device (settings.hideBalance).
class AccountStack extends StatefulWidget {
  const AccountStack({super.key, required this.store});
  final RecordStore store;

  @override
  State<AccountStack> createState() => _AccountStackState();
}

const _cardHeight = 132.0;
const _peek = 56.0;
const _gap = 12.0;
const _duration = Duration(milliseconds: 280);

class _AccountStackState extends State<AccountStack> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final records = widget.store.records;
    final settings = widget.store.settings;
    final lang = '${settings['lang'] ?? 'id'}';
    final base = '${settings['currency'] ?? 'IDR'}';
    final hidden = settings['hideBalance'] == true;
    final accounts = live(records, 'account');
    final bal = accountBalances(records, base);
    var net = 0.0;
    for (final a in accounts) {
      net += (bal[a['id']] ?? 0) * rateOf(records, a['currency'] as String?, base);
    }
    String money(num v, String currency) => hidden ? maskMoney(currency, lang) : formatMoney(v, currency, lang);

    final step = _open ? _cardHeight + _gap : _peek;
    final height = accounts.isEmpty ? 0.0 : step * (accounts.length - 1) + _cardHeight;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(lang, 'netAsset'), style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(money(net, base),
                  key: const Key('netAsset'),
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
          IconButton(
            key: const Key('toggleBalance'),
            tooltip: tr(lang, hidden ? 'showBalance' : 'hideBalance'),
            icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => widget.store.setSettings({'hideBalance': !hidden}),
          ),
        ]),
        const SizedBox(height: 12),
        AnimatedContainer(
          duration: _duration,
          curve: Curves.easeOutCubic,
          height: height,
          child: Stack(clipBehavior: Clip.none, children: [
            for (var i = 0; i < accounts.length; i++)
              AnimatedPositioned(
                key: ValueKey(accounts[i]['id']),
                duration: _duration,
                curve: Curves.easeOutCubic,
                top: step * i,
                left: 0,
                right: 0,
                height: _cardHeight,
                child: _AccountCard(
                  account: accounts[i],
                  balance: money(bal[accounts[i]['id']] ?? 0, (accounts[i]['currency'] as String?) ?? base),
                  lang: lang,
                  onTap: () => setState(() => _open = !_open),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.balance, required this.lang, required this.onTap});
  final Rec account;
  final String balance, lang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = hexColor(account['color'] as String?) ?? theme.colorScheme.primary;
    final ink = color.computeLuminance() > 0.55 ? const Color(0xff171717) : Colors.white;
    final type = '${account['type'] ?? 'other'}';
    final name = nameOf(account, lang);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color, Color.lerp(color, Colors.black, 0.25)!],
          ),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, -2))],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Everything a collapsed card shows sits in this first row.
              Row(children: [
                Expanded(child: Text(name, style: theme.textTheme.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 12),
                Text(balance, style: theme.textTheme.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
              const Spacer(),
              Row(children: [
                Icon(_typeIcon[type] ?? Icons.account_balance_outlined, color: ink.withValues(alpha: 0.85), size: 22),
                const SizedBox(width: 8),
                // The starter accounts are named after their type; the label would only repeat it.
                Expanded(child: Text(tr(lang, 'type_$type') == name ? '' : tr(lang, 'type_$type'), style: theme.textTheme.bodySmall?.copyWith(color: ink.withValues(alpha: 0.85)))),
                Text('${account['currency'] ?? ''}', style: theme.textTheme.labelMedium?.copyWith(color: ink.withValues(alpha: 0.85), letterSpacing: 1)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

const _typeIcon = {
  'cash': Icons.payments_outlined,
  'debit': Icons.credit_card,
  'credit': Icons.credit_score_outlined,
  'ewallet': Icons.account_balance_wallet_outlined,
  'invest': Icons.trending_up,
  'receivable': Icons.call_received,
  'payable': Icons.receipt_long_outlined,
  'other': Icons.account_balance_outlined,
};

Color? hexColor(String? s) {
  if (s == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(0xff000000 | int.parse(s.substring(1), radix: 16));
}
