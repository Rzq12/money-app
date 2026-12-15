import 'dart:io';

import 'package:flutter/widgets.dart' show Key, Text;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/data/defaults.dart';
import 'package:kasku_plus/data/period.dart';
import 'package:kasku_plus/ui/icons.dart';
import 'package:kasku_plus/ui/icons.g.dart' show fallbackIcon, recordIcons, uiIcons;
import 'package:kasku_plus/ui/period_nav.dart';
import 'package:kasku_plus/ui/segmented.dart';
import 'package:kasku_plus/ui/sheet.dart';
import 'package:kasku_plus/ui/tokens.dart';
import 'package:kasku_plus/widgets/ledger_parts.dart';
import 'package:material_ui/material_ui.dart' hide Key, Text;

Widget app(Widget child, {bool dark = false}) =>
    MaterialApp(theme: buildTheme(dark: dark, accent: '#f06292'), home: Scaffold(body: Center(child: child)));

void main() {
  group('tokens', () {
    test('light and dark follow src/styles.css', () {
      final l = KaskuTokens.light('#f06292'), d = KaskuTokens.darkTheme('#f06292');
      expect(l.bg, const Color(0xfffafafa));
      expect(l.text, const Color(0xff171717));
      expect(d.bg, const Color(0xff000000));
      expect(d.text, const Color(0xffededed));
      expect(d.expText, const Color(0xffff6166));
    });

    test('the ink accent turns light ink in dark mode; unknown accents fall back to pink', () {
      expect(accentColor('#171717', dark: false), const Color(0xff171717));
      expect(accentColor('#171717', dark: true), const Color(0xffededed));
      expect(accentColor('#123456', dark: false), const Color(0xfff06292));
      for (final a in accents) {
        expect(accentColor(a, dark: false).toARGB32(), 0xff000000 | int.parse(a.substring(1), radix: 16));
      }
    });

    test('text on the accent is whichever of white or ink contrasts more', () {
      expect(onColor(const Color(0xfff06292)), const Color(0xff171717));
      expect(onColor(const Color(0xff171717)), const Color(0xffffffff));
      expect(onColor(const Color(0xff0070f3)), const Color(0xffffffff));
    });

    testWidgets('the theme carries the tokens and Geist', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(app(Builder(builder: (c) => (ctx = c, const SizedBox()).$2), dark: true));
      expect(KaskuTokens.of(ctx).dark, true);
      expect(Theme.of(ctx).scaffoldBackgroundColor, const Color(0xff000000));
      expect(Theme.of(ctx).textTheme.bodyMedium?.fontFamily, 'Geist');
    });
  });

  group('icons', () {
    test('every default icon and every brand resolves, unknown names fall back', () {
      for (final key in [...walletTypeIcons.values, ...categoryIcons.values]) {
        expect(uiIcons.containsKey(key) || recordIcons.containsKey(key), true, reason: key);
      }
      for (final r in defaultRecords().values) {
        final icon = r['icon'] as String?;
        if (icon != null) expect(iconBody(icon), isNot(fallbackIcon), reason: '${r['id']} → $icon');
      }
      for (final b in brandColors.keys) {
        expect(File('assets/brands/$b.svg').existsSync(), true, reason: b);
      }
      expect(iconBody('no-such-icon'), fallbackIcon);
      expect(isBrand('bank-bca'), true);
      expect(isBrand('cash'), false);
    });

    test('no Material icons are left in the app', () {
      final uses = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).where((f) => RegExp(r'\bIcons\.').hasMatch(f.readAsStringSync()));
      expect(uses.map((f) => f.path), isEmpty);
    });

    testWidgets('CatIcon draws a logo for a brand and a drawn icon otherwise', (tester) async {
      await tester.pumpWidget(app(const Row(mainAxisSize: MainAxisSize.min, children: [CatIcon('bank-bca'), CatIcon('food', color: Color(0xfff5a623))])));
      final pictures = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
      expect(pictures.length, 2);
      expect(pictures.first.bytesLoader, isA<SvgAssetLoader>());
      expect(pictures.last.bytesLoader, isA<SvgStringLoader>());
    });
  });

  group('widgets', () {
    testWidgets('Segmented changes value on tap and marks the chosen option', (tester) async {
      var value = 'detail';
      await tester.pumpWidget(app(StatefulBuilder(
        builder: (context, set) => Segmented<String>(
          value: value,
          options: const [SegmentOption('detail', 'Detail'), SegmentOption('calendar', 'Kalender')],
          onChanged: (v) => set(() => value = v),
        ),
      )));
      expect(tester.getSemantics(find.text('Detail')), matchesSemantics(isChecked: true, hasCheckedState: true, isInMutuallyExclusiveGroup: true, isButton: true, label: 'Detail', hasTapAction: true, hasFocusAction: true, isFocusable: true));
      await tester.tap(find.text('Kalender'));
      await tester.pumpAndSettle();
      expect(value, 'calendar');
    });

    testWidgets('PeriodNav moves a month back and forward', (tester) async {
      var anchor = DateTime(2026, 12, 6);
      await tester.pumpWidget(app(StatefulBuilder(
        builder: (context, set) => PeriodNav(unit: PeriodUnit.month, anchor: anchor, lang: 'id', onChanged: (d) => set(() => anchor = d)),
      )));
      expect(find.text('Desember 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Berikutnya'));
      await tester.pump();
      expect(find.text('Januari 2027'), findsOneWidget);
      await tester.tap(find.byTooltip('Sebelumnya'));
      await tester.pump();
      await tester.tap(find.byTooltip('Sebelumnya'));
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const Key('periodLabel'))).data, 'November 2026');
    });

    testWidgets('LedgerHero keeps the month label full size on a phone', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(dark: false, accent: '#f06292'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: LedgerHero(
              anchor: DateTime(2026, 10),
              onAnchor: (_) {},
              onSearch: () {},
              exp: 0,
              inc: 0,
              budget: null,
              lang: 'id',
              money: (v, {whole = false, compact = false}) => 'Rp $v',
            ),
          ),
        ),
      ));
      // Drawn at full size, the label is at least the web's 124px wide; squeezed, it shrank to ~44px.
      // getRect, not getSize: only the on-screen rect shows the FittedBox's scale.
      expect(tester.getRect(find.byKey(const Key('periodLabel'))).width, greaterThanOrEqualTo(124));
    });

    testWidgets('showKaskuSheet shows the title and actions, and the close button closes it', (tester) async {
      await tester.pumpWidget(app(Builder(
        builder: (context) => TextButton(
          onPressed: () => showKaskuSheet<void>(context, title: 'Akun baru', actions: [TextButton(onPressed: () {}, child: const Text('Simpan'))], child: const Text('isi')),
          child: const Text('buka'),
        ),
      )));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text('Akun baru'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('isi'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Akun baru'), findsNothing);
    });
  });
}
