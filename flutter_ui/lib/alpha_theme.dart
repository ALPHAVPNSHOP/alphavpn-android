import 'package:flutter/material.dart';

class AlphaPalette {
  final String name;
  final Color background, panel, accent, muted, secondary, line;
  final Brightness brightness;
  const AlphaPalette(this.name, this.background, this.panel, this.accent, this.muted, this.secondary, this.line, this.brightness);
}

/// Two palettes only: a calm light theme and its dark twin. Every screen builds
/// from these tokens, so the whole app stays in step with the system theme.
const alphaPalettes = <AlphaPalette>[
  AlphaPalette('Светлая', Color(0xFFF5F6F8), Color(0xFFFFFFFF), Color(0xFF12B76A),
      Color(0xFF667085), Color(0xFF0F1115), Color(0xFFE7EAEF), Brightness.light),
  AlphaPalette('Тёмная', Color(0xFF0A0B0D), Color(0xFF121317), Color(0xFF2ED47A),
      Color(0xFF8D95A3), Color(0xFFF2F4F7), Color(0xFF23262C), Brightness.dark),
];

final ValueNotifier<int> appThemeNotifier = ValueNotifier<int>(0);
AlphaPalette get alphaPalette => alphaPalettes[appThemeNotifier.value.clamp(0, alphaPalettes.length - 1).toInt()];
