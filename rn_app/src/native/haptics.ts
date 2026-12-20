import { call } from '.';

export type HapticKind = 'tap' | 'success' | 'error';

/**
 * Тактильный отклик через нативное ядро: без лишней зависимости и без
 * вибрации в фоне — вызывается только по действию пользователя.
 */
export function haptic(kind: HapticKind = 'tap'): void {
  call('haptic', { kind }).catch(() => undefined);
}
