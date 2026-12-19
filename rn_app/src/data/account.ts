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

let inflight: Promise<Account> | null = null;

function normalize(data: Partial<Account> | null | undefined): Account {
  return { ...EMPTY, ...(data ?? {}), servers: data?.servers ?? [] };
}

async function fetchAccount(): Promise<Account> {
  // bootstrap включает гостевой режим, refresh тянет подписку и список узлов.
  await call('bootstrap').catch(() => undefined);
  return normalize(await call<Partial<Account>>('refresh'));
}

function load(force: boolean): Promise<Account> {
  if (force || !inflight) {
    inflight = fetchAccount()
      .catch(e => {
        inflight = null;
        throw e;
      });
  }
  return inflight;
}

/** Подписка и список узлов: их отдаёт bootstrap, отдельного метода нет. */
export function useAccount(): {
  account: Account;
  loading: boolean;
  error: string | null;
  reload: (force?: boolean) => Promise<void>;
} {
  const [account, setAccount] = useState<Account>(EMPTY);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const reload = useCallback(async (force = false) => {
    setLoading(true);
    try {
      setAccount(await load(force));
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    reload();
  }, [reload]);

  return { account, loading, error, reload };
}
