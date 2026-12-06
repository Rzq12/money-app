// The pieces the tool pages of the "Lainnya" menu share, ported from src/ui.jsx and src/Money.jsx:
// the page head with back, title, subtitle and Tambah (PageHead + AddBtn), the empty state (Empty),
// buttons, and the form fields (AmountInput, AccountSelect, CategorySelect, a date input).
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../i18n.dart';
import '../widgets/account_stack.dart' show hexColor;
import 'confirm.dart';
import 'icons.dart';
import 'rows.dart';
import 'sheet.dart';
import 'tokens.dart';

/// "6 Des 2026" / "Dec 6, 2026" (fmtDate in src/Money.jsx).
String fmtDate(num ms, String lang) => DateFormat.yMMMd(lang == 'id' ? 'id_ID' : 'en_US').format(DateTime.fromMillisecondsSinceEpoch(ms.toInt()));

/// The raised look of cards and tiles (--e2).
List<BoxShadow> e2Of(KaskuTokens k) => [BoxShadow(color: k.ring, spreadRadius: 1), const BoxShadow(color: Color(0x0a000000), blurRadius: 2, offset: Offset(0, 2))];

/// The head of a tool page: back, the title, and Tambah or another [action] beside it, then the
/// subtitle (PageHead in src/ui.jsx).
class ToolHead extends StatelessWidget {
  const ToolHead({super.key, required this.title, this.sub, this.onAdd, this.action, required this.lang});
  final String title, lang;
  final String? sub;
  final VoidCallback? onAdd;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                key: const Key('toolBack'),
                tooltip: tr(lang, 'back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: AppIcon('chevL', size: 22, color: k.text),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 24, height: 32 / 24, letterSpacing: -0.96, fontWeight: FontWeight.w600, color: k.text),
                  ),
                ),
              ),
              if (onAdd != null) KaskuButton(key: const Key('toolAdd'), icon: 'plus', label: tr(lang, 'add'), onPressed: onAdd, small: true),
              ?action,
            ],
          ),
        ),
        if (sub != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(sub!, style: TextStyle(fontSize: 14, height: 20 / 14, color: k.body)),
          ),
      ],
    );
  }
}

/// A tool page: the head, then [children].
class ToolPage extends StatelessWidget {
  const ToolPage({super.key, required this.title, this.sub, this.onAdd, required this.lang, required this.children});
  final String title, lang;
  final String? sub;
  final VoidCallback? onAdd;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          ToolHead(title: title, sub: sub, onAdd: onAdd, lang: lang),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

/// A button like .btn on the web: [primary] fills it with the primary colour.
class KaskuButton extends StatelessWidget {
  const KaskuButton({super.key, required this.label, required this.onPressed, this.icon, this.primary = true, this.small = false});
  final String label;
  final String? icon;
  final VoidCallback? onPressed;
  final bool primary, small;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final fg = primary ? k.onPrimary : k.text;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm));
    const text = TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500, fontSize: 14);
    final size = Size(0, small ? 32 : 40);
    final pad = EdgeInsets.symmetric(horizontal: small ? 10 : 14);
    final child = Text(label, overflow: TextOverflow.ellipsis);
    final ic = icon == null ? null : AppIcon(icon, size: 16, color: onPressed == null ? k.muted : fg);
    if (primary) {
      final style = FilledButton.styleFrom(backgroundColor: k.primary, foregroundColor: fg, minimumSize: size, padding: pad, shape: shape, textStyle: text);
      return ic == null ? FilledButton(style: style, onPressed: onPressed, child: child) : FilledButton.icon(style: style, onPressed: onPressed, icon: ic, label: child);
    }
    final style = OutlinedButton.styleFrom(
      foregroundColor: fg,
      backgroundColor: k.surface,
      side: BorderSide(color: k.ring),
      minimumSize: size,
      padding: pad,
      shape: shape,
      textStyle: text,
    );
    return ic == null ? OutlinedButton(style: style, onPressed: onPressed, child: child) : OutlinedButton.icon(style: style, onPressed: onPressed, icon: ic, label: child);
  }
}

/// Nothing to show yet (Empty in src/ui.jsx): an icon tile, a line and a hint.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.hint});
  final String icon, title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(KaskuTokens.rLg), boxShadow: e2Of(k)),
            child: AppIcon(icon, size: 22, color: k.body),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: -0.32, fontWeight: FontWeight.w500, color: k.text),
          ),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: k.body),
            ),
          ],
        ],
      ),
    );
  }
}

/// Two texts on one line, the left one cut short when they do not fit (.rank-top). [sub] is the
/// smaller grey line under a bar.
class SplitLine extends StatelessWidget {
  const SplitLine({super.key, required this.left, required this.right, this.sub = false, this.rightColor, this.rightKey});
  final String left;
  final Widget right;
  final bool sub;
  final Color? rightColor;
  final Key? rightKey;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final style = sub ? TextStyle(fontSize: 12, height: 16 / 12, color: k.muted) : TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: k.text);
    // The amount keeps its full width and the left text is cut short, as on the web; only an amount
    // wider than three quarters of the line shrinks to fit.
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(
            child: Text(left, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.75),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: DefaultTextStyle.merge(
                style: style.copyWith(color: rightColor, fontFeatures: const [FontFeature.tabularFigures()]),
                maxLines: 1,
                child: KeyedSubtree(key: rightKey, child: right),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The error line of a form (.err).
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => text.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Semantics(
            liveRegion: true,
            child: Text(text, style: TextStyle(fontSize: 14, color: KaskuTokens.of(context).expText)),
          ),
        );
}

/// A text input styled like the web's inputs. [number] is AmountInput: digits, dots, commas, a minus.
class KaskuInput extends StatelessWidget {
  const KaskuInput({super.key, required this.controller, this.hint, this.maxLength, this.autofocus = false, this.number = false, this.onChanged});
  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final bool autofocus, number;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    maxLength: maxLength,
    onChanged: onChanged,
    keyboardType: number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
    inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]'))] : null,
    style: TextStyle(fontSize: 14, color: KaskuTokens.of(context).text),
    decoration: kaskuInput(context, hint: hint),
  );
}

/// A field that opens a list or picker: an optional icon, the current choice and a down chevron.
class PickBox extends StatelessWidget {
  const PickBox({super.key, required this.label, required this.onTap, this.leading, this.muted = false, this.onClear});
  final String label;
  final Widget? leading;
  final VoidCallback onTap;
  final bool muted;

  /// Shows a cross that empties the field (a cleared date input).
  final VoidCallback? onClear;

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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 10)],
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: muted ? k.muted : k.text),
                  ),
                ),
                if (onClear != null)
                  InkResponse(
                    onTap: onClear,
                    radius: 18,
                    child: AppIcon('close', size: 16, color: k.muted),
                  )
                else
                  AppIcon('chevD', size: 16, color: k.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A date input: shows the date and opens the date picker. [onChanged] gets the picked day at noon.
/// With [clearable] the field may be empty, and a cross empties it.
class DateBox extends StatelessWidget {
  const DateBox({super.key, required this.value, required this.onChanged, required this.lang, this.clearable = false});
  final int? value;
  final ValueChanged<int?> onChanged;
  final String lang;
  final bool clearable;

  @override
  Widget build(BuildContext context) => PickBox(
    label: value == null ? '—' : fmtDate(value!, lang),
    muted: value == null,
    onClear: clearable && value != null ? () => onChanged(null) : null,
    onTap: () async {
      final d = DateTime.fromMillisecondsSinceEpoch(value ?? DateTime.now().millisecondsSinceEpoch);
      final day = await showDatePicker(context: context, initialDate: d, firstDate: DateTime(2000), lastDate: DateTime(2100));
      if (day != null) onChanged(DateTime(day.year, day.month, day.day, 12).millisecondsSinceEpoch);
    },
  );
}

/// The account field (AccountSelect): "Name (CUR)" from a list, optionally without one account.
class AccountSelect extends StatelessWidget {
  const AccountSelect({super.key, required this.store, required this.value, required this.onChanged, this.exclude, this.title});
  final RecordStore store;
  final String? value, exclude, title;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final lang = '${store.settings['lang'] ?? 'id'}';
    final accounts = live(store.records, 'account').where((a) => a['id'] != exclude).toList();
    String label(Rec a) => '${nameOf(a, lang)} (${a['currency']})';
    final cur = accounts.where((a) => a['id'] == value).firstOrNull;
    return PickBox(
      label: cur == null ? '—' : label(cur),
      muted: cur == null,
      onTap: () async {
        final v = await pickOption<String>(context, title: title ?? tr(lang, 'account'), lang: lang, current: value, options: [for (final a in accounts) (a['id'] as String, label(a))]);
        if (v != null) onChanged(v);
      },
    );
  }
}

/// The category field (CategorySelect): the chosen category's icon and name. It opens a list with
/// every icon, of one [type] or both under headings. [all] adds a first row for "no category"
/// (value '').
class CategorySelect extends StatelessWidget {
  const CategorySelect({super.key, required this.store, required this.value, required this.onChanged, this.type, this.all});
  final RecordStore store;
  final String? value, type, all;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final lang = '${store.settings['lang'] ?? 'id'}';
    final cats = live(store.records, 'category');
    final cur = value == null || value!.isEmpty ? null : cats.where((c) => c['id'] == value).firstOrNull;
    Widget ph(double s) => Container(
      width: s,
      height: s,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
      child: AppIcon('grid', size: (s * 0.5).roundToDouble(), color: k.body),
    );
    Widget icon(Rec c, double s) => CatIcon(c['icon'] as String?, color: hexColor(c['color'] as String?), size: s, radius: KaskuTokens.rSm);
    return PickBox(
      key: const Key('categorySelect'),
      label: cur != null ? nameOf(cur, lang) : all ?? tr(lang, 'category'),
      leading: cur != null ? icon(cur, 26) : ph(26),
      onTap: () async {
        final groups = type != null ? [(null, type!)] : [(tr(lang, 'expense'), 'expense'), (tr(lang, 'income'), 'income')];
        final picked = await showKaskuSheet<String>(
          context,
          title: tr(lang, 'category'),
          lang: lang,
          child: Builder(
            builder: (context) {
              Widget row(String id, Widget ic, String name, bool on) => InkWell(
                key: Key('pickCat-${id.isEmpty ? 'all' : id}'),
                onTap: () => Navigator.of(context).pop(id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      ic,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(name, style: TextStyle(fontSize: 14, color: k.text)),
                      ),
                      if (on) AppIcon('check', size: 18, color: k.text),
                    ],
                  ),
                ),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (all != null) row('', ph(34), all!, cur == null),
                  for (final (label, ty) in groups) ...[
                    if (label != null) SecTitle(label),
                    for (final c in cats.where((c) => c['type'] == ty)) row(c['id'] as String, icon(c, 34), nameOf(c, lang), c['id'] == value),
                  ],
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// Asks, then removes the record and closes the editor (removeAfterAsk in src/Money.jsx).
Future<void> removeAfterAsk(BuildContext context, RecordStore store, String id, String lang) async {
  final nav = Navigator.of(context);
  if (!await confirmAsk(context, '${tr(lang, 'delete')}?', lang: lang, okLabel: tr(lang, 'delete'), danger: true)) return;
  store.remove(id);
  nav.pop();
}
