import { useCallback, useEffect, useState } from 'react';
import { call } from '../native';

export type ServerLink = {
  name: string;
  link: string;
};

export type Account = {
  servers: ServerLink[];
  traffic: string;
  usage: string;
  access: string;
  expiry: string;
  daysText: string;
  devicesText: string;
  email: string;
  guest: boolean;
};

type State = {
  account: Account;
  authenticated: boolean;
  loading: boolean;
  error: string | null;
  /** Номер загрузки: экраны перезапрашивают данные после повторного входа. */
  version: number;
};

const EMPTY: Account = {
  servers: [],
  traffic: '',
  usage: '',
  access: '',
  expiry: '',
  daysText: '',
  devicesText: '',
  email: '',
  guest: false,
};

// Подписка общая для всех экранов: после оплаты, входа или выхода её видят
// и главная, и настройки, а не только тот экран, где действие произошло.
let state: State = { account: EMPTY, authenticated: false, loading: true, error: null, version: 0 };
const listeners = new Set<(next: State) => void>();
let inflight: Promise<Account> | null = null;
let started = false;

function emit(patch: Partial<State>) {
  state = { ...state, ...patch };
  listeners.forEach(listener => listener(state));
}

function normalize(data: Partial<Account> | null | undefined): Account {
  return { ...EMPTY, ...(data ?? {}), servers: data?.servers ?? [] };
}

async function fetchAccount(): Promise<Account> {
  // bootstrap включает гостевой режим, refresh тянет подписку и список узлов.
  await call('bootstrap').catch(() => undefined);
  return normalize(await call<Partial<Account>>('refresh'));
}

/** Признак входа читаем отдельно: подписка может не загрузиться, а вход известен. */
async function fetchAuthenticated(): Promise<boolean> {
  const identity = await call<{ authenticated?: boolean }>('account_identity').catch(() => null);
  return identity?.authenticated === true;
}

function load(force: boolean): Promise<Account> {
  if (force || !inflight) {
    inflight = fetchAccount().catch(e => {
      inflight = null;
      throw e;
    });
  }
  return inflight;
}

/** Сброс кеша: нужен тестам и повторной инициализации после смены аккаунта. */
export function resetAccountCache(): void {
  state = { account: EMPTY, authenticated: false, loading: true, error: null, version: 0 };
  inflight = null;
  started = false;
  listeners.forEach(listener => listener(state));
}

/** Подписка, узлы и признак входа. Данные живут в одном месте на всё приложение. */
export function useAccount(): State & { reload: (force?: boolean) => Promise<void> } {
  const [snapshot, setSnapshot] = useState<State>(state);

  const reload = useCallback(async (force = false) => {
    // version растёт при каждой загрузке: вход не меняет authenticated (true → true),
    // поэтому без счётчика экраны не узнавали о новой сессии.
    emit({ loading: true, version: state.version + 1 });
    const identity = fetchAuthenticated();
    try {
      emit({
        account: await load(force),
        authenticated: await identity,
        loading: false,
        error: null,
      });
    } catch (e) {
      emit({
        loading: false,
        error: e instanceof Error ? e.message : String(e),
        authenticated: await identity.catch(() => false),
      });
    }
  }, []);

  useEffect(() => {
    listeners.add(setSnapshot);
    setSnapshot(state);
    if (!started) {
      started = true;
      reload();
    }
    return () => {
      listeners.delete(setSnapshot);
    };
  }, [reload]);

  return { ...snapshot, reload };
}
