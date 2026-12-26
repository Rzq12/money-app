import 'package:material_ui/material_ui.dart';

import '../data/notif_reader.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../sync/session.dart';
import '../sync/sync.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/tokens.dart';
import 'analysis_screen.dart';
import 'bill_editor.dart';
import 'chat_screen.dart';
import 'import_backup.dart';
import 'ledger_screen.dart';
import 'money_tools.dart';
import 'notif_screen.dart';
import 'settings_screen.dart';
import 'tools_screens.dart';

/// The signed-in app: the pages and the bottom navigation of src/App.jsx. Buku, Laporan, Catat (the
/// accent button, which opens the bill editor), Dompet (Settings on its Dompet tab) and Lainnya (the
/// Hub).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store, required this.engine, required this.auth});
  final RecordStore store;
  final SyncEngine engine;
  final Auth auth;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

enum _Tab { ledger, analysis, wallet, more }

class _HomeShellState extends State<HomeShell> {
  _Tab _tab = _Tab.ledger;

  // Each visit to Dompet opens Settings on its Dompet tab, as the web's link does.
  int _walletVisit = 0;

  void _go(_Tab t) => setState(() {
    if (t == _Tab.wallet && _tab != _Tab.wallet) _walletVisit++;
    _tab = t;
  });

  @override
  Widget build(BuildContext context) {
    final lang = '${widget.store.settings['lang'] ?? 'id'}';
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Every page keeps its state; the hidden ones are offstage and their animations paused.
          for (final (i, page) in [
            LedgerScreen(store: widget.store, engine: widget.engine, onOpenWallet: () => _go(_Tab.wallet)),
            AnalysisScreen(store: widget.store),
            SettingsScreen(key: ValueKey(_walletVisit), store: widget.store, engine: widget.engine, auth: widget.auth, initialTab: 'dompet'),
            HubScreen(store: widget.store, engine: widget.engine, auth: widget.auth),
          ].indexed)
            Offstage(
              offstage: i != _tab.index,
              child: TickerMode(enabled: i == _tab.index, child: page),
            ),
        ],
      ),
      bottomNavigationBar: _BottomNav(lang: lang, tab: _tab, onTab: _go, onRecord: () => showBillEditor(context, widget.store)),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.lang, required this.tab, required this.onTab, required this.onRecord});
  final String lang;
  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    // Slots: Buku, Laporan, Catat, Dompet, Lainnya. The marker sits over the active tab.
    const slots = 5;
    final slot = switch (tab) {
      _Tab.ledger => 0,
      _Tab.analysis => 1,
      _Tab.wallet => 3,
      _Tab.more => 4,
    };
    Widget item(_Tab t, String icon, String label) {
      final on = tab == t;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: label,
          child: InkWell(
            key: Key('nav-${t.name}'),
            borderRadius: BorderRadius.circular(KaskuTokens.rSm),
            onTap: () => onTab(t),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppIcon(icon, size: 22, color: on ? k.text : k.muted),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      style: TextStyle(fontSize: 11, height: 14 / 11, letterSpacing: 0, color: on ? k.text : k.muted, fontWeight: on ? FontWeight.w500 : null),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(top: BorderSide(color: k.ring)),
      ),
      padding: EdgeInsets.fromLTRB(4, 6, 4, 6 + MediaQuery.paddingOf(context).bottom),
      child: Semantics(
        label: tr(lang, 'nav'),
        container: true,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              top: -6,
              child: AnimatedAlign(
                duration: motionOf(context, KaskuTokens.dur2),
                curve: KaskuTokens.ease,
                alignment: Alignment(-1 + 2 * slot / (slots - 1), -1),
                child: FractionallySizedBox(
                  widthFactor: 1 / slots,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: 24,
                      height: 3,
                      decoration: BoxDecoration(
                        color: k.text,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                item(_Tab.ledger, 'ledger', tr(lang, 'ledger')),
                item(_Tab.analysis, 'analysis', tr(lang, 'analysis')),
                Expanded(
                  // Sized to the button, not the screen: the bar is as tall as its tabs.
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: 1,
                    child: Transform.translate(
                      offset: const Offset(0, -16),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: k.surface, spreadRadius: 4),
                            const BoxShadow(color: Color(0x29000000), blurRadius: 16, offset: Offset(0, 8), spreadRadius: -4),
                          ],
                        ),
                        child: Material(
                          color: k.accent,
                          shape: const CircleBorder(),
                          child: InkWell(
                            key: const Key('recordButton'),
                            customBorder: const CircleBorder(),
                            onTap: onRecord,
                            child: Tooltip(
                              message: tr(lang, 'record'),
                              child: SizedBox(
                                width: 52,
                                height: 52,
                                child: Center(child: AppIcon('plus', size: 24, color: k.onAccent)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                item(_Tab.wallet, 'wallet', tr(lang, 'wallet')),
                item(_Tab.more, 'grid', tr(lang, 'more')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The "Lainnya" menu: (page, icon, label key), one list per card. 'notif' is on Android only.
const hubNav = [
  [('budget', 'target', 'budget'), ('goals', 'flag', 'goals'), ('portfolio', 'trend', 'portfolio'), ('debts', 'swapV', 'debts')],
  [('recurring', 'repeat', 'recurring'), ('rules', 'filter', 'rules'), ('notif', 'phone', 'nrTitle'), ('split', 'receipt', 'split'), ('chat', 'chat', 'chat'), ('import', 'inbox', 'import')],
  [('kpr', 'home', 'kpr'), ('pph', 'percent', 'pph')],
  [('settings', 'more', 'settings'), ('backup', 'archive', 'backup')],
];

/// The Lainnya menu (Hub in src/Settings.jsx): the profile with the email, then the groups of pages
/// of the web's menu, with the tools ported so far.
class HubScreen extends StatelessWidget {
  const HubScreen({super.key, required this.store, required this.engine, required this.auth});
  final RecordStore store;
  final SyncEngine engine;
  final Auth auth;

  Widget _hubPage(String id) => switch (id) {
    'budget' => BudgetsScreen(store: store),
    'goals' => GoalsScreen(store: store),
    'debts' => DebtsScreen(store: store),
    'recurring' => RecurringScreen(store: store),
    'rules' => RulesScreen(store: store),
    'notif' => NotifScreen(store: store),
    'portfolio' => PortfolioScreen(store: store),
    'split' => SplitScreen(store: store),
    'kpr' => KprScreen(store: store),
    'pph' => PphScreen(store: store),
    'chat' => ChatScreen(store: store),
    'import' => ImportScreen(store: store),
    'backup' => BackupScreen(store: store, engine: engine),
    _ => SettingsScreen(store: store, engine: engine, auth: auth),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, auth, NotifReader.instance]),
    builder: (context, _) {
      final k = KaskuTokens.of(context);
      final lang = '${store.settings['lang'] ?? 'id'}';
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 28, 16, 28),
                child: Row(
                  children: [
                    const Logo(),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(lang, 'appName'),
                            style: TextStyle(fontSize: 24, height: 32 / 24, letterSpacing: -0.96, fontWeight: FontWeight.w600, color: k.text),
                          ),
                          Text(
                            auth.session?.email ?? tr(lang, 'tagline'),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: k.body),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // The groups of the web's "Lainnya" menu (NAV in src/App.jsx), with the pages built so far.
              for (final (i, group) in hubNav.indexed) ...[
                if (i > 0) const SizedBox(height: 16),
                ListCard(
                  children: [
                    for (final (id, icon, label) in group)
                      if (id != 'notif' || NotifReader.instance.supported) NavRow(
                        key: Key(id == 'settings' ? 'hubSettings' : 'hub-$id'),
                        icon: icon,
                        label: tr(lang, label),
                        value: id == 'notif' && NotifReader.instance.waiting.isNotEmpty ? Text('${NotifReader.instance.waiting.length}') : null,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _hubPage(id))),
                      ),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
                child: Text(
                  '${tr(lang, 'appName')} · v1.1',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'GeistMono', fontSize: 12, height: 16 / 12, color: k.muted),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
