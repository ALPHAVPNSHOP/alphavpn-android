import { DeviceEventEmitter, NativeModules } from 'react-native';
import type { Method } from './methods';
import { isAndroidOnly, UnsupportedPlatformError } from './platform';

type NativeBridge = {
  call: <T>(method: string, params: Record<string, unknown>) => Promise<T>;
};

const native = NativeModules.AlphaVpnNative as NativeBridge | undefined;

export const EVENT_NAME = 'alphavpnEvent';

export type VpnEvent = {
  connected?: boolean;
  connecting?: boolean;
  error?: string;
  [key: string]: unknown;
};

export class NativeMissingError extends Error {
  constructor() {
    super('Нативный модуль не подключён: проверьте регистрацию VpnPackage');
    this.name = 'NativeMissingError';
  }
}

/** Вызов команды нативного ядра. Ошибки приходят как обычный reject промиса. */
export function call<T = unknown>(
  method: Method,
  params: Record<string, unknown> = {},
): Promise<T> {
  if (isAndroidOnly(method)) {
    return Promise.reject(new UnsupportedPlatformError(method));
  }
  if (!native) {
    return Promise.reject(new NativeMissingError());
  }
  return native.call<T>(method, params);
}

export function onEvent(handler: (event: VpnEvent) => void): () => void {
  const subscription = DeviceEventEmitter.addListener(EVENT_NAME, handler);
  return () => subscription.remove();
}

export { METHODS } from './methods';
export type { Method } from './methods';
