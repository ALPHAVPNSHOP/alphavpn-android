import { snoozeHolds, storedNumber, SNOOZE_MS } from '../src/update/update';

const NOW = 1_800_000_000_000;

test('отказ действует на ту версию, которую отложили', () => {
  expect(snoozeHolds(2067, 2067, NOW + SNOOZE_MS, false, NOW)).toBe(true);
  // Вышла новая сборка — окно возвращается, иначе человек пропустит исправление.
  expect(snoozeHolds(2067, 2068, NOW + SNOOZE_MS, false, NOW)).toBe(false);
});

test('срок отказа истёк — показываем снова', () => {
  expect(snoozeHolds(2067, 2067, NOW - 1, false, NOW)).toBe(false);
});

test('обязательное обновление не откладывается', () => {
  expect(snoozeHolds(2067, 2067, NOW + SNOOZE_MS, true, NOW)).toBe(false);
});

test('без записанного отказа окна не скрываем', () => {
  expect(snoozeHolds(0, 2067, NOW + SNOOZE_MS, false, NOW)).toBe(false);
});

test('мусор в настройках читается как ноль', () => {
  expect(storedNumber(null)).toBe(0);
  expect(storedNumber('')).toBe(0);
  expect(storedNumber('2067')).toBe(2067);
  expect(storedNumber('abc')).toBe(0);
});
