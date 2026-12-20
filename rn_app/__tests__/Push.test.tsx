const mockAnswers: Record<string, unknown> = {};

jest.mock('../src/native', () => ({
  EVENT_NAME: 'alphavpnEvent',
  onEvent: () => () => undefined,
  call: jest.fn((method: string) => Promise.resolve(mockAnswers[method] ?? null)),
}));

const alerts: { title: string; body?: string }[] = [];
jest.mock('../src/ui/alert', () => ({
  showAlert: (title: string, body?: string) => {
    alerts.push({ title, body });
  },
}));

import { call } from '../src/native';
import { showPendingMessages } from '../src/app/push';

const callMock = call as unknown as jest.Mock;

beforeEach(() => {
  alerts.length = 0;
  callMock.mockClear();
  Object.keys(mockAnswers).forEach(key => delete mockAnswers[key]);
});

test('сообщения из админки показываются один раз и помечаются просмотренными', async () => {
  mockAnswers.push_pending = [
    { id: 7, title: 'Обновление AlphaVPN', body: 'Скачайте APK с сайта', audience: 'all' },
  ];

  const shown = await showPendingMessages();

  expect(shown).toBe(1);
  expect(alerts).toEqual([{ title: 'Обновление AlphaVPN', body: 'Скачайте APK с сайта' }]);
  expect(callMock).toHaveBeenCalledWith('push_seen', { ids: [7] });
});

test('без новых сообщений ничего не показываем и не отмечаем', async () => {
  const shown = await showPendingMessages();

  expect(shown).toBe(0);
  expect(alerts).toHaveLength(0);
  expect(callMock).not.toHaveBeenCalledWith('push_seen', expect.anything());
});

test('сбой загрузки сообщений не мешает запуску приложения', async () => {
  callMock.mockImplementationOnce(() => Promise.reject(new Error('сеть')));
  mockAnswers.push_pending = [{ id: 9, title: 'Технические работы', body: 'Скоро вернёмся' }];

  const shown = await showPendingMessages();

  expect(shown).toBe(0);
  expect(alerts).toHaveLength(0);
});
