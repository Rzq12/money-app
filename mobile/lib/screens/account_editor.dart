import 'package:material_ui/material_ui.dart';

import '../data/expr.dart' show cleanNum, numText;
import '../data/store.dart';
import '../i18n.dart';
import '../ui/confirm.dart';
import '../ui/icon_picker.dart';
import '../ui/icons.dart';
import '../ui/rows.dart';
import '../ui/sheet.dart';
import '../ui/tokens.dart';

const accountTypes = ['cash', 'debit', 'credit', 'ewallet', 'invest', 'receivable', 'payable', 'other'];

/// Account types whose balance is money owed (LIABILITY in src/store.js).
const liabilityTypes = {'credit', 'payable'};

/// Opens AccountEditor of src/Wallet.jsx in a full sheet: a new account, or [acc] to change or
/// delete. Resolves to true when the account was deleted.
Future<bool> showAccountEditor(BuildContext context, RecordStore store, {Rec? acc}) async {
  final lang = '${store.settings['lang'] ?? 'id'}';
  final editor = GlobalKey<_AccountEditorState>();
  final deleted = await showKaskuSheet<bool>(
    context,
    title: tr(lang, acc == null ? 'newAccount' : 'editAccount'),
    full: true,
    lang: lang,
    actions: [
      if (acc != null) deleteAction(lang, () => editor.currentState?._delete(), key: const Key('deleteAccount')),
      saveAction(lang, () => editor.currentState?._save(), key: const Key('saveAccount')),
    ],
    child: AccountEditor(key: editor, store: store, acc: acc),
  );
  return deleted == true;
}

class AccountEditor extends StatefulWidget {
  const AccountEditor({super.key, required this.store, this.acc});
  final RecordStore store;
  final Rec? acc;

  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  late String _type, _currency, _icon, _color;
  late final TextEditingController _name, _bal, _note;
  String _err = '';

  RecordStore get _store => widget.store;
  String get _lang => '${_store.settings['lang'] ?? 'id'}';

  @override
  void initState() {
    super.initState();
    final a = widget.acc;
    _type = '${a?['type'] ?? 'cash'}';
    _name = TextEditingController(text: a == null ? '' : nameOf(a, _lang));
    _bal = TextEditingController(text: a == null ? '' : numText((a['initBalance'] as num?) ?? 0));
    _currency = '${a?['currency'] ?? _store.settings['currency'] ?? 'IDR'}';
    _icon = '${a?['icon'] ?? walletTypeIcons['cash']}';
    _color = '${a?['color'] ?? '#29bc9b'}';
    _note = TextEditingController(text: '${a?['note'] ?? ''}');
  }

  @override
  void dispose() {
    _name.dispose();
    _bal.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final lang = _lang;
    if (_name.text.trim().isEmpty) return setState(() => _err = '${tr(lang, 'accountName')}?');
    final a = widget.acc;
    final saved = _store.put({
      'id': a?['id'] ?? newId(),
      'kind': 'account',
      'type': _type,
      'name': _name.text.trim(),
      'initBalance': cleanNum(numOf(_bal.text)),
      'currency': _currency,
      'icon': _icon,
      'color': _color,
      'note': _note.text,
      'order': a?['order'] ?? DateTime.now().millisecondsSinceEpoch,
    });
    if (saved != null) Navigator.of(context).maybePop(false);
  }

  Future<void> _delete() async {
    final lang = _lang;
    final records = _store.records;
    final acc = widget.acc!;
    final nav = Navigator.of(context);
    if (live(records, 'account').length <= 1) return notify(context, tr(lang, 'keepOneAccount'), lang: lang);
    // Income and expenses belong to this account alone and go with it. Transfers also move money in or
    // out of another account, so they stay and that account's balance is unchanged. Schedules that
    // would keep booking to this account are paused.
    final own = live(records, 'bill').where((b) => b['accountId'] == acc['id'] && b['type'] != 'transfer').toList();
    final recs = live(records, 'recurring').where((r) => r['active'] == true && (r['accountId'] == acc['id'] || r['toAccountId'] == acc['id'])).toList();
    final q = tr(lang, 'deleteAccountQ2').replaceAll('{n}', '${own.length}').replaceAll('{r}', '${recs.length}');
    if (!await confirmAsk(context, q, lang: lang, okLabel: tr(lang, 'delete'), danger: true)) return;
    final ok = _store.putMany([
      for (final b in own) {'id': b['id'], 'deleted': true},
      for (final r in recs) {'id': r['id'], 'active': false},
      {'id': acc['id'], 'deleted': true},
    ]);
    if (ok) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final lang = _lang;
    final desc = dict[lang]?['typeDesc_$_type'] ?? dict['id']!['typeDesc_$_type'];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KaskuField(
            label: tr(lang, 'accountType'),
            hint: desc,
            // A fixed height, so the label never runs out of room on a narrow phone.
            child: GridView(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 6, crossAxisSpacing: 6, mainAxisExtent: 64),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final ty in accountTypes)
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: _type == ty,
                    child: Material(
                      color: k.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                        side: _type == ty ? BorderSide(color: k.primary, width: 1.5) : BorderSide(color: k.ring),
                      ),
                      child: InkWell(
                        key: Key('type-$ty'),
                        borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                        onTap: () => setState(() {
                          _type = ty;
                          // A new account takes the type's icon; an existing one keeps its own.
                          if (widget.acc == null) _icon = walletTypeIcons[ty] ?? _icon;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AppIcon(walletTypeIcons[ty], size: 22, color: _type == ty ? k.text : k.body),
                              const SizedBox(height: 6),
                              Text(
                                tr(lang, 'type_$ty'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, height: 16 / 12, color: _type == ty ? k.text : k.body, fontWeight: _type == ty ? FontWeight.w500 : null),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'accountName'),
            child: TextField(
              key: const Key('accountName'),
              controller: _name,
              maxLength: 40,
              decoration: kaskuInput(context),
              style: TextStyle(color: k.text),
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: liabilityTypes.contains(_type) ? '${tr(lang, 'initBalance')} (${tr(lang, 'debt')}: -)' : tr(lang, 'initBalance'),
            child: TextField(
              key: const Key('initBalance'),
              controller: _bal,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: kaskuInput(context, hint: '0'),
              style: TextStyle(color: k.text, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'currency'),
            child: SelectBox(
              key: const Key('accountCurrency'),
              label: _currency,
              onTap: () async {
                final c = await pickOption<String>(context, title: tr(lang, 'currency'), options: [for (final c in currencies) (c, c)], current: _currency, lang: lang);
                if (c != null) setState(() => _currency = c);
              },
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'note'),
            child: TextField(
              key: const Key('accountNote'),
              controller: _note,
              maxLength: 80,
              decoration: kaskuInput(context),
              style: TextStyle(color: k.text),
            ),
          ),
          const SizedBox(height: 16),
          KaskuField(
            label: tr(lang, 'icon'),
            child: IconPicker(icon: _icon, color: _color, brands: true, lang: lang, onIcon: (v) => setState(() => _icon = v), onColor: (v) => setState(() => _color = v)),
          ),
          if (_err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _err,
                  key: const Key('accountError'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: k.expText),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A box that opens a list to pick from, like a <select> in a form.
class SelectBox extends StatelessWidget {
  const SelectBox({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Material(
      color: k.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KaskuTokens.rSm),
        side: BorderSide(color: k.ring),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(KaskuTokens.rSm),
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: TextStyle(fontSize: 14, color: k.text)),
                ),
                AppIcon('chevD', size: 16, color: k.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
