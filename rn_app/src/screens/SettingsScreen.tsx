import React, { useCallback, useEffect, useState } from 'react';
import { Alert, Pressable, Text, View } from 'react-native';
import { call } from '../native';
import { useTheme } from '../theme/ThemeProvider';
import { useUpdate } from '../update/UpdateProvider';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { Bar, Card, Icon, Row, Screen, SectionTitle, Toggle } from '../ui/kit';

const PRIVACY_URL = 'https://alphavpn.pro/privacy';

export function SettingsScreen(): React.JSX.Element {
  const { theme, mode, toggle } = useTheme();
  const update = useUpdate();
  const [version, setVersion] = useState('');
  const [killSwitch, setKillSwitch] = useState(false);
  const [devices, setDevices] = useState<{ total: number; limit: number } | null>(null);
  const [autoConnect, setAutoConnect] = useState(false);

  const refresh = useCallback(async () => {
    try {
      const info = await call<{ code?: number; name?: string }>('app_version');
      setVersion([info?.name, info?.code ? `(${info.code})` : null].filter(Boolean).join(' '));
    } catch {}
    try {
      const state = await call<{ enabled?: boolean }>('kill_switch_status');
      setKillSwitch(Boolean(state?.enabled));
    } catch {}
    try {
      const list = await call<{ total?: number; limit?: number }>('devices');
      setDevices({ total: list?.total ?? 0, limit: list?.limit ?? 0 });
    } catch {}
    try {
      setAutoConnect(Boolean(await call<boolean>('auto_connect_get')));
    } catch {}
  }, []);

  useEffect(() => {
    refresh();
  }, [refresh]);

  const goKillSwitch = useCallback(async () => {
    try {
      const state = await call<{ enabled?: boolean }>('kill_switch_status');
      if (state?.enabled) {
        Alert.alert(
          'Kill Switch',
          'Включён в системных настройках Android. Выключить можно там же.',
          [{ text: 'Открыть настройки', onPress: () => call('open_kill_switch_settings').catch(() => undefined) }, { text: 'Закрыть', style: 'cancel' }],
        );
        return;
      }
      await call('open_kill_switch_settings');
    } catch (e) {
      Alert.alert('Kill Switch', e instanceof Error ? e.message : String(e));
    }
  }, []);

  const runCheck = useCallback(async () => {
    const result = await update.checkNow();
    if (result.error) {
      Alert.alert('Обновление', `Не удалось проверить: ${result.error}`);
    } else if (result.available) {
      Alert.alert('Обновление', `Доступна версия ${result.label}. Обновить сейчас?`, [
        { text: 'Позже', style: 'cancel' },
        { text: 'Обновить', onPress: () => update.open() },
      ]);
    } else {
      Alert.alert('Обновление', `Установлена последняя версия${version ? ` ${version}` : ''}`);
    }
  }, [update, version]);

  const deviceLabel = devices ? `${devices.total}/${devices.limit}` : '—';
  const devicesShare = devices && devices.limit > 0 ? devices.total / devices.limit : 0;

  return (
    <Screen>
      <View
        style={{
          flexDirection: 'row',
          alignItems: 'flex-start',
          justifyContent: 'space-between',
          paddingTop: 10,
        }}>
        <Text
          style={{
            color: theme.text,
            fontFamily: DISPLAY_FONT,
            fontSize: 30,
            fontWeight: '700',
            letterSpacing: 0.6,
            textTransform: 'uppercase',
          }}>
          Настройки
        </Text>
        <Pressable
          onPress={() => call('open_web_cabinet').catch(() => undefined)}
          style={{
            paddingHorizontal: 15,
            paddingVertical: 9,
            borderRadius: RADIUS.pill,
            borderWidth: 1,
            borderColor: theme.line,
          }}>
          <Text
            style={{
              color: theme.text,
              fontSize: 11.5,
              fontWeight: '700',
              letterSpacing: 0.7,
              textTransform: 'uppercase',
            }}>
            Кабинет
          </Text>
        </Pressable>
      </View>

      <Card style={{ marginTop: 14 }}>
        <View style={{ padding: 16 }}>
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
            <Icon name="shield" color={theme.text} />
            <View style={{ flex: 1 }}>
              <Text style={{ color: theme.text, fontSize: 13.5, fontWeight: '700', letterSpacing: 0.6, textTransform: 'uppercase' }}>
                Бесплатная
              </Text>
              <Text style={{ color: theme.muted, fontSize: 12, marginTop: 3 }}>
                лимит трафика и устройств
              </Text>
            </View>
            <Text style={{ color: theme.text, fontSize: 15, fontWeight: '700' }}>{deviceLabel}</Text>
          </View>
          <View style={{ marginTop: 12 }}>
            <Bar value={devicesShare} />
          </View>
          <Pressable
            onPress={() => call('open_web_cabinet').catch(() => undefined)}
            style={{
              marginTop: 12,
              paddingVertical: 13,
              borderRadius: RADIUS.pill,
              backgroundColor: theme.red,
              alignItems: 'center',
            }}>
            <Text style={{ color: '#fff', fontSize: 12.5, fontWeight: '700', letterSpacing: 0.7, textTransform: 'uppercase' }}>
              Безлимитная подписка
            </Text>
          </Pressable>
        </View>

        <Row
          last
          icon="device"
          title="Устройства"
          subtitle={devices ? `подключено ${devices.total} из ${devices.limit}` : 'войдите, чтобы увидеть список'}
          trailing={<Text style={{ color: theme.text, fontSize: 14, fontWeight: '700' }}>{deviceLabel}</Text>}
        />
      </Card>

      <SectionTitle>Защита</SectionTitle>
      <Card>
        <Row
          icon="shield"
          title="Kill Switch"
          subtitle="Интернет останавливается при обрыве VPN"
          onPress={goKillSwitch}
          trailing={<Toggle value={killSwitch} onChange={goKillSwitch} />}
        />
        <Row
          icon="list"
          title="Исключения"
          subtitle="Какие приложения идут напрямую"
          onPress={() => {
            call('split_selected')
              .then(value => {
                const list = Array.isArray(value) ? value : [];
                Alert.alert('Исключения', `Приложений в обход VPN: ${list.length}`);
              })
              .catch(() => Alert.alert('Исключения', 'Список пока недоступен'));
          }}
        />
        <Row
          icon="gear"
          title="Автоподключение"
          subtitle="Включать VPN при запуске приложения"
          trailing={
            <Toggle
              value={autoConnect}
              onChange={next => {
                setAutoConnect(next);
                call('auto_connect_set', { enabled: next }).catch(() => undefined);
              }}
            />
          }
        />
        <Row
          icon="gear"
          title="Тёмная тема"
          subtitle={mode === 'dark' ? 'Включена' : 'Выключена'}
          onPress={toggle}
          trailing={<Toggle value={mode === 'dark'} onChange={toggle} />}
          last
        />
      </Card>

      <SectionTitle>Поддержка</SectionTitle>
      <Card>
        <Row
          icon="doc"
          title="Написать в поддержку"
          subtitle="Откроется почта с темой обращения"
          onPress={() => call('open_support_email').catch(() => undefined)}
        />
        <Row
          icon="doc"
          title="Политика конфиденциальности"
          subtitle="Что мы храним и чего не храним"
          onPress={() => call('open_url', { url: PRIVACY_URL }).catch(() => undefined)}
        />
        <Row
          icon="gear"
          title="Обновление"
          subtitle={update.available ? `доступна версия ${update.label}` : 'нажмите, чтобы проверить'}
          onPress={runCheck}
          last
        />
      </Card>

      <Text style={{ color: theme.muted, fontSize: 12, textAlign: 'center', marginTop: 20 }}>
        AlphaVPN {version || '—'}
      </Text>
    </Screen>
  );
}
