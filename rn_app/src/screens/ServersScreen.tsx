import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Pressable, Text, TextInput, View } from 'react-native';
import { showAlert } from '../ui/alert';
import { ServerLink, useAccount } from '../data/account';
import { describeServer, ServerEntry } from '../data/servers';
import { call } from '../native';
import { RADIUS } from '../theme/theme';
import { useTheme } from '../theme/ThemeProvider';
import { EmptyState } from '../ui/EmptyState';
import { Notice } from '../ui/field';
import { SkeletonRows } from '../ui/Skeleton';
import { Card, Row, Screen, SectionTitle, Title } from '../ui/kit';

/** «1 узел / 2 узла / 5 узлов» — иначе подпись про число узлов читается криво. */
function nodesWord(count: number): string {
  const mod100 = count % 100;
  const mod10 = count % 10;
  if (mod100 >= 11 && mod100 <= 14) {
    return 'узлов';
  }
  if (mod10 === 1) {
    return 'узел';
  }
  return mod10 >= 2 && mod10 <= 4 ? 'узла' : 'узлов';
}

const ServerRow = React.memo(function ServerRow({
  server,
  selected,
  favorite,
  ping,
  busy,
  onSelect,
  onFavorite,
  onPing,
  last,
}: {
  server: ServerEntry;
  selected: boolean;
  favorite: boolean;
  ping: number | null;
  busy: boolean;
  onSelect: () => void;
  onFavorite: () => void;
  onPing: () => void;
  last: boolean;
}): React.JSX.Element {
  const { theme } = useTheme();
  const { flag, code, title, subtitle } = describeServer(server.name);
  return (
    <Pressable
      onPress={onSelect}
      accessibilityRole="button"
      accessibilityLabel={`${title}${selected ? ', выбран' : ''}`}
      accessibilityHint="Подключает туннель через этот узел"
      accessibilityState={{ selected }}
      style={({ pressed }) => ({
        flexDirection: 'row',
        alignItems: 'center',
        gap: 12,
        paddingVertical: 12,
        paddingHorizontal: 16,
        borderBottomWidth: last ? 0 : 1,
        borderBottomColor: theme.line,
        opacity: pressed ? 0.6 : 1,
      })}>
      <View
        style={{
          width: 34,
          height: 24,
          borderRadius: RADIUS.flag,
          backgroundColor: theme.card2,
          alignItems: 'center',
          justifyContent: 'center',
        }}>
        {flag ? (
          <Text style={{ fontSize: 15 }}>{flag}</Text>
        ) : (
          <Text style={{ color: theme.muted, fontSize: 11, fontWeight: '700', letterSpacing: 0.6 }}>
            {code}
          </Text>
        )}
      </View>

      <Text
        numberOfLines={2}
        style={{ flex: 1, color: theme.text, fontSize: 15, fontWeight: '600' }}>
        {title}
        <Text style={{ color: theme.muted, fontSize: 13, fontWeight: '400' }}>
          {subtitle ? `\n${subtitle}` : ''}
          {ping === -1 ? ' · проверяем…' : ping !== null ? ` · ${ping} мс` : ''}
        </Text>
      </Text>

      <Text
        onPress={onPing}
        accessibilityRole="button"
        accessibilityLabel={ping === null ? `Измерить пинг: ${title}` : `Повторить замер пинга: ${title}`}
        style={{
          color: ping === -1 ? theme.dim : theme.muted,
          fontSize: 11,
          fontWeight: '600',
          paddingHorizontal: 4,
        }}>
        {ping === -1 ? '…' : ping === null ? 'измерить' : 'ещё раз'}
      </Text>

      <Text
        onPress={onFavorite}
        accessibilityRole="button"
        accessibilityLabel={favorite ? `Убрать из избранного: ${title}` : `Закрепить в избранном: ${title}`}
        style={{
          color: favorite ? theme.red : theme.dim,
          fontSize: 15,
          lineHeight: 20,
          paddingHorizontal: 4,
        }}>
        {favorite ? '★' : '☆'}
      </Text>

      {busy ? (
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
      )}
    </Pressable>
  );
});

export function ServersScreen({ servers }: { servers?: ServerEntry[] } = {}): React.JSX.Element {
  const { theme } = useTheme();
  const { account, loading, error, reload } = useAccount();
  const list = servers ?? account.servers;

  const [query, setQuery] = useState('');
  const [current, setCurrent] = useState<string | null>(null);
  const [favorites, setFavorites] = useState<string[]>([]);
  const [pings, setPings] = useState<Record<string, number>>({});
  const [busyLink, setBusyLink] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [failure, setFailure] = useState<string | null>(null);
  const [autoBusy, setAutoBusy] = useState(false);

  useEffect(() => {
    call<string | null>('last_link')
      .then(link => setCurrent(link))
      .catch(() => undefined);
    call<string[]>('favorites_get')
      .then(items => setFavorites(items ?? []))
      .catch(() => undefined);
  }, []);

  const connectTo = useCallback(async (server: ServerLink) => {
    setBusyLink(server.link);
    setFailure(null);
    try {
      await call('connect', { link: server.link });
      setCurrent(server.link);
      setNotice(`Подключаемся: ${describeServer(server.name).title}`);
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      setFailure(message);
      showAlert('Не удалось подключиться', message);
    } finally {
      setBusyLink(null);
    }
  }, []);

  const pingOne = useCallback(async (server: ServerLink) => {
    setPings(current => ({ ...current, [server.link]: -1 }));
    try {
      const ms = await call<number>('ping_server', { link: server.link });
      setPings(current => ({ ...current, [server.link]: ms }));
    } catch {
      setPings(current => {
        const next = { ...current };
        delete next[server.link];
        return next;
      });
      setFailure(`${describeServer(server.name).title}: не отвечает`);
    }
  }, []);

  // Замер запускается сам: серая надпись «пинг» без числа читается как поломка.
  const linkKey = list.map(server => server.link).join('|');
  useEffect(() => {
    const targets = linkKey ? list.slice(0, 8) : [];
    if (targets.length === 0) {
      return;
    }
    let alive = true;
    const measure = async (server: ServerLink) => {
      try {
        const ms = await call<number>('ping_server', { link: server.link });
        if (alive) {
          setPings(current => ({ ...current, [server.link]: ms }));
        }
      } catch {
        if (alive) {
          setPings(current => {
            const next = { ...current };
            delete next[server.link];
            return next;
          });
        }
      }
    };
    Promise.all(targets.map(measure)).catch(() => undefined);
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [linkKey]);

  const toggleFavorite = useCallback(
    async (link: string) => {
      const next = favorites.includes(link)
        ? favorites.filter(item => item !== link)
        : [link, ...favorites];
      setFavorites(next);
      await call('favorites_set', { values: next }).catch(() => undefined);
    },
    [favorites],
  );

  const fastest = useCallback(async () => {
    if (list.length === 0) {
      // Пустой список — не «ничего не произошло», а повод перезапросить узлы.
      setFailure('Список узлов пуст — обновляем подписку');
      await reload(true);
      return;
    }
    setAutoBusy(true);
    setFailure(null);
    setNotice('Проверяем узлы…');
    const sample = list.slice(0, 8);
    const results = await Promise.all(
      sample.map(async server => {
        try {
          const ms = await call<number>('ping_server', { link: server.link });
          setPings(current => ({ ...current, [server.link]: ms }));
          return { server, ms };
        } catch {
          return { server, ms: Number.POSITIVE_INFINITY };
        }
      }),
    );
    const best = results.sort((a, b) => a.ms - b.ms)[0];
    setAutoBusy(false);
    if (!best || !Number.isFinite(best.ms)) {
      setFailure('Ни один узел не ответил. Проверьте интернет.');
      return;
    }
    await connectTo(best.server);
  }, [connectTo, list, reload]);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    const filtered = needle
      ? list.filter(server => server.name.toLowerCase().includes(needle))
      : list;
    return [...filtered].sort((a, b) => {
      const aFav = favorites.includes(a.link) ? 0 : 1;
      const bFav = favorites.includes(b.link) ? 0 : 1;
      return aFav - bFav;
    });
  }, [favorites, list, query]);

  return (
    <Screen>
      <View style={{ paddingTop: 12 }}>
        <Title>Серверы</Title>
      </View>

      <TextInput
        value={query}
        onChangeText={setQuery}
        placeholder="Поиск"
        placeholderTextColor={theme.muted}
        style={{
          marginTop: 16,
          paddingVertical: 12,
          paddingHorizontal: 16,
          borderRadius: 12,
          borderWidth: 1,
          borderColor: theme.line,
          backgroundColor: theme.card,
          color: theme.text,
          fontSize: 15,
        }}
      />

      <Notice text={notice} tone="ok" />
      <Notice text={failure} tone="error" />

      <Card style={{ marginTop: 16 }}>
        <Row
          icon="globe"
          title={autoBusy ? 'Ищем быстрейший узел…' : 'Подключиться к быстрейшему'}
          subtitle={
            list.length > 0
              ? `проверим отклик ${list.length} ${nodesWord(list.length)} и выберем лучший`
              : 'список узлов пуст — обновим подписку'
          }
          onPress={autoBusy ? undefined : fastest}
          last
        />
      </Card>

      <SectionTitle>Ваши узлы</SectionTitle>
      <Card>
        {loading && !servers ? (
          <SkeletonRows count={4} />
        ) : visible.length === 0 ? (
          <EmptyState
            icon="globe"
            title={query.trim() ? 'Ничего не нашлось' : 'Узлов пока нет'}
            body={
              query.trim()
                ? 'Попробуйте другое название — например, страну или город.'
                : error ?? 'Список приходит из подписки. Запросите его ещё раз.'
            }
            actionLabel={query.trim() ? undefined : 'Обновить подписку'}
            onAction={query.trim() ? undefined : () => reload(true)}
          />
        ) : (
          visible.map((server, index) => (
            <ServerRow
              key={`${server.name}-${index}`}
              server={server}
              selected={current === server.link}
              favorite={favorites.includes(server.link)}
              ping={pings[server.link] ?? null}
              busy={busyLink === server.link}
              onSelect={() => connectTo(server)}
              onFavorite={() => toggleFavorite(server.link)}
              onPing={() => pingOne(server)}
              last={index === visible.length - 1}
            />
          ))
        )}
      </Card>

      <Text style={{ color: theme.muted, fontSize: 13, marginTop: 16, textAlign: 'center' }}>
        Нажатие на узел переключает туннель, звёздочка закрепляет наверху
      </Text>
    </Screen>
  );
}
