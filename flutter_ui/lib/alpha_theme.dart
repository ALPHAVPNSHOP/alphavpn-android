import 'package:flutter/material.dart';

class AlphaPalette {
  final String name;
  final Color background, panel, accent, muted, secondary, line;
  final Brightness brightness;
  const AlphaPalette(this.name, this.background, this.panel, this.accent, this.muted, this.secondary, this.line, this.brightness);
}

const alphaPalettes = <AlphaPalette>[
  AlphaPalette('Cyber', Color(0xFF07111F), Color(0xFF101F32), Color(0xFF35D5E8), Color(0xFF9CB4C9), Color(0xFF5689FF), Color(0xFF203A55), Brightness.dark),
  AlphaPalette('Midnight', Color(0xFF090D18), Color(0xFF151D2C), Color(0xFF65E0B5), Color(0xFFA7B8C8), Color(0xFF4E9DAB), Color(0xFF29394B), Brightness.dark),
  AlphaPalette('Amethyst', Color(0xFF151020), Color(0xFF211A32), Color(0xFFC2A2FF), Color(0xFFC7BDD9), Color(0xFF9473D5), Color(0xFF403257), Brightness.dark),
  AlphaPalette('Graphite', Color(0xFF17191D), Color(0xFF242830), Color(0xFFFFA477), Color(0xFFB9C0CA), Color(0xFFD27C62), Color(0xFF3B424D), Brightness.dark),
  AlphaPalette('Светлая', Color(0xFFF1F5FA), Color(0xFFFFFFFF), Color(0xFF176D91), Color(0xFF617487), Color(0xFF467FA3), Color(0xFFD5E0EA), Brightness.light),
];

final ValueNotifier<int> appThemeNotifier = ValueNotifier<int>(0);
AlphaPalette get alphaPalette => alphaPalettes[appThemeNotifier.value.clamp(0, alphaPalettes.length - 1).toInt()];
