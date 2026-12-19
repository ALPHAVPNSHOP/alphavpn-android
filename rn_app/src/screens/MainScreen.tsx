import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, Text, View, useWindowDimensions } from 'react-native';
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
  const { width, height } = useWindowDimensions();
  const { status, busy, error, traffic, toggle } = useVpn();
  const { account } = useAccount();
  const { push } = useNav();
  const [currentLink, setCurrentLink] = useState<string | null>(null);
  const [exitIp, setExitIp] = useState('');
  const [now, setNow] = useState(() => Date.now());
  const pulse = useRef(new Animated.Value(0)).current;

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

  // Секундная стрелка для таймера: опрос трафика приходит раз в две секунды,
  // а счётчик сессии должен идти ровно.
  useEffect(() => {
    if (status !== 'on') {
      return;
    }
    const tick = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(tick);
  }, [status]);

  // Экран не прокручивается: кольцо с ореолом (1.3 диаметра) ужимается под место,
  // которое реально осталось после заголовка, трафика, строки сервера и меню.
  const [ringBox, setRingBox] = useState({ width: 0, height: 0 });
  const CHROME_HEIGHT = 468;
  const ringSize = Math.max(
    120,
    Math.round(
      Math.min(
        252,
        (width - 32) / 1.3,
        (ringBox.height > 0 ? ringBox.height : height - CHROME_HEIGHT) / 1.3,
      ),
    ),
  );
  const timerSize = Math.round(Math.min(40, Math.max(24, ringSize * 0.19)));
  const connected = status === 'on';
  const used = (traffic?.rx ?? 0) + (traffic?.tx ?? 0);
  const activeServer = account.servers.find(server => server.link === currentLink);
  const usagePercent = Number.parseFloat(account.usage);
  const trafficValue = account.traffic || (used > 0 ? `${formatGigabytes(used)} за сеанс` : 'нет данных');
  const unlimitedTraffic = /безлимит|без лимита|∞/i.test(`${account.traffic} ${account.usage}`);
  const since = traffic?.since ?? 0;
  const elapsed = since > 0 ? (now - since) / 1000 : 0;

  // Красный — только «выключено». Подключение и защищённый туннель — зелёные,
  // иначе кнопка выглядела одинаково до и после нажатия.
  const live = connected || status === 'connecting';
  const accent = live ? theme.ok : theme.red;
  const accentSoft = live ? theme.okSoft : theme.redSoft;

  useEffect(() => {
    if (!live) {
      pulse.setValue(0);
      return;
    }
    const loop = Animated.loop(
      Animated.timing(pulse, {
        toValue: 1,
        duration: status === 'connecting' ? 1100 : 1800,
        easing: Easing.out(Easing.ease),
        useNativeDriver: true,
      }),
    );
    loop.start();
    return () => {
      loop.stop();
      pulse.setValue(0);
    };
  }, [live, status, pulse]);

  const haloOpacity = pulse.interpolate({ inputRange: [0, 1], outputRange: [0.55, 0] });
  const haloScale = pulse.interpolate({ inputRange: [0, 1], outputRange: [1, 1.22] });
  const haloOpacity2 = pulse.interpolate({ inputRange: [0, 1], outputRange: [0.3, 0] });
  const haloScale2 = pulse.interpolate({ inputRange: [0, 1], outputRange: [1, 1.1] });

  const tag = connected ? 'Защищено' : status === 'connecting' ? 'Подключение' : 'Не защищено';
  const action = connected
    ? 'Отключить'
    : status === 'connecting' || busy
      ? 'Подождите'
      : 'Подключить';
  const sub = connected
    ? exitIp
      ? `выход: ${exitIp}`
      : 'туннель активен'
    : status === 'connecting'
      ? 'проверка туннеля'
      : 'нажмите для подключения';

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
          {unlimitedTraffic ? (
            <Text style={{ color: theme.dim, fontSize: 11.5, letterSpacing: 0.4 }}>
              без ограничения по объёму
            </Text>
          ) : (
            <Bar
              value={
                Number.isFinite(usagePercent)
                  ? Math.min(1, Math.max(0, usagePercent / 100))
                  : used / TRAFFIC_LIMIT_BYTES
              }
            />
          )}
        </View>
      </View>

      <View
        onLayout={event => {
          const { width: boxWidth, height: boxHeight } = event.nativeEvent.layout;
          setRingBox(previous =>
            previous.width === boxWidth && previous.height === boxHeight
              ? previous
              : { width: boxWidth, height: boxHeight },
          );
        }}
        style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
        <View
          style={{
            width: ringSize * 1.3,
            height: ringSize * 1.3,
            alignItems: 'center',
            justifyContent: 'center',
          }}>
          {live ? (
            <>
              <Animated.View
                pointerEvents="none"
                style={{
                  position: 'absolute',
                  width: ringSize,
                  height: ringSize,
                  borderRadius: ringSize / 2,
                  borderWidth: 2,
                  borderColor: accent,
                  opacity: haloOpacity,
                  transform: [{ scale: haloScale }],
                }}
              />
              <Animated.View
                pointerEvents="none"
                style={{
                  position: 'absolute',
                  width: ringSize,
                  height: ringSize,
                  borderRadius: ringSize / 2,
                  borderWidth: 2,
                  borderColor: accent,
                  opacity: haloOpacity2,
                  transform: [{ scale: haloScale2 }],
                }}
              />
            </>
          ) : null}

          <Pressable
            onPress={toggle}
            disabled={busy && status !== 'connecting'}
            accessibilityRole="button"
            accessibilityLabel={action}
            accessibilityState={{ busy: status === 'connecting' }}
            style={({ pressed }) => ({
              width: ringSize,
              height: ringSize,
              borderRadius: ringSize / 2,
              borderWidth: 2,
              borderColor: live ? accent : theme.red,
              backgroundColor: live ? accentSoft : 'transparent',
              alignItems: 'center',
              justifyContent: 'center',
              opacity: pressed ? 0.85 : 1,
              shadowColor: accent,
              shadowOpacity: live ? 0.45 : 0.28,
              shadowRadius: live ? 40 : 26,
              shadowOffset: { width: 0, height: 0 },
              elevation: live ? 14 : 8,
            })}>
            <View
              style={{
                flexDirection: 'row',
                alignItems: 'center',
                gap: 7,
                paddingHorizontal: 12,
                paddingVertical: 5,
                borderRadius: 6,
                backgroundColor: live ? accentSoft : theme.card,
                marginBottom: 8,
              }}>
              <View
                style={{
                  width: 8,
                  height: 8,
                  borderRadius: 4,
                  backgroundColor: live ? accent : 'transparent',
                  borderWidth: live ? 0 : 1.6,
                  borderColor: theme.red,
                }}
              />
              <Text
                style={{
                  color: live ? accent : theme.text,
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
                fontSize: 26,
                fontWeight: '700',
                letterSpacing: 0.8,
                textTransform: 'uppercase',
                textAlign: 'center',
              }}>
              {action}
            </Text>

            {connected ? (
              <Text
                style={{
                  color: accent,
                  fontFamily: DISPLAY_FONT,
                  fontSize: timerSize,
                  lineHeight: Math.round(timerSize * 1.15),
                  letterSpacing: 1.4,
                  fontVariant: ['tabular-nums'],
                  marginTop: 2,
                }}>
                {formatDuration(elapsed)}
              </Text>
            ) : null}

            <Text
              style={{
                color: theme.muted,
                fontSize: 11.5,
                letterSpacing: 1.4,
                textTransform: 'uppercase',
                textAlign: 'center',
                maxWidth: ringSize * 0.58,
                marginTop: connected ? 2 : 10,
              }}>
              {sub}
            </Text>
          </Pressable>
        </View>
      </View>

      {error ? (
        <Text style={{ color: theme.red, fontSize: 12.5, marginBottom: 8, textAlign: 'center' }}>
          {error}
        </Text>
      ) : null}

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
          title="Через VPN"
          subtitle="какие приложения ходят только через туннель"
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
