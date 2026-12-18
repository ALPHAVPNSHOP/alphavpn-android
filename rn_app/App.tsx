import React, { useCallback, useEffect, useState } from 'react';
import {
  ActivityIndicator,
  Pressable,
  SafeAreaView,
  StatusBar,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { call, onEvent } from './src/native';

type Status = 'off' | 'connecting' | 'on';

/**
 * Проверочный экран переезда: показывает, что мост в нативное ядро живой.
 * Его заменит новый интерфейс — здесь только статус и переключатель.
 */
export default function App(): React.JSX.Element {
  const [status, setStatus] = useState<Status>('off');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const readStatus = useCallback(async () => {
    try {
      const s = await call<{ connected?: boolean; connecting?: boolean }>('vpn_status');
      setStatus(s.connected ? 'on' : s.connecting ? 'connecting' : 'off');
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, []);

  useEffect(() => {
    call('request_notification_permission').catch(() => undefined);
    readStatus();
    const timer = setInterval(readStatus, 2000);
    const off = onEvent(event => {
      if (event.error) {
        setError(String(event.error));
      }
      if (typeof event.connected === 'boolean') {
        setStatus(event.connected ? 'on' : event.connecting ? 'connecting' : 'off');
      }
    });
    return () => {
      clearInterval(timer);
      off();
    };
  }, [readStatus]);

  const toggle = async () => {
    setBusy(true);
    setError(null);
    try {
      if (status === 'off') {
        await call('vpn_reconnect');
      } else {
        await call('disconnect');
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
      readStatus();
    }
  };

  const label = status === 'on' ? 'Подключено' : status === 'connecting' ? 'Подключение…' : 'Отключено';

  return (
    <SafeAreaView style={styles.root}>
      <StatusBar barStyle="light-content" />
      <View style={styles.card}>
        <Text style={styles.title}>AlphaVPN</Text>
        <Text style={[styles.status, status === 'on' && styles.statusOn]}>{label}</Text>
        {error ? <Text style={styles.error}>{error}</Text> : null}
        <Pressable
          style={[styles.button, status === 'on' && styles.buttonOff]}
          onPress={toggle}
          disabled={busy || status === 'connecting'}>
          {busy ? (
            <ActivityIndicator color="#fff" />
          ) : (
            <Text style={styles.buttonText}>{status === 'on' ? 'Отключить' : 'Подключить'}</Text>
          )}
        </Pressable>
        <Text style={styles.hint}>Проверка моста React Native ↔ нативное ядро</Text>
      </View>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#0b0d12', justifyContent: 'center', padding: 24 },
  card: { alignItems: 'center', gap: 16 },
  title: { color: '#fff', fontSize: 28, fontWeight: '700', letterSpacing: 1 },
  status: { color: '#8b93a7', fontSize: 17 },
  statusOn: { color: '#3ddc84' },
  error: { color: '#ff6b6b', fontSize: 14, textAlign: 'center' },
  button: {
    marginTop: 8,
    minWidth: 220,
    paddingVertical: 16,
    borderRadius: 16,
    alignItems: 'center',
    backgroundColor: '#2f6bff',
  },
  buttonOff: { backgroundColor: '#2a2f3a' },
  buttonText: { color: '#fff', fontSize: 17, fontWeight: '600' },
  hint: { color: '#4b5160', fontSize: 12, marginTop: 12 },
});
