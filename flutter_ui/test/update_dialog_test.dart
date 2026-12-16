import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alphavpn/update_dialog.dart';

void main() {
  late ValueNotifier<UpdateProgress> progress;
  var retries = 0;
  var cancels = 0;

  Future<void> pump(WidgetTester tester) async {
    progress = ValueNotifier<UpdateProgress>(const UpdateProgress());
    retries = 0;
    cancels = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UpdateDialog(
          progress: progress,
          onRetry: () async => retries++,
          onCancel: () async => cancels++,
        ),
      ),
    ));
  }

  testWidgets('download stage shows megabytes and a cancel button', (tester) async {
    await pump(tester);
    progress.value = const UpdateProgress(fraction: 0.42, label: '67 МБ из 160 МБ', stage: 'downloading');
    await tester.pump();

    expect(find.text('Скачиваем обновление'), findsOneWidget);
    expect(find.text('67 МБ из 160 МБ'), findsOneWidget);

    await tester.tap(find.text('ОТМЕНА'));
    await tester.pump();
    expect(cancels, 1);
  });

  testWidgets('preparing stage explains the handover to the installer', (tester) async {
    await pump(tester);
    progress.value = const UpdateProgress(stage: 'preparing');
    await tester.pump();

    expect(find.text('Готовим установку'), findsOneWidget);
    expect(find.textContaining('Передаём файл системному установщику'), findsOneWidget);
    expect(find.text('ОТМЕНА'), findsNothing);
  });

  testWidgets('awaiting_user asks for the system confirmation', (tester) async {
    await pump(tester);
    progress.value = const UpdateProgress(stage: 'awaiting_user');
    await tester.pump();

    expect(find.text('Подтвердите установку'), findsOneWidget);
    expect(find.textContaining('Нажмите «Установить»'), findsOneWidget);
  });

  testWidgets('failure keeps the reason and offers a retry', (tester) async {
    await pump(tester);
    progress.value = const UpdateProgress(stage: 'failed', error: 'Недостаточно места для установки');
    await tester.pump();

    expect(find.text('Обновление не удалось'), findsOneWidget);
    expect(find.text('Недостаточно места для установки'), findsOneWidget);

    await tester.tap(find.text('ПОВТОРИТЬ'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('installed stage confirms and stops asking for input', (tester) async {
    await pump(tester);
    progress.value = const UpdateProgress(stage: 'installed', label: 'Обновление установлено');
    await tester.pump();

    expect(find.text('Готово'), findsOneWidget);
    expect(find.textContaining('Обновление установлено'), findsOneWidget);
    expect(find.text('ПОВТОРИТЬ'), findsNothing);
    expect(find.text('ОТМЕНА'), findsNothing);
  });
}
