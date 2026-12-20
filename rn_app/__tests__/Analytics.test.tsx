/**
 * Аналитика не должна терять события: без сети они ждут в очереди
 * и уходят, когда сервер снова отвечает.
 */
type TrackModule = typeof import('../src/analytics/track');

function load(): TrackModule {
  jest.resetModules();
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  return require('../src/analytics/track') as TrackModule;
}

beforeEach(() => {
  jest.useFakeTimers();
  (globalThis as unknown as { __DEV__: boolean }).__DEV__ = false;
});

afterEach(() => {
  jest.useRealTimers();
  jest.restoreAllMocks();
});

test('успешная отправка очищает очередь', async () => {
  const fetchMock = jest.fn().mockResolvedValue({ ok: true });
  globalThis.fetch = fetchMock as unknown as typeof fetch;

  const { track, pendingEvents } = load();
  track('paywall_view');
  track('connect_ok', 'vless://se');

  await jest.advanceTimersByTimeAsync(1500);

  expect(fetchMock).toHaveBeenCalledTimes(2);
  expect(pendingEvents()).toBe(0);
  const body = JSON.parse(String((fetchMock.mock.calls[0][1] as RequestInit).body));
  expect(body).toEqual({ kind: 'paywall_view', detail: '' });
});

test('без сети событие остаётся и уходит после восстановления связи', async () => {
  const failing = jest.fn().mockRejectedValue(new Error('offline'));
  globalThis.fetch = failing as unknown as typeof fetch;

  const { track, pendingEvents } = load();
  track('paywall_view');

  await jest.advanceTimersByTimeAsync(1500);
  expect(pendingEvents()).toBe(1);

  const working = jest.fn().mockResolvedValue({ ok: true });
  globalThis.fetch = working as unknown as typeof fetch;

  await jest.advanceTimersByTimeAsync(16000);
  expect(working).toHaveBeenCalledTimes(1);
  expect(pendingEvents()).toBe(0);
});

test('ответ сервера с ошибкой тоже не теряет событие', async () => {
  globalThis.fetch = jest.fn().mockResolvedValue({ ok: false, status: 500 }) as unknown as typeof fetch;

  const { track, pendingEvents } = load();
  track('paywall_view');

  await jest.advanceTimersByTimeAsync(1500);
  expect(pendingEvents()).toBe(1);
});
