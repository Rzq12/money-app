import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';

import '../data/money.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../screens/account_screen.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/sheet.dart';

/// Net assets and one card per account, stacked like a wallet with the same bounce as the web
/// (BounceCards, vertical): the cards pop in one after another, each a little tilted, and only the
/// top strip (name and balance) of each shows. A tap straightens a card and pushes the cards under
/// it down so it shows whole; a second tap opens the account (AccountScreen). The eye button hides every amount here,
/// and the choice stays on this device (settings.hideBalance). "Lihat semua kartu" lays the cards
/// out one under another instead, as CardStack on the web. Either way the stack folds back on a tap
/// outside it, a sideways swipe over the cards, or the back button. On the ledger the filter button
/// picks which cards show (settings.hiddenCards); the Dompet page always has them all.
class AccountStack extends StatefulWidget {
  const AccountStack({super.key, required this.store, this.summary = true, this.onOpenWallet});
  final RecordStore store;

  /// Shows the net assets and the eye above the cards (the ledger); the Dompet page has its own head.
  final bool summary;

  /// Tapping the net assets opens the Dompet page, as the link on the web's home does.
  final VoidCallback? onOpenWallet;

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
  bool _open = false;
  Offset? _awayFrom;
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _fold() {
    if (!mounted || (!_open && _picked == null)) return;
    setState(() {
      _open = false;
      _picked = null;
    });
  }

  /// Folds from inside the stack; from the middle of a tall one the page would end up somewhere below it.
  void _foldHere() {
    if (!_open && _picked == null) return;
    _fold();
    Scrollable.ensureVisible(context, duration: _duration, curve: Curves.easeOut, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  }

  void _pickCards(String lang) {
    _fold();
    showKaskuSheet<void>(
      context,
      title: tr(lang, 'pickCards'),
      lang: lang,
      child: _CardPicker(store: widget.store),
    );
  }

  /// Pop-in scale of card [i] of [n]: each card starts a little after the one before.
  Animation<double> _pop(int i, int n) {
    final start = n <= 1 ? 0.0 : 0.35 * i / (n - 1);
    return CurvedAnimation(
      parent: _intro,
      curve: Interval(start, (start + 0.65).clamp(0.0, 1.0), curve: Curves.easeOutBack),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final records = widget.store.records;
    final settings = widget.store.settings;
    final lang = '${settings['lang'] ?? 'id'}';
    final base = '${settings['currency'] ?? 'IDR'}';
    final hidden = settings['hideBalance'] == true;
    final all = live(records, 'account');
    final accounts = widget.summary ? shownCards(all, settings) : all;
    final bal = accountBalances(records, base);
    var net = 0.0;
    for (final a in all) {
      net += (bal[a['id']] ?? 0) * rateOf(records, a['currency'] as String?, base);
    }
    String money(num v, String currency) => hidden ? maskMoney(currency, lang) : formatMoney(v, currency, lang);

    final n = accounts.length;
    final picked = _picked != null && _picked! < n ? _picked : null;
    const push = _cardHeight - _peek + _gap;
    final pushed = picked != null && picked < n - 1;
    final height = n == 0
        ? 0.0
        : _open
        ? (_cardHeight + _gap) * (n - 1) + _cardHeight
        : _peek * (n - 1) + _cardHeight + (pushed ? push : 0);
    void openAccount(int i) {
      final id = accounts[i]['id']! as String;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AccountScreen(store: widget.store, accountId: id),
        ),
      );
    }

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.summary) ...[
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('openWallet'),
                    onTap: widget.onOpenWallet == null
                        ? null
                        : () {
                            _fold();
                            widget.onOpenWallet!();
                          },
                    borderRadius: BorderRadius.circular(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr(lang, 'netAsset'), style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 2),
                        Text(
                          money(net, base),
                          key: const Key('netAsset'),
                          style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(key: const Key('pickCards'), tooltip: tr(lang, 'pickCards'), icon: const AppIcon('filter', size: 20), onPressed: () => _pickCards(lang)),
                IconButton(
                  key: const Key('toggleBalance'),
                  tooltip: tr(lang, hidden ? 'showBalance' : 'hideBalance'),
                  icon: AppIcon(hidden ? 'eyeOff' : 'eye', size: 22),
                  onPressed: () => widget.store.setSettings({'hideBalance': !hidden}),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _foldHere, // the gaps between the cards
            onHorizontalDragEnd: (_) => _foldHere(),
            child: AnimatedContainer(
              duration: _duration,
              curve: _bounce,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < n; i++)
                    AnimatedPositioned(
                      key: ValueKey(accounts[i]['id']),
                      duration: _duration,
                      curve: _bounce,
                      top: _open ? (_cardHeight + _gap) * i : _peek * i + (picked != null && i > picked ? push : 0) - (i == picked ? 3 : 0),
                      left: 4,
                      right: 4,
                      height: _cardHeight,
                      child: ScaleTransition(
                        scale: _pop(i, n),
                        child: AnimatedRotation(
                          duration: _duration,
                          curve: _bounce,
                          turns: _open || i == picked || n == 1 ? 0 : _maxTilt * _tilt[i % _tilt.length] / 360,
                          child: AnimatedScale(
                            duration: _duration,
                            curve: _bounce,
                            scale: !_open && i == picked ? 1.02 : 1,
                            child: _AccountCard(
                              account: accounts[i],
                              balance: money(bal[accounts[i]['id']] ?? 0, (accounts[i]['currency'] as String?) ?? base),
                              lang: lang,
                              onTap: () {
                                if (!_open && _picked != i) return setState(() => _picked = i);
                                openAccount(i);
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (n == 0 && all.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(key: const Key('noCards'), onPressed: () => _pickCards(lang), child: Text(tr(lang, 'noCards'))),
            ),
          if (n > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                expanded: _open,
                child: TextButton.icon(
                  key: const Key('stackToggle'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
                  ),
                  onPressed: () {
                    if (_open) return _foldHere();
                    setState(() {
                      _open = true;
                      _picked = null;
                    });
                  },
                  icon: AnimatedRotation(turns: _open ? 0.5 : 0, duration: _duration ~/ 2, child: const AppIcon('chevD', size: 16)),
                  label: Text(tr(lang, _open ? 'stackClose' : 'stackOpen')),
                ),
              ),
            ),
        ],
      ),
    );
    return PopScope(
      canPop: !_open && picked == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _fold();
      },
      // A scroll that starts outside is not a tap, and taps on a page or sheet above are not about the cards.
      child: TapRegion(
        onTapOutside: (e) => _awayFrom = e.position,
        onTapUpOutside: (e) {
          final from = _awayFrom;
          _awayFrom = null;
          if (from != null && (e.position - from).distance < kTouchSlop && (ModalRoute.of(context)?.isCurrent ?? true)) _fold();
        },
        child: content,
      ),
    );
  }
}

/// The account cards the ledger shows (shownCards in src/store.js). The choice names the hidden ones,
/// so a new account shows up by itself, and like the eye it stays on this device.
List<Rec> shownCards(List<Rec> accounts, Map<String, Object?> settings) {
  final hidden = settings['hiddenCards'] as List? ?? const [];
  return [
    for (final a in accounts)
      if (!hidden.contains(a['id'])) a,
  ];
}

/// One switch per account, as CardPicker in src/Wallet.jsx.
class _CardPicker extends StatelessWidget {
  const _CardPicker({required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final theme = Theme.of(context);
      final lang = '${store.settings['lang'] ?? 'id'}';
      final hidden = [...store.settings['hiddenCards'] as List? ?? const []];
      void set(Object? id, bool on) => store.setSettings({
        'hiddenCards': on
            ? [
                for (final x in hidden)
                  if (x != id) x,
              ]
            : [...hidden, id],
      });
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(tr(lang, 'pickCardsHint'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          ListCard(
            children: [
              for (final a in live(store.records, 'account'))
                MergeSemantics(
                  child: InkWell(
                    onTap: () => set(a['id'], hidden.contains(a['id'])),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          CatIcon(accountIcon(a), color: hexColor(a['color'] as String?) ?? theme.colorScheme.primary, size: 32),
                          const SizedBox(width: 12),
                          Expanded(child: Text(nameOf(a, lang), style: theme.textTheme.bodyMedium)),
                          const SizedBox(width: 12),
                          KaskuSwitch(key: Key('card-${a['id']}'), value: !hidden.contains(a['id']), onChanged: (v) => set(a['id'], v)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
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
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, Color.lerp(color, Colors.black, 0.25)!]),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, -2))],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Everything a collapsed card shows sits in this first row.
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // A very long balance shrinks to fit instead of pushing past the card.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          balance,
                          style: theme.textTheme.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    CatIcon(accountIcon(account), color: Colors.white, size: 32, iconColor: ink),
                    const SizedBox(width: 8),
                    // The starter accounts are named after their type; the label would only repeat it.
                    Expanded(
                      child: Text(tr(lang, 'type_$type') == name ? '' : tr(lang, 'type_$type'), style: theme.textTheme.bodySmall?.copyWith(color: ink.withValues(alpha: 0.85))),
                    ),
                    Text('${account['currency'] ?? ''}', style: theme.textTheme.labelMedium?.copyWith(color: ink.withValues(alpha: 0.85), letterSpacing: 1)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The account's own icon or logo, else the default for its type (DEFAULT_ICONS.walletTypes).
String accountIcon(Rec account) {
  final own = account['icon'] as String?;
  if (own != null && own.isNotEmpty) return own;
  return walletTypeIcons['${account['type']}'] ?? walletTypeIcons['other']!;
}

Color? hexColor(String? s) {
  if (s == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(0xff000000 | int.parse(s.substring(1), radix: 16));
}
