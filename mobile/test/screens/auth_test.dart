import 'package:flutter_test/flutter_test.dart';
import 'package:kasku_plus/app.dart';
import 'package:kasku_plus/data/disk.dart';
import 'package:kasku_plus/data/store.dart';
import 'package:kasku_plus/i18n.dart';
import 'package:kasku_plus/sync/api.dart';
import 'package:kasku_plus/sync/session.dart';
import 'package:kasku_plus/sync/sync.dart';
import 'package:kasku_plus/screens/home_shell.dart';
import 'package:material_ui/material_ui.dart';

import '../sync/fake_postgrest.dart';

String t(String k) => tr('en', k);

Future<({FakePostgrest server, Auth auth})> mount(WidgetTester tester) async {
  final server = FakePostgrest();
  final disk = MemoryDisk();
  final store = RecordStore(disk)..setSettings({'lang': 'en'});
  late Auth auth;
  final api = Api(server.client, baseUrl: 'https://x.supabase.co', anonKey: 'anon', token: () => auth.session?.accessToken);
  auth = Auth(api, MemorySessionStore());
  final engine = SyncEngine(store, api, auth, disk);
  await tester.pumpWidget(KaskuApp(store: store, auth: auth, engine: engine));
  return (server: server, auth: auth);
}

Future<void> signUp(WidgetTester tester) async {
  await tester.tap(find.text(t('noAccount')));
  await tester.pump();
  await tester.enterText(find.byKey(const Key('email')), 'new@x.id');
  await tester.enterText(find.byKey(const Key('password')), 'password1');
  await tester.tap(find.byKey(const Key('submit')));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(find.byKey(const Key('code')), code);
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('sign-up asks for the e-mail code; the right one says verified, then opens the ledger', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    expect(find.text(t('verifyTitle')), findsOneWidget);
    expect(find.text(t('verifyIntro').replaceAll('{email}', 'new@x.id')), findsOneWidget);
    expect(find.byKey(const Key('password')), findsNothing);

    await tester.enterText(find.byKey(const Key('code')), '17 28-74');
    expect((tester.widget<TextField>(find.byKey(const Key('code')))).controller!.text, '172874');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(app.auth.session?.userId, 'new@x.id');
    expect(find.text(t('verifiedNow')), findsOneWidget);
    expect(find.text(t('verifiedNowBody').replaceAll('{email}', 'new@x.id')), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);

    await tester.tap(find.byKey(const Key('openApp')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('a code entered after opening the link says the e-mail is already verified', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    app.server.openSignupLink('new@x.id');
    await enterCode(tester, '172874');
    expect(find.text(t('verifiedBefore')), findsOneWidget);
    expect(find.text(t('authCodeBad')), findsNothing);
    expect(app.auth.session?.userId, 'new@x.id');
  });

  testWidgets('an address registered with another password only gets the wrong-code message', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    app.server
      ..passwords['new@x.id'] = 'someone-elses'
      ..openSignupLink('new@x.id');
    await enterCode(tester, '172874');
    expect(find.text(t('authCodeBad')), findsOneWidget);
    expect(app.auth.session, isNull);
  });

  testWidgets('a wrong code says so and keeps the user signed out', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    await tester.enterText(find.byKey(const Key('code')), '000000');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text(t('authCodeBad')), findsOneWidget);
    expect(app.auth.session, isNull);
  });

  testWidgets('a short code is refused before calling the server', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    final before = app.server.requests.length;
    await tester.enterText(find.byKey(const Key('code')), '123');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pump();
    expect(find.text(t('authCodeShort')), findsOneWidget);
    expect(app.server.requests.length, before);
  });

  testWidgets('resend asks the server for a new sign-up e-mail and empties the code field', (tester) async {
    final app = await mount(tester);
    await signUp(tester);
    await tester.enterText(find.byKey(const Key('code')), '000000');
    await tester.tap(find.byKey(const Key('resend')));
    await tester.pumpAndSettle();
    expect(app.server.requests.last.url.path, '/auth/v1/resend');
    expect(find.text(t('codeResent')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('code'))).controller!.text, isEmpty);
  });

  // The link opens the web app, where the new password is set (NewPasswordScreen in src/More.jsx).
  testWidgets('reset sends the link, says where to go on, and returns to sign-in', (tester) async {
    final app = await mount(tester);
    await tester.tap(find.text(t('forgot')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('email')), 'me@x.id');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(app.server.requests.last.url.path, '/auth/v1/recover');
    expect(find.text(t('authResetSent')), findsOneWidget);
    expect(find.byKey(const Key('password')), findsOneWidget);
  });
}
