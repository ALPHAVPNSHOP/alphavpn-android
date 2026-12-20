/**
 * Ручное отключение не должно выглядеть как обрыв: ядро ещё несколько секунд
 * отдаёт connected=true, и раньше это принималось за восстановление туннеля.
 */
import React from 'react';
import ReactTestRenderer from 'react-test-renderer';
import { Pressable, Text } from 'react-native';

jest.mock('../src/native', () => require('../test-support/nativeMock').mock);

import { call } from '../src/native';
import { useVpn } from '../src/vpn/useVpn';

const bridge = call as unknown as jest.Mock;
const { state } = require('../test-support/nativeMock') as typeof import('../test-support/nativeMock');

function Harness(): React.JSX.Element {
  const { status, toggle } = useVpn();
  return React.createElement(Pressable, { onPress: toggle }, React.createElement(Text, null, status));
}

function statusOf(renderer: ReactTestRenderer.ReactTestRenderer): string {
  return JSON.stringify(renderer.toJSON());
}

function button(renderer: ReactTestRenderer.ReactTestRenderer) {
  return renderer.root.findAll(node => typeof node.props?.onPress === 'function')[0];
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
    disconnect: true,
    vpn_reconnect: true,
  };
});

afterEach(() => {
  jest.useRealTimers();
});

test('отключение кнопкой не запускает восстановление соединения', async () => {
  let renderer: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(Harness));
  });
  await advance(0);
  expect(statusOf(renderer!)).toContain('"on"');

  await ReactTestRenderer.act(async () => {
    await button(renderer!).props.onPress();
  });
  expect(statusOf(renderer!)).toContain('"off"');

  // Ядро ещё не закрыло туннель и продолжает отвечать connected=true.
  await advance(2000);
  expect(statusOf(renderer!)).toContain('"off"');

  state.answers.vpn_status = { connected: false, connecting: false };
  await advance(4000);
  expect(statusOf(renderer!)).toContain('"off"');

  const reconnects = bridge.mock.calls.filter(([method]) => method === 'vpn_reconnect');
  expect(reconnects).toHaveLength(0);
});

test('затянувшийся обрыв после подключения поднимает туннель заново', async () => {
  let renderer: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(React.createElement(Harness));
  });
  await advance(0);

  await ReactTestRenderer.act(async () => {
    await button(renderer!).props.onPress();
  });
  await advance(2000);

  state.answers.vpn_status = { connected: false, connecting: false };
  state.answers.connect = 'started';
  await ReactTestRenderer.act(async () => {
    await button(renderer!).props.onPress();
  });

  // Первые секунды после подключения сервис ещё не поднялся — это не обрыв.
  await advance(5000);
  expect(bridge.mock.calls.filter(([method]) => method === 'vpn_reconnect')).toHaveLength(0);

  // Но если туннеля нет и спустя запас времени, соединение восстанавливается.
  await advance(25000);
  const reconnects = bridge.mock.calls.filter(([method]) => method === 'vpn_reconnect');
  expect(reconnects.length).toBeGreaterThan(0);
});
