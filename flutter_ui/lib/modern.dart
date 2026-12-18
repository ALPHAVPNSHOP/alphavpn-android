import 'package:flutter/material.dart';

import 'alpha_theme.dart';
import 'pulse.dart';

/// Modern, restrained design system: neutral surfaces, one accent, soft cards.
class M {
  const M._();

  static Color get bg => alphaPalette.background;
  static Color get card => alphaPalette.panel;
  static Color get card2 => Color.lerp(alphaPalette.panel, alphaPalette.background, .55)!;
  static Color get line => alphaPalette.line;
  static Color get accent => alphaPalette.accent;
  static Color get muted => alphaPalette.muted;
  static bool get dark => alphaPalette.brightness == Brightness.dark;
  static Color get ink => dark ? const Color(0xFFF2F4F7) : const Color(0xFF0F1115);
  static Color get red => const Color(0xFFD92D20);

  static const radius = 22.0;

  static List<BoxShadow> get shadow => dark
      ? const []
      : const [
          BoxShadow(color: Color(0x0A101828), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x14101828), blurRadius: 26, offset: Offset(0, 12), spreadRadius: -18),
        ];
}

TextStyle mText({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? spacing,
  double height = 1.3,
}) =>
    TextStyle(
      fontFamily: 'GolosText',
      fontSize: size,
      fontWeight: weight,
      color: color ?? M.ink,
      letterSpacing: spacing,
      height: height,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
    );

class MCard extends StatelessWidget {
  const MCard({super.key, required this.child, this.padding = EdgeInsets.zero, this.margin = const EdgeInsets.symmetric(horizontal: 14)});

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: M.card,
          borderRadius: BorderRadius.circular(M.radius),
          border: Border.all(color: M.line),
          boxShadow: M.shadow,
        ),
        child: child,
      );
}

/// Green "Защищено" / grey "Не защищено" badge.
class MPill extends StatelessWidget {
  const MPill({super.key, required this.active, required this.text});

  final bool active;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = active ? M.accent : M.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: active ? M.accent.withValues(alpha: .12) : M.card2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Text(text, style: mText(size: 12, weight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

enum MButtonKind { primary, ghost, busy }

class MButton extends StatelessWidget {
  const MButton({
    super.key,
    required this.label,
    this.subtitle,
    this.kind = MButtonKind.primary,
    this.onTap,
    this.onLongPress,
  });

  final String label;
  final String? subtitle;
  final MButtonKind kind;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    late Color background;
    late Color foreground;
    late BoxBorder? border;
    switch (kind) {
      case MButtonKind.primary:
        background = M.dark ? Colors.white : const Color(0xFF0F1115);
        foreground = M.dark ? const Color(0xFF0A0B0D) : Colors.white;
        border = null;
      case MButtonKind.ghost:
        background = M.card;
        foreground = M.red;
        border = Border.all(color: M.line);
      case MButtonKind.busy:
        background = M.card2;
        foreground = M.muted;
        border = null;
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
          border: border,
          boxShadow: kind == MButtonKind.primary || kind == MButtonKind.ghost ? M.shadow : null,
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label, style: mText(size: 15, weight: FontWeight.w600, color: foreground, spacing: -.1)),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle!, style: mText(size: 11, color: foreground.withValues(alpha: .65))),
            ),
        ]),
      ),
    );
  }
}

/// One line inside a grouped list.
class MRow extends StatelessWidget {
  const MRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(children: [
        if (icon != null) ...[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, size: 16, color: M.muted),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: mText(size: 13.5, weight: FontWeight.w500)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: mText(size: 11.5, color: M.muted)),
              ),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ]),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

/// Grouped card with hairline dividers between rows.
class MRows extends StatelessWidget {
  const MRows({super.key, required this.children, this.margin = const EdgeInsets.fromLTRB(14, 12, 14, 0)});

  final List<Widget> children;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        decoration: BoxDecoration(
          color: M.card,
          borderRadius: BorderRadius.circular(M.radius),
          border: Border.all(color: M.line),
          boxShadow: M.shadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: M.line, margin: const EdgeInsets.only(left: 56)),
            children[i],
          ],
        ]),
      );
}

/// Bottom bar: four destinations, accent on the active one.
class MTabBar extends StatelessWidget {
  const MTabBar({super.key, required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  static const _items = <(IconData, String)>[
    (Icons.shield_outlined, 'Защита'),
    (Icons.credit_card_outlined, 'Подписка'),
    (Icons.tune_rounded, 'Настройки'),
    (Icons.emoji_events_outlined, 'Квесты'),
  ];

  @override
  Widget build(BuildContext context) {
    if (alphaPalette.terminal) return _terminalBar();
    return Container(
        key: const ValueKey('modern-nav'),
        decoration: BoxDecoration(
          color: M.card,
          border: Border(top: BorderSide(color: M.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => onTap(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(
                          i == index ? _active(i) : _items[i].$1,
                          size: 21,
                          color: i == index ? M.accent : M.muted,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _items[i].$2,
                          style: mText(
                            size: 10,
                            weight: FontWeight.w500,
                            color: i == index ? M.accent : M.muted,
                          ),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  }

  /// Пульс: активная вкладка — лаймовый блок, подписи моноширинные.
  Widget _terminalBar() => Container(
        key: const ValueKey('modern-nav'),
        decoration: const BoxDecoration(
          color: P.panel2,
          border: Border(top: BorderSide(color: P.line, width: 2)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onTap(i),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: i == index ? P.lime : Colors.transparent,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                i == index ? _active(i) : _items[i].$1,
                                size: 18,
                                color: i == index ? P.bg : P.muted,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _items[i].$2.toUpperCase(),
                                style: P.text(
                                  size: 8.5,
                                  weight: FontWeight.w700,
                                  color: i == index ? P.bg : P.muted,
                                  spacing: .6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  IconData _active(int i) => switch (i) {
        0 => Icons.shield_rounded,
        1 => Icons.credit_card_rounded,
        2 => Icons.tune_rounded,
        _ => Icons.emoji_events_rounded,
      };
}

/// Заголовок вкладки: крупный титул, короткая подпись, действие справа.
class MPageHeader extends StatelessWidget {
  const MPageHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 14, 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: mText(size: 25, weight: FontWeight.w600, spacing: -.6, height: 1.15)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(subtitle!, style: mText(size: 12.5, color: M.muted, height: 1.35)),
                  ),
              ]),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// Метка раздела над группой строк.
class MSection extends StatelessWidget {
  const MSection(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: mText(size: 12, weight: FontWeight.w600, color: M.muted, spacing: .2))),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Строка-пояснение: иконка, текст и необязательное действие.
class MNote extends StatelessWidget {
  const MNote(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.action, this.onAction, this.margin = const EdgeInsets.fromLTRB(14, 12, 14, 0)});

  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius), border: Border.all(color: M.line)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 17, color: M.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: mText(size: 12, color: M.muted, height: 1.45))),
          if (action != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: mText(size: 12.5, weight: FontWeight.w600, color: M.accent)),
            ),
          ],
        ]),
      );
}

/// Тонкий индикатор прогресса на всю ширину карточки.
class MProgress extends StatelessWidget {
  const MProgress({super.key, required this.value, this.height = 5});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: height,
          backgroundColor: M.card2,
          valueColor: AlwaysStoppedAnimation(M.accent),
        ),
      ),
      );
}

/// Пара «подпись — значение» для карточек со сводкой.
class MKeyValue extends StatelessWidget {
  const MKeyValue({super.key, required this.label, required this.value, this.big = false});

  final String label;
  final String value;
  final bool big;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: mText(size: 11, color: M.muted)),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: mText(size: big ? 17 : 13.5, weight: FontWeight.w600),
        ),
      ]);
}
