import React, { useEffect, useState } from 'react';
import { Pressable, Text, View, useWindowDimensions } from 'react-native';
import { useAccount } from '../data/account';
import { useNav } from '../nav';
import { describeServer } from '../data/servers';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { Bar, Card, Chevron, Icon, Row } from '../ui/kit';
import { formatDuration, formatGigabytes, useVpn } from '../vpn/useVpn';

const TRAFFIC_LIMIT_BYTES = 10 * 1024 ** 3;

type Props = {
  questCount: number;
  onOpenQuests: () => void;
  onOpenServers: () => void;
};

export function MainScreen({
  questCount,
  onOpenQuests,
  onOpenServers,
}: Props): React.JSX.Element {
  const { theme } = useTheme();
  const { width } = useWindowDimensions();
  const { status, busy, error, traffic, toggle } = useVpn();
  const { account } = useAccount();
  const { push } = useNav();
  const [currentLink, setCurrentLink] = useState<string | null>(null);
  const [exitIp, setExitIp] = useState('');

  useEffect(() => {
    if (status !== 'on') {
      setExitIp('');
      return;
    }
    let alive = true;
    const read = () =>
      call<string>('exit_ip')
        .then(ip => alive && setExitIp(ip || ''))
        .catch(() => undefined);
    read();
    const timer = setInterval(read, 10000);
    return () => {
      alive = false;
      clearInterval(timer);
    };
  }, [status]);

  useEffect(() => {
    call<string | null>('last_link')
      .then(link => setCurrentLink(link))
      .catch(() => undefined);
  }, [status]);

  const ringSize = Math.min(292, Math.round(width * 0.7));
  const connected = status === 'on';
  const used = (traffic?.rx ?? 0) + (traffic?.tx ?? 0);
  const activeServer = account.servers.find(server => server.link === currentLink);
  const usagePercent = Number.parseFloat(account.usage);
  const trafficValue = account.traffic || (used > 0 ? `${formatGigabytes(used)} за сеанс` : 'нет данных');
  const since = traffic?.since ?? 0;
  const elapsed = since > 0 ? (Date.now() - since) / 1000 : 0;

  const tag = connected ? 'Защищено' : status === 'connecting' ? 'Подключение' : 'Не защищено';
  const action = connected
    ? 'Отключить'
    : status === 'connecting' || busy
      ? 'Подождите'
      : 'Подключить';
  const sub = connected
    ? exitIp
      ? `выход: ${exitIp}`
      : formatDuration(elapsed)
    : status === 'connecting'
      ? 'проверка туннеля'
      : 'бесплатная';

  return (
    <View style={{ flex: 1, paddingHorizontal: 16, paddingTop: 10 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
        <View style={{ flexDirection: 'row', alignItems: 'flex-start' }}>
          <View>
            <View style={{ flexDirection: 'row', alignItems: 'flex-end' }}>
              <Text
                style={{
                  color: theme.text,
                  fontFamily: DISPLAY_FONT,
                  fontSize: 38,
                  lineHeight: 40,
                  fontWeight: '700',
                  letterSpacing: 0.6,
                  textTransform: 'uppercase',
                }}>
                Alpha
              </Text>
              <Text
                style={{
                  color: theme.muted,
                  fontSize: 13,
                  fontWeight: '700',
                  letterSpacing: 1.6,
                  marginBottom: 7,
                  marginLeft: 5,
                }}>
                VPN
              </Text>
            </View>
            <Text
              style={{
                color: theme.muted,
                fontSize: 11,
                fontWeight: '600',
                letterSpacing: 1.1,
                textTransform: 'uppercase',
                marginTop: 2,
              }}
              numberOfLines={1}>
              {activeServer ? describeServer(activeServer.name).title : 'Автовыбор узла'}
            </Text>
          </View>
        </View>

        <Pressable
          onPress={onOpenQuests}
          style={({ pressed }) => ({
            flexDirection: 'row',
            alignItems: 'center',
            gap: 8,
            paddingLeft: 18,
            paddingRight: 8,
            paddingVertical: 10,
            borderRadius: RADIUS.pill,
            backgroundColor: theme.red,
            opacity: pressed ? 0.8 : 1,
          })}>
          <Text
            style={{
              color: '#fff',
              fontSize: 13,
              fontWeight: '700',
              letterSpacing: 0.8,
              textTransform: 'uppercase',
            }}>
            Квесты
          </Text>
          <View
            style={{
              minWidth: 22,
              height: 22,
              borderRadius: 11,
              backgroundColor: '#fff',
              alignItems: 'center',
              justifyContent: 'center',
              paddingHorizontal: 5,
            }}>
            <Text style={{ color: theme.red, fontSize: 12, fontWeight: '700' }}>{questCount}</Text>
          </View>
        </Pressable>
      </View>

      <View style={{ marginTop: 16 }}>
        <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'baseline' }}>
          <Text style={{ color: theme.muted, fontSize: 13 }}>Трафик</Text>
          <Text style={{ color: theme.text, fontSize: 13.5, fontWeight: '600' }}>
            {trafficValue}
          </Text>
        </View>
        <View style={{ marginTop: 8 }}>
          <Bar
            value={
              Number.isFinite(usagePercent)
                ? Math.min(1, Math.max(0, usagePercent / 100))
                : used / TRAFFIC_LIMIT_BYTES
            }
          />
        </View>
      </View>

      <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
        <Pressable
          onPress={toggle}
          disabled={busy && status !== 'connecting'}
          accessibilityRole="button"
          accessibilityLabel={action}
          style={({ pressed }) => ({
            width: ringSize,
            height: ringSize,
            borderRadius: ringSize / 2,
            borderWidth: 2,
            borderColor: status === 'connecting' ? theme.dim : theme.red,
            backgroundColor: connected ? theme.redSoft : 'transparent',
            alignItems: 'center',
            justifyContent: 'center',
            opacity: pressed ? 0.85 : 1,
            shadowColor: theme.red,
            shadowOpacity: connected ? 0.45 : 0.28,
            shadowRadius: connected ? 40 : 26,
            shadowOffset: { width: 0, height: 0 },
            elevation: connected ? 14 : 8,
          })}>
          <View
            style={{
              flexDirection: 'row',
              alignItems: 'center',
              gap: 7,
              paddingHorizontal: 12,
              paddingVertical: 5,
              borderRadius: 6,
              backgroundColor: theme.card,
              marginBottom: 10,
            }}>
            <View
              style={{
                width: 8,
                height: 8,
                borderRadius: 4,
                backgroundColor: connected ? theme.red : 'transparent',
                borderWidth: connected ? 0 : 1.6,
                borderColor: theme.red,
              }}
            />
            <Text
              style={{
                color: theme.text,
                fontSize: 11.5,
                fontWeight: '700',
                letterSpacing: 0.8,
                textTransform: 'uppercase',
              }}>
              {tag}
            </Text>
          </View>

          <Text
            style={{
              color: theme.text,
              fontFamily: DISPLAY_FONT,
              fontSize: 30,
              fontWeight: '700',
              letterSpacing: 0.8,
              textTransform: 'uppercase',
              textAlign: 'center',
            }}>
            {action}
          </Text>
          <Text
            style={{
              color: theme.muted,
              fontSize: 11.5,
              letterSpacing: 1.6,
              textTransform: 'uppercase',
              marginTop: 8,
            }}>
            {sub}
          </Text>
        </Pressable>

        {error ? (
          <Text style={{ color: theme.red, fontSize: 12.5, marginTop: 14, textAlign: 'center' }}>
            {error}
          </Text>
        ) : null}
      </View>

      <Pressable
        onPress={onOpenServers}
        style={({ pressed }) => ({
          flexDirection: 'row',
          alignItems: 'center',
          gap: 12,
          paddingVertical: 14,
          paddingHorizontal: 16,
          marginBottom: 12,
          borderRadius: RADIUS.row,
          backgroundColor: theme.card,
          borderWidth: 1,
          borderColor: theme.line,
          opacity: pressed ? 0.75 : 1,
        })}>
        <Icon name="globe" color={theme.muted} size={22} />
        <View style={{ flex: 1 }}>
          <Text style={{ color: theme.text, fontSize: 15, fontWeight: '600' }}>
            {activeServer ? 'Сменить сервер' : 'Выбрать сервер'}
          </Text>
          <Text style={{ color: theme.muted, fontSize: 12, marginTop: 2 }}>
            {activeServer ? activeServer.name : 'список узлов из подписки'}
          </Text>
        </View>
        <Chevron color={theme.dim} />
      </Pressable>

      <Card style={{ marginBottom: 12 }}>
        <Row
          icon="device"
          title={account.email || 'Аккаунт и подписка'}
          subtitle={account.access || 'войти, продлить, посмотреть устройства'}
          onPress={() => push({ name: 'account' })}
        />
        <Row
          icon="list"
          title="Исключения"
          subtitle="какие приложения идут напрямую"
          onPress={() => push({ name: 'split' })}
        />
        <Row
          icon="shield"
          title="Поддержка"
          subtitle="обращения и переписка"
          onPress={() => push({ name: 'support' })}
          last
        />
      </Card>
    </View>
  );
}
