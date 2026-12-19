import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Alert, Text, TextInput, View } from 'react-native';
import { useAccount, ServerLink } from '../data/account';
import { describeServer, ServerEntry } from '../data/servers';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { RADIUS } from '../theme/theme';
import { Card, Row, Screen, SectionTitle, Title } from '../ui/kit';

function ServerRow({
  server,
  selected,
  busy,
  onSelect,
  last,
}: {
  server: ServerEntry;
  selected: boolean;
  busy: boolean;
  onSelect: () => void;
  last: boolean;
}): React.JSX.Element {
  const { theme } = useTheme();
  const { code, title, subtitle } = describeServer(server.name);
  return (
    <Row
      last={last}
      onPress={onSelect}
      leading={
        <View
          style={{
            width: 34,
            height: 24,
            borderRadius: RADIUS.flag,
            backgroundColor: theme.card2,
            alignItems: 'center',
            justifyContent: 'center',
          }}>
          <Text style={{ color: theme.muted, fontSize: 10.5, fontWeight: '700', letterSpacing: 0.6 }}>
            {code}
          </Text>
        </View>
      }
      title={title}
      subtitle={subtitle || 'сервер подписки'}
      trailing={
        busy ? (
          <ActivityIndicator size="small" color={theme.red} />
        ) : (
          <View
            style={{
              width: 16,
              height: 16,
              borderRadius: 8,
              borderWidth: 1.6,
              borderColor: selected ? theme.red : theme.dim,
              alignItems: 'center',
              justifyContent: 'center',
            }}>
            {selected ? (
              <View style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: theme.red }} />
            ) : null}
          </View>
        )
      }
    />
  );
}

export function ServersScreen({ servers }: { servers?: ServerEntry[] } = {}): React.JSX.Element {
  const { theme } = useTheme();
  const { account, loading, error, reload } = useAccount();
  const list = servers ?? account.servers;
  const [query, setQuery] = useState('');
  const [current, setCurrent] = useState<string | null>(null);
  const [busyLink, setBusyLink] = useState<string | null>(null);

  useEffect(() => {
    call<string | null>('last_link')
      .then(link => setCurrent(link))
      .catch(() => undefined);
  }, []);

  const connectTo = useCallback(async (server: ServerLink) => {
    setBusyLink(server.link);
    try {
      await call('connect', { link: server.link });
      setCurrent(server.link);
    } catch (e) {
      Alert.alert('Не удалось подключиться', e instanceof Error ? e.message : String(e));
    } finally {
      setBusyLink(null);
    }
  }, []);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (!needle) {
      return list;
    }
    return list.filter(server => server.name.toLowerCase().includes(needle));
  }, [list, query]);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Серверы</Title>
      </View>

      <TextInput
        value={query}
        onChangeText={setQuery}
        placeholder="Поиск"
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

      <SectionTitle>Ваши узлы</SectionTitle>
      <Card>
        {loading && !servers ? (
          <Row last title="Загружаем список" subtitle="данные приходят из подписки" trailing={<ActivityIndicator size="small" color={theme.red} />} />
        ) : visible.length === 0 ? (
          <Row
            last
            onPress={() => reload(true)}
            title={query.trim() ? 'Ничего не нашлось' : 'Список пуст'}
            subtitle={
              query.trim()
                ? 'попробуйте другое название'
                : error ?? 'нажмите, чтобы запросить узлы ещё раз'
            }
          />
        ) : (
          visible.map((server, index) => (
            <ServerRow
              key={`${server.name}-${index}`}
              server={server}
              selected={current === server.link}
              busy={busyLink === server.link}
              onSelect={() => connectTo(server)}
              last={index === visible.length - 1}
            />
          ))
        )}
      </Card>

      <Text style={{ color: theme.muted, fontSize: 12, marginTop: 14, textAlign: 'center' }}>
        Нажатие на узел переключает туннель на него
      </Text>
    </Screen>
  );
}
