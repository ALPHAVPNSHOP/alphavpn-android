import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Пульс: acid terminal. Square corners, mono type, hard offset shadows,
/// lime for inbound traffic and magenta for outbound.
class P {
  const P._();

  static const bg = Color(0xFF0A0A0B);
  static const panel = Color(0xFF121214);
  static const panel2 = Color(0xFF0E0E10);
  static const line = Color(0xFF26262A);
  static const line2 = Color(0xFF1B1B1E);
  static const ink = Color(0xFFF2F2F0);
  static const muted = Color(0xFF9BA0A6);
  static const dim = Color(0xFF565B63);
  static const lime = Color(0xFFCCFF00);
  static const magenta = Color(0xFFFF2E88);
  static const volt = Color(0xFF3D7BFF);
  static const ok = Color(0xFF3DFF88);
  static const warn = Color(0xFFFFD60A);
  static const red = Color(0xFFFF3B30);
  static const grid = Color(0x0BCCFF00);

  static TextStyle text({
    double size = 11,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? spacing,
    double height = 1.35,
  }) =>
      TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: size,
        fontWeight: weight,
        color: color ?? ink,
        letterSpacing: spacing,
        height: height,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
      );
}

/// 26 px grid over the coal background.
class PGrid extends StatelessWidget {
  const PGrid({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _GridPainter(),
        child: child,
      );
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = P.grid
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 26) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Square status lamp: magenta when down, amber while connecting, lime when up.
class PLed extends StatelessWidget {
  const PLed({super.key, required this.connected, required this.connecting});

  final bool connected;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final color = connected ? P.lime : (connecting ? P.warn : P.magenta);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        boxShadow: [BoxShadow(color: color.withValues(alpha: .55), blurRadius: 10)],
      ),
    );
  }
}

/// `[ TUNNEL: UP ]` with the address line under it.
class PStrip extends StatelessWidget {
  const PStrip({super.key, required this.state, required this.ip, required this.masked});

  final String state;
  final String ip;
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final stateColor = masked ? P.lime : (state == 'HANDSHAKE' ? P.warn : P.magenta);
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
      decoration: BoxDecoration(
        color: P.panel.withValues(alpha: .7),
        border: Border.all(color: P.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('[ TUNNEL: ', style: P.text(size: 11)),
          Text(state, style: P.text(size: 11, weight: FontWeight.w700, color: stateColor)),
          Text(' ]', style: P.text(size: 11)),
          const SizedBox(width: 3),
          Text('\u258E', style: P.text(size: 11, color: P.lime)),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          Text('IP: ', style: P.text(size: 9, color: P.muted)),
          Text(ip, style: P.text(size: 9, weight: FontWeight.w500, color: P.ink)),
          const SizedBox(width: 6),
          Text(masked ? '[MASKED]' : '[EXPOSED]',
              style: P.text(size: 9, weight: FontWeight.w700, color: masked ? P.lime : P.magenta)),
        ]),
      ]),
    );
  }
}

/// The physical-feeling toggle: 2 px lime border, 6 px offset shadow.
class PConnectButton extends StatefulWidget {
  const PConnectButton({
    super.key,
    required this.connected,
    required this.connecting,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });

  final bool connected;
  final bool connecting;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<PConnectButton> createState() => _PConnectButtonState();
}

class _PConnectButtonState extends State<PConnectButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.connected;
    final bg = widget.connecting ? P.panel : (active ? P.bg : P.lime);
    final fg = widget.connecting ? P.lime : (active ? P.lime : P.bg);
    final shadowColor = widget.connecting ? P.line : (active ? P.lime : P.magenta);
    final offset = _pressed ? 2.0 : 6.0;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Transform.translate(
        offset: Offset(_pressed ? 4 : 0, _pressed ? 4 : 0),
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: active || widget.connecting ? P.line : P.lime, width: 2),
            boxShadow: [BoxShadow(color: shadowColor, offset: Offset(offset, offset))],
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: P.text(size: 13, weight: FontWeight.w700, color: fg, spacing: .6),
          ),
        ),
      ),
    );
  }
}

/// Lime bars = inbound, magenta = outbound. Bars are never smoothed.
class PTrafficChart extends StatelessWidget {
  const PTrafficChart({super.key, required this.down, required this.up});

  final List<double> down;
  final List<double> up;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 86,
        width: double.infinity,
        child: CustomPaint(painter: _BarsPainter(down, up)),
      );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.down, this.up);

  final List<double> down;
  final List<double> up;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = P.muted.withValues(alpha: .16)
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (down.isEmpty && up.isEmpty) {
      final tp = TextPainter(
        text: TextSpan(text: 'NO SIGNAL — AWAITING TUNNEL', style: P.text(size: 10, color: P.dim)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(6, size.height / 2 - tp.height / 2));
      return;
    }

    final peak = math.max(down.fold<double>(0, math.max), up.fold<double>(0, math.max));
    final maxValue = peak <= 0 ? 1.0 : peak * 1.15;
    const barWidth = 4.0;
    final count = math.max(down.length, up.length);
    final gap = math.max(1.0, (size.width - count * barWidth) / math.max(1, count - 1));
    final inPaint = Paint()..color = P.lime;
    final outPaint = Paint()..color = P.magenta;

    final startX = math.max(0.0, size.width - (count * (barWidth + gap)));
    for (var i = 0; i < count; i++) {
      final x = startX + i * (barWidth + gap);
      final d = i < down.length ? down[i] : 0.0;
      final u = i < up.length ? up[i] : 0.0;
      final dh = (d / maxValue) * (size.height - 6);
      final uh = math.min(size.height - 6, (u / maxValue) * (size.height - 6));
      if (dh > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - dh, barWidth, dh), inPaint);
      if (uh > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - uh, barWidth, math.max(2, uh)), outPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter oldDelegate) => true;
}

/// Bordered card with a mono caption, as in the concept.
class PCard extends StatelessWidget {
  const PCard({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(12, 10, 12, 10)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: P.panel.withValues(alpha: .85),
          border: Border.all(color: P.line),
        ),
        child: child,
      );
}

/// One cell of the four-cell telemetry grid.
class PMetric extends StatelessWidget {
  const PMetric({super.key, required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          color: P.panel2,
          padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: P.text(size: 7.5, color: P.muted, spacing: 1.2)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: P.text(size: 11.5, weight: FontWeight.w700, color: color ?? P.ink)),
            ),
          ]),
        ),
      );
}

/// `/var/log/tunnel` card: last journal lines, newest at the bottom.
class PLogCard extends StatelessWidget {
  const PLogCard({super.key, required this.lines, required this.live});

  final List<PLogLine> lines;
  final bool live;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: P.panel2.withValues(alpha: .9), border: Border.all(color: P.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: P.line))),
            child: Row(children: [
              Text('/var/log/tunnel', style: P.text(size: 8.5, color: P.muted, spacing: 1.2)),
              const Spacer(),
              Text('● LIVE', style: P.text(size: 8.5, weight: FontWeight.w700, color: live ? P.lime : P.magenta)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 7, 11, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (lines.isEmpty)
                Text('ожидание событий…', style: P.text(size: 9, color: P.dim)),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 1),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${line.time} ', style: P.text(size: 9, color: P.dim)),
                    Expanded(
                      child: Text(
                        line.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: P.text(size: 9, color: line.color),
                      ),
                    ),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('root@alphavpn:~# _', style: P.text(size: 9, color: P.dim)),
              ),
            ]),
          ),
        ]),
      );
}

class PLogLine {
  const PLogLine(this.time, this.text, this.color);

  final String time;
  final String text;
  final Color color;
}

/// `NODE: DE-FRA-01   12 ms ›`
class PNodeRow extends StatelessWidget {
  const PNodeRow({super.key, required this.name, required this.sub, required this.ping, required this.onTap});

  final String name;
  final String sub;
  final String ping;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: P.panel.withValues(alpha: .85),
            border: Border.all(color: P.line),
          ),
          child: Row(children: [
            Text('NODE: ', style: P.text(size: 10.5, color: P.muted, spacing: .8)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: P.text(size: 10.5, weight: FontWeight.w700, color: P.lime)),
                if (sub.isNotEmpty)
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: P.text(size: 8.5, color: P.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(ping, style: P.text(size: 10.5, color: P.ink)),
            const SizedBox(width: 8),
            Text('›', style: P.text(size: 15, color: P.muted)),
          ]),
        ),
      );
}
