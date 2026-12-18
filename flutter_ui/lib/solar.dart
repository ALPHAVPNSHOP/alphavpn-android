import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'alpha_theme.dart';

/// Solar: тёмно-янтарный экран с большим кругом питания, карточкой подписки и
/// чипами серверов. Возвращает вид 3.16 на текущих данных.
Color get _bg => alphaPalette.background;
Color get _panel => alphaPalette.panel;
Color get _accent => alphaPalette.accent;
Color get _muted => alphaPalette.muted;
Color get _soft => alphaPalette.secondary;
Color get _line => alphaPalette.line;

/// Карточка выбора сервера и кнопка быстрого подключения.
class SolarHeader extends StatelessWidget {
  const SolarHeader({super.key, required this.country, required this.server, required this.onPick, required this.onBolt});
  final String country;
  final String server;
  final VoidCallback onPick;
  final VoidCallback onBolt;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: onPick,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: _panel.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _line),
              ),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _accent.withValues(alpha: .16)),
                  child: Icon(Icons.public_rounded, size: 19, color: _accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ВЫБОР СЕРВЕРА',
                        style: TextStyle(fontSize: 9.5, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: _muted)),
                    const SizedBox(height: 2),
                    Text(server,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _soft)),
                  ]),
                ),
                Icon(Icons.keyboard_arrow_down_rounded, color: _muted),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: onBolt,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _accent.withValues(alpha: .5)),
              color: _panel.withValues(alpha: .55),
            ),
            child: Icon(Icons.bolt_rounded, size: 26, color: _accent),
          ),
        ),
      ]);
}

/// Большой круг: кольца, иконка питания, подпись.
class SolarPowerCircle extends StatelessWidget {
  const SolarPowerCircle({super.key, required this.connected, required this.connecting, required this.label, required this.note, required this.onTap});
  final bool connected;
  final bool connecting;
  final String label;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ring = connected ? const Color(0xFF48D6A0) : _accent;
    return LayoutBuilder(builder: (context, c) {
      final side = math.min(math.min(c.maxWidth, 258.0), c.maxHeight.isFinite ? c.maxHeight : 258.0);
      return Center(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: side,
            height: side,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    ring.withValues(alpha: .16),
                    _bg.withValues(alpha: 0),
                  ], stops: const [.35, 1]),
                ),
              ),
              Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ring.withValues(alpha: .85), width: 2),
                ),
              ),
              Container(
                width: side * .84,
                height: side * .84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ring.withValues(alpha: .35), width: 1.4),
                ),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(connected ? Icons.power_settings_new_rounded : Icons.power_settings_new_rounded,
                    size: side * .21, color: ring),
                SizedBox(height: side * .045),
                Text(label,
                    style: TextStyle(
                      fontSize: side * .085,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .3,
                      color: _soft,
                    )),
                if (note.isNotEmpty) ...[
                  SizedBox(height: side * .02),
                  Text(note, style: TextStyle(fontSize: side * .05, color: _muted)),
                ],
              ]),
            ]),
          ),
        ),
      );
    });
  }
}

/// Карточка подписки: дни, трафик, кнопка продления.
class SolarPlan extends StatelessWidget {
  const SolarPlan({super.key, required this.days, required this.traffic, required this.expiry, required this.onRenew});
  final String days;
  final String traffic;
  final String expiry;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: _panel.withValues(alpha: .6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: _accent.withValues(alpha: .18)),
              child: Icon(Icons.workspace_premium_rounded, size: 17, color: _accent),
            ),
            const SizedBox(width: 9),
            Text(days, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _soft)),
            const Spacer(),
            Text(expiry, style: TextStyle(fontSize: 11.5, color: _muted)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text('ТРАФИК · $traffic',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: _muted)),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onRenew,
              behavior: HitTestBehavior.opaque,
              child: Text('ПРОДЛИТЬ',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _accent, letterSpacing: .4)),
            ),
          ]),
        ]),
      );
}

/// Горизонтальные чипы серверов.
class SolarChips extends StatelessWidget {
  const SolarChips({super.key, required this.items});
  final List<(String, bool, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final (label, active, onTap) = items[i];
            return GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: active ? _accent : _line, width: active ? 1.4 : 1),
                  color: active ? _accent.withValues(alpha: .1) : Colors.transparent,
                ),
                child: Text(label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? _accent : _muted,
                    )),
              ),
            );
          },
        ),
      );
}

/// Пинг и трафик в одной карточке.
class SolarStats extends StatelessWidget {
  const SolarStats({super.key, required this.ping, required this.traffic, required this.onPing});
  final String ping;
  final String traffic;
  final VoidCallback onPing;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: _panel.withValues(alpha: .45),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _line),
        ),
        child: Row(children: [
          Expanded(child: _cell('ПИНГ', ping, onTap: onPing, showRefresh: true)),
          Container(width: 1, height: 40, color: _line),
          Expanded(child: _cell('ТРАФИК', traffic)),
        ]),
      );

  Widget _cell(String label, String value, {VoidCallback? onTap, bool showRefresh = false}) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600)),
            if (showRefresh) ...[
              const SizedBox(width: 5),
              Icon(Icons.refresh_rounded, size: 13, color: _muted),
            ],
          ]),
          const SizedBox(height: 5),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _soft)),
        ]),
      );
}

/// Нижняя панель: пилюля активной вкладки и три подписи.
class SolarTabs extends StatelessWidget {
  const SolarTabs({super.key, required this.items});
  final List<(String, IconData, bool, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _panel.withValues(alpha: .55),
          border: Border(top: BorderSide(color: _line)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final (label, icon, active, onTap) in items)
              GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: active ? _accent.withValues(alpha: .16) : Colors.transparent,
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 20, color: active ? _accent : _muted),
                    const SizedBox(height: 3),
                    Text(label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? _accent : _muted,
                        )),
                  ]),
                ),
              ),
          ],
        ),
      );
}
