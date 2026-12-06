// The expandable chat bubble on the ledger, a port of src/ChatBubble.jsx: a round chat button that
// unfolds into suggestion pills. Once per app session the pills unfold by themselves shortly after the
// ledger opens, and fold back if left alone. A pill opens the chat, with its question already sent or
// ready to type. With AI off only the plain "ask something" pill is offered.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../screens/chat_screen.dart';
import '../ui/icons.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart' show e2Of;

class ChatBubble extends StatefulWidget {
  const ChatBubble({super.key, required this.store});
  final RecordStore store;

  /// The automatic unfold plays once per app session, not on every return to the ledger.
  static bool teased = false;

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble> {
  static const _showAfter = Duration(milliseconds: 1200), _hideAfter = Duration(seconds: 6);
  bool _open = false;
  Timer? _show, _hide;

  @override
  void initState() {
    super.initState();
    if (ChatBubble.teased) return;
    ChatBubble.teased = true;
    _show = Timer(_showAfter, () {
      if (!mounted) return;
      setState(() => _open = true);
      _hide = Timer(_hideAfter, () {
        if (mounted) setState(() => _open = false);
      });
    });
  }

  @override
  void dispose() {
    _show?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  /// Once touched, the automatic fold no longer applies.
  void _keep() => _hide?.cancel();

  void _go(String? q) {
    setState(() => _open = false);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(store: widget.store, ask: q, focus: q == null)));
  }

  @override
  Widget build(BuildContext context) {
    final ai = Ai.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, ?ai]),
      builder: (context, _) {
        final k = KaskuTokens.of(context);
        final lang = '${widget.store.settings['lang'] ?? 'id'}';
        final pills = <({String key, String label, String? q})>[
          (key: 'cbAsk', label: tr(lang, 'cbAsk'), q: null),
          if (!(ai?.off ?? false)) ...[(key: 'cbSpend', label: tr(lang, 'cbSpend'), q: tr(lang, 'cbSpendQ')), (key: 'cbAnalyse', label: tr(lang, 'cbAnalyse'), q: tr(lang, 'cbAnalyseQ'))],
        ];
        final dur = motionOf(context, KaskuTokens.dur2);
        final shadow = [...e2Of(k), const BoxShadow(color: Color(0x47000000), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -6)];
        return TapRegion(
          onTapOutside: (_) {
            if (_open) setState(() => _open = false);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, p) in pills.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: IgnorePointer(
                    ignoring: !_open,
                    child: AnimatedOpacity(
                      opacity: _open ? 1 : 0,
                      duration: dur,
                      curve: Interval(_open ? (pills.length - 1 - i) * 0.12 : 0, 1, curve: KaskuTokens.ease),
                      child: AnimatedSlide(
                        offset: _open ? Offset.zero : const Offset(0, 0.2),
                        duration: dur,
                        curve: KaskuTokens.ease,
                        child: ExcludeSemantics(
                          excluding: !_open,
                          child: DecoratedBox(
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: shadow),
                            child: Material(
                              color: k.surface,
                              shape: const StadiumBorder(),
                              child: InkWell(
                                key: Key(p.key),
                                customBorder: const StadiumBorder(),
                                onTap: () => _go(p.q),
                                child: Container(
                                  constraints: BoxConstraints(minHeight: 40, maxWidth: MediaQuery.sizeOf(context).width - 32),
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (i == 0) ...[AppIcon('chat', size: 14, color: k.text), const SizedBox(width: 6)],
                                      Flexible(
                                        child: Text(p.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: k.text)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Semantics(
                button: true,
                expanded: _open,
                label: tr(lang, _open ? 'cbClose' : 'cbOpen'),
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: shadow),
                  child: Material(
                    color: k.surface,
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const Key('chatBubble'),
                      customBorder: const CircleBorder(),
                      onTap: () {
                        _keep();
                        setState(() => _open = !_open);
                      },
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: motionOf(context, KaskuTokens.dur1),
                            transitionBuilder: (c, a) => RotationTransition(
                              turns: Tween(begin: 0.75, end: 1.0).animate(a),
                              child: FadeTransition(opacity: a, child: c),
                            ),
                            child: AppIcon(_open ? 'close' : 'chat', key: ValueKey(_open), size: _open ? 20 : 22, color: k.text),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
