type Bridge = typeof import('../src/native');

function loadBridge(os: 'ios' | 'android'): Bridge {
  jest.resetModules();
  jest.doMock('react-native', () => ({
    Platform: { OS: os },
    NativeModules: {},
    DeviceEventEmitter: { addListener: () => ({ remove: () => {} }) },
  }));
  return require('../src/native');
}

describe('платформенные ограничения моста', () => {
  afterEach(() => {
    jest.dontMock('react-native');
  });

  it('на iOS split tunnel и kill switch отклоняются понятной ошибкой', async () => {
    const { call } = loadBridge('ios');
    await expect(call('split_apps', {})).rejects.toThrow('На iOS этой возможности нет');
    await expect(call('kill_switch_status', {})).rejects.toMatchObject({
      name: 'UnsupportedPlatformError',
    });
  });

  it('на iOS остальные команды идут в нативный модуль', async () => {
    const { call } = loadBridge('ios');
    await expect(call('bootstrap', {})).rejects.toMatchObject({ name: 'NativeMissingError' });
  });

  it('на Android те же команды не блокируются платформой', async () => {
    const { call } = loadBridge('android');
    await expect(call('split_apps', {})).rejects.toMatchObject({ name: 'NativeMissingError' });
  });
});
