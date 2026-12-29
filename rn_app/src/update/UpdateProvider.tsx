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
import { reportInstallReport, reportStage } from '../app/installs';
import { call, onEvent } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { Bar, PrimaryButton } from '../ui/kit';
import {
  AppConfig,
  chooseManifest,
  CONFIG_URL,
  SNOOZE_CODE_KEY,
  SNOOZE_MS,
  SNOOZE_UNTIL_KEY,
  snoozeHolds,
  storedNumber,
  UpdateTarget,
  VERSION_URL,
  VersionManifest,
  fetchJson,
  formatSize,
  InstallStage,
  pickTarget,
  progressText,
  stageLabel,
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
  /** Сборка отозвана сервером: причину показываем человеку. */
  revoked: string;
  check: () => Promise<void>;
  checkNow: () => Promise<{ available: boolean; label: string; error?: string; revoked?: string }>;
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
  const [stage, setStage] = useState<InstallStage | null>(null);
  // Один и тот же этап не пересылаем повторно: окно установки переоткрывается.
  const reported = useRef<string>('');
  const [bytes, setBytes] = useState<{ done: number; total: number } | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [visible, setVisible] = useState(false);
  const installed = useRef<InstallResult>(null);
  // «Позже» живёт в настройках сутки: иначе окно возвращается на каждый запуск.
  const dismissed = useRef(false);
  const [revoked, setRevoked] = useState('');
  // Один и тот же отзыв не пишем в журнал повторно на каждом выходе из фона.
  const revokedLogged = useRef('');

  /** Отложено ли это обновление: настройки читаем у ядра, они живут между запусками. */
  const snoozed = useCallback(async (targetCode: number, required: boolean): Promise<boolean> => {
    if (required || targetCode <= 0) {
      return false;
    }
    try {
      const [code, until] = await Promise.all([
        call<string | null>('prefs_get', { key: SNOOZE_CODE_KEY }).catch(() => null),
        call<string | null>('prefs_get', { key: SNOOZE_UNTIL_KEY }).catch(() => null),
      ]);
      return snoozeHolds(storedNumber(code), targetCode, storedNumber(until), required);
    } catch {
      return false;
    }
  }, []);

  const target: UpdateTarget | null = useMemo(
    () => (manifest ? pickTarget(manifest, version.abi ?? '') : null),
    [manifest, version.abi],
  );

  const state = useMemo(
    () => updateState(version.code ?? 0, manifest, config),
    [config, manifest, version.code],
  );

  const load = useCallback(
    async (auto = true): Promise<{ available: boolean; label: string; revoked: string }> => {
    const [nextManifest, nextConfig, nextVersion] = await Promise.all([
      fetchJson<VersionManifest>(VERSION_URL),
      fetchJson<AppConfig>(CONFIG_URL),
      call<AppVersion>('app_version').catch(() => ({} as AppVersion)),
    ]);
    // Отчёт об установке: сервер видит, у кого приложение есть и с какой версией.
    // Ответ может содержать адресную доставку — она приоритетнее общего манифеста.
    const report = await reportInstallReport().catch(() => null);
    const effective = chooseManifest(nextManifest, report?.update ?? null, nextVersion?.code ?? 0);
    // Сервер может отозвать сборку: тогда обновления нет, но человеку нужна причина.
    const revocation = report?.revoked ? report.reason : '';
    setRevoked(revocation);
    if (revocation && revokedLogged.current !== revocation) {
      revokedLogged.current = revocation;
      call('log_event', { text: `Сборка отозвана сервером: ${revocation || 'без причины'}` }).catch(
        () => undefined,
      );
    }
    setManifest(effective);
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

    const fresh = updateState(nextVersion?.code ?? 0, effective, nextConfig);
    if (fresh.available) {
      const held = await snoozed(effective?.versionCode ?? 0, fresh.required);
      if (auto && !dismissed.current && !held) {
        setVisible(true);
      }
      if (effective) {
        const file = pickTarget(effective, nextVersion?.abi ?? '');
        if (file) {
          // APK тянется заранее: к моменту нажатия «Обновить» он уже на диске.
          call('update_prefetch', { url: file.url, sha256: file.sha256 }).catch(() => undefined);
        }
      }
    }
      const paused = nextConfig?.updatesPaused === true || effective?.paused === true;
      return {
        available: fresh.available,
        label: paused ? 'обновления приостановлены' : effective?.version ?? '',
        revoked: revocation,
      };
    },
    [snoozed],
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
      return {
        available: false,
        label: '',
        revoked: '',
        error: e instanceof Error ? e.message : String(e),
      };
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
        setBytes({ done, total });
      }
      if (event.updateEvent === 'stage') {
        const next = String(event.stage ?? '') as InstallStage;
        setStage(next);
        if (next === 'awaiting_user' || next === 'installed') {
          reported.current = next;
          reportStage(next).catch(() => undefined);
        }
      }
      if (event.updateEvent === 'result') {
        const ok = event.ok === true;
        const text = String(event.message ?? (ok ? 'Обновление установлено' : 'Установка не удалась'));
        setStage(ok ? 'installed' : 'failed');
        setProgress(null);
        setMessage(text);
        reported.current = ok ? 'installed' : 'failed';
        reportStage(ok ? 'installed' : 'failed', ok ? '' : text).catch(() => undefined);
      }
      if (event.updateEvent === 'error') {
        const text = String(event.message ?? 'Не удалось скачать обновление');
        setStage('failed');
        setProgress(null);
        setMessage(text);
        reported.current = 'failed';
        reportStage('failed', text).catch(() => undefined);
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
    setStage('downloading');
    setBytes(null);
    try {
      const gate = await call<{ canInstall?: boolean }>('update_state').catch(() => null);
      if (gate && gate.canInstall === false) {
        await call('update_request_permission');
        setMessage('Разрешите установку приложений для AlphaVPN и нажмите «Обновить» ещё раз');
        return;
      }
      await call('update_install', { url: target.url, sha256: target.sha256 });
      setMessage('Файл скачивается. Окно установки откроется само, когда он будет готов.');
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
    revoked,
    check,
    checkNow,
    install,
    open: () => {
      dismissed.current = false;
      setVisible(true);
    },
    dismiss: () => {
      if (state.required) {
        return;
      }
      dismissed.current = true;
      setVisible(false);
      // Отказ помним сутки и только для этой версии: новую сборку покажем сразу.
      const code = manifest?.versionCode ?? 0;
      if (code > 0) {
        call('prefs_set', { key: SNOOZE_CODE_KEY, value: String(code) }).catch(() => undefined);
        call('prefs_set', {
          key: SNOOZE_UNTIL_KEY,
          value: String(Date.now() + SNOOZE_MS),
        }).catch(() => undefined);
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
            paddingHorizontal: 24,
          }}>
          <View
            style={{
              backgroundColor: theme.card,
              borderRadius: RADIUS.card,
              borderWidth: 1,
              borderColor: theme.line,
              padding: 24,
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
                fontSize: 26,
                fontWeight: '700',
                letterSpacing: 0.5,
                textTransform: 'uppercase',
                marginTop: 8,
              }}>
              AlphaVPN {value.label}
            </Text>
            {value.notes ? (
              <Text style={{ color: theme.muted, fontSize: 13, lineHeight: 20, marginTop: 12 }}>
                {value.notes}
              </Text>
            ) : null}
            {value.size > 0 ? (
              <Text style={{ color: theme.dim, fontSize: 13, marginTop: 8 }}>
                {formatSize(value.size)}
              </Text>
            ) : null}

            {progress !== null ? (
              <View style={{ marginTop: 16 }}>
                <Bar value={progress} />
                {bytes ? (
                  <Text style={{ color: theme.dim, fontSize: 12, marginTop: 6 }}>
                    {progressText(bytes.done, bytes.total)}
                  </Text>
                ) : null}
              </View>
            ) : null}

            {stageLabel(stage) ? (
              <Text
                style={{
                  color: stage === 'failed' ? theme.red : theme.muted,
                  fontSize: 12,
                  fontWeight: '700',
                  letterSpacing: 0.6,
                  textTransform: 'uppercase',
                  marginTop: 12,
                }}>
                {stageLabel(stage)}
              </Text>
            ) : null}

            {message ? (
              <Text style={{ color: theme.muted, fontSize: 13, lineHeight: 18, marginTop: 8 }}>
                {message}
              </Text>
            ) : null}

            {stage === 'awaiting_user' ? (
              <>
                <Text style={{ color: theme.muted, fontSize: 13, lineHeight: 18, marginTop: 8 }}>
                  Окно установки должно открыться поверх приложения. Если его нет — нажмите кнопку
                  ниже, файл уже скачан.
                </Text>
                <PrimaryButton
                  label="Открыть установщик"
                  onPress={() => call('update_open_installer', { sha256: target?.sha256 ?? '' })}
                  style={{ marginTop: 16 }}
                />
              </>
            ) : stage === 'installed' ? null : (
              <PrimaryButton
                label={
                  busy
                    ? 'Готовим файл'
                    : stage === 'failed'
                      ? 'Попробовать снова'
                      : 'Обновить'
                }
                onPress={busy ? undefined : install}
                style={{ marginTop: 16 }}
              />
            )}

            {stage === 'downloading' || stage === 'verifying' || stage === 'preparing' ? (
              <Pressable
                onPress={() => {
                  call('update_cancel').catch(() => undefined);
                  setStage('failed');
                  setMessage('Загрузка отменена');
                }}
                style={{ marginTop: 12, alignItems: 'center' }}>
                <Text
                  style={{
                    color: theme.muted,
                    fontSize: 13,
                    fontWeight: '600',
                    letterSpacing: 0.6,
                    textTransform: 'uppercase',
                  }}>
                  Отменить
                </Text>
              </Pressable>
            ) : null}

            {stage === 'failed' && target ? (
              <Pressable
                onPress={() => call('open_url', { url: target.url }).catch(() => undefined)}
                style={{ marginTop: 12, alignItems: 'center' }}>
                <Text
                  style={{
                    color: theme.muted,
                    fontSize: 13,
                    fontWeight: '600',
                    letterSpacing: 0.6,
                    textTransform: 'uppercase',
                  }}>
                  Скачать с сайта
                </Text>
              </Pressable>
            ) : null}

            {state.required ? null : (
              <Pressable onPress={value.dismiss} style={{ marginTop: 12, alignItems: 'center' }}>
                <Text
                  style={{
                    color: theme.muted,
                    fontSize: 13,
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
