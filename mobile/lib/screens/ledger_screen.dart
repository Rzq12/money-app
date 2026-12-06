import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../i18n.dart';
import '../sync/sync.dart';
import '../widgets/account_stack.dart';
import '../widgets/bill_rows.dart';
import '../widgets/sync_badge.dart';

/// Read-only list of the current book's transactions, newest first, grouped by day.
/// The full Ledger (period navigation, editing, record button) arrives in Phase 3.
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key, required this.store, required this.engine});
  final RecordStore store;
  final SyncEngine engine;

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final records = widget.store.records;
          final settings = widget.store.settings;
          final lang = '${settings['lang']}';
          final bookId = settings['bookId'] ?? 'book-default';
          final bills = live(records, 'bill').where((b) => (b['bookId'] ?? 'book-default') == bookId).toList()
            ..sort((a, b) => ((b['time'] as num?) ?? 0).compareTo((a['time'] as num?) ?? 0));
          final theme = Theme.of(context);
          return Scaffold(
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(children: [
                      Expanded(child: Text(tr(lang, 'ledger'), style: theme.textTheme.headlineSmall)),
                      SyncBadge(engine: widget.engine, lang: lang),
                    ]),
                  ),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                      AccountStack(store: widget.store),
                      if (bills.isEmpty) _Empty(lang: lang) else ...billRows(bills, records, lang: lang, base: '${settings['currency'] ?? 'IDR'}', hidden: settings['hideBalance'] == true),
                    ]),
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr(lang, 'noBill'), style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(tr(lang, 'addFirst'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
