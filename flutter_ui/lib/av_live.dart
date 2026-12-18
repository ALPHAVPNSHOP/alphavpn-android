import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Общие вызовы «живых» функций: телеметрия транспортов, проверка доступности
/// сайтов через туннель, самодиагностика и пресеты раздельного туннелирования.
const String avApiBase = 'https://alphavpnshop.ru';

const MethodChannel _channel = MethodChannel('alphavpn/native');

Future<Map<String, dynamic>> avGet(String path, {Duration timeout = const Duration(seconds: 8)}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(Uri.parse('$avApiBase$path'));
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) {
      await response.drain<void>();
      return const {};
    }
    final body = await response.transform(utf8.decoder).join();
    final decoded = jsonDecode(body);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
  } catch (_) {
    return const {};
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> avPost(
  String path,
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.postUrl(Uri.parse('$avApiBase$path'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close().timeout(timeout);
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode < 200 || response.statusCode >= 300) return const {};
    final decoded = jsonDecode(text);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
  } catch (_) {
    return const {};
  } finally {
    client.close(force: true);
  }
}

/// Один сайт, проверенный через активный туннель.
class AvProof {
  const AvProof(this.name, this.ok, this.ms);

  final String name;
  final bool ok;
  final int ms;
}

/// Тянет список целей с сервера, чтобы список проверок менялся без обновления APK.
Future<List<AvProof>> avProveIt() async {
  final data = await avGet('/api/check/targets');
  final targets = (data['targets'] as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  return avProveSites(targets);
}

/// Проверяет цели реальным трафиком через SOCKS-порт Xray.
///
/// Само приложение исключено из своего туннеля, поэтому прямой запрос из Dart
/// показал бы доступ оператора, а не VPN: в России Instagram и X так не
/// открываются никогда, даже когда туннель работает.
Future<List<AvProof>> avProveSites(List<Map<String, dynamic>> targets) async {
  if (targets.isEmpty) return const [];
  Map? response;
  try {
    response = await _channel.invokeMethod<Map>('prove_sites', {
      'targets': [
        for (final target in targets)
          {
            'name': (target['name'] ?? '').toString(),
            'url': (target['url'] ?? '').toString(),
          },
      ],
      'timeout_ms': 6000,
    });
  } catch (_) {
    return const [];
  }
  if (response == null || response['ok'] != true) return const [];
  return [
    for (final item in (response['results'] as List? ?? const []).whereType<Map>())
      AvProof(
        (item['name'] ?? '').toString(),
        item['ok'] == true,
        (item['ms'] as num?)?.toInt() ?? 0,
      ),
  ];
}

Future<void> avReportCheck(List<AvProof> results, {String node = '', String transport = '', String installId = ''}) async {
  if (results.isEmpty) return;
  await avPost('/api/check/report', {
    'install_id': installId,
    'node': node,
    'transport': transport,
    'results': {for (final item in results) item.name: item.ok},
  });
}

/// Отправляет результат самодиагностики и возвращает человеческий совет с сервера.
Future<String> avReportDiagnostics({
  required List<Map<String, dynamic>> checks,
  String verdict = '',
  String log = '',
  String operator = '',
  String email = '',
  String installId = '',
  String appVersion = '',
  String device = '',
}) async {
  final data = await avPost('/api/diagnostics/report', {
    'checks': checks,
    'verdict': verdict,
    'log': log,
    'operator': operator,
    'email': email,
    'install_id': installId,
    'app_version': appVersion,
    'device': device,
  });
  return (data['advice'] ?? '').toString();
}

Future<void> avReportTransport({
  required String transport,
  required bool ok,
  int latencyMs = 0,
  String node = '',
  String operator = '',
  String installId = '',
  String appVersion = '',
}) async {
  if (transport.isEmpty) return;
  await avPost('/api/transport/report', {
    'transport': transport,
    'ok': ok,
    'latency_ms': latencyMs,
    'node': node,
    'operator': operator,
    'install_id': installId,
    'app_version': appVersion,
  });
}

/// Имя оператора связи. Без него статистика по операторам бессмысленна.
Future<String> avCarrierName() async {
  try {
    final value = await _channel.invokeMethod<String>('carrier_name');
    return (value ?? '').trim();
  } catch (_) {
    return '';
  }
}

Future<List<Map<String, dynamic>>> avSplitPresets() async {
  final data = await avGet('/api/split/presets');
  return (data['presets'] as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

/// Приводит ссылку подписки к имени транспорта, которое понимает бэкенд.
String avTransportFromLink(String link) {
  if (!link.startsWith('vless://')) return '';
  final lower = link.toLowerCase();
  if (lower.contains('security=reality')) return 'vless-reality';
  if (lower.contains('type=grpc')) return 'vless-grpc';
  if (lower.contains('type=ws')) return 'vless-ws-tls';
  return 'vless-plain';
}
