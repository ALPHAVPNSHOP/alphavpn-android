/**
 * Экраны должны монтироваться и без нативного ядра: бридж отвечает
 * NativeMissingError, интерфейс обязан показать заглушки вместо падения.
 */
import React from 'react';
import { TextInput } from 'react-native';
import ReactTestRenderer from 'react-test-renderer';
import { MainScreen } from '../src/screens/MainScreen';
import { QuestsScreen } from '../src/screens/QuestsScreen';
import { ServersScreen } from '../src/screens/ServersScreen';
import { SettingsScreen } from '../src/screens/SettingsScreen';
import { NavProvider } from '../src/nav';
import { ThemeProvider } from '../src/theme/ThemeProvider';
import { UpdateProvider } from '../src/update/UpdateProvider';

const noop = () => undefined;
const mounted: ReactTestRenderer.ReactTestRenderer[] = [];

afterEach(() => {
  mounted.splice(0).forEach(renderer => {
    ReactTestRenderer.act(() => renderer.unmount());
  });
});

/** Все подписи экрана одной строкой: так проще проверять, что текст отрисован. */
function textsOf(renderer: ReactTestRenderer.ReactTestRenderer): string {
  return JSON.stringify(renderer.toJSON());
}

async function mount(element: React.ReactElement): Promise<ReactTestRenderer.ReactTestRenderer> {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(
      <ThemeProvider>
        <NavProvider>
          <UpdateProvider>{element}</UpdateProvider>
        </NavProvider>
      </ThemeProvider>,
    );
  });
  mounted.push(renderer);
  return renderer;
}

test('главный экран показывает состояние подключения', async () => {
  const renderer = await mount(
    <MainScreen
      questCount={3}
      onOpenQuests={noop}
      onOpenServers={noop}
    />,
  );
  const text = textsOf(renderer);
  expect(text).toContain('Подключить');
  expect(text).toContain('Не защищено');
  expect(text).toContain('Трафик');
});

test('серверы ищутся по названию', async () => {
  const renderer = await mount(
    <ServersScreen
      servers={[
        { name: '🇸🇪 Швеция · Стокгольм', link: 'vless://se' },
        { name: '🇩🇪 Германия · Франкфурт', link: 'vless://de' },
      ]}
    />,
  );
  const input = renderer.root.findByType(TextInput);
  await ReactTestRenderer.act(async () => {
    input.props.onChangeText('герм');
  });
  const text = textsOf(renderer);
  expect(text).toContain('Германия');
  expect(text).not.toContain('Швеция');
});

test('квесты и настройки открываются без ядра', async () => {
  const quests = await mount(<QuestsScreen />);
  expect(textsOf(quests)).toContain('Посмотри рекламу');

  const settings = await mount(<SettingsScreen />);
  const text = textsOf(settings);
  expect(text).toContain('Kill Switch');
  expect(text).toContain('Тёмная тема');
});
