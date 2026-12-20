import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState, type AppStateStatus } from 'react-native';
import { call, onEvent } from '../native';
import { track } from '../analytics/track';

export type VpnStatus = 'off' | 'connecting' | 'on' | 'disconnecting' | 'reconnecting';

export type SessionTraffic = {
  rx: number;
  tx: number;
  rxRate: number;
  txRate: number;
  since: number;
  running: boolean;
};

const POLL_MS = 2000;
const RECONNECT_DELAYS = [1500, 3000, 6000, 12000, 20000];

const ERROR_RULES: [RegExp, string][] = [
  [/permission|разрешени/i, 'Разрешите подключение VPN в системном окне'],
  [/подписк|expired|402|403|trial/i, 'Подписка закончилась. Продлите её в разделе «Тарифы»'],
  [/нет сохранённого|не выбран/i, 'Сервер не выбран. Откройте вкладку «Серверы»'],
  [/timeout|timed out|таймаут|не отвеча/i, 'Сервер не отвечает. Выберите другой узел'],
  [/unreachable|EHOSTUNREACH|ENETUNREACH|network|нет сети|нет интернет/i,
    'Нет интернета. Проверьте соединение и попробуйте снова'],
  [/auth|unauthorized|401|token|токен|сессия/i, 'Сессия истекла. Войдите в аккаунт снова'],
  [/server|узел|link|config/i, 'Сервер недоступен. Выберите другой узел'],
];

/** Превращает текст исключения в понятную фразу с подсказкой. */
export function describeError(raw: string): string {
  for (const [pattern, message] of ERROR_RULES) {
    if (pattern.test(raw)) {
      return message;
    }
  }
  return 'Не удалось подключиться. Попробуйте ещё раз или выберите другой узел';
}

export function useVpn(): {
  status: VpnStatus;
  busy: boolean;
  error: string | null;
  traffic: SessionTraffic | null;
  reconnectAttempt: number;
  toggle: () => Promise<void>;
  retry: () => Promise<void>;
} {
  const [status, setStatus] = useState<VpnStatus>('off');
  const [traffic, setTraffic] = useState<SessionTraffic | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [reconnectAttempt, setReconnectAttempt] = useState(0);

  const connected = useRef(false);
  const wanted = useRef(false);
  // Ядро гасит туннель не мгновенно: опрос ещё несколько секунд видит connected=true.
  // Без этого флага такой ответ принимался за «туннель поднялся» и запускал восстановление.
  const manualOff = useRef(false);
  const attempts = useRef(0);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  // Пока идёт переподключение, опрос статуса не должен запускать ещё одно:
  // иначе пауза между disconnect и connect выглядит как обрыв и цикл не кончается.
  const reconnectGuard = useRef(false);
  // connect() возвращается раньше, чем сервис выставит running: без запаса времени
  // опрос статуса принимал это за обрыв и гасил только что поднятый туннель.
  const graceUntil = useRef(0);
  const connectedAt = useRef(0);
  const schedule = useRef<() => void>(() => undefined);

  const clearTimer = useCallback(() => {
    if (timer.current) {
      clearTimeout(timer.current);
      timer.current = null;
    }
  }, []);

  const giveUp = useCallback((message: string) => {
    clearTimer();
    // Пользователь мог уйти из приложения: без уведомления он узнает об обрыве слишком поздно.
    call('notify_tunnel_drop').catch(() => undefined);
    wanted.current = false;
    attempts.current = 0;
    setReconnectAttempt(0);
    setStatus('off');
    setError(message);
  }, [clearTimer]);

  // Переподключение с нарастающей паузой: 1,5 → 3 → 6 → 12 → 20 секунд.
  const attemptReconnect = useCallback(() => {
    if (!wanted.current || timer.current || reconnectGuard.current) {
      return;
    }
    if (attempts.current >= RECONNECT_DELAYS.length) {
      giveUp('Не удалось восстановить соединение. Проверьте интернет или выберите другой узел');
      return;
    }
    const delay = RECONNECT_DELAYS[attempts.current];
    attempts.current += 1;
    setReconnectAttempt(attempts.current);
    setStatus('reconnecting');
    timer.current = setTimeout(async () => {
      timer.current = null;
      reconnectGuard.current = true;
      graceUntil.current = Date.now() + 20000;
      call('log_event', { text: `Переподключение, попытка ${attempts.current}` }).catch(() => undefined);
      let restored = false;
      try {
        await call('vpn_reconnect').catch(() => undefined);
        // Ядру нужно время: disconnect, пауза, старт Xray. Спрашиваем статус,
        // пока туннель не поднимется, и только потом решаем, что попытка провалилась.
        for (let i = 0; i < 8 && wanted.current; i += 1) {
          await new Promise<void>(resolve => { setTimeout(resolve, 600); });
          const state = await call<{ connected?: boolean }>('vpn_status').catch(() => null);
          if (state?.connected) {
            restored = true;
            connected.current = true;
            break;
          }
        }
      } finally {
        reconnectGuard.current = false;
      }
      if (!restored && wanted.current && !connected.current) {
        attemptReconnect();
      }
    }, delay);
  }, [giveUp]);

  schedule.current = attemptReconnect;

  const read = useCallback(async () => {
    try {
      const state = await call<{ connected?: boolean; connecting?: boolean }>('vpn_status');
      if (state.connected) {
        connected.current = true;
        if (!connectedAt.current) {
          connectedAt.current = Date.now();
        }
        if (manualOff.current) {
          // Пользователь выключил сам: дожидаемся, пока ядро закроет туннель.
          setTraffic(await call<SessionTraffic>('session_traffic'));
          return;
        }
        wanted.current = true;
        // Счётчик попыток обнуляем только после устойчивого соединения, иначе
        // мигающий туннель каждый раз начинает переподключения заново.
        if (Date.now() - connectedAt.current > 15000) {
          attempts.current = 0;
          setReconnectAttempt(0);
        }
        setStatus('on');
        setError(null);
      } else if (manualOff.current) {
        // Туннель закрыт — отключение завершено, дальше обычная логика.
        manualOff.current = false;
        connected.current = false;
        attempts.current = 0;
        setReconnectAttempt(0);
        setStatus('off');
      } else if (state.connecting || Date.now() < graceUntil.current) {
        setStatus(attempts.current > 0 ? 'reconnecting' : 'connecting');
      } else if (wanted.current && !reconnectGuard.current && Date.now() > graceUntil.current) {
        // Обрыв, о котором не пришло событие: поднимаем туннель сами.
        connectedAt.current = 0;
        connected.current = false;
        setStatus('reconnecting');
        schedule.current();
      } else {
        connectedAt.current = 0;
        connected.current = false;
        setStatus('off');
      }
      setTraffic(await call<SessionTraffic>('session_traffic'));
    } catch {
      // ядро может быть ещё не поднято: ждём следующего опроса
    }
  }, []);

  // Стартуем как активные: в некоторых сборках currentState приходит 'unknown',
  // и тогда первый опрос статуса не выполнялся бы вовсе.
  const [active, setActive] = useState<AppStateStatus>('active');

  useEffect(() => {
    const subscription = AppState.addEventListener('change', next => setActive(next));
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    if (active !== 'active') {
      return;
    }
    read();
    const poll = setInterval(read, POLL_MS);
    return () => clearInterval(poll);
  }, [active, read]);

  useEffect(() => {
    const off = onEvent(event => {
      if (typeof event.connected === 'boolean') {
        if (event.connected) {
          if (manualOff.current) {
            return;
          }
          const wasConnected = connected.current;
          connected.current = true;
          wanted.current = true;
          attempts.current = 0;
          setReconnectAttempt(0);
          clearTimer();
          setStatus('on');
          setError(null);
          if (!wasConnected) {
            track('connect_ok');
          }
        } else if (wanted.current && !event.connecting && Date.now() > graceUntil.current) {
          connected.current = false;
          setStatus('reconnecting');
          schedule.current();
        } else {
          connected.current = false;
          setStatus(event.connecting ? 'connecting' : 'off');
        }
      }
      if (event.error) {
        setError(describeError(String(event.error)));
      }
    });
    return () => {
      off();
      clearTimer();
    };
  }, [clearTimer]);

  const connect = useCallback(async (): Promise<void> => {
    // Сначала последний узел. На чистой установке его нет: берём первый из подписки,
    // иначе кнопка «Подключить» отвечала «Нет сохранённого сервера».
    const saved = await call<string | null>('last_link').catch(() => null);
    if (saved) {
      const result = await call<string>('connect', { link: saved });
      if (result === 'permission_required') {
        setError('Разрешите подключение VPN в системном окне');
      }
      return;
    }
    const cached = await call<{ servers?: { link: string }[] }>('refresh').catch(() => null);
    const first = cached?.servers?.[0]?.link;
    if (!first) {
      throw new Error('Нет доступных серверов: выберите узел во вкладке «Серверы»');
    }
    const result = await call<string>('connect', { link: first });
    if (result === 'permission_required') {
      setError('Разрешите подключение VPN в системном окне');
    }
  }, []);

  const toggle = useCallback(async () => {
    if (busy) {
      return;
    }
    if (status === 'connecting' || status === 'reconnecting' || status === 'disconnecting') {
      return;
    }
    setBusy(true);
    setError(null);
    try {
      if (status === 'on') {
        wanted.current = false;
        manualOff.current = true;
        attempts.current = 0;
        clearTimer();
        setStatus('disconnecting');
        await call('disconnect');
        setStatus('off');
        return;
      }
      wanted.current = true;
      manualOff.current = false;
      attempts.current = 0;
      graceUntil.current = Date.now() + 20000;
      setStatus('connecting');
      await connect();
    } catch (e) {
      wanted.current = false;
      setStatus('off');
      setError(describeError(e instanceof Error ? e.message : String(e)));
    } finally {
      setBusy(false);
      read();
    }
  }, [busy, clearTimer, connect, read, status]);

  const retry = useCallback(async () => {
    setError(null);
    attempts.current = 0;
    setReconnectAttempt(0);
    wanted.current = true;
    manualOff.current = false;
    graceUntil.current = Date.now() + 20000;
    setStatus('reconnecting');
    try {
      await call('vpn_reconnect');
    } catch (e) {
      giveUp(describeError(e instanceof Error ? e.message : String(e)));
    } finally {
      read();
    }
  }, [giveUp, read]);

  return { status, busy, error, traffic, reconnectAttempt, toggle, retry };
}

export function formatGigabytes(bytes: number): string {
  const gb = bytes / 1024 ** 3;
  return `${gb.toFixed(gb < 10 ? 2 : 1).replace('.', ',')} ГБ`;
}

export function formatDuration(seconds: number): string {
  const total = Math.max(0, Math.round(seconds));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  const pad = (v: number) => String(v).padStart(2, '0');
  return h > 0 ? `${pad(h)}:${pad(m)}:${pad(s)}` : `${pad(m)}:${pad(s)}`;
}
