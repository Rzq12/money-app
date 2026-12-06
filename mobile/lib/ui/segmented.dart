import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// One option of a [Segmented] control.
class SegmentOption<T> {
  const SegmentOption(this.value, this.label);
  final T value;
  final String label;
}

/// One choice out of a few, like Segmented in src/ui.jsx: a track with an indicator that slides
/// under the chosen option. Each option is announced as a radio button.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.value, required this.options, required this.onChanged, this.label});
  final T value;
  final List<SegmentOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final k = KaskuTokens.of(context);
    final chosen = options.indexWhere((o) => o.value == value);
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: k.track,
          borderRadius: BorderRadius.circular(KaskuTokens.rMd),
          border: Border.all(color: k.ring),
        ),
        child: IntrinsicWidth(
          child: Stack(
            children: [
              if (chosen >= 0)
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: motionOf(context, KaskuTokens.dur2),
                    curve: KaskuTokens.ease,
                    alignment: Alignment(options.length == 1 ? 0 : -1 + 2 * chosen / (options.length - 1), 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / options.length,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: k.surface,
                          borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                          boxShadow: [
                            BoxShadow(color: k.ring, spreadRadius: 1),
                            const BoxShadow(color: Color(0x0a000000), blurRadius: 2, offset: Offset(0, 2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final o in options)
                    Expanded(
                      child: Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: o.value == value,
                        button: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(KaskuTokens.rSm),
                          onTap: () => onChanged(o.value),
                          child: Container(
                            height: 32,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              o.label,
                              maxLines: 1,
                              style: TextStyle(
                                color: o.value == value ? k.text : k.body,
                                fontWeight: o.value == value ? FontWeight.w500 : FontWeight.w400,
                                fontSize: 14,
                                letterSpacing: -0.28,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
