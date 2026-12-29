const mockAnswers: Record<string, unknown> = {
  app_version: {
    code: 1032,
    name: '4.1.3-rn',
    abi: 'arm64-v8a',
    model: 'Google Pixel 7',
    os: 'Android 14',
  },
  trial_identifier: 'install-abc-123',
  account_identity: { authenticated: true, email: 'user@example.com' },
};

jest.mock('../src/native', () => ({
  EVENT_NAME: 'alphavpnEvent',
  onEvent: () => () => undefined,
  call: jest.fn((method: string) => Promise.resolve(mockAnswers[method] ?? null)),
}));

import { reportInstall, reportInstallReport } from '../src/app/installs';

const fetchMock = jest.fn();
(globalThis as unknown as { fetch: unknown }).fetch = fetchMock;

beforeEach(() => {
  fetchMock.mockReset();
});

test('отчёт об установке несёт версию, устройство и аккаунт', async () => {
  fetchMock.mockResolvedValue({
    ok: true,
    json: async () => ({ ok: true, update: null }),
  });

  const update = await reportInstall();

  expect(update).toBeNull();
  const [url, init] = fetchMock.mock.calls[0];
  expect(String(url)).toContain('/api/app/install');
  const body = JSON.parse(init.body);
  expect(body).toMatchObject({
    install_id: 'install-abc-123',
    version_code: 1032,
    version_name: '4.1.3-rn',
    abi: 'arm64-v8a',
    model: 'Google Pixel 7',
    os: 'Android 14',
    account: 'user@example.com',
  });
});

test('адресная доставка из ответа попадает в проверку обновлений', async () => {
  fetchMock.mockResolvedValue({
    ok: true,
    json: async () => ({
      ok: true,
      update: { versionCode: 1033, version: '4.1.4-rn', url: 'https://site/b.apk' },
    }),
  });

  await expect(reportInstall()).resolves.toMatchObject({ versionCode: 1033 });
});

test('доставка не новее установленной игнорируется, сеть не мешает запуску', async () => {
  fetchMock.mockResolvedValue({
    ok: true,
    json: async () => ({ ok: true, update: { versionCode: 1032, version: '4.1.3-rn' } }),
  });
  await expect(reportInstall()).resolves.toBeNull();

  fetchMock.mockRejectedValue(new Error('нет сети'));
  await expect(reportInstall()).resolves.toBeNull();
});

test('отозванная сборка приходит с причиной, а не как обновление', async () => {
  fetchMock.mockResolvedValue({
    ok: true,
    json: async () => ({
      ok: true,
      update: null,
      revoked: true,
      revokedCode: 1032,
      reason: 'сборка падала на Android 14',
    }),
  });

  const report = await reportInstallReport();

  expect(report).toMatchObject({ revoked: true, reason: 'сборка падала на Android 14' });
  expect(report?.update).toBeNull();
  // Старый путь видит только доставку и потому молчит: молчание здесь безопасно.
  await expect(reportInstall()).resolves.toBeNull();
});

test('обычный ответ без отзыва не пугает человека', async () => {
  fetchMock.mockResolvedValue({ ok: true, json: async () => ({ ok: true, update: null }) });
  await expect(reportInstallReport()).resolves.toMatchObject({ revoked: false, reason: '' });
});
