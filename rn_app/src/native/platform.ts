import { Platform } from 'react-native';
import type { Method } from './methods';

export const isIOS = Platform.OS === 'ios';

/**
 * Возможности, которых на iOS не будет: раздельный туннель по приложениям,
 * настройки always-on VPN и запрос исключения из энергосбережения — всё это
 * понятия Android. Экраны получают понятную ошибку вместо «модуль не подключён».
 */
const ANDROID_ONLY: ReadonlySet<Method> = new Set<Method>([
  'split_apps',
  'split_icon',
  'split_selected',
  'split_set',
  'kill_switch_status',
  'open_kill_switch_settings',
  'request_battery_exemption',
  'battery_status',
]);

export function isAndroidOnly(method: Method): boolean {
  return isIOS && ANDROID_ONLY.has(method);
}

export class UnsupportedPlatformError extends Error {
  constructor(method: Method) {
    super(`На iOS этой возможности нет: ${method}`);
    this.name = 'UnsupportedPlatformError';
  }
}
