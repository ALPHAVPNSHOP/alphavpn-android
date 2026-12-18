import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alphavpn/quests_page.dart';

const _channel = MethodChannel('alphavpn/native');

Map<String, dynamic> _quest(String id, String title, {bool available = true, String reason = '', int used = 0, bool once = false}) => {
      'id': id,
      'title': title,
      'description': 'описание $id',
      'reward_label': '2 часа',
      'reward_seconds': 7200,
      'limit': 3,
      'used': used,
      'once': once,
      'available': available,
      'reason': reason,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;

  void mock(List<Map<String, dynamic>> quests,
      {Map<String, dynamic>? claim, Map<String, dynamic> extra = const {}, String pendingCode = ''}) {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'quests_list':
          return {
            'signed_in': true,
            'bonus_seconds_today': 7200,
            'bonus_seconds_total': 10800,
            'day_cap_seconds': 21600,
            'quests': quests,
            ...extra,
          };
        case 'take_ref_code':
          return pendingCode;
        case 'quest_claim':
          return claim ?? {'ok': true, 'granted_seconds': 7200, 'granted_label': '2 часа'};
        default:
          return true;
      }
    });
  }

  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: QuestsPage(showRewardedAd: () async => true, onGranted: () async {})),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('renders quests and the daily bonus counter', (tester) async {
    mock([_quest('daily', 'Заходить каждый день'), _quest('telegram', 'Подписаться на канал', available: false, reason: 'Уже выполнено', used: 1, once: true)]);
    await pumpPage(tester);
    expect(find.text('Заходить каждый день'), findsOneWidget);
    expect(find.text('Подписаться на канал'), findsOneWidget);
    expect(find.text('Выполнено'), findsOneWidget);
    expect(find.text('2 ч'), findsOneWidget);
    expect(find.text('Получить'), findsOneWidget);
  });

  testWidgets('claiming a quest reports the granted time and refreshes', (tester) async {
    mock([_quest('daily', 'Заходить каждый день')]);
    var refreshed = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: QuestsPage(showRewardedAd: () async => true, onGranted: () async => refreshed = true)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Получить'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), contains('quest_claim'));
    expect(calls.firstWhere((c) => c.method == 'quest_claim').arguments, {'quest_id': 'daily'});
    expect(find.text('Начислено 2 часа бесплатного доступа'), findsOneWidget);
    expect(refreshed, isTrue);
  });

  testWidgets('a skipped ad is not claimed', (tester) async {
    mock([_quest('ad', 'Посмотреть рекламный ролик')]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: QuestsPage(showRewardedAd: () async => false, onGranted: () async {})),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Получить'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), isNot(contains('quest_claim')));
    expect(find.textContaining('не был просмотрен'), findsOneWidget);
  });

  testWidgets('shows the streak, the reset countdown and the invite code', (tester) async {
    mock(
      [_quest('daily', 'Заходить каждый день')],
      extra: {
        'streak': 3,
        'streak_bonus_seconds': 1800,
        'day_resets_in_seconds': 3600,
        'referral': {'code': 'wtpev8uy', 'invited': 2, 'inviter_seconds': 172800, 'invitee_seconds': 86400},
      },
    );
    await pumpPage(tester);
    expect(find.textContaining('Серия: 3 дн.'), findsOneWidget);
    expect(find.textContaining('Лимиты обнулятся через 1 ч'), findsOneWidget);
    expect(find.text('wtpev8uy'), findsOneWidget);
    expect(find.text('приглашено: 2'), findsOneWidget);
  });

  testWidgets('an invite link asks to apply its code', (tester) async {
    mock([_quest('daily', 'Заходить каждый день')], pendingCode: 'abc12345');
    await pumpPage(tester);
    expect(find.text('Код приглашения'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'abc12345'), findsOneWidget);
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'referral_apply' && call.arguments['code'] == 'abc12345'), isTrue);
  });

  testWidgets('server errors are shown as a message', (tester) async {
    mock([_quest('daily', 'Заходить каждый день')]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'quests_list') {
        return {
          'signed_in': true,
          'bonus_seconds_today': 0,
          'bonus_seconds_total': 0,
          'day_cap_seconds': 21600,
          'quests': [_quest('daily', 'Заходить каждый день')],
        };
      }
      throw PlatformException(code: 'QUEST_CLAIM', message: 'Дневной лимит бонусов исчерпан');
    });
    await pumpPage(tester);
    await tester.tap(find.text('Получить'));
    await tester.pumpAndSettle();
    expect(find.text('Дневной лимит бонусов исчерпан'), findsOneWidget);
  });
}
