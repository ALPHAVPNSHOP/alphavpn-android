import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { AppState, Modal, Pressable, Text, View } from 'react-native';
import { call, onEvent } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { Bar, PrimaryButton } from '../ui/kit';
import {
  AppConfig,
  CONFIG_URL,
  UpdateTarget,
  VERSION_URL,
  VersionManifest,
  fetchJson,
  formatSize,
  pickTarget,
  updateState,
} from './update';

type AppVersion = { code?: number; name?: string; abi?: string };
type InstallResult = { ok?: boolean; message?: string } | null;

type UpdateContextValue = {
  maintenance: boolean;
  maintenanceMessage: string;
  available: boolean;
  required: boolean;
  label: string;
  notes: string;
  size: number;
  progress: number | null;
  busy: boolean;
  message: string | null;
  check: () => Promise<void>;
  checkNow: () => Promise<{ available: boolean; label: string; error?: string }>;
  install: () => Promise<void>;
  open: () => void;
  dismiss: () => void;
};

const UpdateContext = createContext<UpdateContextValue | null>(null);

export function useUpdate(): UpdateContextValue {
  const value = useContext(UpdateContext);
  if (!value) {
    throw new Error('useUpdate вне UpdateProvider');
  }
  return value;
}

export function UpdateProvider({ children }: { children: React.ReactNode }): React.JSX.Element {
  const { theme } = useTheme();
  const [manifest, setManifest] = useState<VersionManifest | null>(null);
  const [config, setConfig] = useState<AppConfig | null>(null);
  const [version, setVersion] = useState<AppVersion>({});
  const [progress, setProgress] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [visible, setVisible] = useState(false);
  const installed = useRef<InstallResult>(null);
  // «Позже» уважаем до конца сеанса: иначе окно возвращается на каждый выход из приложения.
  const dismissed = useRef(false);

  const target: UpdateTarget | null = useMemo(
    () => (manifest ? pickTarget(manifest, version.abi ?? '') : null),
    [manifest, version.abi],
  );

  const state = useMemo(
    () => updateState(version.code ?? 0, manifest, config),
    [config, manifest, version.code],
  );

  const load = useCallback(
    async (auto = true): Promise<{ available: boolean; label: string }> => {
    const [nextManifest, nextConfig, nextVersion] = await Promise.all([
      fetchJson<VersionManifest>(VERSION_URL),
      fetchJson<AppConfig>(CONFIG_URL),
      call<AppVersion>('app_version').catch(() => ({} as AppVersion)),
    ]);
    setManifest(nextManifest);
    setConfig(nextConfig);
    setVersion(nextVersion ?? {});

    try {
      installed.current = await call<InstallResult>('update_last_result');
    } catch {
      installed.current = null;
    }
    if (installed.current && installed.current.ok === false) {
      setMessage(installed.current.message || 'Прошлое обновление не установилось');
    }

    const fresh = updateState(nextVersion?.code ?? 0, nextManifest, nextConfig);
    if (fresh.available) {
      if (auto && !dismissed.current) {
        setVisible(true);
      }
      if (nextManifest) {
        const file = pickTarget(nextManifest, nextVersion?.abi ?? '');
        if (file) {
          // APK тянется заранее: к моменту нажатия «Обновить» он уже на диске.
          call('update_prefetch', { url: file.url, sha256: file.sha256 }).catch(() => undefined);
        }
      }
    }
      return { available: fresh.available, label: nextManifest?.version ?? '' };
    },
    [],
  );

  const check = useCallback(
    async () => {
      await load().catch(() => undefined);
    },
    [load],
  );

  /** Ручная проверка из настроек: без модалки, но с результатом для человека. */
  const checkNow = useCallback(async () => {
    try {
      // Ручная проверка показывает модалку только после подтверждения в диалоге настроек.
      return await load(false);
    } catch (e) {
      return { available: false, label: '', error: e instanceof Error ? e.message : String(e) };
    }
  }, [load]);

  useEffect(() => {
    check();
    const sub = AppState.addEventListener('change', status => {
      if (status === 'active') {
        check();
      }
    });
    const off = onEvent(event => {
      if (event.updateEvent === 'progress') {
        const done = Number(event.done ?? 0);
        const total = Number(event.total ?? 0);
        setProgress(total > 0 ? Math.min(1, done / total) : null);
      }
      if (event.updateEvent === 'error') {
        setProgress(null);
        setMessage(String(event.message ?? 'Не удалось скачать обновление'));
      }
    });
    return () => {
      sub.remove();
      off();
    };
  }, [check]);

  const install = useCallback(async () => {
    if (!target) {
      return;
    }
    setBusy(true);
    setMessage(null);
    try {
      const gate = await call<{ canInstall?: boolean }>('update_state').catch(() => null);
      if (gate && gate.canInstall === false) {
        await call('update_request_permission');
        setMessage('Разрешите установку приложений для AlphaVPN и нажмите «Обновить» ещё раз');
        return;
      }
      await call('update_install', { url: target.url, sha256: target.sha256 });
      setMessage('Загрузка пошла. Установщик откроется сам, когда файл будет готов.');
    } catch (e) {
      setMessage(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }, [target]);

  const value: UpdateContextValue = {
    maintenance: config?.maintenance === true,
    maintenanceMessage: config?.maintenanceMessage ?? '',
    available: state.available,
    required: state.required,
    label: manifest?.version ?? '',
    notes: manifest?.notes ?? '',
    size: target?.size ?? 0,
    progress,
    busy,
    message,
    check,
    checkNow,
    install,
    open: () => {
      dismissed.current = false;
      setVisible(true);
    },
    dismiss: () => {
      if (!state.required) {
        dismissed.current = true;
        setVisible(false);
      }
    },
  };

  return (
    <UpdateContext.Provider value={value}>
      {children}
      <Modal visible={visible} transparent animationType="fade" onRequestClose={value.dismiss}>
        <View
          style={{
            flex: 1,
            backgroundColor: 'rgba(0,0,0,0.55)',
            justifyContent: 'center',
            paddingHorizontal: 20,
          }}>
          <View
            style={{
              backgroundColor: theme.card,
              borderRadius: RADIUS.card,
              borderWidth: 1,
              borderColor: theme.line,
              padding: 20,
            }}>
            <Text
              style={{
                color: theme.muted,
                fontSize: 11,
                fontWeight: '700',
                letterSpacing: 0.9,
                textTransform: 'uppercase',
              }}>
              {state.required ? 'Обязательное обновление' : 'Доступно обновление'}
            </Text>
            <Text
              style={{
                color: theme.text,
                fontFamily: DISPLAY_FONT,
                fontSize: 24,
                fontWeight: '700',
                letterSpacing: 0.5,
                textTransform: 'uppercase',
                marginTop: 8,
              }}>
              AlphaVPN {value.label}
            </Text>
            {value.notes ? (
              <Text style={{ color: theme.muted, fontSize: 13, lineHeight: 19, marginTop: 10 }}>
                {value.notes}
              </Text>
            ) : null}
            {value.size > 0 ? (
              <Text style={{ color: theme.dim, fontSize: 12, marginTop: 8 }}>
                {formatSize(value.size)}
              </Text>
            ) : null}

            {progress !== null ? (
              <View style={{ marginTop: 14 }}>
                <Bar value={progress} />
              </View>
            ) : null}

            {message ? (
              <Text style={{ color: theme.muted, fontSize: 12.5, lineHeight: 18, marginTop: 12 }}>
                {message}
              </Text>
            ) : null}

            <PrimaryButton
              label={busy ? 'Готовим файл' : 'Обновить'}
              onPress={busy ? undefined : install}
              style={{ marginTop: 16 }}
            />
            {state.required ? null : (
              <Pressable onPress={value.dismiss} style={{ marginTop: 12, alignItems: 'center' }}>
                <Text
                  style={{
                    color: theme.muted,
                    fontSize: 12,
                    fontWeight: '600',
                    letterSpacing: 0.6,
                    textTransform: 'uppercase',
                  }}>
                  Позже
                </Text>
              </Pressable>
            )}
          </View>
        </View>
      </Modal>
    </UpdateContext.Provider>
  );
}
