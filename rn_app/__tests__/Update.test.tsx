import {
  is32Bit,
  pickTarget,
  progressText,
  stageLabel,
  updateState,
  VersionManifest,
} from '../src/update/update';

const manifest: VersionManifest = {
  version: '3.20.3',
  versionCode: 87,
  url: 'https://example.test/arm64.apk',
  sha256: 'aaa',
  size: 62_000_000,
  url32: 'https://example.test/armv7.apk',
  sha256_32: 'bbb',
  size32: 59_000_000,
};

test('32-битное устройство получает отдельный APK', () => {
  expect(is32Bit('arm64-v8a')).toBe(false);
  expect(is32Bit('armeabi-v7a')).toBe(true);
  expect(pickTarget(manifest, 'armeabi-v7a')).toEqual({
    url: 'https://example.test/armv7.apk',
    sha256: 'bbb',
    size: 59_000_000,
  });
  expect(pickTarget(manifest, 'arm64-v8a')?.url).toBe('https://example.test/arm64.apk');
});

test('обновление предлагается только для более новой сборки', () => {
  expect(updateState(3, manifest, {})).toEqual({ available: true, required: false });
  expect(updateState(87, manifest, {})).toEqual({ available: false, required: false });
  expect(updateState(1003, manifest, {})).toEqual({ available: false, required: false });
  expect(updateState(80, manifest, { minVersionCode: 85 })).toEqual({ available: true, required: true });
  expect(updateState(0, manifest, {})).toEqual({ available: false, required: false });
});

test('этапы установки подписаны по-человечески', () => {
  expect(stageLabel('downloading')).toBe('Скачиваем файл');
  expect(stageLabel('verifying')).toBe('Проверяем файл');
  expect(stageLabel('awaiting_user')).toContain('Подтвердите установку');
  expect(stageLabel('failed')).toBe('Установка не удалась');
  expect(stageLabel(null)).toBe('');
});

test('прогресс показывает мегабайты и проценты, а не пустую полосу', () => {
  expect(progressText(34_200_000, 71_362_734)).toBe('33 МБ из 68 МБ · 48%');
  expect(progressText(0, 71_362_734)).toBe('');
  // Сервер не прислал размер — показываем хотя бы скачанное.
  expect(progressText(1_048_576, 0)).toBe('1,0 МБ');
});

describe('updateState: пауза обновлений', () => {
  const release = { version: '4.1.7-rn', versionCode: 1036, url: 'https://x/apk', sha256: 'abc' };

  it('флаг в конфиге выключает предложение', () => {
    expect(updateState(1035, release, { updatesPaused: true })).toEqual({
      available: false,
      required: false,
    });
  });

  it('флаг в манифесте тоже выключает', () => {
    expect(updateState(1035, { ...release, paused: true }, null)).toEqual({
      available: false,
      required: false,
    });
  });

  it('без флага обновление предлагается', () => {
    expect(updateState(1035, release, { updatesPaused: false }).available).toBe(true);
  });
});
