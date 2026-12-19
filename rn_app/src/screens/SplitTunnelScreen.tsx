import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Text, TextInput, View } from 'react-native';
import { useNav } from '../nav';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { Hint, Notice } from '../ui/field';
import { Card, PrimaryButton, Row, Screen, SectionTitle, Title } from '../ui/kit';

type AppEntry = { package: string; label: string; system: boolean };

export function SplitTunnelScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const { pop } = useNav();

  const [apps, setApps] = useState<AppEntry[]>([]);
  const [selected, setSelected] = useState<string[]>([]);
  const [query, setQuery] = useState('');
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let alive = true;
    Promise.all([
      call<AppEntry[]>('split_apps').catch(() => [] as AppEntry[]),
      call<string[]>('split_selected').catch(() => [] as string[]),
    ])
      .then(([nextApps, nextSelected]) => {
        if (!alive) {
          return;
        }
        setApps(Array.isArray(nextApps) ? nextApps : []);
        setSelected(Array.isArray(nextSelected) ? nextSelected : []);
      })
      .finally(() => alive && setLoading(false));
    return () => {
      alive = false;
    };
  }, []);

  const toggle = useCallback((pkg: string) => {
    setSelected(current =>
      current.includes(pkg) ? current.filter(item => item !== pkg) : [...current, pkg],
    );
  }, []);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    const list = needle
      ? apps.filter(app => app.label.toLowerCase().includes(needle) || app.package.includes(needle))
      : apps;
    return list.slice(0, 200);
  }, [apps, query]);

  const save = useCallback(async () => {
    setBusy(true);
    setError(null);
    try {
      const saved = await call<string[]>('split_set', { packages: selected });
      setSelected(saved ?? selected);
      setNotice(
        (saved ?? []).length === 0
          ? 'Список пуст: через VPN идёт весь трафик'
          : `Сохранено: ${(saved ?? []).length} прил. ходят только через VPN. Переподключите VPN, чтобы применить`,
      );
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }, [selected]);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Через VPN</Title>
      </View>
      <Hint>
        Отмеченные приложения ходят в интернет только через туннель, остальные — напрямую.
        Ничего не отмечено — через VPN идёт весь трафик.
      </Hint>

      <Notice text={notice} tone="ok" />
      <Notice text={error} tone="error" />

      <TextInput
        value={query}
        onChangeText={setQuery}
        placeholder="Поиск приложения"
        placeholderTextColor={theme.muted}
        style={{
          marginTop: 14,
          paddingVertical: 13,
          paddingHorizontal: 16,
          borderRadius: 12,
          borderWidth: 1,
          borderColor: theme.line,
          backgroundColor: theme.card,
          color: theme.text,
          fontSize: 14,
        }}
      />

      <SectionTitle>{`Выбрано: ${selected.length}`}</SectionTitle>
      {apps.length > 200 && !query.trim() ? (
        <Hint>Показаны первые 200 приложений. Уточните поиск, чтобы найти нужное.</Hint>
      ) : null}
      <Card>
        {loading ? (
          <Row last title="Собираем список приложений" subtitle="это занимает пару секунд" />
        ) : visible.length === 0 ? (
          <Row last title="Ничего не нашлось" subtitle="попробуйте другое название" />
        ) : (
          visible.map((app, index) => {
            const active = selected.includes(app.package);
            return (
              <Row
                key={app.package}
                last={index === visible.length - 1}
                onPress={() => toggle(app.package)}
                title={app.label}
                subtitle={app.system ? `${app.package} · системное` : app.package}
                trailing={
                  <View
                    style={{
                      width: 22,
                      height: 22,
                      borderRadius: 6,
                      borderWidth: 1.6,
                      borderColor: active ? theme.red : theme.dim,
                      alignItems: 'center',
                      justifyContent: 'center',
                      backgroundColor: active ? theme.red : 'transparent',
                    }}>
                    {active ? (
                      <Text style={{ color: '#fff', fontSize: 12, fontWeight: '700' }}>✓</Text>
                    ) : null}
                  </View>
                }
              />
            );
          })
        )}
      </Card>

      <PrimaryButton
        label={busy ? 'Сохраняем…' : 'Сохранить'}
        onPress={busy ? undefined : save}
        style={{ marginTop: 16 }}
      />
      <PrimaryButton
        label="Очистить список"
        tone="ghost"
        onPress={() => setSelected([])}
        style={{ marginTop: 10 }}
      />
      <PrimaryButton label="Назад" tone="ghost" onPress={pop} style={{ marginTop: 10 }} />
    </Screen>
  );
}
