const EVENT_URL = 'https://alphavpnshop.ru/api/analytics/event';
const MAX_QUEUE = 50;
const RETRY_MS = 15000;
const FIRST_SEND_MS = 1200;

type PendingEvent = { kind: string; detail: string };

const queue: PendingEvent[] = [];
let timer: ReturnType<typeof setTimeout> | null = null;
let sending = false;

function schedule(delay: number): void {
  if (timer) {
    return;
  }
  timer = setTimeout(() => {
    timer = null;
    void flush();
  }, delay);
}

async function send(event: PendingEvent): Promise<boolean> {
  try {
    const response = await fetch(EVENT_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(event),
    });
    return response.ok;
  } catch {
    return false;
  }
}

async function flush(): Promise<void> {
  if (sending || queue.length === 0) {
    return;
  }
  sending = true;
  try {
    while (queue.length > 0) {
      const event = queue[0];
      // Событие уходит только после подтверждения: без сети оно остаётся в очереди.
      if (!(await send(event))) {
        schedule(RETRY_MS);
        return;
      }
      queue.shift();
    }
  } finally {
    sending = false;
  }
}

/**
 * Событие воронки для админки. Отправка фоновая и не влияет на сценарий:
 * без сети событие ждёт в очереди и уходит, когда связь появится.
 */
export function track(kind: string, detail = ''): void {
  // Отладочные сборки и тесты не должны попадать в воронку продукта.
  if (typeof __DEV__ !== 'undefined' && __DEV__) {
    return;
  }
  queue.push({ kind, detail });
  if (queue.length > MAX_QUEUE) {
    queue.shift();
  }
  schedule(FIRST_SEND_MS);
}

/** Сколько событий ждёт отправки. Нужен тестам и диагностике. */
export function pendingEvents(): number {
  return queue.length;
}
