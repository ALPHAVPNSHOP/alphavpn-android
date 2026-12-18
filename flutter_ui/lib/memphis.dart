import 'package:flutter/material.dart';

/// Neo-memphis design language: thick ink borders, hard offset shadows,
/// square corners everywhere except the round power button.
class Mm {
  const Mm._();

  static const cream = Color(0xFFFDF7E7);
  static const ink = Color(0xFF111111);
  static const blue = Color(0xFF2B4EFF);
  static const yellow = Color(0xFFFFD23F);
  static const red = Color(0xFFFF4D3D);
  static const green = Color(0xFF00C46A);
  static const grey = Color(0xFF8A8577);
  static const white = Color(0xFFFFFFFF);
  static const blueTint = Color(0xFFC9D4FF);

  static const borderWidth = 3.0;
}

TextStyle mmDisplay({double size = 13, Color color = Mm.ink, double spacing = -.3, double height = 1.1}) => TextStyle(
      fontFamily: 'Unbounded',
      fontSize: size,
      color: color,
      fontWeight: FontWeight.w800,
      letterSpacing: spacing,
      height: height,
      fontVariations: const [FontVariation('wght', 800)],
    );

TextStyle mmBody({double size = 12, Color color = Mm.ink, FontWeight weight = FontWeight.w600, double? spacing, double height = 1.3}) =>
    TextStyle(
      fontFamily: 'GolosText',
      fontSize: size,
      color: color,
      fontWeight: weight,
      letterSpacing: spacing,
      height: height,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
    );

TextStyle mmLabel({double size = 8, Color color = Mm.grey, double spacing = 1.4}) =>
    mmBody(size: size, color: color, weight: FontWeight.w800, spacing: spacing, height: 1.2);

/// White (or tinted) slab with a 3px ink border and a hard shadow.
class MmBlock extends StatelessWidget {
  const MmBlock({
    super.key,
    required this.child,
    this.color = Mm.white,
    this.padding = const EdgeInsets.all(11),
    this.shadow = 5,
    this.onTap,
  });

  final Widget child;
  final Color color;
  final EdgeInsets padding;
  final double shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: Mm.ink, width: Mm.borderWidth),
        boxShadow: shadow <= 0
            ? null
            : [BoxShadow(color: Mm.ink, offset: Offset(shadow, shadow), blurRadius: 0)],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: box);
  }
}

/// Full-width status strip.
class MmBand extends StatelessWidget {
  const MmBand({
    super.key,
    required this.text,
    this.background = Mm.ink,
    this.textColor = Mm.cream,
    this.dotColor = Mm.green,
    this.dense = false,
  });

  final String text;
  final Color background;
  final Color textColor;
  final Color dotColor;
  final bool dense;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 11, vertical: dense ? 7 : 9),
        color: background,
        child: Row(children: [
          if (dotColor.a > 0) ...[
            Container(width: 8, height: 8, color: dotColor),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mmBody(
                size: dense ? 7 : 9.5,
                color: textColor,
                weight: FontWeight.w800,
                spacing: dense ? .9 : 1.6,
              ),
            ),
          ),
        ]),
      );
}

/// Rotated sticker used for the days counter.
class MmChip extends StatelessWidget {
  const MmChip({super.key, required this.text, this.color = Mm.yellow, this.textColor = Mm.ink, this.angle = .05});

  final String text;
  final Color color;
  final Color textColor;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(color: color, border: Border.all(color: Mm.ink, width: Mm.borderWidth)),
          child: Text(text, style: mmDisplay(size: 8, color: textColor, spacing: .3)),
        ),
      );
}

/// One of the three coloured readings under the power button.
class MmStat extends StatelessWidget {
  const MmStat({super.key, required this.label, required this.value, this.color = Mm.white, this.valueColor});

  final String label;
  final String value;
  final Color color;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Expanded(
        child: MmBlock(
          color: color,
          shadow: 4,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: mmLabel(size: 6.5, color: valueColor ?? Mm.ink).copyWith(color: (valueColor ?? Mm.ink).withValues(alpha: .8))),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, maxLines: 1, style: mmDisplay(size: 13, color: valueColor ?? Mm.ink, spacing: -.5)),
              ),
            ],
          ),
        ),
      );
}

/// Wide action slab.
class MmPrimaryButton extends StatelessWidget {
  const MmPrimaryButton({
    super.key,
    required this.label,
    this.color = Mm.blue,
    this.textColor = Colors.white,
    this.onTap,
    this.icon,
  });

  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          decoration: BoxDecoration(
            color: color,
            border: Border.all(color: Mm.ink, width: Mm.borderWidth),
            boxShadow: const [BoxShadow(color: Mm.ink, offset: Offset(5, 5), blurRadius: 0)],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: textColor), const SizedBox(width: 8)],
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: mmDisplay(size: 10, color: textColor, spacing: .6)),
            ),
          ]),
        ),
      );
}
