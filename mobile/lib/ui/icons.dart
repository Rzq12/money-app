import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'icons.g.dart';
import 'tokens.dart';

export 'icons.g.dart' show brandColors, brandGroupCount, categoryIcons, iconGroups, iconNames, pickerColors, walletTypeIcons;

/// SVG body for [name]: an interface icon, else a record icon, else the fallback, the same order
/// as Icon in src/ui.jsx.
String iconBody(String? name) => uiIcons[name] ?? recordIcons[name] ?? fallbackIcon;

/// True when [name] is a bank or e-wallet logo key.
bool isBrand(String? name) => brandColors.containsKey(name);

/// One of the app's own icons: 24px grid, 1.5px round strokes, drawn in [color] (the text colour
/// by default).
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 20, this.color, this.semanticLabel});
  final String? name;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? KaskuTokens.of(context).text;
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" '
        'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">${iconBody(name)}</svg>';
    final picture = SvgPicture.string(svg, width: size, height: size, theme: SvgTheme(currentColor: c), excludeFromSemantics: semanticLabel == null);
    return semanticLabel == null ? ExcludeSemantics(child: picture) : Semantics(label: semanticLabel, child: picture);
  }
}

/// Port of CatIcon in src/ui.jsx: a bank or e-wallet logo on a white tile, or the icon on a tile
/// tinted with [color] (the colour at 20% alpha), corner radius --r-md.
class CatIcon extends StatelessWidget {
  const CatIcon(this.icon, {super.key, this.color, this.size = 40, this.radius = KaskuTokens.rMd, this.iconColor});
  final String? icon;
  final Color? color;
  final double size, radius;

  /// Stroke colour of the drawn icon; the text colour by default.
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    if (isBrand(icon)) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius)),
        clipBehavior: Clip.antiAlias,
        child: SvgPicture.asset('assets/brands/$icon.svg', fit: BoxFit.contain, excludeFromSemantics: true),
      );
    }
    final c = color ?? const Color(0xff888888);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: 0x33 / 255), borderRadius: BorderRadius.circular(radius)),
      child: AppIcon(icon, size: (size * 0.5).roundToDouble(), color: iconColor),
    );
  }
}
