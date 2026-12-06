import 'package:material_ui/material_ui.dart';

import '../data/logic.dart';
import '../i18n.dart';
import '../widgets/bill_rows.dart' show KaskuCard;
import 'icons.dart';
import 'sheet.dart';
import 'tokens.dart';

/// A section heading over a card, like .sec-title on the web.
class SecTitle extends StatelessWidget {
  const SecTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 32, 20, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(fontSize: 13, height: 16 / 13, letterSpacing: -0.13, color: KaskuTokens.of(context).body),
      ),
    ),
  );
}

/// Rows in a card with a hairline between them, like a .card of .row on the web.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.children, this.margin = const EdgeInsets.symmetric(horizontal: 16)});
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final line = KaskuTokens.of(context).line;
    return KaskuCard(
      margin: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: line), c],
        ],
      ),
    );
  }
}

/// One row of a list card: an icon, the label, an optional value on the right and a chevron when it
/// opens something. [danger] draws it in red (Hapus semua data).
class NavRow extends StatelessWidget {
  const NavRow({super.key, this.icon, required this.label, this.value, this.onTap, this.trailing, this.danger = false});
  final String? icon;
  final String label;
  final Widget? value, trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final color = danger ? k.expText : k.text;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (icon != null) ...[SizedBox(width: 20, child: AppIcon(icon, size: 18, color: danger ? color : k.body)), const SizedBox(width: 12)],
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 14, color: color)),
              ),
              if (value != null) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: k.muted, fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: value!,
                  ),
                ),
              ],
              if (trailing != null) ...[const SizedBox(width: 12), trailing!] else if (onTap != null && !danger) ...[const SizedBox(width: 8), AppIcon('chevR', size: 16, color: k.muted)],
            ],
          ),
        ),
      ),
    );
  }
}

/// A switch styled like .switch on the web: the primary colour when on.
class KaskuSwitch extends StatelessWidget {
  const KaskuSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: k.onPrimary,
      activeTrackColor: k.primary,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: k.line,
      trackOutlineColor: WidgetStatePropertyAll(k.ring),
    );
  }
}

/// The app's mark (Logo in src/ui.jsx): a K with a plus in the accent colour on an ink tile.
class Logo extends StatelessWidget {
  const Logo({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final tile = small ? 28.0 : 48.0;
    final mark = small ? 18.0 : 30.0;
    final ink = k.dark ? const Color(0xff0a0a0a) : Colors.white;
    return ExcludeSemantics(
      child: Container(
        width: tile,
        height: tile,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: k.dark ? const Color(0xffededed) : const Color(0xff171717), borderRadius: BorderRadius.circular(small ? KaskuTokens.rSm : KaskuTokens.rLg)),
        child: CustomPaint(size: Size.square(mark), painter: _LogoPainter(ink, k.accent)),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.ink, this.accent);
  final Color ink, accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(6.5, 6)
        ..lineTo(6.5, 18)
        ..moveTo(6.5, 12.5)
        ..lineTo(12.5, 6)
        ..moveTo(9, 10)
        ..lineTo(14, 18),
      p(ink),
    );
    canvas.drawPath(
      Path()
        ..moveTo(18, 4.5)
        ..lineTo(18, 9.5)
        ..moveTo(15.5, 7)
        ..lineTo(20.5, 7),
      p(accent),
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.ink != ink || old.accent != accent;
}

/// A labelled form field, like .field on the web: the label, the input, and an optional hint.
class KaskuField extends StatelessWidget {
  const KaskuField({super.key, required this.label, required this.child, this.hint});
  final String label;
  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: k.body)),
        const SizedBox(height: 8),
        child,
        if (hint != null) ...[const SizedBox(height: 6), Text(hint!, style: TextStyle(fontSize: 13, color: k.muted))],
      ],
    );
  }
}

/// The look of a text input inside a [KaskuField]: a white box with a hairline ring.
InputDecoration kaskuInput(BuildContext context, {String? hint}) {
  final k = KaskuTokens.of(context);
  OutlineInputBorder ring(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(KaskuTokens.rSm),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: k.muted),
    filled: true,
    fillColor: k.surface,
    isDense: true,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: ring(k.ring),
    enabledBorder: ring(k.ring),
    focusedBorder: ring(k.focus, 1.5),
  );
}

/// A number typed in a form, as num() in src/Money.jsx: anything unreadable counts as 0.
double numOf(String s) {
  final n = parseNumber(s);
  return n.isNaN ? 0 : n;
}

/// One choice from a list in a sheet, with a tick on the current one (the web's <select>).
/// Returns the value tapped, or null when the sheet is closed.
Future<T?> pickOption<T>(BuildContext context, {required String title, required List<(T, String)> options, T? current, required String lang}) => showKaskuSheet<T>(
  context,
  title: title,
  lang: lang,
  child: Builder(
    builder: (context) {
      final k = KaskuTokens.of(context);
      return ColoredBox(
        color: k.surface,
        child: Column(
          children: [
            for (final (value, label) in options)
              InkWell(
                key: Key('option-$value'),
                onTap: () => Navigator.of(context).pop(value),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(label, style: TextStyle(color: k.text)),
                        ),
                        if (value == current) AppIcon('check', size: 18, color: k.text),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  ),
);

/// The save action of an editor sheet's head (text-btn strong).
Widget saveAction(String lang, VoidCallback onSave, {Key? key}) => Builder(
  builder: (context) => TextButton(
    key: key,
    style: TextButton.styleFrom(
      foregroundColor: KaskuTokens.of(context).text,
      textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w600),
    ),
    onPressed: onSave,
    child: Text(tr(lang, 'save')),
  ),
);

/// The delete action of an editor sheet's head (text-btn danger).
Widget deleteAction(String lang, VoidCallback onDelete, {Key? key}) => Builder(
  builder: (context) => TextButton(
    key: key,
    style: TextButton.styleFrom(
      foregroundColor: KaskuTokens.of(context).expText,
      textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
    ),
    onPressed: onDelete,
    child: Text(tr(lang, 'delete')),
  ),
);
