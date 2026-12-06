import 'package:material_ui/material_ui.dart';

import '../data/period.dart';
import '../i18n.dart';
import 'icons.dart';
import 'tokens.dart';

/// The period being looked at with previous and next buttons around it, like PeriodNav in
/// src/ui.jsx: "‹ Desember 2026 ›".
class PeriodNav extends StatelessWidget {
  const PeriodNav({super.key, required this.unit, required this.anchor, required this.onChanged, required this.lang});
  final PeriodUnit unit;
  final DateTime anchor;
  final ValueChanged<DateTime> onChanged;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: tr(lang, 'prev'), onPressed: () => onChanged(shiftPeriod(unit, anchor, -1)), icon: const AppIcon('chevL')),
      // The label keeps the web's 124px when there is room and shrinks to fit when there is not.
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 0),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 124),
              child: Text(periodLabel(unit, anchor, lang),
                  key: const Key('periodLabel'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(fontSize: 16, height: 1.5, letterSpacing: -0.32, fontWeight: FontWeight.w500, color: k.text, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
        ),
      ),
      IconButton(tooltip: tr(lang, 'next'), onPressed: () => onChanged(shiftPeriod(unit, anchor, 1)), icon: const AppIcon('chevR')),
    ]);
  }
}
