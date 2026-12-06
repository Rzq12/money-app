import 'package:material_ui/material_ui.dart';

import '../i18n.dart';
import 'tokens.dart';

/// Asks a yes / no question in a small dialog, like confirmAsk in src/ui.jsx: Cancel, and an OK button
/// labelled [okLabel] that is red when [danger]. Tapping outside answers no.
Future<bool> confirmAsk(BuildContext context, String msg, {required String lang, String? okLabel, bool danger = false}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) {
      final k = KaskuTokens.of(context);
      ButtonStyle style(Color bg, Color fg, {bool ring = false}) => TextButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(fontFamily: 'Geist', fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KaskuTokens.rSm),
          side: ring ? BorderSide(color: k.ring) : BorderSide.none,
        ),
      );
      return Dialog(
        backgroundColor: k.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rLg)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  msg,
                  style: TextStyle(fontSize: 15, height: 22 / 15, color: k.text),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(style: style(k.surface, k.text, ring: true), onPressed: () => Navigator.of(context).pop(false), child: Text(tr(lang, 'cancel'))),
                    TextButton(
                      autofocus: true,
                      style: danger ? style(k.exp, Colors.white) : style(k.primary, k.onPrimary),
                      onPressed: () => Navigator.of(context).pop(true),
                      child: Text(okLabel ?? 'OK'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return answer ?? false;
}

/// A message with only an OK button, like notify in src/ui.jsx.
Future<void> notify(BuildContext context, String msg, {required String lang}) => showDialog<void>(
  context: context,
  builder: (context) {
    final k = KaskuTokens.of(context);
    return Dialog(
      backgroundColor: k.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rLg)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                msg,
                style: TextStyle(fontSize: 15, height: 22 / 15, color: k.text),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  autofocus: true,
                  style: TextButton.styleFrom(
                    backgroundColor: k.primary,
                    foregroundColor: k.onPrimary,
                    minimumSize: const Size(64, 40),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaskuTokens.rSm)),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(tr(lang, 'ok')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  },
);
