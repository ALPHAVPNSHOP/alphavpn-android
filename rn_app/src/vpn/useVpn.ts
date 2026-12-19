import { useCallback, useEffect, useState } from 'react';
import { call, onEvent } from '../native';

export type VpnStatus = 'off' | 'connecting' | 'on';

export type SessionTraffic = {
  rx: number;
  tx: number;
  rxRate: number;
  txRate: number;
  since: number;
  running: boolean;
};

const POLL_MS = 2000;

export function useVpn(): {
  status: VpnStatus;
  busy: boolean;
  error: string | null;
  traffic: SessionTraffic | null;
  toggle: () => Promise<void>;
} {
  const [status, setStatus] = useState<VpnStatus>('off');
  const [traffic, setTraffic] = useState<SessionTraffic | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const read = useCallback(async () => {
    try {
      const state = await call<{ connected?: boolean; connecting?: boolean }>('vpn_status');
      setStatus(state.connected ? 'on' : state.connecting ? 'connecting' : 'off');
      setTraffic(await call<SessionTraffic>('session_traffic'));
    } catch {
      // ядро может быть ещё не поднято: ждём следующего опроса
    }
  }, []);

  useEffect(() => {
    read();
    const timer = setInterval(read, POLL_MS);
    const off = onEvent(event => {
      if (typeof event.connected === 'boolean') {
        setStatus(event.connected ? 'on' : event.connecting ? 'connecting' : 'off');
      }
      if (event.error) {
        setError(String(event.error));
      }
    });
    return () => {
      clearInterval(timer);
      off();
    };
  }, [read]);

  const toggle = useCallback(async () => {
    setBusy(true);
    setError(null);
    try {
      if (status === 'on') {
        await call('disconnect');
        setStatus('off');
      } else if (status === 'off') {
        setStatus('connecting');
        await call('vpn_reconnect');
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
      setStatus('off');
    } finally {
      setBusy(false);
      read();
    }
  }, [read, status]);

  return { status, busy, error, traffic, toggle };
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
