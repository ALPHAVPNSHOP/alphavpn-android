import React, { useMemo, useState } from 'react';
import { Pressable, Text, TextInput, View } from 'react-native';
import { DEMO_SERVERS, ServerEntry } from '../data/servers';
import { useTheme } from '../theme/ThemeProvider';
import { RADIUS } from '../theme/theme';
import { Card, Chevron, Row, Screen, SectionTitle, Title } from '../ui/kit';

const TABS = ['Локации', 'Статический IP', 'Личный VPN'];

function ServerRow({
  server,
  selected,
  onSelect,
  last,
}: {
  server: ServerEntry;
  selected: boolean;
  onSelect: () => void;
  last: boolean;
}): React.JSX.Element {
  const { theme } = useTheme();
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
            {server.code}
          </Text>
        </View>
      }
      title={server.country}
      subtitle={server.city}
      trailing={
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
          <Text style={{ color: theme.text, fontSize: 15, fontWeight: '700' }}>
            {server.mbps}
            <Text style={{ color: theme.muted, fontSize: 10, fontWeight: '600' }}> MBPS</Text>
          </Text>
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
        </View>
      }
    />
  );
}

export function ServersScreen(): React.JSX.Element {
  const { theme } = useTheme();
  const [tab, setTab] = useState(TABS[0]);
  const [query, setQuery] = useState('');
  const [selected, setSelected] = useState<string | null>(DEMO_SERVERS[0]?.code ?? null);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (!needle) {
      return DEMO_SERVERS;
    }
    return DEMO_SERVERS.filter(
      s => s.country.toLowerCase().includes(needle) || s.city.toLowerCase().includes(needle),
    );
  }, [query]);

  return (
    <Screen>
      <View style={{ paddingTop: 10 }}>
        <Title>Серверы</Title>
      </View>

      <View
        style={{
          flexDirection: 'row',
          gap: 6,
          padding: 4,
          marginTop: 14,
          borderRadius: 10,
          backgroundColor: theme.card,
        }}>
        {TABS.map(name => {
          const active = name === tab;
          return (
            <Pressable
              key={name}
              onPress={() => setTab(name)}
              style={{
                flex: 1,
                paddingVertical: 10,
                borderRadius: 8,
                backgroundColor: active ? theme.bg : 'transparent',
                alignItems: 'center',
              }}>
              <Text
                style={{
                  color: active ? theme.text : theme.muted,
                  fontSize: 12.5,
                  fontWeight: '600',
                  textAlign: 'center',
                }}>
                {name}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <TextInput
        value={query}
        onChangeText={setQuery}
        placeholder="Поиск"
        placeholderTextColor={theme.muted}
        style={{
          marginTop: 12,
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

      <SectionTitle>Самый быстрый</SectionTitle>
      <Card>
        <Row
          last
          onPress={() => setSelected(DEMO_SERVERS[0]?.code ?? null)}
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
              <Text style={{ color: theme.muted, fontSize: 10.5, fontWeight: '700' }}>SE</Text>
            </View>
          }
          title="Швеция"
          subtitle="Стокгольм"
          trailing={
            <Text style={{ color: theme.text, fontSize: 15, fontWeight: '700' }}>
              536
              <Text style={{ color: theme.muted, fontSize: 10, fontWeight: '600' }}> MBPS</Text>
            </Text>
          }
        />
      </Card>

      <SectionTitle>Все локации</SectionTitle>
      <Card>
        {visible.map((server, index) => (
          <ServerRow
            key={server.code}
            server={server}
            selected={selected === server.code}
            onSelect={() => setSelected(server.code)}
            last={index === visible.length - 1}
          />
        ))}
      </Card>

      {visible.length === 0 ? (
        <Text style={{ color: theme.muted, fontSize: 13, marginTop: 14, textAlign: 'center' }}>
          Ничего не нашлось. Попробуйте другое название.
        </Text>
      ) : null}

      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 16 }}>
        <Text style={{ color: theme.muted, fontSize: 12 }}>Выбор сервера применяется при подключении</Text>
        <Chevron color={theme.dim} />
      </View>
    </Screen>
  );
}
