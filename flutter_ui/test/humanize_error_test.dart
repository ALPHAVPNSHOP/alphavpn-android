import 'package:flutter_test/flutter_test.dart';
import 'package:alphavpn/main.dart';

void main() {
  test('timeouts are described in plain language', () {
    expect(humanizeError(Exception('SocketTimeoutException: timeout')), contains('не ответил'));
    expect(humanizeError(Exception('TimeoutException after 0:00:08')), contains('не ответил'));
  });

  test('dns and connectivity failures are explained', () {
    expect(humanizeError(Exception('UnknownHostException: alphavpnshop.ru')), contains('проверьте интернет'));
    expect(humanizeError(Exception('SocketException: Connection reset by peer')), contains('соединение прервано'));
  });

  test('unknown errors keep the original text without the exception prefix', () {
    expect(humanizeError(Exception('Сервер вернул 500')), 'Сервер вернул 500');
    expect(humanizeError('PlatformException(ERR, нет доступа)'), contains('нет доступа'));
  });
}
