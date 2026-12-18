import 'package:flutter/material.dart';

import 'alpha_theme.dart';

/// Плакат: светлый лист, одна огромная цифра и одна кнопка. Ни колец, ни
/// графиков — только ответ на вопрос «сколько осталось и включено ли».
Color get _paper => alphaPalette.background;
Color get _ink => alphaPalette.secondary;
Color get _muted => alphaPalette.muted;
Color get _accent => alphaPalette.accent;
Color get _line => alphaPalette.line;

/// Верхняя строка: имя, код страны, статус точкой.
class PosterHeader extends StatelessWidget {
  const PosterHeader({super.key, required this.country, required this.connected, required this.connecting, required this.onTap});
  final String country;
  final bool connected;
  final bool connecting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = connecting ? 'подключаемся' : (connected ? 'включено' : 'выключено');
    return Row(children: [
      Text('ALPHAVPN',
          style: TextStyle(fontSize: 11, letterSpacing: 2.4, fontWeight: FontWeight.w800, color: _ink)),
      const Spacer(),
      GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Row(children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: connected ? _accent : (connecting ? const Color(0xFFD99A00) : _muted),
            ),
          ),
          const SizedBox(width: 6),
          Text(status, style: TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Text(country, style: TextStyle(fontSize: 11, color: _ink, fontWeight: FontWeight.w800)),
        ]),
      ),
    ]);
  }
}

/// Гигантская цифра: остаток трафика.
class PosterFigure extends StatelessWidget {
  const PosterFigure({super.key, required this.value, required this.unit, required this.caption, required this.note});
  final String value;
  final String unit;
  final String caption;
  final String note;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(caption,
              style: TextStyle(fontSize: 10.5, letterSpacing: 2.6, fontWeight: FontWeight.w800, color: _accent)),
          const SizedBox(height: 2),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 118,
                      height: .92,
                      letterSpacing: -6,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    )),
              ),
            ),
            const SizedBox(width: 6),
            Text(unit, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _ink)),
          ]),
          const SizedBox(height: 6),
          Text(note, style: TextStyle(fontSize: 12, color: _muted, height: 1.35)),
        ],
      );
}

/// Строка из двух фактов, разделённая тонкой линией.
class PosterFacts extends StatelessWidget {
  const PosterFacts({super.key, required this.items});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 1, height: 34, color: _line, margin: const EdgeInsets.symmetric(horizontal: 14)),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(items[i].$1, style: TextStyle(fontSize: 10.5, letterSpacing: .8, color: _muted)),
              const SizedBox(height: 3),
              Text(items[i].$2, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
            ]),
          ],
        ],
      );
}

/// Чёрная кнопка во всю ширину.
class PosterButton extends StatelessWidget {
  const PosterButton({super.key, required this.label, required this.onTap, this.busy = false});
  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: busy ? null : onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 58,
          alignment: Alignment.center,
          color: _ink,
          child: Text(label,
              style: TextStyle(
                fontSize: 13.5,
                letterSpacing: 2.2,
                fontWeight: FontWeight.w800,
                color: _paper,
              )),
        ),
      );
}

/// Нижние текстовые ссылки вместо таббара.
class PosterLinks extends StatelessWidget {
  const PosterLinks({super.key, required this.items});
  final List<(String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 18),
            GestureDetector(
              onTap: items[i].$2,
              behavior: HitTestBehavior.opaque,
              child: Text(items[i].$1,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _muted,
                    decoration: TextDecoration.underline,
                    decorationColor: _line,
                  )),
            ),
          ],
        ],
      );
}
