import 'package:flutter/material.dart';

import 'alpha_theme.dart';

Color get _panel => alphaPalette.panel;
Color get _line => alphaPalette.line;
Color get _muted => alphaPalette.muted;
Color get _cyan => alphaPalette.accent;

/// Stage of the in-app update: downloading → verifying → preparing → awaiting_user → installed | failed.
class UpdateProgress {
  const UpdateProgress({this.fraction = 0, this.label = '', this.stage = 'downloading', this.error});

  final double fraction;
  final String label;
  final String stage;
  final String? error;
}

/// Progress sheet for the whole update: download, hash check, session preparation and the
/// system confirmation. It never closes on its own — the outcome is always visible.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({required this.progress, required this.onRetry, required this.onCancel});

  final ValueNotifier<UpdateProgress> progress;
  final Future<void> Function() onRetry;
  final Future<void> Function() onCancel;

  static String title(String stage) => switch (stage) {
        'verifying' => 'Проверяем файл',
        'preparing' => 'Готовим установку',
        'awaiting_user' => 'Подтвердите установку',
        'installed' => 'Готово',
        'failed' => 'Обновление не удалось',
        _ => 'Скачиваем обновление',
      };

  static String hint(String stage) => switch (stage) {
        'verifying' => 'Сверяем контрольную сумму, чтобы файл не подменили.',
        'preparing' => 'Передаём файл системному установщику. Обычно это занимает несколько секунд.',
        'awaiting_user' => 'Система открыла экран установки. Нажмите «Установить» — приложение '
            'перезапустится само, настройки и подписка сохранятся.',
        'installed' => 'Приложение перезапустится автоматически.',
        _ => 'Файл качается прямо в приложение, браузер не нужен. Не закрывайте экран до конца загрузки.',
      };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateProgress>(
      valueListenable: progress,
      builder: (context, value, _) {
        final failed = value.stage == 'failed' || value.error != null;
        final primary = switch (value.stage) {
          'downloading' => value.label.isEmpty ? 'Начинаем загрузку…' : value.label,
          'verifying' => 'Контрольная сумма',
          'preparing' => 'Файл передан установщику',
          'awaiting_user' => 'Ожидаем подтверждения',
          'installed' => value.label.isEmpty ? 'Обновление установлено' : value.label,
          _ => '',
        };
        return Dialog(
          backgroundColor: _panel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: _line)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title(failed ? 'failed' : value.stage),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),
                if (failed) ...[
                  Text(value.error ?? 'Не удалось установить обновление',
                      style: TextStyle(color: _muted, fontSize: 13.5, height: 1.45)),
                  const SizedBox(height: 10),
                  Text(
                    'Повтор начнётся сразу с установки — файл уже скачан.',
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('ЗАКРЫТЬ')),
                      const SizedBox(width: 6),
                      FilledButton(onPressed: onRetry, child: const Text('ПОВТОРИТЬ')),
                    ],
                  ),
                ] else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: value.stage == 'downloading' && value.fraction > 0 ? value.fraction : null,
                      minHeight: 8,
                      backgroundColor: _line,
                      valueColor: AlwaysStoppedAnimation<Color>(_cyan),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    primary,
                    style: TextStyle(color: _muted, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    hint(value.stage),
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (value.stage == 'downloading')
                        TextButton(onPressed: onCancel, child: const Text('ОТМЕНА'))
                      else if (value.stage == 'awaiting_user')
                        TextButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: const Text('СВЕРНУТЬ'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
