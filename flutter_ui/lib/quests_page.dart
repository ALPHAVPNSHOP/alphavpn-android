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
  int _streak = 0;
  int _streakBonus = 0;
  int _resetIn = 0;
  Map<String, dynamic> _referral = const {};
  Map<String, dynamic> _offer = const {};
  List<Map<String, dynamic>> _quests = const [];

  @override
  void initState() {
    super.initState();
    _questsChannel.invokeMethod('analytics', {'kind': 'screen_quests'}).catchError((_) => null);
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
        _streak = (data?['streak'] as num?)?.toInt() ?? 0;
        _streakBonus = (data?['streak_bonus_seconds'] as num?)?.toInt() ?? 0;
        _resetIn = (data?['day_resets_in_seconds'] as num?)?.toInt() ?? 0;
        _referral = (data?['referral'] as Map?)?.cast<String, dynamic>() ?? const {};
        _quests = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
      await _consumePendingInvite();
      await _loadOffer();
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = _errorText(e); });
    }
  }

  /// A personal discount appears when the guest trial is about to end.
  Future<void> _loadOffer() async {
    Map<String, dynamic>? offer;
    try {
      offer = await _questsChannel.invokeMapMethod<String, dynamic>('trial_offer');
    } catch (_) {}
    if (!mounted) return;
    final code = offer?['code']?.toString() ?? '';
    setState(() => _offer = code.isEmpty ? const {} : offer!);
    if (code.isNotEmpty) {
      _questsChannel.invokeMethod('analytics', {'kind': 'paywall_view', 'detail': code}).catchError((_) => null);
    }
  }

  Future<void> _openOffer() async {
    final url = _offer['url']?.toString() ?? '';
    if (url.isEmpty) return;
    try {
      await _questsChannel.invokeMethod('open_url', {'url': url});
    } catch (_) {}
  }

  /// A shared alphavpn://ref link leaves its code in prefs; offer to apply it once.
  Future<void> _consumePendingInvite() async {
    String code = '';
    try {
      code = await _questsChannel.invokeMethod<String>('take_ref_code') ?? '';
    } catch (_) {}
    if (code.isEmpty || !mounted) return;
    await _showInviteDialog(prefill: code);
  }

  Future<void> _showInviteDialog({String prefill = ''}) async {
    final controller = TextEditingController(text: prefill);
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Код приглашения'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'например wtpev8uy'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Применить')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final result = await _questsChannel.invokeMapMethod<String, dynamic>('referral_apply', {'code': code});
      final label = result?['invitee_label']?.toString() ?? '';
      _notify(label.isEmpty ? 'Код применён' : 'Вам начислено $label за приглашение');
      await widget.onGranted();
      await _load();
    } catch (e) {
      _notify(_errorText(e), bad: true);
    }
  }

  Future<void> _shareInvite() async {
    final code = _referral['code']?.toString() ?? '';
    if (code.isEmpty) return;
    final link = _referral['link']?.toString() ?? 'https://alphavpnshop.ru/ref/$code';
    await _questsChannel.invokeMethod('share_text', {
      'text': 'AlphaVPN — быстрый VPN без рекламы и логов. Скачай https://alphavpnshop.ru/download/ '
          'и введи мой код $code в разделе «Квесты» — друг получит день бесплатно.\n$link',
    });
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
          _offerCard(),
          if (_offer.isNotEmpty) const SizedBox(height: 12),
          _referralCard(),
          if (_referral.isNotEmpty) const SizedBox(height: 12),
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
        if (_streak > 0 || _streakBonus > 0) ...[
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.local_fire_department_rounded, color: _accent, size: 15),
            const SizedBox(width: 6),
            Expanded(child: Text(
              _streakBonus > 0
                  ? 'Серия: $_streak дн. подряд, сегодня бонус +${_hours(_streakBonus)}'
                  : 'Серия: $_streak дн. подряд. На 3-й день — бонус к ежедневному входу.',
              style: TextStyle(color: _text, fontSize: 11, height: 1.35),
            )),
          ]),
        ],
        if (_resetIn > 0) ...[
          const SizedBox(height: 4),
          Text('Лимиты обнулятся через ${_hours(_resetIn)} (в 00:00 по Москве)',
              style: TextStyle(color: _text.withOpacity(.75), fontSize: 11)),
        ],
      ]),
    );
  }

  Widget _offerCard() {
    if (_offer.isEmpty) return const SizedBox.shrink();
    final percent = (_offer['percent'] as num?)?.toInt() ?? 0;
    final code = _offer['code']?.toString() ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(_panel, _accent, .18)!, _panel]),
        border: Border.all(color: _accent.withOpacity(.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.local_offer_rounded, color: _accent, size: 19),
          const SizedBox(width: 8),
          Expanded(child: Text('ПРОБНЫЙ ПЕРИОД ЗАКАНЧИВАЕТСЯ',
              style: TextStyle(color: _text, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .8))),
        ]),
        const SizedBox(height: 8),
        Text('Скидка $percent% на любой тариф — только для вас. Код действует 48 часов.',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: _accent.withOpacity(.14), borderRadius: BorderRadius.circular(10)),
            child: Text(code, style: TextStyle(color: _accent, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
          ),
          const Spacer(),
          FilledButton(
            onPressed: _openOffer,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
            child: Text('ПРОДЛИТЬ −$percent%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
          ),
        ]),
      ]),
    );
  }

  Widget _referralCard() {
    final code = _referral['code']?.toString() ?? '';
    if (code.isEmpty) return const SizedBox.shrink();
    final invited = (_referral['invited'] as num?)?.toInt() ?? 0;
    final inviter = _hours((_referral['inviter_seconds'] as num?)?.toInt() ?? 0);
    final invitee = _hours((_referral['invitee_seconds'] as num?)?.toInt() ?? 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: _accent.withOpacity(.28))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.group_add_rounded, color: _accent, size: 19),
          const SizedBox(width: 8),
          const Expanded(child: Text('ПРИГЛАСИТЕ ДРУГА', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.0))),
          Text(invited > 0 ? 'приглашено: $invited' : '', style: TextStyle(color: _text, fontSize: 11)),
        ]),
        const SizedBox(height: 8),
        Text('Вы получаете $inviter, друг — $invitee после активации пробного доступа.',
            style: TextStyle(color: _text, fontSize: 11, height: 1.35)),
        const SizedBox(height: 10),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: _accent.withOpacity(.14), borderRadius: BorderRadius.circular(10)),
            child: Text(code, style: TextStyle(color: _accent, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _shareInvite,
            icon: const Icon(Icons.ios_share_rounded, size: 16),
            label: const Text('Пригласить', style: TextStyle(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => _showInviteDialog(),
            child: const Text('Ввести код', style: TextStyle(fontSize: 12)),
          ),
        ]),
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
