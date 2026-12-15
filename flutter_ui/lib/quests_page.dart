import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'alpha_theme.dart';
import 'brand.dart';

const _questsChannel = MethodChannel('alphavpn/native');

Color get _line => alphaPalette.line;
Color get _text => alphaPalette.muted;
Color get _accent => alphaPalette.accent;
Color get _panel => alphaPalette.panel;

const _icons = <String, IconData>{
  'ad': Icons.ondemand_video_rounded,
  'daily': Icons.calendar_month_rounded,
  'share': Icons.ios_share_rounded,
  'telegram': Icons.send_rounded,
  'review': Icons.star_rounded,
};

const _playStore = 'market://details?id=com.alphavpn.app';
const _telegram = 'https://t.me/alphavpnshop';

String _hours(int seconds) {
  if (seconds <= 0) return '0 ч';
  if (seconds % 3600 == 0) return '${seconds ~/ 3600} ч';
  final minutes = (seconds % 3600) ~/ 60;
  return '${seconds ~/ 3600} ч $minutes мин';
}

String _errorText(Object error) {
  if (error is PlatformException) return error.message ?? 'Не удалось выполнить запрос';
  return error.toString();
}

/// Free-access quests: every reward is granted by the backend, which extends the panel subscription.
class QuestsPage extends StatefulWidget {
  const QuestsPage({super.key, required this.showRewardedAd, required this.onGranted});

  /// Runs the Start.io rewarded video; resolves true when the user watched it to the end.
  final Future<bool> Function() showRewardedAd;
  final Future<void> Function() onGranted;

  @override
  State<QuestsPage> createState() => _QuestsPageState();
}

class _QuestsPageState extends State<QuestsPage> {
  bool _loading = true;
  String _error = '';
  String _busy = '';
  bool _signedIn = false;
  int _bonusToday = 0;
  int _bonusTotal = 0;
  int _dayCap = 0;
  List<Map<String, dynamic>> _quests = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = ''; });
    try {
      final data = await _questsChannel.invokeMapMethod<String, dynamic>('quests_list');
      if (!mounted) return;
      final raw = (data?['quests'] as List?) ?? const [];
      setState(() {
        _signedIn = data?['signed_in'] == true;
        _bonusToday = (data?['bonus_seconds_today'] as num?)?.toInt() ?? 0;
        _bonusTotal = (data?['bonus_seconds_total'] as num?)?.toInt() ?? 0;
        _dayCap = (data?['day_cap_seconds'] as num?)?.toInt() ?? 0;
        _quests = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = _errorText(e); });
    }
  }

  void _notify(String message, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: bad ? const Color(0xFF7A2B2B) : null,
      duration: Duration(seconds: bad ? 5 : 4),
    ));
  }

  Future<void> _claim(String questId) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = questId);
    try {
      final result = await _questsChannel.invokeMapMethod<String, dynamic>('quest_claim', {'quest_id': questId});
      final label = result?['granted_label']?.toString() ?? '';
      _notify('Начислено $label бесплатного доступа');
      await widget.onGranted();
      await _load();
    } catch (e) {
      _notify(_errorText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _run(Map<String, dynamic> quest) async {
    final id = quest['id']?.toString() ?? '';
    if (id.isEmpty || _busy.isNotEmpty) return;
    switch (id) {
      case 'ad':
        setState(() => _busy = id);
        bool watched = false;
        try {
          watched = await widget.showRewardedAd();
        } finally {
          if (mounted) setState(() => _busy = '');
        }
        if (!watched) {
          _notify('Ролик не был просмотрен до конца — награда не начислена', bad: true);
          return;
        }
        await _claim(id);
      case 'share':
        await _questsChannel.invokeMethod('share_text', {
          'text': 'AlphaVPN — быстрый VPN за 3 дня бесплатно: https://alphavpnshop.ru/',
        });
        await _claim(id);
      case 'telegram':
        await _questsChannel.invokeMethod('open_url', {'url': _telegram});
        await _claim(id);
      case 'review':
        try {
          await _questsChannel.invokeMethod('open_url', {'url': _playStore});
        } catch (_) {
          await _questsChannel.invokeMethod('open_url', {'url': 'https://play.google.com/store/apps/details?id=com.alphavpn.app'});
        }
        await _claim(id);
      default:
        await _claim(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: appThemeNotifier,
      builder: (context, themeId, _) => ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          const SizedBox(height: 4),
          Row(children: [
            const AlphaBrandMark(size: 46),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('БОНУСЫ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2.0)),
              SizedBox(height: 3),
              Text('Квесты за доступ', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.7)),
            ])),
            IconButton(onPressed: _loading ? null : _load, icon: Icon(Icons.refresh_rounded, color: _text)),
          ]),
          const SizedBox(height: 15),
          _summary(),
          const SizedBox(height: 12),
          if (_error.isNotEmpty) _errorCard(),
          if (_loading)
            Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator(color: _accent)))
          else
            ..._quests.map(_questCard),
          if (!_loading && _quests.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Бонусные часы добавляются к сроку текущей подписки. Дневной лимит — ${_hours(_dayCap)}, общий — 7 дней. '
              'Награду проверяет сервер: повторные и параллельные начисления блокируются.',
              style: TextStyle(color: _text.withOpacity(.8), fontSize: 11, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summary() {
    final ratio = _dayCap <= 0 ? 0.0 : (_bonusToday / _dayCap).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(_panel, _accent, .14)!, _panel]),
        border: Border.all(color: _accent.withOpacity(.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: _accent.withOpacity(.15), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.card_giftcard_rounded, color: _accent, size: 21)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('СЕГОДНЯ НАЧИСЛЕНО', style: TextStyle(color: _text, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
            const SizedBox(height: 3),
            Text(_hours(_bonusToday), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ])),
          Text('всего ${_hours(_bonusTotal)}', style: TextStyle(color: _text, fontSize: 11)),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: ratio, minHeight: 6, backgroundColor: _line.withOpacity(.5), valueColor: AlwaysStoppedAnimation(_accent)),
        ),
        const SizedBox(height: 8),
        Text(
          _signedIn ? 'Лимит дня: ${_hours(_dayCap)}. Все квесты доступны.' : 'Гостевой режим: ролик и ежедневный вход. Войдите в аккаунт, чтобы открыть остальные квесты.',
          style: TextStyle(color: _text, fontSize: 11, height: 1.35),
        ),
      ]),
    );
  }

  Widget _errorCard() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFF5A2020).withOpacity(.28), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFB65C5C).withOpacity(.5))),
    child: Row(children: [
      const Icon(Icons.error_outline_rounded, color: Color(0xFFE39A9A), size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(_error, style: const TextStyle(color: Color(0xFFF0C8C8), fontSize: 12, height: 1.35))),
      TextButton(onPressed: _load, child: const Text('Повторить')),
    ]),
  );

  Widget _questCard(Map<String, dynamic> quest) {
    final id = quest['id']?.toString() ?? '';
    final available = quest['available'] == true;
    final reason = quest['reason']?.toString() ?? '';
    final reward = quest['reward_label']?.toString() ?? '';
    final once = quest['once'] == true;
    final used = (quest['used'] as num?)?.toInt() ?? 0;
    final limit = (quest['limit'] as num?)?.toInt() ?? 1;
    final busy = _busy == id;
    final done = once && used > 0;
    final caption = done ? 'Выполнено' : (available ? (once ? reward : '$reward · $used из $limit за сутки') : reason);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(15, 14, 12, 14),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line.withOpacity(.8))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: _accent.withOpacity(available ? .14 : .07), borderRadius: BorderRadius.circular(12)),
          child: Icon(_icons[id] ?? Icons.bolt_rounded, color: available ? _accent : _text, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(quest['title']?.toString() ?? '', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: available ? null : _text)),
          const SizedBox(height: 3),
          Text(quest['description']?.toString() ?? '', style: TextStyle(color: _text, fontSize: 11, height: 1.3)),
          const SizedBox(height: 5),
          Text(caption, style: TextStyle(color: available ? _accent : _text.withOpacity(.85), fontSize: 11, fontWeight: FontWeight.w800)),
        ])),
        const SizedBox(width: 8),
        SizedBox(
          width: 104,
          child: available
              ? FilledButton(
                  onPressed: busy || _busy.isNotEmpty ? null : () => _run(quest),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
                  child: busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('ПОЛУЧИТЬ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                )
              : Center(child: Icon(done ? Icons.check_circle_rounded : Icons.lock_outline_rounded, color: _text, size: 20)),
        ),
      ]),
    );
  }
}
