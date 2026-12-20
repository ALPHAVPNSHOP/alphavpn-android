import { chooseManifest, VersionManifest } from '../src/update/update';

const base: VersionManifest = { version: '4.1.3-rn', versionCode: 1032, url: 'https://site/a.apk' };
const targeted: VersionManifest = {
  version: '4.2.0-rn',
  versionCode: 1034,
  url: 'https://site/b.apk',
  notes: 'только для тестовых устройств',
};

test('адресная доставка перекрывает общий манифест', () => {
  expect(chooseManifest(base, targeted, 1032)).toBe(targeted);
});

test('старая доставка не откатывает приложение назад', () => {
  expect(chooseManifest(base, targeted, 1034)).toBe(base);
  expect(chooseManifest(base, { ...targeted, versionCode: 1032 }, 1032)).toBe(base);
});

test('без доставки остаётся общий манифест', () => {
  expect(chooseManifest(base, null, 1032)).toBe(base);
  expect(chooseManifest(null, null, 1032)).toBeNull();
});
