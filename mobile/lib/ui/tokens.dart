import 'package:material_ui/material_ui.dart';

import '../data/store.dart' show accents;

/// The web app's design tokens (src/styles.css :root and [data-theme="dark"]), so both apps share
/// one look. Read them with KaskuTokens.of(context).
@immutable
class KaskuTokens extends ThemeExtension<KaskuTokens> {
  const KaskuTokens({
    required this.dark,
    required this.primary,
    required this.onPrimary,
    required this.bg,
    required this.surface,
    required this.track,
    required this.text,
    required this.body,
    required this.muted,
    required this.line,
    required this.ring,
    required this.exp,
    required this.expText,
    required this.expSoft,
    required this.inc,
    required this.incText,
    required this.incSoft,
    required this.warnSoft,
    required this.warnText,
    required this.focus,
    required this.accent,
    required this.onAccent,
  });

  final bool dark;
  final Color primary, onPrimary, bg, surface, track, text, body, muted, line, ring;
  final Color exp, expText, expSoft, inc, incText, incSoft, warnSoft, warnText, focus;

  /// The user's accent (settings.theme): the record button, today's marker and the logo.
  final Color accent, onAccent;

  static const rSm = 6.0, rMd = 8.0, rLg = 12.0;

  /// --dur-1: taps and small feedback; --dur-2: things entering or leaving; --dur-3: charts, progress.
  static const dur1 = Duration(milliseconds: 150), dur2 = Duration(milliseconds: 250), dur3 = Duration(milliseconds: 400);

  /// --ease: cubic-bezier(.16, 1, .3, 1).
  static const ease = Cubic(0.16, 1, 0.3, 1);

  static KaskuTokens of(BuildContext context) => Theme.of(context).extension<KaskuTokens>() ?? light(accents.first);

  static KaskuTokens light(String accent) => _with(
        dark: false,
        accent: accent,
        primary: const Color(0xff171717),
        onPrimary: const Color(0xffffffff),
        bg: const Color(0xfffafafa),
        surface: const Color(0xffffffff),
        track: const Color(0xfff5f5f5),
        text: const Color(0xff171717),
        body: const Color(0xff4d4d4d),
        muted: const Color(0xff666666),
        line: const Color(0xffebebeb),
        ring: const Color(0x14000000),
        exp: const Color(0xffee0000),
        expText: const Color(0xffc50000),
        expSoft: const Color(0xfff7d4d6),
        inc: const Color(0xff0070f3),
        incText: const Color(0xff0761d1),
        incSoft: const Color(0xffd3e5ff),
        warnSoft: const Color(0xffffefcf),
        warnText: const Color(0xffab570a),
        focus: const Color(0xff0070f3),
      );

  static KaskuTokens darkTheme(String accent) => _with(
        dark: true,
        accent: accent,
        primary: const Color(0xffededed),
        onPrimary: const Color(0xff0a0a0a),
        bg: const Color(0xff000000),
        surface: const Color(0xff0a0a0a),
        track: const Color(0xff1a1a1a),
        text: const Color(0xffededed),
        body: const Color(0xffa1a1a1),
        muted: const Color(0xff8f8f8f),
        line: const Color(0xff242424),
        ring: const Color(0x24ffffff),
        exp: const Color(0xffff4d4d),
        expText: const Color(0xffff6166),
        expSoft: const Color(0xff3a1114),
        inc: const Color(0xff0070f3),
        incText: const Color(0xff52a8ff),
        incSoft: const Color(0xff0d2547),
        warnSoft: const Color(0xff3a2607),
        warnText: const Color(0xfff5a623),
        focus: const Color(0xff52a8ff),
      );

  static KaskuTokens _with({
    required bool dark,
    required String accent,
    required Color primary,
    required Color onPrimary,
    required Color bg,
    required Color surface,
    required Color track,
    required Color text,
    required Color body,
    required Color muted,
    required Color line,
    required Color ring,
    required Color exp,
    required Color expText,
    required Color expSoft,
    required Color inc,
    required Color incText,
    required Color incSoft,
    required Color warnSoft,
    required Color warnText,
    required Color focus,
  }) {
    final a = accentColor(accent, dark: dark);
    return KaskuTokens(
      dark: dark, primary: primary, onPrimary: onPrimary, bg: bg, surface: surface, track: track, text: text, body: body,
      muted: muted, line: line, ring: ring, exp: exp, expText: expText, expSoft: expSoft, inc: inc, incText: incText,
      incSoft: incSoft, warnSoft: warnSoft, warnText: warnText, focus: focus, accent: a, onAccent: onColor(a),
    );
  }

  @override
  KaskuTokens copyWith() => this;

  @override
  KaskuTokens lerp(ThemeExtension<KaskuTokens>? other, double t) => t < 0.5 || other is! KaskuTokens ? this : other;
}

const _ink = 0xff171717;

/// The accent as drawn: an unknown value falls back to Kasku's pink, and the ink accent would
/// vanish on the black dark background, so it turns light ink there (src/App.jsx).
Color accentColor(String? hex, {required bool dark}) {
  final h = accents.contains(hex) ? hex! : accents.first;
  final c = Color(0xff000000 | int.parse(h.substring(1), radix: 16));
  return dark && c.toARGB32() == _ink ? const Color(0xffededed) : c;
}

/// Text on [c]: whichever of white or ink contrasts more (src/App.jsx).
Color onColor(Color c) {
  final l = c.computeLuminance();
  const ink = Color(_ink);
  final withWhite = 1.05 / (l + 0.05);
  final withInk = (l + 0.05) / (ink.computeLuminance() + 0.05);
  return withWhite >= withInk ? Colors.white : ink;
}

/// The app's theme: the tokens above, Geist, body text 14/20 at -0.28 letter spacing.
ThemeData buildTheme({required bool dark, required String? accent}) {
  final k = dark ? KaskuTokens.darkTheme(accent ?? accents.first) : KaskuTokens.light(accent ?? accents.first);
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: k.primary,
    onPrimary: k.onPrimary,
    secondary: k.accent,
    onSecondary: k.onAccent,
    error: k.exp,
    onError: Colors.white,
    surface: k.surface,
    onSurface: k.text,
    onSurfaceVariant: k.muted,
    outline: k.line,
    outlineVariant: k.line,
    surfaceContainerHighest: k.track,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Geist', useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: k.bg,
    canvasColor: k.bg,
    dividerColor: k.line,
    extensions: [k],
    textTheme: base.textTheme
        .apply(bodyColor: k.text, displayColor: k.text, fontFamily: 'Geist')
        .copyWith(bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 20 / 14, letterSpacing: -0.28, color: k.text)),
    appBarTheme: AppBarTheme(backgroundColor: k.bg, foregroundColor: k.text, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: k.surface, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(backgroundColor: k.primary, contentTextStyle: TextStyle(color: k.onPrimary, fontFamily: 'Geist')),
  );
}

/// [d], or no animation at all when the system asks for reduced motion.
Duration motionOf(BuildContext context, Duration d) => MediaQuery.maybeDisableAnimationsOf(context) == true ? Duration.zero : d;
