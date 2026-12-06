import 'package:material_ui/material_ui.dart';

import '../widgets/account_stack.dart' show hexColor;
import 'icons.dart';
import 'tokens.dart';

/// The icon and colour picker of src/ui.jsx (IconPicker): the icons in their groups, the chosen one
/// ringed and tinted with the colour, then the colour swatches. With [brands] the bank and e-wallet
/// logos come first, and picking one also takes its brand colour.
class IconPicker extends StatelessWidget {
  const IconPicker({super.key, required this.icon, required this.color, required this.onIcon, this.onColor, this.brands = false, required this.lang});
  final String? icon, color;
  final ValueChanged<String> onIcon;
  final ValueChanged<String>? onColor;
  final bool brands;
  final String lang;

  void _pick(String key) {
    onIcon(key);
    final brand = brandColors[key];
    if (brand != null) onColor?.call(brand);
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final groups = brands ? iconGroups : iconGroups.skip(brandGroupCount);
    final tint = hexColor(color) ?? const Color(0xff888888);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(KaskuTokens.rMd),
        border: Border.all(color: k.ring),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
              child: ExcludeSemantics(
                child: Text(
                  lang == 'en' ? g.en : g.id,
                  style: TextStyle(fontSize: 12, height: 16 / 12, color: k.muted),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, box) {
                // Columns of at least 40px, as grid-template-columns: repeat(auto-fill, minmax(40px, 1fr)).
                // A Wrap rather than a grid view, so the picker never adds a scroll area of its own.
                final cols = ((box.maxWidth + 4) / 44).floor().clamp(1, 20);
                final cell = (box.maxWidth - 4 * (cols - 1)) / cols;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final key in g.icons)
                        Builder(
                          builder: (context) {
                            final on = key == icon;
                            final brand = brandColors.containsKey(key);
                            final names = iconNames[key];
                            return Semantics(
                              inMutuallyExclusiveGroup: true,
                              checked: on,
                              label: names == null ? key : (lang == 'en' ? names.$2 : names.$1),
                              child: InkWell(
                                key: Key('icon-$key'),
                                borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                                onTap: () => _pick(key),
                                child: Container(
                                  width: cell,
                                  height: cell.clamp(40, 48),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: on && !brand ? tint.withValues(alpha: 0x33 / 255) : null,
                                    borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                                    border: Border.all(color: on ? k.primary : const Color(0x00000000), width: 1.5),
                                  ),
                                  child: ExcludeSemantics(child: brand ? CatIcon(key, size: 32) : AppIcon(key, size: 22, color: k.text)),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
          if (onColor != null) ...[const SizedBox(height: 4), ColorSwatches(colors: pickerColors, value: color, onChanged: onColor!)],
        ],
      ),
    );
  }
}

/// Round colour swatches, one of them chosen (.color-row on the web): the accents in Settings and
/// the colours in the icon picker.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({super.key, required this.colors, required this.value, required this.onChanged, this.size = 28});
  final List<String> colors;
  final String? value;
  final ValueChanged<String> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    return Wrap(
      // The 40px targets sit close; the circles still show about the web's 10px apart.
      spacing: 2,
      runSpacing: 2,
      children: [
        for (final c in colors)
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: c == value,
            label: c,
            button: true,
            child: GestureDetector(
              key: Key('swatch-$c'),
              onTap: () => onChanged(c),
              // A 40px target around the smaller swatch, for fingers.
              child: Container(
                width: size + 12,
                height: size + 12,
                alignment: Alignment.center,
                color: const Color(0x00000000),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: hexColor(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: k.ring),
                    boxShadow: c == value ? [BoxShadow(color: k.text, spreadRadius: 4), BoxShadow(color: k.surface, spreadRadius: 2)] : null,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
