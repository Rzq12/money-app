import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/disk.dart';
import 'data/notif.dart';
import 'data/photos.dart';
import 'data/store.dart';
import 'env.dart';
import 'sync/api.dart';
import 'sync/session.dart';
import 'sync/sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final support = await getApplicationSupportDirectory();
  final disk = FileDisk(Directory('${support.path}${Platform.pathSeparator}kasku'));
  final store = RecordStore(disk);
  // Receipt photos stay on this device, next to the records but never synced.
  PhotoStore.instance = FilePhotoStore(Directory('${support.path}${Platform.pathSeparator}photos'));
  late final Auth auth;
  final api = Api(http.Client(), baseUrl: Env.baseUrl, anonKey: Env.supabaseKey, token: () => auth.session?.accessToken);
  auth = Auth(api, SecureSessionStore());
  await auth.load();
  final engine = SyncEngine(store, api, auth, disk)
    ..start(online: Connectivity().onConnectivityChanged.map((r) => !r.contains(ConnectivityResult.none)));
  runApp(KaskuApp(store: store, auth: auth, engine: engine));
}

/// Reads caught notifications without a screen, in the engine NotifParser.kt starts. It only reads
/// the ledger's files (for the rules, names and language); the app is their only writer.
@pragma('vm:entry-point')
Future<void> notifMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('kasku/notif-parse');
  while (true) {
    final job = await channel.invokeMapMethod<String, Object?>('take');
    if (job == null) return;
    final store = RecordStore(FileDisk(Directory(job['dir']! as String)));
    final apps = (jsonDecode(job['config']! as String) as Map)['apps'] as Map? ?? const {};
    final items = [for (final x in jsonDecode(job['items']! as String) as List) Rec.from(x as Map)];
    await channel.invokeMethod<void>('parsed', {
      'ids': [for (final x in items) x['id']],
      'items': jsonEncode([for (final x in items) ?parseItem(x, store.records, store.settings, (apps[x['pkg']] as Map?)?['accountId'] as String?)]),
    });
    store.dispose();
  }
}
