const EVENT_URL = 'https://alphavpnshop.ru/api/analytics/event';

/**
 * Событие воронки для админки. Отправка фоновая и не влияет на сценарий:
 * без сети или при ошибке сервера приложение работает как обычно.
 */
export function track(kind: string, detail = ''): void {
  // Отладочные сборки и тесты не должны попадать в воронку продукта.
  if (typeof __DEV__ !== 'undefined' && __DEV__) {
    return;
  }
  try {
    fetch(EVENT_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ kind, detail }),
    }).catch(() => undefined);
  } catch {
    // без сети или полифила fetch событие просто не уходит
  }
}
