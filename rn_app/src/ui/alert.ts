import { Alert } from 'react-native';

export type AlertButton = {
  text: string;
  onPress?: () => void;
  style?: 'default' | 'cancel' | 'destructive';
};

/**
 * Системный диалог. В тестовом окружении react-native может прийти без Alert
 * (в CI модуль отдаётся без default), поэтому вызов защищён: на устройстве
 * поведение обычное, в тестах — предупреждение вместо падения.
 */
export function showAlert(title: string, message?: string, buttons?: AlertButton[]): void {
  const alert = Alert as
    | { alert?: (heading: string, body?: string, actions?: AlertButton[]) => void }
    | undefined;
  if (typeof alert?.alert === 'function') {
    alert.alert(title, message, buttons);
    return;
  }
  console.warn(`[alert] ${title}${message ? `: ${message}` : ''}`);
}
