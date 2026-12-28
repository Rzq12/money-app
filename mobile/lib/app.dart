import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/ai.dart';
import 'data/logic.dart';
import 'data/notif_reader.dart';
import 'data/store.dart';
import 'i18n.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'screens/notif_screen.dart';
import 'sync/session.dart';
import 'sync/sync.dart';
import 'ui/tokens.dart';

/// Root widget: the sign-in screen without a session, the ledger with one. Storage problems
/// (a save refused because the device is full, a damaged file set aside at start-up) are
/// reported here, so the notice appears whichever screen is open.
class KaskuApp extends StatefulWidget {
  const KaskuApp({super.key, required this.store, required this.auth, required this.engine});
  final RecordStore store;
  final Auth auth;
  final SyncEngine engine;

  @override
  State<KaskuApp> createState() => _KaskuAppState();
}

class _KaskuAppState extends State<KaskuApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<Object>? _errors;
  AppLifecycleListener? _life;
  final _navigator = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _notifLife;
  String? _userId;
  bool _notifOpen = false;
  bool _alive = true;

  /// Recurring bills that came due while the app was closed or in the background.
  void _due() {
    if (_alive) runRecurring(widget.store, DateTime.now().millisecondsSinceEpoch);
  }

  void _onAuth() {
    final id = widget.auth.session?.userId;
    if (id == _userId) return;
    _userId = id;
    NotifReader.instance.userChanged();
  }

  /// One of the "record this?" notifications was tapped: the list of what waits for an answer.
  Future<void> _openNotif() async {
    if (_notifOpen || !_alive) return;
    _notifOpen = true;
    await _navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => NotifScreen(store: widget.store)));
    _notifOpen = false;
  }

  @override
  void initState() {
    super.initState();
    final store = widget.store;
    Ai.instance = Ai.make?.call(store) ?? Ai(store: store, api: widget.engine.api, auth: widget.auth);
    _errors = store.errors.listen((_) => _notify('storageFull'));
    if (store.loadErrors.isNotEmpty) {
      store.loadErrors.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) => _notify('storageRecovered'));
    }
    // Transactions approved in a notification while the app was closed, and settings changed in Android.
    _userId = widget.auth.session?.userId;
    widget.auth.addListener(_onAuth);
    NotifReader.instance.attach(store, user: () => widget.auth.session?.userId, onOpen: _openNotif);
    _notifLife = AppLifecycleListener(onResume: NotifReader.instance.refresh);
    // As on the web: the first run waits for the first sync, so a schedule paused or a bill deleted
    // on another device is seen first; after that, every time the app comes back to the front.
    widget.engine.afterFirstSync(() {
      if (!_alive) return;
      _due();
      _life = AppLifecycleListener(onResume: _due);
    });
  }

  void _notify(String key) {
    final lang = '${widget.store.settings['lang'] ?? 'id'}';
    _messenger.currentState?.showSnackBar(SnackBar(content: Text(tr(lang, key))));
  }

  @override
  void dispose() {
    _alive = false;
    _life?.dispose();
    _notifLife.dispose();
    widget.auth.removeListener(_onAuth);
    NotifReader.instance.detach(widget.store);
    _errors?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.auth, widget.store]),
        builder: (context, _) {
          final lang = '${widget.store.settings['lang'] ?? 'id'}';
          final dark = widget.store.settings['dark'] == true;
          // The web app's tokens, accent and dark mode (lib/ui/tokens.dart).
          return MaterialApp(
            title: 'Kasku+',
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: _messenger,
            navigatorKey: _navigator,
            locale: Locale(lang),
            // Date and time pickers in the app's language, like the web's own inputs.
            supportedLocales: const [Locale('id'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(dark: dark, accent: widget.store.settings['theme'] as String?),
            home: widget.auth.session == null
                ? AuthScreen(auth: widget.auth, engine: widget.engine, lang: lang)
                : widget.auth.verified != null
                    ? VerifiedScreen(auth: widget.auth, lang: lang)
                    : HomeShell(store: widget.store, engine: widget.engine, auth: widget.auth),
          );
        },
      );
}
