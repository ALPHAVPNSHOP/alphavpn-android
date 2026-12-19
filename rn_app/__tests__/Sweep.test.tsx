import React from 'react';
import ReactTestRenderer from 'react-test-renderer';

// Обход нажимает всё подряд: настоящие таймеры и сеть доживали до teardown Jest
// и падали с «import after the Jest environment has been torn down».
jest.useFakeTimers();
(globalThis as unknown as { fetch: unknown }).fetch = jest.fn(() =>
  Promise.resolve({ ok: false, json: async () => ({}) }),
);

const mockAnswers: Record<string, unknown> = {
  status: { connected: false, connecting: false },
  sub_info: { total: 1000, used: 100, expire: 1900000000, name: 'AlphaVPN' },
  nodes: [{ name: 'DE-1', link: 'vless://abc@de.example:443#DE-1', country: 'DE', ping: 42 }],
  last_link: 'vless://abc@de.example:443#DE-1',
  favorites_get: [],
  account: { authenticated: false, email: '', subscription: null },
  quests_list: {
    signed_in: false,
    quests: [
      { id: 'ad', title: 'Ролик', description: 'смотрите', reward_label: '1 ч', limit: 2, used: 0, once: false, available: true, reason: '', reward_seconds: 3600 },
      { id: 'daily', title: 'Заходить каждый день', description: 'раз в сутки', reward_label: '1 ч', limit: 1, used: 0, once: false, available: true, reason: '', reward_seconds: 3600 },
      { id: 'telegram', title: 'Подписаться на канал', description: 'новости', reward_label: '3 ч', limit: 1, used: 0, once: true, available: true, reason: '', reward_seconds: 10800 },
    ],
    bonus_seconds_today: 0,
    bonus_seconds_total: 0,
    day_cap_seconds: 10800,
    referral: { code: 'ab12cd', invited: 0, inviter_seconds: 172800, invitee_seconds: 86400 },
  },
  plans_list: [{ id: 'p1', title: '1 месяц', price: '269', days: 30 }],
  plans: [{ id: 'p1', title: '1 месяц', price: '269', days: 30 }],
  promo_check: { valid: true, percent: 10, reason: '' },
  create_order: { order_id: 'o1', amount: '269', payment_url: 'https://pay.example/1' },
  pay_order: { order_id: 'o1', payment_url: 'https://pay.example/1' },
  ads_available: true,
  ads_ready: true,
  split_apps: [{ package: 'ru.bank', label: 'Банк', system: false }],
  split_selected: [],
  split_get: [],
  support_list: { guest: false, tickets: [] },
  logs_get: 'журнал',
  kill_switch_status: { enabled: false },
  auto_connect_get: false,
  ipv6_get: false,
  battery_status: true,
  settings_get: {},
  devices_list: { devices: [] },
  notifications_get: true,
  onboarding_seen: true,
  bootstrap: { ok: true },
};

jest.mock('../src/native', () => ({
  EVENT_NAME: 'alphavpnEvent',
  onEvent: () => () => undefined,
  call: jest.fn((method: string) => Promise.resolve(mockAnswers[method] ?? null)),
}));

jest.mock('react-native-safe-area-context', () => {
  const ReactLib = require('react');
  const { View } = require('react-native');
  const wrap = ({ children }: { children: React.ReactNode }) => ReactLib.createElement(View, null, children);
  return {
    SafeAreaProvider: wrap,
    SafeAreaView: wrap,
    useSafeAreaInsets: () => ({ top: 0, bottom: 0, left: 0, right: 0 }),
    useSafeAreaFrame: () => ({ x: 0, y: 0, width: 390, height: 844 }),
  };
});

import App from '../App';
import { call } from '../src/native';

const bridge = call as unknown as jest.Mock;

const mounted: ReactTestRenderer.ReactTestRenderer[] = [];

afterEach(() => {
  // Размонтируем всё: иначе таймеры экранов доживают до конца прогона и стреляют
  // уже после teardown Jest — в CI это давало «Cannot read properties of undefined».
  mounted.splice(0).forEach(renderer => {
    ReactTestRenderer.act(() => renderer.unmount());
  });
  jest.clearAllTimers();
});

afterAll(() => {
  jest.useRealTimers();
});

const labelsOf = (node: ReactTestRenderer.ReactTestInstance): string[] =>
  node
    .findAll(child => typeof child.props?.children === 'string')
    .map(child => String(child.props.children).trim());

const pressables = (renderer: ReactTestRenderer.ReactTestRenderer) =>
  renderer.root
    .findAll(node => typeof node.props?.onPress === 'function' || typeof node.props?.onValueChange === 'function')
    .map(node => ({ node, labels: labelsOf(node) }))
    .filter(item => item.labels.length > 0);

test('обход кнопок: ни одно нажатие не падает и не уходит в несуществующий метод', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
  });
  mounted.push(renderer);
  await ReactTestRenderer.act(async () => {});

  const failures: string[] = [];
  const pressed = new Set<string>();
  const tabs = ['Главная', 'Серверы', 'Квесты', 'Настройки'];

  for (const tab of tabs) {
    const tabButton = renderer.root
      .findAll(node => typeof node.props?.onPress === 'function' && labelsOf(node).includes(tab))
      .sort((a, b) => a.findAll(() => true).length - b.findAll(() => true).length)[0];
    if (!tabButton) {
      failures.push(`вкладка ${tab} не найдена`);
      continue;
    }
    await ReactTestRenderer.act(async () => {
      tabButton.props.onPress();
    });
    await ReactTestRenderer.act(async () => {});

    for (let step = 0; step < 40; step += 1) {
      const next = pressables(renderer).find(item => {
        const label = `${tab}:${item.labels.join('|')}`;
        return !pressed.has(label);
      });
      if (!next) {
        break;
      }
      const key = `${tab}:${next.labels.join('|')}`;
      pressed.add(key);
      const before = bridge.mock.calls.length;
      try {
        await ReactTestRenderer.act(async () => {
          if (typeof next.node.props.onPress === 'function') {
            next.node.props.onPress();
          } else {
            next.node.props.onValueChange(true);
          }
        });
        await ReactTestRenderer.act(async () => {});
      } catch (e) {
        failures.push(`${key} -> упало: ${e instanceof Error ? e.message : String(e)}`);
      }
      const calls = bridge.mock.calls.slice(before).map(([name]) => String(name));
      const broken = calls.filter(name => name === 'undefined' || name === 'null' || name === '');
      if (broken.length > 0) {
        failures.push(`${key} -> вызов без имени метода`);
      }
      if (calls.length === 0 && next.labels.length === 0) {
        failures.push(`${key} -> нажатие ничего не вызвало`);
      }
    }
  }

  // eslint-disable-next-line no-console
  // Обход должен реально доходить до кнопок: пустое дерево — тоже провал.
  expect(pressed.size).toBeGreaterThan(100);
  expect(failures).toEqual([]);
});
