import { describeServer } from '../src/data/servers';

test('флаг из имени узла остаётся эмодзи, а не двумя буквами', () => {
  const server = describeServer('🇸🇪 Швеция · Стокгольм');
  expect(server.flag).toBe('🇸🇪');
  expect(server.code).toBe('SE');
  expect(server.title).toBe('Швеция');
  expect(server.subtitle).toBe('Стокгольм');
});

test('флаг берётся из названия страны, когда в имени узла его нет', () => {
  // Реальные имена из подписки: «Германия TCP · вход МСК».
  expect(describeServer('Германия TCP').flag).toBe('🇩🇪');
  const msk = describeServer('Германия TCP · вход МСК');
  expect(msk.flag).toBe('🇩🇪');
  expect(msk.code).toBe('DE');
  expect(msk.title).toBe('Германия TCP');
  expect(msk.subtitle).toBe('вход МСК');
});

test('флаг собирается из кода страны в имени', () => {
  expect(describeServer('DE · Франкфурт').flag).toBe('🇩🇪');
  expect(describeServer('Netherlands Amsterdam').flag).toBe('🇳🇱');
});

test('неизвестная страна не ломает плашку', () => {
  const server = describeServer('Луна · Кратер');
  expect(server.flag).toBe('');
  expect(server.code).toHaveLength(2);
  expect(server.title).toBe('Луна');
});
