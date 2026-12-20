/**
 * Экраны должны монтироваться и без нативного ядра: бридж отвечает
 * NativeMissingError, интерфейс обязан показать заглушки вместо падения.
 */
import React from 'react';
import { TextInput } from 'react-native';
import ReactTestRenderer from 'react-test-renderer';
import { MainScreen } from '../src/screens/MainScreen';
import { OnboardingScreen } from '../src/screens/OnboardingScreen';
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
    <MainScreen onOpenServers={noop} />,
  );
  const text = textsOf(renderer);
  expect(text).toContain('Подключить');
  expect(text).toContain('Не защищено');
  expect(text).toContain('Трафик');
  // Квестов в приложении больше нет, а «Через VPN» переехало в настройки.
  expect(text).not.toContain('Квесты');
  expect(text).not.toContain('Через VPN');
});

/** Нажимает самую вложенную кнопку с такой подписью. */
async function press(
  renderer: ReactTestRenderer.ReactTestRenderer,
  label: string,
): Promise<void> {
  const stringsOf = (node: ReactTestRenderer.ReactTestInstance): string[] =>
    node
      .findAll(child => typeof child.props?.children === 'string')
      .map(child => String(child.props.children).trim());
  const target = renderer.root
    .findAll(node => typeof node.props?.onPress === 'function')
    .filter(node => stringsOf(node).some(text => text.includes(label)))
    .sort((a, b) => a.findAll(() => true).length - b.findAll(() => true).length)[0];
  if (!target) {
    throw new Error(`кнопка «${label}» не найдена`);
  }
  await ReactTestRenderer.act(async () => {
    target.props.onPress();
  });
  await ReactTestRenderer.act(async () => {});
}

test('обучение объясняет по шагам, что именно нажать', async () => {
  const renderer = await mount(<OnboardingScreen />);

  let text = textsOf(renderer);
  expect(text).toContain('VPN в одно нажатие');
  expect(text).toContain('Пробный доступ на 3 дня');
  // Квестов больше нет — обучение не должно про них рассказывать.
  expect(text).not.toContain('квест');

  await press(renderer, 'Далее');
  text = textsOf(renderer);
  expect(text).toContain('Шаг 1 из 3');
  expect(text).toContain('Включите защиту');
  expect(text).toContain('Что нажать');
  expect(text).toContain('«ОК»');

  await press(renderer, 'Далее');
  text = textsOf(renderer);
  expect(text).toContain('Шаг 2 из 3');
  expect(text).toContain('«Серверы»');

  await press(renderer, 'Далее');
  text = textsOf(renderer);
  expect(text).toContain('Шаг 3 из 3');
  expect(text).toContain('«Защищено»');

  await press(renderer, 'Далее');
  text = textsOf(renderer);
  expect(text).toContain('Настройки → Как подключиться');
  expect(text).toContain('Подключить сейчас');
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

test('настройки открываются без ядра', async () => {
  const settings = await mount(<SettingsScreen />);
  const text = textsOf(settings);
  expect(text).toContain('Kill Switch');
  expect(text).toContain('Тёмная тема');
  expect(text).toContain('Через VPN');
});
