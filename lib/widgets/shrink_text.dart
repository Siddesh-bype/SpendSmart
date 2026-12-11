import 'package:flutter/material.dart';

/// One line of text that scales down to fit its box instead of overflowing.
///
/// A value is data, not a reason to clip: when a long amount (or a large text
/// scale) does not fit, shrink it rather than let it paint past the container
/// edge or wrap mid-number. [alignment] is where the scaled text sits inside
/// the available width, so right-aligned money columns pass
/// [Alignment.centerRight] and keep a common right edge.
class ShrinkText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final AlignmentGeometry alignment;
  final TextAlign? textAlign;

  const ShrinkText(
    this.text, {
    super.key,
    this.style,
    this.alignment = Alignment.centerLeft,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        textAlign: textAlign,
        style: style,
      ),
    );
  }
}
