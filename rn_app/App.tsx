import React, { useCallback, useEffect, useMemo, useState } from 'react';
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
import { Palette, withAlpha } from './src/theme/palettes';
import { usePalette } from './src/theme/usePalette';

type Status = 'off' | 'connecting' | 'on';

/**
 * Проверочный экран переезда: статус, переключатель и выбор палитры.
 * Его заменит главный экран нового интерфейса.
 */
export default function App(): React.JSX.Element {
  const { palette, palettes, select } = usePalette();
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
    call('ads_init').catch(() => undefined);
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

  const styles = useMemo(() => makeStyles(palette), [palette]);
  const label = status === 'on' ? 'Подключено' : status === 'connecting' ? 'Подключение…' : 'Отключено';

  return (
    <SafeAreaView style={styles.root}>
      <StatusBar barStyle="light-content" />
      <View style={styles.card}>
        <Text style={styles.title}>AlphaVPN</Text>
        <Text style={[styles.status, status === 'on' && styles.statusOn]}>{label}</Text>
        {error ? <Text style={styles.error}>{error}</Text> : null}

        <Pressable style={[styles.button, status === 'on' && styles.buttonOff]} onPress={toggle} disabled={busy || status === 'connecting'}>
          {busy ? <ActivityIndicator color="#fff" /> : <Text style={styles.buttonText}>{status === 'on' ? 'Отключить' : 'Подключить'}</Text>}
        </Pressable>

        <Text style={styles.hint}>{palette.name}</Text>
        <View style={styles.swatches}>
          {palettes.map(p => (
            <Pressable
              key={p.id}
              onPress={() => select(p.id)}
              style={[
                styles.swatch,
                { backgroundColor: p.accent },
                p.id === palette.id && styles.swatchOn,
              ]}
            />
          ))}
        </View>
      </View>
    </SafeAreaView>
  );
}

const makeStyles = (palette: Palette) =>
  StyleSheet.create({
    root: { flex: 1, backgroundColor: palette.bg, justifyContent: 'center', padding: 24 },
    card: { alignItems: 'center', gap: 16 },
    title: { color: palette.text, fontSize: 28, fontWeight: '700', letterSpacing: 3 },
    status: { color: palette.muted, fontSize: 17 },
    statusOn: { color: palette.ok },
    error: { color: palette.bad, fontSize: 14, textAlign: 'center' },
    button: {
      marginTop: 8,
      minWidth: 220,
      paddingVertical: 16,
      borderRadius: 16,
      alignItems: 'center',
      backgroundColor: palette.accent,
      shadowColor: palette.accent,
      shadowOpacity: 0.5,
      shadowRadius: 18,
      elevation: 6,
    },
    buttonOff: { backgroundColor: withAlpha(palette.dim, 0.6) },
    buttonText: { color: palette.bg, fontSize: 17, fontWeight: '700' },
    hint: { color: palette.dim, fontSize: 12, marginTop: 12, letterSpacing: 2 },
    swatches: { flexDirection: 'row', gap: 10, marginTop: 4 },
    swatch: { width: 30, height: 30, borderRadius: 10, opacity: 0.55 },
    swatchOn: { opacity: 1, borderWidth: 2, borderColor: palette.text },
  });
