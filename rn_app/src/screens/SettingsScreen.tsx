import React, { useCallback, useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { showAlert } from '../ui/alert';
import { useAccount } from '../data/account';
import { useNav } from '../nav';
import { call } from '../native';
import { DISPLAY_FONT, RADIUS } from '../theme/theme';
import { useTheme } from '../theme/ThemeProvider';
import { useUpdate } from '../update/UpdateProvider';
import { Field, Notice } from '../ui/field';
import { Bar, Card, PrimaryButton, Row, Screen, SectionTitle, Toggle } from '../ui/kit';

const PRIVACY_URL = 'https://alphavpnshop.ru/privacy.html';

export function SettingsScreen(): React.JSX.Element {
  const { theme, mode, toggle } = useTheme();
  const update = useUpdate();
  const { push } = useNav();
  const { account, reload } = useAccount();

  const [version, setVersion] = useState('');
  const [killSwitch, setKillSwitch] = useState(false);
  const [autoConnect, setAutoConnect] = useState(false);
  const [ipv6, setIpv6] = useState(false);
  const [batteryOk, setBatteryOk] = useState(true);
  const [dns, setDns] = useState('');
  const [dnsDraft, setDnsDraft] = useState('');
  const [notice, setNotice] = useState<string | null>(null);

  const refresh = useCallback(async () => {
    try {
      const info = await call<{ code?: number; name?: string }>('app_version');
      setVersion([info?.name, info?.code ? `(${info.code})` : null].filter(Boolean).join(' '));
    } catch {}
    try {
      setKillSwitch(Boolean((await call<{ enabled?: boolean }>('kill_switch_status'))?.enabled));
    } catch {}
    try {
      setAutoConnect(Boolean(await call<boolean>('auto_connect_get')));
    } catch {}
    try {
      setIpv6(Boolean(await call<boolean>('ipv6_get')));
    } catch {}
    try {
      setBatteryOk(Boolean(await call<boolean>('battery_status')));
    } catch {}
    try {
      const value = await call<string>('dns_get');
      setDns(value ?? '');
      setDnsDraft(value ?? '');
    } catch {}
  }, []);

  useEffect(() => {
    refresh();
  }, [refresh]);

  const goKillSwitch = useCallback(async () => {
    try {
      if (killSwitch) {
        showAlert(
          'Kill Switch',
          'Уже включён в настройках Android: туннель не пропускает трафик мимо себя. Выключить можно там же.',
          [
            { text: 'Открыть настройки', onPress: () => call('open_kill_switch_settings').catch(() => undefined) },
            { text: 'Закрыть', style: 'cancel' },
          ],
        );
        return;
      }
      await call('open_kill_switch_settings');
    } catch (e) {
      showAlert('Kill Switch', e instanceof Error ? e.message : String(e));
    }
  }, [killSwitch]);

  const runCheck = useCallback(async () => {
    const result = await update.checkNow();
    if (result.error) {
      showAlert('Обновление', `Не удалось проверить: ${result.error}`);
    } else if (result.available) {
      showAlert('Обновление', `Доступна версия ${result.label}. Обновить сейчас?`, [
        { text: 'Позже', style: 'cancel' },
        { text: 'Обновить', onPress: () => update.open() },
      ]);
    } else {
      showAlert('Обновление', `Установлена последняя версия${version ? ` ${version}` : ''}`);
    }
  }, [update, version]);

  const usagePercent = Number.parseFloat(account.usage);
  const unlimitedTraffic = /безлимит|без лимита|∞/i.test(`${account.traffic} ${account.usage}`);

  return (
    <Screen>
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingTop: 10 }}>
        <Text
          style={{
            color: theme.text,
            fontFamily: DISPLAY_FONT,
            fontSize: 30,
            lineHeight: 34,
            fontWeight: '700',
            letterSpacing: 0.6,
            textTransform: 'uppercase',
          }}>
          Настройки
        </Text>
        <Text
          onPress={() => push({ name: 'account' })}
          style={{
            color: theme.text,
            fontSize: 11.5,
            fontWeight: '700',
            letterSpacing: 0.7,
            textTransform: 'uppercase',
            paddingHorizontal: 15,
            paddingVertical: 9,
            borderRadius: RADIUS.pill,
            borderWidth: 1,
            borderColor: theme.line,
            overflow: 'hidden',
          }}>
          Аккаунт
        </Text>
      </View>

      <Notice text={notice} tone="ok" />

      <SectionTitle>Подписка</SectionTitle>
      <Card>
        <Row
          title={account.access || 'Нет данных о подписке'}
          subtitle={account.traffic || 'нажмите, чтобы обновить'}
          onPress={() => {
            reload(true).then(() => setNotice('Данные подписки обновлены'));
          }}
        />
        {unlimitedTraffic ? null : (
          <View style={{ paddingHorizontal: 16, paddingBottom: 14 }}>
            <Bar value={Number.isFinite(usagePercent) ? Math.min(1, Math.max(0, usagePercent / 100)) : 0} />
          </View>
        )}
        <Row
          title="Устройства"
          subtitle="одновременно на аккаунте"
          trailing={
            <Text style={{ color: theme.text, fontSize: 13, fontWeight: '700' }}>
              {account.devicesText || '—'}
            </Text>
          }
        />
        <Row
          title="Купить или продлить"
          subtitle="тарифы, промокод, оплата"
          onPress={() => push({ name: 'plans' })}
          last
        />
      </Card>

      <SectionTitle>Соединение</SectionTitle>
      <Card>
        <Row
          title="Автоподключение"
          subtitle="включать VPN при запуске приложения"
          onPress={() => {
            const next = !autoConnect;
            setAutoConnect(next);
            call('auto_connect_set', { enabled: next }).catch(() => undefined);
          }}
          trailing={
            <Toggle
              value={autoConnect}
              onChange={async next => {
                setAutoConnect(next);
                await call('auto_connect_set', { enabled: next }).catch(() => undefined);
              }}
            />
          }
        />
        <Row
          title="IPv6"
          subtitle="пропускать IPv6 через туннель"
          onPress={() => {
            const next = !ipv6;
            setIpv6(next);
            call('ipv6_set', { enabled: next }).catch(() => undefined);
          }}
          trailing={
            <Toggle
              value={ipv6}
              onChange={async next => {
                setIpv6(next);
                await call('ipv6_set', { enabled: next }).catch(() => undefined);
              }}
            />
          }
        />
        <Row
          title="Kill Switch"
          subtitle={killSwitch ? 'включён в Android' : 'блокировать трафик без VPN'}
          onPress={goKillSwitch}
        />
        <Row
          title="Экономия батареи"
          subtitle={batteryOk ? 'приложение не выгружается' : 'разрешите работу в фоне'}
          onPress={async () => {
            await call('request_battery_exemption').catch(() => undefined);
            setBatteryOk(Boolean(await call<boolean>('battery_status').catch(() => false)));
          }}
          last
        />
      </Card>

      <SectionTitle>DNS</SectionTitle>
      <Card style={{ padding: 16 }}>
        <Text style={{ color: theme.muted, fontSize: 12, lineHeight: 17 }}>
          Пусто — системный DNS. Можно указать свои через запятую, например 1.1.1.1, 8.8.8.8.
          Сейчас: {dns || 'системный'}
        </Text>
        <Field label="Серверы DNS" value={dnsDraft} onChangeText={setDnsDraft} placeholder="1.1.1.1, 8.8.8.8" />
        <PrimaryButton
          label="Сохранить DNS"
          tone="ghost"
          onPress={async () => {
            await call('dns_set', { value: dnsDraft.trim() }).catch(() => undefined);
            setDns(dnsDraft.trim());
            setNotice('DNS сохранён, применится при следующем подключении');
          }}
          style={{ marginTop: 12 }}
        />
      </Card>

      <SectionTitle>Приложения</SectionTitle>
      <Card>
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
        />
        <Row
          icon="doc"
          title="Журнал событий"
          subtitle="диагностика подключений"
          onPress={() => push({ name: 'logs' })}
          last
        />
      </Card>

      <SectionTitle>Внешний вид</SectionTitle>
      <Card>
        <Row
          title="Тёмная тема"
          subtitle={mode === 'dark' ? 'включена' : 'выключена'}
          onPress={() => toggle()}
          trailing={<Toggle value={mode === 'dark'} onChange={() => toggle()} />}
          last
        />
      </Card>

      <SectionTitle>Обновление</SectionTitle>
      <Card>
        <Row
          title="Версия приложения"
          subtitle={version || '—'}
          trailing={
            <Text style={{ color: theme.red, fontSize: 12, fontWeight: '700' }} onPress={runCheck}>
              проверить
            </Text>
          }
          onPress={runCheck}
          last
        />
      </Card>

      <SectionTitle>О приложении</SectionTitle>
      <Card>
        <Row
          icon="doc"
          title="Политика конфиденциальности"
          subtitle="что мы храним и чего не храним"
          onPress={() => call('open_url', { url: PRIVACY_URL }).catch(() => undefined)}
        />
        <Row
          icon="shield"
          title="Написать в поддержку"
          subtitle="alphavpn@bk.ru"
          onPress={() => call('open_support_email').catch(() => undefined)}
          last
        />
      </Card>

      <Text style={{ color: theme.muted, fontSize: 12, textAlign: 'center', marginTop: 20 }}>
        AlphaVPN {version || '—'}
      </Text>
    </Screen>
  );
}
