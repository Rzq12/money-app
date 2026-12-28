import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../data/store.dart' show StorageFullException;
import '../i18n.dart';
import '../sync/api.dart';
import '../sync/session.dart';
import '../sync/sync.dart';

enum _Mode { signIn, signUp, verify, reset }

/// Sign in, sign up or reset the password, as AuthScreen in src/More.jsx. A new account is
/// confirmed here with the code from the sign-up e-mail ([_Mode.verify]).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.auth, required this.engine, required this.lang});
  final Auth auth;
  final SyncEngine engine;
  final String lang;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  String? _error;
  String? _ok;

  String t(String key) => tr(widget.lang, key);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go(_Mode m, {String? ok}) => setState(() {
        _mode = m;
        _error = null;
        _ok = ok;
        _code.clear();
      });

  String _explain(ApiException e) {
    final m = '${e.message} ${e.code ?? ''}';
    if (RegExp('invalid login|invalid_credentials', caseSensitive: false).hasMatch(m)) return t('authBad');
    if (_mode == _Mode.verify && RegExp('otp_expired|token has expired|invalid', caseSensitive: false).hasMatch(m)) return t('authCodeBad');
    if (RegExp('already registered|already exists', caseSensitive: false).hasMatch(m)) return t('authExists');
    if (e.status == 429) return t('authTooMany');
    return e.message;
  }

  /// Runs [action], turning its failures into the message under the fields.
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _error = null;
      _ok = null;
      _busy = true;
    });
    try {
      await action();
    } on StorageFullException {
      // The app-wide storage notice already says what happened; the user stays signed out.
      _error = null;
    } on ApiException catch (e) {
      _error = _explain(e);
    } on IOException {
      // No network, DNS, or a TLS failure (captive portal): all read as "you need a connection".
      _error = t('authOffline');
    } on http.ClientException {
      _error = t('authOffline');
    } on TimeoutException {
      _error = t('authOffline');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!widget.engine.configured) return setState(() => _error = t('notConfigured'));
    final email = _email.text.trim();
    final pw = _password.text;
    if ((_mode == _Mode.signIn || _mode == _Mode.signUp) && pw.length < 8) return setState(() => _error = t('authShort'));
    if (_mode == _Mode.verify && _code.text.length < 6) return setState(() => _error = t('authCodeShort'));
    await _run(() async {
      switch (_mode) {
        case _Mode.signIn:
          try {
            await widget.engine.afterSignIn(await widget.auth.signIn(email, pw));
          } on ApiException catch (e) {
            if (!RegExp('not confirmed', caseSensitive: false).hasMatch('${e.message} ${e.code ?? ''}')) rethrow;
            // An account that was never confirmed: send a fresh code and ask for it.
            try {
              await widget.auth.resendSignup(email);
            } catch (_) {
              // The code from the first e-mail may still work.
            }
            _go(_Mode.verify, ok: t('authUnconfirmed'));
          }
        case _Mode.signUp:
          final s = await widget.auth.signUp(email, pw);
          if (s == null) {
            _go(_Mode.verify);
          } else {
            await widget.engine.afterSignIn(s);
          }
        case _Mode.verify:
          await widget.engine.afterSignIn(await widget.auth.verifySignup(email, _code.text, _password.text));
        case _Mode.reset:
          await widget.auth.recover(email);
          _ok = t('authResetSent');
          _mode = _Mode.signIn;
      }
    });
  }

  Future<void> _resend() => _run(() async {
        await widget.auth.resendSignup(_email.text.trim());
        // The old code no longer works once a new one is sent, so the field starts empty again.
        _code.clear();
        _ok = t('codeResent');
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = switch (_mode) { _Mode.signIn => t('signInTitle'), _Mode.signUp => t('signUpTitle'), _Mode.verify => t('verifyTitle'), _Mode.reset => t('resetTitle') };
    final action = switch (_mode) { _Mode.signIn => t('signIn'), _Mode.signUp => t('signUp'), _Mode.verify => t('verifySend'), _Mode.reset => t('resetSend') };
    final intro = switch (_mode) {
      _Mode.reset => t('resetIntro'),
      _Mode.verify => t('verifyIntro').replaceAll('{email}', _email.text.trim()),
      _ => t('authIntro'),
    };
    final hasPassword = _mode == _Mode.signIn || _mode == _Mode.signUp;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(intro, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 24),
                  if (_mode == _Mode.verify)
                    TextField(
                      key: const Key('code'),
                      controller: _code,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 8, fontFeatures: const [FontFeature.tabularFigures()]),
                      decoration: InputDecoration(labelText: t('code'), border: const OutlineInputBorder()),
                      onSubmitted: (_) => _submit(),
                    )
                  else
                    TextField(
                      key: const Key('email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: InputDecoration(labelText: t('email'), border: const OutlineInputBorder()),
                    ),
                  if (hasPassword) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('password'),
                      controller: _password,
                      obscureText: true,
                      autofillHints: [_mode == _Mode.signUp ? AutofillHints.newPassword : AutofillHints.password],
                      decoration: InputDecoration(labelText: t('password'), border: const OutlineInputBorder()),
                      onSubmitted: (_) => _submit(),
                    ),
                  ],
                  if (_error != null || _ok != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(_error ?? _ok!, style: theme.textTheme.bodyMedium?.copyWith(color: _error != null ? theme.colorScheme.error : theme.colorScheme.primary)),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(key: const Key('submit'), onPressed: _busy ? null : _submit, child: Text(action)),
                  const SizedBox(height: 8),
                  if (_mode == _Mode.verify) ...[
                    TextButton(key: const Key('resend'), onPressed: _busy ? null : _resend, child: Text(t('resendCode'))),
                    TextButton(onPressed: () => _go(_Mode.signUp), child: Text(t('changeEmail'))),
                  ],
                  if (_mode == _Mode.signIn) TextButton(onPressed: () => _go(_Mode.reset), child: Text(t('forgot'))),
                  if (_mode != _Mode.signIn) TextButton(onPressed: () => _go(_Mode.signIn), child: Text(t('haveAccount'))),
                  if (_mode == _Mode.signIn || _mode == _Mode.reset) TextButton(onPressed: () => _go(_Mode.signUp), child: Text(t('noAccount'))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Says that a new account's e-mail address is verified, before the ledger opens, as VerifiedScreen
/// in src/More.jsx. The link in the e-mail opens that web page instead of this one.
class VerifiedScreen extends StatelessWidget {
  const VerifiedScreen({super.key, required this.auth, required this.lang});
  final Auth auth;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final before = auth.verified == Verified.before;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(
                  liveRegion: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr(lang, before ? 'verifiedBefore' : 'verifiedNow'), style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(tr(lang, before ? 'verifiedBeforeBody' : 'verifiedNowBody').replaceAll('{email}', auth.session?.email ?? ''), style: theme.textTheme.bodyMedium),
                  ]),
                ),
                const SizedBox(height: 20),
                FilledButton(key: const Key('openApp'), onPressed: auth.seenVerified, child: Text(tr(lang, 'openApp'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
