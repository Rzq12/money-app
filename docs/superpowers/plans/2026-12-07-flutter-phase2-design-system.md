# Flutter Phase 2: Design System

Phase 2 of the [Flutter migration plan](2026-11-19-flutter-mobile-migration.md). Goal: the Flutter app looks like the web app, using the same tokens, fonts, icons, logos and shared widgets. The web stays the source: everything that can be generated from `src/` is generated, so the two cannot drift apart.

Feature parity rule: see [`docs/PARITY.md`](../../PARITY.md). Phase 2 completes row 6 (theme, icons, logos) and replaces the Material icons on the screens that exist today.

## Tasks

### 1. Tokens and theme
- `mobile/lib/ui/tokens.dart`: the colour tokens of `src/styles.css` (`:root` and `[data-theme="dark"]`), radii (`--r-sm/md/lg`), motion durations (`--dur-1/2/3`) and the `--ease` curve, as a `ThemeExtension` (`KaskuTokens`). `KaskuTokens.of(context)` reads them.
- Accent: `settings.theme` (one of `accents`). In dark mode the ink accent becomes `#ededed`, as in `src/App.jsx`. `onAccent` is whichever of white or ink contrasts more.
- `buildTheme(dark:, accent:)` returns `ThemeData` with Geist as the font, body text 14/20 with -0.28 letter spacing, and the scaffold background, surfaces and lines from the tokens. `app.dart` uses it instead of the placeholder seed theme.
- Reduced motion: `motionOf(context, duration)` returns `Duration.zero` when `MediaQuery.disableAnimations` is on.

### 2. Fonts
- `scripts/flutter-fonts.py` converts the Geist and Geist Mono variable fonts that the web already ships (`@fontsource-variable/geist`, `@fontsource-variable/geist-mono`, latin subset, woff2) into static TTF instances with fontTools: Geist 400/500/600/700, Geist Mono 400/500. Output: `mobile/assets/fonts/`, plus the OFL licence text. Declared in `pubspec.yaml`.

### 3. Icons and logos
- `scripts/flutter-icons.mjs` reads `src/icons.js` (`ICON_LIST`, `FALLBACK_SHAPES`, `BRAND_LIST`, `DEFAULT_ICONS`) and the interface icons in `src/ui.jsx` (`ICONS`), and writes `mobile/lib/ui/icons.g.dart`, with the SVG body of each icon keyed by name. It also copies `src/brands/*.svg` to `mobile/assets/brands/`. `--check` fails when the generated files are out of date (`npm run check:flutter-icons`).
- `AppIcon(name, size:, color:)` draws an icon on the 24px grid with a 1.5px round stroke through `flutter_svg`, falling back to `FALLBACK_SHAPES` like `Icon` in `ui.jsx`.
- `CatIcon(icon, color:, size:)` is the port of `CatIcon`: a brand logo on a white tile, or the icon on a tile tinted with the colour (`color + 33` alpha), with radius `--r-md`.

### 4. Shared widgets
- `lib/data/period.dart`: `periodRange`, `shiftPeriod`, `periodLabel`, `firstDayOfWeek` (Sunday for id and en), with the expectations of `tests/money.test.js`.
- `lib/ui/sheet.dart`: `showKaskuSheet(context, title:, child:, actions:, full:)` is a bottom sheet with a close button, a title and actions in the head, like `Sheet`.
- `lib/ui/segmented.dart`: `Segmented<T>`, one choice out of a few, with an indicator that slides under the chosen option and radio semantics.
- `lib/ui/period_nav.dart`: `PeriodNav(unit:, anchor:, onChanged:)`, with the previous and next buttons around the label.
- i18n: `months`, `prev`, `next`, `close` and the other keys these widgets need, copied from `src/i18n.js`.

### 5. Use it on the existing screens
- The account cards, the account screen and the transaction rows use `AppIcon` / `CatIcon`. Accounts show their bank or e-wallet logo, and rows show the category icon with the account logo as a badge, as on the web. The eye uses the `eye` / `eyeOff` icons, and back buttons use `chevL`. No `Icons.*` remain in `mobile/lib`.

## Not in Phase 2
The bottom navigation and Hub (row 5) move to Phase 3, together with the pages they open. A nav bar whose tabs open empty pages would not be usable.

## Tests
- Flutter: tokens (light, dark, ink accent in dark), `periodRange` / `shiftPeriod` / `periodLabel`, generated icons (every `DEFAULT_ICONS` entry and every brand resolves; unknown names fall back), `Segmented`, `PeriodNav`, `showKaskuSheet` widget tests, and the existing screen tests.
- Web: `npm run check:flutter-icons` in CI next to `check:icons`.
