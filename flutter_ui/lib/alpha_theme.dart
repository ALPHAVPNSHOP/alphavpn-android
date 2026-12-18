import 'package:flutter/material.dart';

class AlphaPalette {
  final String name;
  final Color background, panel, accent, muted, secondary, line;
  final Brightness brightness;

  /// Terminal styling: mono type, square corners, hard offset shadows.
  final bool terminal;

  /// Deck styling: one ring in the middle of the shield screen, everything else
  /// in bottom sheets.
  final bool deck;

  /// Poster styling: light sheet, one huge number, one button.
  final bool poster;

  /// Neo-memphis styling: cream sheet, ink borders, hard shadows, yellow.
  final bool memphis;

  /// Solar styling: amber gradient, big power circle, plan card, server chips.
  final bool solar;

  const AlphaPalette(this.name, this.background, this.panel, this.accent, this.muted, this.secondary, this.line, this.brightness,
      {this.terminal = false, this.deck = false, this.poster = false, this.memphis = false, this.solar = false});
}

/// Calm light, calm dark and the Пульс terminal theme. Every screen builds from
/// these tokens, so the whole app stays in step with the selected theme.
const alphaPalettes = <AlphaPalette>[
  AlphaPalette('Светлая', Color(0xFFF5F6F8), Color(0xFFFFFFFF), Color(0xFF12B76A),
      Color(0xFF667085), Color(0xFF0F1115), Color(0xFFE7EAEF), Brightness.light),
  AlphaPalette('Тёмная', Color(0xFF0A0B0D), Color(0xFF121317), Color(0xFF2ED47A),
      Color(0xFF8D95A3), Color(0xFFF2F4F7), Color(0xFF23262C), Brightness.dark),
  AlphaPalette('Пульс', Color(0xFF0A0A0B), Color(0xFF121214), Color(0xFFCCFF00),
      Color(0xFF9BA0A6), Color(0xFFFF2E88), Color(0xFF26262A), Brightness.dark, terminal: true),
  AlphaPalette('Диск', Color(0xFF0B0C0F), Color(0xFF14161B), Color(0xFF5BE7A9),
      Color(0xFF7A8290), Color(0xFFF2F4F7), Color(0xFF23262D), Brightness.dark, deck: true),
  AlphaPalette('Плакат', Color(0xFFF4F1E9), Color(0xFFFFFDF8), Color(0xFFE23B12),
      Color(0xFF6E6A62), Color(0xFF0E0E0C), Color(0xFFD8D2C4), Brightness.light, poster: true),
  AlphaPalette('Мемфис', Color(0xFFFDF7E7), Color(0xFFFFFFFF), Color(0xFFFFD23F),
      Color(0xFF8A8577), Color(0xFF111111), Color(0xFF111111), Brightness.light, memphis: true),
  AlphaPalette('Solar', Color(0xFF201707), Color(0xFF34250D), Color(0xFFFFC45B),
      Color(0xFFD5C29C), Color(0xFFF3E7D0), Color(0xFF5C4524), Brightness.dark, solar: true),
];

final ValueNotifier<int> appThemeNotifier = ValueNotifier<int>(0);
AlphaPalette get alphaPalette => alphaPalettes[appThemeNotifier.value.clamp(0, alphaPalettes.length - 1).toInt()];
