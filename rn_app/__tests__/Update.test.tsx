import { is32Bit, pickTarget, updateState, VersionManifest } from '../src/update/update';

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
