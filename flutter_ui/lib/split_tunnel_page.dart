import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'alpha_theme.dart';
import 'av_live.dart';

const _channel = MethodChannel('alphavpn/native');

/// Наборы для режима «только через VPN»: тянуть их с сервера незачем.
const _onlyPresets = <Map<String, dynamic>>[
  {
    'title': 'YouTube и соцсети',
    'apps': [
      {'pkg': 'com.google.android.youtube'},
      {'pkg': 'com.instagram.android'},
      {'pkg': 'org.telegram.messenger'},
      {'pkg': 'com.twitter.android'},
      {'pkg': 'com.zhiliaoapp.musically'},
    ],
  },
  {
    'title': 'Мессенджеры',
    'apps': [
      {'pkg': 'org.telegram.messenger'},
      {'pkg': 'com.whatsapp'},
      {'pkg': 'org.thoughtcrime.securesms'},
      {'pkg': 'com.viber.voip'},
    ],
  },
];

Color get _line => alphaPalette.line;
Color get _text => alphaPalette.muted;
Color get _accent => alphaPalette.accent;
Color get _panel => alphaPalette.panel;

/// Per-app split tunneling with two modes: ticked apps either skip the tunnel
/// (banks, government services) or are the only ones routed through it.
class SplitTunnelPage extends StatefulWidget {
  const SplitTunnelPage({super.key, required this.header, required this.connected});

  final Widget header;
  final bool connected;

  @override
  State<SplitTunnelPage> createState() => _SplitTunnelPageState();
}

class _SplitTunnelPageState extends State<SplitTunnelPage> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _selected = {};
  final Map<String, Future<Uint8List?>> _icons = {};

  List<Map<String, dynamic>> _apps = const [];
  List<Map<String, dynamic>> _presets = const [];
  bool _loading = true;
  bool _changed = false;
  bool _reconnecting = false;
  String _error = '';
  String _query = '';
  String _mode = 'bypass';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    // Наборы не должны задерживать список приложений на медленной сети.
    avSplitPresets().then((presets) {
      if (mounted && presets.isNotEmpty) setState(() => _presets = presets);
    });
    try {
      final selected = await _channel.invokeListMethod<String>('split_selected') ?? const <String>[];
      final mode = await _channel.invokeMethod<String>('split_mode') ?? 'bypass';
      final apps = await _channel.invokeListMethod<dynamic>('split_apps') ?? const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _selected
          ..clear()
          ..addAll(selected);
        _apps = apps.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _mode = mode == 'only' ? 'only' : 'bypass';
        _loading = false;
        _changed = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _humanize(e);
      });
    }
  }

  /// Наборы для типовых болей: банки, госуслуги, маркетплейсы.
  /// В набор попадают только установленные приложения.
  Future<void> _applyPreset(Map<String, dynamic> preset) async {
    final installed = _apps.map((app) => (app['package'] ?? '').toString()).toSet();
    final packages = ((preset['apps'] as List?) ?? const [])
        .whereType<Map>()
        .map((app) => (app['pkg'] ?? '').toString())
        .where((pkg) => pkg.isNotEmpty && installed.contains(pkg))
        .toSet();
    if (packages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Из этого набора на телефоне ничего не установлено')),
      );
      return;
    }
    setState(() {
      _selected.addAll(packages);
      _changed = true;
    });
    try {
      await _channel.invokeMethod('split_set', {'packages': _selected.toList()});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_mode == 'only' ? 'Через VPN' : 'Мимо VPN'}: '
            '${packages.length} ${_plural(packages.length)} из набора',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _humanize(e));
    }
  }

  Widget _presetsBlock() {
    final presets = _mode == 'only' ? _onlyPresets : _presets;
    if (presets.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 14),
      Text('ГОТОВЫЕ НАБОРЫ',
          style: TextStyle(color: _text, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final preset in presets)
          ActionChip(
            avatar: Icon(Icons.playlist_add_check_rounded, size: 17, color: _accent),
            label: Text((preset['title'] ?? 'Набор').toString()),
            onPressed: () => _applyPreset(preset),
            backgroundColor: _panel,
            side: BorderSide(color: _line),
            labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
      ]),
      const SizedBox(height: 6),
      Text(
        'Наборы только отмечают приложения — снять галочку можно в любой момент.',
        style: TextStyle(color: _text, fontSize: 11.5, height: 1.4),
      ),
    ]);
  }

  Future<void> _setMode(String mode) async {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _changed = true;
    });
    try {
      await _channel.invokeMethod('split_mode_set', {'mode': mode});
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _humanize(e));
    }
  }

  Future<void> _toggle(String package, bool selected) async {
    setState(() {
      if (selected) {
        _selected.add(package);
      } else {
        _selected.remove(package);
      }
      _changed = true;
    });
    try {
      await _channel.invokeMethod('split_set', {'packages': _selected.toList()});
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _humanize(e));
    }
  }

  Future<void> _reconnect() async {
    setState(() {
      _reconnecting = true;
      _error = '';
    });
    try {
      await _channel.invokeMethod('vpn_reconnect');
      if (!mounted) return;
      setState(() {
        _reconnecting = false;
        _changed = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('VPN переподключён с новыми настройками')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reconnecting = false;
        _error = _humanize(e);
      });
    }
  }

  Future<Uint8List?> _icon(String package) => _icons.putIfAbsent(
        package,
        () => _channel.invokeMethod<Uint8List>('split_icon', {'package': package}),
      );

  static String _humanize(Object error) {
    if (error is PlatformException) return error.message ?? 'Не удалось выполнить действие';
    return error.toString().replaceFirst('Exception: ', '');
  }

  List<Map<String, dynamic>> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _apps;
    return _apps.where((app) {
      final label = (app['label'] ?? '').toString().toLowerCase();
      final package = (app['package'] ?? '').toString().toLowerCase();
      return label.contains(query) || package.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final apps = _filtered;
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
      itemCount: apps.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _head();
        return _appRow(apps[index - 1]);
      },
    );
  }

  /// Режим работы: «мимо VPN» (как раньше) или «только через VPN» (наоборот).
  Widget _modeSwitch() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        child: Row(children: [
          _modeTab('bypass', 'МИМО VPN'),
          _modeTab('only', 'ТОЛЬКО ЧЕРЕЗ VPN'),
        ]),
      );

  Widget _modeTab(String mode, String label) {
    final on = _mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: on ? null : () => _setMode(mode),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: on ? _accent.withOpacity(.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: on ? _accent.withOpacity(.5) : Colors.transparent),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: .6,
                color: on ? _accent : _text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _head() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          widget.header,
          _modeSwitch(),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.call_split_rounded, color: _accent, size: 20),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _selected.isEmpty
                        ? 'Весь трафик идёт через VPN'
                        : '${_mode == 'only' ? 'Только через VPN' : 'Мимо VPN'}: '
                            '${_selected.length} ${_plural(_selected.length)}',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Text(
                _mode == 'only'
                    ? 'Через VPN идут только отмеченные приложения. Остальные выходят в интернет '
                        'напрямую, как без VPN. Удобно, когда нужен только YouTube и мессенджеры.'
                    : 'Отмеченные приложения будут выходить в интернет напрямую, как без VPN. '
                        'Пригодится для банков, госуслуг и сервисов, которые не любят VPN.',
                style: TextStyle(color: _text, fontSize: 12, height: 1.45),
              ),
              if (_changed && widget.connected) ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: Text(
                      'Изменения применятся после переподключения.',
                      style: TextStyle(color: _text, fontSize: 12, height: 1.35),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _reconnecting ? null : _reconnect,
                    child: _reconnecting
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('ПЕРЕПОДКЛЮЧИТЬ'),
                  ),
                ]),
              ],
            ]),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_error, style: const TextStyle(color: Color(0xFFE08A6A), fontSize: 12.5, height: 1.4)),
          ],
          _presetsBlock(),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Поиск приложения',
              prefixIcon: Icon(Icons.search_rounded, color: _text, size: 20),
              filled: true,
              fillColor: _panel,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _line)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _accent)),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: _accent)),
            )
          else if (_filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text(
                  _query.isEmpty ? 'Приложения не найдены' : 'Ничего не найдено по запросу «$_query»',
                  style: TextStyle(color: _text, fontSize: 13),
                ),
              ),
            ),
        ],
      );

  Widget _appRow(Map<String, dynamic> app) {
    final package = (app['package'] ?? '').toString();
    final label = (app['label'] ?? package).toString();
    final selected = _selected.contains(package);
    final throughVpn = _mode == 'only' ? selected : !selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _toggle(package, !selected),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? _accent.withOpacity(.45) : _line),
            ),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: FutureBuilder<Uint8List?>(
                  future: _icon(package),
                  builder: (context, snapshot) {
                    final bytes = snapshot.data;
                    if (bytes == null) {
                      return Container(
                        width: 36,
                        height: 36,
                        color: _line.withOpacity(.4),
                        child: Icon(Icons.apps_rounded, size: 18, color: _text),
                      );
                    }
                    return Image.memory(bytes, width: 36, height: 36, gaplessPlayback: true);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    throughVpn ? 'через VPN' : 'мимо VPN',
                    style: TextStyle(
                      color: selected ? _accent : _text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ]),
              ),
              Switch(
                value: selected,
                onChanged: (value) => _toggle(package, value),
                activeThumbColor: _accent,
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static String _plural(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'приложение';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'приложения';
    return 'приложений';
  }
}
