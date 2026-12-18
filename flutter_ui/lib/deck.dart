import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'alpha_theme.dart';

/// Диск: главный экран держится на одном объекте — кольце трафика с кнопкой
/// в центре. Всё остальное живёт в шторках снизу.
Color get _bg => alphaPalette.background;
Color get _panel => alphaPalette.panel;
Color get _line => alphaPalette.line;
Color get _ink => alphaPalette.secondary;
Color get _muted => alphaPalette.muted;
Color get _in => alphaPalette.accent;

const _outCoral = Color(0xFFFF8A5B);

/// Кольца входящего и исходящего потока вокруг кнопки подключения.
class DeckDial extends StatelessWidget {
  const DeckDial({
    super.key,
    required this.connected,
    required this.connecting,
    required this.inRate,
    required this.outRate,
    required this.ping,
    required this.onTap,
    this.size = 272,
  });

  final bool connected;
  final bool connecting;
  final double inRate;
  final double outRate;
  final int? ping;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Логарифмическая шкала: кольцо доходит до края около 100 Мбит/с, поэтому
    // и 2, и 80 Мбит/с читаются как разные величины, а не как «полный круг».
    double frac(double rate) =>
        rate <= 0 ? 0 : (math.log(1 + rate) / math.log(101)).clamp(0.0, 1.0);
    final inFrac = frac(inRate);
    final outFrac = frac(outRate);
    final live = connected || connecting;
    final speed = connected ? (inRate + outRate) : 0.0;

    return Semantics(
      button: true,
      label: connected ? 'Отключить VPN' : 'Подключить VPN',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _DialPainter(
              inFrac: inFrac,
              outFrac: outFrac,
              active: live,
              connecting: connecting,
              inColor: _in,
              outColor: _outCoral,
              track: _line,
            ),
            child: Center(
              child: Container(
                width: size * .56,
                height: size * .56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected ? _panel : _in,
                  border: Border.all(color: connected ? _line : Colors.transparent, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: (connected ? Colors.black : _in).withValues(alpha: connected ? .45 : .30),
                      blurRadius: connected ? 26 : 34,
                      spreadRadius: connected ? 0 : 2,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      connected ? speed.toStringAsFixed(1) : 'ВКЛ',
                      style: TextStyle(
                        fontSize: connected ? size * .145 : size * .072,
                        fontWeight: FontWeight.w800,
                        letterSpacing: connected ? -1.5 : 2.2,
                        height: 1,
                        color: connected ? _ink : const Color(0xFF07120C),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(connected ? 'Мбит/с' : 'подключить',
                        style: TextStyle(fontSize: size * .038, color: connected ? _muted : _muted.withValues(alpha: .7), letterSpacing: .4)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.inFrac,
    required this.outFrac,
    required this.active,
    required this.connecting,
    required this.inColor,
    required this.outColor,
    required this.track,
  });

  final double inFrac, outFrac;
  final bool active, connecting;
  final Color inColor, outColor, track;

  static const _start = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outerWidth = size.width * .055;
    final innerWidth = size.width * .035;
    final outerRadius = size.width / 2 - outerWidth / 2;
    final innerRadius = outerRadius - outerWidth / 2 - innerWidth / 2 - size.width * .03;

    void ring(double radius, double stroke, double frac, Color color) {
      final trackPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track;
      canvas.drawCircle(center, radius, trackPaint);
      if (frac <= 0) return;
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), _start, 2 * math.pi * frac, false, arc);
    }

    ring(outerRadius, outerWidth, active ? math.max(inFrac, .015) : 0, inColor);
    ring(innerRadius, innerWidth, active ? math.max(outFrac, .015) : 0, outColor);

    if (connecting) {
      final dot = Paint()..color = inColor;
      canvas.drawCircle(
        center + Offset(math.cos(_start) * outerRadius, math.sin(_start) * outerRadius),
        outerWidth * .45,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.inFrac != inFrac || old.outFrac != outFrac || old.active != active || old.connecting != connecting;
}

/// Строка выбранного узла над кольцом.
class DeckNodeBar extends StatelessWidget {
  const DeckNodeBar({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _line),
          ),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: Text(badge,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _in, letterSpacing: .5)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: _muted)),
              ]),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: _muted),
          ]),
        ),
      );
}

/// Три метрики под кольцом.
class DeckMetrics extends StatelessWidget {
  const DeckMetrics({super.key, required this.items});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(width: 1, height: 30, color: _line, margin: const EdgeInsets.symmetric(horizontal: 4)),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(items[i].$1.toUpperCase(),
                    style: TextStyle(fontSize: 9, letterSpacing: 1.1, color: _muted, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(items[i].$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink)),
              ]),
            ),
          ],
        ],
      );
}

/// Пилюля-действие внизу экрана: открывает вкладку или шторку.
class DeckPill extends StatelessWidget {
  const DeckPill({super.key, required this.label, required this.onTap, this.badge, this.primary = false});
  final String label;
  final String? badge;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: primary ? _in : _panel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: primary ? _in : _line),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .2,
                    color: primary ? const Color(0xFF07120C) : _ink,
                  )),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: primary ? const Color(0x22000000) : _bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(badge!,
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: primary ? const Color(0xFF07120C) : _in)),
                ),
              ],
            ]),
          ),
        ),
      );
}

/// Карточка города для карусели в шторке локаций.
class DeckCityCard extends StatelessWidget {
  const DeckCityCard({
    super.key,
    required this.city,
    required this.country,
    required this.ping,
    required this.selected,
    required this.onTap,
  });
  final String city;
  final String country;
  final String ping;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 148,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? _in : _panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? _in : _line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              Text(country, style: TextStyle(fontSize: 18, height: 1)),
              const Spacer(),
              if (selected) Icon(Icons.check_rounded, size: 15, color: _bg),
            ]),
            Text(city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? const Color(0xFF07120C) : _ink)),
            Text(ping,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected ? const Color(0xCC07120C) : _muted)),
          ]),
        ),
      );
}

/// Горизонтальная карусель городов.
class DeckCityRail extends StatelessWidget {
  const DeckCityRail({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => children[i],
        ),
      );
}
