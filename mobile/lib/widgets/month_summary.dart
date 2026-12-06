// The written summary of one month in the reports, a port of MonthSummary in src/Analysis.jsx. It is
// stored per month on the server, so reopening the month costs no AI call.
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../data/ai.dart';
import '../data/logic.dart' show dayKeyOf;
import '../i18n.dart';
import '../ui/tokens.dart';
import '../ui/tool_page.dart' show KaskuButton;
import 'bill_rows.dart' show KaskuCard;

class MonthSummary extends StatefulWidget {
  const MonthSummary({super.key, required this.anchor, required this.lang});
  final DateTime anchor;
  final String lang;

  @override
  State<MonthSummary> createState() => _MonthSummaryState();
}

class _MonthSummaryState extends State<MonthSummary> {
  String? _loaded; // the month whose stored summary has been looked up
  String? _text, _generatedAt;
  String _err = '';
  bool _busy = false;

  String get _month => '${widget.anchor.year}-${'${widget.anchor.month}'.padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MonthSummary old) {
    super.didUpdateWidget(old);
    if (old.anchor.year != widget.anchor.year || old.anchor.month != widget.anchor.month) _load();
  }

  Future<void> _load() async {
    final month = _month;
    setState(() {
      _loaded = null;
      _err = '';
      _text = null;
      _generatedAt = null;
    });
    ({String? text, String? generatedAt}) r = (text: null, generatedAt: null);
    try {
      r = await Ai.instance?.summary(month) ?? r;
    } catch (_) {
      // No stored summary to show; the button still makes one.
    }
    if (!mounted || month != _month) return;
    setState(() {
      _loaded = month;
      _text = r.text;
      _generatedAt = r.generatedAt;
    });
  }

  Future<void> _make() async {
    final lang = widget.lang;
    final month = _month;
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final ai = Ai.instance;
      if (ai == null) throw const AiError('not_configured');
      final r = await ai.call('summary', {'month': month, 'lang': lang, 'today': dayKeyOf(DateTime.now().millisecondsSinceEpoch)}) as Map;
      if (!mounted || month != _month) return;
      setState(() {
        if (r['empty'] == true) {
          _err = tr(lang, 'summaryEmpty');
        } else {
          _text = '${r['text'] ?? ''}';
          _generatedAt = r['generatedAt']?.toString();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _err = tr(lang, aiReasonKey(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final lang = widget.lang;
    final made = _generatedAt == null ? null : DateTime.tryParse(_generatedAt!)?.toLocal();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: KaskuCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(tr(lang, 'summaryTitle'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: k.text)),
                  ),
                  if (_text != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(999)),
                      child: Text(tr(lang, 'aiLabel'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: k.body)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loaded != _month)
                Semantics(
                  label: tr(lang, 'chatThinking'),
                  child: Column(
                    children: [
                      for (final w in [1.0, 0.9, 0.6])
                        FractionallySizedBox(
                          widthFactor: w,
                          child: Container(
                            height: 10,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(color: k.track, borderRadius: BorderRadius.circular(999)),
                          ),
                        ),
                    ],
                  ),
                )
              else if (_text != null)
                Text(_text!, key: const Key('summaryText'), style: TextStyle(fontSize: 14, height: 22 / 14, color: k.text))
              else
                Text(tr(lang, 'summaryIntro'), style: TextStyle(fontSize: 13, color: k.muted)),
              if (made != null) ...[
                const SizedBox(height: 6),
                Text(tr(lang, 'summaryMade').replaceAll('{date}', DateFormat.yMMMd(lang == 'id' ? 'id_ID' : 'en_US').add_Hm().format(made)), style: TextStyle(fontSize: 12, color: k.muted)),
              ],
              if (_err.isNotEmpty) ...[
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: Text(_err, key: const Key('summaryError'), style: TextStyle(fontSize: 13, color: k.expText)),
                ),
              ],
              const SizedBox(height: 12),
              KaskuButton(
                key: const Key('summaryMake'),
                label: tr(lang, _busy ? 'chatThinking' : (_text != null ? 'summaryRegen' : 'summaryCreate')),
                primary: false,
                small: true,
                onPressed: _busy ? null : _make,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
