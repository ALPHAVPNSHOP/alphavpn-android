import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'alpha_theme.dart';
import 'modern.dart';

const _questsChannel = MethodChannel('alphavpn/native');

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
        _streak = (data?['streak'] as num?)?.toInt() ?? 0;
        _streakBonus = (data?['streak_bonus_seconds'] as num?)?.toInt() ?? 0;
        _resetIn = (data?['day_resets_in_seconds'] as num?)?.toInt() ?? 0;
        _referral = (data?['referral'] as Map?)?.cast<String, dynamic>() ?? const {};
        _quests = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
      await _consumePendingInvite();
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = _errorText(e); });
    }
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
    final link = _referral['link']?.toString() ?? 'alphavpn://ref?code=$code';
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
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 26),
        children: [
          MPageHeader(
            title: 'Квесты',
            subtitle: 'Бонусные часы к подписке',
            trailing: IconButton(
              onPressed: _loading ? null : _load,
              tooltip: 'Обновить',
              icon: Icon(Icons.refresh_rounded, size: 20, color: M.muted),
            ),
          ),
          _summary(),
          if (_referral.isNotEmpty) _referralCard(),
          if (_error.isNotEmpty) _errorCard(),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: M.accent)),
            )
          else ...[
            if (_quests.isNotEmpty) const MSection('Задания'),
            ..._quests.map(_questCard),
          ],
          if (!_loading && _quests.isNotEmpty)
            MNote(
              'Бонусные часы добавляются к сроку текущей подписки. Дневной лимит — ${_hours(_dayCap)}, общий — 7 дней. Награду проверяет сервер: повторные и параллельные начисления блокируются.',
              icon: Icons.info_outline_rounded,
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            ),
        ],
      ),
    );
  }

  Widget _summary() {
    final ratio = _dayCap <= 0 ? 0.0 : (_bonusToday / _dayCap).clamp(0.0, 1.0);
    return MCard(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('сегодня начислено', style: mText(size: 12, color: M.muted)),
              const SizedBox(height: 6),
              Text(_hours(_bonusToday), style: mText(size: 28, weight: FontWeight.w500, spacing: -1, height: 1.1)),
            ]),
          ),
          Text('всего ${_hours(_bonusTotal)}', style: mText(size: 12, color: M.muted)),
        ]),
        const SizedBox(height: 14),
        MProgress(value: ratio),
        const SizedBox(height: 12),
        Text(
          _signedIn ? 'Лимит дня: ${_hours(_dayCap)}. Все квесты доступны.' : 'Гостевой режим: ролик и ежедневный вход. Войдите в аккаунт, чтобы открыть остальные квесты.',
          style: mText(size: 12, color: M.muted, height: 1.45),
        ),
        if (_streak > 0 || _streakBonus > 0) ...[
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.local_fire_department_rounded, color: M.accent, size: 15),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _streakBonus > 0
                    ? 'Серия: $_streak дн. подряд, сегодня бонус +${_hours(_streakBonus)}'
                    : 'Серия: $_streak дн. подряд. На 3-й день — бонус к ежедневному входу.',
                style: mText(size: 12, color: M.muted, height: 1.4),
              ),
            ),
          ]),
        ],
        if (_resetIn > 0) ...[
          const SizedBox(height: 6),
          Text('Лимиты обнулятся через ${_hours(_resetIn)} (в 00:00 по Москве)',
              style: mText(size: 11.5, color: M.muted.withValues(alpha: .8))),
        ],
      ]),
    );
  }

  Widget _referralCard() {
    final code = _referral['code']?.toString() ?? '';
    if (code.isEmpty) return const SizedBox.shrink();
    final invited = (_referral['invited'] as num?)?.toInt() ?? 0;
    final inviter = _hours((_referral['inviter_seconds'] as num?)?.toInt() ?? 0);
    final invitee = _hours((_referral['invitee_seconds'] as num?)?.toInt() ?? 0);
    return MCard(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Пригласите друга', style: mText(size: 13.5, weight: FontWeight.w500)),
          const Spacer(),
          if (invited > 0) Text('приглашено: $invited', style: mText(size: 12, color: M.muted)),
        ]),
        const SizedBox(height: 6),
        Text('Вы получаете $inviter, друг — $invitee после активации пробного доступа.',
            style: mText(size: 12, color: M.muted, height: 1.45)),
        const SizedBox(height: 12),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: M.accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: Text(code, style: mText(size: 13, weight: FontWeight.w600, color: M.accent, spacing: 1.2)),
          ),
          const Spacer(),
          TextButton(onPressed: _shareInvite, child: const Text('Пригласить')),
          TextButton(onPressed: () => _showInviteDialog(), child: const Text('Ввести код')),
        ]),
      ]),
    );
  }

  Widget _errorCard() => MNote(
        _error,
        icon: Icons.error_outline_rounded,
        action: 'Повторить',
        onAction: _load,
        margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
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
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      decoration: BoxDecoration(
        color: M.card,
        borderRadius: BorderRadius.circular(M.radius),
        border: Border.all(color: M.line),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(10)),
          child: Icon(_icons[id] ?? Icons.bolt_rounded, color: available ? M.accent : M.muted, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(quest['title']?.toString() ?? '',
                style: mText(size: 13.5, weight: FontWeight.w500, color: available ? null : M.muted)),
            const SizedBox(height: 2),
            Text(quest['description']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: mText(size: 11.5, color: M.muted, height: 1.35)),
            const SizedBox(height: 4),
            Text(caption,
                style: mText(size: 11.5, weight: FontWeight.w600, color: available ? M.accent : M.muted)),
          ]),
        ),
        const SizedBox(width: 10),
        if (available)
          SizedBox(
            height: 34,
            child: FilledButton(
              onPressed: busy || _busy.isNotEmpty ? null : () => _run(quest),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(fontFamily: 'GolosText', fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              child: busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Получить'),
            ),
          )
        else
          Icon(done ? Icons.check_circle_rounded : Icons.lock_outline_rounded, color: M.muted, size: 18),
      ]),
    );
  }
}
