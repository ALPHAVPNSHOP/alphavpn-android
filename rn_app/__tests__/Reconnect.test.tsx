/**
 * Поведение VPN при обрыве: приложение само поднимает туннель с нарастающей
 * паузой, а после серии неудач показывает понятную ошибку вместо тишины.
 */
import React from 'react';
import ReactTestRenderer from 'react-test-renderer';
import { Pressable, Text } from 'react-native';

jest.mock('../src/native', () => require('../test-support/nativeMock').mock);

import { describeError, useVpn } from '../src/vpn/useVpn';
import { call } from '../src/native';

const bridge = call as unknown as jest.Mock;
const { state } = require('../test-support/nativeMock') as typeof import('../test-support/nativeMock');

function Harness(): React.JSX.Element {
  const { status, error, reconnectAttempt, toggle } = useVpn();
  return React.createElement(
    Pressable,
    { onPress: toggle },
    React.createElement(Text, null, `${status}|${reconnectAttempt}|${error ?? ''}`),
  );
}

function rendered(renderer: ReactTestRenderer.ReactTestRenderer): string {
  return JSON.stringify(renderer.toJSON());
}

async function flush(): Promise<void> {
  await ReactTestRenderer.act(async () => {
    await Promise.resolve();
  });
}

async function advance(ms: number): Promise<void> {
  await ReactTestRenderer.act(async () => {
    await jest.advanceTimersByTimeAsync(ms);
  });
}

beforeEach(() => {
  jest.useFakeTimers();
  bridge.mockClear();
  state.answers = {
    vpn_status: { connected: true, connecting: false },
    session_traffic: { rx: 0, tx: 0, rxRate: 0, txRate: 0, since: 0, running: true },
    last_link: 'vless://se',
    vpn_reconnect: true,
    connect: 'started',
    refresh: { servers: [{ link: 'vless://se' }] },
  };
});

afterEach(() => {
  jest.useRealTimers();
});

test('ошибки переводятся на человеческий язык', () => {
  expect(describeError('java.net.SocketTimeoutException')).toContain('не отвечает');
  expect(describeError('EHOSTUNREACH: Network is unreachable')).toContain('Нет интернета');
  expect(describeError('подписка истекла')).toContain('Подписка закончилась');
  expect(describeError('permission denied')).toContain('Разрешите подключение');
  expect(describeError('что-то неведомое')).toContain('Попробуйте ещё раз');
});

test('обрыв туннеля поднимается автоматически', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(Harness));
  });
  await flush();
  expect(rendered(renderer)).toContain('on|');

  // Туннель упал: следующий опрос видит «выключено», хотя пользователь не отключался.
  state.answers.vpn_status = { connected: false, connecting: false };
  await advance(2100);
  await flush();
  expect(rendered(renderer)).toContain('reconnecting');

  // Первая пауза — 1,5 секунды, затем попытка переподключения.
  await advance(1600);
  const reconnects = bridge.mock.calls.filter(([name]) => name === 'vpn_reconnect');
  expect(reconnects.length).toBeGreaterThan(0);

  renderer.unmount();
});

test('после серии неудач показывает ошибку и сдаётся', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(Harness));
  });
  await flush();

  state.answers.vpn_status = { connected: false, connecting: false };
  state.answers.vpn_reconnect = null;

  for (const delay of [1500, 3000, 6000, 12000, 20000, 25000]) {
    await advance(delay + 5000);
    await flush();
  }

  const tree = rendered(renderer);
  expect(tree).toContain('off|');
  expect(tree).toContain('Не удалось восстановить соединение');

  renderer.unmount();
});

test('ручное отключение не запускает переподключение', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(Harness));
  });
  await flush();

  // Отключение прошло успешно: мост сообщает «выключено».
  state.answers.vpn_status = { connected: false, connecting: false };
  const button = renderer.root.findAll(node => node.props?.onPress)[0];
  await ReactTestRenderer.act(async () => {
    await button.props.onPress();
  });
  await flush();

  await advance(3000);
  await flush();

  expect(rendered(renderer)).toContain('off|');
  expect(bridge.mock.calls.filter(([name]) => name === 'vpn_reconnect')).toHaveLength(0);

  renderer.unmount();
});

let toggleRef: (() => Promise<void>) | null = null;

function ToggleHarness(): React.JSX.Element {
  const { status, reconnectAttempt, toggle } = useVpn();
  toggleRef = toggle;
  return React.createElement(Text, null, `${status}|${reconnectAttempt}|`);
}

test('подключение не принимается за обрыв, пока сервис не поднялся', async () => {
  // Сервис отвечает "ещё не подключено" первые секунды: это нормальный старт,
  // а не обрыв. Раньше такой ответ запускал переподключение и гасил живой туннель.
  state.answers.vpn_status = { connected: false, connecting: false };
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(ToggleHarness));
  });
  await flush();
  expect(rendered(renderer)).toContain('off|');

  await ReactTestRenderer.act(async () => {
    await toggleRef?.();
  });
  await flush();
  expect(bridge).toHaveBeenCalledWith('connect', expect.anything());

  await advance(5000);
  await flush();
  expect(bridge.mock.calls.filter(([name]) => name === 'vpn_reconnect')).toHaveLength(0);
  expect(rendered(renderer)).not.toContain('reconnecting');

  state.answers.vpn_status = { connected: true, connecting: false };
  await advance(2100);
  await flush();
  expect(rendered(renderer)).toContain('on|');
});
