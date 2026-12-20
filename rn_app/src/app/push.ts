import { call } from '../native';
import { showAlert } from '../ui/alert';

export type PushMessage = {
  id?: number;
  title?: string;
  body?: string;
};

/**
 * Сообщения рассылки из админки. Сервер отдаёт только непоказанные этому пользователю,
 * поэтому после показа помечаем их просмотренными — иначе они всплывут при каждом запуске.
 */
export async function showPendingMessages(): Promise<number> {
  const messages = await call<PushMessage[]>('push_pending').catch(() => null);
  const shown = (messages ?? []).filter(
    (message): message is Required<PushMessage> =>
      typeof message?.id === 'number' && typeof message.title === 'string' && message.title.length > 0,
  );
  if (shown.length === 0) {
    return 0;
  }
  for (const message of shown) {
    showAlert(message.title, message.body ?? '');
  }
  await call('push_seen', { ids: shown.map(message => message.id) }).catch(() => null);
  return shown.length;
}
