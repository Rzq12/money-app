import 'package:material_ui/material_ui.dart';

import '../data/logic.dart';
import '../data/period.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../sync/sync.dart';
import '../ui/segmented.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';
import '../widgets/account_stack.dart';
import '../widgets/bill_rows.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/ledger_parts.dart';
import '../widgets/sync_badge.dart';
import 'bill_editor.dart';

/// The ledger, like src/Ledger.jsx: the month's head (expense, income, balance, budget), the
/// account cards, the weekly pulse, and the month's transactions as a day list or a calendar.
/// A tap on a transaction opens the bill editor; the record button lives in the bottom navigation.
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key, required this.store, required this.engine, this.onOpenWallet});
  final RecordStore store;
  final SyncEngine engine;

  /// Opens the Dompet page, from the net assets above the cards.
  final VoidCallback? onOpenWallet;

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  DateTime _anchor = DateTime.now();
  String _view = 'detail';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final records = widget.store.records;
      final settings = widget.store.settings;
      final lang = '${settings['lang'] ?? 'id'}';
      final base = '${settings['currency'] ?? 'IDR'}';
      final bookId = '${settings['bookId'] ?? 'book-default'}';
      final money = moneyText(settings);
      final all = live(records, 'bill').where((b) => (b['bookId'] ?? 'book-default') == bookId).toList();
      final (s, e) = periodRange(PeriodUnit.month, _anchor, lang);
      bool inMonth(Rec b) {
        final t = (b['time'] as num?) ?? 0;
        return t >= s.millisecondsSinceEpoch && t < e.millisecondsSinceEpoch;
      }

      final bills = all.where(inMonth).toList();
      final sums = sumOf(bills, records, base);
      final budget = mainBudget(records, bookId);
      final spent = budget == null ? 0.0 : budgetSpent(budget, records, settings, _anchor.millisecondsSinceEpoch).spent;
      void open(Rec b) => showBillEditor(context, widget.store, bill: b);
      return Scaffold(
        floatingActionButton: ChatBubble(store: widget.store),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88), // room to scroll the last row out from under the chat bubble
            children: [
              LedgerHero(
                anchor: _anchor,
                onAnchor: (d) => setState(() => _anchor = d),
                onSearch: () => showKaskuSheet<void>(
                  context,
                  title: tr(lang, 'search'),
                  full: true,
                  lang: lang,
                  child: LedgerSearch(store: widget.store, onOpen: open),
                ),
                exp: sums.exp,
                inc: sums.inc,
                budget: budget == null ? null : (amount: ((budget['amount'] as num?) ?? 0).toDouble(), spent: spent),
                lang: lang,
                money: money,
                trailing: SyncBadge(engine: widget.engine, lang: lang),
              ),
              AccountStack(store: widget.store, onOpenWallet: widget.onOpenWallet),
              WeeklyPulseCard(pulse: weeklyPulse(all, records, base, lang, DateTime.now()), lang: lang, money: money),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Segmented<String>(
                    label: tr(lang, 'view'),
                    value: _view,
                    options: [SegmentOption('detail', tr(lang, 'details')), SegmentOption('calendar', tr(lang, 'calendar'))],
                    onChanged: (v) => setState(() => _view = v),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: motionOf(context, KaskuTokens.dur2),
                child: _view == 'detail'
                    ? Column(
                        key: const ValueKey('detail'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: bills.isEmpty ? [_Empty(lang: lang)] : billRows(bills, records, lang: lang, base: base, hidden: settings['hideBalance'] == true, onOpen: open),
                      )
                    : LedgerCalendar(
                        key: const ValueKey('calendar'),
                        anchor: _anchor,
                        bills: bills,
                        records: records,
                        settings: settings,
                        money: money,
                        onOpen: open,
                        onAddDay: (time) => showBillEditor(context, widget.store, defaultTime: time),
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.lang});
  final String lang;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr(lang, 'noBill'), style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              tr(lang, 'addFirst'),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
