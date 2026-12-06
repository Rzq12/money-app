// Client for the `ai` Edge Function, a port of src/ai.js. Every caller keeps a non-AI fallback for
// when a call throws. The AI switch and the chat history are per device: they live in settings that
// never sync (only lang, currency, theme, dark and bookId do).
import 'dart:async';
import 'dart:io' show HandshakeException, SocketException;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../sync/api.dart';
import '../sync/session.dart';
import 'logic.dart' show dayKeyOf;
import 'store.dart';

/// Why an AI call failed: off, not_configured, offline, timeout, limit, provider, unauthorized…
class AiError implements Exception {
  const AiError(this.code);
  final String code;
  @override
  String toString() => 'AiError($code)';
}

/// The i18n key of the short reason shown to the user (aiReason in src/ai.js).
String aiReasonKey(Object e) {
  const known = {'bad_output', 'limit', 'not_configured', 'off', 'offline', 'provider', 'provider_busy', 'timeout', 'unauthorized'};
  final code = e is AiError ? e.code : 'provider';
  return 'aiErr_${known.contains(code) ? code : 'provider'}';
}

class Ai extends ChangeNotifier {
  Ai({required this.store, this.api, this.auth});
  final RecordStore store;
  final Api? api;
  final Auth? auth;

  /// The app's instance, made when the app starts (KaskuApp).
  static Ai? instance;

  /// Tests set this to build the instance with a fake server.
  static Ai Function(RecordStore store)? make;

  /// AI calls left today, as the server last said; null until a call answers.
  int? remaining;

  /// False once the server said AI is not set up there; null until then.
  bool? configured;

  bool get off => store.settings['aiOff'] == true;
  void setOff(bool v) {
    store.setSettings({'aiOff': v});
    notifyListeners();
  }

  /// Names the user's own categories and wallets so the model can only pick from them.
  Map<String, Object?> context() {
    final lang = '${store.settings['lang'] ?? 'id'}';
    return {
      'lang': lang,
      'today': dayKeyOf(DateTime.now().millisecondsSinceEpoch),
      'categories': [
        for (final c in live(store.records, 'category')) {'id': c['id'], 'name': nameOf(c, lang), 'type': c['type']},
      ],
      'accounts': [
        for (final a in live(store.records, 'account'))
          if (a['archived'] != true) {'id': a['id'], 'name': nameOf(a, lang)},
      ],
    };
  }

  Future<void> _fresh() async {
    final ok = await auth?.ensureFresh().then((v) => v, onError: (Object _) => throw const AiError('offline'));
    if (ok == false) throw const AiError('unauthorized');
  }

  /// Runs one AI [task] and returns its result. Throws [AiError].
  Future<Object?> call(String task, Map<String, Object?> payload) async {
    if (off) throw const AiError('off');
    if (api == null || api!.baseUrl.isEmpty) throw const AiError('not_configured');
    await _fresh();
    Object? data;
    var status = 200;
    try {
      data = await api!.call('/functions/v1/ai', method: 'POST', body: {'task': task, 'payload': payload}, wait: const Duration(seconds: 40));
    } on ApiException catch (e) {
      status = e.status;
      data = e.body;
    } on TimeoutException {
      throw const AiError('timeout');
    } on SocketException {
      throw const AiError('offline');
    } on HandshakeException {
      throw const AiError('offline');
    } on http.ClientException {
      throw const AiError('offline');
    }
    final m = data is Map ? data : const {};
    if (m['remaining'] is num) remaining = (m['remaining'] as num).toInt();
    if (status >= 300 || m['ok'] != true) {
      final err = m['error'] as String?;
      if (err == 'not_configured' || (err == null && status == 404)) configured = false;
      if (err == 'limit') remaining = 0;
      notifyListeners();
      throw AiError(err ?? (status == 404 ? 'not_configured' : 'provider'));
    }
    configured = true;
    notifyListeners();
    return m['result'];
  }

  /// The stored summary of 'YYYY-MM', with nulls when there is none.
  Future<({String? text, String? generatedAt})> summary(String month) async {
    if (off || api == null || api!.baseUrl.isEmpty || (auth != null && auth!.session == null)) return (text: null, generatedAt: null);
    await _fresh();
    final rows = await api!.call('/rest/v1/ai_summaries?select=text,generated_at&month=eq.$month');
    if (rows is List && rows.isNotEmpty && rows.first is Map) {
      final r = rows.first as Map;
      return (text: r['text'] as String?, generatedAt: r['generated_at']?.toString());
    }
    return (text: null, generatedAt: null);
  }
}
