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
  ping_server: 42,
  quest_start: { token: 'start-token', min_seconds: 0 },
  favorites_get: ['vless://de'],
  account_identity: { authenticated: true, email: 'user@example.com' },
  devices: { total: 2, limit: 5, remaining: 3, devices: [{ hwid: 'a', platform: 'android', os_version: '14', model: 'Pixel', updated_at: 'сегодня' }] },
  account_orders: [{ id: 'o1', plan_name: 'Месяц', amount: '299', status: 'paid', created_at: '01.12.2026' }],
  plans: [{ id: 'p1', name: 'Месяц', days: 30, price: 299, description: '', popular: true }],
  promo_check: { valid: true, percent: 10, reason: '' },
  create_order: { id: 'o1', order_id: 'o1', amount: '269', status: 'created', payment_url: 'https://pay.example/1' },
  pay_order: { order_id: 'o1', payment_url: 'https://pay.example/1', reused: false },
  quests_list: {
    signed_in: false,
    quests: [
      { id: 'ad', title: 'Ролик', description: 'смотрите до конца', reward_label: '1 ч', limit: 2, used: 0, once: false, available: true, reason: '', reward_seconds: 3600 },
      { id: 'daily', title: 'Заходить каждый день', description: 'раз в сутки', reward_label: '1 ч', limit: 1, used: 0, once: false, available: true, reason: '', reward_seconds: 3600 },
      { id: 'telegram', title: 'Подписаться на канал', description: 'новости', reward_label: '3 ч', limit: 1, used: 0, once: true, available: true, reason: '', reward_seconds: 10800 },
    ],
    bonus_seconds_today: 0,
    bonus_seconds_total: 7200,
    day_cap_seconds: 10800,
  },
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

const eventHandlers: ((event: Record<string, unknown>) => void)[] = [];

jest.mock('../src/native', () => ({
  EVENT_NAME: 'alphavpnEvent',
  onEvent: (handler: (event: Record<string, unknown>) => void) => {
    eventHandlers.push(handler);
    return () => {
      const index = eventHandlers.indexOf(handler);
      if (index >= 0) {
        eventHandlers.splice(index, 1);
      }
    };
  },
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
import { resetAccountCache } from '../src/data/account';
import { call } from '../src/native';

const bridge = call as unknown as jest.Mock;

beforeEach(() => {
  bridge.mockClear();
  resetAccountCache();
});

function callsTo(method: string): Record<string, unknown>[] {
  return bridge.mock.calls
    .filter(([name]) => name === method)
    .map(([, params]) => (params ?? {}) as Record<string, unknown>);
}

async function flush(): Promise<void> {
  await ReactTestRenderer.act(async () => {
    await new Promise<void>(resolve => setTimeout(resolve, 0));
  });
}

async function fill(renderer: ReactTestRenderer.ReactTestRenderer, placeholder: string, text: string): Promise<void> {
  const input = renderer.root.findAll(node => node.props?.placeholder === placeholder)[0];
  if (!input) {
    throw new Error(`поле «${placeholder}» не найдено`);
  }
  await ReactTestRenderer.act(async () => {
    input.props.onChangeText(text);
  });
}

async function pressSwitch(renderer: ReactTestRenderer.ReactTestRenderer, index: number): Promise<void> {
  const switches = renderer.root
    .findAll(node => node.props?.accessibilityRole === 'switch' && typeof node.props?.onPress === 'function')
    .filter(
      (node, index, all) => all.findIndex(other => other.props.accessible === node.props.accessible && other === node) === index,
    );
  const target = switches[index];
  if (!target) {
    throw new Error(`переключатель №${index} не найден`);
  }
  await ReactTestRenderer.act(async () => {
    target.props.onPress();
  });
  await ReactTestRenderer.act(async () => {});
}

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

async function pressIn(
  renderer: ReactTestRenderer.ReactTestRenderer,
  rowText: string,
  label: string,
): Promise<void> {
  const textsOf = (node: ReactTestRenderer.ReactTestInstance): string[] =>
    node
      .findAll(child => typeof child.props?.children === 'string')
      .map(child => String(child.props.children));

  // Самая маленькая нода, где есть и заголовок строки, и подпись кнопки — это строка списка.
  const row = renderer.root
    .findAll(node => {
      const texts = textsOf(node);
      return texts.some(text => text.includes(rowText)) && texts.some(text => text.includes(label));
    })
    .sort((a, b) => a.findAll(() => true).length - b.findAll(() => true).length)[0];
  const target = row?.findAll(node => typeof node.props?.onPress === 'function')[0];
  if (!target) {
    throw new Error(`в строке «${rowText}» нет кнопки «${label}»`);
  }
  await ReactTestRenderer.act(async () => {
    target.props.onPress();
  });
  await ReactTestRenderer.act(async () => {});
}

function screenText(renderer: ReactTestRenderer.ReactTestRenderer): string {
  return JSON.stringify(renderer.toJSON());
}

async function press(renderer: ReactTestRenderer.ReactTestRenderer, label: string): Promise<void> {
  const stringsOf = (node: ReactTestRenderer.ReactTestInstance): string[] =>
    node
      .findAll(child => typeof child.props?.children === 'string')
      .map(child => String(child.props.children).trim());

  const candidates = renderer.root
    .findAll(node => typeof node.props?.onPress === 'function')
    .map(node => ({ node, strings: stringsOf(node) }))
    .filter(item => item.strings.some(text => text.includes(label)))
    // Точное совпадение важнее частичного: «Сохранить» не должно попадать
    // в «Сохранить DNS» с другого, ещё смонтированного экрана.
    .sort((a, b) => {
      const exactA = a.strings.some(text => text === label) ? 0 : 1;
      const exactB = b.strings.some(text => text === label) ? 0 : 1;
      if (exactA !== exactB) {
        return exactA - exactB;
      }
      // Внутри строки списка лежат свои кнопки: берём самый вложенный обработчик,
      // иначе нажатие «пинг» уходило бы в подключение к узлу.
      return a.node.findAll(() => true).length - b.node.findAll(() => true).length;
    });
  const target = candidates[0]?.node;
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
  await press(renderer, 'Через VPN');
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

test('оплата собирает заказ с промокодом', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Купить или продлить');
  await fill(renderer, 'например WINTER', 'winter');
  await press(renderer, 'Применить промокод');
  expect(callsTo('promo_check')).toEqual([{ code: 'winter' }]);

  await press(renderer, 'Перейти к оплате');
  expect(callsTo('create_order')).toEqual([{ plan_id: 'p1', promo: 'WINTER' }]);
  expect(callsTo('pay_order')).toEqual([{ order_id: 'o1' }]);
});

test('переключатели настроек пишут в ядро', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await pressSwitch(renderer, 0);
  expect(callsTo('auto_connect_set')).toEqual([{ enabled: true }]);

  await pressSwitch(renderer, 1);
  expect(callsTo('ipv6_set')).toEqual([{ enabled: true }]);

  await pressSwitch(renderer, 2);
  expect(callsTo('theme_set').length).toBe(1);

  await fill(renderer, '1.1.1.1, 8.8.8.8', '9.9.9.9');
  await press(renderer, 'Сохранить DNS');
  expect(callsTo('dns_set')).toEqual([{ value: '9.9.9.9' }]);
});

test('список «через VPN» сохраняется пакетами', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Через VPN');
  await press(renderer, 'Банк');
  await press(renderer, 'Сохранить');
  expect(callsTo('split_set')).toEqual([{ packages: [] }]);
});

test('звёздочка и пинг работают по ссылке узла', async () => {
  const renderer = await mount();

  await press(renderer, 'Серверы');
  await flush();
  // Пинг замеряется сам при открытии списка — по разу на каждый узел.
  expect(callsTo('ping_server').map(item => item.link).sort()).toEqual(['vless://de', 'vless://se']);
  expect(renderer.root.findAll(node => String(node.props?.children ?? '').includes('42 мс')).length).toBeGreaterThan(0);

  await press(renderer, '☆');
  expect(callsTo('favorites_set')).toEqual([{ values: ['vless://se', 'vless://de'] }]);
});

test('поддержка отправляет обращение с темой и текстом', async () => {
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Поддержка');
  await press(renderer, 'Новое обращение');
  await fill(renderer, 'Например: не подключается на Wi-Fi', 'Не работает');
  await fill(renderer, 'Что случилось и что уже пробовали', 'Пишет ошибку');
  await press(renderer, 'Отправить');
  expect(callsTo('support_create')[0]).toMatchObject({ subject: 'Не работает', message: 'Пишет ошибку' });
});

test('вход отправляет почту и пароль, затем перечитывает подписку', async () => {
  mockAnswers.account_identity = { authenticated: false, email: '' };
  const renderer = await mount();

  await press(renderer, 'Настройки');
  await press(renderer, 'Аккаунт');
  await press(renderer, 'Войти');
  await fill(renderer, 'you@example.com', 'user@example.com');
  await fill(renderer, 'от 10 символов', '1234567890');
  await press(renderer, 'Войти');
  expect(callsTo('login')).toEqual([{ email: 'user@example.com', password: '1234567890' }]);
});

test('техработы на сервере видны баннером на всех вкладках', async () => {
  // fetch подменяется напрямую: приложение читает version.json и app-config.json.
  const target = globalThis as unknown as { fetch: unknown };
  const original = target.fetch;
  target.fetch = jest.fn((url: string) =>
    Promise.resolve({
      ok: true,
      json: async () =>
        String(url).includes('app-config')
          ? { maintenance: true, maintenanceMessage: 'Идут работы до 20:00' }
          : { versionCode: 1011, version: '4.0.0-rn' },
    }),
  );

  try {
    const renderer = await mount();
    expect(screenText(renderer)).toContain('Идут работы до 20:00');
    await press(renderer, 'Серверы');
    expect(screenText(renderer)).toContain('Идут работы до 20:00');
  } finally {
    target.fetch = original;
  }
});

test('квест «ролик»: без досмотра награды нет, после досмотра — начисляется', async () => {
  const renderer = await mount();
  await press(renderer, 'Квесты');
  await flush();
  bridge.mockClear();

  await press(renderer, 'Смотреть и получить 1 ч');
  expect(callsTo('ads_show_rewarded')).toHaveLength(1);
  expect(callsTo('quest_claim')).toHaveLength(0);

  eventHandlers.forEach(handler => handler({ adEvent: 'completed' }));
  await flush();

  const claims = callsTo('quest_claim');
  expect(claims).toHaveLength(1);
  expect(claims[0].quest_id).toBe('ad');
});

test('квест «telegram» открывает канал и только потом начисляет', async () => {
  const renderer = await mount();
  await press(renderer, 'Квесты');
  await flush();
  bridge.mockClear();

  await pressIn(renderer, 'Подписаться на канал', 'выполнить');
  const opened = callsTo('open_url');
  expect(opened).toHaveLength(1);
  expect(String(opened[0].url)).toContain('t.me/alphavpnshop');
  // Награда только по токену, который сервер выдал перед действием: иначе квест
  // начислялся простым нажатием, без открытия канала.
  expect(callsTo('quest_start').map(item => item.quest_id)).toContain('telegram');
  const claim = callsTo('quest_claim').find(item => item.quest_id === 'telegram');
  expect(claim?.token).toBe('start-token');
});

test('если сервер требует доступ — предлагаем активировать пробный', async () => {
  const original = bridge.getMockImplementation();
  bridge.mockImplementation((method: string) => {
    if (method === 'quest_claim') {
      return Promise.reject(new Error('Сначала активируйте подписку или пробный доступ'));
    }
    return Promise.resolve(mockAnswers[method] ?? null);
  });

  try {
    const renderer = await mount();
    await press(renderer, 'Квесты');
    await flush();
    await press(renderer, 'выполнить');
    expect(screenText(renderer)).toContain('Активируйте бесплатный доступ');

    bridge.mockClear();
    await press(renderer, 'Активировать бесплатно');
    expect(callsTo('guest')).toHaveLength(1);
  } finally {
    bridge.mockImplementation(original!);
  }
});

test('квест «только для аккаунта» ведёт на экран входа, а не в тупик', async () => {
  const original = bridge.getMockImplementation();
  bridge.mockImplementation((method: string) => {
    if (method === 'quests_list') {
      return Promise.resolve({
        signed_in: false,
        quests: [
          { id: 'telegram', title: 'Подписаться на канал', description: 'новости', reward_label: '3 ч', limit: 1, used: 0, once: true, available: false, reason: 'Войдите в аккаунт, чтобы выполнить квест', reward_seconds: 10800 },
        ],
        bonus_seconds_today: 0,
        bonus_seconds_total: 0,
        day_cap_seconds: 10800,
      });
    }
    return Promise.resolve(mockAnswers[method] ?? null);
  });

  try {
    const renderer = await mount();
    await press(renderer, 'Квесты');
    await flush();
    expect(screenText(renderer)).toContain('Войдите в аккаунт');

    await pressIn(renderer, 'Подписаться на канал', 'войти');
    await flush();
    expect(screenText(renderer)).toContain('you@example.com');
  } finally {
    bridge.mockImplementation(original!);
  }
});

test('кнопка подключения: зелёная с таймером, когда туннель работает', async () => {
  const renderer = await mount();
  const tree = JSON.stringify(renderer.toJSON());
  expect(tree).toContain('#2ee06a');
  expect(screenText(renderer)).toMatch(/\d{2}:\d{2}/);
});

test('кнопка подключения: красная и без таймера, когда туннель выключен', async () => {
  const original = bridge.getMockImplementation();
  bridge.mockImplementation((method: string) => {
    if (method === 'vpn_status') {
      return Promise.resolve({ connected: false, connecting: false });
    }
    if (method === 'session_traffic') {
      return Promise.resolve({ rx: 0, tx: 0, since: 0, running: false });
    }
    return Promise.resolve(mockAnswers[method] ?? null);
  });

  try {
    const renderer = await mount();
    const tree = JSON.stringify(renderer.toJSON());
    expect(tree).toContain('#ff1f3d');
    expect(tree).not.toContain('#2ee06a');
    expect(screenText(renderer)).not.toMatch(/\d{2}:\d{2}/);
  } finally {
    bridge.mockImplementation(original!);
  }
});

test('кнопка подключения: пока идёт подключение, круг зелёный', async () => {
  const original = bridge.getMockImplementation();
  bridge.mockImplementation((method: string) => {
    if (method === 'vpn_status') {
      return Promise.resolve({ connected: false, connecting: true });
    }
    return Promise.resolve(mockAnswers[method] ?? null);
  });

  try {
    const renderer = await mount();
    expect(JSON.stringify(renderer.toJSON())).toContain('#2ee06a');
    expect(screenText(renderer)).toContain('Подключение');
  } finally {
    bridge.mockImplementation(original!);
  }
});
