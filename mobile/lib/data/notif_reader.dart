// The app's side of the notification reader (Android only): its settings, the transactions waiting
// for an answer, and moving the approved ones into the ledger. The queue itself is kept by Android
// (NotifStore.kt) because it fills while the app is closed.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'notif.dart';
import 'store.dart';

/// An app whose notifications are read, and the account its transactions go to.
typedef NotifApp = ({String pkg, String name, String? accountId});

final _finance = RegExp(
  r'\b(bca|mybca|livin|mandiri|brimo|bri|bni|wondr|bsi|byond|btn|bale|cimb|octo|danamon|d-bank|permata|jago|jenius|neo|seabank|superbank|blu|allo|krom|ocbc|uob|maybank|mega|bank'
  r'|gopay|gojek|ovo|dana|linkaja|shopee|shopeepay|flip|isaku|astrapay|paypal|wise)\b',
  caseSensitive: false,
);

/// True for an app name that looks like a bank or an e-wallet; those come first in the list.
bool looksFinancial(String name) => _finance.hasMatch(name);

class NotifReader extends ChangeNotifier {
  static NotifReader instance = NotifReader();
  static const channel = MethodChannel('kasku/notif');

  /// iOS does not let an app read other apps' notifications.
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  RecordStore? _store;
  String? Function() _user = () => null;
  VoidCallback? _onOpen;

  Map<String, Object?> _config = const {};
  List<Rec> _items = const [];

  /// Android lets the app read notifications, and show its own.
  bool access = false, canNotify = false;

  bool get enabled => _config['enabled'] == true;
  List<NotifApp> get apps => [
    for (final MapEntry(:key, :value) in ((_config['apps'] as Map?) ?? const {}).entries) (pkg: key as String, name: '${(value as Map)['name']}', accountId: value['accountId'] as String?),
  ];

  /// Transactions waiting for an answer, newest first.
  List<Rec> get waiting => _items.where((x) => x['state'] == 'new').toList().reversed.toList();

  /// Starts following the queue for [store]. [user] is the signed-in user; [onOpen] shows the page
  /// when one of the notifications is tapped.
  void attach(RecordStore store, {required String? Function() user, required VoidCallback onOpen}) {
    if (!supported) return;
    _store = store;
    _user = user;
    _onOpen = onOpen;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await refresh();
      if (call.method == 'open') await _opened();
    });
    refresh().then((_) => _opened());
  }

  void detach(RecordStore store) {
    if (_store != store) return;
    channel.setMethodCallHandler(null);
    _store = null;
    _onOpen = null;
  }

  /// The signed-in user changed.
  Future<void> userChanged() async {
    await refresh();
    await _opened();
  }

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null; // not on an Android phone (tests)
    }
  }

  Future<void> _opened() async {
    // A tap while signed out waits for the sign-in.
    if (_user() != null && await _call<bool>('opened') == true) _onOpen?.call();
  }

  Future<void>? _last;

  // One at a time: a list read before an answer must not bring the answered item back.
  Future<void> _run(Future<void> Function() job) {
    final before = _last;
    final run = before == null ? job() : before.then((_) => job());
    late final Future<void> end;
    end = _last = run.catchError((_) {}).whenComplete(() {
      if (identical(_last, end)) _last = null;
    });
    return run;
  }

  /// Reads the state again and moves approved transactions into the ledger.
  Future<void> refresh() => _run(_refresh);

  Future<void> _refresh() async {
    final store = _store;
    if (store == null) return;
    final s = await _call<Map<Object?, Object?>>('state');
    if (s == null || _store != store) return;
    access = s['access'] == true;
    canNotify = s['canNotify'] == true;
    _config = Map<String, Object?>.from(jsonDecode('${s['config']}') as Map);
    _items = [for (final x in jsonDecode('${s['items']}') as List) Rec.from(x as Map)];

    final user = _user();
    // Another account signed in on this phone: the links and the queue were not its own.
    if (user != null && _config['owner'] != null && _config['owner'] != user) {
      await _clear();
    } else {
      if (_items.any((x) => x['state'] == 'raw')) await _call<void>('parse');
      if (user != null) await _record(store);
    }
    notifyListeners();
  }

  Future<void> _record(RecordStore store) async {
    final yes = _items.where((x) => x['state'] == 'add').toList();
    if (yes.isEmpty) return;
    // One already in the ledger was saved by a run that ended before it could tell Android.
    final bills = [
      for (final x in yes)
        if (!store.records.containsKey(x['id'])) billOf(x, store.records, store.settings),
    ];
    // Storage full: they stay queued, and the app says that nothing was saved.
    if (bills.isNotEmpty && !store.putMany(bills)) return;
    await _remove([for (final x in yes) x['id']! as String]);
  }

  Future<void> _remove(List<String> ids) async {
    await _call<void>('remove', ids);
    _items = _items.where((x) => !ids.contains(x['id'])).toList();
  }

  /// Records a waiting transaction. False when it could not be saved (storage full).
  Future<bool> add(Rec item) async {
    final store = _store;
    if (store == null || store.put(billOf(item, store.records, store.settings)) == null) return false;
    await done(item);
    return true;
  }

  /// Takes a transaction off the list: refused, or recorded with the editor.
  Future<void> done(Rec item) => _run(() async {
    await _remove([item['id']! as String]);
    notifyListeners();
  });

  Future<void> _save(Map<String, Object?> Function() patch) => _run(() async {
    _config = {..._config, ...patch(), 'owner': _user()};
    notifyListeners();
    await _call<void>('setConfig', jsonEncode(_config));
  });

  Future<void> setEnabled(bool v) => _save(() => {'enabled': v});

  Future<void> link(NotifApp app) => _save(
    () => {
      'apps': {
        ...?_config['apps'] as Map?,
        app.pkg: {'name': app.name, 'accountId': app.accountId},
      },
    },
  );

  Future<void> unlink(String pkg) => _save(
    () => {
      'apps': {...?_config['apps'] as Map?}..remove(pkg),
    },
  );

  Future<void> _clear() async {
    await _call<void>('clear');
    _config = const {};
    _items = const [];
  }

  /// Forgets the settings and the queue (sign-out).
  Future<void> clear() async {
    if (!supported) return;
    await _run(_clear);
    notifyListeners();
  }

  /// The installed apps, those that look like a bank or an e-wallet first.
  Future<List<({String pkg, String name})>> installed() async {
    final list = [
      for (final x in await _call<List<Object?>>('apps') ?? const []) (pkg: '${(x! as Map)['pkg']}', name: '${(x as Map)['name']}'),
    ];
    return [...list.where((a) => looksFinancial(a.name)), ...list.where((a) => !looksFinancial(a.name))];
  }

  Future<void> openAccess() => _call<void>('openAccess');
  Future<void> openAppInfo() => _call<void>('openAppInfo');
  Future<void> askNotify() => _call<void>('askNotify');
}
