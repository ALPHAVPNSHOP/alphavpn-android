/**
 * Сквозная проверка вкладок и разделов: с правдоподобными ответами моста
 * каждая кнопка должна открывать свой экран, а не пустоту.
 */
import React from 'react';
import ReactTestRenderer from 'react-test-renderer';

const mockAnswers: Record<string, unknown> = {
  app_version: { code: 1011, name: '4.0.0-rn', abi: 'arm64-v8a' },
  vpn_status: { connected: true, connecting: false },
  session_traffic: { rx: 1024, tx: 2048, since: Date.now() - 60000, running: true },
  exit_ip: '185.10.20.30',
  bootstrap: { connected: true },
  refresh: {
    servers: [
      { name: '🇸🇪 Швеция · Стокгольм', link: 'vless://se' },
      { name: '🇩🇪 Германия · Франкфурт', link: 'vless://de' },
    ],
    traffic: '1,2 ГБ из 100 ГБ',
    used: '1,2 ГБ',
    limit: '100 ГБ',
    usage: '12',
    access: 'Подписка активна • до 01.02.2027',
    expiry: '01.02.2027',
    daysText: '48 дней',
    devicesText: '2 из 5',
    email: 'user@example.com',
    guest: false,
  },
  last_link: 'vless://se',
  favorites_get: ['vless://de'],
  account_identity: { authenticated: true, email: 'user@example.com' },
  devices: { total: 2, limit: 5, remaining: 3, devices: [{ hwid: 'a', platform: 'android', os_version: '14', model: 'Pixel', updated_at: 'сегодня' }] },
  account_orders: [{ id: 'o1', plan_name: 'Месяц', amount: '299', status: 'paid', created_at: '01.12.2026' }],
  plans: [{ id: 'p1', name: 'Месяц', days: 30, price: 299, description: '', popular: true }],
  quests_list: { quests: [{ id: 'ad', title: 'Ролик', description: 'смотрите', reward_label: '+1 день', limit: 3, used: 1, once: false, available: true, reason: '', reward_seconds: 86400 }], bonus_seconds_today: 0, bonus_seconds_total: 7200, day_cap_seconds: 10800 },
  ads_available: true,
  ads_ready: true,
  split_apps: [{ package: 'ru.bank', label: 'Банк', system: false }],
  split_selected: ['ru.bank'],
  support_list: { guest: false, tickets: [{ id: 't1', subject: 'Не подключается', status: 'answered', created_at: 'сегодня' }] },
  support_ticket: { id: 't1', subject: 'Не подключается', status: 'answered', messages: [{ author: 'admin', body: 'Проверьте сеть', created_at: '12:00' }] },
  logs_get: 'журнал событий',
  kill_switch_status: { enabled: false },
  auto_connect_get: false,
  ipv6_get: false,
  battery_status: true,
  dns_get: '',
  onboarding_seen: true,
  take_ref_code: '',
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

const mounted: ReactTestRenderer.ReactTestRenderer[] = [];

afterEach(() => {
  mounted.splice(0).forEach(renderer => {
    ReactTestRenderer.act(() => renderer.unmount());
  });
});

async function mount(): Promise<ReactTestRenderer.ReactTestRenderer> {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
  });
  await ReactTestRenderer.act(async () => {});
  mounted.push(renderer);
  return renderer;
}

function screenText(renderer: ReactTestRenderer.ReactTestRenderer): string {
  return JSON.stringify(renderer.toJSON());
}

async function press(renderer: ReactTestRenderer.ReactTestRenderer, label: string): Promise<void> {
  const candidates = renderer.root.findAll(node => typeof node.props?.onPress === 'function');
  const target = candidates.find(node =>
    node.findAll(child => typeof child.props?.children === 'string' && child.props.children.includes(label)).length > 0,
  );
  if (!target) {
    throw new Error(`кнопка «${label}» не найдена`);
  }
  await ReactTestRenderer.act(async () => {
    target.props.onPress();
  });
  await ReactTestRenderer.act(async () => {});
}

test('каждая вкладка открывает свой раздел', async () => {
  const renderer = await mount();

  expect(screenText(renderer)).toContain('Отключить');

  await press(renderer, 'Серверы');
  expect(screenText(renderer)).toContain('Ваши узлы');
  expect(screenText(renderer)).toContain('Швеция');

  await press(renderer, 'Квесты');
  expect(screenText(renderer)).toContain('Ролик');

  await press(renderer, 'Настройки');
  expect(screenText(renderer)).toContain('Автоподключение');
  expect(screenText(renderer)).toContain('Kill Switch');

  await press(renderer, 'Главная');
  expect(screenText(renderer)).toContain('185.10.20.30');
});

test('разделы из настроек и главной открываются и закрываются', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Исключения');
  expect(screenText(renderer)).toContain('Выбрано: 1');
  await press(renderer, '‹');
  expect(screenText(renderer)).toContain('Автоподключение');

  await press(renderer, 'Главная');
  await press(renderer, 'user@example.com');
  expect(screenText(renderer)).toContain('Профиль');
  expect(screenText(renderer)).toContain('Pixel');

  await press(renderer, 'Купить или продлить');
  expect(screenText(renderer)).toContain('Тарифы');
  expect(screenText(renderer)).toContain('299');

  await press(renderer, '‹');
  await press(renderer, 'Поддержка');
  expect(screenText(renderer)).toContain('Не подключается');
});

test('карточка подписки и журнал доступны из аккаунта', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Аккаунт');
  expect(screenText(renderer)).toContain('Подписка активна');

  await press(renderer, 'Журнал событий');
  expect(screenText(renderer)).toContain('журнал событий');
});
