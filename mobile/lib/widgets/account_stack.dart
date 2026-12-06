import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../screens/account_screen.dart';

/// Net assets and one card per account, stacked like a wallet with the same bounce as the web
/// (BounceCards, vertical): the cards pop in one after another, each a little tilted, and only the
/// top strip (name and balance) of each shows. A tap straightens a card and pushes the cards under
/// it down so it shows whole; a second tap opens the account (AccountScreen). The eye button hides every amount here,
/// and the choice stays on this device (settings.hideBalance).
class AccountStack extends StatefulWidget {
  const AccountStack({super.key, required this.store});
  final RecordStore store;

  @override
  State<AccountStack> createState() => _AccountStackState();
}

const _cardHeight = 132.0;
const _peek = 56.0;
const _gap = 12.0;
const _duration = Duration(milliseconds: 520);
// Overshoots a little and settles, like the spring on the web.
const _bounce = Curves.easeOutBack;
// Tilt of each card in degrees, the same pattern as BounceCards on the web.
const _tilt = [1.0, 0.5, -0.3, -1.0, 0.2, 0.75, -0.6, 0.35, -0.85, 0.1];
const _maxTilt = 1.5;

class _AccountStackState extends State<AccountStack> with SingleTickerProviderStateMixin {
  int? _picked;
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  /// Pop-in scale of card [i] of [n]: each card starts a little after the one before.
  Animation<double> _pop(int i, int n) {
    final start = n <= 1 ? 0.0 : 0.35 * i / (n - 1);
    return CurvedAnimation(parent: _intro, curve: Interval(start, (start + 0.65).clamp(0.0, 1.0), curve: Curves.easeOutBack));
  }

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

    final n = accounts.length;
    final picked = _picked != null && _picked! < n ? _picked : null;
    const push = _cardHeight - _peek + _gap;
    final pushed = picked != null && picked < n - 1;
    final height = n == 0 ? 0.0 : _peek * (n - 1) + _cardHeight + (pushed ? push : 0);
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
          curve: _bounce,
          height: height,
          child: Stack(clipBehavior: Clip.none, children: [
            for (var i = 0; i < n; i++)
              AnimatedPositioned(
                key: ValueKey(accounts[i]['id']),
                duration: _duration,
                curve: _bounce,
                top: _peek * i + (picked != null && i > picked ? push : 0) - (i == picked ? 3 : 0),
                left: 4,
                right: 4,
                height: _cardHeight,
                child: ScaleTransition(
                  scale: _pop(i, n),
                  child: AnimatedRotation(
                    duration: _duration,
                    curve: _bounce,
                    turns: i == picked || n == 1 ? 0 : _maxTilt * _tilt[i % _tilt.length] / 360,
                    child: AnimatedScale(
                      duration: _duration,
                      curve: _bounce,
                      scale: i == picked ? 1.02 : 1,
                      child: _AccountCard(
                        account: accounts[i],
                        balance: money(bal[accounts[i]['id']] ?? 0, (accounts[i]['currency'] as String?) ?? base),
                        lang: lang,
                        onTap: () {
                          if (_picked != i) return setState(() => _picked = i);
                          final id = accounts[i]['id']! as String;
                          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountScreen(store: widget.store, accountId: id)));
                        },
                      ),
                    ),
                  ),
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
                Icon(typeIcon(type), color: ink.withValues(alpha: 0.85), size: 22),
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

/// Icon for an account type (cash, debit, ...), with a bank for anything unknown.
IconData typeIcon(String type) => _typeIcons[type] ?? Icons.account_balance_outlined;

const _typeIcons = {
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
