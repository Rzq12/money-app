import 'package:material_ui/material_ui.dart';

import '../i18n.dart';
import 'icons.dart';
import 'tokens.dart';

/// Opens a sheet from the bottom, like Sheet in src/ui.jsx: a head with a close button, the title
/// in the middle and [actions] on the right, then [child]. [full] makes it nearly full height.
/// Dragging it down or tapping outside closes it too. Returns what the sheet is popped with.
Future<T?> showKaskuSheet<T>(BuildContext context, {required String title, required Widget child, List<Widget> actions = const [], bool full = false, String lang = 'id'}) {
  final k = KaskuTokens.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: k.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(KaskuTokens.rLg))),
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 560),
    sheetAnimationStyle: AnimationStyle(duration: motionOf(context, const Duration(milliseconds: 280)), curve: KaskuTokens.ease),
    builder: (context) => KaskuSheet(title: title, actions: actions, full: full, lang: lang, child: child),
  );
}

/// The sheet's contents, on their own so they can be tested and reused.
class KaskuSheet extends StatelessWidget {
  const KaskuSheet({super.key, required this.title, required this.child, this.actions = const [], this.full = false, this.lang = 'id'});
  final String title, lang;
  final Widget child;
  final List<Widget> actions;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.92;
    final body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DecoratedBox(
        decoration: BoxDecoration(color: k.surface, border: Border(bottom: BorderSide(color: k.line))),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            IconButton(tooltip: tr(lang, 'close'), onPressed: () => Navigator.of(context).maybePop(), icon: const AppIcon('close')),
            const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: -0.32, fontWeight: FontWeight.w600, color: k.text)),
              ),
            ),
            const SizedBox(width: 6),
            // Keeps the title centred when there are no actions.
            ConstrainedBox(constraints: const BoxConstraints(minWidth: 48), child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.end, children: actions)),
          ]),
        ),
      ),
      Flexible(child: SingleChildScrollView(padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom), child: child)),
    ]);
    return full ? SizedBox(height: height, child: body) : ConstrainedBox(constraints: BoxConstraints(maxHeight: height), child: body);
  }
}
