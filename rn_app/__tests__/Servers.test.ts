import { describeServer } from '../src/data/servers';

test('флаг из имени узла остаётся эмодзи, а не двумя буквами', () => {
  const server = describeServer('🇸🇪 Швеция · Стокгольм');
  expect(server.flag).toBe('🇸🇪');
  expect(server.code).toBe('SE');
  expect(server.title).toBe('Швеция');
  expect(server.subtitle).toBe('Стокгольм');
});

test('флаг собирается из кода страны, если в имени только название', () => {
  expect(describeServer('DE · Франкфурт').flag).toBe('🇩🇪');
});

test('узел без флага и кода не ломает плашку', () => {
  const server = describeServer('Германия · Франкфурт');
  expect(server.flag).toBe('');
  expect(server.code).toHaveLength(2);
  expect(server.title).toBe('Германия');
});
